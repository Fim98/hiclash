use crate::models::{
    ParsedProxyNode, PreferredHostEntry, ProfileMeta, ProfileStore, TrafficStats, UserPrefs,
};
use serde::{Serialize, de::DeserializeOwned};
use std::collections::HashSet;
use std::fs;
use std::path::{Path, PathBuf};

pub const DEFAULT_PREFERRED_HOSTS: &[&str] = &[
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
];

pub fn config_dir() -> PathBuf {
    if let Some(home) = std::env::var_os("HOME").or_else(|| std::env::var_os("USERPROFILE")) {
        return PathBuf::from(home).join(".config").join("hiclash");
    }
    if let Some(dir) = nsh_core::data_dir() {
        return dir;
    }
    std::env::temp_dir().join("hiclash")
}

pub fn profiles_dir() -> PathBuf {
    config_dir().join("profiles")
}

pub fn config_yaml_path() -> PathBuf {
    config_dir().join("config.yaml")
}

pub fn runtime_yaml_path() -> PathBuf {
    config_dir().join("runtime.yaml")
}

pub fn prefs_path() -> PathBuf {
    config_dir().join("prefs.json")
}

pub fn stats_path() -> PathBuf {
    config_dir().join("stats.json")
}

pub fn profiles_index_path() -> PathBuf {
    config_dir().join("profiles.json")
}

pub fn custom_nodes_path() -> PathBuf {
    config_dir().join("custom_nodes.json")
}

pub fn preferred_hosts_path() -> PathBuf {
    config_dir().join("preferred_hosts.json")
}

pub fn profile_yaml_path(id: &str) -> PathBuf {
    profiles_dir().join(format!("{id}.yaml"))
}

pub fn profile_backup_path(id: &str) -> PathBuf {
    profiles_dir().join(format!("{id}.orig.yaml"))
}

pub fn ensure_config_dirs() -> std::io::Result<()> {
    fs::create_dir_all(config_dir())?;
    fs::create_dir_all(profiles_dir())?;
    Ok(())
}

pub fn read_json<T: DeserializeOwned + Default>(path: &Path) -> T {
    fs::read(path)
        .ok()
        .and_then(|bytes| serde_json::from_slice(&bytes).ok())
        .unwrap_or_default()
}

pub fn write_json_atomic<T: Serialize>(path: &Path, value: &T) -> std::io::Result<()> {
    ensure_config_dirs()?;
    let bytes = serde_json::to_vec_pretty(value).map_err(std::io::Error::other)?;
    write_bytes_atomic(path, &bytes)
}

pub fn write_bytes_atomic(path: &Path, bytes: &[u8]) -> std::io::Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let tmp = path.with_extension(format!("tmp.{}", std::process::id()));
    fs::write(&tmp, bytes)?;
    fs::rename(&tmp, path)?;
    Ok(())
}

pub fn load_prefs() -> UserPrefs {
    read_json(&prefs_path())
}

pub fn save_prefs(prefs: &UserPrefs) -> std::io::Result<()> {
    write_json_atomic(&prefs_path(), prefs)
}

pub fn load_traffic_stats() -> TrafficStats {
    read_json(&stats_path())
}

pub fn save_traffic_stats(stats: &TrafficStats) -> std::io::Result<()> {
    write_json_atomic(&stats_path(), stats)
}

pub fn load_custom_nodes() -> Vec<ParsedProxyNode> {
    read_json(&custom_nodes_path())
}

pub fn save_custom_nodes(nodes: &[ParsedProxyNode]) -> std::io::Result<()> {
    write_json_atomic(&custom_nodes_path(), &nodes)
}

pub fn load_profile_store() -> ProfileStore {
    let mut store: ProfileStore = read_json(&profiles_index_path());
    if store.profiles.is_empty() {
        let default_yaml = ensure_default_config_yaml();
        let (nodes, rules) = count_nodes_and_rules(&default_yaml);
        store = ProfileStore {
            active_id: "default".to_string(),
            profiles: vec![ProfileMeta {
                id: "default".to_string(),
                name: "Default".to_string(),
                url: None,
                updated_at: chrono::Local::now().format("%Y-%m-%d %H:%M").to_string(),
                node_count: nodes,
                rule_count: rules,
                upload_used: None,
                download_used: None,
                total_quota: None,
                expire_ts: None,
            }],
        };
        let _ = write_json_atomic(&profiles_index_path(), &store);
    }
    store
}

pub fn save_profile_store(store: &ProfileStore) -> std::io::Result<()> {
    write_json_atomic(&profiles_index_path(), store)
}

pub fn ensure_default_config_yaml() -> String {
    let _ = ensure_config_dirs();
    let cfg_path = config_yaml_path();
    if let Ok(existing) = fs::read_to_string(&cfg_path)
        && !existing.trim().is_empty()
    {
        return existing;
    }
    let default_cfg = default_yaml_template();
    let _ = write_bytes_atomic(&cfg_path, default_cfg.as_bytes());
    let _ = write_bytes_atomic(&profile_yaml_path("default"), default_cfg.as_bytes());
    default_cfg
}

pub fn default_yaml_template() -> String {
    r#"mixed-port: 7890
allow-lan: false
mode: rule
log-level: info
ipv6: false
dns:
  enable: true
  enhanced-mode: fake-ip
  fake-ip-range: 198.18.0.1/16
  nameserver:
    - 223.5.5.5
    - 119.29.29.29
proxies: []
proxy-groups:
  - name: PROXY
    type: select
    proxies:
      - DIRECT
rules:
  - MATCH,DIRECT
"#
    .to_string()
}

pub fn count_nodes_and_rules(yaml_text: &str) -> (usize, usize) {
    let Ok(val) = serde_yaml::from_str::<serde_yaml::Value>(yaml_text) else {
        return (0, 0);
    };
    let nodes = val
        .get("proxies")
        .and_then(|v| v.as_sequence())
        .map(|s| s.len())
        .unwrap_or(0);
    let rules = val
        .get("rules")
        .and_then(|v| v.as_sequence())
        .map(|s| s.len())
        .unwrap_or(0);
    (nodes, rules)
}

pub fn parse_host_token(raw: &str) -> Option<(String, u16)> {
    let mut s = raw.trim();
    if s.is_empty() {
        return None;
    }
    if let Some((before, _)) = s.split_once('#') {
        s = before.trim();
    }
    if let Some(rest) = s
        .strip_prefix("https://")
        .or_else(|| s.strip_prefix("http://"))
    {
        s = rest;
    }
    if let Some((before, _)) = s.split_once('/') {
        s = before;
    }
    let s = s.trim();
    if s.is_empty() {
        return None;
    }
    if s.starts_with('[')
        && let Some(end) = s.find(']')
    {
        let host = s[1..end].trim();
        let after = &s[end + 1..];
        let port = after
            .strip_prefix(':')
            .and_then(|p| p.parse::<u16>().ok())
            .filter(|p| *p > 0)
            .unwrap_or(443);
        return (!host.is_empty()).then(|| (host.to_string(), port));
    }
    let colon_count = s.chars().filter(|c| *c == ':').count();
    if colon_count == 1
        && let Some((h, p_str)) = s.rsplit_once(':')
    {
        let host = h.trim();
        if !host.is_empty()
            && let Ok(port) = p_str.trim().parse::<u16>()
            && port > 0
        {
            return Some((host.to_string(), port));
        }
    }
    Some((s.to_string(), 443))
}

pub fn load_preferred_hosts() -> Vec<PreferredHostEntry> {
    let mut seen = HashSet::new();
    let mut out = Vec::new();
    let saved: Vec<PreferredHostEntry> = read_json(&preferred_hosts_path());
    if !saved.is_empty() {
        for mut item in saved {
            if let Some((host, port)) = parse_host_token(&item.host) {
                let key = host.to_lowercase();
                if seen.insert(key) {
                    item.host = host;
                    if item.port.is_none() {
                        item.port = Some(port);
                    }
                    out.push(item);
                }
            }
        }
        return out;
    }

    for h in DEFAULT_PREFERRED_HOSTS {
        if seen.insert(h.to_lowercase()) {
            out.push(PreferredHostEntry {
                host: (*h).to_string(),
                port: Some(443),
                latency_ms: None,
                failed: false,
            });
        }
    }
    let _ = save_preferred_hosts(&out);
    out
}

pub fn save_preferred_hosts(hosts: &[PreferredHostEntry]) -> std::io::Result<()> {
    write_json_atomic(&preferred_hosts_path(), &hosts)
}
