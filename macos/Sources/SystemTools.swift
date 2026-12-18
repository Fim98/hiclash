import AppKit
import CryptoKit
import Darwin
import Foundation

struct TunAuthCancelledError: LocalizedError {
    var errorDescription: String? { "Authorization cancelled" }
}

enum SystemTools {
    static let launchAgentLabel = "com.example.hiclash"
    static let privilegedDir = "/Library/Application Support/hiclash"
    static let privilegedHelperPath = "/Library/Application Support/hiclash/hiclash-helper"
    static let privilegedMihomoPath = "/Library/Application Support/hiclash/mihomo"
    static let privilegedStampPath = "/Library/Application Support/hiclash/version.sha256"

    static var configDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config", isDirectory: true)
            .appendingPathComponent("hiclash", isDirectory: true)
    }

    static var profilesDir: URL {
        configDir.appendingPathComponent("profiles", isDirectory: true)
    }

    static var configYamlURL: URL {
        configDir.appendingPathComponent("config.yaml")
    }

    static var runtimeYamlURL: URL {
        configDir.appendingPathComponent("runtime.yaml")
    }

    static var prefsURL: URL {
        configDir.appendingPathComponent("prefs.json")
    }

    static var statsURL: URL {
        configDir.appendingPathComponent("stats.json")
    }

    static var profilesIndexURL: URL {
        configDir.appendingPathComponent("profiles.json")
    }

    static var customNodesURL: URL {
        configDir.appendingPathComponent("custom_nodes.json")
    }

    static var preferredHostsURL: URL {
        configDir.appendingPathComponent("preferred_hosts.json")
    }

    static func profileBackupURL(id: String) -> URL {
        profilesDir.appendingPathComponent("\(id).orig.yaml")
    }

    static var launchAgentPlistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(launchAgentLabel).plist")
    }

    static func ensureConfigDirs() {
        try? FileManager.default.createDirectory(at: configDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: profilesDir, withIntermediateDirectories: true)
    }

    /// Copies bundled `geoip.metadb` and `GeoSite.dat` into `~/.config/hiclash` if missing or truncated (< 1 MB),
    /// so Mihomo never stalls or times out downloading geodata from GitHub on first subscription import.
    static func ensureBundledGeodata() {
        ensureConfigDirs()
        let fm = FileManager.default
        let items: [(resource: String, ext: String, destName: String)] = [
            ("geoip", "metadb", "geoip.metadb"),
            ("GeoSite", "dat", "GeoSite.dat"),
        ]
        for item in items {
            let srcURL: URL? = {
                if let bundled = Bundle.main.url(forResource: item.resource, withExtension: item.ext) {
                    return bundled
                }
                let dev = URL(fileURLWithPath: fm.currentDirectoryPath)
                    .appendingPathComponent("macos/bin/geodata/\(item.destName)")
                return fm.fileExists(atPath: dev.path) ? dev : nil
            }()
            guard let src = srcURL,
                  let srcSize = (try? fm.attributesOfItem(atPath: src.path)[.size] as? NSNumber)?.int64Value,
                  srcSize > 1_000_000 else {
                continue
            }
            let dst = configDir.appendingPathComponent(item.destName)
            let dstSize = (try? fm.attributesOfItem(atPath: dst.path)[.size] as? NSNumber)?.int64Value ?? 0
            if dstSize < 1_000_000 {
                try? fm.removeItem(at: dst)
                try? fm.copyItem(at: src, to: dst)
            }
        }
    }

    static func loadPrefs() -> UserPrefs {
        guard let data = try? Data(contentsOf: prefsURL),
              let prefs = try? JSONDecoder().decode(UserPrefs.self, from: data) else {
            return UserPrefs()
        }
        return prefs
    }

    static func savePrefs(_ prefs: UserPrefs) {
        ensureConfigDirs()
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(prefs) {
            try? data.write(to: prefsURL, options: .atomic)
        }
    }

    static func loadTrafficStats() -> TrafficStats {
        guard let data = try? Data(contentsOf: statsURL),
              let stats = try? JSONDecoder().decode(TrafficStats.self, from: data) else {
            return TrafficStats()
        }
        return stats
    }

    static func saveTrafficStats(_ stats: TrafficStats) {
        ensureConfigDirs()
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(stats) {
            try? data.write(to: statsURL, options: .atomic)
        }
    }

    static func loadCustomNodes() -> [ParsedProxyNode] {
        guard let data = try? Data(contentsOf: customNodesURL),
              let nodes = try? JSONDecoder().decode([ParsedProxyNode].self, from: data) else {
            return []
        }
        return nodes
    }

    static func saveCustomNodes(_ nodes: [ParsedProxyNode]) {
        ensureConfigDirs()
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted]
        if let data = try? enc.encode(nodes) {
            try? data.write(to: customNodesURL, options: .atomic)
        }
    }

    static func loadPreferredHosts() -> [PreferredHostEntry] {
        var seen = Set<String>()
        var result: [PreferredHostEntry] = []

        if let data = try? Data(contentsOf: preferredHostsURL),
           let list = try? JSONDecoder().decode([PreferredHostEntry].self, from: data) {
            for item in list {
                let normalized = CdnOptimizer.parseHostToken(item.host)
                let cleanHost = normalized?.host ?? item.host
                let port = item.port ?? normalized?.port ?? 443
                if !cleanHost.isEmpty && !seen.contains(cleanHost) {
                    seen.insert(cleanHost)
                    result.append(PreferredHostEntry(
                        host: cleanHost,
                        port: port,
                        latency_ms: item.latency_ms,
                        failed: item.failed
                    ))
                }
            }
            return result
        }

        for raw in CdnOptimizer.defaultHosts {
            if let parsed = CdnOptimizer.parseHostToken(raw), !seen.contains(parsed.host) {
                seen.insert(parsed.host)
                result.append(PreferredHostEntry(host: parsed.host, port: parsed.port, latency_ms: nil, failed: false))
            }
        }
        return result
    }

    static func savePreferredHosts(_ hosts: [PreferredHostEntry]) {
        ensureConfigDirs()
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted]
        if let data = try? enc.encode(hosts) {
            try? data.write(to: preferredHostsURL, options: .atomic)
        }
    }

    static func openConfigDir() -> Result<Void, Error> {
        ensureConfigDirs()
        NSWorkspace.shared.open(configDir)
        return .success(())
    }

    // MARK: - Launch at Login (~/Library/LaunchAgents)

    static var isLaunchAtLoginEnabled: Bool {
        FileManager.default.fileExists(atPath: launchAgentPlistURL.path)
    }

    static func setLaunchAtLogin(_ enable: Bool) throws -> Bool {
        let url = launchAgentPlistURL
        if !enable {
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
            return false
        }

        let currentExe = Bundle.main.executablePath ?? ProcessInfo.processInfo.arguments[0]
        let targetExe: String
        if currentExe.contains(".app/Contents/MacOS/") {
            targetExe = currentExe
        } else if FileManager.default.fileExists(atPath: "/Applications/hiclash.app/Contents/MacOS/hiclash") {
            targetExe = "/Applications/hiclash.app/Contents/MacOS/hiclash"
        } else {
            targetExe = currentExe
        }

        let escaped = targetExe
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")

        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
          <key>Label</key>
          <string>\(launchAgentLabel)</string>
          <key>ProgramArguments</key>
          <array>
            <string>\(escaped)</string>
          </array>
          <key>RunAtLoad</key>
          <true/>
          <key>KeepAlive</key>
          <false/>
          <key>LimitLoadToSessionType</key>
          <string>Aqua</string>
          <key>ProcessType</key>
          <string>Interactive</string>
        </dict>
        </plist>
        """

        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try plist.write(to: url, atomically: true, encoding: .utf8)
        return true
    }

    // MARK: - macOS System Proxy (networksetup)

    static func setSystemProxy(enable: Bool, host: String, port: Int) throws -> String {
        let service = try detectPrimaryNetworkService()
        let portStr = String(port)
        if enable {
            try runCommand("/usr/sbin/networksetup", ["-setwebproxy", service, host, portStr])
            try runCommand("/usr/sbin/networksetup", ["-setsecurewebproxy", service, host, portStr])
            try runCommand("/usr/sbin/networksetup", ["-setsocksfirewallproxy", service, host, portStr])
            try runCommand("/usr/sbin/networksetup", ["-setwebproxystate", service, "on"])
            try runCommand("/usr/sbin/networksetup", ["-setsecurewebproxystate", service, "on"])
            try runCommand("/usr/sbin/networksetup", ["-setsocksfirewallproxystate", service, "on"])
        } else {
            _ = try? runCommand("/usr/sbin/networksetup", ["-setwebproxystate", service, "off"])
            _ = try? runCommand("/usr/sbin/networksetup", ["-setsecurewebproxystate", service, "off"])
            _ = try? runCommand("/usr/sbin/networksetup", ["-setsocksfirewallproxystate", service, "off"])
        }
        return service
    }

    private static func detectPrimaryNetworkService() throws -> String {
        // 1. Default route device (e.g. en0)
        var defaultDev: String?
        if let routeOut = try? runCommand("/sbin/route", ["-n", "get", "default"]) {
            for line in routeOut.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("interface:") {
                    defaultDev = trimmed.replacingOccurrences(of: "interface:", with: "")
                        .trimmingCharacters(in: .whitespaces)
                    break
                }
            }
        }

        // 2. Map device -> network service name
        if let dev = defaultDev,
           let orderOut = try? runCommand("/usr/sbin/networksetup", ["-listnetworkserviceorder"]) {
            var currentService: String?
            for line in orderOut.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("("), let closeIdx = trimmed.firstIndex(of: ")") {
                    let name = String(trimmed[trimmed.index(after: closeIdx)...]).trimmingCharacters(in: .whitespaces)
                    if !name.isEmpty && !name.hasPrefix("*") {
                        currentService = name
                    }
                } else if trimmed.contains("Device: \(dev)"), let svc = currentService {
                    return svc
                }
            }
        }

        // 3. Fallback: Wi-Fi or first active service
        let listOut = try runCommand("/usr/sbin/networksetup", ["-listallnetworkservices"])
        let services = listOut
            .split(separator: "\n")
            .dropFirst()
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("*") }
        if let wifi = services.first(where: { $0.caseInsensitiveCompare("Wi-Fi") == .orderedSame }) {
            return wifi
        }
        if let first = services.first {
            return first
        }
        throw NSError(domain: "hiclash", code: 1, userInfo: [NSLocalizedDescriptionKey: "No active macOS network service found"])
    }

    @discardableResult
    static func runCommand(_ path: String, _ args: [String], extraEnv: [String: String]? = nil) throws -> String {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = args
        if let extraEnv, !extraEnv.isEmpty {
            var env = ProcessInfo.processInfo.environment
            for (k, v) in extraEnv { env[k] = v }
            proc.environment = env
        }
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        try proc.run()
        proc.waitUntilExit()
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        let outStr = String(data: outData, encoding: .utf8) ?? ""
        let errStr = String(data: errData, encoding: .utf8) ?? ""
        if proc.terminationStatus != 0 {
            let msg = errStr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? outStr.trimmingCharacters(in: .whitespacesAndNewlines)
                : errStr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw NSError(domain: "hiclash", code: Int(proc.terminationStatus), userInfo: [NSLocalizedDescriptionKey: msg.isEmpty ? "Command failed" : msg])
        }
        return outStr
    }

    // MARK: - Port probing helpers

    static func isPortAvailable(_ port: Int, host: String = "127.0.0.1") -> Bool {
        guard (1...65535).contains(port) else { return false }
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { Darwin.close(fd) }
        var reuse: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = UInt16(port).bigEndian
        if host == "0.0.0.0" {
            addr.sin_addr.s_addr = INADDR_ANY
        } else {
            inet_pton(AF_INET, host, &addr.sin_addr)
        }
        let res = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return res == 0
    }

    static func pickEphemeralPort() -> Int {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return 19090 }
        defer { Darwin.close(fd) }
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr)
        let bindRes = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindRes == 0 else { return 19090 }
        var bound = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        let nameRes = withUnsafeMutablePointer(to: &bound) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.getsockname(fd, $0, &len)
            }
        }
        guard nameRes == 0 else { return 19090 }
        return Int(UInt16(bigEndian: bound.sin_port))
    }

    // MARK: - TUN Privileged Helper (One-time Admin Authorization)

    static func computePrivilegedStamp(helperURL: URL, mihomoURL: URL) -> String? {
        guard let hHash = sha256File(helperURL),
              let mHash = sha256File(mihomoURL) else {
            return nil
        }
        return "\(hHash):\(mHash)"
    }

    static func isTunHelperAuthorized(helperURL: URL, mihomoURL: URL) -> Bool {
        var dirSt = stat()
        guard lstat(privilegedDir, &dirSt) == 0,
              (dirSt.st_mode & S_IFMT) == S_IFDIR,
              dirSt.st_uid == 0,
              (dirSt.st_mode & (S_IWGRP | S_IWOTH)) == 0 else {
            return false
        }

        var helperSt = stat()
        guard lstat(privilegedHelperPath, &helperSt) == 0,
              (helperSt.st_mode & S_IFMT) == S_IFREG,
              helperSt.st_uid == 0,
              (helperSt.st_mode & S_ISUID) != 0,
              (helperSt.st_mode & S_IXUSR) != 0,
              (helperSt.st_mode & (S_IWGRP | S_IWOTH)) == 0 else {
            return false
        }

        var mihomoSt = stat()
        guard lstat(privilegedMihomoPath, &mihomoSt) == 0,
              (mihomoSt.st_mode & S_IFMT) == S_IFREG,
              mihomoSt.st_uid == 0,
              (mihomoSt.st_mode & S_IXUSR) != 0,
              (mihomoSt.st_mode & (S_IWGRP | S_IWOTH)) == 0 else {
            return false
        }

        guard let expected = computePrivilegedStamp(helperURL: helperURL, mihomoURL: mihomoURL),
              let installed = try? String(contentsOfFile: privilegedStampPath, encoding: .utf8)
                  .trimmingCharacters(in: .whitespacesAndNewlines) else {
            return false
        }
        return installed == expected
    }

    static func authorizeTunHelper(helperURL: URL, mihomoURL: URL, prompt: String) throws {
        guard let stamp = computePrivilegedStamp(helperURL: helperURL, mihomoURL: mihomoURL) else {
            throw NSError(domain: "hiclash", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to hash bundled TUN helper binaries"])
        }

        func shQuote(_ s: String) -> String {
            "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
        }
        func appleScriptQuote(_ s: String) -> String {
            s.replacingOccurrences(of: "\\", with: "\\\\")
             .replacingOccurrences(of: "\"", with: "\\\"")
        }

        let dirQ = shQuote(privilegedDir)
        let helperSrcQ = shQuote(helperURL.path)
        let mihomoSrcQ = shQuote(mihomoURL.path)
        let helperTmpQ = shQuote("\(privilegedDir)/hiclash-helper.tmp")
        let mihomoTmpQ = shQuote("\(privilegedDir)/mihomo.tmp")
        let helperDstQ = shQuote(privilegedHelperPath)
        let mihomoDstQ = shQuote(privilegedMihomoPath)
        let stampDstQ = shQuote(privilegedStampPath)
        let stampQ = shQuote(stamp)

        let shellCmd = [
            "mkdir -p \(dirQ)",
            "chown root:wheel \(dirQ)",
            "chmod 755 \(dirQ)",
            "cp -f \(helperSrcQ) \(helperTmpQ)",
            "cp -f \(mihomoSrcQ) \(mihomoTmpQ)",
            "chown root:wheel \(helperTmpQ) \(mihomoTmpQ)",
            "chmod 4755 \(helperTmpQ)",
            "chmod 755 \(mihomoTmpQ)",
            "mv -f \(helperTmpQ) \(helperDstQ)",
            "mv -f \(mihomoTmpQ) \(mihomoDstQ)",
            "printf '%s\\n' \(stampQ) > \(stampDstQ)",
            "chown root:wheel \(stampDstQ)",
            "chmod 644 \(stampDstQ)",
        ].joined(separator: " && ")

        let script = "do shell script \"\(appleScriptQuote(shellCmd))\" with prompt \"\(appleScriptQuote(prompt))\" with administrator privileges"
        do {
            _ = try runCommand("/usr/bin/osascript", ["-e", script])
        } catch {
            let msg = error.localizedDescription.lowercased()
            if msg.contains("user canceled") || msg.contains("cancelled") || msg.contains("-128") {
                throw TunAuthCancelledError()
            }
            throw error
        }

        guard isTunHelperAuthorized(helperURL: helperURL, mihomoURL: mihomoURL) else {
            throw NSError(domain: "hiclash", code: 3, userInfo: [NSLocalizedDescriptionKey: "TUN helper authorization verification failed"])
        }
    }

    private static func sha256File(_ url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let chunk = (try? handle.read(upToCount: 1024 * 1024)) ?? Data()
            if chunk.isEmpty { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
