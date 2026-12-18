import Foundation

/// Structured representation of a proxy node parsed from v2rayN / Clash share links.
struct ParsedProxyNode: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var type: String           // vless, vmess, trojan, ss, hysteria2, tuic, socks5
    var server: String
    var originalServer: String // preserved for one-click restore after CDN optimization
    var port: Int
    var rawUri: String

    // Auth / credentials
    var uuid: String?
    var password: String?
    var cipher: String?
    var alterId: Int?
    var flow: String?

    // TLS / Reality
    var tls: Bool = false
    var servername: String?    // SNI (for vless/vmess/hysteria2/tuic -> servername/sni)
    var skipCertVerify: Bool = false
    var clientFingerprint: String?
    var alpn: [String]?
    var realityPublicKey: String?
    var realityShortId: String?

    // Transport
    var network: String?       // tcp, ws, grpc, h2, httpupgrade
    var wsPath: String?
    var wsHost: String?
    var maxEarlyData: Int?
    var earlyDataHeaderName: String?
    var grpcServiceName: String?

    // Protocol extras
    var obfs: String?
    var obfsPassword: String?
    var mport: String?
    var congestionController: String?
    var udpRelayMode: String?
    var plugin: String?
    var pluginOpts: [String: String]?

    /// True when this node uses TLS + CDN-friendly transport (WS/gRPC/H2/HTTPUpgrade) and NOT Reality.
    var isCdnEligible: Bool {
        guard realityPublicKey == nil else { return false }
        let isTlsCapable = tls || type == "trojan"
        guard isTlsCapable else { return false }
        let net = (network ?? "tcp").lowercased()
        return ["ws", "grpc", "h2", "httpupgrade"].contains(net)
    }

    var isCdnOptimized: Bool {
        !originalServer.isEmpty && server != originalServer
    }

    /// Returns a copy whose `server` is replaced with `preferredHost`, guaranteeing SNI & WS Host stay pinned to the real origin domain.
    func applyingPreferredServer(_ preferredHost: String, renamedTo customName: String? = nil) -> ParsedProxyNode {
        var copy = self
        let origin = originalServer.isEmpty ? server : originalServer
        copy.originalServer = origin
        if copy.servername == nil || copy.servername?.isEmpty == true {
            copy.servername = origin
        }
        let net = (copy.network ?? "").lowercased()
        if (net == "ws" || net == "httpupgrade") && (copy.wsHost == nil || copy.wsHost?.isEmpty == true) {
            copy.wsHost = copy.servername ?? origin
        }
        copy.server = preferredHost
        if let customName {
            copy.name = customName
        }
        return copy
    }

    func restoringOriginalServer() -> ParsedProxyNode {
        var copy = self
        if !copy.originalServer.isEmpty {
            copy.server = copy.originalServer
        }
        return copy
    }
}

enum ShareLinkParser {
    static let supportedSchemes = [
        "vless://", "vmess://", "trojan://", "ss://",
        "hysteria2://", "hy2://", "tuic://", "socks://", "socks5://"
    ]

    /// Detects whether arbitrary pasted text contains direct share links (plain or Base64-encoded).
    static func looksLikeShareLinks(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let lower = trimmed.lowercased()
        if supportedSchemes.contains(where: { lower.contains($0) }) {
            return true
        }
        if !lower.hasPrefix("http://") && !lower.hasPrefix("https://")
            && !lower.hasPrefix("clash://") && !lower.hasPrefix("clashmeta://")
            && !trimmed.contains("proxies:") {
            if let decoded = decodeBase64Flexible(trimmed) {
                let dLower = decoded.lowercased()
                return supportedSchemes.contains(where: { dLower.contains($0) })
            }
        }
        return false
    }

    /// Parses one or more share links (plain lines or Base64 subscription payload).
    static func parseMany(_ raw: String) -> [ParsedProxyNode] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let text: String
        let lower = trimmed.lowercased()
        if supportedSchemes.contains(where: { lower.contains($0) }) {
            text = trimmed
        } else if let decoded = decodeBase64Flexible(trimmed) {
            text = decoded
        } else {
            return []
        }

        var nodes: [ParsedProxyNode] = []
        let lines = text.components(separatedBy: .newlines)
        for line in lines {
            let item = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !item.isEmpty else { continue }
            if let node = parseSingle(item) {
                nodes.append(node)
            }
        }
        return deduplicateNames(nodes)
    }

    static func parseSingle(_ raw: String) -> ParsedProxyNode? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if lower.hasPrefix("vless://") { return parseVless(trimmed) }
        if lower.hasPrefix("vmess://") { return parseVmess(trimmed) }
        if lower.hasPrefix("trojan://") { return parseTrojan(trimmed) }
        if lower.hasPrefix("ss://") { return parseShadowsocks(trimmed) }
        if lower.hasPrefix("hysteria2://") || lower.hasPrefix("hy2://") { return parseHysteria2(trimmed) }
        if lower.hasPrefix("tuic://") { return parseTuic(trimmed) }
        if lower.hasPrefix("socks://") || lower.hasPrefix("socks5://") { return parseSocks(trimmed) }
        return nil
    }

    // MARK: - Protocol Parsers

    private static func parseVless(_ uri: String) -> ParsedProxyNode? {
        guard let comps = URLComponents(string: sanitizeUriForComponents(uri)),
              let host = comps.host, !host.isEmpty,
              let uuid = comps.user?.removingPercentEncoding, !uuid.isEmpty else {
            return nil
        }
        let port = comps.port ?? 443
        let q = queryDict(comps)
        let name = cleanFragment(comps.fragment) ?? "VLESS \(host)"

        let security = (q["security"] ?? "").lowercased()
        let isReality = security == "reality"
        let isTls = security == "tls" || isReality || port == 443 && security != "none" && !security.isEmpty

        var net = (q["type"] ?? "tcp").lowercased()
        if net == "websocket" { net = "ws" }
        if net == "xhttp" || net == "splithttp" { net = "httpupgrade" }

        let (wsPath, earlyData) = extractEarlyData(from: q["path"])
        let sni = nonEmpty(q["sni"]) ?? nonEmpty(q["servername"]) ?? nonEmpty(q["peer"])
        let wsHost = nonEmpty(q["host"]) ?? sni
        let flow = nonEmpty(q["flow"])
        let fp = nonEmpty(q["fp"]) ?? (isReality ? "chrome" : nil)
        let alpn = splitComma(q["alpn"])
        let skipVerify = isTruthy(q["allowinsecure"]) || isTruthy(q["insecure"]) || isTruthy(q["skip-cert-verify"])

        return ParsedProxyNode(
            id: UUID().uuidString,
            name: name,
            type: "vless",
            server: host,
            originalServer: host,
            port: port,
            rawUri: uri,
            uuid: uuid,
            flow: flow,
            tls: isTls,
            servername: sni,
            skipCertVerify: skipVerify,
            clientFingerprint: fp,
            alpn: alpn,
            realityPublicKey: isReality ? nonEmpty(q["pbk"]) : nil,
            realityShortId: isReality ? nonEmpty(q["sid"]) : nil,
            network: net == "tcp" ? nil : net,
            wsPath: (net == "ws" || net == "httpupgrade") ? (wsPath ?? "/") : nil,
            wsHost: (net == "ws" || net == "httpupgrade") ? wsHost : nil,
            maxEarlyData: earlyData,
            earlyDataHeaderName: earlyData != nil ? "Sec-WebSocket-Protocol" : nil,
            grpcServiceName: net == "grpc" ? (nonEmpty(q["servicename"]) ?? nonEmpty(q["path"])) : nil
        )
    }

    private static func parseVmess(_ uri: String) -> ParsedProxyNode? {
        let payload = String(uri.dropFirst("vmess://".count))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let decoded = decodeBase64Flexible(payload),
              let data = decoded.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        func str(_ key: String) -> String? {
            if let s = json[key] as? String { return nonEmpty(s) }
            if let n = json[key] as? NSNumber { return n.stringValue }
            return nil
        }

        guard let host = str("add"), let uuid = str("id") else { return nil }
        let port = Int(str("port") ?? "") ?? 443
        let aid = Int(str("aid") ?? "0") ?? 0
        let cipher = str("scy") ?? "auto"
        let name = str("ps") ?? "VMess \(host)"
        let tlsStr = (str("tls") ?? "").lowercased()
        let isTls = tlsStr == "tls" || tlsStr == "1" || tlsStr == "true"

        var net = (str("net") ?? "tcp").lowercased()
        if net == "websocket" { net = "ws" }
        let (wsPath, earlyData) = extractEarlyData(from: str("path"))
        let sni = str("sni") ?? str("host")
        let wsHost = str("host") ?? sni
        let fp = str("fp")
        let alpn = splitComma(str("alpn"))
        let skipVerify = isTruthy(str("allowInsecure")) || isTruthy(str("skip-cert-verify"))

        return ParsedProxyNode(
            id: UUID().uuidString,
            name: name,
            type: "vmess",
            server: host,
            originalServer: host,
            port: port,
            rawUri: uri,
            uuid: uuid,
            cipher: cipher,
            alterId: aid,
            tls: isTls,
            servername: sni,
            skipCertVerify: skipVerify,
            clientFingerprint: fp,
            alpn: alpn,
            network: net == "tcp" ? nil : net,
            wsPath: (net == "ws" || net == "httpupgrade" || net == "h2") ? (wsPath ?? "/") : nil,
            wsHost: (net == "ws" || net == "httpupgrade" || net == "h2") ? wsHost : nil,
            maxEarlyData: earlyData,
            earlyDataHeaderName: earlyData != nil ? "Sec-WebSocket-Protocol" : nil,
            grpcServiceName: net == "grpc" ? str("path") : nil
        )
    }

    private static func parseTrojan(_ uri: String) -> ParsedProxyNode? {
        guard let comps = URLComponents(string: sanitizeUriForComponents(uri)),
              let host = comps.host, !host.isEmpty,
              let password = comps.user?.removingPercentEncoding, !password.isEmpty else {
            return nil
        }
        let port = comps.port ?? 443
        let q = queryDict(comps)
        let name = cleanFragment(comps.fragment) ?? "Trojan \(host)"

        var net = (q["type"] ?? "tcp").lowercased()
        if net == "websocket" { net = "ws" }
        let (wsPath, earlyData) = extractEarlyData(from: q["path"])
        let sni = nonEmpty(q["sni"]) ?? nonEmpty(q["peer"]) ?? nonEmpty(q["host"])
        let wsHost = nonEmpty(q["host"]) ?? sni
        let fp = nonEmpty(q["fp"])
        let alpn = splitComma(q["alpn"])
        let skipVerify = isTruthy(q["allowinsecure"]) || isTruthy(q["insecure"]) || isTruthy(q["skip-cert-verify"])

        return ParsedProxyNode(
            id: UUID().uuidString,
            name: name,
            type: "trojan",
            server: host,
            originalServer: host,
            port: port,
            rawUri: uri,
            password: password,
            tls: true,
            servername: sni,
            skipCertVerify: skipVerify,
            clientFingerprint: fp,
            alpn: alpn,
            network: net == "tcp" ? nil : net,
            wsPath: (net == "ws" || net == "httpupgrade") ? (wsPath ?? "/") : nil,
            wsHost: (net == "ws" || net == "httpupgrade") ? wsHost : nil,
            maxEarlyData: earlyData,
            earlyDataHeaderName: earlyData != nil ? "Sec-WebSocket-Protocol" : nil,
            grpcServiceName: net == "grpc" ? (nonEmpty(q["servicename"]) ?? nonEmpty(q["path"])) : nil
        )
    }

    private static func parseShadowsocks(_ uri: String) -> ParsedProxyNode? {
        let rest = String(uri.dropFirst("ss://".count))
        let fragParts = rest.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        let bodyAndQuery = String(fragParts[0])
        let fragment = fragParts.count > 1 ? cleanFragment(String(fragParts[1])) : nil

        let queryParts = bodyAndQuery.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let mainPart = String(queryParts[0])
        let queryStr = queryParts.count > 1 ? String(queryParts[1]) : ""

        let method: String
        let password: String
        let host: String
        let port: Int

        if let atIdx = mainPart.lastIndex(of: "@") {
            // SIP002: base64(method:password)@host:port OR method:password@host:port
            let userInfoRaw = String(mainPart[..<atIdx])
            let hostPortRaw = String(mainPart[mainPart.index(after: atIdx)...])
            let userInfo: String = {
                if userInfoRaw.contains(":") {
                    return userInfoRaw.removingPercentEncoding ?? userInfoRaw
                }
                return decodeBase64Flexible(userInfoRaw) ?? userInfoRaw
            }()
            guard let colon = userInfo.firstIndex(of: ":") else { return nil }
            method = String(userInfo[..<colon])
            password = String(userInfo[userInfo.index(after: colon)...])
            guard let hp = splitHostPort(hostPortRaw) else { return nil }
            host = hp.host
            port = hp.port
        } else {
            // Legacy: ss://base64(method:password@host:port)
            guard let decoded = decodeBase64Flexible(mainPart),
                  let atIdx = decoded.lastIndex(of: "@") else {
                return nil
            }
            let userInfo = String(decoded[..<atIdx])
            let hostPortRaw = String(decoded[decoded.index(after: atIdx)...])
            guard let colon = userInfo.firstIndex(of: ":") else { return nil }
            method = String(userInfo[..<colon])
            password = String(userInfo[userInfo.index(after: colon)...])
            guard let hp = splitHostPort(hostPortRaw) else { return nil }
            host = hp.host
            port = hp.port
        }

        guard !method.isEmpty, !host.isEmpty else { return nil }
        let name = fragment ?? "SS \(host)"

        // Optional SIP003 plugin parsing (obfs-local)
        var pluginName: String? = nil
        var pluginOpts: [String: String]? = nil
        if !queryStr.isEmpty, let comps = URLComponents(string: "http://x?\(queryStr)") {
            let q = queryDict(comps)
            if let pluginRaw = q["plugin"]?.removingPercentEncoding {
                let segs = pluginRaw.split(separator: ";")
                if let pFirst = segs.first {
                    let pStr = String(pFirst)
                    if pStr.contains("obfs") {
                        pluginName = "obfs"
                        var opts: [String: String] = [:]
                        for seg in segs.dropFirst() {
                            let kv = seg.split(separator: "=", maxSplits: 1)
                            if kv.count == 2 {
                                let k = String(kv[0])
                                let v = String(kv[1])
                                if k == "obfs" { opts["mode"] = v }
                                else if k == "obfs-host" { opts["host"] = v }
                            }
                        }
                        if !opts.isEmpty { pluginOpts = opts }
                    }
                }
            }
        }

        return ParsedProxyNode(
            id: UUID().uuidString,
            name: name,
            type: "ss",
            server: host,
            originalServer: host,
            port: port,
            rawUri: uri,
            password: password,
            cipher: method,
            plugin: pluginName,
            pluginOpts: pluginOpts
        )
    }

    private static func parseHysteria2(_ uri: String) -> ParsedProxyNode? {
        let normalized = uri.lowercased().hasPrefix("hy2://")
            ? "hysteria2://" + uri.dropFirst("hy2://".count)
            : uri
        guard let comps = URLComponents(string: sanitizeUriForComponents(normalized)),
              let host = comps.host, !host.isEmpty else {
            return nil
        }
        let port = comps.port ?? 443
        let password = comps.user?.removingPercentEncoding ?? ""
        let q = queryDict(comps)
        let name = cleanFragment(comps.fragment) ?? "HY2 \(host)"
        let sni = nonEmpty(q["sni"]) ?? nonEmpty(q["peer"])
        let skipVerify = isTruthy(q["insecure"]) || isTruthy(q["allowinsecure"]) || isTruthy(q["skip-cert-verify"])
        let alpn = splitComma(q["alpn"])
        let obfs = nonEmpty(q["obfs"])
        let obfsPass = nonEmpty(q["obfs-password"])
        let mport = nonEmpty(q["mport"])

        return ParsedProxyNode(
            id: UUID().uuidString,
            name: name,
            type: "hysteria2",
            server: host,
            originalServer: host,
            port: port,
            rawUri: uri,
            password: password,
            tls: true,
            servername: sni,
            skipCertVerify: skipVerify,
            alpn: alpn,
            obfs: obfs,
            obfsPassword: obfsPass,
            mport: mport
        )
    }

    private static func parseTuic(_ uri: String) -> ParsedProxyNode? {
        guard let comps = URLComponents(string: sanitizeUriForComponents(uri)),
              let host = comps.host, !host.isEmpty,
              let uuid = comps.user?.removingPercentEncoding, !uuid.isEmpty else {
            return nil
        }
        let port = comps.port ?? 443
        let password = comps.password?.removingPercentEncoding ?? ""
        let q = queryDict(comps)
        let name = cleanFragment(comps.fragment) ?? "TUIC \(host)"
        let sni = nonEmpty(q["sni"])
        let alpn = splitComma(q["alpn"])
        let skipVerify = isTruthy(q["allow_insecure"]) || isTruthy(q["insecure"]) || isTruthy(q["allowinsecure"])

        return ParsedProxyNode(
            id: UUID().uuidString,
            name: name,
            type: "tuic",
            server: host,
            originalServer: host,
            port: port,
            rawUri: uri,
            uuid: uuid,
            password: password,
            tls: true,
            servername: sni,
            skipCertVerify: skipVerify,
            alpn: alpn,
            congestionController: nonEmpty(q["congestion_control"]) ?? "bbr",
            udpRelayMode: nonEmpty(q["udp_relay_mode"]) ?? "native"
        )
    }

    private static func parseSocks(_ uri: String) -> ParsedProxyNode? {
        guard let comps = URLComponents(string: sanitizeUriForComponents(uri)),
              let host = comps.host, !host.isEmpty else {
            return nil
        }
        let port = comps.port ?? 1080
        let name = cleanFragment(comps.fragment) ?? "SOCKS5 \(host)"
        return ParsedProxyNode(
            id: UUID().uuidString,
            name: name,
            type: "socks5",
            server: host,
            originalServer: host,
            port: port,
            rawUri: uri,
            uuid: comps.user?.removingPercentEncoding,
            password: comps.password?.removingPercentEncoding
        )
    }

    // MARK: - Mihomo YAML Synthesis

    /// Synthesizes a complete, valid Mihomo v1.19 YAML document from parsed nodes with smart CN-direct rules & auto-select group.
    static func synthesizeMihomoYaml(
        nodes rawNodes: [ParsedProxyNode],
        extraAutoGroupName: String? = nil,
        extraAutoGroupMembers: [String] = []
    ) -> String {
        let nodes = deduplicateNames(rawNodes)
        var lines: [String] = [
            "mixed-port: 7890",
            "allow-lan: false",
            "mode: rule",
            "log-level: info",
            "",
            "proxies:",
        ]

        if nodes.isEmpty {
            lines[lines.count - 1] = "proxies: []"
        } else {
            for node in nodes {
                lines.append(contentsOf: renderProxyYamlBlock(node))
            }
        }

        let allNames = nodes.map(\.name)
        lines.append("")
        lines.append("proxy-groups:")

        // Primary manual selector group
        lines.append("  - name: PROXY")
        lines.append("    type: select")
        lines.append("    proxies:")
        if let extraAutoGroupName, !extraAutoGroupMembers.isEmpty {
            lines.append("      - \(yamlQuote(extraAutoGroupName))")
        }
        if !allNames.isEmpty {
            lines.append("      - Auto")
        }
        for name in allNames {
            lines.append("      - \(yamlQuote(name))")
        }
        lines.append("      - DIRECT")

        // Optional dedicated CDN preferred auto-test group
        if let extraAutoGroupName, !extraAutoGroupMembers.isEmpty {
            lines.append("")
            lines.append("  - name: \(yamlQuote(extraAutoGroupName))")
            lines.append("    type: url-test")
            lines.append("    url: http://www.gstatic.com/generate_204")
            lines.append("    interval: 300")
            lines.append("    tolerance: 50")
            lines.append("    proxies:")
            for member in extraAutoGroupMembers {
                lines.append("      - \(yamlQuote(member))")
            }
        }

        // Auto url-test group
        if !allNames.isEmpty {
            lines.append("")
            lines.append("  - name: Auto")
            lines.append("    type: url-test")
            lines.append("    url: http://www.gstatic.com/generate_204")
            lines.append("    interval: 300")
            lines.append("    tolerance: 50")
            lines.append("    proxies:")
            for name in allNames {
                lines.append("      - \(yamlQuote(name))")
            }
        }

        lines.append("")
        lines.append("rules:")
        lines.append("  - DOMAIN-SUFFIX,localhost,DIRECT")
        lines.append("  - IP-CIDR,127.0.0.0/8,DIRECT,no-resolve")
        lines.append("  - IP-CIDR,10.0.0.0/8,DIRECT,no-resolve")
        lines.append("  - IP-CIDR,172.16.0.0/12,DIRECT,no-resolve")
        lines.append("  - IP-CIDR,192.168.0.0/16,DIRECT,no-resolve")
        lines.append("  - GEOSITE,private,DIRECT")
        lines.append("  - GEOSITE,cn,DIRECT")
        lines.append("  - GEOIP,CN,DIRECT,no-resolve")
        lines.append("  - MATCH,PROXY")
        lines.append("")
        return lines.joined(separator: "\n")
    }

    static func renderProxyYamlBlock(_ node: ParsedProxyNode) -> [String] {
        var out: [String] = []
        out.append("  - name: \(yamlQuote(node.name))")
        out.append("    type: \(node.type)")
        out.append("    server: \(yamlQuote(node.server))")
        out.append("    port: \(node.port)")

        switch node.type {
        case "vless":
            if let uuid = node.uuid { out.append("    uuid: \(yamlQuote(uuid))") }
            out.append("    udp: true")
            if node.tls { out.append("    tls: true") }
            if let flow = node.flow, !flow.isEmpty { out.append("    flow: \(yamlQuote(flow))") }
            if let sni = node.servername, !sni.isEmpty { out.append("    servername: \(yamlQuote(sni))") }
            if let fp = node.clientFingerprint, !fp.isEmpty { out.append("    client-fingerprint: \(yamlQuote(fp))") }
            if node.skipCertVerify { out.append("    skip-cert-verify: true") }
            if let alpn = node.alpn, !alpn.isEmpty {
                out.append("    alpn:")
                for a in alpn { out.append("      - \(yamlQuote(a))") }
            }
            if let pbk = node.realityPublicKey, !pbk.isEmpty {
                out.append("    reality-opts:")
                out.append("      public-key: \(yamlQuote(pbk))")
                if let sid = node.realityShortId, !sid.isEmpty {
                    out.append("      short-id: \(yamlQuote(sid))")
                }
            }
            appendTransport(node, to: &out)

        case "vmess":
            if let uuid = node.uuid { out.append("    uuid: \(yamlQuote(uuid))") }
            out.append("    alterId: \(node.alterId ?? 0)")
            out.append("    cipher: \(yamlQuote(node.cipher ?? "auto"))")
            out.append("    udp: true")
            if node.tls { out.append("    tls: true") }
            if let sni = node.servername, !sni.isEmpty { out.append("    servername: \(yamlQuote(sni))") }
            if let fp = node.clientFingerprint, !fp.isEmpty { out.append("    client-fingerprint: \(yamlQuote(fp))") }
            if node.skipCertVerify { out.append("    skip-cert-verify: true") }
            if let alpn = node.alpn, !alpn.isEmpty {
                out.append("    alpn:")
                for a in alpn { out.append("      - \(yamlQuote(a))") }
            }
            appendTransport(node, to: &out)

        case "trojan":
            if let pwd = node.password { out.append("    password: \(yamlQuote(pwd))") }
            out.append("    udp: true")
            if let sni = node.servername, !sni.isEmpty { out.append("    sni: \(yamlQuote(sni))") }
            if let fp = node.clientFingerprint, !fp.isEmpty { out.append("    client-fingerprint: \(yamlQuote(fp))") }
            if node.skipCertVerify { out.append("    skip-cert-verify: true") }
            if let alpn = node.alpn, !alpn.isEmpty {
                out.append("    alpn:")
                for a in alpn { out.append("      - \(yamlQuote(a))") }
            }
            appendTransport(node, to: &out)

        case "ss":
            out.append("    cipher: \(yamlQuote(node.cipher ?? "aes-256-gcm"))")
            out.append("    password: \(yamlQuote(node.password ?? ""))")
            out.append("    udp: true")
            if let plugin = node.plugin, !plugin.isEmpty {
                out.append("    plugin: \(yamlQuote(plugin))")
                if let opts = node.pluginOpts, !opts.isEmpty {
                    out.append("    plugin-opts:")
                    for (k, v) in opts.sorted(by: { $0.key < $1.key }) {
                        out.append("      \(k): \(yamlQuote(v))")
                    }
                }
            }

        case "hysteria2":
            out.append("    password: \(yamlQuote(node.password ?? ""))")
            if let sni = node.servername, !sni.isEmpty { out.append("    sni: \(yamlQuote(sni))") }
            if node.skipCertVerify { out.append("    skip-cert-verify: true") }
            if let alpn = node.alpn, !alpn.isEmpty {
                out.append("    alpn:")
                for a in alpn { out.append("      - \(yamlQuote(a))") }
            }
            if let obfs = node.obfs, !obfs.isEmpty {
                out.append("    obfs: \(yamlQuote(obfs))")
                if let op = node.obfsPassword, !op.isEmpty {
                    out.append("    obfs-password: \(yamlQuote(op))")
                }
            }
            if let mport = node.mport, !mport.isEmpty {
                out.append("    ports: \(yamlQuote(mport))")
            }

        case "tuic":
            if let uuid = node.uuid { out.append("    uuid: \(yamlQuote(uuid))") }
            out.append("    password: \(yamlQuote(node.password ?? ""))")
            if let sni = node.servername, !sni.isEmpty { out.append("    sni: \(yamlQuote(sni))") }
            if node.skipCertVerify { out.append("    skip-cert-verify: true") }
            if let cc = node.congestionController { out.append("    congestion-controller: \(yamlQuote(cc))") }
            if let ur = node.udpRelayMode { out.append("    udp-relay-mode: \(yamlQuote(ur))") }
            if let alpn = node.alpn, !alpn.isEmpty {
                out.append("    alpn:")
                for a in alpn { out.append("      - \(yamlQuote(a))") }
            }

        case "socks5":
            out.append("    udp: true")
            if let u = node.uuid, !u.isEmpty { out.append("    username: \(yamlQuote(u))") }
            if let p = node.password, !p.isEmpty { out.append("    password: \(yamlQuote(p))") }

        default:
            break
        }
        return out
    }

    private static func appendTransport(_ node: ParsedProxyNode, to out: inout [String]) {
        guard let net = node.network?.lowercased(), !net.isEmpty, net != "tcp" else { return }
        switch net {
        case "ws", "httpupgrade":
            out.append("    network: ws")
            out.append("    ws-opts:")
            out.append("      path: \(yamlQuote(node.wsPath ?? "/"))")
            if net == "httpupgrade" {
                out.append("      v2ray-http-upgrade: true")
            }
            if let ed = node.maxEarlyData, ed > 0 {
                out.append("      max-early-data: \(ed)")
                out.append("      early-data-header-name: \(yamlQuote(node.earlyDataHeaderName ?? "Sec-WebSocket-Protocol"))")
            }
            if let host = node.wsHost, !host.isEmpty {
                out.append("      headers:")
                out.append("        Host: \(yamlQuote(host))")
            }
        case "grpc":
            out.append("    network: grpc")
            if let svc = node.grpcServiceName, !svc.isEmpty {
                out.append("    grpc-opts:")
                out.append("      grpc-service-name: \(yamlQuote(svc))")
            }
        case "h2":
            out.append("    network: h2")
            out.append("    h2-opts:")
            if let host = node.wsHost, !host.isEmpty {
                out.append("      host:")
                out.append("        - \(yamlQuote(host))")
            }
            out.append("      path: \(yamlQuote(node.wsPath ?? "/"))")
        default:
            break
        }
    }

    static func deduplicateNames(_ nodes: [ParsedProxyNode]) -> [ParsedProxyNode] {
        var counts: [String: Int] = [:]
        return nodes.map { node in
            var copy = node
            let base = node.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let safeBase = base.isEmpty ? node.type.uppercased() : base
            if let prev = counts[safeBase] {
                let next = prev + 1
                counts[safeBase] = next
                copy.name = "\(safeBase) \(next)"
            } else {
                counts[safeBase] = 1
                copy.name = safeBase
            }
            return copy
        }
    }

    static func yamlQuote(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "")
        return "\"\(escaped)\""
    }

    // MARK: - Helpers

    static func decodeBase64Flexible(_ raw: String) -> String? {
        var s = raw
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = s.count % 4
        if rem > 0 {
            s += String(repeating: "=", count: 4 - rem)
        }
        guard let data = Data(base64Encoded: s),
              let text = String(data: data, encoding: .utf8),
              !text.isEmpty else {
            return nil
        }
        return text
    }

    private static func sanitizeUriForComponents(_ uri: String) -> String {
        // Encode raw spaces or unescaped characters in fragment/query without breaking existing percent escapes
        let parts = uri.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        let base = String(parts[0]).replacingOccurrences(of: " ", with: "%20")
        if parts.count == 2 {
            let frag = String(parts[1])
            let decoded = frag.removingPercentEncoding ?? frag
            let encoded = decoded.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? frag
            return "\(base)#\(encoded)"
        }
        return base
    }

    private static func queryDict(_ comps: URLComponents) -> [String: String] {
        var out: [String: String] = [:]
        for item in comps.queryItems ?? [] {
            out[item.name.lowercased()] = item.value ?? ""
        }
        return out
    }

    private static func cleanFragment(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        let decoded = raw.removingPercentEncoding ?? raw
        let trimmed = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func nonEmpty(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    private static func splitComma(_ raw: String?) -> [String]? {
        guard let raw = nonEmpty(raw) else { return nil }
        let arr = raw.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return arr.isEmpty ? nil : arr
    }

    private static func isTruthy(_ raw: String?) -> Bool {
        guard let r = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return false }
        return r == "1" || r == "true" || r == "yes"
    }

    private static func extractEarlyData(from rawPath: String?) -> (String?, Int?) {
        guard let rawPath = nonEmpty(rawPath) else { return (nil, nil) }
        guard let range = rawPath.range(of: "?ed=") else { return (rawPath, nil) }
        let clean = String(rawPath[..<range.lowerBound])
        let rest = String(rawPath[range.upperBound...])
        let numStr = rest.prefix(while: \.isNumber)
        let ed = Int(numStr)
        return (clean.isEmpty ? "/" : clean, ed)
    }

    private static func splitHostPort(_ raw: String) -> (host: String, port: Int)? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("["), let close = s.firstIndex(of: "]") {
            let host = String(s[s.index(after: s.startIndex)..<close])
            let after = s[s.index(after: close)...]
            if after.hasPrefix(":"), let port = Int(after.dropFirst()) {
                return (host, port)
            }
            return nil
        }
        guard let colon = s.lastIndex(of: ":"),
              let port = Int(s[s.index(after: colon)...]) else {
            return nil
        }
        let host = String(s[..<colon])
        return host.isEmpty ? nil : (host, port)
    }
}
