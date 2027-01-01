## hiclash v2.0.0

- Built on Native Shell (`nsh 0.12.0` TSX + Rust `hiclash-native` engine) for `com.fimzen.hiclash`.
- Unified hidden-titlebar desktop main window + 4-state menu bar tray & 304pt quick popover.
- Full Mihomo core lifecycle, ephemeral controller auth, port conflict fallback (`7890` -> `17890+`), macOS TUN one-time helper authorization, and bundled `geoip.metadb` / `GeoSite.dat`.
- Real `tokio-rustls` TLS+SNI Cloudflare CDN optimizer, multi-protocol share-link parser, subscription importer & updater.
- Dual-layer Ed25519 signed updates: TSX OTA (`.nshpkg` / `.nshpatch`) and binary app delta updates.
