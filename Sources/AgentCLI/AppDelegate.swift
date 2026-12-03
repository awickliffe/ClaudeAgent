import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var tabs: [TabWindowController] = []
    private var statusItem: NSStatusItem?
    private var sessionsItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        BundledFonts.register()
        NSWindow.allowsAutomaticWindowTabbing = true
        NSApp.mainMenu = buildMenu()
        setUpStatusItem()
        Updater.shared.start()
        openTab(attachedTo: nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openWindows(sender)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let running = tabs.filter(\.isRunning)
        guard !running.isEmpty else { return .terminateNow }
        showInDock()
        let alert = NSAlert()
        alert.messageText = running.count == 1
            ? "End the running Claude session?"
            : "End \(running.count) running Claude sessions?"
        alert.informativeText = running.map(\.sessionLabel).joined(separator: ", ")
        alert.addButton(withTitle: "Quit")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return .terminateCancel }
        running.forEach { $0.terminateSession() }
        return .terminateNow
    }

    @objc func showAbout(_ sender: Any?) {
        showInDock()
        AboutPanel.show()
    }

    @objc func showSettings(_ sender: Any?) {
        showInDock()
        SettingsWindowController.shared.showWindow(nil)
        SettingsWindowController.shared.window?.makeKeyAndOrderFront(nil)
    }

    // MARK: Showing and hiding

    /// Red close button / ⌘⇧W: hide every window and the Dock icon; sessions keep running.
    @objc func hideAllWindows(_ sender: Any?) {
        NSApp.hide(nil)
        hideFromDock()
    }

    /// Menu bar "Open Current Session": bring the windows back, or start a tab if there are none.
    @objc func openWindows(_ sender: Any?) {
        showInDock()
        NSApp.unhide(nil)
        if tabs.isEmpty {
            openTab(attachedTo: nil)
        } else {
            tabs.forEach { $0.window?.orderFront(nil) }
            (tabs.last(where: { $0.window?.isKeyWindow == true }) ?? tabs.last)?.window?.makeKeyAndOrderFront(nil)
        }
    }

    /// Menu bar "New Agent Session": show the app and open a tab with the agent picker.
    @objc func newAgentSession(_ sender: Any?) {
        let hadTabs = !tabs.isEmpty
        openWindows(sender)
        if hadTabs { newTab(sender) }
    }

    private func showInDock() {
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true) }
    }

    private func hideFromDock() {
        if NSApp.activationPolicy() != .accessory {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    // MARK: Menu bar icon

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let image = NSImage(named: "MenuIcon")
            ?? NSImage(systemSymbolName: "terminal", accessibilityDescription: nil)
        image?.isTemplate = true
        image?.size = NSSize(width: 20, height: 15)
        item.button?.image = image
        item.button?.toolTip = "Agent CLI"

        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(withTitle: "Open Current Session", action: #selector(openWindows(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "New Agent Session", action: #selector(newAgentSession(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "About", action: #selector(showAbout(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Check for Updates…", action: #selector(Updater.checkForUpdates(_:)), keyEquivalent: "")
            .representedObject = Updater.shared
        menu.addItem(.separator())
        let sessions = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        sessions.isEnabled = false
        menu.addItem(sessions)
        sessionsItem = sessions
        menu.addItem(.separator())
        menu.addItem(withTitle: "Exit Agent CLI", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        menu.items.forEach {
            if $0.representedObject is Updater { $0.target = Updater.shared }
            else if $0.action != #selector(NSApplication.terminate(_:)) { $0.target = self }
        }
        item.menu = menu
        statusItem = item
    }

    @objc func newTab(_ sender: Any?) {
        // Join the frontmost Claude window, never Settings or About.
        let tabWindows = Set(tabs.compactMap { $0.window.map(ObjectIdentifier.init) })
        let isTab: (NSWindow?) -> Bool = { w in w.map { tabWindows.contains(ObjectIdentifier($0)) } ?? false }
        let host = [NSApp.keyWindow, NSApp.mainWindow].first(where: isTab) ?? NSApp.orderedWindows.first(where: isTab)
        openTab(attachedTo: host)
    }

    /// ⌘N: open the agent picker in a window of its own, beside the current one.
    @objc func newWindow(_ sender: Any?) {
        openTab(attachedTo: nil, separateWindow: true)
    }

    private func openTab(attachedTo host: NSWindow?, separateWindow: Bool = false) {
        let tab = TabWindowController()
        tab.onClose = { [weak self] closed in
            guard let self else { return }
            self.tabs.removeAll { $0 === closed }
            // No tabs left: nothing to show, so leave only the menu-bar icon.
            if self.tabs.isEmpty { self.hideFromDock() }
        }
        tabs.append(tab)
        showInDock()
        if separateWindow, let window = tab.window {
            // Keep macOS from merging it into the open window's tabs, and offset it so
            // it doesn't sit exactly on top of that window.
            window.tabbingMode = .disallowed
            if let front = NSApp.orderedWindows.first(where: { w in self.tabs.contains { $0.window === w } && w !== window }) {
                window.setFrameTopLeftPoint(front.cascadeTopLeft(from: NSPoint(x: front.frame.minX, y: front.frame.maxY)))
            }
        } else if let host, let window = tab.window, host.isVisible {
            host.addTabbedWindow(window, ordered: .above)
        }
        tab.showWindow(nil)
        tab.window?.makeKeyAndOrderFront(nil)
        // Later ⌘T tabs can join this window again.
        if separateWindow { tab.window?.tabbingMode = .preferred }
    }

    // MARK: Menu

    private func buildMenu() -> NSMenu {
        let main = NSMenu()
        let appName = "Agent CLI"

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About \(appName)", action: #selector(showAbout(_:)), keyEquivalent: "")
        appMenu.addItem(withTitle: "Check for Updates…", action: #selector(Updater.checkForUpdates(_:)),
                        keyEquivalent: "").target = Updater.shared
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Settings…", action: #selector(showSettings(_:)), keyEquivalent: ",")
        appMenu.addItem(.separator())
        let services = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
        services.submenu = NSMenu()
        NSApp.servicesMenu = services.submenu
        appMenu.addItem(services)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide \(appName)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "Hide Others",
                                         action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit \(appName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        addSubmenu(appMenu, title: appName, to: main)

        let file = NSMenu(title: "File")
        file.addItem(withTitle: "New Window…", action: #selector(newWindow(_:)), keyEquivalent: "n")
        file.addItem(withTitle: "New Tab…", action: #selector(newTab(_:)), keyEquivalent: "t")
        file.addItem(withTitle: "Restart Session", action: #selector(TabWindowController.restartSession(_:)), keyEquivalent: "r")
        file.addItem(.separator())
        file.addItem(withTitle: "Close Tab", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let closeWindow = file.addItem(withTitle: "Close Window (Keep Sessions Running)",
                                       action: #selector(hideAllWindows(_:)), keyEquivalent: "w")
        closeWindow.keyEquivalentModifierMask = [.command, .shift]
        closeWindow.target = self
        addSubmenu(file, title: "File", to: main)

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        addSubmenu(edit, title: "Edit", to: main)

        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        let next = windowMenu.addItem(withTitle: "Show Next Tab",
                                      action: #selector(NSWindow.selectNextTab(_:)), keyEquivalent: "]")
        next.keyEquivalentModifierMask = [.command, .shift]
        let prev = windowMenu.addItem(withTitle: "Show Previous Tab",
                                      action: #selector(NSWindow.selectPreviousTab(_:)), keyEquivalent: "[")
        prev.keyEquivalentModifierMask = [.command, .shift]
        windowMenu.addItem(withTitle: "Merge All Windows", action: #selector(NSWindow.mergeAllWindows(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        addSubmenu(windowMenu, title: "Window", to: main)
        NSApp.windowsMenu = windowMenu

        return main
    }

    private func addSubmenu(_ menu: NSMenu, title: String, to main: NSMenu) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        main.addItem(item)
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        let running = tabs.filter(\.isRunning).map(\.sessionLabel)
        switch running.count {
        case 0: sessionsItem?.title = "No sessions running"
        case 1: sessionsItem?.title = "1 session running: \(running[0])"
        default: sessionsItem?.title = "\(running.count) sessions running"
        }
    }
}
