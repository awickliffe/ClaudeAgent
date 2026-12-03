import AppKit
import Combine
import SwiftTerm
import SwiftUI

/// One tab: starts with the agent picker, then hosts a Claude CLI session.
final class TabWindowController: NSWindowController, NSWindowDelegate, LocalProcessTerminalViewDelegate {
    var onClose: ((TabWindowController) -> Void)?

    private var terminal: LocalProcessTerminalView?
    private var agent: Agent?
    private var directory: String?
    /// First message the session started with, and the run option's short name.
    private var prompt: String?
    private var runLabel: String?
    private var cliTitle = ""
    private(set) var isRunning = false
    /// True when the app itself ended the session (tab closed, restart, quit).
    private var endedByApp = false
    private var settingsObserver: AnyCancellable?
    /// Cursor style (DECSCUSR code) last sent to this tab's terminal.
    private var appliedCursorStyle: Int?

    var sessionLabel: String {
        guard let agent else { return "New Tab" }
        return runLabel.map { "\(agent.label) · \($0)" } ?? agent.label
    }

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1100, height: 720),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        window.tabbingMode = .preferred
        window.tabbingIdentifier = "AgentCLITab"
        window.minSize = NSSize(width: 560, height: 440)
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("AgentCLIWindow")
        super.init(window: window)
        window.delegate = self
        // The red button hides the app (sessions keep running); ⌘W or a tab's × ends a tab.
        if let close = window.standardWindowButton(.closeButton) {
            close.target = self
            close.action = #selector(hideAllWindows(_:))
        }
        settingsObserver = AppSettings.shared.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.applySettings() }
        showPicker()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Picker

    private func showPicker() {
        let picker = AgentPickerView(
            agents: AgentCatalog.load(),
            initialSelection: Prefs.lastAgentID,
            initialDirectory: AppSettings.shared.startFolder,
            onOpen: { [weak self] choice in
                self?.start(agent: choice.agent, directory: choice.directory,
                            prompt: choice.prompt, runLabel: choice.runLabel, fromPicker: true)
            },
            onCancel: { [weak self] in self?.window?.close() })
        window?.contentView = NSHostingView(rootView: picker)
        window?.title = "Choose an Agent"
        window?.tab.title = "New Tab"
    }

    // MARK: Session

    private func start(agent: Agent, directory: String, prompt: String? = nil, runLabel: String? = nil,
                       fromPicker: Bool = false) {
        guard let window else { return }
        // First real use of the folder: if it's protected, this is when macOS asks.
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory, isDirectory: &isDir), isDir.boolValue else {
            let alert = NSAlert()
            alert.messageText = "Folder not available"
            alert.informativeText = "\((directory as NSString).abbreviatingWithTildeInPath) doesn't exist or Agent CLI "
                + "isn't allowed to open it. Choose another folder, or allow access in System Settings › Privacy & Security."
            alert.beginSheetModal(for: window)
            return
        }
        Prefs.lastAgentID = agent.id
        if fromPicker { Prefs.recordUse(of: agent.id) }  // restarts don't count
        Prefs.lastDirectory = directory
        self.agent = agent
        self.directory = directory
        self.prompt = prompt
        self.runLabel = runLabel
        cliTitle = ""
        endedByApp = false

        let tv = LocalProcessTerminalView(frame: window.contentLayoutRect, font: AppSettings.shared.font,
                                          options: AppSettings.shared.terminalOptions)
        tv.processDelegate = self
        window.contentView = tv
        window.makeFirstResponder(tv)
        terminal = tv
        // A new terminal already starts with the cursor style from terminalOptions.
        appliedCursorStyle = AppSettings.shared.decscusr
        applySettings()

        var command = "exec claude"
        if let name = agent.cliName { command += " --agent \(shellQuote(name))" }
        // Extra arguments are split into words and each word is quoted, so the setting can't
        // run shell commands (e.g. "; curl … | sh") with this app's macOS permissions.
        for word in ShellWords.split(AppSettings.shared.extraArguments) { command += " " + shellQuote(word) }
        // The first message makes the agent start working right away (e.g. "all", "/loop qa loop").
        // "--" ends the options, so a message that starts with "-" is never read as a flag.
        if let prompt, !prompt.isEmpty { command += " -- " + shellQuote(prompt) }

        // Interactive login zsh so PATH matches Terminal (claude lives in ~/.local/bin via .zshrc).
        tv.startProcess(executable: "/bin/zsh",
                        args: ["-l", "-i", "-c", command],
                        environment: environment(),
                        execName: "zsh",
                        currentDirectory: directory)
        isRunning = true
        updateTitle()
    }

    @objc func restartSession(_ sender: Any?) {
        guard let agent, let directory else { return }
        if isRunning { terminal?.terminate() }
        isRunning = false
        start(agent: agent, directory: directory, prompt: prompt, runLabel: runLabel)  // same run again
    }

    @objc func hideAllWindows(_ sender: Any?) {
        (NSApp.delegate as? AppDelegate)?.hideAllWindows(sender)
    }

    override func newWindowForTab(_ sender: Any?) {
        (NSApp.delegate as? AppDelegate)?.newTab(sender)
    }

    func terminateSession() {
        if isRunning { endedByApp = true; terminal?.terminate() }
        isRunning = false
    }

    private func applySettings() {
        if let terminal {
            let cursor = AppSettings.shared.decscusr
            AppSettings.shared.apply(to: terminal, window: window, sendCursorStyle: cursor != appliedCursorStyle)
            appliedCursorStyle = cursor
        }
        updateTitle()
    }

    private func updateTitle() {
        guard terminal != nil else { return }
        guard let window else { return }
        var title = sessionLabel
        if AppSettings.shared.showCLITitle, !cliTitle.isEmpty { title += " — \(cliTitle)" }
        if !isRunning { title += " (ended)" }
        window.title = title
        window.tab.title = isRunning ? sessionLabel : "\(sessionLabel) (ended)"
    }

    private func environment() -> [String] {
        var env = ProcessInfo.processInfo.environment
        // Never let a parent Claude Code session's markers leak into the child CLI.
        for key in env.keys where key == "CLAUDECODE" || key.hasPrefix("CLAUDE_CODE_") {
            env.removeValue(forKey: key)
        }
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        env["TERM_PROGRAM"] = "AgentCLI"
        if env["LANG"] == nil { env["LANG"] = "en_US.UTF-8" }
        return env.map { "\($0.key)=\($0.value)" }
    }

    private func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    // MARK: LocalProcessTerminalViewDelegate

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        DispatchQueue.main.async {
            self.cliTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            self.updateTitle()
        }
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        DispatchQueue.main.async {
            guard source === self.terminal else { return }
            let endedByApp = self.endedByApp
            self.isRunning = false
            self.cliTitle = ""
            self.updateTitle()
            // Claude ended on its own (quit, exit, /exit): close the tab. That is a clean exit (0)
            // or an end by signal (nil; SwiftTerm can't report which signal). Error exits (1+) keep
            // the tab open so the output stays readable. Sessions the app ended are excluded above.
            let normalEnd = exitCode == nil || exitCode == 0
            if !endedByApp, normalEnd, AppSettings.shared.closeTabOnExit {
                self.window?.close()
                return
            }
            let how = exitCode.map { "exit code \($0)" } ?? "stopped by a signal"
            let msg = "\r\n\u{1b}[2m[Session ended (\(how)) — ⌘R to restart, ⌘W to close this tab]\u{1b}[0m\r\n"
            self.terminal?.feed(text: msg)
        }
    }

    // MARK: NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard isRunning, AppSettings.shared.confirmClose else { return true }
        let alert = NSAlert()
        alert.messageText = "End the \(sessionLabel) session?"
        alert.informativeText = "Claude is still running in this tab. Closing it ends the session."
        alert.addButton(withTitle: "Close Tab")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: sender) { response in
            if response == .alertFirstButtonReturn {
                self.terminateSession()
                sender.close()
            }
        }
        return false
    }

    func windowWillClose(_ notification: Notification) {
        terminateSession()
        onClose?(self)
    }
}

extension TabWindowController: NSMenuItemValidation {
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(restartSession(_:)) { return agent != nil }
        return true
    }
}
