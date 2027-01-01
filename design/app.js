/* ==========================================================================
   hiclash (com.fimzen.hiclash) — Interactive NSH Design Prototype Engine
   Single shared state simulates NSH fine-grained signals across:
   Main Window · System Tray (4 states) · Popover · iOS · Android
   ========================================================================== */

(function () {
  "use strict";

  // --------------------------------------------------------------------------
  // Minimal Inline SVG Icons
  // --------------------------------------------------------------------------
  const ICONS = {
    overview: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7" height="9" rx="2"/><rect x="14" y="3" width="7" height="5" rx="2"/><rect x="14" y="12" width="7" height="9" rx="2"/><rect x="3" y="16" width="7" height="5" rx="2"/></svg>',
    proxies: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M3.6 9h16.8M3.6 15h16.8"/><path d="M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/></svg>',
    profiles: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M4 6h16M4 12h16M4 18h10"/><circle cx="18" cy="18" r="2.5"/></svg>',
    cdn: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M13 2 4 14h7l-1 8 9-12h-7l1-8z"/></svg>',
    connections: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M4 17l5-5 4 4 7-7"/><path d="M14 9h6v6"/></svg>',
    logs: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M4 6h16M4 11h12M4 16h14M4 20h8"/></svg>',
    rules: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M3 5h18M6 12h12M10 19h4"/></svg>',
    settings: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09a1.65 1.65 0 0 0-1-1.51 1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09a1.65 1.65 0 0 0 1.51-1 1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33h.01a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51h.01a1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82v.01a1.65 1.65 0 0 0 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"/></svg>',
    copy: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>',
    bolt: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M13 2 4 14h7l-1 8 9-12h-7l1-8z"/></svg>',
    chevronR: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m9 18 6-6-6-6"/></svg>',
    chevronL: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m15 18-6-6 6-6"/></svg>',
    spark: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l1.9 5.8L20 11l-6.1 2.2L12 19l-1.9-5.8L4 11l6.1-2.2z"/></svg>',
    shield: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 2 4 5v6c0 5.5 3.4 9.7 8 11 4.6-1.3 8-5.5 8-11V5l-8-3z"/><path d="m9 12 2 2 4-4"/></svg>',
    home: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="m3 10 9-7 9 7v10a2 2 0 0 1-2 2h-4v-7H9v7H5a2 2 0 0 1-2-2z"/></svg>',
  };

  // --------------------------------------------------------------------------
  // Bilingual Labels
  // --------------------------------------------------------------------------
  const I18N = {
    zh: {
      canvasDesktop: "桌面联动",
      canvasPopover: "快捷面板",
      canvasMobile: "移动端设计",
      canvasTokens: "设计规范",
      themeSystem: "跟随系统",
      themeLight: "浅色",
      themeDark: "深色",
      running: "运行中",
      stopped: "已停止",
      start: "启动内核",
      stop: "停止内核",
      modeRule: "规则",
      modeGlobal: "全局",
      modeDirect: "直连",
      systemProxy: "系统代理",
      tunMode: "增强模式 TUN",
      allowLan: "局域网共享",
      launchLogin: "开机自启",
      mixedPort: "混合端口",
      traffic: "实时速率",
      copyEnv: "复制代理命令",
      openMain: "主窗口",
      quickPanel: "快捷面板",
      testAll: "一键测速",
      testing: "测速中...",
      navMain: "核心",
      navTraffic: "观测",
      navSystem: "系统",
      navOverview: "仪表盘",
      navProxies: "代理节点",
      navProfiles: "订阅与自建",
      navCdn: "CDN 优选",
      navConnections: "实时连接",
      navLogs: "实时日志",
      navRules: "分流规则",
      navSettings: "设置与更新",
      currentProfile: "当前订阅",
      updateAll: "全部更新",
      importPlaceholder: "粘贴订阅 URL 或分享链接（ss:// vless:// hy2://）...",
      importBtn: "导入",
      editYaml: "YAML 编辑",
      popGalleryTitle: "菜单栏快捷面板 · 全子路由设计稿",
      popGalleryDesc: "304pt 轻量悬浮面板，与桌面主窗口共享同一套 NSH signal 状态；首卡片支持直接点击交互下钻。",
      mobTitle: "移动端设计稿（二期规划 · iOS & Android）",
      mobDesc: "与桌面端共享同一套视觉 Token、图标语言与实时状态，点击连接球或切换 Tab 可直接体验交互。",
      dsTitle: "hiclash 商业设计规范 & NSH Tailwind 4 映射",
      dsDesc: "com.fimzen.hiclash 统一语义色板、四态托盘图标、字体标尺、交互组件及 nsh.json 主题映射。",
    },
    en: {
      canvasDesktop: "Desktop",
      canvasPopover: "Tray Popover",
      canvasMobile: "Mobile Specs",
      canvasTokens: "Design System",
      themeSystem: "System",
      themeLight: "Light",
      themeDark: "Dark",
      running: "Running",
      stopped: "Stopped",
      start: "Start Core",
      stop: "Stop Core",
      modeRule: "Rule",
      modeGlobal: "Global",
      modeDirect: "Direct",
      systemProxy: "System Proxy",
      tunMode: "TUN Mode",
      allowLan: "Allow LAN",
      launchLogin: "Launch at Login",
      mixedPort: "Mixed Port",
      traffic: "Traffic",
      copyEnv: "Copy Shell Env",
      openMain: "Main Window",
      quickPanel: "Quick Panel",
      testAll: "Test Latency",
      testing: "Testing...",
      navMain: "Core",
      navTraffic: "Inspect",
      navSystem: "System",
      navOverview: "Overview",
      navProxies: "Proxies",
      navProfiles: "Profiles",
      navCdn: "CDN Optimizer",
      navConnections: "Connections",
      navLogs: "Logs",
      navRules: "Rules",
      navSettings: "Settings & OTA",
      currentProfile: "Active Profile",
      updateAll: "Update All",
      importPlaceholder: "Paste subscription URL or share link (ss:// vless:// hy2://)...",
      importBtn: "Import",
      editYaml: "Edit YAML",
      popGalleryTitle: "Tray Popover · All Sub-Routes",
      popGalleryDesc: "Compact 304pt floating panel sharing live NSH signals with the main window; first card is interactive.",
      mobTitle: "Mobile Design Specs (Phase 2 · iOS & Android)",
      mobDesc: "Shares the same visual tokens, icon language, and live state. Tap the orb or tabs to interact.",
      dsTitle: "hiclash Design System & NSH Tailwind 4 Mapping",
      dsDesc: "Unified semantic palette, 4-state tray icons, typography scale, components, and nsh.json tokens.",
    },
  };

  // --------------------------------------------------------------------------
  // Shared Application State
  // --------------------------------------------------------------------------
  const state = {
    canvas: "desktop",
    os: "macos",
    theme: localStorage.getItem("hiclash-design-theme") || "system",
    lang: "zh",
    page: "overview",
    popoverOpen: true,
    popoverRoute: "home",
    popoverGroup: "节点选择",
    mobileTabIos: "home",
    mobileTabAndroid: "home",

    // Core Proxy State
    running: true,
    mode: "rule",
    systemProxy: true,
    tunEnabled: false,
    togglingTun: false,
    allowLan: false,
    launchAtLogin: true,
    listenAddr: "127.0.0.1:7890",
    coreVersion: "Mihomo v1.19.35",
    uptimeSecs: 4928,

    // Speed & History
    upSpeed: 284 * 1024,
    downSpeed: 1842 * 1024,
    upTotal: 14.8 * 1024 * 1024 * 1024,
    downTotal: 89.3 * 1024 * 1024 * 1024,
    upHistory: [120, 180, 140, 260, 310, 210, 190, 280, 340, 290, 240, 284],
    downHistory: [980, 1420, 1180, 1650, 2240, 1790, 1520, 1980, 2410, 2050, 1680, 1842],

    // Proxy Groups & Nodes
    selectedGroup: "节点选择",
    nodeSearch: "",
    nodeSort: "default",
    testingGroup: false,
    groups: [
      { name: "节点选择", type: "select", now: "🇭🇰 香港 IEPL 01" },
      { name: "自动选择", type: "url-test", now: "🇸🇬 新加坡 GIA 02" },
      { name: "CDN-Auto", type: "url-test", now: "icook.hk · 38ms" },
      { name: "AI 服务", type: "select", now: "🇺🇸 硅谷 Hysteria2" },
      { name: "流媒体", type: "select", now: "🇹🇼 台湾 住宅 IP" },
    ],
    nodes: [
      { name: "🇭🇰 香港 IEPL 01", kind: "VLESS-REALITY", region: "HK", delay: 24, group: ["节点选择", "自动选择", "流媒体"] },
      { name: "🇭🇰 香港 BGP 02", kind: "Hysteria2", region: "HK", delay: 31, group: ["节点选择", "自动选择"] },
      { name: "🇸🇬 新加坡 GIA 02", kind: "VLESS-REALITY", region: "SG", delay: 42, group: ["节点选择", "自动选择", "AI 服务"] },
      { name: "🇸🇬 新加坡 直连 03", kind: "SS-2022", region: "SG", delay: 58, group: ["节点选择", "自动选择"] },
      { name: "🇯🇵 东京 软银 01", kind: "Trojan", region: "JP", delay: 63, group: ["节点选择", "自动选择", "AI 服务", "流媒体"] },
      { name: "🇯🇵 大阪 IPLC 02", kind: "VLESS-REALITY", region: "JP", delay: 71, group: ["节点选择", "流媒体"] },
      { name: "🇹🇼 台湾 住宅 IP", kind: "Trojan", region: "TW", delay: 49, group: ["节点选择", "流媒体"] },
      { name: "🇺🇸 硅谷 Hysteria2", kind: "Hysteria2", region: "US", delay: 138, group: ["节点选择", "AI 服务", "流媒体"] },
      { name: "🇺🇸 洛杉矶 CN2 02", kind: "VLESS-REALITY", region: "US", delay: 152, group: ["节点选择", "AI 服务"] },
      { name: "🇬🇧 伦敦 边缘 01", kind: "VMess", region: "GB", delay: 214, group: ["节点选择"] },
      { name: "icook.hk · 38ms", kind: "CDN-WS-TLS", region: "CF", delay: 38, group: ["CDN-Auto", "节点选择"] },
      { name: "shopify.com · 46ms", kind: "CDN-WS-TLS", region: "CF", delay: 46, group: ["CDN-Auto"] },
    ],

    // Profiles & Custom Nodes
    activeProfileId: "pro-main",
    profiles: [
      { id: "pro-main", name: "Fimzen Pro 专线", url: "https://sub.fimzen.com/api/v1/client?token=***", used: 186, total: 500, expire: "2027-06-30", nodes: 42, rules: 1284, updated: "08:42" },
      { id: "pro-backup", name: "Cloudflare 自建优选池", url: "https://edge.fimzen.net/cf.yaml", used: 24, total: 200, expire: "2027-12-31", nodes: 18, rules: 640, updated: "昨天" },
      { id: "pro-dev", name: "办公内网分流", url: "", used: 0, total: 0, expire: "长期", nodes: 6, rules: 312, updated: "12-28" },
    ],
    customNodes: [
      { id: "c1", name: "自建 · 东京 Oracle", kind: "VLESS-REALITY", host: "jp.fimzen.net:443" },
      { id: "c2", name: "自建 · 美西 CF-Edge", kind: "Hysteria2", host: "us-edge.fimzen.net:8443" },
    ],

    // CDN Optimizer
    cdnAppliedHost: "icook.hk",
    cdnProbing: false,
    cdnProgress: 0,
    cdnHosts: [
      { host: "icook.hk", port: 443, rtt: 38, sniOk: true },
      { host: "shopify.com", port: 443, rtt: 46, sniOk: true },
      { host: "www.visa.com.sg", port: 443, rtt: 54, sniOk: true },
      { host: "www.visa.com.hk", port: 443, rtt: 61, sniOk: true },
      { host: "time.is", port: 443, rtt: 83, sniOk: true },
      { host: "skk.moe", port: 443, rtt: 94, sniOk: true },
      { host: "www.gov.se", port: 443, rtt: 176, sniOk: true },
      { host: "104.18.2.1", port: 2053, rtt: null, sniOk: false },
    ],

    // Connections & Logs & Rules
    connSearch: "",
    connections: [
      { id: "1", target: "api.openai.com:443", inbound: "TUN/utun4", rule: "GEOSITE(openai)", chain: "AI 服务 → 🇺🇸 硅谷 Hysteria2", up: "184 KB", down: "4.2 MB" },
      { id: "2", target: "github.com:443", inbound: "HTTP:7890", rule: "DOMAIN-SUFFIX(github.com)", chain: "节点选择 → 🇭🇰 香港 IEPL 01", up: "620 KB", down: "12.8 MB" },
      { id: "3", target: "rr3---sn-oguesn.googlevideo.com:443", inbound: "HTTP:7890", rule: "GEOSITE(youtube)", chain: "流媒体 → 🇹🇼 台湾 住宅 IP", up: "42 KB", down: "68.4 MB" },
      { id: "4", target: "cdn.cloudflare.net:443", inbound: "SOCKS5:7890", rule: "MATCH", chain: "CDN-Auto → icook.hk · 38ms", up: "14 KB", down: "1.1 MB" },
      { id: "5", target: "api.apple.com:443", inbound: "HTTP:7890", rule: "GEOSITE(apple-cn)", chain: "DIRECT", up: "28 KB", down: "410 KB" },
      { id: "6", target: "nsh.dev:443", inbound: "HTTP:7890", rule: "DOMAIN-SUFFIX(nsh.dev)", chain: "节点选择 → 🇭🇰 香港 IEPL 01", up: "19 KB", down: "620 KB" },
    ],
    logFilter: "all",
    logPaused: false,
    logs: [
      { time: "08:59:41", level: "info", msg: "[TUN] utun4 interface standby (ready via hiclash-helper)" },
      { time: "08:59:44", level: "info", msg: "[TCP] 127.0.0.1:54312 --> api.openai.com:443 match GeoSite(openai) using AI 服务[🇺🇸 硅谷 Hysteria2]" },
      { time: "08:59:46", level: "info", msg: "[OTA] manifest verified (Ed25519 root → release.cert #2027), delta 48 KB available" },
      { time: "08:59:48", level: "warn", msg: "[CDN] 104.18.2.1:2053 TLS+SNI mismatch rejected (origin certificate check failed)" },
      { time: "08:59:51", level: "info", msg: "[DNS] fake-ip resolve github.com -> 198.18.0.23 (2.1ms)" },
      { time: "08:59:55", level: "error", msg: "[UDP] 192.168.1.18:59122 --> tracker.example.org:6969 timeout after 5s" },
      { time: "08:59:58", level: "info", msg: "[TCP] 127.0.0.1:54408 --> nsh.dev:443 match DomainSuffix(nsh.dev) using 节点选择[🇭🇰 香港 IEPL 01]" },
    ],
    ruleFilter: "all",
    rules: [
      { idx: 1, type: "GEOSITE", payload: "openai", target: "AI 服务" },
      { idx: 2, type: "DOMAIN-SUFFIX", payload: "github.com", target: "节点选择" },
      { idx: 3, type: "GEOSITE", payload: "youtube", target: "流媒体" },
      { idx: 4, type: "GEOSITE", payload: "apple-cn", target: "DIRECT" },
      { idx: 5, type: "GEOIP", payload: "CN,no-resolve", target: "DIRECT" },
      { idx: 6, type: "DOMAIN-SUFFIX", payload: "fimzen.com", target: "DIRECT" },
      { idx: 7, type: "MATCH", payload: "*", target: "节点选择" },
    ],

    // Commercial Dual-Layer Updater Demo
    updateChannel: "stable",
    updateDemoMode: "ota", // "ota" | "binary"
    updatePhase: "available", // "available" | "downloading" | "ready" | "upToDate"
    updateProgress: 0,
    otaBadgeVisible: true,
    yamlDraft: `mixed-port: 7890
allow-lan: false
mode: rule
log-level: info
external-controller: 127.0.0.1:51842
tun:
  enable: false
  stack: mixed
  auto-route: true
  auto-detect-interface: true
dns:
  enable: true
  enhanced-mode: fake-ip
  fake-ip-range: 198.18.0.1/16
proxy-groups:
  - name: 节点选择
    type: select
    proxies: [自动选择, CDN-Auto, 🇭🇰 香港 IEPL 01, 🇸🇬 新加坡 GIA 02]
`,
  };

  // --------------------------------------------------------------------------
  // Helpers
  // --------------------------------------------------------------------------
  const $ = (sel, root = document) => root.querySelector(sel);
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  const t = (k) => (I18N[state.lang] && I18N[state.lang][k]) || I18N.zh[k] || k;

  function fmtSpeed(bps) {
    if (!state.running || bps <= 0) return "0 B/s";
    if (bps < 1024) return `${Math.round(bps)} B/s`;
    const kb = bps / 1024;
    if (kb < 1024) return `${Math.round(kb)} KB/s`;
    return `${(kb / 1024).toFixed(1)} MB/s`;
  }

  function trayIconSrc() {
    if (!state.running) return "./assets/tray-icon-stopped@2x.png";
    if (state.tunEnabled) return "./assets/tray-icon-tun@2x.png";
    if (state.systemProxy) return "./assets/tray-icon@2x.png";
    return "./assets/tray-icon-core@2x.png";
  }

  function delayPillClass(ms) {
    if (ms == null) return "pill";
    if (ms < 80) return "pill pill-green";
    if (ms < 160) return "pill pill-amber";
    return "pill pill-rose";
  }

  function activeProfile() {
    return state.profiles.find((p) => p.id === state.activeProfileId) || state.profiles[0];
  }

  function fmtUptime(s) {
    const h = Math.floor(s / 3600);
    const m = Math.floor((s % 3600) / 60);
    return h > 0 ? `${h}h ${m}m` : `${m}m`;
  }

  let toastTimer = null;
  function showToast(msg) {
    const el = $("#toast");
    if (!el) return;
    el.textContent = msg;
    el.classList.add("is-show");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.classList.remove("is-show"), 2300);
  }

  function buildSparklineSvg() {
    const w = 360;
    const h = 76;
    const down = state.downHistory;
    const up = state.upHistory;
    const maxVal = Math.max(2600, ...down, ...up) * 1.08;
    const toPts = (arr) =>
      arr.map((v, i) => `${((i / (arr.length - 1)) * w).toFixed(1)},${(h - 6 - (v / maxVal) * (h - 14)).toFixed(1)}`).join(" ");
    const dPts = toPts(down);
    const uPts = toPts(up);
    return `
      <svg class="sparkline-svg" viewBox="0 0 ${w} ${h}" preserveAspectRatio="none" aria-hidden="true">
        <defs>
          <linearGradient id="dlGrad" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stop-color="#6c4dff" stop-opacity="0.30"/>
            <stop offset="100%" stop-color="#6c4dff" stop-opacity="0.0"/>
          </linearGradient>
        </defs>
        <line x1="0" y1="${h * 0.33}" x2="${w}" y2="${h * 0.33}" stroke="currentColor" stroke-opacity="0.07" stroke-dasharray="3 3"/>
        <line x1="0" y1="${h * 0.66}" x2="${w}" y2="${h * 0.66}" stroke="currentColor" stroke-opacity="0.07" stroke-dasharray="3 3"/>
        <polygon points="0,${h} ${dPts} ${w},${h}" fill="url(#dlGrad)"/>
        <polyline points="${dPts}" fill="none" stroke="#6c4dff" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"/>
        <polyline points="${uPts}" fill="none" stroke="#10b981" stroke-width="1.6" stroke-linejoin="round" stroke-linecap="round" stroke-dasharray="4 3"/>
      </svg>`;
  }

  // --------------------------------------------------------------------------
  // Render Top Chrome & Tray
  // --------------------------------------------------------------------------
  function renderStudioChrome() {
    $("#tab-desktop").textContent = t("canvasDesktop");
    $("#tab-popover").textContent = t("canvasPopover");
    $("#tab-mobile").textContent = t("canvasMobile");
    $("#tab-tokens").textContent = t("canvasTokens");
    $("#theme-system").textContent = t("themeSystem");
    $("#theme-light").textContent = t("themeLight");
    $("#theme-dark").textContent = t("themeDark");
    $("#btn-toggle-popover-win").textContent = t("quickPanel");

    $("#pop-gallery-title").textContent = t("popGalleryTitle");
    $("#pop-gallery-desc").textContent = t("popGalleryDesc");
    $("#mob-title").textContent = t("mobTitle");
    $("#mob-desc").textContent = t("mobDesc");
    $("#ds-title").textContent = t("dsTitle");
    $("#ds-desc").textContent = t("dsDesc");

    document.querySelectorAll("[data-canvas]").forEach((btn) => {
      btn.setAttribute("aria-selected", String(btn.dataset.canvas === state.canvas));
    });
    document.querySelectorAll("[data-os-btn]").forEach((btn) => {
      btn.setAttribute("aria-pressed", String(btn.dataset.osBtn === state.os));
    });
    document.querySelectorAll("[data-theme-btn]").forEach((btn) => {
      btn.setAttribute("aria-pressed", String(btn.dataset.themeBtn === state.theme));
    });
    document.querySelectorAll("[data-lang-btn]").forEach((btn) => {
      btn.setAttribute("aria-pressed", String(btn.dataset.langBtn === state.lang));
    });

    $("#os-switch-wrap").classList.toggle("is-dimmed", state.canvas !== "desktop");
    $("#desktop-env").dataset.os = state.os;

    ["desktop", "popover", "mobile", "tokens"].forEach((id) => {
      $(`#panel-${id}`).hidden = state.canvas !== id;
    });

    updateTrayIndicators();
  }

  function updateTrayIndicators() {
    const src = trayIconSrc();
    const speedTxt = state.running ? `↓ ${fmtSpeed(state.downSpeed)}` : t("stopped");
    const topImg = $("#tray-img-top");
    const botImg = $("#tray-img-bottom");
    if (topImg) topImg.src = src;
    if (botImg) botImg.src = src;
    const topSpd = $("#tray-speed-top");
    const botSpd = $("#tray-speed-bottom");
    if (topSpd) topSpd.textContent = speedTxt;
    if (botSpd) botSpd.textContent = speedTxt;

    const anchor = $("#desktop-popover-anchor");
    if (anchor) anchor.classList.toggle("is-closed", !state.popoverOpen);
    const trigTop = $("#tray-trigger-top");
    const trigBot = $("#tray-trigger-bottom");
    if (trigTop) trigTop.setAttribute("aria-expanded", String(state.popoverOpen));
    if (trigBot) trigBot.setAttribute("aria-expanded", String(state.popoverOpen));
  }

  // --------------------------------------------------------------------------
  // Render Desktop Sidebar
  // --------------------------------------------------------------------------
  function renderSidebar() {
    const items = [
      { section: t("navMain") },
      { id: "overview", label: t("navOverview"), icon: ICONS.overview },
      { id: "proxies", label: t("navProxies"), icon: ICONS.proxies, badge: String(state.nodes.length) },
      { id: "profiles", label: t("navProfiles"), icon: ICONS.profiles, badge: String(state.profiles.length) },
      { id: "cdn", label: t("navCdn"), icon: ICONS.cdn, badge: state.cdnAppliedHost ? "ON" : "" },
      { section: t("navTraffic") },
      { id: "connections", label: t("navConnections"), icon: ICONS.connections, badge: String(state.connections.length) },
      { id: "logs", label: t("navLogs"), icon: ICONS.logs },
      { id: "rules", label: t("navRules"), icon: ICONS.rules, badge: String(state.rules.length) },
      { section: t("navSystem") },
      { id: "settings", label: t("navSettings"), icon: ICONS.settings, dot: state.otaBadgeVisible },
    ];

    const navHtml = items
      .map((it) => {
        if (it.section) return `<div class="nav-section-label">${esc(it.section)}</div>`;
        const current = state.page === it.id ? 'aria-current="page"' : "";
        const badge = it.dot
          ? `<span class="nav-badge is-dot" title="OTA ready"></span>`
          : it.badge
          ? `<span class="nav-badge">${esc(it.badge)}</span>`
          : "";
        return `
          <button type="button" class="nav-item" data-nav="${it.id}" ${current}>
            <span class="nav-item-left">${it.icon}<span class="truncate">${esc(it.label)}</span></span>
            ${badge}
          </button>`;
      })
      .join("");

    const levelLabel = !state.running
      ? t("stopped")
      : state.tunEnabled
      ? "TUN · utun4"
      : state.systemProxy
      ? t("systemProxy")
      : "Core Only";

    $("#desktop-sidebar").innerHTML = `
      <div class="sidebar-brand">
        <img src="./assets/icon.png" alt="hiclash" class="sidebar-brand-orb ${state.running ? "" : "is-stopped"}">
        <div class="col" style="gap:1px;min-width:0">
          <strong style="font-size:13.5px">hiclash</strong>
          <span class="text-xs text-muted truncate">${esc(state.coreVersion)}</span>
        </div>
      </div>
      ${navHtml}
      <div class="sidebar-footer">
        <div class="sidebar-status-card">
          <div class="sidebar-status-row">
            <span class="row" style="gap:6px"><span class="status-dot ${state.running ? (state.tunEnabled ? "is-tun" : "is-on") : ""}"></span>${esc(levelLabel)}</span>
            <span class="mono">${esc(state.mode.toUpperCase())}</span>
          </div>
          <div class="sidebar-status-row mono">
            <span>↑ ${fmtSpeed(state.upSpeed)}</span>
            <span>↓ ${fmtSpeed(state.downSpeed)}</span>
          </div>
        </div>
      </div>
    `;
  }

  // --------------------------------------------------------------------------
  // Render Desktop Main Pages
  // --------------------------------------------------------------------------
  function renderOverview() {
    const prof = activeProfile();
    const pct = prof.total > 0 ? Math.min(100, Math.round((prof.used / prof.total) * 100)) : 0;
    const activeNode = state.groups[0].now;
    const leaf = state.nodes.find((n) => n.name === activeNode);

    return `
      <div class="hero-card">
        <div class="hero-left">
          <img src="./assets/icon.png" alt="hiclash" class="hero-orb ${state.running ? "" : "is-stopped"}">
          <div>
            <div class="hero-title">
              <span>${state.running ? t("running") : t("stopped")}</span>
              <span class="pill ${state.running ? (state.tunEnabled ? "pill-accent" : "pill-green") : ""}">
                ${state.tunEnabled ? "TUN utun4" : state.mode.toUpperCase()}
              </span>
              ${state.otaBadgeVisible ? `<button type="button" class="pill pill-accent" data-nav="settings">${ICONS.spark} OTA v2.1.0-patch · 48KB</button>` : ""}
            </div>
            <div class="hero-meta">
              <span class="mono">${esc(state.listenAddr)}</span>
              <span>·</span>
              <span class="tabular">在线 ${fmtUptime(state.uptimeSecs)}</span>
              <span>·</span>
              <span>当前出口：<strong>${esc(activeNode)}</strong> ${leaf ? `<span class="text-green mono">${leaf.delay}ms</span>` : ""}</span>
            </div>
          </div>
        </div>
        <div class="row">
          <button type="button" class="btn" data-action="copy-env">${ICONS.copy} ${t("copyEnv")}</button>
          <button type="button" class="btn ${state.running ? "" : "btn-brand"}" data-action="toggle-run">
            ${state.running ? t("stop") : t("start")}
          </button>
        </div>
      </div>

      <div class="grid-2">
        <div class="card">
          <div class="card-title-row">
            <div>
              <div class="card-title">${t("traffic")}</div>
              <div class="card-sub">WebSocket 实时流（替代轮询，低 CPU 驻留）</div>
            </div>
            <div class="row text-xs mono text-muted">
              <span>总计 ↑ ${(state.upTotal / 1073741824).toFixed(1)}G</span>
              <span>↓ ${(state.downTotal / 1073741824).toFixed(1)}G</span>
            </div>
          </div>
          <div class="metric-pair">
            <div>
              <div class="metric-label"><span class="status-dot" style="background:var(--accent)"></span> 下载速率</div>
              <div class="metric-val mono" id="ov-down-val">${fmtSpeed(state.downSpeed)}</div>
            </div>
            <div>
              <div class="metric-label"><span class="status-dot" style="background:var(--green)"></span> 上传速率</div>
              <div class="metric-val mono" id="ov-up-val">${fmtSpeed(state.upSpeed)}</div>
            </div>
          </div>
          <div id="ov-sparkline">${buildSparklineSvg()}</div>
        </div>

        <div class="card">
          <div class="card-title-row">
            <div class="card-title">快速控制</div>
            <div class="seg-control" style="padding:2px">
              ${["rule", "global", "direct"]
                .map(
                  (m) =>
                    `<button type="button" class="seg-btn" style="height:22px;padding:0 9px;font-size:11px" data-action="set-mode" data-mode="${m}" aria-pressed="${state.mode === m}">${
                      m === "rule" ? t("modeRule") : m === "global" ? t("modeGlobal") : t("modeDirect")
                    }</button>`
                )
                .join("")}
            </div>
          </div>
          <div class="toggle-list">
            <div class="toggle-row">
              <div>
                <div class="toggle-row-title">${t("systemProxy")}</div>
                <div class="toggle-row-sub">HTTP/HTTPS/SOCKS5 → ${esc(state.listenAddr)}</div>
              </div>
              <button type="button" class="switch is-green" role="switch" aria-checked="${state.systemProxy}" data-action="toggle-sysproxy" aria-label="${t("systemProxy")}"></button>
            </div>
            <div class="toggle-row">
              <div>
                <div class="toggle-row-title">${t("tunMode")} ${state.tunEnabled ? '<span class="pill pill-accent mono">utun4</span>' : ""}</div>
                <div class="toggle-row-sub">${state.togglingTun ? "正在请求管理员提权..." : "全局虚拟网卡接管（hiclash-helper）"}</div>
              </div>
              <button type="button" class="switch" role="switch" aria-checked="${state.tunEnabled}" data-action="toggle-tun" aria-label="${t("tunMode")}"></button>
            </div>
            <div class="toggle-row">
              <div>
                <div class="toggle-row-title">${t("allowLan")}</div>
                <div class="toggle-row-sub">允许同网段设备连接本地代理端口</div>
              </div>
              <button type="button" class="switch is-sm" role="switch" aria-checked="${state.allowLan}" data-action="toggle-lan" aria-label="${t("allowLan")}"></button>
            </div>
          </div>
        </div>
      </div>

      <div class="grid-3">
        <div class="card">
          <div class="card-title-row">
            <span class="card-title">${t("currentProfile")}</span>
            <button type="button" class="btn btn-sm" data-nav="profiles">管理</button>
          </div>
          <div style="font-size:14px;font-weight:700">${esc(prof.name)}</div>
          <div class="row-between text-xs text-muted mt-8 mb-8 tabular">
            <span>${prof.total > 0 ? `${prof.used} GB / ${prof.total} GB` : "本地自建配置"}</span>
            <span>到期：${esc(prof.expire)}</span>
          </div>
          <div class="progress"><div class="progress-fill" style="width:${pct}%"></div></div>
        </div>

        <div class="card">
          <div class="card-title-row">
            <span class="card-title">CDN 优选状态</span>
            <button type="button" class="btn btn-sm" data-nav="cdn">探测</button>
          </div>
          <div class="row-between">
            <span class="mono" style="font-size:14px;font-weight:700">${esc(state.cdnAppliedHost || "未应用")}</span>
            <span class="pill pill-green mono">TLS+SNI ✓</span>
          </div>
          <div class="text-xs text-muted mt-8">已通过真实证书握手校验，最优 RTT <strong class="text-green mono">38ms</strong>（已展开至 CDN-Auto）。</div>
        </div>

        <div class="card">
          <div class="card-title-row">
            <span class="card-title">代理策略组</span>
            <button type="button" class="btn btn-sm" data-nav="proxies">切换</button>
          </div>
          <div class="col" style="gap:6px">
            ${state.groups
              .slice(0, 3)
              .map(
                (g) => `
                <div class="row-between text-xs">
                  <span class="text-muted">${esc(g.name)}</span>
                  <span class="fw-600 truncate" style="max-width:130px">${esc(g.now)}</span>
                </div>`
              )
              .join("")}
          </div>
        </div>
      </div>
    `;
  }

  function renderProxies() {
    const groupObj = state.groups.find((g) => g.name === state.selectedGroup) || state.groups[0];
    let list = state.nodes.filter((n) => n.group.includes(groupObj.name));
    if (state.nodeSearch.trim()) {
      const q = state.nodeSearch.toLowerCase();
      list = list.filter((n) => n.name.toLowerCase().includes(q) || n.kind.toLowerCase().includes(q));
    }
    if (state.nodeSort === "delay") {
      list = [...list].sort((a, b) => (a.delay ?? 9999) - (b.delay ?? 9999));
    }

    return `
      <div class="page-head">
        <div>
          <h1 class="page-title">${t("navProxies")}</h1>
          <p class="page-desc">点击卡片切换出口节点，与菜单栏快捷面板和移动端实时同步。</p>
        </div>
        <div class="page-actions">
          <input type="search" class="input" id="node-search-input" value="${esc(state.nodeSearch)}" placeholder="搜索节点或协议..." style="width:170px">
          <button type="button" class="btn" data-action="toggle-node-sort">${state.nodeSort === "delay" ? "按延迟排序 ✓" : "默认排序"}</button>
          <button type="button" class="btn btn-primary" data-action="test-group" ${state.testingGroup ? "disabled" : ""}>
            ${ICONS.bolt} ${state.testingGroup ? t("testing") : t("testAll")}
          </button>
        </div>
      </div>

      <div class="group-tabs scroller" role="tablist">
        ${state.groups
          .map(
            (g) => `
            <button type="button" class="group-tab" role="tab" aria-selected="${g.name === groupObj.name}" data-action="select-group-tab" data-group="${esc(g.name)}">
              <span>${esc(g.name)}</span>
              <span class="pill" style="padding:0 5px;font-size:10px">${esc(g.type)}</span>
            </button>`
          )
          .join("")}
      </div>

      <div class="node-grid">
        ${list
          .map((n) => {
            const selected = groupObj.now === n.name;
            return `
              <button type="button" class="node-card ${selected ? "is-selected" : ""}" data-action="select-node" data-group="${esc(groupObj.name)}" data-node="${esc(n.name)}">
                <div class="node-card-top">
                  <span class="node-name truncate">${esc(n.name)}</span>
                  ${selected ? '<span class="pill pill-accent">当前</span>' : ""}
                </div>
                <div class="node-meta">
                  <span class="mono">${esc(n.kind)}</span>
                  <span class="${delayPillClass(n.delay)} mono">${n.delay != null ? `${n.delay}ms` : "—"}</span>
                </div>
              </button>`;
          })
          .join("")}
      </div>
    `;
  }

  function renderProfiles() {
    return `
      <div class="page-head">
        <div>
          <h1 class="page-title">${t("navProfiles")}</h1>
          <p class="page-desc">智能识别订阅 URL 与多协议分享链接（ss / vless / vmess / trojan / hy2 / tuic / wg）。</p>
        </div>
        <div class="page-actions">
          <button type="button" class="btn" data-action="open-yaml">${t("editYaml")}</button>
          <button type="button" class="btn btn-primary" data-action="update-all-profiles">${t("updateAll")}</button>
        </div>
      </div>

      <div class="import-bar">
        <input type="text" class="input" id="profile-import-input" placeholder="${esc(t("importPlaceholder"))}">
        <button type="button" class="btn btn-brand" data-action="import-profile">${t("importBtn")}</button>
      </div>

      <div class="grid-3 mb-12">
        ${state.profiles
          .map((p) => {
            const active = p.id === state.activeProfileId;
            const pct = p.total > 0 ? Math.min(100, Math.round((p.used / p.total) * 100)) : 0;
            return `
              <div class="profile-card ${active ? "is-active" : ""}">
                <div class="row-between">
                  <strong class="truncate" style="font-size:13.5px">${esc(p.name)}</strong>
                  ${active ? '<span class="pill pill-accent">启用中</span>' : `<button type="button" class="btn btn-sm" data-action="activate-profile" data-id="${p.id}">切换</button>`}
                </div>
                <div class="text-xs text-muted mono truncate">${esc(p.url || "Local YAML")}</div>
                <div>
                  <div class="row-between text-xs text-muted tabular mb-8" style="margin-bottom:4px">
                    <span>${p.total > 0 ? `${p.used} / ${p.total} GB (${pct}%)` : "无流量上限"}</span>
                    <span>${esc(p.expire)}</span>
                  </div>
                  <div class="progress"><div class="progress-fill ${active ? "" : "is-accent"}" style="width:${pct}%"></div></div>
                </div>
                <div class="row-between text-xs text-muted">
                  <span class="tabular">${p.nodes} 节点 · ${p.rules} 规则</span>
                  <span>更新 ${esc(p.updated)}</span>
                </div>
              </div>`;
          })
          .join("")}
      </div>

      <div class="card">
        <div class="card-title-row">
          <span class="card-title">自建直连节点（${state.customNodes.length}）</span>
          <span class="card-sub">自动注入当前订阅的「节点选择」组</span>
        </div>
        <div class="col">
          ${state.customNodes
            .map(
              (c) => `
              <div class="toggle-row">
                <div>
                  <div class="toggle-row-title">${esc(c.name)} <span class="pill mono">${esc(c.kind)}</span></div>
                  <div class="toggle-row-sub mono">${esc(c.host)}</div>
                </div>
                <button type="button" class="btn btn-sm" data-action="copy-text" data-text="${esc(c.host)}">${ICONS.copy} 复制</button>
              </div>`
            )
            .join("")}
        </div>
      </div>
    `;
  }

  function renderCdn() {
    return `
      <div class="page-head">
        <div>
          <h1 class="page-title">${t("navCdn")}</h1>
          <p class="page-desc">Rust tokio + rustls 有界并发真实 TLS+SNI 证书握手测速，自动剔除假延迟 / 非 Cloudflare IP。</p>
        </div>
        <div class="page-actions">
          <button type="button" class="btn" data-action="cdn-restore">恢复原配置</button>
          <button type="button" class="btn btn-primary" data-action="cdn-probe" ${state.cdnProbing ? "disabled" : ""}>
            ${ICONS.bolt} ${state.cdnProbing ? `测速中 ${state.cdnProgress}%` : "TLS+SNI 并发测速"}
          </button>
        </div>
      </div>

      ${
        state.cdnProbing
          ? `<div class="card mb-12"><div class="row-between text-xs mb-8"><span>正在校验 SNI 证书握手...</span><span class="mono">${state.cdnProgress}%</span></div><div class="progress"><div class="progress-fill" style="width:${state.cdnProgress}%"></div></div></div>`
          : ""
      }

      <div class="card">
        <div class="card-title-row">
          <span class="card-title">优选域名 / IP 池</span>
          <span class="pill pill-accent">当前应用：${esc(state.cdnAppliedHost || "无")}</span>
        </div>
        <div class="col">
          ${state.cdnHosts
            .map(
              (h) => `
              <div class="cdn-row">
                <div class="mono fw-600">${esc(h.host)}:${h.port}</div>
                <div>${h.sniOk ? '<span class="pill pill-green">SNI ✓</span>' : '<span class="pill pill-rose">校验失败</span>'}</div>
                <div class="mono ${h.rtt == null ? "text-muted" : h.rtt < 70 ? "text-green" : h.rtt < 120 ? "text-amber" : "text-rose"}">
                  ${h.rtt != null ? `${h.rtt} ms` : "Timeout"}
                </div>
                <button type="button" class="btn btn-sm ${state.cdnAppliedHost === h.host ? "btn-primary" : ""}" data-action="cdn-apply" data-host="${esc(h.host)}" ${h.sniOk ? "" : "disabled"}>
                  ${state.cdnAppliedHost === h.host ? "已应用" : "应用"}
                </button>
              </div>`
            )
            .join("")}
        </div>
      </div>
    `;
  }

  function renderConnections() {
    const q = state.connSearch.toLowerCase();
    const list = state.connections.filter(
      (c) => !q || c.target.toLowerCase().includes(q) || c.chain.toLowerCase().includes(q) || c.rule.toLowerCase().includes(q)
    );
    return `
      <div class="page-head">
        <div>
          <h1 class="page-title">${t("navConnections")}（${list.length}）</h1>
          <p class="page-desc">语义化响应式数据表（container query 自动切换堆叠卡片）。</p>
        </div>
        <div class="page-actions">
          <input type="search" class="input" id="conn-search-input" value="${esc(state.connSearch)}" placeholder="过滤目标域名 / 节点..." style="width:200px">
          <button type="button" class="btn btn-danger" data-action="close-all-conns">断开全部</button>
        </div>
      </div>

      <div tabindex="0" role="region" aria-label="活跃连接表" class="table-wrapper scroller">
        <table class="data-table">
          <thead>
            <tr>
              <th>目标地址</th>
              <th>入站</th>
              <th>命中规则</th>
              <th>链路出口</th>
              <th>↑ / ↓</th>
              <th>操作</th>
            </tr>
          </thead>
          <tbody>
            ${
              list.length
                ? list
                    .map(
                      (c) => `
                  <tr>
                    <th class="mono">${esc(c.target)}</th>
                    <td data-label="入站"><span class="pill mono">${esc(c.inbound)}</span></td>
                    <td data-label="规则" class="mono text-muted">${esc(c.rule)}</td>
                    <td data-label="出口">${esc(c.chain)}</td>
                    <td data-label="流量" class="mono">${esc(c.up)} / ${esc(c.down)}</td>
                    <td data-label="操作"><button type="button" class="btn btn-sm" data-action="close-conn" data-id="${c.id}">断开</button></td>
                  </tr>`
                    )
                    .join("")
                : `<tr><td colspan="6" style="text-align:center;padding:28px;color:var(--text-2)">暂无匹配连接</td></tr>`
            }
          </tbody>
        </table>
      </div>
    `;
  }

  function renderLogs() {
    const list = state.logs.filter((l) => state.logFilter === "all" || l.level === state.logFilter);
    const cls = (lv) => (lv === "error" ? "text-rose" : lv === "warn" ? "text-amber" : "text-green");
    return `
      <div class="page-head">
        <div>
          <h1 class="page-title">${t("navLogs")}</h1>
          <p class="page-desc">实时订阅 Mihomo 与 NSH 更新器事件流。</p>
        </div>
        <div class="page-actions">
          <div class="seg-control">
            ${["all", "info", "warn", "error"]
              .map(
                (lv) =>
                  `<button type="button" class="seg-btn" style="height:22px;padding:0 9px;font-size:11px" data-action="set-log-filter" data-level="${lv}" aria-pressed="${state.logFilter === lv}">${lv.toUpperCase()}</button>`
              )
              .join("")}
          </div>
          <button type="button" class="btn btn-sm" data-action="clear-logs">清空</button>
        </div>
      </div>

      <div class="log-box scroller">
        ${list
          .map(
            (l) => `
          <div class="log-line">
            <span class="text-muted">${esc(l.time)}</span>
            <span class="${cls(l.level)} fw-600">${l.level.toUpperCase()}</span>
            <span>${esc(l.msg)}</span>
          </div>`
          )
          .join("")}
      </div>
    `;
  }

  function renderRules() {
    const types = ["all", "GEOSITE", "DOMAIN-SUFFIX", "GEOIP", "MATCH"];
    const list = state.rules.filter((r) => state.ruleFilter === "all" || r.type === state.ruleFilter);
    return `
      <div class="page-head">
        <div>
          <h1 class="page-title">${t("navRules")}（${list.length}）</h1>
          <p class="page-desc">展示当前激活订阅的分流命中优先级。</p>
        </div>
        <div class="page-actions">
          <div class="seg-control">
            ${types
              .map(
                (tp) =>
                  `<button type="button" class="seg-btn" style="height:22px;padding:0 9px;font-size:11px" data-action="set-rule-filter" data-type="${tp}" aria-pressed="${state.ruleFilter === tp}">${tp === "all" ? "ALL" : tp}</button>`
              )
              .join("")}
          </div>
        </div>
      </div>

      <div class="card">
        <div class="col">
          ${list
            .map(
              (r) => `
            <div class="toggle-row">
              <div class="row" style="gap:10px">
                <span class="mono text-muted" style="width:22px">#${r.idx}</span>
                <span class="pill pill-sky mono">${esc(r.type)}</span>
                <span class="mono fw-600">${esc(r.payload)}</span>
              </div>
              <span class="pill ${r.target === "DIRECT" ? "pill-green" : "pill-accent"}">${esc(r.target)}</span>
            </div>`
            )
            .join("")}
        </div>
      </div>
    `;
  }

  function renderSettings() {
    const isOta = state.updateDemoMode === "ota";
    const title = isOta ? "TSX 热更新包 v2.1.0-patch（.nshpatch 差分）" : "完整客户端 v2.2.0（zstd 二进制差分）";
    const sizeText = isOta ? "48 KB / 完整包 1.2 MB（省 96%）" : "6.4 MB / 完整包 24.8 MB（省 74%）";
    const noteText = isOta
      ? "优化节点卡片测速动效与订阅流量进度条文案；不改内核与 Rust 层，重启立即生效，首启崩溃自动回滚。"
      : "升级 Mihomo 内核至 v1.19.36 并优化 Windows WinTun 断线重连；支持退出时静默安装。";

    let actionArea = "";
    if (state.updatePhase === "available") {
      actionArea = isOta
        ? `<button type="button" class="btn btn-brand" data-action="start-update">${ICONS.spark} 秒级热更新（48 KB）</button>`
        : `<button type="button" class="btn btn-brand" data-action="start-update">下载差分补丁（6.4 MB）</button>`;
    } else if (state.updatePhase === "downloading") {
      actionArea = `
        <div class="col" style="gap:6px">
          <div class="row-between text-xs"><span class="mono">正在通过本地代理通道下载并校验 SHA-256...</span><span class="mono fw-600">${state.updateProgress}%</span></div>
          <div class="progress"><div class="progress-fill" style="width:${state.updateProgress}%"></div></div>
        </div>`;
    } else if (state.updatePhase === "ready") {
      actionArea = `
        <div class="row" style="flex-wrap:wrap">
          <button type="button" class="btn btn-primary" data-action="apply-update">${isOta ? "立即热重启生效" : "立即安装并重启"}</button>
          <button type="button" class="btn" data-action="install-on-quit">${isOta ? "下次启动自动切换" : "退出时静默安装"}</button>
        </div>`;
    } else {
      actionArea = `<div class="row-between"><span class="pill pill-green">已是最新版本 ✓</span><button type="button" class="btn btn-sm" data-action="reset-update-demo">重新演示</button></div>`;
    }

    return `
      <div class="page-head">
        <div>
          <h1 class="page-title">${t("navSettings")}</h1>
          <p class="page-desc">com.fimzen.hiclash · 双层更新（nsh/updater）+ 代理穿透通道</p>
        </div>
      </div>

      <div class="update-hero mb-12">
        <div class="row-between" style="flex-wrap:wrap;gap:8px">
          <div class="row">
            <span class="pill pill-accent">${ICONS.shield} Ed25519 双层签名</span>
            <span class="pill pill-green">代理优先 → 直连回退</span>
          </div>
          <div class="seg-control" style="padding:2px">
            <button type="button" class="seg-btn" style="height:22px;padding:0 9px;font-size:11px" data-action="set-update-mode" data-mode="ota" aria-pressed="${isOta}">OTA 热更演示</button>
            <button type="button" class="seg-btn" style="height:22px;padding:0 9px;font-size:11px" data-action="set-update-mode" data-mode="binary" aria-pressed="${!isOta}">整包差分演示</button>
          </div>
        </div>
        <div>
          <div style="font-size:14.5px;font-weight:700">${esc(title)}</div>
          <div class="text-xs text-muted mt-8" style="margin-top:3px">补丁体积：<strong class="mono text-accent">${esc(sizeText)}</strong></div>
          <div class="text-xs text-muted" style="margin-top:4px">${esc(noteText)}</div>
        </div>
        ${actionArea}
      </div>

      <div class="grid-2">
        <div class="card">
          <div class="card-title mb-8">系统与网络</div>
          <div class="setting-row">
            <div><div class="fw-600">${t("launchLogin")}</div><div class="text-xs text-muted">macOS SMAppService / Win Run</div></div>
            <button type="button" class="switch" role="switch" aria-checked="${state.launchAtLogin}" data-action="toggle-login" aria-label="${t("launchLogin")}"></button>
          </div>
          <div class="setting-row">
            <div><div class="fw-600">${t("mixedPort")}</div><div class="text-xs text-muted">冲突时自动回退可用端口</div></div>
            <span class="pill mono">${esc(state.listenAddr)}</span>
          </div>
          <div class="setting-row">
            <div><div class="fw-600">TUN 提权服务</div><div class="text-xs text-muted">hiclash-helper (SHA-256 stamp ✓)</div></div>
            <span class="pill pill-green">已就绪</span>
          </div>
        </div>

        <div class="card">
          <div class="card-title mb-8">更新频道与安全</div>
          <div class="setting-row">
            <div><div class="fw-600">发布频道</div><div class="text-xs text-muted">updater.channels</div></div>
            <div class="seg-control" style="padding:2px">
              ${["stable", "beta", "canary"]
                .map(
                  (ch) =>
                    `<button type="button" class="seg-btn" style="height:22px;padding:0 8px;font-size:11px" data-action="set-channel" data-channel="${ch}" aria-pressed="${state.updateChannel === ch}">${ch}</button>`
                )
                .join("")}
            </div>
          </div>
          <div class="setting-row">
            <div><div class="fw-600">更新源策略</div><div class="text-xs text-muted">source: "runtime" + 固定公钥</div></div>
            <span class="pill mono">CDN 自动测速</span>
          </div>
          <div class="setting-row">
            <div><div class="fw-600">当前运行版本</div><div class="text-xs text-muted">外壳 build #12 · NSH 0.12.0</div></div>
            <span class="mono text-xs">v2.1.0</span>
          </div>
        </div>
      </div>
    `;
  }

  function renderDesktopContent() {
    const el = $("#desktop-content");
    if (!el) return;
    let html = "";
    switch (state.page) {
      case "overview": html = renderOverview(); break;
      case "proxies": html = renderProxies(); break;
      case "profiles": html = renderProfiles(); break;
      case "cdn": html = renderCdn(); break;
      case "connections": html = renderConnections(); break;
      case "logs": html = renderLogs(); break;
      case "rules": html = renderRules(); break;
      case "settings": html = renderSettings(); break;
    }
    el.innerHTML = html;
  }

  // --------------------------------------------------------------------------
  // Render Tray Popover (supports live route + static gallery cards)
  // --------------------------------------------------------------------------
  function buildPopoverMarkup(route, isInteractive = true) {
    const act = (attrs) => (isInteractive ? attrs : "");
    const activeNode = state.groups[0].now;
    const leaf = state.nodes.find((n) => n.name === activeNode);

    if (route === "group") {
      const grp = state.groups.find((g) => g.name === state.popoverGroup) || state.groups[0];
      const nodes = state.nodes.filter((n) => n.group.includes(grp.name));
      return `
        <div class="popover-subhead">
          <button type="button" class="btn btn-sm" ${act('data-pop-route="home"')}>${ICONS.chevronL} 返回</button>
          <span>${esc(grp.name)}</span>
          <button type="button" class="btn btn-sm" ${act('data-action="test-group"')}>测速</button>
        </div>
        <div class="popover-section scroller" style="max-height:310px;overflow-y:auto">
          ${nodes
            .map((n) => {
              const sel = grp.now === n.name;
              return `
                <button type="button" class="popover-row" style="${sel ? "background:var(--accent-soft);color:var(--accent);font-weight:600" : ""}" ${act(`data-action="select-node" data-group="${esc(grp.name)}" data-node="${esc(n.name)}"`)}>
                  <span class="truncate">${esc(n.name)}</span>
                  <span class="mono text-xs ${n.delay < 80 ? "text-green" : "text-amber"}">${n.delay}ms</span>
                </button>`;
            })
            .join("")}
        </div>`;
    }

    if (route === "profiles") {
      return `
        <div class="popover-subhead">
          <button type="button" class="btn btn-sm" ${act('data-pop-route="home"')}>${ICONS.chevronL} 返回</button>
          <span>订阅配置</span>
          <button type="button" class="btn btn-sm" ${act('data-action="update-all-profiles"')}>更新</button>
        </div>
        <div class="popover-section col" style="gap:6px">
          ${state.profiles
            .map((p) => {
              const active = p.id === state.activeProfileId;
              const pct = p.total > 0 ? Math.round((p.used / p.total) * 100) : 0;
              return `
                <button type="button" class="toggle-row" style="text-align:left;${active ? "border-color:var(--accent)" : ""}" ${act(`data-action="activate-profile" data-id="${p.id}"`)}>
                  <div style="min-width:0;flex:1">
                    <div class="row-between" style="margin-bottom:4px">
                      <span class="fw-600 truncate">${esc(p.name)}</span>
                      ${active ? '<span class="pill pill-accent">当前</span>' : ""}
                    </div>
                    <div class="progress"><div class="progress-fill" style="width:${pct}%"></div></div>
                    <div class="text-xs text-muted mt-8" style="margin-top:4px">${p.nodes} 节点 · 到期 ${esc(p.expire)}</div>
                  </div>
                </button>`;
            })
            .join("")}
        </div>`;
    }

    if (route === "cdn") {
      return `
        <div class="popover-subhead">
          <button type="button" class="btn btn-sm" ${act('data-pop-route="home"')}>${ICONS.chevronL} 返回</button>
          <span>CDN 优选</span>
          <button type="button" class="btn btn-sm" ${act('data-action="cdn-probe"')}>测速</button>
        </div>
        <div class="popover-section col" style="gap:5px">
          ${state.cdnHosts
            .slice(0, 5)
            .map(
              (h) => `
              <button type="button" class="popover-row" ${act(`data-action="cdn-apply" data-host="${esc(h.host)}"`)}>
                <span class="mono truncate">${esc(h.host)}</span>
                <span class="row" style="gap:5px">
                  <span class="mono text-xs text-green">${h.rtt}ms</span>
                  ${state.cdnAppliedHost === h.host ? '<span class="pill pill-accent">✓</span>' : ""}
                </span>
              </button>`
            )
            .join("")}
        </div>`;
    }

    if (route === "core") {
      return `
        <div class="popover-subhead">
          <button type="button" class="btn btn-sm" ${act('data-pop-route="home"')}>${ICONS.chevronL} 返回</button>
          <span>内核状态</span>
          <span style="width:42px"></span>
        </div>
        <div class="popover-section col" style="gap:7px">
          <div class="row-between text-xs"><span class="text-muted">内核版本</span><span class="mono fw-600">${esc(state.coreVersion)}</span></div>
          <div class="row-between text-xs"><span class="text-muted">监听端口</span><span class="mono">${esc(state.listenAddr)}</span></div>
          <div class="row-between text-xs"><span class="text-muted">在线时长</span><span class="mono">${fmtUptime(state.uptimeSecs)}</span></div>
          <div class="row-between text-xs"><span class="text-muted">活跃连接</span><span class="mono">${state.connections.length}</span></div>
          <button type="button" class="btn btn-sm mt-8" ${act('data-action="toggle-run"')}>${state.running ? t("stop") : t("start")}</button>
        </div>`;
    }

    // Home route
    return `
      <div class="popover-hero">
        <button type="button" class="row" style="gap:10px;text-align:left;min-width:0;flex:1" ${act('data-pop-route="core"')}>
          <img src="./assets/icon.png" alt="hiclash" class="popover-orb ${state.running ? "" : "is-stopped"}">
          <div style="min-width:0">
            <div style="font-size:13.5px;font-weight:700">hiclash</div>
            <div class="row text-xs text-muted" style="gap:5px">
              <span class="status-dot ${state.running ? (state.tunEnabled ? "is-tun" : "is-on") : ""}"></span>
              <span>${state.running ? t("running") : t("stopped")}</span>
            </div>
          </div>
        </button>
        <button type="button" class="btn btn-sm" ${act('data-action="focus-main"')}>${t("openMain")}</button>
      </div>

      <div class="popover-section row-between">
        <div class="col" style="gap:2px">
          <div class="text-xs mono"><strong>${esc(state.listenAddr)}</strong></div>
          <div class="text-xs text-muted mono">↑ ${fmtSpeed(state.upSpeed)} · ↓ ${fmtSpeed(state.downSpeed)}</div>
        </div>
        <button type="button" class="btn btn-icon" title="${t("copyEnv")}" ${act('data-action="copy-env"')}>${ICONS.copy}</button>
      </div>

      <div class="popover-section col" style="gap:8px">
        <div class="seg-control" style="width:100%;display:grid;grid-template-columns:repeat(3,1fr)">
          ${["rule", "global", "direct"]
            .map(
              (m) =>
                `<button type="button" class="seg-btn" style="justify-content:center;height:24px" aria-pressed="${state.mode === m}" ${act(`data-action="set-mode" data-mode="${m}"`)}>${
                  m === "rule" ? t("modeRule") : m === "global" ? t("modeGlobal") : t("modeDirect")
                }</button>`
            )
            .join("")}
        </div>
        <div class="row-between" style="padding:0 2px">
          <span style="font-size:12.5px">${t("systemProxy")}</span>
          <button type="button" class="switch is-sm is-green" role="switch" aria-checked="${state.systemProxy}" ${act('data-action="toggle-sysproxy"')} aria-label="${t("systemProxy")}"></button>
        </div>
        <div class="row-between" style="padding:0 2px">
          <span class="row" style="font-size:12.5px;gap:5px">${t("tunMode")} ${state.tunEnabled ? '<span class="mono text-xs text-green">utun4</span>' : ""}</span>
          <button type="button" class="switch is-sm" role="switch" aria-checked="${state.tunEnabled}" ${act('data-action="toggle-tun"')} aria-label="${t("tunMode")}"></button>
        </div>
      </div>

      <div class="popover-section" style="padding:5px 6px">
        ${state.groups
          .slice(0, 3)
          .map(
            (g) => `
          <button type="button" class="popover-row" ${act(`data-pop-route="group" data-group="${esc(g.name)}"`)}>
            <span class="fw-600">${esc(g.name)}</span>
            <span class="row text-xs text-muted" style="gap:4px;max-width:165px">
              <span class="truncate">${esc(g.now)}</span>
              ${leaf && g.name === "节点选择" ? `<span class="text-green mono">${leaf.delay}ms</span>` : ""}
              ${ICONS.chevronR}
            </span>
          </button>`
          )
          .join("")}
      </div>

      <div class="popover-section" style="padding:5px 6px">
        <button type="button" class="popover-row" ${act('data-pop-route="profiles"')}>
          <span>订阅管理</span>
          <span class="row text-xs text-muted">${esc(activeProfile().name)} ${ICONS.chevronR}</span>
        </button>
        <button type="button" class="popover-row" ${act('data-pop-route="cdn"')}>
          <span>CDN 优选</span>
          <span class="row text-xs text-muted">${esc(state.cdnAppliedHost || "未启用")} ${ICONS.chevronR}</span>
        </button>
      </div>

      ${
        state.otaBadgeVisible
          ? `<button type="button" class="popover-ota-bar" ${act('data-action="open-updates"')}>
               <span class="row" style="gap:5px">${ICONS.spark} OTA 热更新就绪 · 48 KB</span>
               <span>升级 →</span>
             </button>`
          : ""
      }
    `;
  }

  function renderLivePopover() {
    const el = $("#live-tray-popover");
    if (el) el.innerHTML = buildPopoverMarkup(state.popoverRoute, true);
  }

  function renderPopoverGallery() {
    const cards = [
      { route: state.popoverRoute, label: "首页（可点击下钻交互）", interactive: true },
      { route: "group", label: "子路由 · 策略组选节点", interactive: false },
      { route: "profiles", label: "子路由 · 订阅切换", interactive: false },
      { route: "cdn", label: "子路由 · CDN 快捷优选", interactive: false },
      { route: "core", label: "子路由 · 内核详情", interactive: false },
    ];
    $("#popover-gallery").innerHTML = cards
      .map(
        (c) => `
      <div class="popover-gallery-item">
        <span class="gallery-label">${c.interactive ? '<span class="pill pill-accent">Interactive</span>' : ""} ${esc(c.label)}</span>
        <div class="popover-card">${buildPopoverMarkup(c.route, c.interactive)}</div>
      </div>`
      )
      .join("");
  }

  // --------------------------------------------------------------------------
  // Render Mobile Specs (iOS 18 + Android Material 3)
  // --------------------------------------------------------------------------
  function buildMobileBody(platform, tab) {
    const prof = activeProfile();
    const pct = prof.total > 0 ? Math.round((prof.used / prof.total) * 100) : 0;
    const grp = state.groups[0];

    if (tab === "nodes") {
      return `
        <div style="font-size:19px;font-weight:700;padding:4px 2px">${t("navProxies")}</div>
        <div class="col">
          ${state.nodes
            .slice(0, 7)
            .map((n) => {
              const sel = grp.now === n.name;
              return `
                <button type="button" class="toggle-row" style="${sel ? "border-color:var(--accent);background:var(--accent-soft)" : ""}" data-action="select-node" data-group="节点选择" data-node="${esc(n.name)}">
                  <div style="text-align:left;min-width:0">
                    <div class="fw-600 truncate">${esc(n.name)}</div>
                    <div class="text-xs text-muted mono">${esc(n.kind)}</div>
                  </div>
                  <span class="${delayPillClass(n.delay)} mono">${n.delay}ms</span>
                </button>`;
            })
            .join("")}
        </div>`;
    }

    if (tab === "profiles") {
      return `
        <div style="font-size:19px;font-weight:700;padding:4px 2px">${t("navProfiles")}</div>
        <div class="col">
          ${state.profiles
            .map((p) => {
              const active = p.id === state.activeProfileId;
              const pp = p.total > 0 ? Math.round((p.used / p.total) * 100) : 0;
              return `
                <button type="button" class="profile-card" style="text-align:left;${active ? "border-color:var(--accent)" : ""}" data-action="activate-profile" data-id="${p.id}">
                  <div class="row-between"><strong>${esc(p.name)}</strong>${active ? '<span class="pill pill-accent">启用</span>' : ""}</div>
                  <div class="progress"><div class="progress-fill" style="width:${pp}%"></div></div>
                  <div class="text-xs text-muted">${p.total > 0 ? `${p.used}/${p.total} GB` : "本地"} · ${esc(p.expire)}</div>
                </button>`;
            })
            .join("")}
        </div>`;
    }

    if (tab === "settings") {
      return `
        <div style="font-size:19px;font-weight:700;padding:4px 2px">${t("navSettings")}</div>
        <div class="card">
          <div class="setting-row"><span>OTA 热更新</span><span class="pill pill-accent">免商店审核</span></div>
          <div class="setting-row"><span>当前包</span><span class="mono text-xs">v2.1.0 (#12)</span></div>
          <div class="setting-row"><span>运行架构</span><span class="mono text-xs">${platform === "ios" ? "UIKit" : "Android Views"}</span></div>
          <div class="setting-row"><span>Bundle ID</span><span class="mono text-xs">com.fimzen.hiclash</span></div>
        </div>`;
    }

    // Home
    return `
      <div class="row-between" style="padding:2px 2px 0">
        <div>
          <div style="font-size:20px;font-weight:700;letter-spacing:-0.02em">hiclash</div>
          <div class="text-xs text-muted">${platform === "ios" ? "iOS · UIKit 原生视图" : "Android · Material 3 原生视图"}</div>
        </div>
        <span class="pill ${state.running ? "pill-green" : ""}">${state.running ? "VPN ON" : "OFF"}</span>
      </div>

      <div class="mobile-connect-orb-wrap">
        <button type="button" class="mobile-connect-orb ${state.running ? "" : "is-stopped"}" data-action="toggle-run" aria-label="Toggle VPN">
          <div class="mobile-connect-inner">
            <img src="./assets/icon.png" alt="hiclash">
            <span style="font-size:11.5px;font-weight:700">${state.running ? t("running") : t("stopped")}</span>
          </div>
        </button>
        <div class="mono text-xs text-muted">↑ ${fmtSpeed(state.upSpeed)} · ↓ ${fmtSpeed(state.downSpeed)}</div>
      </div>

      <div class="seg-control" style="width:100%;display:grid;grid-template-columns:repeat(3,1fr)">
        ${["rule", "global", "direct"]
          .map(
            (m) =>
              `<button type="button" class="seg-btn" style="justify-content:center" aria-pressed="${state.mode === m}" data-action="set-mode" data-mode="${m}">${
                m === "rule" ? t("modeRule") : m === "global" ? t("modeGlobal") : t("modeDirect")
              }</button>`
          )
          .join("")}
      </div>

      <button type="button" class="card" style="text-align:left" data-mob-tab="${platform}:nodes">
        <div class="row-between">
          <div>
            <div class="text-xs text-muted">当前节点</div>
            <div style="font-size:14px;font-weight:700;margin-top:2px">${esc(grp.now)}</div>
          </div>
          <span class="pill pill-green mono">24ms</span>
        </div>
      </button>

      <div class="card">
        <div class="row-between text-xs mb-8" style="margin-bottom:5px">
          <span class="fw-600">${esc(prof.name)}</span>
          <span class="text-muted tabular">${prof.used}/${prof.total} GB</span>
        </div>
        <div class="progress"><div class="progress-fill" style="width:${pct}%"></div></div>
      </div>
    `;
  }

  function renderMobileShowcase() {
    const buildPhone = (platform, label, tab) => {
      const isAndroid = platform === "android";
      const tabs = [
        { id: "home", label: "概览", icon: ICONS.home },
        { id: "nodes", label: "节点", icon: ICONS.proxies },
        { id: "profiles", label: "订阅", icon: ICONS.profiles },
        { id: "settings", label: "设置", icon: ICONS.settings },
      ];
      return `
        <div class="device-col">
          <span class="gallery-label">${esc(label)}</span>
          <div class="phone-frame ${isAndroid ? "is-android" : ""}">
            <div class="phone-screen">
              <div class="phone-status">
                <span class="tabular">09:00</span>
                <div class="${isAndroid ? "punch-hole" : "dynamic-island"}"></div>
                <span class="text-xs">5G 100%</span>
              </div>
              <div class="phone-body scroller">${buildMobileBody(platform, tab)}</div>
              <div class="phone-tabbar">
                ${tabs
                  .map(
                    (tb) => `
                  <button type="button" class="phone-tab ${tab === tb.id ? "is-active" : ""}" data-mob-tab="${platform}:${tb.id}">
                    <span class="m3-pill">${tb.icon}</span>
                    <span>${tb.label}</span>
                  </button>`
                  )
                  .join("")}
              </div>
            </div>
          </div>
        </div>`;
    };

    $("#mobile-showcase").innerHTML =
      buildPhone("ios", "iPhone 16 Pro · iOS Native (UIKit)", state.mobileTabIos) +
      buildPhone("android", "Pixel 9 Pro · Android Native (M3)", state.mobileTabAndroid);
  }

  // --------------------------------------------------------------------------
  // Render Design System Page
  // --------------------------------------------------------------------------
  function renderDesignSystem() {
    const swatches = [
      { name: "Brand Gradient", val: "linear-gradient(135deg,#6366f1,#ec4899,#fb923c)", token: "--brand-gradient" },
      { name: "Accent Primary", val: "var(--accent)", token: "accent / #6C4DFF · #8E75FF" },
      { name: "Surface Window", val: "var(--bg-window)", token: "bg-window / #FFFFFF · #14161D" },
      { name: "Surface Card", val: "var(--bg-card)", token: "bg-card / #F1F3F9 · #1B1E28" },
      { name: "Success / Low RTT", val: "#10b981", token: "text-emerald-500" },
      { name: "Warning / Mid RTT", val: "#f59e0b", token: "text-amber-500" },
      { name: "Danger / High RTT", val: "#f43f5e", token: "text-rose-500" },
    ];

    const trayStates = [
      { img: "./assets/tray-icon-stopped@2x.png", title: "Stopped", desc: "内核未启动" },
      { img: "./assets/tray-icon-core@2x.png", title: "Core Only", desc: "仅本地端口运行" },
      { img: "./assets/tray-icon@2x.png", title: "System Proxy", desc: "系统代理已开启" },
      { img: "./assets/tray-icon-tun@2x.png", title: "TUN Mode", desc: "增强模式 utun 已接管" },
    ];

    $("#design-system-root").innerHTML = `
      <div class="ds-section">
        <div class="card-title mb-8">品牌与语义色板（自适应浅/深色）</div>
        <div class="swatch-grid">
          ${swatches
            .map(
              (s) => `
            <div class="swatch-card">
              <div class="swatch-color" style="background:${s.val}"></div>
              <div class="swatch-info">
                <div class="fw-600">${esc(s.name)}</div>
                <div class="text-xs text-muted mono">${esc(s.token)}</div>
              </div>
            </div>`
            )
            .join("")}
        </div>
      </div>

      <div class="ds-section">
        <div class="card-title mb-8">四态菜单栏 / 系统托盘图标</div>
        <div class="tray-spec-grid">
          ${trayStates
            .map(
              (st) => `
            <div class="tray-spec-card">
              <div class="tray-spec-preview"><img src="${st.img}" alt="${st.title}"></div>
              <div>
                <div class="fw-600">${esc(st.title)}</div>
                <div class="text-xs text-muted">${esc(st.desc)}</div>
              </div>
            </div>`
            )
            .join("")}
        </div>
      </div>

      <div class="grid-2">
        <div class="card">
          <div class="card-title mb-8">核心交互组件状态</div>
          <div class="row mb-12" style="flex-wrap:wrap">
            <button type="button" class="btn btn-brand">品牌渐变 CTA</button>
            <button type="button" class="btn btn-primary">主要按钮</button>
            <button type="button" class="btn">次要按钮</button>
            <button type="button" class="btn btn-danger">危险操作</button>
          </div>
          <div class="row mb-12" style="flex-wrap:wrap">
            <span class="pill pill-green mono">24 ms</span>
            <span class="pill pill-amber mono">138 ms</span>
            <span class="pill pill-rose mono">Timeout</span>
            <span class="pill pill-accent">OTA 48KB</span>
            <span class="pill pill-sky">VLESS-REALITY</span>
          </div>
          <div class="row">
            <button type="button" class="switch" role="switch" aria-checked="true" aria-label="demo on"></button>
            <button type="button" class="switch is-green" role="switch" aria-checked="true" aria-label="demo green"></button>
            <button type="button" class="switch" role="switch" aria-checked="false" aria-label="demo off"></button>
            <div class="progress" style="flex:1"><div class="progress-fill" style="width:64%"></div></div>
          </div>
        </div>

        <div class="card">
          <div class="card-title mb-8">NSH Tailwind 4 规范速查</div>
          <div class="col text-xs mono">
            <div class="toggle-row"><span>窗口容器</span><span class="text-accent">bg-white dark:bg-[#14161D]</span></div>
            <div class="toggle-row"><span>无顶栏隐形拖拽</span><span class="text-accent">titleBar: { style: "hidden" } + windowDrag</span></div>
            <div class="toggle-row"><span>卡片次表面</span><span class="text-accent">rounded-xl bg-[#F1F3F9] dark:bg-[#1B1E28]</span></div>
            <div class="toggle-row"><span>细边框</span><span class="text-accent">border border-black/8 dark:border-white/8</span></div>
            <div class="toggle-row"><span>数值对齐</span><span class="text-accent">tabular-nums font-mono</span></div>
          </div>
        </div>
      </div>
    `;
  }

  // --------------------------------------------------------------------------
  // Full Re-render Coordinator
  // --------------------------------------------------------------------------
  function renderAll() {
    renderStudioChrome();
    renderSidebar();
    renderDesktopContent();
    renderLivePopover();
    if (state.canvas === "popover") renderPopoverGallery();
    if (state.canvas === "mobile") renderMobileShowcase();
    if (state.canvas === "tokens") renderDesignSystem();
  }

  // --------------------------------------------------------------------------
  // Theme Helper (Modern Web Guidance: meta color-scheme + localStorage)
  // --------------------------------------------------------------------------
  function applyTheme(pref) {
    state.theme = pref;
    const meta = document.querySelector('meta[name="color-scheme"]');
    if (meta) {
      meta.content = pref === "light" || pref === "dark" ? pref : "light dark";
    }
    try {
      if (pref === "system") localStorage.removeItem("hiclash-design-theme");
      else localStorage.setItem("hiclash-design-theme", pref);
    } catch (e) {}
    renderStudioChrome();
  }

  // --------------------------------------------------------------------------
  // Event Delegation
  // --------------------------------------------------------------------------
  document.addEventListener("click", (e) => {
    const canvasBtn = e.target.closest("[data-canvas]");
    if (canvasBtn) {
      state.canvas = canvasBtn.dataset.canvas;
      renderAll();
      return;
    }

    const osBtn = e.target.closest("[data-os-btn]");
    if (osBtn) {
      state.os = osBtn.dataset.osBtn;
      resetWindowPosition();
      renderStudioChrome();
      return;
    }

    const themeBtn = e.target.closest("[data-theme-btn]");
    if (themeBtn) {
      applyTheme(themeBtn.dataset.themeBtn);
      return;
    }

    const langBtn = e.target.closest("[data-lang-btn]");
    if (langBtn) {
      state.lang = langBtn.dataset.langBtn;
      renderAll();
      return;
    }

    if (e.target.closest("#tray-trigger-top") || e.target.closest("#tray-trigger-bottom") || e.target.closest("#btn-toggle-popover-win")) {
      state.popoverOpen = !state.popoverOpen;
      updateTrayIndicators();
      return;
    }

    const navBtn = e.target.closest("[data-nav]");
    if (navBtn) {
      state.page = navBtn.dataset.nav;
      state.canvas = "desktop";
      renderAll();
      return;
    }

    const popRouteBtn = e.target.closest("[data-pop-route]");
    if (popRouteBtn) {
      state.popoverRoute = popRouteBtn.dataset.popRoute;
      if (popRouteBtn.dataset.group) state.popoverGroup = popRouteBtn.dataset.group;
      renderLivePopover();
      if (state.canvas === "popover") renderPopoverGallery();
      return;
    }

    const mobTabBtn = e.target.closest("[data-mob-tab]");
    if (mobTabBtn) {
      const [plat, tab] = mobTabBtn.dataset.mobTab.split(":");
      if (plat === "ios") state.mobileTabIos = tab;
      else state.mobileTabAndroid = tab;
      renderMobileShowcase();
      return;
    }

    const actBtn = e.target.closest("[data-action]");
    if (!actBtn) return;
    const action = actBtn.dataset.action;

    switch (action) {
      case "focus-main":
        state.canvas = "desktop";
        state.popoverOpen = false;
        renderAll();
        break;
      case "open-updates":
        state.canvas = "desktop";
        state.page = "settings";
        renderAll();
        break;
      case "toggle-run":
        state.running = !state.running;
        if (!state.running) state.tunEnabled = false;
        showToast(state.running ? "Mihomo 内核已启动" : "内核已停止");
        renderAll();
        break;
      case "set-mode":
        state.mode = actBtn.dataset.mode;
        showToast(`已切换为「${state.mode.toUpperCase()}」模式`);
        renderAll();
        break;
      case "toggle-sysproxy":
        state.systemProxy = !state.systemProxy;
        showToast(state.systemProxy ? "已开启系统代理（托盘图标已更新）" : "已关闭系统代理");
        renderAll();
        break;
      case "toggle-tun":
        if (!state.running) {
          showToast("请先启动内核");
          return;
        }
        if (!state.tunEnabled) {
          state.togglingTun = true;
          renderAll();
          setTimeout(() => {
            state.togglingTun = false;
            state.tunEnabled = true;
            showToast("TUN 模式已开启（utun4，托盘图标已切换）");
            renderAll();
          }, 650);
        } else {
          state.tunEnabled = false;
          showToast("已关闭 TUN 模式");
          renderAll();
        }
        break;
      case "toggle-lan":
        state.allowLan = !state.allowLan;
        renderAll();
        break;
      case "toggle-login":
        state.launchAtLogin = !state.launchAtLogin;
        renderAll();
        break;
      case "copy-env": {
        const cmd = `export https_proxy=http://${state.listenAddr} http_proxy=http://${state.listenAddr} all_proxy=socks5://${state.listenAddr}`;
        navigator.clipboard?.writeText(cmd).catch(() => {});
        showToast("已复制终端代理环境变量命令");
        break;
      }
      case "copy-text":
        navigator.clipboard?.writeText(actBtn.dataset.text || "").catch(() => {});
        showToast(`已复制：${actBtn.dataset.text}`);
        break;
      case "select-group-tab":
        state.selectedGroup = actBtn.dataset.group;
        renderDesktopContent();
        break;
      case "toggle-node-sort":
        state.nodeSort = state.nodeSort === "delay" ? "default" : "delay";
        renderDesktopContent();
        break;
      case "select-node": {
        const grp = state.groups.find((g) => g.name === actBtn.dataset.group);
        if (grp) {
          grp.now = actBtn.dataset.node;
          showToast(`已切换 ${grp.name} → ${grp.now}`);
          renderAll();
        }
        break;
      }
      case "test-group":
        if (state.testingGroup) return;
        state.testingGroup = true;
        renderDesktopContent();
        setTimeout(() => {
          state.nodes.forEach((n) => {
            if (n.delay != null) n.delay = Math.max(16, n.delay + Math.floor(Math.random() * 24 - 12));
          });
          state.testingGroup = false;
          showToast("并发延迟测速完成");
          renderAll();
        }, 700);
        break;
      case "activate-profile":
        state.activeProfileId = actBtn.dataset.id;
        showToast(`已切换订阅：${activeProfile().name}`);
        renderAll();
        break;
      case "update-all-profiles":
        showToast("所有订阅已同步至最新");
        break;
      case "import-profile": {
        const input = $("#profile-import-input");
        const raw = (input?.value || "").trim();
        if (!raw) {
          showToast("请输入订阅 URL 或分享链接");
          return;
        }
        state.profiles.unshift({
          id: `imp-${Date.now()}`,
          name: raw.startsWith("http") ? "新导入订阅" : "导入的分享节点",
          url: raw,
          used: 0,
          total: 100,
          expire: "2027-12-31",
          nodes: 12,
          rules: 480,
          updated: "刚刚",
        });
        showToast("导入成功并已生成配置");
        renderAll();
        break;
      }
      case "open-yaml":
        $("#yaml-editor-area").value = state.yamlDraft;
        $("#yaml-modal").hidden = false;
        break;
      case "cdn-probe":
        if (state.cdnProbing) return;
        state.cdnProbing = true;
        state.cdnProgress = 18;
        renderDesktopContent();
        const timer = setInterval(() => {
          state.cdnProgress = Math.min(100, state.cdnProgress + 28);
          if (state.cdnProgress >= 100) {
            clearInterval(timer);
            state.cdnProbing = false;
            state.cdnHosts.forEach((h) => {
              if (h.sniOk && h.rtt != null) h.rtt = Math.max(28, h.rtt + Math.floor(Math.random() * 14 - 7));
            });
            showToast("TLS+SNI 真实握手测速完成");
          }
          renderAll();
        }, 280);
        break;
      case "cdn-apply":
        state.cdnAppliedHost = actBtn.dataset.host;
        showToast(`已应用 CDN 优选域名：${state.cdnAppliedHost}`);
        renderAll();
        break;
      case "cdn-restore":
        state.cdnAppliedHost = "";
        showToast("已恢复原始订阅节点配置");
        renderAll();
        break;
      case "close-conn":
        state.connections = state.connections.filter((c) => c.id !== actBtn.dataset.id);
        renderAll();
        break;
      case "close-all-conns":
        state.connections = [];
        showToast("已断开所有活跃连接");
        renderAll();
        break;
      case "set-log-filter":
        state.logFilter = actBtn.dataset.level;
        renderDesktopContent();
        break;
      case "clear-logs":
        state.logs = [];
        renderDesktopContent();
        break;
      case "set-rule-filter":
        state.ruleFilter = actBtn.dataset.type;
        renderDesktopContent();
        break;
      case "set-update-mode":
        state.updateDemoMode = actBtn.dataset.mode;
        state.updatePhase = "available";
        state.updateProgress = 0;
        renderDesktopContent();
        break;
      case "set-channel":
        state.updateChannel = actBtn.dataset.channel;
        showToast(`更新频道已切换为 ${state.updateChannel}`);
        renderDesktopContent();
        break;
      case "start-update": {
        state.updatePhase = "downloading";
        state.updateProgress = 12;
        renderDesktopContent();
        const uTimer = setInterval(() => {
          state.updateProgress = Math.min(100, state.updateProgress + 22);
          if (state.updateProgress >= 100) {
            clearInterval(uTimer);
            state.updatePhase = "ready";
            showToast("差分补丁校验通过（Ed25519 + SHA-256）");
          }
          renderDesktopContent();
        }, 260);
        break;
      }
      case "apply-update":
        state.updatePhase = "upToDate";
        state.otaBadgeVisible = false;
        showToast(state.updateDemoMode === "ota" ? "已热重启加载最新 .nshpkg！" : "已原子替换并重启至 v2.2.0！");
        renderAll();
        break;
      case "install-on-quit":
        state.updatePhase = "upToDate";
        showToast("已排程：将在下次退出应用时静默安装");
        renderDesktopContent();
        break;
      case "reset-update-demo":
        state.updatePhase = "available";
        state.updateProgress = 0;
        state.otaBadgeVisible = true;
        renderAll();
        break;
    }
  });

  // Search inputs (update DOM in place without stealing focus)
  document.addEventListener("input", (e) => {
    if (e.target.id === "node-search-input") {
      state.nodeSearch = e.target.value;
      const pos = e.target.selectionStart;
      renderDesktopContent();
      const next = $("#node-search-input");
      if (next) {
        next.focus();
        next.setSelectionRange(pos, pos);
      }
    } else if (e.target.id === "conn-search-input") {
      state.connSearch = e.target.value;
      const pos = e.target.selectionStart;
      renderDesktopContent();
      const next = $("#conn-search-input");
      if (next) {
        next.focus();
        next.setSelectionRange(pos, pos);
      }
    }
  });

  // YAML Modal
  const closeYaml = () => ($("#yaml-modal").hidden = true);
  $("#yaml-modal-close").addEventListener("click", closeYaml);
  $("#yaml-modal-cancel").addEventListener("click", closeYaml);
  $("#yaml-modal-save").addEventListener("click", () => {
    state.yamlDraft = $("#yaml-editor-area").value;
    closeYaml();
    showToast("config.yaml 已保存并触发内核热重载");
  });

  // Sync cross-tab color-scheme overrides
  window.addEventListener("storage", (e) => {
    if (e.key === "hiclash-design-theme") {
      applyTheme(e.newValue || "system");
    }
  });

  // Live telemetry tick (lightweight DOM patch so inputs & scroll never jump)
  setInterval(() => {
    if (state.running) {
      state.uptimeSecs += 1;
      const nextDown = Math.max(220, Math.round(state.downHistory[state.downHistory.length - 1] + (Math.random() * 520 - 250)));
      const nextUp = Math.max(40, Math.round(state.upHistory[state.upHistory.length - 1] + (Math.random() * 140 - 68)));
      state.downHistory.push(nextDown);
      state.downHistory.shift();
      state.upHistory.push(nextUp);
      state.upHistory.shift();
      state.downSpeed = nextDown * 1024;
      state.upSpeed = nextUp * 1024;
      state.downTotal += state.downSpeed;
      state.upTotal += state.upSpeed;
    } else {
      state.downSpeed = 0;
      state.upSpeed = 0;
    }

    updateTrayIndicators();
    const dv = $("#ov-down-val");
    const uv = $("#ov-up-val");
    const sp = $("#ov-sparkline");
    if (dv) dv.textContent = fmtSpeed(state.downSpeed);
    if (uv) uv.textContent = fmtSpeed(state.upSpeed);
    if (sp) sp.innerHTML = buildSparklineSvg();
    if (state.canvas === "desktop") renderSidebar();
  }, 1400);

  // Invisible Window Drag Strip (simulates NSH titleBar: hidden + windowDrag)
  let winDx = 0;
  let winDy = 0;
  function applyWindowOffset(dx, dy) {
    winDx = dx;
    winDy = dy;
    const win = $("#main-window");
    if (win) {
      win.style.setProperty("--win-dx", `${dx}px`);
      win.style.setProperty("--win-dy", `${dy}px`);
    }
  }
  function resetWindowPosition() {
    applyWindowOffset(0, 0);
  }

  const dragStrip = $("[data-window-drag]");
  if (dragStrip) {
    dragStrip.addEventListener("pointerdown", (e) => {
      if (e.button !== 0) return;
      const win = $("#main-window");
      if (!win) return;
      const startX = e.clientX;
      const startY = e.clientY;
      const baseX = winDx;
      const baseY = winDy;
      win.classList.add("is-dragging");
      dragStrip.setPointerCapture(e.pointerId);

      const onMove = (ev) => {
        const nextX = Math.max(-180, Math.min(260, baseX + (ev.clientX - startX)));
        const nextY = Math.max(-24, Math.min(180, baseY + (ev.clientY - startY)));
        applyWindowOffset(nextX, nextY);
      };
      const onUp = () => {
        win.classList.remove("is-dragging");
        dragStrip.removeEventListener("pointermove", onMove);
        dragStrip.removeEventListener("pointerup", onUp);
        dragStrip.removeEventListener("pointercancel", onUp);
      };
      dragStrip.addEventListener("pointermove", onMove);
      dragStrip.addEventListener("pointerup", onUp);
      dragStrip.addEventListener("pointercancel", onUp);
    });

    dragStrip.addEventListener("dblclick", () => {
      resetWindowPosition();
      showToast("窗口已归位");
    });
  }

  // Initial Render
  renderAll();
})();
