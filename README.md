# hiclash (NSH Commercial Redesign)

- **Bundle ID**: `com.fimzen.hiclash`
- **Architecture**: Native Shell (`nsh 0.12.0+`) — `--template mixed` (`src/` TSX + Tailwind 4 + `ext/hiclash-native/` Rust `nshm`)
- **Targets**: macOS (14+), Windows (10 1809+), Linux (GTK 4.14+) first; iOS / Android design specs aligned for phase 2
- **Update Strategy**:
  - **Layer 1 (OTA Hot Update)**: Signed `.nshpkg` + `.nshpatch` differential updates via `nsh/updater`
  - **Layer 2 (App Binary Diff)**: Signed full installer + zstd binary delta patches with proxy-aware transport (`set_updater_transport`)

## Interactive HTML Design Prototype

Open [design/index.html](./design/index.html) directly in your browser (zero external dependencies, works offline via `file://`):

- **桌面联动**: Interactive Main Window + Tray Bar & Popover with real-time shared state (switch between macOS / Windows 11 / Linux GTK 4 shells)
- **快捷面板**: Focused Tray Popover preview showing every drill-down sub-route
- **移动端设计**: Side-by-side iOS & Android design specs synced to the same live state
- **设计规范**: Color tokens, brand/tray icons, component states, and NSH Tailwind 4 mapping
