use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ProxyNodeView {
    pub name: String,
    pub kind: String,
    pub endpoint: String,
    pub supported: bool,
    pub delay_ms: Option<u64>,
    pub delay_error: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ProxyGroupView {
    pub name: String,
    pub group_type: String,
    pub now: String,
    pub all: Vec<String>,
    pub url: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RuleInfo {
    pub index: usize,
    pub rule_type: String,
    pub payload: String,
    pub target: String,
    pub raw: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ConnectionRecord {
    pub id: String,
    pub inbound: String,
    pub target: String,
    pub rule: String,
    pub chain: Vec<String>,
    pub upload: u64,
    pub download: u64,
    pub active: bool,
    pub started_at: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LogEntry {
    pub id: u64,
    pub time: String,
    pub level: String,
    pub message: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ProfileMeta {
    pub id: String,
    pub name: String,
    pub url: Option<String>,
    pub updated_at: String,
    pub node_count: usize,
    pub rule_count: usize,
    pub upload_used: Option<u64>,
    pub download_used: Option<u64>,
    pub total_quota: Option<u64>,
    pub expire_ts: Option<u64>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ProfileStore {
    pub active_id: String,
    pub profiles: Vec<ProfileMeta>,
}

impl Default for ProfileStore {
    fn default() -> Self {
        Self {
            active_id: "default".to_string(),
            profiles: vec![],
        }
    }
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct UserPrefs {
    pub mixed_port: Option<u16>,
    pub allow_lan: Option<bool>,
    pub tun_enabled: Option<bool>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct TrafficStats {
    pub upload_total: u64,
    pub download_total: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ParsedProxyNode {
    pub id: String,
    pub name: String,
    pub kind: String,
    pub server: String,
    pub port: u16,
    #[serde(default)]
    pub uuid: Option<String>,
    #[serde(default)]
    pub password: Option<String>,
    #[serde(default)]
    pub cipher: Option<String>,
    #[serde(default)]
    pub network: Option<String>,
    #[serde(default)]
    pub tls: bool,
    #[serde(default)]
    pub sni: Option<String>,
    #[serde(default)]
    pub skip_cert_verify: bool,
    #[serde(default)]
    pub ws_path: Option<String>,
    #[serde(default)]
    pub ws_host: Option<String>,
    #[serde(default)]
    pub grpc_service: Option<String>,
    #[serde(default)]
    pub flow: Option<String>,
    #[serde(default)]
    pub reality_pubkey: Option<String>,
    #[serde(default)]
    pub reality_short_id: Option<String>,
    #[serde(default)]
    pub fingerprint: Option<String>,
    #[serde(default)]
    pub alpn: Vec<String>,
    #[serde(default)]
    pub raw_link: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PreferredHostEntry {
    pub host: String,
    pub port: Option<u16>,
    pub latency_ms: Option<u64>,
    #[serde(default)]
    pub failed: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CdnNodeSummary {
    pub name: String,
    pub r#type: String,
    pub server: String,
    pub network: String,
    pub sni: Option<String>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct CdnOptimizeState {
    pub eligible_nodes: Vec<CdnNodeSummary>,
    pub has_backup: bool,
    pub applied_host: Option<String>,
    pub expanded_count: usize,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CoreSnapshot {
    pub running: bool,
    pub system_proxy: bool,
    pub tun_enabled: bool,
    pub tun_device: Option<String>,
    pub allow_lan: bool,
    pub listen_addr: String,
    pub config_path: String,
    pub mode: String,
    pub uptime_secs: u64,
    pub upload_total: u64,
    pub download_total: u64,
    pub upload_speed: u64,
    pub download_speed: u64,
    pub active_connections: u64,
    pub active_profile_id: String,
    pub profiles: Vec<ProfileMeta>,
    pub groups: Vec<ProxyGroupView>,
    pub proxies: Vec<ProxyNodeView>,
    pub rules: Vec<RuleInfo>,
    pub connections: Vec<ConnectionRecord>,
    pub logs: Vec<LogEntry>,
    pub core_version: String,
    pub last_error: Option<String>,
}

impl CoreSnapshot {
    pub fn empty(config_path: String) -> Self {
        Self {
            running: false,
            system_proxy: false,
            tun_enabled: false,
            tun_device: None,
            allow_lan: false,
            listen_addr: "127.0.0.1:7890".to_string(),
            config_path,
            mode: "rule".to_string(),
            uptime_secs: 0,
            upload_total: 0,
            download_total: 0,
            upload_speed: 0,
            download_speed: 0,
            active_connections: 0,
            active_profile_id: "default".to_string(),
            profiles: vec![],
            groups: vec![],
            proxies: vec![],
            rules: vec![],
            connections: vec![],
            logs: vec![],
            core_version: "Mihomo".to_string(),
            last_error: None,
        }
    }
}
