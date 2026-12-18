import Foundation

final class MihomoCore: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var runningPrivileged: Bool = false
    private var helperControlPipe: Pipe?
    private var ctlPort: Int = 0
    private var secret: String = ""
    private var startedAt: Date?
    private var coreVersion: String = "Mihomo"

    private var activePort: Int = 7890
    private var allowLan: Bool = false
    private var mode: String = "rule"
    private var systemProxy: Bool = false
    private var tunEnabled: Bool = false
    private var tunDevice: String? = nil
    private var rawYaml: String = ""
    private var profileStore: ProfileStore = ProfileStore(active_id: "default", profiles: [])

    private var uploadSpeed: UInt64 = 0
    private var downloadSpeed: UInt64 = 0
    private var persistedUploadTotal: UInt64 = 0
    private var persistedDownloadTotal: UInt64 = 0
    private var sessionUploadTotal: UInt64 = 0
    private var sessionDownloadTotal: UInt64 = 0
    private var sessionUploadBaseline: UInt64 = 0
    private var sessionDownloadBaseline: UInt64 = 0
    private var lastStatsFlushAt: Date = .distantPast
    private var lastFlushedUpload: UInt64 = 0
    private var lastFlushedDownload: UInt64 = 0
    private var logs: [LogEntry] = []
    private var nextLogId: UInt64 = 1
    private var groupOrder: [String] = []
    private var lastError: String? = nil

    private var trafficTask: Task<Void, Never>?
    private var logsTask: Task<Void, Never>?

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 8
        cfg.timeoutIntervalForResource = 25
        // Bypass system proxy for localhost Mihomo controller traffic
        cfg.connectionProxyDictionary = [:]
        return URLSession(configuration: cfg)
    }()

    /// Dedicated long-lived session for Mihomo `/traffic` and `/logs` streaming endpoints.
    private let streamSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 60 * 60 * 24 * 365
        cfg.timeoutIntervalForResource = 60 * 60 * 24 * 365
        cfg.connectionProxyDictionary = [:]
        return URLSession(configuration: cfg)
    }()

    private let subSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 30
        return URLSession(configuration: cfg)
    }()

    init() {
        SystemTools.ensureConfigDirs()
        SystemTools.ensureBundledGeodata()
        let prefs = SystemTools.loadPrefs()
        self.allowLan = prefs.allow_lan ?? false
        let savedStats = SystemTools.loadTrafficStats()
        self.persistedUploadTotal = savedStats.upload_total
        self.persistedDownloadTotal = savedStats.download_total
        self.lastFlushedUpload = savedStats.upload_total
        self.lastFlushedDownload = savedStats.download_total

        let fallbackYaml: String = {
            if let existing = try? String(contentsOf: SystemTools.configYamlURL, encoding: .utf8),
               !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return existing
            }
            return Self.defaultClashYaml
        }()

        let (store, activeYaml) = Self.loadStoreOrDefault(fallbackYaml: fallbackYaml)
        self.profileStore = store
        self.rawYaml = activeYaml
        self.groupOrder = Self.extractGroupOrder(from: activeYaml)
        self.activePort = prefs.mixed_port ?? Self.extractYamlPort(from: activeYaml) ?? 17890
        self.mode = Self.extractYamlMode(from: activeYaml) ?? "rule"
        if prefs.tun_enabled == true && isTunReadyWithoutPrompt() {
            self.tunEnabled = true
        }
        pushLog(level: "info", message: "hiclash (Mihomo) initialized")
    }

    // MARK: - Mihomo Binary Discovery

    private func findMihomoBinary() throws -> URL {
        if let bundled = Bundle.main.url(forResource: "mihomo", withExtension: nil),
           FileManager.default.isExecutableFile(atPath: bundled.path) {
            return bundled
        }
        let devPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("macos/bin/mihomo")
        if FileManager.default.isExecutableFile(atPath: devPath.path) {
            return devPath
        }
        throw CoreError("Mihomo binary not found inside app bundle")
    }

    private func findHelperBinary() throws -> URL {
        if let bundled = Bundle.main.url(forResource: "hiclash-helper", withExtension: nil),
           FileManager.default.isExecutableFile(atPath: bundled.path) {
            return bundled
        }
        let devPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("macos/bin/hiclash-helper")
        if FileManager.default.isExecutableFile(atPath: devPath.path) {
            return devPath
        }
        throw CoreError("TUN helper binary not found inside app bundle")
    }

    private func isTunReadyWithoutPrompt() -> Bool {
        guard let helper = try? findHelperBinary(),
              let mihomo = try? findMihomoBinary() else {
            return false
        }
        return SystemTools.isTunHelperAuthorized(helperURL: helper, mihomoURL: mihomo)
    }

    // MARK: - Lifecycle

    func start(privileged: Bool? = nil) async throws -> String {
        if isProcessRunning {
            return currentListenAddr
        }

        let wantPrivileged: Bool = {
            if let explicit = privileged { return explicit }
            return lock.withLock { tunEnabled } && isTunReadyWithoutPrompt()
        }()

        let bin: URL
        if wantPrivileged {
            bin = URL(fileURLWithPath: SystemTools.privilegedHelperPath)
            guard FileManager.default.isExecutableFile(atPath: bin.path) else {
                throw CoreError("Privileged TUN helper is not installed")
            }
        } else {
            bin = try findMihomoBinary()
        }

        let host = lock.withLock { allowLan ? "0.0.0.0" : "127.0.0.1" }
        var desiredPort = lock.withLock { activePort }

        if !SystemTools.isPortAvailable(desiredPort, host: host) {
            // Gracefully fall back if desired port (e.g. 7890) is currently occupied by another Clash
            let candidates = [17890, 17891, 17892, SystemTools.pickEphemeralPort()]
            if let free = candidates.first(where: { $0 != desiredPort && SystemTools.isPortAvailable($0, host: host) }) {
                pushLog(level: "warn", message: "Port \(desiredPort) is in use; falling back to \(free)")
                desiredPort = free
            } else {
                throw CoreError("Port \(desiredPort) is already in use")
            }
        }

        let ctl = SystemTools.pickEphemeralPort()
        let sec = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let currentYaml = lock.withLock { rawYaml }
        let currentAllowLan = lock.withLock { allowLan }
        let currentMode = lock.withLock { mode }
        let currentTun = wantPrivileged && lock.withLock { tunEnabled }

        let runtimeYaml = Self.buildRuntimeYaml(
            from: currentYaml,
            mixedPort: desiredPort,
            allowLan: currentAllowLan,
            mode: currentMode,
            tunEnabled: currentTun
        )
        SystemTools.ensureConfigDirs()
        try runtimeYaml.write(to: SystemTools.runtimeYamlURL, atomically: true, encoding: .utf8)

        let proc = Process()
        proc.executableURL = bin
        proc.arguments = [
            "-d", SystemTools.configDir.path,
            "-f", SystemTools.runtimeYamlURL.path,
            "-ext-ctl", "127.0.0.1:\(ctl)",
            "-secret", sec,
        ]
        proc.currentDirectoryURL = SystemTools.configDir

        var ctrlPipe: Pipe? = nil
        if wantPrivileged {
            let p = Pipe()
            proc.standardInput = p
            ctrlPipe = p
        }

        let errPipe = Pipe()
        let outPipe = Pipe()
        proc.standardError = errPipe
        proc.standardOutput = outPipe

        let errBuffer = LockedStringBuffer()
        errPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            errBuffer.append(text)
            for line in text.split(separator: "\n") {
                let msg = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if !msg.isEmpty {
                    self?.pushLog(level: "warn", message: msg)
                }
            }
        }
        outPipe.fileHandleForReading.readabilityHandler = { handle in
            _ = handle.availableData
        }

        proc.terminationHandler = { [weak self] p in
            errPipe.fileHandleForReading.readabilityHandler = nil
            outPipe.fileHandleForReading.readabilityHandler = nil
            self?.handleProcessExit(proc: p)
        }

        try proc.run()

        lock.withLock {
            self.process = proc
            self.runningPrivileged = wantPrivileged
            self.helperControlPipe = ctrlPipe
            self.ctlPort = ctl
            self.secret = sec
            self.activePort = desiredPort
            self.startedAt = Date()
            self.sessionUploadTotal = 0
            self.sessionDownloadTotal = 0
            self.sessionUploadBaseline = 0
            self.sessionDownloadBaseline = 0
            self.lastError = nil
        }

        // Wait for Mihomo controller API to become ready
        var ready = false
        for _ in 0..<45 {
            if !proc.isRunning {
                break
            }
            if let ver = try? await fetchVersion(ctlPort: ctl, secret: sec) {
                lock.withLock { self.coreVersion = ver }
                ready = true
                break
            }
            try? await Task.sleep(nanoseconds: 80_000_000)
        }

        if !ready {
            stop(keepSystemProxy: true)
            let detail = errBuffer.snapshot().trimmingCharacters(in: .whitespacesAndNewlines)
            let msg = detail.isEmpty ? "Mihomo failed to start on port \(desiredPort)" : detail
            lock.withLock { self.lastError = msg }
            throw CoreError(msg)
        }

        startStreamingTasks(ctlPort: ctl, secret: sec)
        let addr = currentListenAddr
        let privTag = wantPrivileged ? " [TUN]" : ""
        pushLog(level: "info", message: "Mihomo \(lock.withLock { coreVersion })\(privTag) listening on \(addr)")
        return addr
    }

    func stop(keepSystemProxy: Bool = false) {
        trafficTask?.cancel()
        trafficTask = nil
        logsTask?.cancel()
        logsTask = nil

        let wasSysProxy = lock.withLock { systemProxy }
        if !keepSystemProxy && wasSysProxy {
            _ = try? SystemTools.setSystemProxy(enable: false, host: "127.0.0.1", port: 0)
            lock.withLock { systemProxy = false }
            pushLog(level: "info", message: "System proxy disabled on stop")
        }

        let (procToStop, wasPrivileged, ctrlPipe, statsToSave): (Process?, Bool, Pipe?, TrafficStats) = lock.withLock {
            let effUp = self.sessionUploadTotal >= self.sessionUploadBaseline
                ? self.sessionUploadTotal - self.sessionUploadBaseline
                : self.sessionUploadTotal
            let effDn = self.sessionDownloadTotal >= self.sessionDownloadBaseline
                ? self.sessionDownloadTotal - self.sessionDownloadBaseline
                : self.sessionDownloadTotal
            self.persistedUploadTotal &+= effUp
            self.persistedDownloadTotal &+= effDn
            self.sessionUploadTotal = 0
            self.sessionDownloadTotal = 0
            self.sessionUploadBaseline = 0
            self.sessionDownloadBaseline = 0
            self.lastFlushedUpload = self.persistedUploadTotal
            self.lastFlushedDownload = self.persistedDownloadTotal
            self.lastStatsFlushAt = Date()

            let p = self.process
            let priv = self.runningPrivileged
            let pipe = self.helperControlPipe
            self.process = nil
            self.runningPrivileged = false
            self.helperControlPipe = nil
            self.startedAt = nil
            self.uploadSpeed = 0
            self.downloadSpeed = 0
            if !keepSystemProxy {
                self.tunEnabled = false
                self.tunDevice = nil
            }
            return (p, priv, pipe, TrafficStats(upload_total: self.persistedUploadTotal, download_total: self.persistedDownloadTotal))
        }
        SystemTools.saveTrafficStats(statsToSave)

        if let p = procToStop, p.isRunning {
            if wasPrivileged {
                if let w = ctrlPipe?.fileHandleForWriting {
                    if let data = "STOP\n".data(using: .utf8) {
                        try? w.write(contentsOf: data)
                    }
                    try? w.close()
                }
                let deadline = Date().addingTimeInterval(3.2)
                while p.isRunning && Date() < deadline {
                    Thread.sleep(forTimeInterval: 0.05)
                }
            } else {
                p.terminate()
                let deadline = Date().addingTimeInterval(1.5)
                while p.isRunning && Date() < deadline {
                    Thread.sleep(forTimeInterval: 0.05)
                }
                if p.isRunning {
                    kill(p.processIdentifier, SIGKILL)
                }
            }
            pushLog(level: "info", message: "Mihomo core stopped")
        } else if let w = ctrlPipe?.fileHandleForWriting {
            try? w.close()
        }
    }

    private func handleProcessExit(proc: Process) {
        let isCurrent = lock.withLock { self.process === proc }
        guard isCurrent else { return }
        trafficTask?.cancel()
        logsTask?.cancel()
        let (ctrlPipe, statsToSave): (Pipe?, TrafficStats) = lock.withLock {
            let effUp = self.sessionUploadTotal >= self.sessionUploadBaseline
                ? self.sessionUploadTotal - self.sessionUploadBaseline
                : self.sessionUploadTotal
            let effDn = self.sessionDownloadTotal >= self.sessionDownloadBaseline
                ? self.sessionDownloadTotal - self.sessionDownloadBaseline
                : self.sessionDownloadTotal
            self.persistedUploadTotal &+= effUp
            self.persistedDownloadTotal &+= effDn
            self.sessionUploadTotal = 0
            self.sessionDownloadTotal = 0
            self.sessionUploadBaseline = 0
            self.sessionDownloadBaseline = 0
            self.lastFlushedUpload = self.persistedUploadTotal
            self.lastFlushedDownload = self.persistedDownloadTotal
            self.lastStatsFlushAt = Date()

            let pipe = self.helperControlPipe
            self.process = nil
            self.runningPrivileged = false
            self.helperControlPipe = nil
            self.startedAt = nil
            self.uploadSpeed = 0
            self.downloadSpeed = 0
            self.tunEnabled = false
            self.tunDevice = nil
            return (pipe, TrafficStats(upload_total: self.persistedUploadTotal, download_total: self.persistedDownloadTotal))
        }
        try? ctrlPipe?.fileHandleForWriting.close()
        SystemTools.saveTrafficStats(statsToSave)
    }

    var isProcessRunning: Bool {
        lock.withLock { process?.isRunning == true }
    }

    var currentListenAddr: String {
        lock.withLock { "\(allowLan ? "0.0.0.0" : "127.0.0.1"):\(activePort)" }
    }

    var currentProxyPort: Int? {
        lock.withLock { process?.isRunning == true ? activePort : nil }
    }

    // MARK: - Snapshot & Live State

    func fetchSnapshot() async -> CoreSnapshot {
        let running = isProcessRunning
        let (ctl, sec, baseAddr, baseMode, baseAllowLan, baseSysProxy, baseTun, baseTunDev,
             upSpd, dnSpd, upTot, dnTot, started, store, curLogs, ver, err, order) = lock.withLock {
            let effUp = sessionUploadTotal >= sessionUploadBaseline ? sessionUploadTotal - sessionUploadBaseline : sessionUploadTotal
            let effDn = sessionDownloadTotal >= sessionDownloadBaseline ? sessionDownloadTotal - sessionDownloadBaseline : sessionDownloadTotal
            return (
                ctlPort, secret,
                "\(allowLan ? "0.0.0.0" : "127.0.0.1"):\(activePort)",
                mode, allowLan, systemProxy, tunEnabled, tunDevice,
                uploadSpeed, downloadSpeed,
                persistedUploadTotal &+ effUp,
                persistedDownloadTotal &+ effDn,
                startedAt, profileStore, logs, coreVersion, lastError, groupOrder
            )
        }

        let uptime: UInt64 = (running && started != nil) ? UInt64(max(0, Date().timeIntervalSince(started!))) : 0

        var groups: [ProxyGroupView] = []
        var proxies: [ProxyNodeView] = []
        var connections: [ConnectionRecord] = []
        var rules: [RuleInfo] = []
        var activeConns: UInt64 = 0
        var totalUp = upTot
        var totalDn = dnTot
        var resolvedMode = baseMode
        var resolvedAllowLan = baseAllowLan
        var resolvedAddr = baseAddr
        var resolvedTun = baseTun
        var resolvedTunDev = baseTunDev

        if running && ctl > 0 {
            async let proxiesObj = try? apiGetJSON(path: "/proxies", ctlPort: ctl, secret: sec)
            async let connsObj = try? apiGetJSON(path: "/connections", ctlPort: ctl, secret: sec)
            async let rulesObj = try? apiGetJSON(path: "/rules", ctlPort: ctl, secret: sec)
            async let configsObj = try? apiGetJSON(path: "/configs", ctlPort: ctl, secret: sec)

            if let cfg = await configsObj {
                if let m = cfg["mode"] as? String {
                    resolvedMode = m.lowercased()
                }
                if let lan = cfg["allow-lan"] as? Bool {
                    resolvedAllowLan = lan
                }
                if let mp = cfg["mixed-port"] as? Int, mp > 0 {
                    resolvedAddr = "\(resolvedAllowLan ? "0.0.0.0" : "127.0.0.1"):\(mp)"
                    lock.withLock { self.activePort = mp }
                }
                if let tun = cfg["tun"] as? [String: Any] {
                    resolvedTun = tun["enable"] as? Bool ?? false
                    if resolvedTun {
                        let dev = tun["device"] as? String
                        resolvedTunDev = (dev?.isEmpty == false) ? dev : "utun"
                    } else {
                        resolvedTunDev = nil
                    }
                }
                lock.withLock {
                    self.mode = resolvedMode
                    self.allowLan = resolvedAllowLan
                    self.tunEnabled = resolvedTun
                    self.tunDevice = resolvedTunDev
                }
            }

            if let pRoot = await proxiesObj, let pDict = pRoot["proxies"] as? [String: [String: Any]] {
                let parsed = Self.parseMihomoProxies(pDict, groupOrder: order)
                groups = parsed.groups
                proxies = parsed.proxies
            }

            if let cRoot = await connsObj {
                let sessUp = (cRoot["uploadTotal"] as? NSNumber)?.uint64Value
                let sessDn = (cRoot["downloadTotal"] as? NSNumber)?.uint64Value
                var statsToFlush: TrafficStats? = nil
                lock.withLock {
                    if let su = sessUp {
                        if su < self.sessionUploadTotal {
                            // Mihomo session counter reset (e.g. hot reload): bank previous session delta
                            let prevEff = self.sessionUploadTotal >= self.sessionUploadBaseline
                                ? self.sessionUploadTotal - self.sessionUploadBaseline
                                : self.sessionUploadTotal
                            self.persistedUploadTotal &+= prevEff
                            self.sessionUploadBaseline = 0
                        }
                        self.sessionUploadTotal = su
                    }
                    if let sd = sessDn {
                        if sd < self.sessionDownloadTotal {
                            let prevEff = self.sessionDownloadTotal >= self.sessionDownloadBaseline
                                ? self.sessionDownloadTotal - self.sessionDownloadBaseline
                                : self.sessionDownloadTotal
                            self.persistedDownloadTotal &+= prevEff
                            self.sessionDownloadBaseline = 0
                        }
                        self.sessionDownloadTotal = sd
                    }
                    let effUp = self.sessionUploadTotal >= self.sessionUploadBaseline
                        ? self.sessionUploadTotal - self.sessionUploadBaseline
                        : self.sessionUploadTotal
                    let effDn = self.sessionDownloadTotal >= self.sessionDownloadBaseline
                        ? self.sessionDownloadTotal - self.sessionDownloadBaseline
                        : self.sessionDownloadTotal
                    totalUp = self.persistedUploadTotal &+ effUp
                    totalDn = self.persistedDownloadTotal &+ effDn

                    let now = Date()
                    if (totalUp != self.lastFlushedUpload || totalDn != self.lastFlushedDownload)
                        && now.timeIntervalSince(self.lastStatsFlushAt) >= 10.0 {
                        self.lastFlushedUpload = totalUp
                        self.lastFlushedDownload = totalDn
                        self.lastStatsFlushAt = now
                        statsToFlush = TrafficStats(upload_total: totalUp, download_total: totalDn)
                    }
                }
                if let statsToFlush {
                    SystemTools.saveTrafficStats(statsToFlush)
                }
                if let list = cRoot["connections"] as? [[String: Any]] {
                    activeConns = UInt64(list.count)
                    connections = list.prefix(50).map(Self.parseMihomoConnection)
                }
            }

            if let rRoot = await rulesObj, let list = rRoot["rules"] as? [[String: Any]] {
                rules = list.enumerated().map { idx, item in
                    let rType = item["type"] as? String ?? ""
                    let payload = item["payload"] as? String ?? ""
                    let target = item["proxy"] as? String ?? ""
                    return RuleInfo(
                        index: idx + 1,
                        rule_type: rType,
                        payload: payload,
                        target: target,
                        raw: payload.isEmpty ? "\(rType),\(target)" : "\(rType),\(payload),\(target)"
                    )
                }
            }
        }

        return CoreSnapshot(
            running: running,
            system_proxy: baseSysProxy,
            tun_enabled: resolvedTun,
            tun_device: resolvedTunDev,
            allow_lan: resolvedAllowLan,
            launch_at_login: SystemTools.isLaunchAtLoginEnabled,
            listen_addr: resolvedAddr,
            config_path: SystemTools.configYamlURL.path,
            mode: resolvedMode,
            uptime_secs: uptime,
            upload_total: totalUp,
            download_total: totalDn,
            upload_speed: running ? upSpd : 0,
            download_speed: running ? dnSpd : 0,
            active_connections: activeConns,
            active_profile_id: store.active_id,
            profiles: store.profiles,
            groups: groups,
            proxies: proxies,
            rules: rules,
            connections: connections,
            logs: curLogs,
            core_version: ver,
            last_error: err
        )
    }

    // MARK: - Live Controls

    func setMode(_ newMode: String) async throws {
        let lower = newMode.lowercased()
        guard ["rule", "global", "direct"].contains(lower) else {
            throw CoreError("Invalid mode: \(newMode)")
        }
        lock.withLock { self.mode = lower }
        if isProcessRunning {
            try await apiRequest(method: "PATCH", path: "/configs", body: ["mode": lower])
        }
        pushLog(level: "info", message: "Proxy mode switched to \(lower)")
    }

    func setSystemProxy(_ enable: Bool) async throws -> String {
        if enable {
            if !isProcessRunning {
                _ = try await start()
            }
            let port = lock.withLock { activePort }
            let svc = try SystemTools.setSystemProxy(enable: true, host: "127.0.0.1", port: port)
            lock.withLock { self.systemProxy = true }
            pushLog(level: "info", message: "System proxy enabled on '\(svc)' -> 127.0.0.1:\(port)")
            return svc
        } else {
            let svc = try SystemTools.setSystemProxy(enable: false, host: "127.0.0.1", port: 0)
            lock.withLock { self.systemProxy = false }
            pushLog(level: "info", message: "System proxy disabled on '\(svc)'")
            return svc
        }
    }

    func setTunMode(_ enable: Bool, authPrompt: String = "hiclash needs administrator privileges once to enable Enhanced Mode (TUN).") async throws {
        if enable {
            let alreadyPrivileged = lock.withLock { process?.isRunning == true && runningPrivileged }
            if alreadyPrivileged {
                let (yaml, port, lan, curMode) = lock.withLock {
                    (rawYaml, activePort, allowLan, mode)
                }
                let runtimeYaml = Self.buildRuntimeYaml(
                    from: yaml,
                    mixedPort: port,
                    allowLan: lan,
                    mode: curMode,
                    tunEnabled: true
                )
                try runtimeYaml.write(to: SystemTools.runtimeYamlURL, atomically: true, encoding: .utf8)
                try await apiRequest(
                    method: "PUT",
                    path: "/configs?force=true",
                    body: ["path": SystemTools.runtimeYamlURL.path]
                )
                lock.withLock {
                    self.tunEnabled = true
                    self.tunDevice = "utun"
                }
                var prefs = SystemTools.loadPrefs()
                prefs.tun_enabled = true
                SystemTools.savePrefs(prefs)
                pushLog(level: "info", message: "TUN mode enabled")
                return
            }

            let helperBin = try findHelperBinary()
            let mihomoBin = try findMihomoBinary()

            if !SystemTools.isTunHelperAuthorized(helperURL: helperBin, mihomoURL: mihomoBin) {
                try await Task.detached(priority: .userInitiated) {
                    try SystemTools.authorizeTunHelper(
                        helperURL: helperBin,
                        mihomoURL: mihomoBin,
                        prompt: authPrompt
                    )
                }.value
                pushLog(level: "info", message: "TUN helper authorized")
            }

            let wasRunning = isProcessRunning
            lock.withLock { self.tunEnabled = true }
            if wasRunning {
                stop(keepSystemProxy: true)
            }

            do {
                _ = try await start(privileged: true)
            } catch {
                lock.withLock {
                    self.tunEnabled = false
                    self.tunDevice = nil
                }
                var prefs = SystemTools.loadPrefs()
                prefs.tun_enabled = false
                SystemTools.savePrefs(prefs)
                if wasRunning {
                    _ = try? await start(privileged: false)
                }
                throw error
            }

            lock.withLock {
                self.tunEnabled = true
                self.tunDevice = "utun"
            }
            var prefs = SystemTools.loadPrefs()
            prefs.tun_enabled = true
            SystemTools.savePrefs(prefs)
            pushLog(level: "info", message: "TUN mode enabled (privileged core)")
        } else {
            var prefs = SystemTools.loadPrefs()
            prefs.tun_enabled = false
            SystemTools.savePrefs(prefs)

            if isProcessRunning {
                let (yaml, port, lan, curMode) = lock.withLock {
                    (rawYaml, activePort, allowLan, mode)
                }
                let runtimeYaml = Self.buildRuntimeYaml(
                    from: yaml,
                    mixedPort: port,
                    allowLan: lan,
                    mode: curMode,
                    tunEnabled: false
                )
                try? runtimeYaml.write(to: SystemTools.runtimeYamlURL, atomically: true, encoding: .utf8)
                try await apiRequest(method: "PATCH", path: "/configs", body: ["tun": ["enable": false]])
            }
            lock.withLock {
                self.tunEnabled = false
                self.tunDevice = nil
            }
            pushLog(level: "info", message: "TUN mode disabled")
        }
    }

    func setAllowLan(_ allow: Bool) async throws {
        lock.withLock { self.allowLan = allow }
        var prefs = SystemTools.loadPrefs()
        prefs.allow_lan = allow
        SystemTools.savePrefs(prefs)
        if isProcessRunning {
            try await apiRequest(method: "PATCH", path: "/configs", body: ["allow-lan": allow])
        }
        pushLog(level: "info", message: "Allow LAN set to \(allow)")
    }

    func setMixedPort(_ port: Int) async throws -> String {
        guard (1...65535).contains(port) else {
            throw CoreError("Port must be between 1 and 65535")
        }
        let (curPort, curLan, running, sysOn) = lock.withLock {
            (activePort, allowLan, process?.isRunning == true, systemProxy)
        }
        let host = curLan ? "0.0.0.0" : "127.0.0.1"

        if running && curPort != port {
            guard SystemTools.isPortAvailable(port, host: host) else {
                throw CoreError("Port \(port) is already in use")
            }
            try await apiRequest(method: "PATCH", path: "/configs", body: ["mixed-port": port])
        }

        let updatedYaml: String = lock.withLock {
            self.activePort = port
            self.rawYaml = Self.patchYamlMixedPort(self.rawYaml, port: port)
            return self.rawYaml
        }

        var prefs = SystemTools.loadPrefs()
        prefs.mixed_port = port
        SystemTools.savePrefs(prefs)
        try? updatedYaml.write(to: SystemTools.configYamlURL, atomically: true, encoding: .utf8)
        let activeId = lock.withLock { profileStore.active_id }
        try? Self.saveProfileYaml(id: activeId, yaml: updatedYaml)

        if sysOn {
            _ = try? SystemTools.setSystemProxy(enable: true, host: "127.0.0.1", port: port)
        }

        let addr = "\(host):\(port)"
        pushLog(level: "info", message: "Mixed port changed to \(port) (listen \(addr))")
        return addr
    }

    func setLaunchAtLogin(_ enable: Bool) throws -> Bool {
        let result = try SystemTools.setLaunchAtLogin(enable)
        pushLog(level: "info", message: result ? "Launch at login enabled" : "Launch at login disabled")
        return result
    }

    func selectProxy(group: String, proxy: String) async throws {
        guard isProcessRunning else { throw CoreError("Core is not running") }
        let encoded = Self.encodePathSegment(group)
        try await apiRequest(method: "PUT", path: "/proxies/\(encoded)", body: ["name": proxy])
        pushLog(level: "info", message: "Group '\(group)' -> '\(proxy)'")
    }

    func testNodeDelay(proxy: String) async throws -> UInt64 {
        guard isProcessRunning else { throw CoreError("Core is not running") }
        let encoded = Self.encodePathSegment(proxy)
        let path = "/proxies/\(encoded)/delay?timeout=5000&url=http%3A%2F%2Fwww.gstatic.com%2Fgenerate_204"
        let obj = try await apiGetJSON(path: path)
        if let delay = (obj["delay"] as? NSNumber)?.uint64Value, delay > 0 {
            return delay
        }
        let msg = obj["message"] as? String ?? "Timeout"
        throw CoreError(msg)
    }

    func testGroupDelays(group: String) async throws {
        guard isProcessRunning else { throw CoreError("Core is not running") }
        let encoded = Self.encodePathSegment(group)
        let path = "/group/\(encoded)/delay?timeout=5000&url=http%3A%2F%2Fwww.gstatic.com%2Fgenerate_204"
        _ = try await apiGetJSON(path: path)
    }

    func closeAllConnections() async {
        guard isProcessRunning else { return }
        _ = try? await apiRequest(method: "DELETE", path: "/connections", body: nil)
    }

    func clearLogs() {
        lock.withLock { self.logs.removeAll() }
    }

    func resetTrafficStats() {
        lock.withLock {
            self.persistedUploadTotal = 0
            self.persistedDownloadTotal = 0
            self.sessionUploadBaseline = self.sessionUploadTotal
            self.sessionDownloadBaseline = self.sessionDownloadTotal
            self.lastFlushedUpload = 0
            self.lastFlushedDownload = 0
            self.lastStatsFlushAt = Date()
        }
        SystemTools.saveTrafficStats(TrafficStats(upload_total: 0, download_total: 0))
        pushLog(level: "info", message: "Cumulative traffic stats reset")
    }

    // MARK: - Config & Profiles

    func getConfigYaml() -> String {
        lock.withLock { rawYaml }
    }

    func applyConfigYaml(_ yaml: String, preservePrefs: Bool = false) async throws {
        let prefs = SystemTools.loadPrefs()
        let effectivePort: Int = {
            if preservePrefs, let p = prefs.mixed_port, (1...65535).contains(p) {
                return p
            }
            return Self.extractYamlPort(from: yaml) ?? lock.withLock { activePort }
        }()
        let effectiveLan = preservePrefs ? (prefs.allow_lan ?? lock.withLock { allowLan }) : (Self.extractYamlAllowLan(from: yaml) ?? lock.withLock { allowLan })
        let effectiveMode = Self.extractYamlMode(from: yaml) ?? lock.withLock { mode }
        let effectiveTun = lock.withLock { tunEnabled }

        let runtimeYaml = Self.buildRuntimeYaml(
            from: yaml,
            mixedPort: effectivePort,
            allowLan: effectiveLan,
            mode: effectiveMode,
            tunEnabled: effectiveTun
        )

        // Validate YAML with `mihomo -t` before activating
        try await validateYamlWithMihomoAsync(runtimeYaml)

        SystemTools.ensureConfigDirs()
        let savedYaml = preservePrefs ? Self.patchYamlMixedPort(yaml, port: effectivePort) : yaml
        try savedYaml.write(to: SystemTools.configYamlURL, atomically: true, encoding: .utf8)
        try runtimeYaml.write(to: SystemTools.runtimeYamlURL, atomically: true, encoding: .utf8)

        let (nodes, rules) = Self.countNodesAndRules(savedYaml)
        lock.withLock {
            self.rawYaml = savedYaml
            self.activePort = effectivePort
            self.allowLan = effectiveLan
            self.mode = effectiveMode
            self.groupOrder = Self.extractGroupOrder(from: savedYaml)
            let activeId = self.profileStore.active_id
            try? Self.saveProfileYaml(id: activeId, yaml: savedYaml)
            if let idx = self.profileStore.profiles.firstIndex(where: { $0.id == activeId }) {
                self.profileStore.profiles[idx].node_count = nodes
                self.profileStore.profiles[idx].rule_count = rules
                self.profileStore.profiles[idx].updated_at = nowHM()
            }
            Self.saveStore(self.profileStore)
        }

        if !preservePrefs {
            var nextPrefs = prefs
            nextPrefs.mixed_port = effectivePort
            SystemTools.savePrefs(nextPrefs)
        }

        if isProcessRunning {
            try await apiRequest(
                method: "PUT",
                path: "/configs?force=true",
                body: ["path": SystemTools.runtimeYamlURL.path]
            )
            if lock.withLock({ systemProxy }) {
                _ = try? SystemTools.setSystemProxy(enable: true, host: "127.0.0.1", port: effectivePort)
            }
        }
        pushLog(level: "info", message: "Configuration applied (port \(effectivePort))")
    }

    func reloadFromDisk() async throws {
        let yaml = (try? String(contentsOf: SystemTools.configYamlURL, encoding: .utf8)) ?? getConfigYaml()
        try await applyConfigYaml(yaml, preservePrefs: false)
    }

    func resetDefaultConfig() async throws {
        try await applyConfigYaml(Self.defaultClashYaml, preservePrefs: true)
    }

    func addSubscription(name: String, url rawUrl: String) async throws -> ProfileMeta {
        // 1. Direct v2rayN share link(s) or raw Base64 node list -> append to Custom Nodes Pool
        if ShareLinkParser.looksLikeShareLinks(rawUrl) {
            return try await importDirectShareLinks(raw: rawUrl, customName: name)
        }

        let parsedInput = Self.parseSubscriptionInput(rawUrl: rawUrl, rawName: name)
        let fetched = try await fetchSubscription(parsedInput.url)
        let trimmedName = parsedInput.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = !trimmedName.isEmpty ? trimmedName : (fetched.suggestedName ?? "Subscription")

        // Validate BEFORE saving or modifying profileStore so invalid configs never leave ghost entries
        let prefs = SystemTools.loadPrefs()
        let effectivePort = prefs.mixed_port.flatMap { (1...65535).contains($0) ? $0 : nil }
            ?? Self.extractYamlPort(from: fetched.yaml)
            ?? lock.withLock { activePort }
        let effectiveLan = prefs.allow_lan ?? lock.withLock { allowLan }
        let effectiveMode = Self.extractYamlMode(from: fetched.yaml) ?? lock.withLock { mode }
        let effectiveTun = lock.withLock { tunEnabled }
        let previewRuntime = Self.buildRuntimeYaml(
            from: fetched.yaml,
            mixedPort: effectivePort,
            allowLan: effectiveLan,
            mode: effectiveMode,
            tunEnabled: effectiveTun
        )
        try await validateYamlWithMihomoAsync(previewRuntime)

        // Deduplicate: if a profile with the exact same URL already exists, update it in place
        let existingId = lock.withLock {
            self.profileStore.profiles.first(where: { $0.url == parsedInput.url })?.id
        }
        let targetId = existingId ?? "sub-\(Int64(Date().timeIntervalSince1970 * 1000))"

        let meta = ProfileMeta(
            id: targetId,
            name: finalName,
            url: parsedInput.url,
            updated_at: nowHM(),
            node_count: fetched.nodeCount,
            rule_count: fetched.ruleCount,
            upload_used: fetched.upload,
            download_used: fetched.download,
            total_quota: fetched.total,
            expire_ts: fetched.expire
        )

        try Self.saveProfileYaml(id: targetId, yaml: fetched.yaml)
        lock.withLock {
            if let idx = self.profileStore.profiles.firstIndex(where: { $0.id == targetId }) {
                var updated = meta
                if trimmedName.isEmpty {
                    // Preserve user's existing custom name on duplicate URL re-import
                    updated.name = self.profileStore.profiles[idx].name
                }
                self.profileStore.profiles[idx] = updated
            } else {
                self.profileStore.profiles.append(meta)
            }
            self.profileStore.active_id = targetId
            Self.saveStore(self.profileStore)
        }

        try await applyConfigYaml(fetched.yaml, preservePrefs: true)
        pushLog(
            level: "info",
            message: existingId != nil
                ? "Subscription '\(finalName)' updated (\(meta.node_count) nodes)"
                : "Subscription '\(finalName)' imported (\(meta.node_count) nodes)"
        )
        return meta
    }

    func updateProfile(id: String) async throws -> ProfileMeta {
        guard let url = lock.withLock({ profileStore.profiles.first(where: { $0.id == id })?.url }),
              !url.isEmpty else {
            throw CoreError("Local profile has no remote subscription URL")
        }

        let fetched = try await fetchSubscription(url)

        // Validate BEFORE overwriting existing working profile on disk
        let prefs = SystemTools.loadPrefs()
        let effectivePort = prefs.mixed_port.flatMap { (1...65535).contains($0) ? $0 : nil }
            ?? Self.extractYamlPort(from: fetched.yaml)
            ?? lock.withLock { activePort }
        let effectiveLan = prefs.allow_lan ?? lock.withLock { allowLan }
        let effectiveMode = Self.extractYamlMode(from: fetched.yaml) ?? lock.withLock { mode }
        let effectiveTun = lock.withLock { tunEnabled }
        let previewRuntime = Self.buildRuntimeYaml(
            from: fetched.yaml,
            mixedPort: effectivePort,
            allowLan: effectiveLan,
            mode: effectiveMode,
            tunEnabled: effectiveTun
        )
        try await validateYamlWithMihomoAsync(previewRuntime)

        try Self.saveProfileYaml(id: id, yaml: fetched.yaml)
        try? FileManager.default.removeItem(at: SystemTools.profileBackupURL(id: id))

        let (updated, isActive): (ProfileMeta, Bool) = try lock.withLock {
            guard let idx = self.profileStore.profiles.firstIndex(where: { $0.id == id }) else {
                throw CoreError("Profile '\(id)' not found")
            }
            self.profileStore.profiles[idx].updated_at = nowHM()
            self.profileStore.profiles[idx].node_count = fetched.nodeCount
            self.profileStore.profiles[idx].rule_count = fetched.ruleCount
            self.profileStore.profiles[idx].upload_used = fetched.upload
            self.profileStore.profiles[idx].download_used = fetched.download
            self.profileStore.profiles[idx].total_quota = fetched.total
            self.profileStore.profiles[idx].expire_ts = fetched.expire
            Self.saveStore(self.profileStore)
            return (self.profileStore.profiles[idx], self.profileStore.active_id == id)
        }

        if isActive {
            try await applyConfigYaml(fetched.yaml, preservePrefs: true)
        }
        pushLog(level: "info", message: "Subscription '\(updated.name)' updated")
        return updated
    }

    func updateAllProfiles() async throws {
        let remoteIds = lock.withLock {
            self.profileStore.profiles.filter { $0.url?.isEmpty == false }.map(\.id)
        }
        var firstError: Error? = nil
        for id in remoteIds {
            do {
                _ = try await updateProfile(id: id)
            } catch {
                if firstError == nil { firstError = error }
            }
        }
        if let firstError {
            throw firstError
        }
    }

    func renameProfile(id: String, newName: String) throws {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw CoreError("Profile name cannot be empty")
        }
        try lock.withLock {
            guard let idx = self.profileStore.profiles.firstIndex(where: { $0.id == id }) else {
                throw CoreError("Profile '\(id)' not found")
            }
            self.profileStore.profiles[idx].name = trimmed
            Self.saveStore(self.profileStore)
        }
        pushLog(level: "info", message: "Renamed profile '\(id)' -> '\(trimmed)'")
    }

    func selectProfile(id: String) async throws {
        let exists = lock.withLock { profileStore.profiles.contains(where: { $0.id == id }) }
        guard exists else { throw CoreError("Profile '\(id)' not found") }
        let yaml = try Self.loadProfileYaml(id: id)
        lock.withLock {
            self.profileStore.active_id = id
            Self.saveStore(self.profileStore)
        }
        try await applyConfigYaml(yaml, preservePrefs: true)
        pushLog(level: "info", message: "Switched active profile to '\(id)'")
    }

    func deleteProfile(id: String) async throws {
        guard id != "default" else { throw CoreError("Default profile cannot be deleted") }
        let nextId: String? = lock.withLock {
            self.profileStore.profiles.removeAll { $0.id == id }
            var switchTarget: String? = nil
            if self.profileStore.active_id == id {
                let fallback = self.profileStore.profiles.first?.id ?? "default"
                self.profileStore.active_id = fallback
                switchTarget = fallback
            }
            Self.saveStore(self.profileStore)
            return switchTarget
        }
        let file = SystemTools.profilesDir.appendingPathComponent("\(id).yaml")
        try? FileManager.default.removeItem(at: file)
        try? FileManager.default.removeItem(at: SystemTools.profileBackupURL(id: id))
        if id == "custom-nodes" {
            SystemTools.saveCustomNodes([])
        }
        if let nextId {
            try? await selectProfile(id: nextId)
        }
        pushLog(level: "info", message: "Deleted profile '\(id)'")
    }

    // MARK: - Direct Share Links (v2rayN Node Pool) & CDN Preferred Domain/IP Optimizer

    static let customNodesProfileId = "custom-nodes"

    func importDirectShareLinks(raw: String, customName: String = "") async throws -> ProfileMeta {
        var parsed = ShareLinkParser.parseMany(raw)
        guard !parsed.isEmpty else {
            throw CoreError("Unsupported or invalid share link format")
        }
        let trimmedName = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty && parsed.count == 1 {
            parsed[0].name = trimmedName
        }

        var merged = SystemTools.loadCustomNodes()
        merged.append(contentsOf: parsed)
        merged = ShareLinkParser.deduplicateNames(merged)

        let yaml = ShareLinkParser.synthesizeMihomoYaml(nodes: merged)
        let prefs = SystemTools.loadPrefs()
        let effectivePort = prefs.mixed_port.flatMap { (1...65535).contains($0) ? $0 : nil }
            ?? lock.withLock { activePort }
        let effectiveLan = prefs.allow_lan ?? lock.withLock { allowLan }
        let effectiveMode = lock.withLock { mode }
        let effectiveTun = lock.withLock { tunEnabled }
        let previewRuntime = Self.buildRuntimeYaml(
            from: yaml,
            mixedPort: effectivePort,
            allowLan: effectiveLan,
            mode: effectiveMode,
            tunEnabled: effectiveTun
        )
        try await validateYamlWithMihomoAsync(previewRuntime)

        SystemTools.saveCustomNodes(merged)
        try? FileManager.default.removeItem(at: SystemTools.profileBackupURL(id: Self.customNodesProfileId))
        try Self.saveProfileYaml(id: Self.customNodesProfileId, yaml: yaml)

        let (nodeCount, ruleCount) = Self.countNodesAndRules(yaml)
        let meta = ProfileMeta(
            id: Self.customNodesProfileId,
            name: "Custom Nodes",
            url: nil,
            updated_at: nowHM(),
            node_count: nodeCount,
            rule_count: ruleCount,
            upload_used: nil,
            download_used: nil,
            total_quota: nil,
            expire_ts: nil
        )

        lock.withLock {
            if let idx = self.profileStore.profiles.firstIndex(where: { $0.id == Self.customNodesProfileId }) {
                var updated = meta
                updated.name = self.profileStore.profiles[idx].name
                self.profileStore.profiles[idx] = updated
            } else {
                self.profileStore.profiles.append(meta)
            }
            self.profileStore.active_id = Self.customNodesProfileId
            Self.saveStore(self.profileStore)
        }

        try await applyConfigYaml(yaml, preservePrefs: true)
        pushLog(level: "info", message: "Imported \(parsed.count) share link node(s) into Custom Nodes (total \(merged.count))")
        return meta
    }

    func getCustomNodes() -> [ParsedProxyNode] {
        SystemTools.loadCustomNodes()
    }

    func deleteCustomNode(id nodeId: String) async throws {
        var nodes = SystemTools.loadCustomNodes()
        nodes.removeAll { $0.id == nodeId }
        SystemTools.saveCustomNodes(nodes)

        let yaml = ShareLinkParser.synthesizeMihomoYaml(nodes: nodes)
        try? FileManager.default.removeItem(at: SystemTools.profileBackupURL(id: Self.customNodesProfileId))
        try Self.saveProfileYaml(id: Self.customNodesProfileId, yaml: yaml)

        let (nodeCount, ruleCount) = Self.countNodesAndRules(yaml)
        let isActive = lock.withLock { () -> Bool in
            if let idx = self.profileStore.profiles.firstIndex(where: { $0.id == Self.customNodesProfileId }) {
                self.profileStore.profiles[idx].node_count = nodeCount
                self.profileStore.profiles[idx].rule_count = ruleCount
                self.profileStore.profiles[idx].updated_at = nowHM()
                Self.saveStore(self.profileStore)
            }
            return self.profileStore.active_id == Self.customNodesProfileId
        }
        if isActive {
            try await applyConfigYaml(yaml, preservePrefs: true)
        }
        pushLog(level: "info", message: "Removed custom node (remaining \(nodes.count))")
    }

    func getCdnOptimizeState() -> CdnOptimizeState {
        let (activeId, currentYaml) = lock.withLock { (profileStore.active_id, rawYaml) }
        let backupURL = SystemTools.profileBackupURL(id: activeId)
        let hasBackup = FileManager.default.fileExists(atPath: backupURL.path)
        let sourceYaml = (hasBackup ? (try? String(contentsOf: backupURL, encoding: .utf8)) : nil) ?? currentYaml
        let nodes = CdnOptimizer.scanYamlCdnNodes(sourceYaml)
        return CdnOptimizeState(
            eligibleNodes: nodes,
            hasBackup: hasBackup,
            appliedHost: nil,
            expandedCount: 0
        )
    }

    func applyCdnPreferredHost(_ host: String, targetNodeName: String? = nil) async throws -> Int {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty else {
            throw CoreError("Preferred domain or IP cannot be empty")
        }

        let (activeId, currentYaml) = lock.withLock { (profileStore.active_id, rawYaml) }
        let backupURL = SystemTools.profileBackupURL(id: activeId)
        let baseYaml: String
        if let existing = try? String(contentsOf: backupURL, encoding: .utf8), !existing.isEmpty {
            baseYaml = existing
        } else {
            baseYaml = currentYaml
            SystemTools.ensureConfigDirs()
            try baseYaml.write(to: backupURL, atomically: true, encoding: .utf8)
        }

        let (rewritten, count) = CdnOptimizer.applyPreferredServerToYaml(
            baseYaml,
            preferredHost: trimmedHost,
            targetNodeName: targetNodeName
        )
        guard count > 0 else {
            throw CoreError("No CDN-eligible nodes (TLS + WS/gRPC/H2) found in active profile")
        }

        try await applyConfigYaml(rewritten, preservePrefs: true)

        if activeId == Self.customNodesProfileId {
            let updatedNodes = SystemTools.loadCustomNodes().map { node -> ParsedProxyNode in
                guard node.isCdnEligible && (targetNodeName == nil || node.name == targetNodeName) else {
                    return node
                }
                return node.applyingPreferredServer(trimmedHost)
            }
            SystemTools.saveCustomNodes(updatedNodes)
        }

        pushLog(level: "info", message: "Applied CDN preferred host '\(trimmedHost)' to \(count) node(s)")
        return count
    }

    func expandCdnPreferredNodes(hosts: [String], targetNodeName: String? = nil) async throws -> Int {
        let cleanHosts = hosts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !cleanHosts.isEmpty else {
            throw CoreError("At least one preferred domain or IP is required")
        }

        let (activeId, currentYaml) = lock.withLock { (profileStore.active_id, rawYaml) }
        let backupURL = SystemTools.profileBackupURL(id: activeId)
        let baseYaml: String
        if let existing = try? String(contentsOf: backupURL, encoding: .utf8), !existing.isEmpty {
            baseYaml = existing
        } else {
            baseYaml = currentYaml
            SystemTools.ensureConfigDirs()
            try baseYaml.write(to: backupURL, atomically: true, encoding: .utf8)
        }

        let (expanded, created) = CdnOptimizer.expandCdnNodeInYaml(
            baseYaml,
            targetNodeName: targetNodeName,
            preferredHosts: cleanHosts,
            groupName: CdnOptimizer.preferredGroupName
        )
        guard created > 0 else {
            throw CoreError("No CDN-eligible nodes (TLS + WS/gRPC/H2) found in active profile")
        }

        try await applyConfigYaml(expanded, preservePrefs: true)

        // Kick off real end-to-end proxy delay test on the new CDN-Auto url-test group after reload settles
        if isProcessRunning {
            Task.detached { [weak self] in
                try? await Task.sleep(nanoseconds: 350_000_000)
                try? await self?.testGroupDelays(group: CdnOptimizer.preferredGroupName)
            }
        }
        pushLog(level: "info", message: "Expanded \(created) CDN preferred node(s) into \(CdnOptimizer.preferredGroupName)")
        return created
    }

    func restoreCdnOriginalYaml() async throws {
        let activeId = lock.withLock { profileStore.active_id }
        let backupURL = SystemTools.profileBackupURL(id: activeId)
        guard let original = try? String(contentsOf: backupURL, encoding: .utf8), !original.isEmpty else {
            throw CoreError("No original backup found to restore")
        }

        try await applyConfigYaml(original, preservePrefs: true)
        try? FileManager.default.removeItem(at: backupURL)

        if activeId == Self.customNodesProfileId {
            let restored = SystemTools.loadCustomNodes().map { $0.restoringOriginalServer() }
            SystemTools.saveCustomNodes(restored)
        }
        pushLog(level: "info", message: "Restored original node server addresses")
    }

    // MARK: - Subscription Fetcher (Native Apple URLSession TLS)

    private struct FetchedSub {
        let yaml: String
        let suggestedName: String?
        let upload: UInt64?
        let download: UInt64?
        let total: UInt64?
        let expire: UInt64?
        let nodeCount: Int
        let ruleCount: Int
    }

    private func fetchSubscription(_ rawUrl: String) async throws -> FetchedSub {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            throw CoreError("Subscription URL must start with http:// or https://")
        }

        var req = URLRequest(url: url)
        req.setValue("ClashMeta/1.19.35 ClashX/1.118.0", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await subSession.data(for: req)
        } catch {
            // If direct fetch fails and Mihomo is running, retry through our own local proxy
            if let port = currentProxyPort {
                let cfg = URLSessionConfiguration.ephemeral
                cfg.timeoutIntervalForRequest = 20
                cfg.timeoutIntervalForResource = 30
                cfg.connectionProxyDictionary = [
                    "HTTPEnable": 1,
                    "HTTPProxy": "127.0.0.1",
                    "HTTPPort": port,
                    "HTTPSEnable": 1,
                    "HTTPSProxy": "127.0.0.1",
                    "HTTPSPort": port,
                ]
                let proxied = URLSession(configuration: cfg)
                defer { proxied.finishTasksAndInvalidate() }
                (data, response) = try await proxied.data(for: req)
            } else {
                throw error
            }
        }
        guard let http = response as? HTTPURLResponse else {
            throw CoreError("Invalid HTTP response")
        }
        guard (200...299).contains(http.statusCode) else {
            throw CoreError("Subscription HTTP \(http.statusCode)")
        }
        guard let body = String(data: data, encoding: .utf8), !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CoreError("Empty subscription body")
        }

        let userInfoHeader = http.value(forHTTPHeaderField: "subscription-userinfo") ?? ""
        let quota = Self.parseSubscriptionUserInfo(userInfoHeader)
        let cdHeader = http.value(forHTTPHeaderField: "content-disposition") ?? ""
        let suggested = Self.parseContentDispositionName(cdHeader) ?? url.host

        let yaml = Self.normalizeSubscriptionBody(body)
        let (nodes, rules) = Self.countNodesAndRules(yaml)
        return FetchedSub(
            yaml: yaml,
            suggestedName: suggested,
            upload: quota.upload,
            download: quota.download,
            total: quota.total,
            expire: quota.expire,
            nodeCount: nodes,
            ruleCount: rules
        )
    }

    private func validateYamlWithMihomoAsync(_ yaml: String) async throws {
        try await Task.detached(priority: .userInitiated) {
            try self.validateYamlWithMihomo(yaml)
        }.value
    }

    private func validateYamlWithMihomo(_ yaml: String) throws {
        SystemTools.ensureBundledGeodata()
        let bin = try findMihomoBinary()
        let tmp = SystemTools.configDir.appendingPathComponent(".validate-\(UUID().uuidString).yaml")
        try yaml.write(to: tmp, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: tmp) }

        var extraEnv: [String: String] = [:]
        if let port = currentProxyPort {
            let proxyURL = "http://127.0.0.1:\(port)"
            extraEnv["HTTP_PROXY"] = proxyURL
            extraEnv["HTTPS_PROXY"] = proxyURL
            extraEnv["ALL_PROXY"] = proxyURL
            extraEnv["http_proxy"] = proxyURL
            extraEnv["https_proxy"] = proxyURL
            extraEnv["all_proxy"] = proxyURL
        }

        do {
            _ = try SystemTools.runCommand(
                bin.path,
                ["-t", "-d", SystemTools.configDir.path, "-f", tmp.path],
                extraEnv: extraEnv.isEmpty ? nil : extraEnv
            )
        } catch {
            throw CoreError(Self.formatMihomoValidationError(error.localizedDescription))
        }
    }

    /// Extracts the actual `ERRO[...]` reason from Mihomo's `-t` log output, stripping `INFO[...]` preamble & timestamps.
    private static func formatMihomoValidationError(_ raw: String) -> String {
        let lines = raw.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if let erroLine = lines.first(where: { $0.hasPrefix("ERRO[") || $0.hasPrefix("FATA[") }) {
            if let bracketEnd = erroLine.firstIndex(of: "]") {
                let msg = erroLine[erroLine.index(after: bracketEnd)...].trimmingCharacters(in: .whitespaces)
                if !msg.isEmpty { return msg }
            }
            return erroLine
        }

        let meaningful = lines.filter {
            !$0.hasPrefix("INFO[") && !$0.hasPrefix("configuration file ")
        }
        return meaningful.last ?? raw
    }

    // MARK: - Mihomo Streaming & HTTP Helpers

    private func startStreamingTasks(ctlPort: Int, secret: String) {
        trafficTask?.cancel()
        logsTask?.cancel()

        trafficTask = Task.detached { [weak self] in
            guard let self, let url = URL(string: "http://127.0.0.1:\(ctlPort)/traffic") else { return }
            while !Task.isCancelled && self.isProcessRunning {
                var req = URLRequest(url: url)
                req.timeoutInterval = 60 * 60 * 24 * 365
                req.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
                do {
                    let (bytes, _) = try await self.streamSession.bytes(for: req)
                    for try await line in bytes.lines {
                        if Task.isCancelled { break }
                        if let data = line.data(using: .utf8),
                           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                            let up = (obj["up"] as? NSNumber)?.uint64Value ?? 0
                            let dn = (obj["down"] as? NSNumber)?.uint64Value ?? 0
                            self.lock.withLock {
                                self.uploadSpeed = up
                                self.downloadSpeed = dn
                            }
                        }
                    }
                } catch {
                    // Reconnect cleanly after sleep/wake or transient EOF
                }
                if !Task.isCancelled && self.isProcessRunning {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                }
            }
        }

        logsTask = Task.detached { [weak self] in
            guard let self, let url = URL(string: "http://127.0.0.1:\(ctlPort)/logs?level=info") else { return }
            while !Task.isCancelled && self.isProcessRunning {
                var req = URLRequest(url: url)
                req.timeoutInterval = 60 * 60 * 24 * 365
                req.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
                do {
                    let (bytes, _) = try await self.streamSession.bytes(for: req)
                    for try await line in bytes.lines {
                        if Task.isCancelled { break }
                        if let data = line.data(using: .utf8),
                           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                           let payload = obj["payload"] as? String {
                            let lvl = obj["type"] as? String ?? "info"
                            self.pushLog(level: lvl, message: payload)
                        }
                    }
                } catch {
                    // Reconnect cleanly after sleep/wake or transient EOF
                }
                if !Task.isCancelled && self.isProcessRunning {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                }
            }
        }
    }

    private func fetchVersion(ctlPort: Int, secret: String) async throws -> String {
        let obj = try await apiGetJSON(path: "/version", ctlPort: ctlPort, secret: secret)
        return obj["version"] as? String ?? "Mihomo"
    }

    private func apiGetJSON(path: String, ctlPort: Int? = nil, secret: String? = nil) async throws -> [String: Any] {
        let (p, s) = lock.withLock { (ctlPort ?? self.ctlPort, secret ?? self.secret) }
        guard p > 0, let url = URL(string: "http://127.0.0.1:\(p)\(path)") else {
            throw CoreError("Core controller unavailable")
        }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(s)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw CoreError("Invalid controller response") }
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        if !(200...299).contains(http.statusCode) {
            let msg = json["message"] as? String ?? "HTTP \(http.statusCode)"
            throw CoreError(msg)
        }
        return json
    }

    @discardableResult
    private func apiRequest(method: String, path: String, body: [String: Any]?) async throws -> [String: Any] {
        let (p, s) = lock.withLock { (self.ctlPort, self.secret) }
        guard p > 0, let url = URL(string: "http://127.0.0.1:\(p)\(path)") else {
            throw CoreError("Core controller unavailable")
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("Bearer \(s)", forHTTPHeaderField: "Authorization")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw CoreError("Invalid controller response") }
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        if !(200...299).contains(http.statusCode) {
            let msg = json["message"] as? String ?? "HTTP \(http.statusCode)"
            throw CoreError(msg)
        }
        return json
    }

    private func pushLog(level: String, message: String) {
        lock.withLock {
            let id = self.nextLogId
            self.nextLogId += 1
            self.logs.insert(LogEntry(id: id, time: nowHMS(), level: level, message: message), at: 0)
            if self.logs.count > 200 {
                self.logs.removeLast(self.logs.count - 200)
            }
        }
    }

    // MARK: - Mihomo JSON Parsers

    private static let groupTypes: Set<String> = [
        "Selector", "URLTest", "Fallback", "LoadBalance", "Relay"
    ]

    private static func parseMihomoProxies(
        _ dict: [String: [String: Any]],
        groupOrder: [String]
    ) -> (groups: [ProxyGroupView], proxies: [ProxyNodeView]) {
        var groupMap: [String: ProxyGroupView] = [:]
        var nodes: [ProxyNodeView] = []

        for (name, item) in dict {
            let typeStr = item["type"] as? String ?? "Unknown"
            if let all = item["all"] as? [String], groupTypes.contains(typeStr) {
                if name == "GLOBAL" { continue }
                let now = item["now"] as? String ?? all.first ?? ""
                let normalizedType: String = {
                    switch typeStr {
                    case "Selector": return "select"
                    case "URLTest": return "url-test"
                    case "Fallback": return "fallback"
                    case "LoadBalance": return "load-balance"
                    default: return typeStr.lowercased()
                    }
                }()
                groupMap[name] = ProxyGroupView(
                    name: name,
                    group_type: normalizedType,
                    now: now,
                    all: all,
                    url: "http://www.gstatic.com/generate_204"
                )
            } else {
                var delayMs: UInt64? = nil
                var delayErr: String? = nil
                if let hist = item["history"] as? [[String: Any]], let last = hist.last {
                    let d = (last["delay"] as? NSNumber)?.uint64Value ?? 0
                    if d > 0 {
                        delayMs = d
                    } else {
                        delayErr = "timeout"
                    }
                }
                let alive = item["alive"] as? Bool ?? true
                if !alive && delayMs == nil && delayErr == nil {
                    delayErr = "unreachable"
                }
                nodes.append(ProxyNodeView(
                    name: name,
                    kind: typeStr.uppercased(),
                    endpoint: (item["udp"] as? Bool == true) ? "UDP" : "TCP",
                    supported: true,
                    delay_ms: delayMs,
                    delay_error: delayErr
                ))
            }
        }

        // Preserve YAML declaration order for groups, then any remaining alphabetically
        var orderedGroups: [ProxyGroupView] = []
        var seen = Set<String>()
        for name in groupOrder {
            if let g = groupMap[name] {
                orderedGroups.append(g)
                seen.insert(name)
            }
        }
        for name in groupMap.keys.sorted() where !seen.contains(name) {
            if let g = groupMap[name] {
                orderedGroups.append(g)
            }
        }
        return (orderedGroups, nodes)
    }

    private static func parseMihomoConnection(_ item: [String: Any]) -> ConnectionRecord {
        let id = item["id"] as? String ?? UUID().uuidString
        let meta = item["metadata"] as? [String: Any] ?? [:]
        let host = (meta["host"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? (meta["destinationIP"] as? String ?? "?")
        let port = meta["destinationPort"] as? String ?? ""
        let target = port.isEmpty ? host : "\(host):\(port)"
        let inbound = meta["type"] as? String ?? (meta["network"] as? String ?? "TCP")
        let rule = item["rule"] as? String ?? "MATCH"
        let chains = (item["chains"] as? [String])?.reversed().map { $0 } ?? []
        let upload = (item["upload"] as? NSNumber)?.uint64Value ?? 0
        let download = (item["download"] as? NSNumber)?.uint64Value ?? 0
        let start = item["start"] as? String ?? ""
        return ConnectionRecord(
            id: id,
            inbound: inbound,
            target: target,
            rule: rule,
            chain: chains,
            upload: upload,
            download: download,
            active: true,
            started_at: start
        )
    }

    // MARK: - YAML & Profile Helpers

    private static func encodePathSegment(_ value: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?&=#+%")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private static func buildRuntimeYaml(
        from yaml: String,
        mixedPort: Int,
        allowLan: Bool,
        mode: String,
        tunEnabled: Bool
    ) -> String {
        // Strip top-level keys we manage explicitly so there are never duplicate keys or port collisions
        let managedTopKeys = [
            "port:", "socks-port:", "redir-port:", "tproxy-port:", "mixed-port:",
            "allow-lan:", "bind-address:", "mode:", "external-controller:", "secret:"
        ]
        var body = stripTopLevelSection(yaml, key: "tun:")
        let needInjectDns = tunEnabled && !hasEnabledDnsSection(body)
        if needInjectDns {
            body = stripTopLevelSection(body, key: "dns:")
        }

        var kept: [String] = []
        for line in body.components(separatedBy: .newlines) {
            if managedTopKeys.contains(where: { line.hasPrefix($0) }) {
                continue
            }
            kept.append(line)
        }

        var header = """
        mixed-port: \(mixedPort)
        allow-lan: \(allowLan ? "true" : "false")
        mode: \(mode)
        """

        if tunEnabled {
            header += """

            tun:
              enable: true
              stack: mixed
              auto-route: true
              auto-detect-interface: true
              dns-hijack:
                - any:53
                - tcp://any:53
            """
            if needInjectDns {
                header += """

                dns:
                  enable: true
                  ipv6: false
                  enhanced-mode: fake-ip
                  fake-ip-range: 198.18.0.1/16
                  fake-ip-filter:
                    - "*.lan"
                    - "*.local"
                    - "localhost.ptlogin2.qq.com"
                    - "+.stun.*.*"
                    - "time.*.com"
                    - "ntp.*.com"
                  default-nameserver:
                    - 223.5.5.5
                    - 119.29.29.29
                    - 1.1.1.1
                  nameserver:
                    - https://doh.pub/dns-query
                    - https://dns.alidns.com/dns-query
                    - https://1.1.1.1/dns-query
                """
            }
        } else {
            header += """

            tun:
              enable: false
            """
        }

        return header + "\n" + kept.joined(separator: "\n") + "\n"
    }

    private static func stripTopLevelSection(_ yaml: String, key: String) -> String {
        var result: [String] = []
        var skipping = false
        for line in yaml.components(separatedBy: .newlines) {
            if skipping {
                let isChildOrBlank = line.isEmpty || line.hasPrefix(" ") || line.hasPrefix("\t") || line.hasPrefix("#")
                if isChildOrBlank {
                    continue
                }
                skipping = false
            }
            if line.hasPrefix(key) {
                skipping = true
                continue
            }
            result.append(line)
        }
        return result.joined(separator: "\n")
    }

    private static func hasEnabledDnsSection(_ yaml: String) -> Bool {
        var inDns = false
        for line in yaml.components(separatedBy: .newlines) {
            if !inDns {
                if line.hasPrefix("dns:") {
                    inDns = true
                }
                continue
            }
            if !line.isEmpty && !line.hasPrefix(" ") && !line.hasPrefix("\t") && !line.hasPrefix("#") {
                break
            }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("enable:") {
                let val = trimmed.dropFirst("enable:".count)
                    .split(separator: "#", maxSplits: 1).first?
                    .trimmingCharacters(in: .whitespaces)
                    .lowercased()
                if val == "true" { return true }
            }
        }
        return false
    }

    private static func patchYamlMixedPort(_ yaml: String, port: Int) -> String {
        var found = false
        var lines: [String] = []
        for line in yaml.components(separatedBy: .newlines) {
            if !found && line.hasPrefix("mixed-port:") {
                lines.append("mixed-port: \(port)")
                found = true
            } else {
                lines.append(line)
            }
        }
        if !found {
            lines.insert("mixed-port: \(port)", at: 0)
        }
        return lines.joined(separator: "\n")
    }

    private static func extractYamlPort(from yaml: String) -> Int? {
        for key in ["mixed-port:", "port:", "socks-port:"] {
            for line in yaml.components(separatedBy: .newlines) where line.hasPrefix(key) {
                let raw = line.dropFirst(key.count).trimmingCharacters(in: .whitespaces)
                if let p = Int(raw), (1...65535).contains(p) {
                    return p
                }
            }
        }
        return nil
    }

    private static func extractYamlAllowLan(from yaml: String) -> Bool? {
        for line in yaml.components(separatedBy: .newlines) where line.hasPrefix("allow-lan:") {
            let raw = line.dropFirst("allow-lan:".count).trimmingCharacters(in: .whitespaces).lowercased()
            if raw == "true" { return true }
            if raw == "false" { return false }
        }
        return nil
    }

    private static func extractYamlMode(from yaml: String) -> String? {
        for line in yaml.components(separatedBy: .newlines) where line.hasPrefix("mode:") {
            let raw = line.dropFirst("mode:".count).trimmingCharacters(in: .whitespaces).lowercased()
            if ["rule", "global", "direct"].contains(raw) { return raw }
        }
        return nil
    }

    private static func extractGroupOrder(from yaml: String) -> [String] {
        var inGroups = false
        var names: [String] = []
        for line in yaml.components(separatedBy: .newlines) {
            if line.hasPrefix("proxy-groups:") {
                inGroups = true
                continue
            }
            if inGroups {
                if !line.isEmpty && !line.hasPrefix(" ") && !line.hasPrefix("\t") && !line.hasPrefix("#") && !line.hasPrefix("-") {
                    break
                }
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if let range = trimmed.range(of: "name:") {
                    var val = String(trimmed[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                    if let comma = val.firstIndex(of: ",") {
                        val = String(val[..<comma])
                    }
                    val = val.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
                    if !val.isEmpty {
                        names.append(val)
                    }
                }
            }
        }
        return names
    }

    /// Supports plain `http(s)://...` URLs as well as `clash://install-config?url=...&name=...` deep links.
    static func parseSubscriptionInput(rawUrl: String, rawName: String) -> (url: String, name: String) {
        let trimmedUrl = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmedUrl.lowercased()
        if (lower.hasPrefix("clash://") || lower.hasPrefix("clashmeta://")),
           let comps = URLComponents(string: trimmedUrl),
           let items = comps.queryItems,
           let extractedUrl = items.first(where: { $0.name.lowercased() == "url" })?.value?.trimmingCharacters(in: .whitespacesAndNewlines),
           !extractedUrl.isEmpty {
            let extractedName = items.first(where: { $0.name.lowercased() == "name" })?.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return (extractedUrl, trimmedName.isEmpty ? extractedName : trimmedName)
        }
        return (trimmedUrl, trimmedName)
    }

    private static func countNodesAndRules(_ yaml: String) -> (Int, Int) {
        var section = ""
        var proxyBaseIndent: Int? = nil
        var ruleBaseIndent: Int? = nil
        var nodes = 0
        var rules = 0
        for line in yaml.components(separatedBy: .newlines) {
            if line.hasPrefix("proxies:") { section = "proxies"; proxyBaseIndent = nil; continue }
            if line.hasPrefix("rules:") { section = "rules"; ruleBaseIndent = nil; continue }
            if !line.isEmpty && !line.hasPrefix(" ") && !line.hasPrefix("\t") && !line.hasPrefix("#") && !line.hasPrefix("-") {
                section = ""
                continue
            }
            let indent = line.prefix(while: { $0 == " " || $0 == "\t" }).count
            let trimmed = line.dropFirst(indent)
            if trimmed.hasPrefix("- ") {
                if section == "proxies" {
                    if proxyBaseIndent == nil { proxyBaseIndent = indent }
                    if indent == proxyBaseIndent { nodes += 1 }
                } else if section == "rules" {
                    if ruleBaseIndent == nil { ruleBaseIndent = indent }
                    if indent == ruleBaseIndent { rules += 1 }
                }
            }
        }
        return (nodes, rules)
    }

    private static func parseSubscriptionUserInfo(_ header: String) -> (upload: UInt64?, download: UInt64?, total: UInt64?, expire: UInt64?) {
        var up: UInt64?, dn: UInt64?, tot: UInt64?, exp: UInt64?
        for part in header.split(separator: ";") {
            let kv = part.split(separator: "=", maxSplits: 1)
            guard kv.count == 2 else { continue }
            let k = kv[0].trimmingCharacters(in: .whitespaces).lowercased()
            let v = UInt64(kv[1].trimmingCharacters(in: .whitespaces))
            switch k {
            case "upload": up = v
            case "download": dn = v
            case "total": tot = v
            case "expire": exp = v
            default: break
            }
        }
        return (up, dn, tot, exp)
    }

    private static func parseContentDispositionName(_ header: String) -> String? {
        for part in header.split(separator: ";") {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            if trimmed.lowercased().hasPrefix("filename*=") {
                let raw = String(trimmed.dropFirst("filename*=".count))
                let encoded = raw.components(separatedBy: "''").last ?? raw
                let decoded = encoded.removingPercentEncoding ?? encoded
                return decoded.replacingOccurrences(of: ".yaml", with: "")
                    .replacingOccurrences(of: ".yml", with: "")
            }
            if trimmed.lowercased().hasPrefix("filename=") {
                let raw = String(trimmed.dropFirst("filename=".count))
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
                return raw.replacingOccurrences(of: ".yaml", with: "")
                    .replacingOccurrences(of: ".yml", with: "")
            }
        }
        return nil
    }

    private static func normalizeSubscriptionBody(_ body: String) -> String {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("proxies:") || trimmed.contains("proxy-groups:") {
            return body
        }
        // Try Base64 decoding (may contain Clash YAML or v2rayN share-link list)
        if let decoded = ShareLinkParser.decodeBase64Flexible(trimmed) {
            if decoded.contains("proxies:") || decoded.contains("proxy-groups:") {
                return decoded
            }
            let parsedFromB64 = ShareLinkParser.parseMany(decoded)
            if !parsedFromB64.isEmpty {
                return ShareLinkParser.synthesizeMihomoYaml(nodes: parsedFromB64)
            }
        }
        // Try plain-text share links (vless://, vmess://, trojan://, ss://, hy2://, tuic://)
        let parsedDirect = ShareLinkParser.parseMany(trimmed)
        if !parsedDirect.isEmpty {
            return ShareLinkParser.synthesizeMihomoYaml(nodes: parsedDirect)
        }
        return body
    }

    private static func loadStoreOrDefault(fallbackYaml: String) -> (ProfileStore, String) {
        if let data = try? Data(contentsOf: SystemTools.profilesIndexURL),
           let store = try? JSONDecoder().decode(ProfileStore.self, from: data),
           !store.profiles.isEmpty {
            if let yaml = try? loadProfileYaml(id: store.active_id) {
                return (store, yaml)
            }
            return (store, fallbackYaml)
        }
        let (nodes, rules) = countNodesAndRules(fallbackYaml)
        let def = ProfileMeta(
            id: "default",
            name: "Default",
            url: nil,
            updated_at: nowHM(),
            node_count: nodes,
            rule_count: rules,
            upload_used: nil,
            download_used: nil,
            total_quota: nil,
            expire_ts: nil
        )
        return (ProfileStore(active_id: "default", profiles: [def]), fallbackYaml)
    }

    private static func saveStore(_ store: ProfileStore) {
        SystemTools.ensureConfigDirs()
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted]
        if let data = try? enc.encode(store) {
            try? data.write(to: SystemTools.profilesIndexURL, options: .atomic)
        }
    }

    private static func saveProfileYaml(id: String, yaml: String) throws {
        SystemTools.ensureConfigDirs()
        let file = SystemTools.profilesDir.appendingPathComponent("\(id).yaml")
        try yaml.write(to: file, atomically: true, encoding: .utf8)
    }

    private static func loadProfileYaml(id: String) throws -> String {
        let file = SystemTools.profilesDir.appendingPathComponent("\(id).yaml")
        if let text = try? String(contentsOf: file, encoding: .utf8) {
            return text
        }
        if id == "default" {
            return defaultClashYaml
        }
        throw CoreError("Profile YAML '\(id)' not found")
    }

    static let defaultClashYaml = """
    mixed-port: 7890
    allow-lan: false
    mode: rule
    log-level: info

    proxies: []

    proxy-groups:
      - name: PROXY
        type: select
        proxies:
          - DIRECT
          - REJECT

      - name: AdBlock
        type: select
        proxies:
          - REJECT
          - DIRECT

    rules:
      - DOMAIN-SUFFIX,localhost,DIRECT
      - IP-CIDR,127.0.0.0/8,DIRECT,no-resolve
      - IP-CIDR,10.0.0.0/8,DIRECT,no-resolve
      - IP-CIDR,172.16.0.0/12,DIRECT,no-resolve
      - IP-CIDR,192.168.0.0/16,DIRECT,no-resolve
      - DOMAIN-SUFFIX,doubleclick.net,AdBlock
      - MATCH,PROXY
    """
}

struct CoreError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

private final class LockedStringBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var value = ""
    func append(_ s: String) {
        lock.withLock { value += s }
    }
    func snapshot() -> String {
        lock.withLock { value }
    }
}
