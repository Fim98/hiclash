use crate::models::ParsedProxyNode;
use base64::Engine;
use serde_yaml::{Mapping, Value};
use std::collections::{HashMap, HashSet};
use url::Url;

pub fn looks_like_share_links(raw: &str) -> bool {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return false;
    }
    let prefixes = [
        "ss://",
        "vless://",
        "vmess://",
        "trojan://",
        "hysteria2://",
        "hy2://",
        "tuic://",
        "wireguard://",
        "wg://",
    ];
    if prefixes.iter().any(|p| trimmed.starts_with(p)) {
        return true;
    }
    if let Some(decoded) = decode_base64_flexible(trimmed) {
        return prefixes.iter().any(|p| decoded.contains(p));
    }
    false
}

pub fn decode_base64_flexible(raw: &str) -> Option<String> {
    let cleaned: String = raw.chars().filter(|c| !c.is_whitespace()).collect();
    if cleaned.is_empty() {
        return None;
    }
    let std_str = cleaned.replace('-', "+").replace('_', "/");
    let pad = (4 - (std_str.len() % 4)) % 4;
    let padded = format!("{std_str}{}", "=".repeat(pad));
    let bytes = base64::engine::general_purpose::STANDARD
        .decode(padded.as_bytes())
        .ok()?;
    String::from_utf8(bytes).ok()
}

pub fn parse_many(raw: &str) -> Vec<ParsedProxyNode> {
    let text = if !raw.contains("://") {
        decode_base64_flexible(raw).unwrap_or_else(|| raw.to_string())
    } else {
        raw.to_string()
    };

    let mut nodes = Vec::new();
    for line in text.lines() {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        if let Some(node) = parse_single(trimmed) {
            nodes.push(node);
        }
    }
    deduplicate_names(nodes)
}

pub fn deduplicate_names(nodes: Vec<ParsedProxyNode>) -> Vec<ParsedProxyNode> {
    let mut counts: HashMap<String, usize> = HashMap::new();
    nodes
        .into_iter()
        .map(|mut n| {
            let base = if n.name.trim().is_empty() {
                format!("{}:{}", n.server, n.port)
            } else {
                n.name.trim().to_string()
            };
            let entry = counts.entry(base.clone()).or_insert(0);
            *entry += 1;
            if *entry > 1 {
                n.name = format!("{base} ({})", *entry);
            } else {
                n.name = base;
            }
            n
        })
        .collect()
}

fn stable_id(seed: &str) -> String {
    use sha2::{Digest, Sha256};
    let hash = Sha256::digest(seed.as_bytes());
    let hex: String = hash.iter().map(|b| format!("{b:02x}")).collect();
    hex[..16].to_string()
}

pub fn parse_single(raw: &str) -> Option<ParsedProxyNode> {
    let s = raw.trim();
    if let Some(rest) = s.strip_prefix("vmess://") {
        return parse_vmess(rest, s);
    }
    let normalized = if let Some(rest) = s.strip_prefix("hy2://") {
        format!("hysteria2://{rest}")
    } else if let Some(rest) = s.strip_prefix("wg://") {
        format!("wireguard://{rest}")
    } else {
        s.to_string()
    };
    let url = Url::parse(&normalized).ok()?;
    let scheme = url.scheme().to_lowercase();

    match scheme.as_str() {
        "ss" => parse_ss(&url, s),
        "vless" => parse_vless(&url, s),
        "trojan" => parse_trojan(&url, s),
        "hysteria2" => parse_hysteria2(&url, s),
        "tuic" => parse_tuic(&url, s),
        _ => None,
    }
}

fn query_map(url: &Url) -> HashMap<String, String> {
    url.query_pairs()
        .map(|(k, v)| (k.to_lowercase(), v.into_owned()))
        .collect()
}

fn fragment_name(url: &Url, fallback: &str) -> String {
    url.fragment()
        .filter(|f| !f.trim().is_empty())
        .map(|f| url::form_urlencoded::parse(f.as_bytes()).map(|(k, _)| k.into_owned()).collect::<String>())
        .filter(|s| !s.trim().is_empty())
        .unwrap_or_else(|| fallback.to_string())
}

fn parse_ss(url: &Url, raw: &str) -> Option<ParsedProxyNode> {
    let host = url.host_str()?.to_string();
    let port = url.port()?;
    let (cipher, password) = if !url.username().is_empty() && url.password().is_some() {
        (
            url.username().to_string(),
            url.password().unwrap_or_default().to_string(),
        )
    } else {
        let decoded = decode_base64_flexible(url.username())?;
        let (c, p) = decoded.split_once(':')?;
        (c.to_string(), p.to_string())
    };
    let name = fragment_name(url, &format!("SS {host}:{port}"));
    Some(ParsedProxyNode {
        id: stable_id(raw),
        name,
        kind: "ss".to_string(),
        server: host,
        port,
        uuid: None,
        password: Some(password),
        cipher: Some(cipher),
        network: None,
        tls: false,
        sni: None,
        skip_cert_verify: false,
        ws_path: None,
        ws_host: None,
        grpc_service: None,
        flow: None,
        reality_pubkey: None,
        reality_short_id: None,
        fingerprint: None,
        alpn: vec![],
        raw_link: raw.to_string(),
    })
}

fn parse_vless(url: &Url, raw: &str) -> Option<ParsedProxyNode> {
    let server = url.host_str()?.to_string();
    let port = url.port().unwrap_or(443);
    let uuid = url.username().to_string();
    if uuid.is_empty() {
        return None;
    }
    let q = query_map(url);
    let sec = q.get("security").map(String::as_str).unwrap_or("");
    let tls = matches!(sec, "tls" | "reality");
    let net = q.get("type").cloned().unwrap_or_else(|| "tcp".to_string());
    let name = fragment_name(url, &format!("VLESS {server}:{port}"));

    Some(ParsedProxyNode {
        id: stable_id(raw),
        name,
        kind: "vless".to_string(),
        server,
        port,
        uuid: Some(uuid),
        password: None,
        cipher: None,
        network: Some(net),
        tls,
        sni: q.get("sni").cloned().or_else(|| q.get("peer").cloned()),
        skip_cert_verify: q.get("allowinsecure").is_some_and(|v| v == "1" || v == "true"),
        ws_path: q.get("path").cloned(),
        ws_host: q.get("host").cloned(),
        grpc_service: q.get("servicename").cloned(),
        flow: q.get("flow").cloned(),
        reality_pubkey: q.get("pbk").cloned(),
        reality_short_id: q.get("sid").cloned(),
        fingerprint: q.get("fp").cloned(),
        alpn: q
            .get("alpn")
            .map(|a| a.split(',').map(|s| s.trim().to_string()).filter(|s| !s.is_empty()).collect())
            .unwrap_or_default(),
        raw_link: raw.to_string(),
    })
}

fn parse_trojan(url: &Url, raw: &str) -> Option<ParsedProxyNode> {
    let server = url.host_str()?.to_string();
    let port = url.port().unwrap_or(443);
    let password = url.username().to_string();
    let q = query_map(url);
    let name = fragment_name(url, &format!("Trojan {server}:{port}"));

    Some(ParsedProxyNode {
        id: stable_id(raw),
        name,
        kind: "trojan".to_string(),
        server,
        port,
        uuid: None,
        password: Some(password),
        cipher: None,
        network: q.get("type").cloned(),
        tls: true,
        sni: q.get("sni").cloned().or_else(|| q.get("peer").cloned()),
        skip_cert_verify: q.get("allowinsecure").is_some_and(|v| v == "1" || v == "true"),
        ws_path: q.get("path").cloned(),
        ws_host: q.get("host").cloned(),
        grpc_service: q.get("servicename").cloned(),
        flow: None,
        reality_pubkey: None,
        reality_short_id: None,
        fingerprint: q.get("fp").cloned(),
        alpn: q
            .get("alpn")
            .map(|a| a.split(',').map(|s| s.trim().to_string()).filter(|s| !s.is_empty()).collect())
            .unwrap_or_default(),
        raw_link: raw.to_string(),
    })
}

fn parse_hysteria2(url: &Url, raw: &str) -> Option<ParsedProxyNode> {
    let server = url.host_str()?.to_string();
    let port = url.port().unwrap_or(443);
    let password = url.username().to_string();
    let q = query_map(url);
    let name = fragment_name(url, &format!("Hysteria2 {server}:{port}"));

    Some(ParsedProxyNode {
        id: stable_id(raw),
        name,
        kind: "hysteria2".to_string(),
        server,
        port,
        uuid: None,
        password: Some(password),
        cipher: None,
        network: None,
        tls: true,
        sni: q.get("sni").cloned(),
        skip_cert_verify: q.get("insecure").is_some_and(|v| v == "1" || v == "true"),
        ws_path: None,
        ws_host: None,
        grpc_service: None,
        flow: None,
        reality_pubkey: None,
        reality_short_id: None,
        fingerprint: None,
        alpn: vec![],
        raw_link: raw.to_string(),
    })
}

fn parse_tuic(url: &Url, raw: &str) -> Option<ParsedProxyNode> {
    let server = url.host_str()?.to_string();
    let port = url.port().unwrap_or(443);
    let uuid = url.username().to_string();
    let password = url.password().unwrap_or_default().to_string();
    let q = query_map(url);
    let name = fragment_name(url, &format!("TUIC {server}:{port}"));

    Some(ParsedProxyNode {
        id: stable_id(raw),
        name,
        kind: "tuic".to_string(),
        server,
        port,
        uuid: Some(uuid),
        password: Some(password),
        cipher: None,
        network: None,
        tls: true,
        sni: q.get("sni").cloned(),
        skip_cert_verify: q.get("allow_insecure").is_some_and(|v| v == "1" || v == "true"),
        ws_path: None,
        ws_host: None,
        grpc_service: None,
        flow: None,
        reality_pubkey: None,
        reality_short_id: None,
        fingerprint: None,
        alpn: q
            .get("alpn")
            .map(|a| a.split(',').map(|s| s.trim().to_string()).filter(|s| !s.is_empty()).collect())
            .unwrap_or_default(),
        raw_link: raw.to_string(),
    })
}

fn parse_vmess(b64: &str, raw: &str) -> Option<ParsedProxyNode> {
    let json_text = decode_base64_flexible(b64)?;
    let v: serde_json::Value = serde_json::from_str(&json_text).ok()?;
    let server = v.get("add")?.as_str()?.to_string();
    let port = match v.get("port") {
        Some(serde_json::Value::Number(n)) => n.as_u64()? as u16,
        Some(serde_json::Value::String(s)) => s.parse::<u16>().ok()?,
        _ => return None,
    };
    let uuid = v.get("id")?.as_str()?.to_string();
    let name = v
        .get("ps")
        .and_then(|s| s.as_str())
        .filter(|s| !s.trim().is_empty())
        .map(str::to_string)
        .unwrap_or_else(|| format!("VMess {server}:{port}"));
    let tls = v.get("tls").and_then(|s| s.as_str()) == Some("tls");
    Some(ParsedProxyNode {
        id: stable_id(raw),
        name,
        kind: "vmess".to_string(),
        server,
        port,
        uuid: Some(uuid),
        password: None,
        cipher: Some("auto".to_string()),
        network: v.get("net").and_then(|s| s.as_str()).map(str::to_string),
        tls,
        sni: v.get("sni").and_then(|s| s.as_str()).filter(|s| !s.is_empty()).map(str::to_string),
        skip_cert_verify: false,
        ws_path: v.get("path").and_then(|s| s.as_str()).filter(|s| !s.is_empty()).map(str::to_string),
        ws_host: v.get("host").and_then(|s| s.as_str()).filter(|s| !s.is_empty()).map(str::to_string),
        grpc_service: None,
        flow: None,
        reality_pubkey: None,
        reality_short_id: None,
        fingerprint: v.get("fp").and_then(|s| s.as_str()).filter(|s| !s.is_empty()).map(str::to_string),
        alpn: vec![],
        raw_link: raw.to_string(),
    })
}

pub fn node_to_yaml_value(node: &ParsedProxyNode) -> Value {
    let mut m = Mapping::new();
    let ins = |m: &mut Mapping, k: &str, v: Value| {
        m.insert(Value::String(k.to_string()), v);
    };
    ins(&mut m, "name", Value::String(node.name.clone()));
    ins(&mut m, "type", Value::String(node.kind.clone()));
    ins(&mut m, "server", Value::String(node.server.clone()));
    ins(&mut m, "port", Value::Number(node.port.into()));
    ins(&mut m, "udp", Value::Bool(true));

    if let Some(u) = &node.uuid {
        ins(&mut m, "uuid", Value::String(u.clone()));
    }
    if let Some(p) = &node.password {
        ins(&mut m, "password", Value::String(p.clone()));
    }
    if let Some(c) = &node.cipher {
        ins(&mut m, "cipher", Value::String(c.clone()));
    }
    if node.kind == "vmess" {
        ins(&mut m, "alterId", Value::Number(0.into()));
    }
    if node.tls {
        ins(&mut m, "tls", Value::Bool(true));
    }
    if let Some(sni) = &node.sni {
        if node.kind == "vless" || node.kind == "vmess" {
            ins(&mut m, "servername", Value::String(sni.clone()));
        } else {
            ins(&mut m, "sni", Value::String(sni.clone()));
        }
    }
    if node.skip_cert_verify {
        ins(&mut m, "skip-cert-verify", Value::Bool(true));
    }
    if let Some(fp) = &node.fingerprint {
        ins(&mut m, "client-fingerprint", Value::String(fp.clone()));
    }
    if let Some(flow) = &node.flow {
        ins(&mut m, "flow", Value::String(flow.clone()));
    }
    if let Some(net) = &node.network
        && net != "tcp"
    {
        ins(&mut m, "network", Value::String(net.clone()));
        if net == "ws" {
            let mut ws = Mapping::new();
            if let Some(p) = &node.ws_path {
                ws.insert(Value::String("path".into()), Value::String(p.clone()));
            }
            if let Some(h) = &node.ws_host {
                let mut hdr = Mapping::new();
                hdr.insert(Value::String("Host".into()), Value::String(h.clone()));
                ws.insert(Value::String("headers".into()), Value::Mapping(hdr));
            }
            ins(&mut m, "ws-opts", Value::Mapping(ws));
        } else if net == "grpc"
            && let Some(svc) = &node.grpc_service
        {
            let mut grpc = Mapping::new();
            grpc.insert(Value::String("grpc-service-name".into()), Value::String(svc.clone()));
            ins(&mut m, "grpc-opts", Value::Mapping(grpc));
        }
    }
    if let Some(pbk) = &node.reality_pubkey {
        let mut r = Mapping::new();
        r.insert(Value::String("public-key".into()), Value::String(pbk.clone()));
        if let Some(sid) = &node.reality_short_id {
            r.insert(Value::String("short-id".into()), Value::String(sid.clone()));
        }
        ins(&mut m, "reality-opts", Value::Mapping(r));
    }
    if !node.alpn.is_empty() {
        ins(
            &mut m,
            "alpn",
            Value::Sequence(node.alpn.iter().cloned().map(Value::String).collect()),
        );
    }
    Value::Mapping(m)
}

pub fn synthesize_mihomo_yaml(nodes: &[ParsedProxyNode]) -> String {
    let proxy_vals: Vec<Value> = nodes.iter().map(node_to_yaml_value).collect();
    let names: Vec<Value> = nodes.iter().map(|n| Value::String(n.name.clone())).collect();

    let mut select_group = Mapping::new();
    select_group.insert(Value::String("name".into()), Value::String("PROXY".into()));
    select_group.insert(Value::String("type".into()), Value::String("select".into()));
    let mut select_list = vec![Value::String("Auto".into())];
    select_list.extend(names.clone());
    select_list.push(Value::String("DIRECT".into()));
    select_group.insert(Value::String("proxies".into()), Value::Sequence(select_list));

    let mut auto_group = Mapping::new();
    auto_group.insert(Value::String("name".into()), Value::String("Auto".into()));
    auto_group.insert(Value::String("type".into()), Value::String("url-test".into()));
    auto_group.insert(
        Value::String("url".into()),
        Value::String("https://www.gstatic.com/generate_204".into()),
    );
    auto_group.insert(Value::String("interval".into()), Value::Number(300.into()));
    auto_group.insert(Value::String("proxies".into()), Value::Sequence(names));

    let mut root = serde_yaml::from_str::<Mapping>(&crate::storage::default_yaml_template())
        .unwrap_or_default();
    root.insert(Value::String("proxies".into()), Value::Sequence(proxy_vals));
    root.insert(
        Value::String("proxy-groups".into()),
        Value::Sequence(vec![Value::Mapping(select_group), Value::Mapping(auto_group)]),
    );
    root.insert(
        Value::String("rules".into()),
        Value::Sequence(vec![
            Value::String("GEOIP,CN,DIRECT".into()),
            Value::String("MATCH,PROXY".into()),
        ]),
    );
    serde_yaml::to_string(&Value::Mapping(root)).unwrap_or_default()
}

pub fn inject_custom_nodes_into_yaml(yaml_text: &str, custom_nodes: &[ParsedProxyNode]) -> String {
    if custom_nodes.is_empty() {
        return yaml_text.to_string();
    }
    let Ok(mut root) = serde_yaml::from_str::<Mapping>(yaml_text) else {
        return yaml_text.to_string();
    };

    let proxies_key = Value::String("proxies".into());
    let mut proxies = root
        .get(&proxies_key)
        .and_then(|v| v.as_sequence())
        .cloned()
        .unwrap_or_default();

    let mut existing_names: HashSet<String> = proxies
        .iter()
        .filter_map(|p| p.get("name").and_then(|n| n.as_str()).map(str::to_string))
        .collect();

    let mut added_names = Vec::new();
    for node in custom_nodes {
        if existing_names.insert(node.name.clone()) {
            proxies.push(node_to_yaml_value(node));
            added_names.push(node.name.clone());
        }
    }
    root.insert(proxies_key, Value::Sequence(proxies));

    if !added_names.is_empty() {
        let groups_key = Value::String("proxy-groups".into());
        if let Some(groups) = root.get_mut(&groups_key).and_then(|v| v.as_sequence_mut())
            && let Some(first_group) = groups.first_mut().and_then(|g| g.as_mapping_mut())
        {
            let pkey = Value::String("proxies".into());
            let mut list = first_group
                .get(&pkey)
                .and_then(|v| v.as_sequence())
                .cloned()
                .unwrap_or_default();
            for n in added_names {
                list.push(Value::String(n));
            }
            first_group.insert(pkey, Value::Sequence(list));
        }
    }

    serde_yaml::to_string(&Value::Mapping(root)).unwrap_or_else(|_| yaml_text.to_string())
}
