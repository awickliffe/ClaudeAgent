import AppKit
import Sparkle

/// Automatic updates with Sparkle.
///
/// The update feed (SUFeedURL) and the public key that update archives must be signed with
/// (SUPublicEDKey) are in Info.plist; release.sh signs each release and updates the feed.
/// Installing an update quits and relaunches the app, which goes through the usual
/// "End the running Claude sessions?" question first.
final class Updater: NSObject, SPUStandardUserDriverDelegate {
    static let shared = Updater()

    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)
    /// Whether the app was menu-bar-only before an update window had to be shown.
    private var wasHiddenFromDock = false

    var updater: SPUUpdater { controller.updater }

    /// Starts scheduled checks. Sparkle asks once, on the second launch, whether to check automatically.
    func start() {
        // A build without a feed (for example a fresh checkout run from Xcode) has nothing to check.
        guard Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil else { return }
        controller.startUpdater()
    }

    @objc func checkForUpdates(_ sender: Any?) {
        controller.checkForUpdates(sender)
    }

    var canCheckForUpdates: Bool {
        Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil && controller.updater.canCheckForUpdates
    }

    // MARK: SPUStandardUserDriverDelegate

    /// Agent CLI often runs with only its menu bar icon. Sparkle's gentle reminders let a
    /// scheduled update wait instead of popping a window over whatever you're doing.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem,
                                                   state: SPUUserUpdateState) {
        guard handleShowingUpdate else { return }
        // Without a Dock icon, the update window could open behind other apps.
        if NSApp.activationPolicy() != .regular {
            wasHiddenFromDock = true
            NSApp.setActivationPolicy(.regular)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func standardUserDriverWillFinishUpdateSession() {
        guard wasHiddenFromDock else { return }
        wasHiddenFromDock = false
        // Go back to menu-bar-only if no Agent CLI window is showing.
        let anyVisible = NSApp.windows.contains { $0.isVisible && $0.canBecomeMain }
        if !anyVisible { NSApp.setActivationPolicy(.accessory) }
    }
}

extension Updater: NSMenuItemValidation {
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        menuItem.action == #selector(checkForUpdates(_:)) ? canCheckForUpdates : true
    }
}
