use std::net::{SocketAddr, TcpListener};
use std::path::Path;

pub fn is_port_available(port: u16, host: &str) -> bool {
    let addr = format!("{host}:{port}");
    addr.parse::<SocketAddr>()
        .ok()
        .and_then(|sa| TcpListener::bind(sa).ok())
        .is_some()
}

pub fn pick_ephemeral_port() -> u16 {
    TcpListener::bind("127.0.0.1:0")
        .ok()
        .and_then(|l| l.local_addr().ok())
        .map(|a| a.port())
        .unwrap_or(19090)
}

pub fn open_config_dir(path: &Path) -> Result<(), String> {
    #[cfg(target_os = "macos")]
    let mut cmd = {
        let mut c = std::process::Command::new("open");
        c.arg(path);
        c
    };
    #[cfg(target_os = "windows")]
    let mut cmd = {
        let mut c = std::process::Command::new("explorer");
        c.arg(path);
        c
    };
    #[cfg(all(not(target_os = "macos"), not(target_os = "windows")))]
    let mut cmd = {
        let mut c = std::process::Command::new("xdg-open");
        c.arg(path);
        c
    };

    cmd.spawn()
        .map(|_| ())
        .map_err(|e| format!("Failed to open directory: {e}"))
}

#[cfg(target_os = "macos")]
pub const PRIVILEGED_DIR: &str = "/Library/Application Support/hiclash";
#[cfg(target_os = "macos")]
pub const PRIVILEGED_HELPER_PATH: &str = "/Library/Application Support/hiclash/hiclash-helper";
#[cfg(target_os = "macos")]
pub const PRIVILEGED_MIHOMO_PATH: &str = "/Library/Application Support/hiclash/mihomo";
#[cfg(target_os = "macos")]
pub const PRIVILEGED_STAMP_PATH: &str = "/Library/Application Support/hiclash/version.sha256";

#[cfg(target_os = "macos")]
fn sha256_file_hex(path: &Path) -> Option<String> {
    use sha2::{Digest, Sha256};
    let bytes = std::fs::read(path).ok()?;
    let digest = Sha256::digest(&bytes);
    Some(digest.iter().map(|b| format!("{b:02x}")).collect())
}

#[cfg(target_os = "macos")]
pub fn compute_privileged_stamp(helper_path: &Path, mihomo_path: &Path) -> Option<String> {
    let h = sha256_file_hex(helper_path)?;
    let m = sha256_file_hex(mihomo_path)?;
    Some(format!("{h}:{m}"))
}

#[cfg(target_os = "macos")]
pub fn is_tun_helper_authorized(helper_path: &Path, mihomo_path: &Path) -> bool {
    use std::os::unix::fs::MetadataExt;

    let Ok(dir_meta) = std::fs::symlink_metadata(PRIVILEGED_DIR) else {
        return false;
    };
    if !dir_meta.is_dir() || dir_meta.uid() != 0 || (dir_meta.mode() & 0o022) != 0 {
        return false;
    }

    let Ok(helper_meta) = std::fs::symlink_metadata(PRIVILEGED_HELPER_PATH) else {
        return false;
    };
    if !helper_meta.is_file()
        || helper_meta.uid() != 0
        || (helper_meta.mode() & 0o4000) == 0
        || (helper_meta.mode() & 0o100) == 0
        || (helper_meta.mode() & 0o022) != 0
    {
        return false;
    }

    let Ok(mihomo_meta) = std::fs::symlink_metadata(PRIVILEGED_MIHOMO_PATH) else {
        return false;
    };
    if !mihomo_meta.is_file()
        || mihomo_meta.uid() != 0
        || (mihomo_meta.mode() & 0o100) == 0
        || (mihomo_meta.mode() & 0o022) != 0
    {
        return false;
    }

    let Some(expected) = compute_privileged_stamp(helper_path, mihomo_path) else {
        return false;
    };
    let Ok(installed) = std::fs::read_to_string(PRIVILEGED_STAMP_PATH) else {
        return false;
    };
    installed.trim() == expected
}

#[cfg(target_os = "macos")]
pub fn authorize_tun_helper(
    helper_path: &Path,
    mihomo_path: &Path,
    prompt: &str,
) -> Result<(), String> {
    let stamp = compute_privileged_stamp(helper_path, mihomo_path)
        .ok_or_else(|| "Failed to hash bundled TUN helper binaries".to_string())?;

    let sh_quote = |s: &str| format!("'{}'", s.replace('\'', "'\\''"));
    let as_quote = |s: &str| s.replace('\\', "\\\\").replace('"', "\\\"");

    let dir_q = sh_quote(PRIVILEGED_DIR);
    let helper_src_q = sh_quote(&helper_path.to_string_lossy());
    let mihomo_src_q = sh_quote(&mihomo_path.to_string_lossy());
    let helper_tmp_q = sh_quote(&format!("{PRIVILEGED_DIR}/hiclash-helper.tmp"));
    let mihomo_tmp_q = sh_quote(&format!("{PRIVILEGED_DIR}/mihomo.tmp"));
    let helper_dst_q = sh_quote(PRIVILEGED_HELPER_PATH);
    let mihomo_dst_q = sh_quote(PRIVILEGED_MIHOMO_PATH);
    let stamp_dst_q = sh_quote(PRIVILEGED_STAMP_PATH);
    let stamp_q = sh_quote(&stamp);

    let shell_cmd = [
        format!("mkdir -p {dir_q}"),
        format!("chown root:wheel {dir_q}"),
        format!("chmod 755 {dir_q}"),
        format!("cp -f {helper_src_q} {helper_tmp_q}"),
        format!("cp -f {mihomo_src_q} {mihomo_tmp_q}"),
        format!("chown root:wheel {helper_tmp_q} {mihomo_tmp_q}"),
        format!("chmod 4755 {helper_tmp_q}"),
        format!("chmod 755 {mihomo_tmp_q}"),
        format!("mv -f {helper_tmp_q} {helper_dst_q}"),
        format!("mv -f {mihomo_tmp_q} {mihomo_dst_q}"),
        format!("printf '%s\\n' {stamp_q} > {stamp_dst_q}"),
        format!("chown root:wheel {stamp_dst_q}"),
        format!("chmod 644 {stamp_dst_q}"),
    ]
    .join(" && ");

    let script = format!(
        "do shell script \"{}\" with prompt \"{}\" with administrator privileges",
        as_quote(&shell_cmd),
        as_quote(prompt)
    );

    let out = std::process::Command::new("/usr/bin/osascript")
        .args(["-e", &script])
        .output()
        .map_err(|e| format!("Failed to launch osascript: {e}"))?;

    if !out.status.success() {
        let stderr = String::from_utf8_lossy(&out.stderr).trim().to_string();
        if stderr.to_lowercase().contains("cancel") || stderr.contains("-128") {
            return Err("Administrator authorization cancelled".to_string());
        }
        return Err(if stderr.is_empty() {
            "Administrator authorization failed".to_string()
        } else {
            stderr
        });
    }

    if !is_tun_helper_authorized(helper_path, mihomo_path) {
        return Err("TUN helper verification failed after authorization".to_string());
    }
    Ok(())
}

#[cfg(target_os = "macos")]
fn detect_primary_network_service() -> Option<String> {
    use std::process::Command;

    let route_out = Command::new("/sbin/route")
        .args(["-n", "get", "default"])
        .output()
        .ok()?;
    let route_str = String::from_utf8_lossy(&route_out.stdout);
    let dev = route_str
        .lines()
        .map(str::trim)
        .find_map(|l| l.strip_prefix("interface:").map(|v| v.trim().to_string()))?;

    let order_out = Command::new("/usr/sbin/networksetup")
        .arg("-listnetworkserviceorder")
        .output()
        .ok()?;
    let order_str = String::from_utf8_lossy(&order_out.stdout);
    let mut current_service: Option<String> = None;
    for raw in order_str.lines() {
        let trimmed = raw.trim();
        if trimmed.starts_with('(')
            && let Some(close_idx) = trimmed.find(')')
        {
            let name = trimmed[close_idx + 1..].trim();
            if !name.is_empty() && !name.starts_with('*') {
                current_service = Some(name.to_string());
            } else {
                current_service = None;
            }
        } else if trimmed.contains(&format!("Device: {dev}"))
            && let Some(svc) = current_service.take()
        {
            return Some(svc);
        }
    }
    None
}

#[cfg(target_os = "macos")]
pub fn detect_external_tun_route() -> Option<String> {
    use std::process::Command;
    let out = Command::new("/sbin/route")
        .args(["-n", "get", "8.8.8.8"])
        .output()
        .ok()?;
    let s = String::from_utf8_lossy(&out.stdout);
    s.lines()
        .map(str::trim)
        .find_map(|l| l.strip_prefix("interface:").map(|v| v.trim().to_string()))
        .filter(|iface| iface.starts_with("utun"))
}

#[cfg(not(target_os = "macos"))]
pub fn detect_external_tun_route() -> Option<String> {
    None
}

#[cfg(target_os = "macos")]
fn verify_web_proxy(service: &str, expected_port: u16) -> bool {
    let Ok(out) = std::process::Command::new("/usr/sbin/networksetup")
        .args(["-getwebproxy", service])
        .output()
    else {
        return false;
    };
    let s = String::from_utf8_lossy(&out.stdout);
    let enabled = s.lines().any(|l| l.trim() == "Enabled: Yes");
    let port_ok = s
        .lines()
        .any(|l| l.trim() == format!("Port: {expected_port}"));
    enabled && port_ok
}

#[cfg(target_os = "macos")]
pub fn set_system_proxy(enable: bool, host: &str, port: u16) -> Result<String, String> {
    use std::process::Command;

    let out = Command::new("/usr/sbin/networksetup")
        .arg("-listallnetworkservices")
        .output()
        .map_err(|e| format!("networksetup failed: {e}"))?;
    let stdout = String::from_utf8_lossy(&out.stdout);
    let mut services: Vec<String> = stdout
        .lines()
        .map(|l| l.trim())
        .filter(|l| !l.is_empty() && !l.starts_with('*') && !l.starts_with("An asterisk"))
        .map(str::to_string)
        .collect();

    let primary = detect_primary_network_service();
    if let Some(ref p) = primary
        && !services.iter().any(|s| s == p)
    {
        services.insert(0, p.clone());
    }

    let port_str = port.to_string();
    let mut updated = Vec::new();
    let mut verified_primary = false;

    for svc in &services {
        if enable {
            let r1 = Command::new("/usr/sbin/networksetup")
                .args(["-setwebproxy", svc, host, &port_str])
                .status();
            let r2 = Command::new("/usr/sbin/networksetup")
                .args(["-setsecurewebproxy", svc, host, &port_str])
                .status();
            let r3 = Command::new("/usr/sbin/networksetup")
                .args(["-setsocksfirewallproxy", svc, host, &port_str])
                .status();
            let s1 = Command::new("/usr/sbin/networksetup")
                .args(["-setwebproxystate", svc, "on"])
                .status();
            let s2 = Command::new("/usr/sbin/networksetup")
                .args(["-setsecurewebproxystate", svc, "on"])
                .status();
            let s3 = Command::new("/usr/sbin/networksetup")
                .args(["-setsocksfirewallproxystate", svc, "on"])
                .status();
            let _ = Command::new("/usr/sbin/networksetup")
                .args([
                    "-setproxybypassdomains",
                    svc,
                    "127.0.0.1",
                    "localhost",
                    "*.local",
                    "10.0.0.0/8",
                    "172.16.0.0/12",
                    "192.168.0.0/16",
                ])
                .status();
            if r1.is_ok_and(|s| s.success())
                && r2.is_ok_and(|s| s.success())
                && r3.is_ok_and(|s| s.success())
                && s1.is_ok_and(|s| s.success())
                && s2.is_ok_and(|s| s.success())
                && s3.is_ok_and(|s| s.success())
            {
                if primary.as_deref() == Some(svc.as_str()) || svc.eq_ignore_ascii_case("Wi-Fi") {
                    verified_primary = verified_primary || verify_web_proxy(svc, port);
                }
                updated.push(svc.as_str());
            }
        } else {
            let _ = Command::new("/usr/sbin/networksetup")
                .args(["-setwebproxystate", svc, "off"])
                .status();
            let _ = Command::new("/usr/sbin/networksetup")
                .args(["-setsecurewebproxystate", svc, "off"])
                .status();
            let _ = Command::new("/usr/sbin/networksetup")
                .args(["-setsocksfirewallproxystate", svc, "off"])
                .status();
            updated.push(svc.as_str());
        }
    }

    if enable {
        if updated.is_empty() {
            return Err("No active macOS network service updated".to_string());
        }
        let target_label = primary
            .as_deref()
            .unwrap_or_else(|| updated.first().copied().unwrap_or("Network"));
        if !verified_primary && primary.is_some() {
            return Err(format!(
                "System proxy set on {target_label} ({host}:{port}) but verification failed"
            ));
        }
        Ok(format!("System proxy -> {target_label} ({host}:{port})"))
    } else {
        Ok("System proxy disabled".to_string())
    }
}

#[cfg(target_os = "windows")]
pub fn set_system_proxy(enable: bool, host: &str, port: u16) -> Result<String, String> {
    use std::process::Command;
    let reg_path = r"HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings";
    let enable_val = if enable { "1" } else { "0" };
    Command::new("reg")
        .args(["add", reg_path, "/v", "ProxyEnable", "/t", "REG_DWORD", "/d", enable_val, "/f"])
        .status()
        .map_err(|e| format!("reg failed: {e}"))?;
    if enable {
        let server = format!("{host}:{port}");
        Command::new("reg")
            .args(["add", reg_path, "/v", "ProxyServer", "/t", "REG_SZ", "/d", &server, "/f"])
            .status()
            .map_err(|e| format!("reg failed: {e}"))?;
        let bypass = "localhost;127.*;10.*;172.16.*;192.168.*;<local>";
        let _ = Command::new("reg")
            .args(["add", reg_path, "/v", "ProxyOverride", "/t", "REG_SZ", "/d", bypass, "/f"])
            .status();
    }
    Ok(if enable {
        format!("System proxy set to {host}:{port}")
    } else {
        "System proxy disabled".to_string()
    })
}

#[cfg(all(not(target_os = "macos"), not(target_os = "windows")))]
pub fn set_system_proxy(enable: bool, host: &str, port: u16) -> Result<String, String> {
    use std::process::Command;
    if enable {
        let _ = Command::new("gsettings")
            .args(["set", "org.gnome.system.proxy", "mode", "manual"])
            .status();
        let _ = Command::new("gsettings")
            .args(["set", "org.gnome.system.proxy.http", "host", host])
            .status();
        let _ = Command::new("gsettings")
            .args(["set", "org.gnome.system.proxy.http", "port", &port.to_string()])
            .status();
        let _ = Command::new("gsettings")
            .args(["set", "org.gnome.system.proxy.https", "host", host])
            .status();
        let _ = Command::new("gsettings")
            .args(["set", "org.gnome.system.proxy.https", "port", &port.to_string()])
            .status();
        let _ = Command::new("gsettings")
            .args(["set", "org.gnome.system.proxy.socks", "host", host])
            .status();
        let _ = Command::new("gsettings")
            .args(["set", "org.gnome.system.proxy.socks", "port", &port.to_string()])
            .status();
        Ok(format!("GNOME proxy set to {host}:{port}"))
    } else {
        let _ = Command::new("gsettings")
            .args(["set", "org.gnome.system.proxy", "mode", "none"])
            .status();
        Ok("System proxy disabled".to_string())
    }
}

/// Disables OS system proxy without blocking NSH's 200 ms quit listener window.
pub fn disable_system_proxy_detached(port: u16) {
    #[cfg(target_os = "macos")]
    {
        use std::process::{Command, Stdio};
        let port_str = port.to_string();
        let script = r#"
expected="$1"
/usr/sbin/networksetup -listallnetworkservices | while IFS= read -r svc; do
  case "$svc" in
    ""|"An asterisk"*|\**) continue ;;
  esac
  if /usr/sbin/networksetup -getwebproxy "$svc" 2>/dev/null | grep -q "^Port: ${expected}$"; then
    /usr/sbin/networksetup -setwebproxystate "$svc" off >/dev/null 2>&1 || true
    /usr/sbin/networksetup -setsecurewebproxystate "$svc" off >/dev/null 2>&1 || true
    /usr/sbin/networksetup -setsocksfirewallproxystate "$svc" off >/dev/null 2>&1 || true
  fi
done
"#;
        let _ = Command::new("/bin/sh")
            .args(["-c", script, "_", &port_str])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn();
    }
    #[cfg(not(target_os = "macos"))]
    {
        let _ = port;
        std::thread::spawn(move || {
            let _ = set_system_proxy(false, "127.0.0.1", port);
        });
    }
}
