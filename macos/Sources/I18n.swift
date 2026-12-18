import Foundation

enum LangPref: String, CaseIterable {
    case auto
    case zh
    case en
}

enum ResolvedLang {
    case zh
    case en

    static func resolve(_ pref: LangPref) -> ResolvedLang {
        switch pref {
        case .zh: return .zh
        case .en: return .en
        case .auto:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return preferred.hasPrefix("zh") ? .zh : .en
        }
    }
}

struct Messages {
    let coreTitle: String
    let running: String
    let stopped: String
    let mixedPort: String
    let traffic: String
    let copyExportCmd: String
    let modeRule: String
    let modeGlobal: String
    let modeDirect: String
    let setSystemProxy: String
    let enhancedModeTun: String
    let subscriptions: String
    let defaultProfileName: String
    let customNodesProfileName: String
    let connectionsAndLogs: String
    let activeCount: (UInt64) -> String
    let reloadConfig: String
    let rulesCount: (Int) -> String
    let openConfigFolder: String
    let checkForUpdates: String
    let settings: String
    let quitApp: String
    let back: String
    // Core detail
    let rustCoreTitle: String
    let runningWithUptime: (String) -> String
    let protocols: String
    let totalUpload: String
    let totalDownload: String
    let resetTrafficStats: String
    let loadedSummary: (Int, Int) -> String
    let restartCore: String
    let stopCore: String
    let startCore: String
    // Group detail
    let groupNotFound: String
    let testAll: String
    let testing: String
    let groupHeader: (String, String) -> String
    let groupMemberPrefix: (String) -> String
    let nodeFallback: String
    let timeout: String
    let unsupported: String
    let ping: String
    // Subscriptions
    let subscriptionsTitle: String
    let subUrlPlaceholder: String
    let subNamePlaceholder: String
    let pasteUrl: String
    let importSub: String
    let importingSub: String
    let localProfileBadge: String
    let remoteProfileBadge: String
    let updateProfile: String
    let updatingProfile: String
    let updateAll: String
    let updatingAll: String
    let renameProfile: String
    let copySubUrl: String
    let deleteProfile: String
    let quotaUsed: (String, String) -> String
    let expiresAt: (String) -> String
    let updatedAt: (String) -> String
    let toastSubUrlRequired: String
    let toastSubImportFailed: String
    let toastSubUpdateFailed: String
    let toastProfileSwitchFailed: String
    let toastProfileDeleteFailed: String
    // Activity
    let activityTitle: String
    let closeAll: String
    let clear: String
    let connectionsTab: (UInt64) -> String
    let logsTab: (Int) -> String
    let noConnections: String
    let noLogs: String
    // Settings
    let settingsTitle: String
    let apply: String
    let languageLabel: String
    let langAuto: String
    let langZh: String
    let langEn: String
    let allowLan: String
    let launchAtLogin: String
    let autoCheckUpdates: String
    let portLabel: String
    let configFileLabel: String
    let revealInFinder: String
    let resetDefault: String
    let saveAndApply: String
    // Errors
    let toastStartFailed: String
    let toastRestartFailed: String
    let toastSysProxyFailed: String
    let toastTunFailed: String
    let tunAuthPrompt: String
    let toastAllowLanFailed: String
    let toastPortInvalid: String
    let toastPortFailed: String
    let toastLaunchAtLoginFailed: String
    let toastModeFailed: String
    let toastSelectFailed: String
    let toastTestFailed: String
    let toastNodeUnreachable: (String) -> String
    let toastReloadFailed: String
    let toastInvalidYaml: String
    let toastResetFailed: String
    let toastOpenFolderFailed: String
    // Updates
    let updateTitle: String
    let checkingUpdates: String
    let upToDateShort: String
    let upToDateFull: String
    let currentVersionLabel: String
    let latestVersionLabel: String
    let releaseNotesLabel: String
    let noReleaseNotes: String
    let downloadAndInstall: String
    let downloadingUpdate: String
    let verifyingUpdate: String
    let installingUpdate: String
    let viewOnGitHub: String
    let checkAgain: String
    // Custom nodes & CDN optimizer
    let customNodesTitle: String
    let manageNodes: String
    let noCustomNodes: String
    let copyShareLink: String
    let cdnOptimizeEntry: String
    let cdnOptimizeTitle: String
    let cdnEligibleCount: (Int) -> String
    let cdnNoEligible: String
    let cdnTargetAll: (Int) -> String
    let cdnTargetLabel: String
    let cdnHostPlaceholder: String
    let cdnAddHost: String
    let cdnProbeAll: String
    let cdnProbing: String
    let cdnApplyFastest: String
    let cdnExpandTop: String
    let cdnRestoreOriginal: String
    let cdnRestoredBadge: String
    let cdnOptimizedBadge: String
    let cdnApplyHint: String
    let cdnAppliedCount: (Int) -> String
    let cdnExpandedCount: (Int) -> String

    static func forLang(_ lang: ResolvedLang) -> Messages {
        switch lang {
        case .zh: return zh
        case .en: return en
        }
    }

    static let zh = Messages(
        coreTitle: "hiclash 核心",
        running: "运行中",
        stopped: "已停止",
        mixedPort: "混合端口",
        traffic: "实时流量",
        copyExportCmd: "复制终端代理命令",
        modeRule: "规则判断",
        modeGlobal: "全局连接",
        modeDirect: "直接连接",
        setSystemProxy: "设置为系统代理",
        enhancedModeTun: "增强模式 (TUN)",
        subscriptions: "订阅管理...",
        defaultProfileName: "默认配置",
        customNodesProfileName: "自建节点",
        connectionsAndLogs: "连接与日志...",
        activeCount: { "\($0) 活跃" },
        reloadConfig: "重载配置",
        rulesCount: { "\($0) 条规则" },
        openConfigFolder: "打开配置文件夹",
        checkForUpdates: "检查更新...",
        settings: "偏好设置...",
        quitApp: "退出 hiclash",
        back: "返回",
        rustCoreTitle: "hiclash Mihomo 内核",
        runningWithUptime: { "运行中 · 已运行 \($0)" },
        protocols: "入站协议",
        totalUpload: "累计上传",
        totalDownload: "累计下载",
        resetTrafficStats: "清零流量",
        loadedSummary: { "\($0) 节点 · \($1) 规则" },
        restartCore: "重启核心",
        stopCore: "停止核心",
        startCore: "启动核心",
        groupNotFound: "策略组不存在",
        testAll: "全部测速",
        testing: "测速中...",
        groupHeader: { "\($0.uppercased()) · 当前：\($1)" },
        groupMemberPrefix: { "策略组 · \($0)" },
        nodeFallback: "节点",
        timeout: "超时",
        unsupported: "暂不支持",
        ping: "测速",
        subscriptionsTitle: "订阅管理",
        subUrlPlaceholder: "订阅链接或 vless/vmess/hy2 节点...",
        subNamePlaceholder: "名称（留空自动识别）",
        pasteUrl: "粘贴",
        importSub: "导入订阅",
        importingSub: "导入中...",
        localProfileBadge: "本地",
        remoteProfileBadge: "订阅",
        updateProfile: "更新",
        updatingProfile: "更新中",
        updateAll: "全部更新",
        updatingAll: "更新中...",
        renameProfile: "重命名",
        copySubUrl: "复制订阅链接",
        deleteProfile: "删除",
        quotaUsed: { "已用 \($0) / \($1)" },
        expiresAt: { "到期 \($0)" },
        updatedAt: { "更新于 \($0)" },
        toastSubUrlRequired: "请先输入有效的订阅链接",
        toastSubImportFailed: "订阅导入失败",
        toastSubUpdateFailed: "订阅更新失败",
        toastProfileSwitchFailed: "切换配置失败",
        toastProfileDeleteFailed: "删除配置失败",
        activityTitle: "连接与日志",
        closeAll: "断开全部",
        clear: "清空",
        connectionsTab: { "连接 (\($0))" },
        logsTab: { "日志 (\($0))" },
        noConnections: "暂无代理连接",
        noLogs: "暂无日志",
        settingsTitle: "偏好设置",
        apply: "应用",
        languageLabel: "界面语言",
        langAuto: "跟随系统",
        langZh: "简体中文",
        langEn: "English",
        allowLan: "允许局域网连接",
        launchAtLogin: "开机自启",
        autoCheckUpdates: "自动检查更新",
        portLabel: "混合端口",
        configFileLabel: "YAML 配置文件",
        revealInFinder: "打开目录",
        resetDefault: "恢复默认",
        saveAndApply: "保存并应用",
        toastStartFailed: "代理核心启动失败",
        toastRestartFailed: "核心重启失败",
        toastSysProxyFailed: "系统代理切换失败",
        toastTunFailed: "增强模式启动失败",
        tunAuthPrompt: "hiclash 需要一次管理员授权以启用增强模式 (TUN)，授权后无需重复输入密码。",
        toastAllowLanFailed: "局域网监听切换失败",
        toastPortInvalid: "端口号必须在 1 - 65535 之间",
        toastPortFailed: "端口修改失败",
        toastLaunchAtLoginFailed: "开机自启设置失败",
        toastModeFailed: "出站模式切换失败",
        toastSelectFailed: "节点切换失败",
        toastTestFailed: "延迟测速失败",
        toastNodeUnreachable: { "\($0) 不可达" },
        toastReloadFailed: "配置重载失败",
        toastInvalidYaml: "YAML 配置格式错误",
        toastResetFailed: "恢复默认失败",
        toastOpenFolderFailed: "无法打开配置文件夹",
        updateTitle: "软件更新",
        checkingUpdates: "检查中...",
        upToDateShort: "✓ 最新",
        upToDateFull: "当前已是最新版本",
        currentVersionLabel: "当前版本",
        latestVersionLabel: "最新版本",
        releaseNotesLabel: "更新日志",
        noReleaseNotes: "暂无更新说明",
        downloadAndInstall: "下载并自动更新",
        downloadingUpdate: "正在下载更新...",
        verifyingUpdate: "正在校验 SHA-256 与签名...",
        installingUpdate: "正在替换并重启 hiclash...",
        viewOnGitHub: "在 GitHub 查看",
        checkAgain: "重新检查",
        customNodesTitle: "自建节点",
        manageNodes: "管理节点",
        noCustomNodes: "暂无自建节点，可直接粘贴 vless://、vmess:// 等链接导入",
        copyShareLink: "复制分享链接",
        cdnOptimizeEntry: "优选域名 / IP...",
        cdnOptimizeTitle: "优选域名 / IP",
        cdnEligibleCount: { "\($0) 个 CDN 节点" },
        cdnNoEligible: "当前配置暂无支持 CDN 优选的节点（需 TLS + WS/gRPC/H2 且非 Reality）",
        cdnTargetAll: { "全部 CDN 节点 (\($0))" },
        cdnTargetLabel: "目标节点",
        cdnHostPlaceholder: "添加优选域名或 IP（可批量粘贴）",
        cdnAddHost: "添加",
        cdnProbeAll: "测速",
        cdnProbing: "测速中...",
        cdnApplyFastest: "应用最快",
        cdnExpandTop: "裂变 Top 5 进自动优选组",
        cdnRestoreOriginal: "还原原地址",
        cdnRestoredBadge: "已还原",
        cdnOptimizedBadge: "已优选",
        cdnApplyHint: "点击任意域名/IP 即可一键替换 server（自动保留原 SNI 与 Host）",
        cdnAppliedCount: { "已为 \($0) 个节点应用优选地址" },
        cdnExpandedCount: { "已生成 \($0) 个优选节点并加入 CDN-Auto 组" }
    )

    static let en = Messages(
        coreTitle: "hiclash Core",
        running: "Running",
        stopped: "Stopped",
        mixedPort: "Mixed Port",
        traffic: "Traffic",
        copyExportCmd: "Copy export command",
        modeRule: "Rule",
        modeGlobal: "Global",
        modeDirect: "Direct",
        setSystemProxy: "Set as system proxy",
        enhancedModeTun: "Enhanced Mode (TUN)",
        subscriptions: "Subscriptions...",
        defaultProfileName: "Default",
        customNodesProfileName: "Custom Nodes",
        connectionsAndLogs: "Connections & Logs...",
        activeCount: { "\($0) active" },
        reloadConfig: "Reload Config",
        rulesCount: { "\($0) rules" },
        openConfigFolder: "Open Config Folder",
        checkForUpdates: "Check for Updates...",
        settings: "Settings...",
        quitApp: "Quit hiclash",
        back: "Back",
        rustCoreTitle: "hiclash Mihomo Core",
        runningWithUptime: { "Running · Uptime \($0)" },
        protocols: "Inbound",
        totalUpload: "Total Upload",
        totalDownload: "Total Download",
        resetTrafficStats: "Reset Stats",
        loadedSummary: { "\($0) nodes · \($1) rules" },
        restartCore: "Restart Core",
        stopCore: "Stop Core",
        startCore: "Start Core",
        groupNotFound: "Group not found",
        testAll: "Benchmark",
        testing: "Testing...",
        groupHeader: { "\($0.uppercased()) · Active: \($1)" },
        groupMemberPrefix: { "Group · \($0)" },
        nodeFallback: "Node",
        timeout: "Timeout",
        unsupported: "Unsupported",
        ping: "Ping",
        subscriptionsTitle: "Subscriptions",
        subUrlPlaceholder: "Subscription URL or vless/vmess/hy2 link...",
        subNamePlaceholder: "Name (optional)",
        pasteUrl: "Paste",
        importSub: "Import",
        importingSub: "Importing...",
        localProfileBadge: "Local",
        remoteProfileBadge: "Sub",
        updateProfile: "Update",
        updatingProfile: "...",
        updateAll: "Update All",
        updatingAll: "Updating...",
        renameProfile: "Rename",
        copySubUrl: "Copy URL",
        deleteProfile: "Delete",
        quotaUsed: { "\($0) / \($1)" },
        expiresAt: { "Expires \($0)" },
        updatedAt: { "Updated \($0)" },
        toastSubUrlRequired: "Please enter a valid subscription URL",
        toastSubImportFailed: "Failed to import subscription",
        toastSubUpdateFailed: "Failed to update subscription",
        toastProfileSwitchFailed: "Failed to switch profile",
        toastProfileDeleteFailed: "Failed to delete profile",
        activityTitle: "Activity",
        closeAll: "Close All",
        clear: "Clear",
        connectionsTab: { "Connections (\($0))" },
        logsTab: { "Logs (\($0))" },
        noConnections: "No connections yet",
        noLogs: "No logs",
        settingsTitle: "Settings",
        apply: "Apply",
        languageLabel: "Language",
        langAuto: "System",
        langZh: "简体中文",
        langEn: "English",
        allowLan: "Allow Connect from LAN",
        launchAtLogin: "Launch at Login",
        autoCheckUpdates: "Auto Check Updates",
        portLabel: "Mixed Port",
        configFileLabel: "YAML Configuration",
        revealInFinder: "Reveal",
        resetDefault: "Reset Default",
        saveAndApply: "Save & Apply",
        toastStartFailed: "Failed to start proxy core",
        toastRestartFailed: "Failed to restart core",
        toastSysProxyFailed: "Failed to toggle system proxy",
        toastTunFailed: "Failed to enable TUN mode",
        tunAuthPrompt: "hiclash needs a one-time administrator authorization to enable Enhanced Mode (TUN).",
        toastAllowLanFailed: "Failed to toggle Allow LAN",
        toastPortInvalid: "Port must be between 1 and 65535",
        toastPortFailed: "Failed to update port",
        toastLaunchAtLoginFailed: "Failed to update Launch at Login",
        toastModeFailed: "Failed to switch mode",
        toastSelectFailed: "Failed to select node",
        toastTestFailed: "Latency test failed",
        toastNodeUnreachable: { "\($0) unreachable" },
        toastReloadFailed: "Failed to reload config",
        toastInvalidYaml: "Invalid YAML configuration",
        toastResetFailed: "Failed to reset default config",
        toastOpenFolderFailed: "Failed to open config folder",
        updateTitle: "Software Update",
        checkingUpdates: "Checking...",
        upToDateShort: "✓ Latest",
        upToDateFull: "You're up to date",
        currentVersionLabel: "Current",
        latestVersionLabel: "Latest",
        releaseNotesLabel: "Release Notes",
        noReleaseNotes: "No release notes provided.",
        downloadAndInstall: "Download & Install",
        downloadingUpdate: "Downloading update...",
        verifyingUpdate: "Verifying SHA-256 & signature...",
        installingUpdate: "Installing & relaunching...",
        viewOnGitHub: "View on GitHub",
        checkAgain: "Check Again",
        customNodesTitle: "Custom Nodes",
        manageNodes: "Manage Nodes",
        noCustomNodes: "No custom nodes yet. Paste vless://, vmess://, trojan://, ss://, or hy2:// links to import.",
        copyShareLink: "Copy Share Link",
        cdnOptimizeEntry: "CDN Preferred Domain / IP...",
        cdnOptimizeTitle: "CDN Optimizer",
        cdnEligibleCount: { "\($0) CDN nodes" },
        cdnNoEligible: "No CDN-eligible nodes in active profile (requires TLS + WS/gRPC/H2, non-Reality).",
        cdnTargetAll: { "All CDN Nodes (\($0))" },
        cdnTargetLabel: "Target",
        cdnHostPlaceholder: "Add preferred domain or IP (multi-paste)",
        cdnAddHost: "Add",
        cdnProbeAll: "Probe",
        cdnProbing: "Probing...",
        cdnApplyFastest: "Apply Fastest",
        cdnExpandTop: "Expand Top 5 into CDN-Auto",
        cdnRestoreOriginal: "Restore Original",
        cdnRestoredBadge: "Restored",
        cdnOptimizedBadge: "Optimized",
        cdnApplyHint: "Click any domain/IP to replace server while preserving original SNI & Host.",
        cdnAppliedCount: { "Applied preferred host to \($0) node(s)" },
        cdnExpandedCount: { "Created \($0) preferred node(s) in CDN-Auto" }
    )
}
