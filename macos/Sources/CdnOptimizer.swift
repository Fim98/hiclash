import Darwin
import Foundation
import Network
import Security

struct PreferredHostEntry: Codable, Equatable, Identifiable {
    var id: String { host }
    var host: String
    var port: Int? = 443
    var latency_ms: Int?
    var failed: Bool = false
}

struct CdnNodeSummary: Equatable, Identifiable {
    var id: String { name }
    let name: String
    let type: String
    let server: String
    let network: String
    let sni: String?
}

struct CdnOptimizeState: Equatable {
    var eligibleNodes: [CdnNodeSummary] = []
    var hasBackup: Bool = false
    var appliedHost: String? = nil
    var expandedCount: Int = 0
}

enum CdnOptimizer {
    /// Small curated set of Cloudflare-fronted domains seeded only when no preferred-host config exists yet.
    static let defaultHosts: [String] = [
        "shopify.com",
        "time.is",
        "icook.hk",
        "icook.tw",
        "japan.com",
        "malaysia.com",
        "russia.com",
        "singapore.com",
        "skk.moe",
        "www.visa.com.sg",
        "www.visa.com.hk",
        "www.visa.com.tw",
        "www.visa.co.jp",
        "www.visakorea.com",
        "www.gco.gov.qa",
        "www.gov.se",
        "www.gov.ua",
    ]

    static let preferredGroupName = "CDN-Auto"

    /// Parses tokens such as `zabc.net:443`, `104.16.1.1:2053#CF`, `[2606:...]:443`, or plain `icook.hk`.
    static func parseHostToken(_ raw: String) -> (host: String, port: Int)? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if let hash = s.firstIndex(of: "#") {
            s = String(s[..<hash]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if s.lowercased().hasPrefix("https://") {
            s = String(s.dropFirst("https://".count))
        } else if s.lowercased().hasPrefix("http://") {
            s = String(s.dropFirst("http://".count))
        }
        if let slash = s.firstIndex(of: "/") {
            s = String(s[..<slash])
        }
        guard !s.isEmpty else { return nil }

        // IPv6 bracket form: [addr]:port or [addr]
        if s.hasPrefix("["), let close = s.firstIndex(of: "]") {
            let addr = String(s[s.index(after: s.startIndex)..<close])
            let after = s[s.index(after: close)...]
            if after.hasPrefix(":"), let p = Int(after.dropFirst()), (1...65535).contains(p) {
                return (addr, p)
            }
            return addr.isEmpty ? nil : (addr, 443)
        }

        // Standard host:port (only when single colon, to avoid raw IPv6)
        let colons = s.filter { $0 == ":" }.count
        if colons == 1, let idx = s.lastIndex(of: ":") {
            let h = String(s[..<idx]).trimmingCharacters(in: .whitespaces)
            let pStr = String(s[s.index(after: idx)...]).trimmingCharacters(in: .whitespaces)
            if !h.isEmpty, let p = Int(pStr), (1...65535).contains(p) {
                return (h, p)
            }
        }
        return (s, 443)
    }

    // MARK: - Bounded-Concurrency Real TLS+SNI (or TCP) RTT Probe

    /// Probes candidate preferred hosts with bounded concurrency.
    /// When `verifySni` is provided (the target CDN node's SNI / origin domain), performs a real TLS handshake
    /// with `server_name = verifySni` and full certificate verification so non-Cloudflare / mismatched-CDN domains
    /// (e.g. domestic IPs with low TCP ping) are automatically rejected!
    static func probeHosts(
        _ entries: [PreferredHostEntry],
        verifySni: String? = nil,
        maxConcurrency: Int = 20,
        timeoutMs: Int32 = 2500,
        onProgress: (@Sendable (Int, Int) -> Void)? = nil
    ) async -> [String: Int?] {
        let total = entries.count
        guard total > 0 else { return [:] }
        let workers = max(1, min(maxConcurrency, total))
        let cleanSni = verifySni?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveSni = (cleanSni?.isEmpty == false) ? cleanSni : nil

        return await withTaskGroup(of: (String, Int?).self) { group in
            var nextIdx = 0
            var completed = 0
            var results: [String: Int?] = [:]

            func enqueueNext() {
                guard nextIdx < total else { return }
                let entry = entries[nextIdx]
                nextIdx += 1
                let host = entry.host
                let port = entry.port ?? 443
                group.addTask {
                    let rtt: Int?
                    if let sni = effectiveSni {
                        rtt = await probeTlsSniRtt(host: host, port: port, sni: sni, timeoutMs: Int(timeoutMs))
                    } else {
                        rtt = await Task.detached(priority: .userInitiated) {
                            probeTcpRtt(host: host, port: port, timeoutMs: timeoutMs)
                        }.value
                    }
                    return (host, rtt)
                }
            }

            for _ in 0..<workers {
                enqueueNext()
            }

            for await (host, rtt) in group {
                results[host] = rtt
                completed += 1
                if completed % 6 == 0 || completed == total {
                    onProgress?(completed, total)
                }
                enqueueNext()
            }
            return results
        }
    }

    private static let probeQueue = DispatchQueue(label: "com.example.hiclash.cdnprobe", attributes: .concurrent)

    private final class ProbeOnceBox: @unchecked Sendable {
        private let lock = NSLock()
        private var finished = false
        private let conn: NWConnection
        private let continuation: CheckedContinuation<Int?, Never>

        init(conn: NWConnection, continuation: CheckedContinuation<Int?, Never>) {
            self.conn = conn
            self.continuation = continuation
        }

        func finish(_ value: Int?) {
            lock.lock()
            if finished {
                lock.unlock()
                return
            }
            finished = true
            lock.unlock()
            conn.stateUpdateHandler = nil
            conn.cancel()
            continuation.resume(returning: value)
        }
    }

    /// Performs a genuine TLS handshake against `host:port` presenting `sni` and verifying the peer certificate
    /// matches `sni`. Guarantees the candidate IP/domain actually belongs to the same CDN serving `sni`.
    private static func probeTlsSniRtt(host: String, port: Int, sni: String, timeoutMs: Int) async -> Int? {
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else { return nil }
        let tlsOpts = NWProtocolTLS.Options()
        sni.withCString { cStr in
            sec_protocol_options_set_tls_server_name(tlsOpts.securityProtocolOptions, cStr)
        }
        sec_protocol_options_set_min_tls_protocol_version(tlsOpts.securityProtocolOptions, .TLSv12)
        let params = NWParameters(tls: tlsOpts, tcp: NWProtocolTCP.Options())
        let conn = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: params)
        let startNs = DispatchTime.now().uptimeNanoseconds

        return await withCheckedContinuation { continuation in
            let box = ProbeOnceBox(conn: conn, continuation: continuation)

            let timer = DispatchSource.makeTimerSource(queue: probeQueue)
            timer.schedule(deadline: .now() + .milliseconds(timeoutMs))
            timer.setEventHandler {
                timer.cancel()
                box.finish(nil)
            }
            timer.resume()

            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    timer.cancel()
                    let ms = Int((DispatchTime.now().uptimeNanoseconds - startNs) / 1_000_000)
                    box.finish(max(1, ms))
                case .failed(_), .cancelled:
                    timer.cancel()
                    box.finish(nil)
                default:
                    break
                }
            }
            conn.start(queue: probeQueue)
        }
    }

    private static func probeTcpRtt(host: String, port: Int, timeoutMs: Int32) -> Int? {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        var res: UnsafeMutablePointer<addrinfo>?
        let portStr = String(port)
        guard getaddrinfo(host, portStr, &hints, &res) == 0, let firstAddr = res else {
            return nil
        }
        defer { freeaddrinfo(firstAddr) }

        var ptr: UnsafeMutablePointer<addrinfo>? = firstAddr
        while let ai = ptr {
            let fd = Darwin.socket(ai.pointee.ai_family, ai.pointee.ai_socktype, ai.pointee.ai_protocol)
            if fd < 0 {
                ptr = ai.pointee.ai_next
                continue
            }
            defer { Darwin.close(fd) }

            let flags = fcntl(fd, F_GETFL, 0)
            _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)

            let start = DispatchTime.now().uptimeNanoseconds
            let rc = Darwin.connect(fd, ai.pointee.ai_addr, ai.pointee.ai_addrlen)
            if rc == 0 {
                let elapsed = Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
                return max(1, elapsed)
            }
            if errno == EINPROGRESS {
                var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
                let prc = Darwin.poll(&pfd, 1, timeoutMs)
                if prc > 0 && (pfd.revents & Int16(POLLOUT)) != 0 {
                    var soErr: Int32 = 0
                    var soLen = socklen_t(MemoryLayout<Int32>.size)
                    if getsockopt(fd, SOL_SOCKET, SO_ERROR, &soErr, &soLen) == 0 && soErr == 0 {
                        let elapsed = Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
                        return max(1, elapsed)
                    }
                }
            }
            ptr = ai.pointee.ai_next
        }
        return nil
    }

    // MARK: - YAML Proxy Block Scanner & Rewriter

    private struct ProxySlice {
        let startLine: Int
        let endLine: Int          // exclusive
        let indent: Int
        let isFlowStyle: Bool
        let name: String
        let type: String
        let server: String
        let network: String
        let tls: Bool
        let hasReality: Bool
        let sni: String?
        let hasWsHost: Bool

        var isCdnEligible: Bool {
            guard !hasReality else { return false }
            let lowerType = type.lowercased()
            guard ["vless", "vmess", "trojan"].contains(lowerType) else { return false }
            let isTls = tls || lowerType == "trojan"
            guard isTls else { return false }
            return ["ws", "grpc", "h2", "httpupgrade"].contains(network.lowercased())
        }
    }

    static func scanYamlCdnNodes(_ yaml: String) -> [CdnNodeSummary] {
        let lines = yaml.components(separatedBy: .newlines)
        let slices = extractProxySlices(lines)
        return slices.filter(\.isCdnEligible).map {
            CdnNodeSummary(
                name: $0.name,
                type: $0.type.uppercased(),
                server: $0.server,
                network: $0.network.uppercased(),
                sni: $0.sni
            )
        }
    }

    /// Replaces `server` of matching CDN-eligible nodes in a Mihomo YAML while preserving SNI / Host.
    static func applyPreferredServerToYaml(
        _ yaml: String,
        preferredHost: String,
        targetNodeName: String? = nil
    ) -> (yaml: String, replacedCount: Int) {
        let lines = yaml.components(separatedBy: .newlines)
        let slices = extractProxySlices(lines)
        let matching = slices.filter { slice in
            slice.isCdnEligible && (targetNodeName == nil || slice.name == targetNodeName)
        }
        guard !matching.isEmpty else { return (yaml, 0) }

        var outLines = lines
        // Apply from bottom to top so line indices remain valid
        for slice in matching.reversed() {
            let block = Array(lines[slice.startLine..<slice.endLine])
            let rewritten = rewriteProxyBlock(
                block: block,
                slice: slice,
                newServer: preferredHost,
                newName: nil
            )
            outLines.replaceSubrange(slice.startLine..<slice.endLine, with: rewritten)
        }
        return (outLines.joined(separator: "\n"), matching.count)
    }

    /// Clones a CDN-eligible node across multiple preferred hosts and wires them into a dedicated `CDN-Auto` url-test group.
    static func expandCdnNodeInYaml(
        _ yaml: String,
        targetNodeName: String? = nil,
        preferredHosts: [String],
        groupName: String = preferredGroupName
    ) -> (yaml: String, createdCount: Int) {
        let hosts = preferredHosts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !hosts.isEmpty else { return (yaml, 0) }

        var lines = yaml.components(separatedBy: .newlines)
        let slices = extractProxySlices(lines)
        guard let target = slices.first(where: { slice in
            slice.isCdnEligible && (targetNodeName == nil || slice.name == targetNodeName)
        }) else {
            return (yaml, 0)
        }

        let existingNames = Set(slices.map(\.name))
        let baseBlock = Array(lines[target.startLine..<target.endLine])
        var clonedBlocks: [String] = []
        var clonedNames: [String] = []

        for host in hosts {
            var candidateName = "\(target.name) · \(host)"
            var suffix = 2
            while existingNames.contains(candidateName) || clonedNames.contains(candidateName) {
                candidateName = "\(target.name) · \(host) \(suffix)"
                suffix += 1
            }
            let rewritten = rewriteProxyBlock(
                block: baseBlock,
                slice: target,
                newServer: host,
                newName: candidateName
            )
            clonedBlocks.append(contentsOf: rewritten)
            clonedNames.append(candidateName)
        }

        guard !clonedNames.isEmpty else { return (yaml, 0) }

        // 1. Insert cloned proxy blocks right after the last existing proxy in `proxies:`
        let insertProxyIdx = slices.last?.endLine ?? target.endLine
        lines.insert(contentsOf: clonedBlocks, at: insertProxyIdx)

        // 2. Inject `CDN-Auto` url-test group and add it to the top of the first `select` group
        lines = injectPreferredGroup(lines: lines, groupName: groupName, members: clonedNames)

        return (lines.joined(separator: "\n"), clonedNames.count)
    }

    // MARK: - Internal YAML Parsing & Rewriting

    private static func extractProxySlices(_ lines: [String]) -> [ProxySlice] {
        guard let proxiesHeaderIdx = lines.firstIndex(where: { $0.hasPrefix("proxies:") }) else {
            return []
        }

        var sectionEnd = lines.count
        for i in (proxiesHeaderIdx + 1)..<lines.count {
            let line = lines[i]
            if !line.isEmpty && !line.hasPrefix(" ") && !line.hasPrefix("\t") && !line.hasPrefix("#") && !line.hasPrefix("-") {
                sectionEnd = i
                break
            }
        }

        var itemStarts: [(index: Int, indent: Int)] = []
        var baseIndent: Int? = nil
        for i in (proxiesHeaderIdx + 1)..<sectionEnd {
            let line = lines[i]
            let indent = line.prefix(while: { $0 == " " || $0 == "\t" }).count
            let trimmed = line.dropFirst(indent)
            if trimmed.hasPrefix("- ") {
                if baseIndent == nil { baseIndent = indent }
                if indent == baseIndent {
                    itemStarts.append((i, indent))
                }
            }
        }

        var slices: [ProxySlice] = []
        for (idx, item) in itemStarts.enumerated() {
            let start = item.index
            var end = (idx + 1 < itemStarts.count) ? itemStarts[idx + 1].index : sectionEnd
            while end > start + 1 && lines[end - 1].trimmingCharacters(in: .whitespaces).isEmpty {
                end -= 1
            }
            let block = Array(lines[start..<end])
            if let slice = parseProxySlice(block: block, startLine: start, endLine: end, indent: item.indent) {
                slices.append(slice)
            }
        }
        return slices
    }

    private static func parseProxySlice(
        block: [String],
        startLine: Int,
        endLine: Int,
        indent: Int
    ) -> ProxySlice? {
        guard let first = block.first else { return nil }
        let trimmedFirst = first.trimmingCharacters(in: .whitespaces)
        let isFlow = trimmedFirst.hasPrefix("- {") || trimmedFirst.hasPrefix("-{")

        if isFlow {
            let joined = block.joined(separator: " ")
            let name = extractFlowField(joined, key: "name") ?? ""
            let type = extractFlowField(joined, key: "type") ?? ""
            let server = extractFlowField(joined, key: "server") ?? ""
            let network = extractFlowField(joined, key: "network") ?? "tcp"
            let tlsStr = (extractFlowField(joined, key: "tls") ?? "").lowercased()
            let tls = tlsStr == "true"
            let hasReality = joined.contains("reality-opts:")
            let sni = extractFlowField(joined, key: "servername") ?? extractFlowField(joined, key: "sni")
            let hasWsHost = joined.range(of: #"(?i)\bHost\s*:"#, options: .regularExpression) != nil
            guard !name.isEmpty, !type.isEmpty, !server.isEmpty else { return nil }
            return ProxySlice(
                startLine: startLine,
                endLine: endLine,
                indent: indent,
                isFlowStyle: true,
                name: name,
                type: type,
                server: server,
                network: network,
                tls: tls,
                hasReality: hasReality,
                sni: sni,
                hasWsHost: hasWsHost
            )
        } else {
            var name = ""
            var type = ""
            var server = ""
            var network = "tcp"
            var tls = false
            var hasReality = false
            var sni: String? = nil
            var hasWsHost = false

            for (idx, rawLine) in block.enumerated() {
                var trimmed = rawLine.trimmingCharacters(in: .whitespaces)
                if idx == 0 && trimmed.hasPrefix("- ") {
                    trimmed = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                }
                if trimmed.hasPrefix("#") || trimmed.isEmpty { continue }
                if let colon = trimmed.firstIndex(of: ":") {
                    let key = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces)
                    let val = stripYamlScalar(String(trimmed[trimmed.index(after: colon)...]))
                    switch key {
                    case "name": if name.isEmpty { name = val }
                    case "type": if type.isEmpty { type = val }
                    case "server": if server.isEmpty { server = val }
                    case "network": network = val
                    case "tls": tls = val.lowercased() == "true"
                    case "reality-opts": hasReality = true
                    case "servername", "sni": if sni == nil && !val.isEmpty { sni = val }
                    case "Host", "host": if !val.isEmpty { hasWsHost = true }
                    default: break
                    }
                }
            }
            guard !name.isEmpty, !type.isEmpty, !server.isEmpty else { return nil }
            return ProxySlice(
                startLine: startLine,
                endLine: endLine,
                indent: indent,
                isFlowStyle: false,
                name: name,
                type: type,
                server: server,
                network: network,
                tls: tls,
                hasReality: hasReality,
                sni: sni,
                hasWsHost: hasWsHost
            )
        }
    }

    private static func rewriteProxyBlock(
        block: [String],
        slice: ProxySlice,
        newServer: String,
        newName: String?
    ) -> [String] {
        let sniKey = slice.type.lowercased() == "trojan" ? "sni" : "servername"
        let originServer = slice.server

        if slice.isFlowStyle {
            var joined = block.joined(separator: " ")
            if let newName {
                joined = replaceFlowField(joined, key: "name", newValue: ShareLinkParser.yamlQuote(newName))
            }
            joined = replaceFlowField(joined, key: "server", newValue: ShareLinkParser.yamlQuote(newServer))
            // Ensure SNI is preserved from original server if it wasn't explicitly set
            if slice.sni == nil || slice.sni?.isEmpty == true {
                if let closeIdx = joined.lastIndex(of: "}") {
                    joined.insert(contentsOf: ", \(sniKey): \(ShareLinkParser.yamlQuote(originServer))", at: closeIdx)
                }
            }
            return [joined]
        }

        // Block-style YAML
        let fieldIndent = String(repeating: " ", count: slice.indent + 2)
        var out: [String] = []
        var insertedSni = slice.sni != nil && !(slice.sni?.isEmpty ?? true)
        var replacedServer = false
        var replacedName = newName == nil

        for (idx, line) in block.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let isFirst = idx == 0
            let effective = isFirst && trimmed.hasPrefix("- ")
                ? String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                : trimmed
            let prefix = isFirst && trimmed.hasPrefix("- ")
                ? String(repeating: " ", count: slice.indent) + "- "
                : String(line.prefix(while: { $0 == " " || $0 == "\t" }))

            if !replacedName, let newName, effective.hasPrefix("name:") {
                out.append("\(prefix)name: \(ShareLinkParser.yamlQuote(newName))")
                replacedName = true
            } else if !replacedServer && effective.hasPrefix("server:") {
                out.append("\(prefix)server: \(ShareLinkParser.yamlQuote(newServer))")
                replacedServer = true
                if !insertedSni {
                    out.append("\(fieldIndent)\(sniKey): \(ShareLinkParser.yamlQuote(originServer))")
                    insertedSni = true
                }
            } else {
                out.append(line)
            }
        }
        return out
    }

    private static func injectPreferredGroup(
        lines: [String],
        groupName: String,
        members: [String]
    ) -> [String] {
        var result = lines
        guard let groupsHeaderIdx = result.firstIndex(where: { $0.hasPrefix("proxy-groups:") }) else {
            return result
        }

        // Find the end of proxy-groups section
        var sectionEnd = result.count
        for i in (groupsHeaderIdx + 1)..<result.count {
            let line = result[i]
            if !line.isEmpty && !line.hasPrefix(" ") && !line.hasPrefix("\t") && !line.hasPrefix("#") && !line.hasPrefix("-") {
                sectionEnd = i
                break
            }
        }

        // Insert `groupName` into the first `proxies:` list inside proxy-groups (typically PROXY)
        var addedToFirstGroup = false
        for i in (groupsHeaderIdx + 1)..<sectionEnd {
            let trimmed = result[i].trimmingCharacters(in: .whitespaces)
            if trimmed == "proxies:" {
                let indent = result[i].prefix(while: { $0 == " " || $0 == "\t" }).count
                let memberIndent = String(repeating: " ", count: indent + 2)
                result.insert("\(memberIndent)- \(ShareLinkParser.yamlQuote(groupName))", at: i + 1)
                sectionEnd += 1
                addedToFirstGroup = true
                break
            }
        }
        _ = addedToFirstGroup

        // Append the new `url-test` group block at the end of `proxy-groups:`
        var groupBlock: [String] = [
            "  - name: \(ShareLinkParser.yamlQuote(groupName))",
            "    type: url-test",
            "    url: http://www.gstatic.com/generate_204",
            "    interval: 300",
            "    tolerance: 50",
            "    proxies:",
        ]
        for m in members {
            groupBlock.append("      - \(ShareLinkParser.yamlQuote(m))")
        }
        result.insert(contentsOf: groupBlock, at: sectionEnd)
        return result
    }

    private static func extractFlowField(_ flow: String, key: String) -> String? {
        let pattern = #"(?:^|[{,\s])"# + NSRegularExpression.escapedPattern(for: key) + #"\s*:\s*(\"[^\"]*\"|'[^']*'|[^,}\]]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: flow, range: NSRange(flow.startIndex..., in: flow)),
              let r = Range(match.range(at: 1), in: flow) else {
            return nil
        }
        return stripYamlScalar(String(flow[r]))
    }

    private static func replaceFlowField(_ flow: String, key: String, newValue: String) -> String {
        let pattern = #"((?:^|[{,\s])"# + NSRegularExpression.escapedPattern(for: key) + #"\s*:\s*)(\"[^\"]*\"|'[^']*'|[^,}\]]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: flow, range: NSRange(flow.startIndex..., in: flow)),
              let prefixR = Range(match.range(at: 1), in: flow),
              let fullR = Range(match.range(at: 0), in: flow) else {
            return flow
        }
        var out = flow
        out.replaceSubrange(fullR, with: "\(flow[prefixR])\(newValue)")
        return out
    }

    private static func stripYamlScalar(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("\"") && s.hasSuffix("\"") && s.count >= 2 {
            s = String(s.dropFirst().dropLast())
                .replacingOccurrences(of: "\\\"", with: "\"")
                .replacingOccurrences(of: "\\\\", with: "\\")
            return s
        }
        if s.hasPrefix("'") && s.hasSuffix("'") && s.count >= 2 {
            return String(s.dropFirst().dropLast())
        }
        if let hash = s.range(of: " #") {
            s = String(s[..<hash.lowerBound]).trimmingCharacters(in: .whitespaces)
        }
        return s
    }
}
