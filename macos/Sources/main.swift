import AppKit
import SwiftUI

private enum TrayIconLevel: Equatable {
    case stopped
    case coreOnly
    case systemProxy
    case tun

    static func from(_ snap: CoreSnapshot) -> TrayIconLevel {
        guard snap.running else { return .stopped }
        if snap.tun_enabled { return .tun }
        if snap.system_proxy { return .systemProxy }
        return .coreOnly
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var store: AppStore!
    private var stoppedTrayImage: NSImage?
    private var coreTrayImage: NSImage?
    private var systemProxyTrayImage: NSImage?
    private var tunTrayImage: NSImage?
    private var lastIconLevel: TrayIconLevel?
    private var lastTooltip: String?
    private var lastHomeHeight: CGFloat = 426
    private var lastPopoverCloseAt: Date = .distantPast

    private var sigTermSource: DispatchSourceSignal?
    private var sigIntSource: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupMainMenu()
        setupSignalHandlers()

        stoppedTrayImage = loadTemplateIcon(named: "tray-icon-stopped@2x")
        coreTrayImage = loadTemplateIcon(named: "tray-icon-core@2x")
        systemProxyTrayImage = loadTemplateIcon(named: "tray-icon@2x")
        tunTrayImage = loadTemplateIcon(named: "tray-icon-tun@2x")

        store = AppStore()
        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentSize = NSSize(width: 296, height: lastHomeHeight)

        let rootView = PopoverRootView(store: store) { [weak self] height in
            guard let self, height > 100 else { return }
            let clamped = min(max(ceil(height), 260), 660)
            self.lastHomeHeight = clamped
            if self.store.route == .home && abs(self.popover.contentSize.height - clamped) > 0.5 {
                self.popover.contentSize = NSSize(width: 296, height: clamped)
            }
        }
        popover.contentViewController = NSHostingController(rootView: rootView)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let btn = statusItem.button {
            btn.imagePosition = .imageOnly
            btn.title = ""
            btn.sendAction(on: [.leftMouseDown, .rightMouseDown])
            btn.target = self
            btn.action = #selector(togglePopover(_:))
        }

        store.onStatusUpdate = { [weak self] snap, msg in
            self?.updateStatusBar(snap: snap, msg: msg)
        }
        store.onRouteChanged = { [weak self] route in
            guard let self else { return }
            switch route {
            case .home:
                self.popover.contentSize = NSSize(width: 296, height: self.lastHomeHeight)
            case .settings:
                self.popover.contentSize = NSSize(width: 296, height: 326)
            case .core:
                self.popover.contentSize = NSSize(width: 296, height: 364)
            default:
                self.popover.contentSize = NSSize(width: 296, height: 480)
            }
        }

        updateStatusBar(snap: store.snapshot, msg: store.t)
    }

    func applicationWillTerminate(_ notification: Notification) {
        store?.core.stop()
    }

    private func setupSignalHandlers() {
        signal(SIGTERM, SIG_IGN)
        signal(SIGINT, SIG_IGN)
        let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        term.setEventHandler {
            NSApp.terminate(nil)
        }
        term.resume()
        sigTermSource = term

        let intr = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        intr.setEventHandler {
            NSApp.terminate(nil)
        }
        intr.resume()
        sigIntSource = intr
    }

    func popoverDidClose(_ notification: Notification) {
        lastPopoverCloseAt = Date()
    }

    private func showPopover(relativeTo button: NSStatusBarButton) {
        store.refresh()
        NSApp.activate(ignoringOtherApps: true)
        if !popover.isShown {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
        popover.contentViewController?.view.window?.makeKey()
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        let event = NSApp.currentEvent
        let isDoubleClick = (event?.clickCount ?? 1) >= 2
        let isRightClick = event?.type == .rightMouseDown || event?.type == .rightMouseUp

        // Double-click or right-click always shows & keeps the popover open (matching Rex)
        if isDoubleClick || isRightClick {
            showPopover(relativeTo: button)
            return
        }

        // Single left-click toggles cleanly without bouncing after .transient auto-close
        if popover.isShown {
            popover.performClose(sender)
        } else if Date().timeIntervalSince(lastPopoverCloseAt) > 0.15 {
            showPopover(relativeTo: button)
        }
    }

    @objc private func openSettingsMenu(_ sender: Any?) {
        store.openSettings()
        if !popover.isShown, let button = statusItem.button {
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func updateStatusBar(snap: CoreSnapshot, msg: Messages) {
        guard let button = statusItem.button else { return }

        var flags: [String] = []
        if snap.system_proxy { flags.append(msg.setSystemProxy) }
        if snap.tun_enabled { flags.append("TUN(\(snap.tun_device ?? "utun"))") }
        let suffix = flags.isEmpty ? "" : " · \(flags.joined(separator: " + "))"
        let tip = snap.running
            ? "hiclash · \(msg.running) (\(snap.listen_addr)) · \(snap.mode.uppercased())\(suffix)"
            : "hiclash · \(msg.stopped) (\(snap.listen_addr))"

        let level = TrayIconLevel.from(snap)
        if lastIconLevel != level {
            lastIconLevel = level
            switch level {
            case .stopped:
                button.image = stoppedTrayImage
            case .coreOnly:
                button.image = coreTrayImage ?? systemProxyTrayImage
            case .systemProxy:
                button.image = systemProxyTrayImage
            case .tun:
                button.image = tunTrayImage ?? systemProxyTrayImage
            }
        }
        if lastTooltip != tip {
            lastTooltip = tip
            button.toolTip = tip
        }
    }

    private func loadTemplateIcon(named name: String) -> NSImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let img = NSImage(contentsOf: url) else {
            return nil
        }
        img.size = NSSize(width: 18, height: 18)
        img.isTemplate = true
        return img
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App menu (Cmd+, Settings, Cmd+Q Quit)
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        let settingsItem = NSMenuItem(
            title: "Settings...",
            action: #selector(openSettingsMenu(_:)),
            keyEquivalent: ","
        )
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(
            title: "Quit hiclash",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        ))
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        // Standard Edit menu so Cmd+C / Cmd+V / Cmd+X / Cmd+A / Cmd+Z work in every TextField & TextEditor
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"))
        editMenu.addItem(NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z"))
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        NSApp.mainMenu = mainMenu
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
