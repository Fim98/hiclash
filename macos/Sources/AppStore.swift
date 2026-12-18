import AppKit
import Combine
import Foundation
import SwiftUI

enum PopoverRoute: Equatable {
    case home
    case core
    case profiles
    case customNodes
    case cdnOptimize
    case group(String)
    case activity
    case settings
    case update
}

enum ActivityTab: String, CaseIterable {
    case connections
    case logs
}

@MainActor
final class AppStore: ObservableObject {
    let core = MihomoCore()

    @Published var snapshot: CoreSnapshot = .empty
    @Published var route: PopoverRoute = .home {
        didSet { onRouteChanged?(route) }
    }
    @Published var activityTab: ActivityTab = .connections
    @Published var langPref: LangPref {
        didSet {
            UserDefaults.standard.set(langPref.rawValue, forKey: "hiclash.lang")
            notifyStatusBar()
        }
    }
    @Published var portInput: String = "7890"
    @Published var yamlDraft: String = ""
    @Published var subUrlInput: String = ""
    @Published var subNameInput: String = ""
    @Published var importingSub: Bool = false
    @Published var updatingProfileId: String? = nil
    @Published var updatingAllProfiles: Bool = false
    @Published var copiedProfileId: String? = nil
    @Published var testingTarget: String? = nil
    @Published var copied: Bool = false
    @Published var togglingTun: Bool = false
    @Published var reloadedOk: Bool = false
    @Published var portSavedOk: Bool = false
    @Published var errorBanner: String? = nil
    @Published var infoBanner: String? = nil
    @Published var customNodes: [ParsedProxyNode] = []
    @Published var copiedNodeId: String? = nil
    @Published var preferredHosts: [PreferredHostEntry] = []
    @Published var newPreferredHostInput: String = ""
    @Published var cdnState: CdnOptimizeState = CdnOptimizeState()
    @Published var cdnSelectedTarget: String = "" // "" means all CDN nodes
    @Published var probingCdnHosts: Bool = false
    @Published var cdnProbeProgress: (done: Int, total: Int)? = nil
    @Published var applyingCdn: Bool = false
    @Published var updatePhase: UpdatePhase = .idle
    @Published var autoCheckUpdates: Bool {
        didSet {
            UserDefaults.standard.set(autoCheckUpdates, forKey: "hiclash.autoCheckUpdates")
        }
    }

    var onStatusUpdate: ((CoreSnapshot, Messages) -> Void)?
    var onRouteChanged: ((PopoverRoute) -> Void)?

    private var timer: Timer?
    private var autoUpdateTask: Task<Void, Never>?
    private var upToDateTask: Task<Void, Never>?
    private var downloadTask: Task<Void, Never>?
    private var errorTask: Task<Void, Never>?
    private var infoTask: Task<Void, Never>?
    private var copyTask: Task<Void, Never>?
    private var copyProfileTask: Task<Void, Never>?
    private var copyNodeTask: Task<Void, Never>?
    private var reloadTask: Task<Void, Never>?
    private var portOkTask: Task<Void, Never>?
    private var refreshing = false

    var t: Messages {
        Messages.forLang(ResolvedLang.resolve(langPref))
    }

    var proxyMap: [String: ProxyNodeView] {
        Dictionary(uniqueKeysWithValues: snapshot.proxies.map { ($0.name, $0) })
    }

    init() {
        let savedLang = UserDefaults.standard.string(forKey: "hiclash.lang")
        self.langPref = LangPref(rawValue: savedLang ?? "auto") ?? .auto
        if UserDefaults.standard.object(forKey: "hiclash.autoCheckUpdates") != nil {
            self.autoCheckUpdates = UserDefaults.standard.bool(forKey: "hiclash.autoCheckUpdates")
        } else {
            self.autoCheckUpdates = true
        }
        self.yamlDraft = core.getConfigYaml()
        self.portInput = extractPort(from: core.currentListenAddr)
        self.customNodes = core.getCustomNodes()
        self.preferredHosts = SystemTools.loadPreferredHosts()
        self.cdnState = core.getCdnOptimizeState()

        // Auto-start Mihomo on launch
        Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await self.core.start()
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
            self.portInput = extractPort(from: self.snapshot.listen_addr)
        }

        self.timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refreshAsync()
            }
        }

        // Silent background update check: 12s after launch, then every 6 hours
        self.autoUpdateTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            while !Task.isCancelled {
                if let self, self.autoCheckUpdates {
                    await self.checkForUpdates(userInitiated: false)
                }
                try? await Task.sleep(nanoseconds: 6 * 3600 * 1_000_000_000)
            }
        }
    }

    deinit {
        timer?.invalidate()
        autoUpdateTask?.cancel()
        downloadTask?.cancel()
    }

    func refresh() {
        Task { [weak self] in
            await self?.refreshAsync()
        }
    }

    func refreshAsync() async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        let next = await core.fetchSnapshot()
        if next != snapshot {
            snapshot = next
        }
        notifyStatusBar()
    }

    func notifyStatusBar() {
        onStatusUpdate?(snapshot, t)
    }

    func showError(_ message: String) {
        infoBanner = nil
        errorBanner = message
        errorTask?.cancel()
        errorTask = Task {
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            if !Task.isCancelled {
                errorBanner = nil
            }
        }
    }

    func showInfo(_ message: String) {
        errorBanner = nil
        infoBanner = message
        infoTask?.cancel()
        infoTask = Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if !Task.isCancelled {
                infoBanner = nil
            }
        }
    }

    func openCustomNodes() {
        customNodes = core.getCustomNodes()
        route = .customNodes
    }

    func openCdnOptimizer() {
        preferredHosts = SystemTools.loadPreferredHosts()
        cdnState = core.getCdnOptimizeState()
        if !cdnSelectedTarget.isEmpty && !cdnState.eligibleNodes.contains(where: { $0.name == cdnSelectedTarget }) {
            cdnSelectedTarget = ""
        }
        route = .cdnOptimize
    }

    func refreshAuxState() {
        customNodes = core.getCustomNodes()
        cdnState = core.getCdnOptimizeState()
    }

    func openSettings() {
        yamlDraft = core.getConfigYaml()
        portInput = extractPort(from: snapshot.listen_addr)
        portSavedOk = false
        route = .settings
    }

    func displayProfileName(_ profile: ProfileMeta?) -> String {
        guard let profile else { return t.defaultProfileName }
        if profile.id == "default" && profile.name == "Default" {
            return t.defaultProfileName
        }
        if profile.id == MihomoCore.customNodesProfileId && profile.name == "Custom Nodes" {
            return t.customNodesProfileName
        }
        return profile.name
    }

    func delayText(for node: ProxyNodeView?) -> String {
        guard let node else { return "" }
        if !node.supported { return t.unsupported }
        if let ms = node.delay_ms { return "\(ms) ms" }
        if node.delay_error != nil { return t.timeout }
        return ""
    }

    func delayColor(for node: ProxyNodeView?) -> Color {
        guard let node else { return .secondary }
        if !node.supported { return .secondary }
        if let ms = node.delay_ms {
            if ms < 150 { return .green }
            if ms < 400 { return .orange }
            return .red
        }
        if node.delay_error != nil { return .red }
        return .secondary
    }

    // MARK: - Actions

    func toggleCore() {
        Task { [weak self] in
            guard let self else { return }
            if self.snapshot.running {
                self.core.stop()
            } else {
                do {
                    _ = try await self.core.start()
                } catch {
                    self.showError(error.localizedDescription)
                }
            }
            await self.refreshAsync()
        }
    }

    func restartCore() {
        let wasTun = snapshot.tun_enabled
        Task { [weak self] in
            guard let self else { return }
            self.core.stop(keepSystemProxy: true)
            do {
                _ = try await self.core.start(privileged: wasTun ? true : nil)
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
        }
    }

    func setMode(_ mode: String) {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.core.setMode(mode)
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
        }
    }

    func toggleSystemProxy() {
        let target = !snapshot.system_proxy
        Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await self.core.setSystemProxy(target)
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
        }
    }

    func toggleTunMode() {
        guard !togglingTun else { return }
        let target = !snapshot.tun_enabled
        let prompt = t.tunAuthPrompt
        togglingTun = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.togglingTun = false }
            do {
                try await self.core.setTunMode(target, authPrompt: prompt)
            } catch is TunAuthCancelledError {
                // User cancelled the macOS admin prompt; keep state quiet
            } catch {
                let msg = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                self.showError(msg.isEmpty ? self.t.toastTunFailed : msg)
            }
            await self.refreshAsync()
        }
    }

    func toggleAllowLan() {
        let target = !snapshot.allow_lan
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.core.setAllowLan(target)
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
        }
    }

    func toggleLaunchAtLogin() {
        let target = !snapshot.launch_at_login
        do {
            _ = try core.setLaunchAtLogin(target)
        } catch {
            showError(error.localizedDescription)
        }
        refresh()
    }

    func applyPort() {
        let trimmed = portInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let port = Int(trimmed), (1...65535).contains(port) else {
            showError(t.toastPortInvalid)
            return
        }
        Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await self.core.setMixedPort(port)
                await self.refreshAsync()
                self.yamlDraft = self.core.getConfigYaml()
                self.portInput = extractPort(from: self.snapshot.listen_addr)
                self.portSavedOk = true
                self.portOkTask?.cancel()
                self.portOkTask = Task {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    if !Task.isCancelled { self.portSavedOk = false }
                }
            } catch {
                self.showError(error.localizedDescription)
            }
        }
    }

    func selectProxy(group: String, proxy: String) {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.core.selectProxy(group: group, proxy: proxy)
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
        }
    }

    func copyProxyEnv() {
        let addr = snapshot.listen_addr
        let cmd = "export http_proxy=http://\(addr) https_proxy=http://\(addr) all_proxy=socks5://\(addr)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(cmd, forType: .string)
        copied = true
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            if !Task.isCancelled { copied = false }
        }
    }

    func reloadFromDisk() {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.core.reloadFromDisk()
                self.yamlDraft = self.core.getConfigYaml()
                await self.refreshAsync()
                self.reloadedOk = true
                self.reloadTask?.cancel()
                self.reloadTask = Task {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    if !Task.isCancelled { self.reloadedOk = false }
                }
            } catch {
                self.showError(error.localizedDescription)
            }
        }
    }

    func applyConfigYaml() {
        let draft = yamlDraft
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.core.applyConfigYaml(draft, preservePrefs: false)
                await self.refreshAsync()
                self.yamlDraft = self.core.getConfigYaml()
                self.portInput = extractPort(from: self.snapshot.listen_addr)
                self.route = .home
            } catch {
                self.showError(error.localizedDescription)
            }
        }
    }

    func resetDefaultConfig() {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.core.resetDefaultConfig()
                await self.refreshAsync()
                self.yamlDraft = self.core.getConfigYaml()
                self.portInput = extractPort(from: self.snapshot.listen_addr)
            } catch {
                self.showError(error.localizedDescription)
            }
        }
    }

    func openConfigDir() {
        _ = SystemTools.openConfigDir()
    }

    func closeAllConnections() {
        Task { [weak self] in
            await self?.core.closeAllConnections()
            await self?.refreshAsync()
        }
    }

    func clearLogs() {
        core.clearLogs()
        refresh()
    }

    func resetTrafficStats() {
        core.resetTrafficStats()
        refresh()
    }

    func pasteSubUrl() {
        if let str = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !str.isEmpty {
            if ShareLinkParser.looksLikeShareLinks(str) {
                subUrlInput = str
                return
            }
            let parsed = MihomoCore.parseSubscriptionInput(rawUrl: str, rawName: subNameInput)
            subUrlInput = parsed.url
            if subNameInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !parsed.name.isEmpty {
                subNameInput = parsed.name
            }
        }
    }

    func addSubscription() {
        let url = subUrlInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty else {
            showError(t.toastSubUrlRequired)
            return
        }
        guard !importingSub else { return }
        let name = subNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        importingSub = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.importingSub = false }
            do {
                _ = try await self.core.addSubscription(name: name, url: url)
                self.subUrlInput = ""
                self.subNameInput = ""
                self.yamlDraft = self.core.getConfigYaml()
                self.refreshAuxState()
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
        }
    }

    func copyCustomNodeUri(id: String, uri: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(uri, forType: .string)
        copiedNodeId = id
        copyNodeTask?.cancel()
        copyNodeTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if !Task.isCancelled && self.copiedNodeId == id {
                self.copiedNodeId = nil
            }
        }
    }

    func deleteCustomNode(id: String) {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.core.deleteCustomNode(id: id)
                self.refreshAuxState()
                self.yamlDraft = self.core.getConfigYaml()
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
        }
    }

    // MARK: - CDN Preferred Domain / IP Optimizer Actions

    func addPreferredHostsFromInput() {
        let raw = newPreferredHostInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        let separators = CharacterSet.newlines.union(CharacterSet(charactersIn: ",; \t"))
        let tokens = raw.components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return }

        var existing = Set(preferredHosts.map(\.host))
        var added = false
        for token in tokens {
            guard let parsed = CdnOptimizer.parseHostToken(token),
                  !existing.contains(parsed.host) else { continue }
            preferredHosts.append(PreferredHostEntry(host: parsed.host, port: parsed.port, latency_ms: nil, failed: false))
            existing.insert(parsed.host)
            added = true
        }
        if added {
            SystemTools.savePreferredHosts(preferredHosts)
        }
        newPreferredHostInput = ""
    }

    func removePreferredHost(_ host: String) {
        preferredHosts.removeAll { $0.host == host }
        SystemTools.savePreferredHosts(preferredHosts)
    }

    func probePreferredHosts() {
        guard !probingCdnHosts else { return }
        let entries = preferredHosts
        guard !entries.isEmpty else { return }
        // Determine target CDN node's SNI so probe validates genuine CDN routing (filters out non-CF/domestic IPs!)
        let targetNode: CdnNodeSummary? = {
            if !cdnSelectedTarget.isEmpty {
                return cdnState.eligibleNodes.first(where: { $0.name == cdnSelectedTarget })
            }
            return cdnState.eligibleNodes.first
        }()
        let verifySni = targetNode.flatMap { ($0.sni?.isEmpty == false) ? $0.sni : $0.server }

        probingCdnHosts = true
        cdnProbeProgress = (0, entries.count)
        Task { [weak self] in
            guard let self else { return }
            defer {
                self.probingCdnHosts = false
                self.cdnProbeProgress = nil
            }
            let results = await CdnOptimizer.probeHosts(entries, verifySni: verifySni, maxConcurrency: 20) { done, total in
                Task { @MainActor [weak self] in
                    self?.cdnProbeProgress = (done, total)
                }
            }
            var updated = self.preferredHosts.map { item -> PreferredHostEntry in
                var copy = item
                if let rtt = results[item.host] ?? nil {
                    copy.latency_ms = rtt
                    copy.failed = false
                } else {
                    copy.latency_ms = nil
                    copy.failed = true
                }
                return copy
            }
            updated.sort { a, b in
                switch (a.latency_ms, b.latency_ms) {
                case let (x?, y?): return x < y
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): return !a.failed && b.failed
                }
            }
            self.preferredHosts = updated
            SystemTools.savePreferredHosts(updated)
        }
    }

    func applyPreferredHost(_ host: String) {
        guard !applyingCdn else { return }
        let target: String? = cdnSelectedTarget.isEmpty ? nil : cdnSelectedTarget
        applyingCdn = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.applyingCdn = false }
            do {
                let count = try await self.core.applyCdnPreferredHost(host, targetNodeName: target)
                self.refreshAuxState()
                self.yamlDraft = self.core.getConfigYaml()
                self.showInfo(self.t.cdnAppliedCount(count))
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
        }
    }

    func applyFastestPreferredHost() {
        if let fastest = preferredHosts.first(where: { $0.latency_ms != nil }) ?? preferredHosts.first {
            applyPreferredHost(fastest.host)
        }
    }

    func expandTopPreferredHosts(limit: Int = 5) {
        guard !applyingCdn else { return }
        let alive = preferredHosts.filter { $0.latency_ms != nil }.map(\.host)
        let candidates = alive.isEmpty ? preferredHosts.map(\.host) : alive
        let topHosts = Array(candidates.prefix(limit))
        guard !topHosts.isEmpty else { return }
        let target: String? = cdnSelectedTarget.isEmpty ? nil : cdnSelectedTarget
        applyingCdn = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.applyingCdn = false }
            do {
                let created = try await self.core.expandCdnPreferredNodes(hosts: topHosts, targetNodeName: target)
                self.refreshAuxState()
                self.yamlDraft = self.core.getConfigYaml()
                self.showInfo(self.t.cdnExpandedCount(created))
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
        }
    }

    func restoreCdnOriginal() {
        guard !applyingCdn else { return }
        applyingCdn = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.applyingCdn = false }
            do {
                try await self.core.restoreCdnOriginalYaml()
                self.refreshAuxState()
                self.yamlDraft = self.core.getConfigYaml()
                self.showInfo(self.t.cdnRestoredBadge)
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
        }
    }

    func updateProfile(id: String) {
        guard updatingProfileId == nil && !updatingAllProfiles else { return }
        updatingProfileId = id
        Task { [weak self] in
            guard let self else { return }
            defer { self.updatingProfileId = nil }
            do {
                _ = try await self.core.updateProfile(id: id)
                self.yamlDraft = self.core.getConfigYaml()
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
        }
    }

    func updateAllProfiles() {
        guard !updatingAllProfiles && updatingProfileId == nil else { return }
        updatingAllProfiles = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.updatingAllProfiles = false }
            do {
                try await self.core.updateAllProfiles()
                self.yamlDraft = self.core.getConfigYaml()
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
        }
    }

    func renameProfile(id: String, name: String) {
        do {
            try core.renameProfile(id: id, newName: name)
            refresh()
        } catch {
            showError(error.localizedDescription)
        }
    }

    func copyProfileUrl(id: String, url: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url, forType: .string)
        copiedProfileId = id
        copyProfileTask?.cancel()
        copyProfileTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if !Task.isCancelled && self.copiedProfileId == id {
                self.copiedProfileId = nil
            }
        }
    }

    func selectProfile(id: String) {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.core.selectProfile(id: id)
                self.yamlDraft = self.core.getConfigYaml()
                self.refreshAuxState()
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
        }
    }

    func deleteProfile(id: String) {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.core.deleteProfile(id: id)
                self.yamlDraft = self.core.getConfigYaml()
                self.refreshAuxState()
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
        }
    }

    func testGroup(_ group: String) {
        guard testingTarget == nil else { return }
        testingTarget = group
        Task { [weak self] in
            guard let self else { return }
            defer { self.testingTarget = nil }
            do {
                try await self.core.testGroupDelays(group: group)
            } catch {
                self.showError(error.localizedDescription)
            }
            await self.refreshAsync()
        }
    }

    func testNode(_ proxy: String) {
        guard testingTarget == nil else { return }
        testingTarget = proxy
        Task { [weak self] in
            guard let self else { return }
            defer { self.testingTarget = nil }
            do {
                _ = try await self.core.testNodeDelay(proxy: proxy)
            } catch {
                self.showError(self.t.toastNodeUnreachable(proxy))
            }
            await self.refreshAsync()
        }
    }

    func quitApp() {
        core.stop()
        NSApp.terminate(nil)
    }

    // MARK: - Software Updates

    func handleCheckUpdatesRowPress() {
        switch updatePhase {
        case .available, .downloading, .verifying, .installing:
            route = .update
        case .checking:
            break
        case .idle, .upToDate, .failed:
            Task { [weak self] in
                await self?.checkForUpdates(userInitiated: true)
            }
        }
    }

    func checkForUpdates(userInitiated: Bool) async {
        switch updatePhase {
        case .downloading, .verifying, .installing:
            return
        default:
            break
        }
        if userInitiated {
            updatePhase = .checking
        }
        do {
            if let info = try await AppUpdater.checkLatestRelease(proxyPort: core.currentProxyPort) {
                updatePhase = .available(info)
                if userInitiated {
                    route = .update
                }
            } else if userInitiated {
                updatePhase = .upToDate
                upToDateTask?.cancel()
                upToDateTask = Task {
                    try? await Task.sleep(nanoseconds: 2_400_000_000)
                    if !Task.isCancelled, case .upToDate = self.updatePhase {
                        self.updatePhase = .idle
                    }
                }
            }
        } catch {
            if userInitiated {
                updatePhase = .failed(error.localizedDescription)
                showError(error.localizedDescription)
            }
        }
    }

    func downloadAndInstallUpdate(_ info: ReleaseUpdateInfo) {
        downloadTask?.cancel()
        updatePhase = .downloading(info, progress: 0, received: 0, total: 0)
        downloadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let stagedApp = try await AppUpdater.downloadAndStage(
                    info: info,
                    proxyPort: self.core.currentProxyPort,
                    onProgress: { prog, rec, tot in
                        Task { @MainActor [weak self] in
                            self?.updatePhase = .downloading(info, progress: prog, received: rec, total: tot)
                        }
                    },
                    onVerifying: {
                        Task { @MainActor [weak self] in
                            self?.updatePhase = .verifying(info)
                        }
                    }
                )
                self.updatePhase = .installing(info)
                try AppUpdater.installAndRelaunch(stagedApp: stagedApp) {
                    self.core.stop()
                }
            } catch is CancellationError {
                self.updatePhase = .available(info)
            } catch {
                self.updatePhase = .available(info)
                self.showError(error.localizedDescription)
            }
        }
    }

    func openURL(_ url: URL) {
        NSWorkspace.shared.open(url)
    }
}
