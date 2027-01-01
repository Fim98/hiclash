use crate::cdn_optimizer;
use crate::models::{
    ConnectionRecord, CoreSnapshot, LogEntry, ProfileMeta, ProxyGroupView, ProxyNodeView, RuleInfo,
    TrafficStats,
};
use crate::share_parser;
use crate::storage;
use crate::system_proxy;
use rand::Rng;
use serde_yaml::{Mapping, Value};
use std::collections::HashMap;
use std::fs;
use std::io::{BufRead, BufReader, Write};
use std::path::PathBuf;
use std::process::{Child, ChildStdin, Command, Stdio};
use std::sync::{Arc, Mutex, OnceLock};
use std::time::{Duration, Instant};

#[derive(Default)]
struct EngineInner {
    child: Option<Child>,
    helper_stdin: Option<ChildStdin>,
    running: bool,
    running_privileged: bool,
    ext_ctl_addr: String,
    secret: String,
    listen_addr: String,
    mixed_port: u16,
    system_proxy: bool,
    tun_enabled: bool,
    tun_device: Option<String>,
    allow_lan: bool,
    mode: String,
    started_at: Option<Instant>,
    core_version: String,
    last_error: Option<String>,
    logs: Vec<LogEntry>,
    next_log_id: u64,
    last_up_total: u64,
    last_down_total: u64,
    stats: TrafficStats,
    delay_cache: HashMap<String, u64>,
}

pub struct MihomoManager {
    inner: Mutex<EngineInner>,
    rt: tokio::runtime::Runtime,
    http: reqwest::Client,
}

impl MihomoManager {
    pub fn global() -> &'static Self {
        static INST: OnceLock<MihomoManager> = OnceLock::new();
        INST.get_or_init(|| {
            let _ = storage::ensure_config_dirs();
            let prefs = storage::load_prefs();
            let port = prefs.mixed_port.unwrap_or(7890);
            let allow_lan = prefs.allow_lan.unwrap_or(false);
            let tun_enabled = prefs.tun_enabled.unwrap_or(false);
            let stats = storage::load_traffic_stats();

            let rt = tokio::runtime::Builder::new_multi_thread()
                .worker_threads(2)
                .enable_all()
                .build()
                .expect("tokio runtime");
            let http = reqwest::Client::builder()
                .timeout(Duration::from_secs(6))
                .no_proxy()
                .build()
                .expect("reqwest client");

            let mgr = MihomoManager {
                inner: Mutex::new(EngineInner {
                    listen_addr: format!("127.0.0.1:{port}"),
                    mixed_port: port,
                    allow_lan,
                    tun_enabled,
                    mode: "rule".to_string(),
                    core_version: "Mihomo".to_string(),
                    stats,
                    next_log_id: 1,
                    ..Default::default()
                }),
                rt,
                http,
            };
            mgr.push_log("info", "hiclash native engine initialized");
            let _ = mgr.sync_custom_nodes_profile(None, false);
            mgr
        })
    }

    pub fn push_log(&self, level: &str, message: &str) {
        if let Ok(mut g) = self.inner.lock() {
            let id = g.next_log_id;
            g.next_log_id += 1;
            g.logs.push(LogEntry {
                id,
                time: chrono::Local::now().format("%H:%M:%S").to_string(),
                level: level.to_string(),
                message: message.to_string(),
            });
            if g.logs.len() > 250 {
                let drop_n = g.logs.len() - 250;
                g.logs.drain(0..drop_n);
            }
        }
    }

    fn os_bin_dir() -> &'static str {
        if cfg!(target_os = "macos") {
            "macos"
        } else if cfg!(target_os = "windows") {
            "windows"
        } else {
            "linux"
        }
    }

    fn find_sidecar_dir() -> Option<PathBuf> {
        let os_dir = Self::os_bin_dir();
        let bin_name = if cfg!(target_os = "windows") { "mihomo.exe" } else { "mihomo" };

        let mut dirs = vec![
            PathBuf::from("assets").join("bin").join(os_dir),
            PathBuf::from("macos").join("bin"),
        ];

        if let Ok(exe) = std::env::current_exe()
            && let Some(dir) = exe.parent()
        {
            dirs.push(dir.to_path_buf());
            dirs.push(dir.join("../Resources/nsh/assets/assets/bin").join(os_dir));
            dirs.push(dir.join("../Resources/nsh/assets/bin").join(os_dir));
            dirs.push(dir.join("../Resources/nsh/assets"));
            dirs.push(dir.join("../Resources"));
        }

        dirs.into_iter().find(|d| d.join(bin_name).is_file())
    }

    fn find_mihomo_binary() -> Option<PathBuf> {
        let bin_name = if cfg!(target_os = "windows") { "mihomo.exe" } else { "mihomo" };
        Self::find_sidecar_dir().map(|d| d.join(bin_name))
    }

    #[cfg(target_os = "macos")]
    fn find_helper_binary() -> Option<PathBuf> {
        Self::find_sidecar_dir()
            .map(|d| d.join("hiclash-helper"))
            .filter(|p| p.is_file())
    }

    fn ensure_bundled_geodata(&self) {
        let Some(sidecar) = Self::find_sidecar_dir() else {
            return;
        };
        let cfg_dir = storage::config_dir();
        let _ = storage::ensure_config_dirs();

        for name in ["geoip.metadb", "GeoSite.dat"] {
            let src = sidecar.join(name);
            let Ok(src_meta) = fs::metadata(&src) else {
                continue;
            };
            if src_meta.len() < 1_000_000 {
                continue;
            }
            let dst = cfg_dir.join(name);
            let dst_len = fs::metadata(&dst).map(|m| m.len()).unwrap_or(0);
            if dst_len < 1_000_000 {
                let _ = fs::copy(&src, &dst);
            }
        }
    }

    fn pick_available_port(&self, preferred: u16, bind_host: &str) -> Result<(u16, bool), String> {
        for attempt in 0..6 {
            if system_proxy::is_port_available(preferred, bind_host) {
                return Ok((preferred, false));
            }
            if attempt < 5 {
                std::thread::sleep(Duration::from_millis(120));
            }
        }
        for candidate in [17890, 17891, 17892, system_proxy::pick_ephemeral_port()] {
            if candidate != preferred && system_proxy::is_port_available(candidate, bind_host) {
                return Ok((candidate, true));
            }
        }
        Err(format!("Port {preferred} is already in use"))
    }

    fn build_runtime_yaml(&self, preferred_port: u16, allow_lan: bool, tun: bool) -> Result<(String, u16, bool), String> {
        let raw_cfg = storage::ensure_default_config_yaml();
        let custom_nodes = storage::load_custom_nodes();
        let merged = share_parser::inject_custom_nodes_into_yaml(&raw_cfg, &custom_nodes);

        let mut root = serde_yaml::from_str::<Mapping>(&merged)
            .map_err(|e| format!("Invalid config.yaml: {e}"))?;

        let bind_host = if allow_lan { "0.0.0.0" } else { "127.0.0.1" };
        let (port, fell_back) = self.pick_available_port(preferred_port, bind_host)?;
        if fell_back {
            self.push_log(
                "warn",
                &format!("Port {preferred_port} is busy (e.g. another proxy); switched to {port}"),
            );
        }

        root.insert(Value::String("mixed-port".into()), Value::Number(port.into()));
        root.insert(Value::String("allow-lan".into()), Value::Bool(allow_lan));

        let mut tun_map = root
            .get("tun")
            .and_then(|v| v.as_mapping())
            .cloned()
            .unwrap_or_default();
        tun_map.insert(Value::String("enable".into()), Value::Bool(tun));
        if tun {
            tun_map.insert(Value::String("stack".into()), Value::String("mixed".into()));
            tun_map.insert(Value::String("auto-route".into()), Value::Bool(true));
            tun_map.insert(Value::String("auto-detect-interface".into()), Value::Bool(true));
        }
        root.insert(Value::String("tun".into()), Value::Mapping(tun_map));

        let yaml_str = serde_yaml::to_string(&Value::Mapping(root))
            .map_err(|e| format!("Failed to serialize runtime.yaml: {e}"))?;
        let runtime_path = storage::runtime_yaml_path();
        storage::write_bytes_atomic(&runtime_path, yaml_str.as_bytes())
            .map_err(|e| format!("Failed to write runtime.yaml: {e}"))?;
        Ok((runtime_path.to_string_lossy().into_owned(), port, fell_back))
    }

    pub fn start(&self) -> Result<String, String> {
        self.start_with_privilege(None)
    }

    fn start_with_privilege(&self, explicit_privileged: Option<bool>) -> Result<String, String> {
        {
            let mut g = self.inner.lock().map_err(|_| "lock poisoned")?;
            if let Some(child) = g.child.as_mut()
                && child.try_wait().ok().flatten().is_none()
            {
                return Ok(g.listen_addr.clone());
            }
            g.child = None;
            g.helper_stdin = None;
            g.running = false;
            g.last_error = None;
        }

        self.ensure_bundled_geodata();

        let prefs = storage::load_prefs();
        let req_port = prefs.mixed_port.unwrap_or(7890);
        let allow_lan = prefs.allow_lan.unwrap_or(false);
        let saved_tun = prefs.tun_enabled.unwrap_or(false);

        let mihomo_bin = Self::find_mihomo_binary().ok_or_else(|| {
            let msg = "Mihomo binary not found. Run ./scripts/prepare_sidecars.sh first.".to_string();
            if let Ok(mut g) = self.inner.lock() {
                g.last_error = Some(msg.clone());
            }
            self.push_log("warn", &msg);
            msg
        })?;

        #[cfg(target_os = "macos")]
        let want_privileged = match explicit_privileged {
            Some(v) => v,
            None => {
                if saved_tun {
                    if let Some(helper) = Self::find_helper_binary() {
                        system_proxy::is_tun_helper_authorized(&helper, &mihomo_bin)
                    } else {
                        false
                    }
                } else {
                    false
                }
            }
        };
        #[cfg(not(target_os = "macos"))]
        let want_privileged = explicit_privileged.unwrap_or(false);

        let spawn_bin: PathBuf = {
            #[cfg(target_os = "macos")]
            {
                if want_privileged {
                    PathBuf::from(system_proxy::PRIVILEGED_HELPER_PATH)
                } else {
                    mihomo_bin.clone()
                }
            }
            #[cfg(not(target_os = "macos"))]
            {
                mihomo_bin.clone()
            }
        };

        let (runtime_path, actual_port, _) =
            self.build_runtime_yaml(req_port, allow_lan, want_privileged)?;
        let ctl_port = system_proxy::pick_ephemeral_port();
        let ext_ctl = format!("127.0.0.1:{ctl_port}");
        let secret: String = (0..24)
            .map(|_| format!("{:x}", rand::thread_rng().gen_range(0..16)))
            .collect();

        let cfg_dir = storage::config_dir();
        let mut cmd = Command::new(&spawn_bin);
        cmd.args([
            "-d",
            &cfg_dir.to_string_lossy(),
            "-f",
            &runtime_path,
            "-ext-ctl",
            &ext_ctl,
            "-secret",
            &secret,
        ]);
        if want_privileged {
            cmd.stdin(Stdio::piped());
        } else {
            cmd.stdin(Stdio::null());
        }
        cmd.stdout(Stdio::piped()).stderr(Stdio::piped());

        let mut child = cmd
            .spawn()
            .map_err(|e| format!("Failed to spawn {}: {e}", spawn_bin.display()))?;

        let helper_stdin = if want_privileged { child.stdin.take() } else { None };
        let err_buf = Arc::new(Mutex::new(String::new()));

        if let Some(stdout) = child.stdout.take() {
            std::thread::spawn(move || {
                let reader = BufReader::new(stdout);
                for line in reader.lines().map_while(Result::ok) {
                    let trimmed = line.trim();
                    if !trimmed.is_empty() {
                        let lv = if trimmed.contains("level=error") || trimmed.contains("ERRO") {
                            "error"
                        } else if trimmed.contains("level=warning") || trimmed.contains("WARN") {
                            "warn"
                        } else {
                            "info"
                        };
                        MihomoManager::global().push_log(lv, trimmed);
                    }
                }
            });
        }
        if let Some(stderr) = child.stderr.take() {
            let err_buf_c = err_buf.clone();
            std::thread::spawn(move || {
                let reader = BufReader::new(stderr);
                for line in reader.lines().map_while(Result::ok) {
                    let trimmed = line.trim();
                    if !trimmed.is_empty() {
                        if let Ok(mut b) = err_buf_c.lock() {
                            if b.len() < 1024 {
                                b.push_str(trimmed);
                                b.push('\n');
                            }
                        }
                        MihomoManager::global().push_log("warn", trimmed);
                    }
                }
            });
        }

        let listen = format!("127.0.0.1:{actual_port}");
        {
            let mut g = self.inner.lock().map_err(|_| "lock poisoned")?;
            g.child = Some(child);
            g.helper_stdin = helper_stdin;
            g.running = true;
            g.running_privileged = want_privileged;
            g.ext_ctl_addr = ext_ctl.clone();
            g.secret = secret.clone();
            g.mixed_port = actual_port;
            g.listen_addr = listen.clone();
            g.allow_lan = allow_lan;
            g.tun_enabled = want_privileged;
            g.started_at = Some(Instant::now());
            g.last_error = None;
        }

        // Wait for Mihomo controller API to become ready
        let mut ready = false;
        for _ in 0..40 {
            let exited = {
                let mut g = self.inner.lock().unwrap();
                g.child
                    .as_mut()
                    .and_then(|c| c.try_wait().ok().flatten())
                    .is_some()
            };
            if exited {
                break;
            }
            if let Ok(ver) = self.ctl_request(reqwest::Method::GET, "/version", None)
                && let Some(v) = ver.get("version").and_then(|s| s.as_str())
            {
                if let Ok(mut g) = self.inner.lock() {
                    g.core_version = format!("Mihomo {v}");
                }
                ready = true;
                break;
            }
            std::thread::sleep(Duration::from_millis(85));
        }

        if !ready {
            self.stop(true);
            let detail = err_buf.lock().map(|b| b.trim().to_string()).unwrap_or_default();
            let msg = if detail.is_empty() {
                format!("Mihomo failed to start on {listen}")
            } else {
                detail
            };
            if let Ok(mut g) = self.inner.lock() {
                g.last_error = Some(msg.clone());
            }
            return Err(msg);
        }

        let priv_tag = if want_privileged { " [TUN]" } else { "" };
        self.push_log("info", &format!("Mihomo listening on {listen}{priv_tag}"));
        Ok(listen)
    }

    pub fn stop(&self, keep_sys_proxy: bool) {
        let (mut child_opt, stdin_opt, was_priv) = {
            let mut g = match self.inner.lock() {
                Ok(g) => g,
                Err(_) => return,
            };
            let child = g.child.take();
            let stdin = g.helper_stdin.take();
            let priv_flag = g.running_privileged;
            g.running = false;
            g.running_privileged = false;
            g.started_at = None;
            g.tun_device = None;
            if !keep_sys_proxy && g.system_proxy {
                g.system_proxy = false;
                let _ = system_proxy::set_system_proxy(false, "127.0.0.1", g.mixed_port);
            }
            (child, stdin, priv_flag)
        };

        if was_priv {
            if let Some(mut s) = stdin_opt {
                let _ = s.write_all(b"STOP\n");
                let _ = s.flush();
                drop(s);
            }
            if let Some(mut c) = child_opt {
                for _ in 0..30 {
                    if c.try_wait().ok().flatten().is_some() {
                        self.push_log("info", "Mihomo [TUN] stopped cleanly");
                        return;
                    }
                    std::thread::sleep(Duration::from_millis(80));
                }
                let _ = c.kill();
                let _ = c.wait();
            }
        } else if let Some(mut c) = child_opt.take() {
            let _ = c.kill();
            let _ = c.wait();
        }
        self.push_log("info", "Mihomo stopped");
    }

    /// Fast, non-blocking shutdown for NSH's `quit` listener (<200 ms budget).
    /// Avoids blocking sleeps that trigger trial OTA package rollback.
    pub fn stop_for_quit(&self) {
        let (mut child_opt, stdin_opt, was_priv, disable_sys_proxy, mixed_port) = {
            let mut g = match self.inner.lock() {
                Ok(g) => g,
                Err(_) => return,
            };
            let child = g.child.take();
            let stdin = g.helper_stdin.take();
            let priv_flag = g.running_privileged;
            let was_sys_proxy = g.system_proxy;
            let port = g.mixed_port;
            g.running = false;
            g.running_privileged = false;
            g.started_at = None;
            g.tun_device = None;
            g.system_proxy = false;
            (child, stdin, priv_flag, was_sys_proxy, port)
        };

        if was_priv {
            // `hiclash-helper` gracefully stops Mihomo on STOP or stdin EOF.
            if let Some(mut s) = stdin_opt {
                let _ = s.write_all(b"STOP\n");
                let _ = s.flush();
                drop(s);
            }
        } else if let Some(ref mut c) = child_opt {
            let _ = c.kill();
        }

        if disable_sys_proxy {
            system_proxy::disable_system_proxy_detached(mixed_port);
        }
    }

    fn ctl_request(
        &self,
        method: reqwest::Method,
        path: &str,
        body: Option<serde_json::Value>,
    ) -> Result<serde_json::Value, String> {
        let (addr, secret, running) = {
            let g = self.inner.lock().map_err(|_| "lock poisoned")?;
            (g.ext_ctl_addr.clone(), g.secret.clone(), g.running)
        };
        if !running || addr.is_empty() {
            return Err("Core is not running".into());
        }
        let url = format!("http://{addr}{path}");
        let client = self.http.clone();
        self.rt.block_on(async move {
            let mut req = client.request(method, &url).bearer_auth(&secret);
            if let Some(b) = body {
                req = req.json(&b);
            }
            let resp = req.send().await.map_err(|e| format!("Controller request failed: {e}"))?;
            let status = resp.status();
            if !status.is_success() {
                return Err(format!("Controller HTTP {status}"));
            }
            let text = resp.text().await.unwrap_or_default();
            if text.trim().is_empty() {
                return Ok(serde_json::Value::Null);
            }
            serde_json::from_str(&text).map_err(|e| format!("Invalid JSON: {e}"))
        })
    }

    pub fn fetch_snapshot(&self) -> CoreSnapshot {
        let cfg_path = storage::config_yaml_path().to_string_lossy().into_owned();
        let store = storage::load_profile_store();

        let mut snap = CoreSnapshot::empty(cfg_path);
        snap.active_profile_id = store.active_id;
        snap.profiles = store.profiles;

        let (running, sys_proxy, tun_enabled, allow_lan, listen_addr, mode, started_at, logs, last_err, core_ver, stats, delay_cache) = {
            let mut g = self.inner.lock().unwrap();
            if let Some(child) = g.child.as_mut()
                && let Ok(Some(status)) = child.try_wait()
            {
                g.child = None;
                g.helper_stdin = None;
                g.running = false;
                g.running_privileged = false;
                g.started_at = None;
                g.last_error = Some(format!("Mihomo exited unexpectedly ({status})"));
            }
            (
                g.running,
                g.system_proxy,
                g.tun_enabled,
                g.allow_lan,
                g.listen_addr.clone(),
                g.mode.clone(),
                g.started_at,
                g.logs.clone(),
                g.last_error.clone(),
                g.core_version.clone(),
                g.stats.clone(),
                g.delay_cache.clone(),
            )
        };

        snap.running = running;
        snap.system_proxy = sys_proxy;
        snap.tun_enabled = tun_enabled;
        snap.allow_lan = allow_lan;
        snap.listen_addr = listen_addr;
        snap.mode = mode;
        snap.uptime_secs = started_at.map(|t| t.elapsed().as_secs()).unwrap_or(0);
        snap.logs = logs;
        snap.last_error = last_err;
        snap.core_version = core_ver;
        snap.upload_total = stats.upload_total;
        snap.download_total = stats.download_total;

        if !running {
            return snap;
        }

        if let Ok(cfgs) = self.ctl_request(reqwest::Method::GET, "/configs", None) {
            if let Some(m) = cfgs.get("mode").and_then(|v| v.as_str()) {
                snap.mode = m.to_lowercase();
            }
            if let Some(al) = cfgs.get("allow-lan").and_then(|v| v.as_bool()) {
                snap.allow_lan = al;
            }
            if let Some(tun) = cfgs.get("tun") {
                let enabled = tun.get("enable").and_then(|v| v.as_bool()).unwrap_or(false);
                snap.tun_enabled = enabled;
                snap.tun_device = tun.get("device").and_then(|v| v.as_str()).map(str::to_string);
            }
        }

        if let Ok(proxies_val) = self.ctl_request(reqwest::Method::GET, "/proxies", None)
            && let Some(map) = proxies_val.get("proxies").and_then(|v| v.as_object())
        {
            for (name, item) in map {
                let ptype = item.get("type").and_then(|v| v.as_str()).unwrap_or("");
                if let Some(all_arr) = item.get("all").and_then(|v| v.as_array()) {
                    if name == "GLOBAL" {
                        continue;
                    }
                    let now = item.get("now").and_then(|v| v.as_str()).unwrap_or("").to_string();
                    let all = all_arr.iter().filter_map(|v| v.as_str().map(str::to_string)).collect();
                    let url = item.get("testUrl").and_then(|v| v.as_str()).unwrap_or("").to_string();
                    snap.groups.push(ProxyGroupView {
                        name: name.clone(),
                        group_type: ptype.to_lowercase(),
                        now,
                        all,
                        url,
                    });
                } else {
                    let delay_ms = item
                        .get("history")
                        .and_then(|h| h.as_array())
                        .and_then(|arr| arr.last())
                        .and_then(|e| e.get("delay"))
                        .and_then(|d| d.as_u64())
                        .filter(|d| *d > 0)
                        .or_else(|| delay_cache.get(name).copied());
                    snap.proxies.push(ProxyNodeView {
                        name: name.clone(),
                        kind: ptype.to_string(),
                        endpoint: String::new(),
                        supported: true,
                        delay_ms,
                        delay_error: None,
                    });
                }
            }
            snap.groups.sort_by(|a, b| a.name.cmp(&b.name));
        }

        if let Ok(rules_val) = self.ctl_request(reqwest::Method::GET, "/rules", None)
            && let Some(arr) = rules_val.get("rules").and_then(|v| v.as_array())
        {
            for (idx, r) in arr.iter().take(300).enumerate() {
                let rule_type = r.get("type").and_then(|v| v.as_str()).unwrap_or("").to_string();
                let payload = r.get("payload").and_then(|v| v.as_str()).unwrap_or("").to_string();
                let target = r.get("proxy").and_then(|v| v.as_str()).unwrap_or("").to_string();
                snap.rules.push(RuleInfo {
                    index: idx + 1,
                    raw: format!("{rule_type},{payload},{target}"),
                    rule_type,
                    payload,
                    target,
                });
            }
        }

        if let Ok(conns_val) = self.ctl_request(reqwest::Method::GET, "/connections", None) {
            let up_tot = conns_val.get("uploadTotal").and_then(|v| v.as_u64()).unwrap_or(0);
            let down_tot = conns_val.get("downloadTotal").and_then(|v| v.as_u64()).unwrap_or(0);
            if let Ok(mut g) = self.inner.lock() {
                let dup = up_tot.saturating_sub(g.last_up_total);
                let ddown = down_tot.saturating_sub(g.last_down_total);
                g.last_up_total = up_tot;
                g.last_down_total = down_tot;
                g.stats.upload_total += dup;
                g.stats.download_total += ddown;
                snap.upload_speed = dup;
                snap.download_speed = ddown;
                snap.upload_total = g.stats.upload_total;
                snap.download_total = g.stats.download_total;
            }
            if let Some(arr) = conns_val.get("connections").and_then(|v| v.as_array()) {
                snap.active_connections = arr.len() as u64;
                for c in arr.iter().take(120) {
                    let id = c.get("id").and_then(|v| v.as_str()).unwrap_or("").to_string();
                    let meta = c.get("metadata");
                    let host = meta
                        .and_then(|m| m.get("host").and_then(|v| v.as_str()))
                        .filter(|s| !s.is_empty())
                        .or_else(|| meta.and_then(|m| m.get("destinationIP").and_then(|v| v.as_str())))
                        .unwrap_or("unknown");
                    let port = meta.and_then(|m| m.get("destinationPort").and_then(|v| v.as_str())).unwrap_or("");
                    let target = if port.is_empty() { host.to_string() } else { format!("{host}:{port}") };
                    let inbound = meta.and_then(|m| m.get("type").and_then(|v| v.as_str())).unwrap_or("Mixed").to_string();
                    let rule = c.get("rule").and_then(|v| v.as_str()).unwrap_or("").to_string();
                    let chain = c
                        .get("chains")
                        .and_then(|v| v.as_array())
                        .map(|a| a.iter().filter_map(|x| x.as_str().map(str::to_string)).collect())
                        .unwrap_or_default();
                    let upload = c.get("upload").and_then(|v| v.as_u64()).unwrap_or(0);
                    let download = c.get("download").and_then(|v| v.as_u64()).unwrap_or(0);
                    let started_at = c.get("start").and_then(|v| v.as_str()).unwrap_or("").to_string();
                    snap.connections.push(ConnectionRecord {
                        id,
                        inbound,
                        target,
                        rule,
                        chain,
                        upload,
                        download,
                        active: true,
                        started_at,
                    });
                }
            }
        }

        snap
    }

    pub fn set_mode(&self, mode: &str) -> Result<(), String> {
        if let Ok(mut g) = self.inner.lock() {
            g.mode = mode.to_string();
        }
        let _ = self.ctl_request(
            reqwest::Method::PATCH,
            "/configs",
            Some(serde_json::json!({ "mode": mode })),
        );
        self.push_log("info", &format!("Mode switched to {mode}"));
        Ok(())
    }

    pub fn set_system_proxy(&self, enable: bool) -> Result<String, String> {
        let is_running = self.inner.lock().map(|g| g.running).unwrap_or(false);
        if enable && !is_running {
            self.start()?;
        }
        let (port, tun_enabled) = self
            .inner
            .lock()
            .map(|g| (g.mixed_port, g.tun_enabled))
            .unwrap_or((7890, false));
        let msg = system_proxy::set_system_proxy(enable, "127.0.0.1", port)?;
        let ext_tun = if enable && !tun_enabled {
            system_proxy::detect_external_tun_route()
        } else {
            None
        };
        if let Ok(mut g) = self.inner.lock() {
            g.system_proxy = enable;
            if let Some(ref iface) = ext_tun {
                g.last_error = Some(format!(
                    "Detected active external VPN/TUN ({iface}); quit Clash Verge or disable its TUN mode to avoid routing conflict."
                ));
            } else if enable {
                g.last_error = None;
            }
        }
        self.push_log("info", &msg);
        if let Some(iface) = ext_tun {
            let warn = format!(
                "Warning: {iface} is capturing system routes (e.g. Clash Verge TUN)"
            );
            self.push_log("warn", &warn);
            return Ok(format!("{msg} · Note: {iface} active"));
        }
        Ok(msg)
    }

    pub fn set_allow_lan(&self, allow: bool) -> Result<(), String> {
        let mut prefs = storage::load_prefs();
        prefs.allow_lan = Some(allow);
        let _ = storage::save_prefs(&prefs);
        if let Ok(mut g) = self.inner.lock() {
            g.allow_lan = allow;
        }
        let _ = self.ctl_request(
            reqwest::Method::PATCH,
            "/configs",
            Some(serde_json::json!({ "allow-lan": allow })),
        );
        Ok(())
    }

    pub fn set_mixed_port(&self, port: u16) -> Result<String, String> {
        let mut prefs = storage::load_prefs();
        prefs.mixed_port = Some(port);
        let _ = storage::save_prefs(&prefs);
        let _ = self.ctl_request(
            reqwest::Method::PATCH,
            "/configs",
            Some(serde_json::json!({ "mixed-port": port })),
        );
        let listen = format!("127.0.0.1:{port}");
        if let Ok(mut g) = self.inner.lock() {
            g.mixed_port = port;
            g.listen_addr = listen.clone();
            if g.system_proxy {
                let _ = system_proxy::set_system_proxy(true, "127.0.0.1", port);
            }
        }
        Ok(listen)
    }

    pub fn set_tun_mode(&self, enable: bool) -> Result<(), String> {
        #[cfg(target_os = "macos")]
        {
            if enable {
                let helper = Self::find_helper_binary()
                    .ok_or_else(|| "Bundled hiclash-helper binary not found".to_string())?;
                let mihomo = Self::find_mihomo_binary()
                    .ok_or_else(|| "Bundled mihomo binary not found".to_string())?;
                if !system_proxy::is_tun_helper_authorized(&helper, &mihomo) {
                    system_proxy::authorize_tun_helper(
                        &helper,
                        &mihomo,
                        "hiclash needs administrator privileges once to enable Enhanced Mode (TUN).",
                    )?;
                }
            }

            let mut prefs = storage::load_prefs();
            prefs.tun_enabled = Some(enable);
            let _ = storage::save_prefs(&prefs);

            let was_running = self.inner.lock().map(|g| g.running).unwrap_or(false);
            if was_running {
                self.stop(true);
                self.start_with_privilege(Some(enable))?;
            } else if let Ok(mut g) = self.inner.lock() {
                g.tun_enabled = enable;
            }
            return Ok(());
        }

        #[cfg(not(target_os = "macos"))]
        {
            let mut prefs = storage::load_prefs();
            prefs.tun_enabled = Some(enable);
            let _ = storage::save_prefs(&prefs);
            if let Ok(mut g) = self.inner.lock() {
                g.tun_enabled = enable;
            }
            let _ = self.ctl_request(
                reqwest::Method::PATCH,
                "/configs",
                Some(serde_json::json!({ "tun": { "enable": enable } })),
            );
            Ok(())
        }
    }

    pub fn select_proxy(&self, group: &str, proxy: &str) -> Result<(), String> {
        let encoded = url::form_urlencoded::byte_serialize(group.as_bytes()).collect::<String>();
        self.ctl_request(
            reqwest::Method::PUT,
            &format!("/proxies/{encoded}"),
            Some(serde_json::json!({ "name": proxy })),
        )?;
        self.push_log("info", &format!("Proxy {group} -> {proxy}"));
        Ok(())
    }

    pub fn test_node_delay(&self, proxy: &str) -> Result<u64, String> {
        let encoded = url::form_urlencoded::byte_serialize(proxy.as_bytes()).collect::<String>();
        let val = self.ctl_request(
            reqwest::Method::GET,
            &format!("/proxies/{encoded}/delay?timeout=5000&url=https://www.gstatic.com/generate_204"),
            None,
        )?;
        let delay = val.get("delay").and_then(|v| v.as_u64()).ok_or("No delay returned")?;
        if let Ok(mut g) = self.inner.lock() {
            g.delay_cache.insert(proxy.to_string(), delay);
        }
        Ok(delay)
    }

    pub fn close_connection(&self, id: &str) -> Result<(), String> {
        let _ = self.ctl_request(reqwest::Method::DELETE, &format!("/connections/{id}"), None);
        Ok(())
    }

    pub fn close_all_connections(&self) {
        let _ = self.ctl_request(reqwest::Method::DELETE, "/connections", None);
    }

    pub fn clear_logs(&self) {
        if let Ok(mut g) = self.inner.lock() {
            g.logs.clear();
        }
    }

    pub fn reset_traffic_stats(&self) {
        if let Ok(mut g) = self.inner.lock() {
            g.stats = TrafficStats::default();
            let _ = storage::save_traffic_stats(&g.stats);
        }
    }

    pub fn apply_config_yaml(&self, yaml_text: &str) -> Result<(), String> {
        serde_yaml::from_str::<serde_yaml::Value>(yaml_text)
            .map_err(|e| format!("Invalid YAML syntax: {e}"))?;
        let store = storage::load_profile_store();
        storage::write_bytes_atomic(&storage::config_yaml_path(), yaml_text.as_bytes())
            .map_err(|e| format!("Write failed: {e}"))?;
        storage::write_bytes_atomic(&storage::profile_yaml_path(&store.active_id), yaml_text.as_bytes())
            .map_err(|e| format!("Write failed: {e}"))?;

        let (was_running, was_priv) = self
            .inner
            .lock()
            .map(|g| (g.running, g.running_privileged))
            .unwrap_or((false, false));
        if was_running {
            let prefs = storage::load_prefs();
            let (rt_path, _, _) = self.build_runtime_yaml(
                prefs.mixed_port.unwrap_or(7890),
                prefs.allow_lan.unwrap_or(false),
                was_priv,
            )?;
            let _ = self.ctl_request(
                reqwest::Method::PUT,
                "/configs?force=true",
                Some(serde_json::json!({ "path": rt_path })),
            );
        }
        Ok(())
    }

    pub fn add_subscription(&self, name: &str, raw_url: &str) -> Result<ProfileMeta, String> {
        let url_str = raw_url.trim();
        if url_str.is_empty() {
            return Err("Subscription URL is empty".into());
        }
        if share_parser::looks_like_share_links(url_str) {
            return self.import_share_links(url_str, name);
        }

        let proxy_port = {
            let g = self.inner.lock().unwrap();
            g.running.then_some(g.mixed_port)
        };
        let (body, userinfo) = self.fetch_subscription_with_fallback(url_str, proxy_port)?;
        let yaml_text = Self::normalize_subscription_body(&body)?;

        let id = format!("sub-{}", chrono::Utc::now().timestamp_millis());
        let final_name = if name.trim().is_empty() {
            url::Url::parse(url_str)
                .ok()
                .and_then(|u| u.host_str().map(str::to_string))
                .unwrap_or_else(|| "Subscription".to_string())
        } else {
            name.trim().to_string()
        };

        let (node_count, rule_count) = storage::count_nodes_and_rules(&yaml_text);
        let (up, down, total, expire) = parse_subscription_userinfo(userinfo.as_deref());
        let meta = ProfileMeta {
            id: id.clone(),
            name: final_name,
            url: Some(url_str.to_string()),
            updated_at: chrono::Local::now().format("%Y-%m-%d %H:%M").to_string(),
            node_count,
            rule_count,
            upload_used: up,
            download_used: down,
            total_quota: total,
            expire_ts: expire,
        };

        storage::write_bytes_atomic(&storage::profile_yaml_path(&id), yaml_text.as_bytes())
            .map_err(|e| format!("Failed to save profile: {e}"))?;

        let mut store = storage::load_profile_store();
        store.active_id = id;
        store.profiles.push(meta.clone());
        let _ = storage::save_profile_store(&store);
        let _ = self.apply_config_yaml(&yaml_text);
        Ok(meta)
    }

    pub fn update_profile(&self, id: &str) -> Result<ProfileMeta, String> {
        let mut store = storage::load_profile_store();
        let idx = store
            .profiles
            .iter()
            .position(|p| p.id == id)
            .ok_or_else(|| "Profile not found".to_string())?;
        let url_str = store.profiles[idx]
            .url
            .clone()
            .filter(|u| !u.trim().is_empty())
            .ok_or_else(|| "Local profile has no remote URL".to_string())?;

        let proxy_port = {
            let g = self.inner.lock().unwrap();
            g.running.then_some(g.mixed_port)
        };
        let (body, userinfo) = self.fetch_subscription_with_fallback(&url_str, proxy_port)?;
        let yaml_text = Self::normalize_subscription_body(&body)?;
        let (node_count, rule_count) = storage::count_nodes_and_rules(&yaml_text);
        let (up, down, total, expire) = parse_subscription_userinfo(userinfo.as_deref());

        storage::write_bytes_atomic(&storage::profile_yaml_path(id), yaml_text.as_bytes())
            .map_err(|e| format!("Failed to save profile: {e}"))?;
        let _ = fs::remove_file(storage::profile_backup_path(id));

        let meta = &mut store.profiles[idx];
        meta.updated_at = chrono::Local::now().format("%Y-%m-%d %H:%M").to_string();
        meta.node_count = node_count;
        meta.rule_count = rule_count;
        if up.is_some() { meta.upload_used = up; }
        if down.is_some() { meta.download_used = down; }
        if total.is_some() { meta.total_quota = total; }
        if expire.is_some() { meta.expire_ts = expire; }
        let updated = meta.clone();

        let is_active = store.active_id == id;
        let _ = storage::save_profile_store(&store);
        if is_active {
            self.apply_config_yaml(&yaml_text)?;
        }
        self.push_log("info", &format!("Updated subscription: {}", updated.name));
        Ok(updated)
    }

    pub fn update_all_profiles(&self) -> Result<usize, String> {
        let store = storage::load_profile_store();
        let ids: Vec<String> = store
            .profiles
            .into_iter()
            .filter(|p| p.url.as_ref().is_some_and(|u| !u.trim().is_empty()))
            .map(|p| p.id)
            .collect();
        let mut ok_count = 0usize;
        for id in ids {
            if self.update_profile(&id).is_ok() {
                ok_count += 1;
            }
        }
        Ok(ok_count)
    }

    fn normalize_subscription_body(body: &str) -> Result<String, String> {
        if share_parser::looks_like_share_links(body) {
            let nodes = share_parser::parse_many(body);
            if nodes.is_empty() {
                return Err("No supported nodes found in subscription".into());
            }
            Ok(share_parser::synthesize_mihomo_yaml(&nodes))
        } else {
            serde_yaml::from_str::<serde_yaml::Value>(body)
                .map_err(|e| format!("Subscription is neither YAML nor share links: {e}"))?;
            Ok(body.to_string())
        }
    }

    pub fn sync_custom_nodes_profile(
        &self,
        custom_name: Option<&str>,
        reload_running: bool,
    ) -> Result<Option<ProfileMeta>, String> {
        const CUSTOM_PROFILE_ID: &str = "custom-nodes";
        let custom = storage::load_custom_nodes();
        let mut store = storage::load_profile_store();

        // Remove legacy per-import `nodes-*` profiles created by earlier builds.
        let mut removed_active = false;
        let legacy_ids: Vec<String> = store
            .profiles
            .iter()
            .filter(|p| p.id.starts_with("nodes-") && p.url.is_none())
            .map(|p| p.id.clone())
            .collect();
        for lid in &legacy_ids {
            if store.active_id == *lid {
                removed_active = true;
            }
            let _ = fs::remove_file(storage::profile_yaml_path(lid));
            let _ = fs::remove_file(storage::profile_backup_path(lid));
        }
        store
            .profiles
            .retain(|p| !(p.id.starts_with("nodes-") && p.url.is_none()));

        if custom.is_empty() {
            if store.profiles.len() > 1 {
                if store.active_id == CUSTOM_PROFILE_ID {
                    removed_active = true;
                }
                store.profiles.retain(|p| p.id != CUSTOM_PROFILE_ID);
                let _ = fs::remove_file(storage::profile_yaml_path(CUSTOM_PROFILE_ID));
                let _ = fs::remove_file(storage::profile_backup_path(CUSTOM_PROFILE_ID));
            }
            if removed_active
                && let Some(first) = store.profiles.first()
            {
                store.active_id = first.id.clone();
            }
            if !legacy_ids.is_empty() || removed_active {
                let _ = storage::save_profile_store(&store);
            }
            return Ok(None);
        }

        let yaml_text = share_parser::synthesize_mihomo_yaml(&custom);
        storage::write_bytes_atomic(&storage::profile_yaml_path(CUSTOM_PROFILE_ID), yaml_text.as_bytes())
            .map_err(|e| format!("Failed to save custom nodes profile: {e}"))?;
        let (node_count, rule_count) = storage::count_nodes_and_rules(&yaml_text);

        let existing_idx = store.profiles.iter().position(|p| p.id == CUSTOM_PROFILE_ID);
        let final_name = custom_name
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_string)
            .or_else(|| existing_idx.map(|i| store.profiles[i].name.clone()))
            .unwrap_or_else(|| "Custom Nodes".to_string());

        let meta = ProfileMeta {
            id: CUSTOM_PROFILE_ID.to_string(),
            name: final_name,
            url: None,
            updated_at: chrono::Local::now().format("%Y-%m-%d %H:%M").to_string(),
            node_count,
            rule_count,
            upload_used: None,
            download_used: None,
            total_quota: None,
            expire_ts: None,
        };

        if let Some(idx) = existing_idx {
            store.profiles[idx] = meta.clone();
        } else {
            store.profiles.push(meta.clone());
        }

        if removed_active || !store.profiles.iter().any(|p| p.id == store.active_id) {
            store.active_id = CUSTOM_PROFILE_ID.to_string();
        }

        let _ = storage::save_profile_store(&store);

        if reload_running {
            let active_yaml = fs::read_to_string(storage::profile_yaml_path(&store.active_id))
                .unwrap_or_else(|_| yaml_text.clone());
            let _ = self.apply_config_yaml(&active_yaml);
        }

        Ok(Some(meta))
    }

    pub fn import_share_links(&self, raw: &str, custom_name: &str) -> Result<ProfileMeta, String> {
        let nodes = share_parser::parse_many(raw);
        if nodes.is_empty() {
            return Err("No valid share links found".into());
        }
        let mut custom = storage::load_custom_nodes();
        for n in &nodes {
            if let Some(existing) = custom.iter_mut().find(|c| {
                c.id == n.id || (c.kind == n.kind && c.server == n.server && c.port == n.port && c.name == n.name)
            }) {
                *existing = n.clone();
            } else {
                custom.push(n.clone());
            }
        }
        storage::save_custom_nodes(&custom).map_err(|e| format!("Failed to save custom nodes: {e}"))?;

        let label = (!custom_name.trim().is_empty()).then_some(custom_name.trim());
        self.sync_custom_nodes_profile(label, true)?
            .ok_or_else(|| "Failed to sync custom nodes group".to_string())
    }

    pub fn delete_custom_node(&self, id: &str) -> Result<(), String> {
        let mut nodes = storage::load_custom_nodes();
        nodes.retain(|n| n.id != id);
        storage::save_custom_nodes(&nodes).map_err(|e| e.to_string())?;
        let _ = self.sync_custom_nodes_profile(None, true);
        Ok(())
    }

    pub fn select_profile(&self, id: &str) -> Result<(), String> {
        let path = storage::profile_yaml_path(id);
        let yaml = fs::read_to_string(&path).map_err(|_| "Profile file not found".to_string())?;
        let mut store = storage::load_profile_store();
        store.active_id = id.to_string();
        let _ = storage::save_profile_store(&store);
        self.apply_config_yaml(&yaml)
    }

    pub fn delete_profile(&self, id: &str) -> Result<(), String> {
        let mut store = storage::load_profile_store();
        if store.profiles.len() <= 1 {
            return Err("Cannot delete the last profile".into());
        }
        store.profiles.retain(|p| p.id != id);
        let _ = fs::remove_file(storage::profile_yaml_path(id));
        let _ = fs::remove_file(storage::profile_backup_path(id));
        if store.active_id == id {
            store.active_id = store.profiles[0].id.clone();
            let _ = storage::save_profile_store(&store);
            let _ = self.select_profile(&store.active_id);
        } else {
            let _ = storage::save_profile_store(&store);
        }
        Ok(())
    }

    pub fn apply_cdn_host(&self, host: &str, target_node: Option<&str>) -> Result<usize, String> {
        let store = storage::load_profile_store();
        let yaml = fs::read_to_string(storage::config_yaml_path())
            .unwrap_or_else(|_| storage::ensure_default_config_yaml());
        let (next_yaml, count) =
            cdn_optimizer::apply_preferred_host(&yaml, &store.active_id, host, target_node)?;
        self.apply_config_yaml(&next_yaml)?;
        Ok(count)
    }

    pub fn expand_cdn_nodes(&self, hosts: &[String], target_node: Option<&str>) -> Result<usize, String> {
        let store = storage::load_profile_store();
        let yaml = fs::read_to_string(storage::config_yaml_path())
            .unwrap_or_else(|_| storage::ensure_default_config_yaml());
        let (next_yaml, count) =
            cdn_optimizer::expand_preferred_nodes(&yaml, &store.active_id, hosts, target_node)?;
        self.apply_config_yaml(&next_yaml)?;
        Ok(count)
    }

    pub fn restore_cdn_original(&self) -> Result<(), String> {
        let store = storage::load_profile_store();
        let backup = storage::profile_backup_path(&store.active_id);
        let orig = fs::read_to_string(&backup).map_err(|_| "No backup found for active profile")?;
        let _ = fs::remove_file(&backup);
        self.apply_config_yaml(&orig)
    }

    fn fetch_subscription_with_fallback(
        &self,
        url_str: &str,
        proxy_port: Option<u16>,
    ) -> Result<(String, Option<String>), String> {
        self.rt.block_on(async move {
            if let Some(port) = proxy_port {
                let proxy_url = format!("http://127.0.0.1:{port}");
                if let Ok(proxy) = reqwest::Proxy::all(&proxy_url)
                    && let Ok(client) = reqwest::Client::builder()
                        .proxy(proxy)
                        .timeout(Duration::from_secs(15))
                        .build()
                    && let Ok(res) = client.get(url_str).header("User-Agent", "clash-verge/v2.0").send().await
                    && res.status().is_success()
                {
                    let info = res
                        .headers()
                        .get("subscription-userinfo")
                        .and_then(|v| v.to_str().ok())
                        .map(str::to_string);
                    let text = res.text().await.map_err(|e| e.to_string())?;
                    return Ok((text, info));
                }
            }

            let direct = reqwest::Client::builder()
                .no_proxy()
                .timeout(Duration::from_secs(20))
                .build()
                .map_err(|e| e.to_string())?;
            let res = direct
                .get(url_str)
                .header("User-Agent", "clash-verge/v2.0")
                .send()
                .await
                .map_err(|e| format!("Subscription request failed: {e}"))?;
            if !res.status().is_success() {
                return Err(format!("Subscription HTTP {}", res.status()));
            }
            let info = res
                .headers()
                .get("subscription-userinfo")
                .and_then(|v| v.to_str().ok())
                .map(str::to_string);
            let text = res.text().await.map_err(|e| e.to_string())?;
            Ok((text, info))
        })
    }
}

fn parse_subscription_userinfo(header: Option<&str>) -> (Option<u64>, Option<u64>, Option<u64>, Option<u64>) {
    let Some(raw) = header else {
        return (None, None, None, None);
    };
    let mut up = None;
    let mut down = None;
    let mut total = None;
    let mut expire = None;
    for part in raw.split(';') {
        if let Some((k, v)) = part.trim().split_once('=')
            && let Ok(num) = v.trim().parse::<u64>()
        {
            match k.trim().to_lowercase().as_str() {
                "upload" => up = Some(num),
                "download" => down = Some(num),
                "total" => total = Some(num),
                "expire" => expire = Some(num),
                _ => {}
            }
        }
    }
    (up, down, total, expire)
}
