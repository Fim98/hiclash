import AppKit
import SwiftUI

private struct HomeHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 {
            value = next
        }
    }
}

struct PopoverRootView: View {
    @ObservedObject var store: AppStore
    var onHomeHeightChange: (CGFloat) -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch store.route {
                case .home:
                    HomeView(store: store, onHeightChange: onHomeHeightChange)
                case .core:
                    CoreDetailView(store: store)
                case .profiles:
                    ProfilesView(store: store)
                case .group(let name):
                    GroupDetailView(store: store, groupName: name)
                case .activity:
                    ActivityView(store: store)
                case .settings:
                    SettingsView(store: store)
                case .update:
                    UpdateView(store: store)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let err = store.errorBanner {
                ErrorToast(message: err) {
                    store.errorBanner = nil
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .frame(width: 296)
        .animation(.easeInOut(duration: 0.16), value: store.errorBanner)
    }
}

// MARK: - Shared macOS Popover Primitives

private struct BrandOrb: View {
    let running: Bool

    private static let cachedImage: NSImage? = {
        if let url = Bundle.main.url(forResource: "brand-icon", withExtension: "png") {
            return NSImage(contentsOf: url)
        }
        return nil
    }()

    var body: some View {
        Group {
            if let nsImg = Self.cachedImage {
                Image(nsImage: nsImg)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
            } else {
                LinearGradient(
                    colors: [Color.purple, Color.pink, Color.orange],
                    startPoint: .bottomLeading,
                    endPoint: .topTrailing
                )
            }
        }
        .frame(width: 40, height: 40)
        .clipShape(Circle())
        .saturation(running ? 1.0 : 0.25)
        .opacity(running ? 1.0 : 0.65)
        .shadow(color: .black.opacity(0.14), radius: 3, y: 1)
    }
}

private struct PopoverDivider: View {
    var inset: CGFloat = 0

    var body: some View {
        Divider()
            .opacity(0.6)
            .padding(.horizontal, inset)
    }
}

private struct HoverMenuRow<Trailing: View>: View {
    let title: String
    let action: () -> Void
    @ViewBuilder let trailing: () -> Trailing
    @State private var hovered = false

    init(
        title: String,
        action: @escaping () -> Void,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.action = action
        self.trailing = trailing
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                trailing()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(hovered ? Color.primary.opacity(0.08) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 6)
        .onHover { hovered = $0 }
    }
}

private struct GroupedCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(scheme == .dark ? Color.white.opacity(0.065) : Color.white.opacity(0.78))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.10 : 0.07), lineWidth: 0.75)
            )
    }
}

private struct SubHeader<Trailing: View>: View {
    let title: String
    let backLabel: String
    let onBack: () -> Void
    @ViewBuilder let trailing: () -> Trailing

    init(
        title: String,
        backLabel: String,
        onBack: @escaping () -> Void,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.backLabel = backLabel
        self.onBack = onBack
        self.trailing = trailing
    }

    var body: some View {
        HStack {
            Button(action: onBack) {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .semibold))
                    Text(backLabel)
                        .font(.system(size: 12.5, weight: .medium))
                }
                .foregroundColor(.accentColor)
                .padding(.horizontal, 5)
                .padding(.vertical, 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(minWidth: 58, alignment: .leading)

            Spacer()

            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundColor(.primary)
                .lineLimit(1)

            Spacer()

            HStack {
                trailing()
            }
            .frame(minWidth: 58, alignment: .trailing)
        }
        .padding(.horizontal, 8)
        .frame(height: 40)
        .overlay(alignment: .bottom) {
            Divider().opacity(0.6)
        }
    }
}

private struct ErrorToast: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(message)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(.red)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.red.opacity(0.85))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.regularMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.red.opacity(0.12))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.red.opacity(0.28), lineWidth: 0.75)
        )
        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
    }
}

// MARK: - 1. Home Popover View

private struct HomeView: View {
    @ObservedObject var store: AppStore
    var onHeightChange: (CGFloat) -> Void
    @State private var heroHovered = false
    @State private var copyHovered = false

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                // Hero Header (Rex-inspired)
                Button {
                    store.route = .core
                } label: {
                    HStack(spacing: 12) {
                        BrandOrb(running: store.snapshot.running)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.t.coreTitle)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.primary)
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(store.snapshot.running ? Color.green : Color.secondary.opacity(0.5))
                                    .frame(width: 7, height: 7)
                                Text(store.snapshot.running ? store.t.running : store.t.stopped)
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.secondary.opacity(0.7))
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 13)
                    .padding(.bottom, 11)
                    .background(heroHovered ? Color.primary.opacity(0.05) : Color.clear)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { heroHovered = $0 }

                PopoverDivider()

                // Mixed Port + Live Traffic + Zero-shift Copy Icon
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 0) {
                            Text(store.t.mixedPort)
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                                .frame(width: 78, alignment: .leading)
                            Text(store.snapshot.listen_addr)
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundColor(.primary)
                        }
                        HStack(spacing: 0) {
                            Text(store.t.traffic)
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                                .frame(width: 78, alignment: .leading)
                            Text("↑ \(formatCompactSpeed(store.snapshot.upload_speed)) · ↓ \(formatCompactSpeed(store.snapshot.download_speed))")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                                .monospacedDigit()
                        }
                    }
                    Spacer(minLength: 4)
                    Button {
                        store.copyProxyEnv()
                    } label: {
                        Image(systemName: store.copied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 13, weight: store.copied ? .semibold : .regular))
                            .foregroundColor(store.copied ? .green : .secondary)
                            .frame(width: 28, height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(
                                        store.copied
                                            ? Color.green.opacity(0.14)
                                            : (copyHovered ? Color.primary.opacity(0.07) : Color.clear)
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .help(store.t.copyExportCmd)
                    .onHover { copyHovered = $0 }
                }
                .padding(.leading, 16)
                .padding(.trailing, 12)
                .padding(.vertical, 9)

                PopoverDivider()

                // Mode Picker + System Proxy + TUN Mode
                VStack(spacing: 9) {
                    Picker("", selection: Binding(
                        get: { store.snapshot.mode },
                        set: { store.setMode($0) }
                    )) {
                        Text(store.t.modeRule).tag("rule")
                        Text(store.t.modeGlobal).tag("global")
                        Text(store.t.modeDirect).tag("direct")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    HStack {
                        Text(store.t.setSystemProxy)
                            .font(.system(size: 13))
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { store.snapshot.system_proxy },
                            set: { _ in store.toggleSystemProxy() }
                        ))
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .labelsHidden()
                    }
                    .padding(.horizontal, 2)

                    HStack {
                        HStack(spacing: 6) {
                            Text(store.t.enhancedModeTun)
                                .font(.system(size: 13))
                            if let dev = store.snapshot.tun_device {
                                Text(dev)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(.green)
                            }
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { store.snapshot.tun_enabled },
                            set: { _ in store.toggleTunMode() }
                        ))
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .labelsHidden()
                    }
                    .padding(.horizontal, 2)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)

                PopoverDivider()

                // Proxy Groups
                VStack(spacing: 1) {
                    let map = store.proxyMap
                    ForEach(store.snapshot.groups) { group in
                        let leaf = map[group.now]
                        let delay = store.delayText(for: leaf)
                        HoverMenuRow(title: group.name) {
                            store.route = .group(group.name)
                        } trailing: {
                            HStack(spacing: 5) {
                                Text(group.now)
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                if !delay.isEmpty {
                                    Text(delay)
                                        .font(.system(size: 11))
                                        .foregroundColor(store.delayColor(for: leaf))
                                        .monospacedDigit()
                                }
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(.secondary.opacity(0.6))
                            }
                        }
                    }
                }
                .padding(.vertical, 4)

                PopoverDivider()

                // ClashX Actions
                VStack(spacing: 1) {
                    let activeProf = store.snapshot.profiles.first { $0.id == store.snapshot.active_profile_id }
                    HoverMenuRow(title: store.t.subscriptions) {
                        store.route = .profiles
                    } trailing: {
                        HStack(spacing: 5) {
                            Text(store.displayProfileName(activeProf))
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.secondary.opacity(0.6))
                        }
                    }

                    HoverMenuRow(title: store.t.connectionsAndLogs) {
                        store.route = .activity
                    } trailing: {
                        HStack(spacing: 5) {
                            Text(store.t.activeCount(store.snapshot.active_connections))
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.secondary.opacity(0.6))
                        }
                    }

                    HoverMenuRow(title: store.t.reloadConfig) {
                        store.reloadFromDisk()
                    } trailing: {
                        Text(store.reloadedOk ? "✓" : store.t.rulesCount(store.snapshot.rules.count))
                            .font(.system(size: 12, weight: store.reloadedOk ? .semibold : .regular))
                            .foregroundColor(store.reloadedOk ? .green : .secondary)
                    }

                    HoverMenuRow(title: store.t.openConfigFolder) {
                        store.openConfigDir()
                    }

                    HoverMenuRow(title: store.t.checkForUpdates) {
                        store.handleCheckUpdatesRowPress()
                    } trailing: {
                        switch store.updatePhase {
                        case .checking:
                            Text(store.t.checkingUpdates)
                                .font(.system(size: 11.5))
                                .foregroundColor(.secondary)
                        case .upToDate:
                            Text(store.t.upToDateShort)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(.green)
                        case .available(let info):
                            HStack(spacing: 4) {
                                Text(info.tag)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(Color.accentColor))
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(.secondary.opacity(0.6))
                            }
                        case .downloading(_, let prog, _, _):
                            Text("\(Int(prog * 100))%")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(.accentColor)
                                .monospacedDigit()
                        case .verifying, .installing:
                            Text("...")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(.accentColor)
                        case .idle, .failed:
                            Text("v\(AppUpdater.currentVersion)")
                                .font(.system(size: 11.5))
                                .foregroundColor(.secondary.opacity(0.8))
                        }
                    }

                    HoverMenuRow(title: store.t.settings) {
                        store.openSettings()
                    } trailing: {
                        Text("⌘ ,")
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 4)

                PopoverDivider()

                // Quit
                VStack(spacing: 1) {
                    HoverMenuRow(title: store.t.quitApp) {
                        store.quitApp()
                    } trailing: {
                        Text("⌘ Q")
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 7)
            }
            .background(
                GeometryReader { geo in
                    Color.clear.preference(key: HomeHeightKey.self, value: geo.size.height)
                }
            )
        }
        .onPreferenceChange(HomeHeightKey.self) { height in
            onHeightChange(height)
        }
    }
}

// MARK: - 2. Core Detail View

private struct CoreDetailView: View {
    @ObservedObject var store: AppStore

    var body: some View {
        VStack(spacing: 0) {
            SubHeader(title: store.t.coreTitle, backLabel: store.t.back) {
                store.route = .home
            } trailing: {
                Button(store.t.resetTrafficStats) {
                    store.resetTrafficStats()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundColor(.secondary)
            }
            ScrollView {
                VStack(spacing: 12) {
                    GroupedCard {
                        HStack(spacing: 12) {
                            BrandOrb(running: store.snapshot.running)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(store.t.rustCoreTitle) \(store.snapshot.core_version)")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .lineLimit(1)
                                Text(
                                    store.snapshot.running
                                        ? store.t.runningWithUptime(formatUptime(store.snapshot.uptime_secs))
                                        : store.t.stopped
                                )
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                            }
                            Spacer()
                        }
                        .padding(12)
                    }

                    GroupedCard {
                        VStack(spacing: 0) {
                            kvRow(store.t.mixedPort, store.snapshot.listen_addr)
                            PopoverDivider(inset: 12)
                            kvRow(store.t.protocols, "HTTP / HTTPS / SOCKS5")
                            PopoverDivider(inset: 12)
                            kvRow(store.t.totalUpload, formatBytes(store.snapshot.upload_total))
                            PopoverDivider(inset: 12)
                            kvRow(store.t.totalDownload, formatBytes(store.snapshot.download_total))
                            PopoverDivider(inset: 12)
                            kvRow(
                                store.t.configFileLabel,
                                store.t.loadedSummary(store.snapshot.proxies.count, store.snapshot.rules.count)
                            )
                        }
                    }

                    HStack(spacing: 8) {
                        Button {
                            store.restartCore()
                        } label: {
                            Text(store.t.restartCore)
                                .font(.system(size: 12.5, weight: .medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            store.toggleCore()
                        } label: {
                            Text(store.snapshot.running ? store.t.stopCore : store.t.startCore)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(store.snapshot.running ? .red : .green)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(14)
            }
        }
    }

    private func kvRow(_ key: String, _ value: String) -> some View {
        HStack {
            Text(key)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

// MARK: - 3. Subscriptions / Profiles View

private struct ProfilesView: View {
    @ObservedObject var store: AppStore

    var body: some View {
        VStack(spacing: 0) {
            SubHeader(title: store.t.subscriptionsTitle, backLabel: store.t.back) {
                store.route = .home
            }
            ScrollView {
                VStack(spacing: 12) {
                    GroupedCard {
                        VStack(spacing: 8) {
                            HStack(spacing: 6) {
                                TextField(store.t.subUrlPlaceholder, text: $store.subUrlInput)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 12))
                                    .onSubmit { store.addSubscription() }

                                Button(store.t.pasteUrl) {
                                    store.pasteSubUrl()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }

                            HStack(spacing: 6) {
                                TextField(store.t.subNamePlaceholder, text: $store.subNameInput)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 12))
                                    .onSubmit { store.addSubscription() }

                                Button(store.importingSub ? store.t.importingSub : store.t.importSub) {
                                    store.addSubscription()
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(store.importingSub)
                            }
                        }
                        .padding(10)
                    }

                    GroupedCard {
                        VStack(spacing: 0) {
                            ForEach(Array(store.snapshot.profiles.enumerated()), id: \.element.id) { idx, prof in
                                if idx > 0 {
                                    PopoverDivider(inset: 12)
                                }
                                profileRow(prof)
                            }
                        }
                    }
                }
                .padding(14)
            }
        }
    }

    private func profileRow(_ prof: ProfileMeta) -> some View {
        let isActive = prof.id == store.snapshot.active_profile_id
        let isUpdating = store.updatingProfileId == prof.id
        let used = (prof.upload_used ?? 0) + (prof.download_used ?? 0)
        let total = prof.total_quota ?? 0

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Button {
                    store.selectProfile(id: prof.id)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.accentColor)
                            .opacity(isActive ? 1 : 0)
                            .frame(width: 13)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(store.displayProfileName(prof))
                                    .font(.system(size: 13, weight: isActive ? .semibold : .regular))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                Text(prof.url != nil ? store.t.remoteProfileBadge : store.t.localProfileBadge)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.secondary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.primary.opacity(0.07)))
                            }
                            Text("\(store.t.loadedSummary(prof.node_count, prof.rule_count)) · \(store.t.updatedAt(prof.updated_at))")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                        Spacer(minLength: 2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if prof.url != nil {
                    Button {
                        store.updateProfile(id: prof.id)
                    } label: {
                        Text(isUpdating ? store.t.updatingProfile : store.t.updateProfile)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(.accentColor)
                    }
                    .buttonStyle(.plain)
                    .disabled(isUpdating)
                }

                if prof.id != "default" {
                    Button {
                        store.deleteProfile(id: prof.id)
                    } label: {
                        Text(store.t.deleteProfile)
                            .font(.system(size: 11.5))
                            .foregroundColor(.red.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
            }

            if total > 0 {
                let ratio = min(1.0, Double(used) / Double(total))
                VStack(alignment: .leading, spacing: 3) {
                    ProgressView(value: ratio)
                        .progressViewStyle(.linear)
                        .tint(ratio > 0.9 ? .red : .accentColor)
                    Text(store.t.quotaUsed(formatBytes(used), formatBytes(total)))
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                }
                .padding(.leading, 20)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }
}

// MARK: - 4. Proxy Group Detail View

private struct GroupDetailView: View {
    @ObservedObject var store: AppStore
    let groupName: String

    var body: some View {
        let group = store.snapshot.groups.first { $0.name == groupName }
        let map = store.proxyMap
        let groupMap = Dictionary(uniqueKeysWithValues: store.snapshot.groups.map { ($0.name, $0) })

        VStack(spacing: 0) {
            SubHeader(title: groupName, backLabel: store.t.back) {
                store.route = .home
            } trailing: {
                if let group {
                    Button {
                        store.testGroup(group.name)
                    } label: {
                        Text(store.testingTarget == group.name ? store.t.testing : store.t.testAll)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.accentColor)
                    }
                    .buttonStyle(.plain)
                    .disabled(store.testingTarget != nil)
                }
            }

            if let group {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(store.t.groupHeader(group.group_type, group.now))
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 4)

                        GroupedCard {
                            VStack(spacing: 0) {
                                ForEach(Array(group.all.enumerated()), id: \.element) { idx, member in
                                    if idx > 0 {
                                        PopoverDivider(inset: 12)
                                    }
                                    let isSelected = group.now == member
                                    let leaf = map[member]
                                    let nested = groupMap[member]
                                    let subtitle: String = {
                                        if let nested {
                                            return store.t.groupMemberPrefix(nested.now)
                                        }
                                        if let leaf {
                                            return "\(leaf.kind) · \(leaf.endpoint)"
                                        }
                                        return store.t.nodeFallback
                                    }()
                                    let delay = store.delayText(for: leaf)

                                    HStack(spacing: 8) {
                                        Button {
                                            store.selectProxy(group: group.name, proxy: member)
                                        } label: {
                                            HStack(spacing: 7) {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 11, weight: .bold))
                                                    .foregroundColor(.accentColor)
                                                    .opacity(isSelected ? 1 : 0)
                                                    .frame(width: 13)
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(member)
                                                        .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                                                        .foregroundColor(.primary)
                                                        .lineLimit(1)
                                                    Text(subtitle)
                                                        .font(.system(size: 11))
                                                        .foregroundColor(.secondary)
                                                        .lineLimit(1)
                                                        .truncationMode(.middle)
                                                }
                                                Spacer(minLength: 4)
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)

                                        if nested == nil {
                                            Button {
                                                store.testNode(member)
                                            } label: {
                                                let label: String = {
                                                    if store.testingTarget == member { return "..." }
                                                    if !delay.isEmpty { return delay }
                                                    return store.t.ping
                                                }()
                                                Text(label)
                                                    .font(.system(size: 11.5, weight: .medium))
                                                    .foregroundColor(
                                                        !delay.isEmpty ? store.delayColor(for: leaf) : .secondary
                                                    )
                                                    .monospacedDigit()
                                            }
                                            .buttonStyle(.plain)
                                            .disabled(store.testingTarget != nil || (leaf != nil && !leaf!.supported))
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                }
                            }
                        }
                    }
                    .padding(14)
                }
            } else {
                Spacer()
                Text(store.t.groupNotFound)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                Spacer()
            }
        }
    }
}

// MARK: - 5. Activity (Connections & Logs) View

private struct ActivityView: View {
    @ObservedObject var store: AppStore

    var body: some View {
        VStack(spacing: 0) {
            SubHeader(title: store.t.activityTitle, backLabel: store.t.back) {
                store.route = .home
            } trailing: {
                if store.activityTab == .connections {
                    Button(store.t.closeAll) { store.closeAllConnections() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.red)
                } else {
                    Button(store.t.clear) { store.clearLogs() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }

            Picker("", selection: $store.activityTab) {
                Text(store.t.connectionsTab(store.snapshot.active_connections)).tag(ActivityTab.connections)
                Text(store.t.logsTab(store.snapshot.logs.count)).tag(ActivityTab.logs)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 6)

            ScrollView {
                VStack(spacing: 10) {
                    if store.activityTab == .connections {
                        if store.snapshot.connections.isEmpty {
                            Text(store.t.noConnections)
                                .font(.system(size: 12.5))
                                .foregroundColor(.secondary)
                                .padding(.top, 42)
                        } else {
                            GroupedCard {
                                VStack(spacing: 0) {
                                    let items = Array(store.snapshot.connections.prefix(40))
                                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, conn in
                                        if idx > 0 { PopoverDivider(inset: 12) }
                                        VStack(alignment: .leading, spacing: 2.5) {
                                            HStack(spacing: 6) {
                                                Circle()
                                                    .fill(conn.active ? Color.green : Color.secondary.opacity(0.4))
                                                    .frame(width: 6, height: 6)
                                                Text(conn.target)
                                                    .font(.system(size: 12, weight: .medium))
                                                    .lineLimit(1)
                                                Spacer()
                                                Text(conn.inbound)
                                                    .font(.system(size: 10.5))
                                                    .foregroundColor(.secondary)
                                            }
                                            Text("\(conn.rule) → \(conn.chain.joined(separator: " › "))")
                                                .font(.system(size: 11))
                                                .foregroundColor(.secondary)
                                                .padding(.leading, 12)
                                            Text("↑ \(formatBytes(conn.upload)) · ↓ \(formatBytes(conn.download))")
                                                .font(.system(size: 10.5))
                                                .foregroundColor(.secondary.opacity(0.8))
                                                .padding(.leading, 12)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                    }
                                }
                            }
                        }
                    } else {
                        if store.snapshot.logs.isEmpty {
                            Text(store.t.noLogs)
                                .font(.system(size: 12.5))
                                .foregroundColor(.secondary)
                                .padding(.top, 42)
                        } else {
                            GroupedCard {
                                VStack(spacing: 0) {
                                    let items = Array(store.snapshot.logs.prefix(60))
                                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, entry in
                                        if idx > 0 { PopoverDivider(inset: 12) }
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 6) {
                                                Text(entry.time)
                                                    .font(.system(size: 10.5, design: .monospaced))
                                                    .foregroundColor(.secondary)
                                                Text(entry.level.uppercased())
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .foregroundColor(
                                                        entry.level == "error"
                                                            ? .red
                                                            : (entry.level == "warn" ? .orange : .accentColor)
                                                    )
                                            }
                                            Text(entry.message)
                                                .font(.system(size: 11.5))
                                                .foregroundColor(.primary)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
        }
    }
}

// MARK: - 6. Settings View

private struct SettingsView: View {
    @ObservedObject var store: AppStore

    var body: some View {
        VStack(spacing: 0) {
            SubHeader(title: store.t.settingsTitle, backLabel: store.t.back) {
                store.route = .home
            } trailing: {
                Button(store.t.saveAndApply) {
                    store.applyConfigYaml()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.accentColor)
            }

            ScrollView {
                VStack(spacing: 12) {
                    GroupedCard {
                        VStack(spacing: 0) {
                            // Language
                            VStack(alignment: .leading, spacing: 6) {
                                Text(store.t.languageLabel)
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                                Picker("", selection: $store.langPref) {
                                    Text(store.t.langAuto).tag(LangPref.auto)
                                    Text(store.t.langZh).tag(LangPref.zh)
                                    Text(store.t.langEn).tag(LangPref.en)
                                }
                                .pickerStyle(.segmented)
                                .labelsHidden()
                            }
                            .padding(10)

                            PopoverDivider(inset: 12)

                            // Mixed Port
                            HStack(spacing: 8) {
                                Text(store.t.portLabel)
                                    .font(.system(size: 13))
                                Spacer()
                                TextField("7890", text: Binding(
                                    get: { store.portInput },
                                    set: { newVal in
                                        let filtered = String(newVal.filter(\.isNumber).prefix(5))
                                        store.portInput = filtered
                                    }
                                ))
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12, design: .monospaced))
                                .frame(width: 68)
                                .onSubmit { store.applyPort() }

                                Button {
                                    store.applyPort()
                                } label: {
                                    Text(store.portSavedOk ? "✓" : store.t.apply)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundColor(store.portSavedOk ? .green : .accentColor)
                                        .frame(minWidth: 34)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)

                            PopoverDivider(inset: 12)

                            // Allow LAN
                            HStack {
                                Text(store.t.allowLan)
                                    .font(.system(size: 13))
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { store.snapshot.allow_lan },
                                    set: { _ in store.toggleAllowLan() }
                                ))
                                .toggleStyle(.switch)
                                .controlSize(.mini)
                                .labelsHidden()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)

                            PopoverDivider(inset: 12)

                            // Launch at Login
                            HStack {
                                Text(store.t.launchAtLogin)
                                    .font(.system(size: 13))
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { store.snapshot.launch_at_login },
                                    set: { _ in store.toggleLaunchAtLogin() }
                                ))
                                .toggleStyle(.switch)
                                .controlSize(.mini)
                                .labelsHidden()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)

                            PopoverDivider(inset: 12)

                            // Auto Check Updates
                            HStack {
                                Text(store.t.autoCheckUpdates)
                                    .font(.system(size: 13))
                                Spacer()
                                Toggle("", isOn: $store.autoCheckUpdates)
                                    .toggleStyle(.switch)
                                    .controlSize(.mini)
                                    .labelsHidden()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                        }
                    }

                    // YAML Editor
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(store.t.configFileLabel)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(.secondary)
                            Spacer()
                            Button(store.t.resetDefault) {
                                store.resetDefaultConfig()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)

                            Button(store.t.revealInFinder) {
                                store.openConfigDir()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(.accentColor)
                        }
                        .padding(.horizontal, 2)

                        GroupedCard {
                            TextEditor(text: $store.yamlDraft)
                                .font(.system(size: 11, design: .monospaced))
                                .scrollContentBackground(.hidden)
                                .padding(6)
                                .frame(height: 150)
                        }
                    }
                }
                .padding(14)
            }
        }
    }
}

// MARK: - 7. Software Update View

private struct UpdateView: View {
    @ObservedObject var store: AppStore

    private var activeInfo: ReleaseUpdateInfo? {
        switch store.updatePhase {
        case .available(let info),
             .downloading(let info, _, _, _),
             .verifying(let info),
             .installing(let info):
            return info
        default:
            return nil
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            SubHeader(title: store.t.updateTitle, backLabel: store.t.back) {
                store.route = .home
            } trailing: {
                if let info = activeInfo {
                    Button(store.t.viewOnGitHub) {
                        store.openURL(info.htmlURL)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(.accentColor)
                }
            }

            ScrollView {
                VStack(spacing: 12) {
                    if let info = activeInfo {
                        GroupedCard {
                            VStack(spacing: 0) {
                                HStack(spacing: 12) {
                                    BrandOrb(running: true)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("hiclash \(info.tag)")
                                            .font(.system(size: 14.5, weight: .semibold))
                                        Text("v\(AppUpdater.currentVersion) → \(info.tag) · \(AppUpdater.currentArch)")
                                            .font(.system(size: 11.5))
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(12)

                                if !info.publishedAt.isEmpty {
                                    PopoverDivider(inset: 12)
                                    HStack {
                                        Text(store.t.latestVersionLabel)
                                            .font(.system(size: 12))
                                            .foregroundColor(.secondary)
                                        Spacer()
                                        Text(info.publishedAt)
                                            .font(.system(size: 12))
                                            .foregroundColor(.secondary)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                }
                            }
                        }

                        // Progress / Action Card
                        switch store.updatePhase {
                        case .downloading(_, let prog, let rec, let tot):
                            GroupedCard {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(store.t.downloadingUpdate)
                                            .font(.system(size: 12.5, weight: .medium))
                                        Spacer()
                                        Text("\(Int(prog * 100))%")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(.accentColor)
                                            .monospacedDigit()
                                    }
                                    ProgressView(value: prog)
                                        .progressViewStyle(.linear)
                                    if tot > 0 {
                                        Text("\(formatBytes(rec)) / \(formatBytes(tot))")
                                            .font(.system(size: 11))
                                            .foregroundColor(.secondary)
                                            .monospacedDigit()
                                    }
                                }
                                .padding(12)
                            }
                        case .verifying:
                            GroupedCard {
                                HStack(spacing: 8) {
                                    ProgressView()
                                        .controlSize(.small)
                                    Text(store.t.verifyingUpdate)
                                        .font(.system(size: 12.5, weight: .medium))
                                    Spacer()
                                }
                                .padding(12)
                            }
                        case .installing:
                            GroupedCard {
                                HStack(spacing: 8) {
                                    ProgressView()
                                        .controlSize(.small)
                                    Text(store.t.installingUpdate)
                                        .font(.system(size: 12.5, weight: .medium))
                                    Spacer()
                                }
                                .padding(12)
                            }
                        default:
                            Button {
                                store.downloadAndInstallUpdate(info)
                            } label: {
                                Text(store.t.downloadAndInstall)
                                    .font(.system(size: 13, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.borderedProminent)
                        }

                        // Release Notes
                        VStack(alignment: .leading, spacing: 6) {
                            Text(store.t.releaseNotesLabel)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 2)
                            GroupedCard {
                                Text(info.notes.isEmpty ? store.t.noReleaseNotes : info.notes)
                                    .font(.system(size: 12))
                                    .foregroundColor(.primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                            }
                        }
                    } else {
                        GroupedCard {
                            VStack(spacing: 10) {
                                BrandOrb(running: true)
                                Text(store.t.upToDateFull)
                                    .font(.system(size: 13.5, weight: .semibold))
                                Text("hiclash v\(AppUpdater.currentVersion)")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                                Button(store.t.checkAgain) {
                                    Task { await store.checkForUpdates(userInitiated: true) }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(18)
                        }
                    }
                }
                .padding(14)
            }
        }
    }
}
