import Foundation

struct ProxyNodeView: Codable, Identifiable, Equatable {
    var id: String { name }
    let name: String
    let kind: String
    let endpoint: String
    let supported: Bool
    let delay_ms: UInt64?
    let delay_error: String?
}

struct ProxyGroupView: Codable, Identifiable, Equatable {
    var id: String { name }
    let name: String
    let group_type: String
    let now: String
    let all: [String]
    let url: String
}

struct RuleInfo: Codable, Equatable {
    let index: Int
    let rule_type: String
    let payload: String
    let target: String
    let raw: String
}

struct ConnectionRecord: Codable, Identifiable, Equatable {
    let id: String
    let inbound: String
    let target: String
    let rule: String
    let chain: [String]
    let upload: UInt64
    let download: UInt64
    let active: Bool
    let started_at: String
}

struct LogEntry: Codable, Identifiable, Equatable {
    let id: UInt64
    let time: String
    let level: String
    let message: String
}

struct ProfileMeta: Codable, Identifiable, Equatable {
    let id: String
    var name: String
    var url: String?
    var updated_at: String
    var node_count: Int
    var rule_count: Int
    var upload_used: UInt64?
    var download_used: UInt64?
    var total_quota: UInt64?
    var expire_ts: UInt64?
}

struct ProfileStore: Codable {
    var active_id: String
    var profiles: [ProfileMeta]
}

struct UserPrefs: Codable {
    var mixed_port: Int?
    var allow_lan: Bool?
    var tun_enabled: Bool?
}

struct TrafficStats: Codable {
    var upload_total: UInt64 = 0
    var download_total: UInt64 = 0
}

struct CoreSnapshot: Equatable {
    var running: Bool
    var system_proxy: Bool
    var tun_enabled: Bool
    var tun_device: String?
    var allow_lan: Bool
    var launch_at_login: Bool
    var listen_addr: String
    var config_path: String
    var mode: String
    var uptime_secs: UInt64
    var upload_total: UInt64
    var download_total: UInt64
    var upload_speed: UInt64
    var download_speed: UInt64
    var active_connections: UInt64
    var active_profile_id: String
    var profiles: [ProfileMeta]
    var groups: [ProxyGroupView]
    var proxies: [ProxyNodeView]
    var rules: [RuleInfo]
    var connections: [ConnectionRecord]
    var logs: [LogEntry]
    var core_version: String
    var last_error: String?

    static let empty = CoreSnapshot(
        running: false,
        system_proxy: false,
        tun_enabled: false,
        tun_device: nil,
        allow_lan: false,
        launch_at_login: false,
        listen_addr: "127.0.0.1:7890",
        config_path: "~/.config/hiclash/config.yaml",
        mode: "rule",
        uptime_secs: 0,
        upload_total: 0,
        download_total: 0,
        upload_speed: 0,
        download_speed: 0,
        active_connections: 0,
        active_profile_id: "default",
        profiles: [],
        groups: [],
        proxies: [],
        rules: [],
        connections: [],
        logs: [],
        core_version: "Mihomo",
        last_error: nil
    )
}

func formatBytes(_ bytes: UInt64) -> String {
    if bytes < 1024 { return "\(bytes) B" }
    let kb = Double(bytes) / 1024.0
    if kb < 1024 { return String(format: "%.1f KB", kb) }
    let mb = kb / 1024.0
    if mb < 1024 { return String(format: "%.2f MB", mb) }
    return String(format: "%.2f GB", mb / 1024.0)
}

func formatCompactSpeed(_ bps: UInt64) -> String {
    if bps == 0 { return "0 B/s" }
    if bps < 1024 { return "\(bps) B/s" }
    let kb = Double(bps) / 1024.0
    if kb < 1024 { return String(format: "%.0f KB/s", kb) }
    return String(format: "%.1f MB/s", kb / 1024.0)
}

func formatTinySpeed(_ bps: UInt64) -> String {
    if bps < 1024 { return "\(bps)B" }
    let kb = Double(bps) / 1024.0
    if kb < 1024 { return String(format: "%.0fK", kb) }
    return String(format: "%.1fM", kb / 1024.0)
}

func formatUptime(_ secs: UInt64) -> String {
    let h = secs / 3600
    let m = (secs % 3600) / 60
    let s = secs % 60
    if h > 0 { return "\(h)h \(m)m" }
    if m > 0 { return "\(m)m \(s)s" }
    return "\(s)s"
}

func extractPort(from listenAddr: String) -> String {
    if let idx = listenAddr.lastIndex(of: ":") {
        let port = String(listenAddr[listenAddr.index(after: idx)...]).trimmingCharacters(in: .whitespaces)
        if !port.isEmpty, port.allSatisfy(\.isNumber) {
            return port
        }
    }
    return "7890"
}

func nowHM() -> String {
    let fmt = DateFormatter()
    fmt.dateFormat = "HH:mm"
    return fmt.string(from: Date())
}

func nowHMS() -> String {
    let fmt = DateFormatter()
    fmt.dateFormat = "HH:mm:ss"
    return fmt.string(from: Date())
}

func formatExpireDate(_ timestamp: UInt64) -> String {
    let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
    let fmt = DateFormatter()
    fmt.dateFormat = "yyyy-MM-dd"
    return fmt.string(from: date)
}
