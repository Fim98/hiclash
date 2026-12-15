# hiclash

A lightweight, native macOS Menu Bar Clash client built with **SwiftUI + AppKit** and powered by **[Mihomo (Clash.Meta)](https://github.com/MetaCubeX/mihomo)**.

## Features

- **Native macOS Menu Bar Popover**: Pure AppKit `NSStatusItem` + `NSPopover` with system vibrancy, automatic dark/light adaptation, dynamic auto-height, and left/right/double-click support.
- **Full Mihomo Core**: Supports Shadowsocks / SS-2022, VLESS (TLS / REALITY), VMess, Trojan, Hysteria2, TUIC, WireGuard, `RULE-SET`, `GEOIP`, `Fake-IP`, and Enhanced Mode (TUN).
- **Zero-Conflict Architecture**: Runs Mihomo's External Controller on an ephemeral loopback port with a per-launch random secret; automatically falls back if the configured mixed port is busy on startup.
- **Preferences & Productivity**:
  - Live mixed-port hot switching (persisted across restarts and subscription updates)
  - macOS System Proxy toggle (`networksetup`) & Allow LAN toggle
  - Launch at Login (`~/Library/LaunchAgents/com.example.hiclash.plist`)
  - Built-in Auto-Updater: automatically checks GitHub Releases, downloads the matching `arm64`/`x86_64` package with live progress, verifies SHA-256 & code signature, swaps `hiclash.app` atomically, and relaunches
  - Remote subscription manager with traffic quota bar & one-click paste
  - Real-time traffic speed, active connections, streaming logs, and YAML editor
  - Bilingual UI (`简体中文` / `English` / `System`)

## Local Build

Requires macOS 13+ with Xcode Command Line Tools (`swiftc`, `iconutil`, `codesign`, `hdiutil`).

```bash
# Build dist/hiclash.app for the current Mac architecture (auto-downloads Mihomo if missing)
./scripts/build_macos.sh

# Build + package distributable .dmg and .zip
./scripts/build_macos.sh --version 1.0.0 --dmg
```

## GitHub Actions Releases

- **CI (`.github/workflows/ci.yml`)**: Automatically compiles `hiclash` on every push / PR to `main` and uploads a test artifact.
- **Release (`.github/workflows/release.yml`)**: Triggered automatically when pushing a version tag (e.g. `v1.0.0`) or manually via **Actions → Release → Run workflow**:
  - Builds both **Apple Silicon (`arm64`)** and **Intel (`x86_64`)** macOS packages
  - Packages drag-to-Applications `.dmg`, `.zip`, and SHA-256 checksums
  - Publishes them directly to **GitHub Releases**

```bash
git tag v1.0.0
git push origin v1.0.0
```
