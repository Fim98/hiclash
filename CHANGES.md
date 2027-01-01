## hiclash v2.0.15

- Fixed OTA updates reverting after restart by removing custom `dataDir` from `nsh.json` so NSH's JS updater and macOS launcher both use `~/Library/Application Support/com.fimzen.hiclash/updates/`, while keeping Mihomo user configs, subscriptions, and geodata in `~/.config/hiclash/`.
- Fixed app quit cleanup exceeding NSH's 200 ms quit-listener timeout (which risked rolling back trial OTA packages) by making `stop_core_sync()` signal `hiclash-helper` non-blockingly and disable system proxy in a detached command.

## hiclash v2.0.14

- Verified end-to-end GitHub Actions Release build with strictly older delta base selection and Cargo caching.

## hiclash v2.0.13

- Updated updater repository and release channel URLs to `Fim98/hiclash` following the repository rename.

## hiclash v2.0.12

- Enabled periodic background update checks (on launch + every 4h) and silent download/verification for both OTA patches and binary updates.
- Replaced the bottom OTA banner in `TrayPopover` with a minimal dismissible `"更新"` capsule (`×` to dismiss, click to install & restart).

## hiclash v2.0.11

- Removed the redundant Quick Panel button from the main window header strip.
- Switched to menu-bar-first launch matching original `hiclash`: the app starts silently in the menu bar (`TrayPopover` primary) and opens the main window on demand from the popover or app reopen.

## hiclash v2.0.10

- Removed the redundant native `NSMenu` from `Tray.set` to match original `hiclash` behavior and avoid macOS Liquid Glass low-contrast menu rendering over dark menu bars/windows; tray interaction now uses the rounded `TrayPopover`.

## hiclash v2.0.9

- Removed CDN Optimizer from the sidebar, Overview summary cards, and tray popover.
- Grouped all direct share-link imports (`vless://`, `vmess://`, `ss://`, `trojan://`, `hy2://`, etc.) into a single `Custom Nodes` (`自建节点`) profile instead of creating separate `Imported (1)` cards per link, automatically consolidating legacy `nodes-*` entries on startup.
- Kept the active subscription selected when importing or deleting custom nodes and hot-reloaded Mihomo with the updated custom node list.

## hiclash v2.0.8

- Temporarily removed the read-only Rules page from sidebar navigation to keep the desktop shell focused (Mihomo's underlying routing rule engine remains unchanged).

## hiclash v2.0.7

- Fixed dark-mode text, placeholder, and caret colors across all `<Input>` fields via shared `INPUT_CLS`.
- Added missing `dark:text-zinc-400` variants in `TrayPopover` core info rows and boosted contrast for muted counters, indices, and dark-mode translucent surfaces (`Sidebar` and `TrayPopover`).

## hiclash v2.0.6

- Completed full Chinese (`zh-CN`) and English (`en`) localization across all pages, tray popover, application menu, toasts, and updater status messages.
- Fixed update check on the default Stable channel by omitting `channel` when checking the default release manifest instead of passing an undeclared `"stable"` key.

## hiclash v2.0.5

- Fixed reactive prop capture in `DelayPill`, `Btn`, `Pill`, and `ProgressBar` so node latencies, button states, and progress bars update live in place without switching tabs.
- Streamed latency results into `snapshot().proxies` as each node probe resolves during `testGroupNodes` for instant feedback.

## hiclash v2.0.4

- Fixed macOS `set_system_proxy` to detect the primary active network service (`route -n get default`), explicitly enable `-setwebproxystate` / `-setsecurewebproxystate` / `-setsocksfirewallproxystate on`, and verify applied proxy state.
- Added external TUN conflict detection (`detect_external_tun_route`) so users get an actionable warning if another VPN/Clash Verge TUN interface is intercepting traffic.
- Added synchronous shutdown cleanup (`stopCoreSync`) on app quit and brief port-reclaim polling in `pick_available_port`.

## hiclash v2.0.3

- Refined UI architecture and visual craft using native macOS sidebar vibrancy, continuous squircle curves, hairline-divided row groups (eliminating nested card cages), tabular numerals (`tabular-nums`), and calibrated `160ms` ease-out transitions.
- Replaced decorative status/count capsule clutter with clean typographic hierarchy across Overview, Proxies, Profiles, CDN, Connections, Rules, Settings, and Tray Popover.

## hiclash v2.0.2

- Replaced square popup backdrop on `TrayPopover` with a transparent shadowed popup window hosting a `14px` rounded, `NSVisualEffectView` (`popover`) blurred container and hairline border for native macOS rounded corners.
- Replaced hand-drawn tray SVGs with pixel-exact original `hiclash` 36x36 artwork wrapped as template `.svg` assets so macOS menu bar icons keep authentic cat silhouettes and adapt cleanly to light/dark menu bars.
- Removed the reactive signal write inside `effect` in `SettingsPage`.

## hiclash v2.0.1

- Switched menu bar tray icons to crisp monochrome vector `.svg` template icons that automatically adapt to macOS light/dark menu bars and wallpapers.
- Replaced text `"Env"` / `›` placeholders with native vector SVG icons (`copy` -> `check`, `window`, `chevron-right`, `settings`, `power`, and full sidebar navigation icons).
- Redesigned the Tray Popover with `backdrop: "popover"` + `sizeToContent: "height"`, borderless compact switches, and zero bottom dead space.
- Added Appearance switcher (`Auto / Light / Dark`) via `setColorScheme` in Settings.
