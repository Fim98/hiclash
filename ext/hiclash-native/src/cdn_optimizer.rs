use crate::models::{CdnNodeSummary, CdnOptimizeState, PreferredHostEntry};
use crate::storage;
use serde_yaml::{Mapping, Value};
use std::collections::{HashMap, HashSet};
use std::sync::{Arc, OnceLock};
use std::time::{Duration, Instant};
use tokio::net::TcpStream;
use tokio::sync::Semaphore;
use tokio_rustls::TlsConnector;
use tokio_rustls::rustls::{ClientConfig, RootCertStore, pki_types::ServerName};

pub const PREFERRED_GROUP_NAME: &str = "CDN-Auto";

fn tls_connector() -> &'static TlsConnector {
    static CONNECTOR: OnceLock<TlsConnector> = OnceLock::new();
    CONNECTOR.get_or_init(|| {
        let mut root_store = RootCertStore::empty();
        root_store.extend(webpki_roots::TLS_SERVER_ROOTS.iter().cloned());
        let cfg = ClientConfig::builder_with_provider(Arc::new(
            tokio_rustls::rustls::crypto::ring::default_provider(),
        ))
        .with_safe_default_protocol_versions()
        .expect("tls versions")
        .with_root_certificates(root_store)
        .with_no_client_auth();
        TlsConnector::from(Arc::new(cfg))
    })
}

pub fn probe_hosts(
    entries: Vec<PreferredHostEntry>,
    verify_sni: Option<String>,
    max_concurrency: usize,
    timeout_ms: u64,
) -> HashMap<String, Option<u64>> {
    let rt = tokio::runtime::Builder::new_multi_thread()
        .enable_all()
        .worker_threads(4)
        .build();
    let Ok(rt) = rt else {
        return HashMap::new();
    };

    rt.block_on(async move {
        let sem = Arc::new(Semaphore::new(max_concurrency.clamp(1, 32)));
        let clean_sni = verify_sni
            .map(|s| s.trim().to_string())
            .filter(|s| !s.is_empty());
        let timeout = Duration::from_millis(timeout_ms.max(400));

        let mut handles = Vec::with_capacity(entries.len());
        for entry in entries {
            let sem = sem.clone();
            let sni = clean_sni.clone();
            handles.push(tokio::spawn(async move {
                let _permit = sem.acquire_owned().await;
                let port = entry.port.unwrap_or(443);
                let rtt = match sni {
                    Some(server_name) => probe_tls_sni(&entry.host, port, &server_name, timeout).await,
                    None => probe_tcp(&entry.host, port, timeout).await,
                };
                (entry.host, rtt)
            }));
        }

        let mut results = HashMap::new();
        for h in handles {
            if let Ok((host, rtt)) = h.await {
                results.insert(host, rtt);
            }
        }
        results
    })
}

async fn probe_tcp(host: &str, port: u16, timeout: Duration) -> Option<u64> {
    let start = Instant::now();
    let stream = tokio::time::timeout(timeout, TcpStream::connect((host, port)))
        .await
        .ok()?
        .ok()?;
    drop(stream);
    Some(start.elapsed().as_millis().max(1) as u64)
}

async fn probe_tls_sni(host: &str, port: u16, sni: &str, timeout: Duration) -> Option<u64> {
    let server_name = ServerName::try_from(sni.to_string()).ok()?;
    let fut = async {
        let tcp = TcpStream::connect((host, port)).await.ok()?;
        let start = Instant::now();
        let tls = tls_connector().connect(server_name, tcp).await.ok()?;
        let ms = start.elapsed().as_millis().max(1) as u64;
        drop(tls);
        Some(ms)
    };
    tokio::time::timeout(timeout, fut).await.ok().flatten()
}

pub fn inspect_state(yaml_text: &str, profile_id: &str) -> CdnOptimizeState {
    let mut state = CdnOptimizeState {
        has_backup: storage::profile_backup_path(profile_id).exists(),
        ..Default::default()
    };

    let Ok(root) = serde_yaml::from_str::<Mapping>(yaml_text) else {
        return state;
    };
    let Some(proxies) = root.get("proxies").and_then(|v| v.as_sequence()) else {
        return state;
    };

    let mut applied = None;
    for p in proxies {
        let Some(name) = p.get("name").and_then(|v| v.as_str()) else {
            continue;
        };
        let kind = p.get("type").and_then(|v| v.as_str()).unwrap_or("");
        let server = p.get("server").and_then(|v| v.as_str()).unwrap_or("");
        let net = p.get("network").and_then(|v| v.as_str()).unwrap_or("tcp");
        let sni = p
            .get("servername")
            .or_else(|| p.get("sni"))
            .and_then(|v| v.as_str())
            .map(str::to_string);

        if name.contains(" @ ") {
            state.expanded_count += 1;
        }
        if matches!(net, "ws" | "grpc" | "h2" | "httpupgrade")
            && matches!(kind, "vless" | "vmess" | "trojan")
        {
            if applied.is_none() && state.has_backup {
                applied = Some(server.to_string());
            }
            state.eligible_nodes.push(CdnNodeSummary {
                name: name.to_string(),
                r#type: kind.to_string(),
                server: server.to_string(),
                network: net.to_string(),
                sni,
            });
        }
    }
    state.applied_host = applied;
    state
}

pub fn apply_preferred_host(
    yaml_text: &str,
    profile_id: &str,
    preferred_host: &str,
    target_node_name: Option<&str>,
) -> Result<(String, usize), String> {
    let backup_path = storage::profile_backup_path(profile_id);
    if !backup_path.exists() {
        let _ = storage::write_bytes_atomic(&backup_path, yaml_text.as_bytes());
    }
    let base_yaml = std::fs::read_to_string(&backup_path).unwrap_or_else(|_| yaml_text.to_string());
    let mut root = serde_yaml::from_str::<Mapping>(&base_yaml)
        .map_err(|e| format!("Invalid YAML: {e}"))?;

    let (clean_host, _) =
        storage::parse_host_token(preferred_host).ok_or("Invalid preferred host")?;

    let proxies_key = Value::String("proxies".into());
    let Some(proxies) = root.get_mut(&proxies_key).and_then(|v| v.as_sequence_mut()) else {
        return Err("No proxies found in profile".into());
    };

    let mut count = 0usize;
    for p in proxies.iter_mut() {
        let Some(map) = p.as_mapping_mut() else { continue };
        let name = map.get("name").and_then(|v| v.as_str()).unwrap_or("").to_string();
        if let Some(target) = target_node_name
            && !target.is_empty()
            && name != target
        {
            continue;
        }
        let kind = map.get("type").and_then(|v| v.as_str()).unwrap_or("");
        let net = map.get("network").and_then(|v| v.as_str()).unwrap_or("tcp");
        if matches!(net, "ws" | "grpc" | "h2" | "httpupgrade")
            && matches!(kind, "vless" | "vmess" | "trojan")
        {
            let orig_server = map.get("server").and_then(|v| v.as_str()).map(str::to_string);
            let has_sni = map.contains_key("servername") || map.contains_key("sni");
            if !has_sni && let Some(orig) = orig_server {
                let sni_key = if kind == "trojan" { "sni" } else { "servername" };
                map.insert(Value::String(sni_key.into()), Value::String(orig));
            }
            map.insert(Value::String("server".into()), Value::String(clean_host.clone()));
            count += 1;
        }
    }

    let out = serde_yaml::to_string(&Value::Mapping(root))
        .map_err(|e| format!("Failed to serialize YAML: {e}"))?;
    Ok((out, count))
}

pub fn expand_preferred_nodes(
    yaml_text: &str,
    profile_id: &str,
    hosts: &[String],
    target_node_name: Option<&str>,
) -> Result<(String, usize), String> {
    let backup_path = storage::profile_backup_path(profile_id);
    if !backup_path.exists() {
        let _ = storage::write_bytes_atomic(&backup_path, yaml_text.as_bytes());
    }
    let base_yaml = std::fs::read_to_string(&backup_path).unwrap_or_else(|_| yaml_text.to_string());
    let mut root = serde_yaml::from_str::<Mapping>(&base_yaml)
        .map_err(|e| format!("Invalid YAML: {e}"))?;

    let proxies_key = Value::String("proxies".into());
    let existing = root
        .get(&proxies_key)
        .and_then(|v| v.as_sequence())
        .cloned()
        .unwrap_or_default();

    let mut base_candidate: Option<Mapping> = None;
    for p in &existing {
        let Some(m) = p.as_mapping() else { continue };
        let name = m.get("name").and_then(|v| v.as_str()).unwrap_or("");
        if let Some(target) = target_node_name
            && !target.is_empty()
            && name != target
        {
            continue;
        }
        let kind = m.get("type").and_then(|v| v.as_str()).unwrap_or("");
        let net = m.get("network").and_then(|v| v.as_str()).unwrap_or("tcp");
        if matches!(net, "ws" | "grpc" | "h2" | "httpupgrade")
            && matches!(kind, "vless" | "vmess" | "trojan")
        {
            base_candidate = Some(m.clone());
            break;
        }
    }
    let base_node = base_candidate.ok_or("No eligible CDN WebSocket/gRPC node found")?;

    let mut new_proxies = existing;
    let mut seen: HashSet<String> = new_proxies
        .iter()
        .filter_map(|p| p.get("name").and_then(|v| v.as_str()).map(str::to_string))
        .collect();

    let mut expanded_names = Vec::new();
    let orig_name = base_node.get("name").and_then(|v| v.as_str()).unwrap_or("CDN");
    let orig_server = base_node.get("server").and_then(|v| v.as_str()).map(str::to_string);
    let kind = base_node.get("type").and_then(|v| v.as_str()).unwrap_or("");

    for raw_host in hosts.iter().take(12) {
        let Some((clean_host, port)) = storage::parse_host_token(raw_host) else {
            continue;
        };
        let cloned_name = format!("{orig_name} @ {clean_host}");
        if !seen.insert(cloned_name.clone()) {
            continue;
        }
        let mut cloned = base_node.clone();
        cloned.insert(Value::String("name".into()), Value::String(cloned_name.clone()));
        cloned.insert(Value::String("server".into()), Value::String(clean_host));
        if port != 443 {
            cloned.insert(Value::String("port".into()), Value::Number(port.into()));
        }
        if !cloned.contains_key("servername")
            && !cloned.contains_key("sni")
            && let Some(orig) = &orig_server
        {
            let sni_key = if kind == "trojan" { "sni" } else { "servername" };
            cloned.insert(Value::String(sni_key.into()), Value::String(orig.clone()));
        }
        expanded_names.push(cloned_name);
        new_proxies.push(Value::Mapping(cloned));
    }

    let created = expanded_names.len();
    root.insert(proxies_key, Value::Sequence(new_proxies));

    if created > 0 {
        let groups_key = Value::String("proxy-groups".into());
        let mut groups = root
            .get(&groups_key)
            .and_then(|v| v.as_sequence())
            .cloned()
            .unwrap_or_default();

        let mut cdn_group = Mapping::new();
        cdn_group.insert(Value::String("name".into()), Value::String(PREFERRED_GROUP_NAME.into()));
        cdn_group.insert(Value::String("type".into()), Value::String("url-test".into()));
        cdn_group.insert(
            Value::String("url".into()),
            Value::String("https://www.gstatic.com/generate_204".into()),
        );
        cdn_group.insert(Value::String("interval".into()), Value::Number(180.into()));
        cdn_group.insert(
            Value::String("proxies".into()),
            Value::Sequence(expanded_names.into_iter().map(Value::String).collect()),
        );
        groups.retain(|g| g.get("name").and_then(|v| v.as_str()) != Some(PREFERRED_GROUP_NAME));
        groups.insert(0, Value::Mapping(cdn_group));
        root.insert(groups_key, Value::Sequence(groups));
    }

    let out = serde_yaml::to_string(&Value::Mapping(root))
        .map_err(|e| format!("Failed to serialize YAML: {e}"))?;
    Ok((out, created))
}
