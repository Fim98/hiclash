//! Native Rust core engine for hiclash (`com.fimzen.hiclash`).
//! Exposes `HiclashCore` module to TSX via NSH's typed `#[native_module]` bridge.

mod cdn_optimizer;
mod mihomo;
mod models;
mod share_parser;
mod storage;
mod system_proxy;

use crate::mihomo::MihomoManager;
use crate::models::PreferredHostEntry;
use nsh_core::prelude::*;

#[native_module("hiclash-native")]
fn native(registry: &mut Registry) {
    registry.module::<HiclashCore>();
}

async fn run_blocking<T: Send + 'static>(f: impl FnOnce() -> T + Send + 'static) -> T {
    blocking(f).await.expect("blocking task panicked")
}

async fn run_blocking_res<T: Send + 'static>(
    f: impl FnOnce() -> Result<T, String> + Send + 'static,
) -> Result<T, String> {
    blocking(f).await.map_err(|e| e.to_string())?
}

/// Native Clash/Mihomo core controller, profile store, CDN probe, and system integration.
#[module]
pub struct HiclashCore;

#[module]
impl HiclashCore {
    /// Returns a JSON-serialized `CoreSnapshot`.
    pub async fn get_snapshot() -> String {
        run_blocking(|| {
            let snap = MihomoManager::global().fetch_snapshot();
            serde_json::to_string(&snap).unwrap_or_else(|_| "{}".to_string())
        })
        .await
    }

    /// Starts the Mihomo core process and returns the listen address (`127.0.0.1:<port>`).
    pub async fn start_core() -> Result<String, String> {
        run_blocking_res(|| MihomoManager::global().start()).await
    }

    /// Stops the Mihomo core process and optionally restores system proxy.
    pub async fn stop_core() {
        run_blocking(|| MihomoManager::global().stop(false)).await;
    }

    /// Synchronously stops Mihomo and restores system proxy on app quit.
    pub fn stop_core_sync() {
        MihomoManager::global().stop(false);
    }

    /// Switches routing mode (`rule`, `global`, `direct`).
    pub async fn set_mode(mode: String) -> Result<(), String> {
        run_blocking_res(move || MihomoManager::global().set_mode(&mode)).await
    }

    /// Enables or disables OS system proxy.
    pub async fn set_system_proxy(enable: bool) -> Result<String, String> {
        run_blocking_res(move || MihomoManager::global().set_system_proxy(enable)).await
    }

    /// Enables or disables TUN mode.
    pub async fn set_tun_mode(enable: bool) -> Result<(), String> {
        run_blocking_res(move || MihomoManager::global().set_tun_mode(enable)).await
    }

    /// Enables or disables Allow LAN.
    pub async fn set_allow_lan(allow: bool) -> Result<(), String> {
        run_blocking_res(move || MihomoManager::global().set_allow_lan(allow)).await
    }

    /// Updates mixed port and persists preference.
    pub async fn set_mixed_port(port: u16) -> Result<String, String> {
        run_blocking_res(move || MihomoManager::global().set_mixed_port(port)).await
    }

    /// Selects a proxy node inside a proxy group.
    pub async fn select_proxy(group: String, proxy: String) -> Result<(), String> {
        run_blocking_res(move || MihomoManager::global().select_proxy(&group, &proxy)).await
    }

    /// Measures real latency (ms) of a single proxy node.
    pub async fn test_node_delay(proxy: String) -> Result<u64, String> {
        run_blocking_res(move || MihomoManager::global().test_node_delay(&proxy)).await
    }

    /// Closes a specific active connection.
    pub async fn close_connection(id: String) -> Result<(), String> {
        run_blocking_res(move || MihomoManager::global().close_connection(&id)).await
    }

    /// Closes all active connections.
    pub async fn close_all_connections() {
        run_blocking(|| MihomoManager::global().close_all_connections()).await;
    }

    /// Clears captured in-memory logs.
    pub fn clear_logs() {
        MihomoManager::global().clear_logs();
    }

    /// Resets accumulated traffic stats.
    pub fn reset_traffic_stats() {
        MihomoManager::global().reset_traffic_stats();
    }

    /// Reads the active `config.yaml` text.
    pub async fn get_config_yaml() -> String {
        run_blocking(storage::ensure_default_config_yaml).await
    }

    /// Validates, saves, and hot-reloads `config.yaml`.
    pub async fn apply_config_yaml(yaml: String) -> Result<(), String> {
        run_blocking_res(move || MihomoManager::global().apply_config_yaml(&yaml)).await
    }

    /// Imports a subscription URL or share links and activates the created profile.
    pub async fn import_profile(name: String, url_or_links: String) -> Result<String, String> {
        run_blocking_res(move || {
            let meta = MihomoManager::global().add_subscription(&name, &url_or_links)?;
            serde_json::to_string(&meta).map_err(|e| e.to_string())
        })
        .await
    }

    /// Activates an existing profile by ID.
    pub async fn select_profile(id: String) -> Result<(), String> {
        run_blocking_res(move || MihomoManager::global().select_profile(&id)).await
    }

    /// Updates a single remote subscription profile by ID.
    pub async fn update_profile(id: String) -> Result<String, String> {
        run_blocking_res(move || {
            let meta = MihomoManager::global().update_profile(&id)?;
            serde_json::to_string(&meta).map_err(|e| e.to_string())
        })
        .await
    }

    /// Updates all remote subscription profiles.
    pub async fn update_all_profiles() -> Result<u32, String> {
        run_blocking_res(|| MihomoManager::global().update_all_profiles().map(|n| n as u32)).await
    }

    /// Deletes a profile by ID.
    pub async fn delete_profile(id: String) -> Result<(), String> {
        run_blocking_res(move || MihomoManager::global().delete_profile(&id)).await
    }

    /// Returns JSON array of saved custom nodes.
    pub async fn get_custom_nodes() -> String {
        run_blocking(|| {
            let nodes = storage::load_custom_nodes();
            serde_json::to_string(&nodes).unwrap_or_else(|_| "[]".to_string())
        })
        .await
    }

    /// Deletes a custom node by ID.
    pub async fn delete_custom_node(id: String) -> Result<(), String> {
        run_blocking_res(move || {
            let mut nodes = storage::load_custom_nodes();
            nodes.retain(|n| n.id != id);
            storage::save_custom_nodes(&nodes).map_err(|e| e.to_string())
        })
        .await
    }

    /// Returns JSON `CdnOptimizeState` for the active profile.
    pub async fn get_cdn_state() -> String {
        run_blocking(|| {
            let store = storage::load_profile_store();
            let yaml = storage::ensure_default_config_yaml();
            let state = cdn_optimizer::inspect_state(&yaml, &store.active_id);
            serde_json::to_string(&state).unwrap_or_else(|_| "{}".to_string())
        })
        .await
    }

    /// Returns JSON array of saved preferred CDN hosts.
    pub async fn get_preferred_hosts() -> String {
        run_blocking(|| {
            let list = storage::load_preferred_hosts();
            serde_json::to_string(&list).unwrap_or_else(|_| "[]".to_string())
        })
        .await
    }

    /// Adds a preferred host token (`host` or `host:port`) and returns updated JSON list.
    pub async fn add_preferred_host(raw_token: String) -> Result<String, String> {
        run_blocking_res(move || {
            let (host, port) =
                storage::parse_host_token(&raw_token).ok_or_else(|| "Invalid host format".to_string())?;
            let mut list = storage::load_preferred_hosts();
            if !list.iter().any(|e| e.host.eq_ignore_ascii_case(&host)) {
                list.insert(
                    0,
                    PreferredHostEntry {
                        host,
                        port: Some(port),
                        latency_ms: None,
                        failed: false,
                    },
                );
                storage::save_preferred_hosts(&list).map_err(|e| e.to_string())?;
            }
            serde_json::to_string(&list).map_err(|e| e.to_string())
        })
        .await
    }

    /// Probes all preferred hosts with real TLS+SNI (or TCP) RTT measurement and saves latencies.
    pub async fn probe_preferred_hosts(verify_sni: Option<String>) -> String {
        run_blocking(move || {
            let mut list = storage::load_preferred_hosts();
            let results = cdn_optimizer::probe_hosts(list.clone(), verify_sni, 16, 2500);
            for item in &mut list {
                if let Some(rtt_opt) = results.get(&item.host) {
                    item.latency_ms = *rtt_opt;
                    item.failed = rtt_opt.is_none();
                }
            }
            list.sort_by_key(|e| e.latency_ms.unwrap_or(u64::MAX));
            let _ = storage::save_preferred_hosts(&list);
            serde_json::to_string(&list).unwrap_or_else(|_| "[]".to_string())
        })
        .await
    }

    /// Applies one preferred host to eligible CDN nodes (or one target node).
    pub async fn apply_cdn_host(host: String, target_node: Option<String>) -> Result<u32, String> {
        run_blocking_res(move || {
            let n = MihomoManager::global().apply_cdn_host(&host, target_node.as_deref())?;
            Ok(n as u32)
        })
        .await
    }

    /// Expands top preferred hosts into the `CDN-Auto` url-test group.
    pub async fn expand_cdn_nodes(hosts_json: String, target_node: Option<String>) -> Result<u32, String> {
        run_blocking_res(move || {
            let hosts: Vec<String> =
                serde_json::from_str(&hosts_json).map_err(|e| e.to_string())?;
            let n = MihomoManager::global().expand_cdn_nodes(&hosts, target_node.as_deref())?;
            Ok(n as u32)
        })
        .await
    }

    /// Restores active profile from its `.orig.yaml` backup.
    pub async fn restore_cdn_original() -> Result<(), String> {
        run_blocking_res(|| MihomoManager::global().restore_cdn_original()).await
    }

    /// Opens the config directory (`~/.config/hiclash`) in the OS file manager.
    pub async fn open_config_dir() -> Result<(), String> {
        run_blocking_res(|| system_proxy::open_config_dir(&storage::config_dir())).await
    }
}
