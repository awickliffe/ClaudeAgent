import AppKit

/// Who is signed in to the Claude CLI, from `claude auth status --json`.
struct ClaudeAccount {
    var loggedIn = false
    var email: String?
    var name: String?
    var organization: String?
    var plan: String?
    var authMethod: String?

    static func fetch() -> ClaudeAccount {
        var account = ClaudeAccount()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-l", "-i", "-c", "claude auth status --json"]
        p.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        var env = ProcessInfo.processInfo.environment
        for key in env.keys where key == "CLAUDECODE" || key.hasPrefix("CLAUDE_CODE_") { env.removeValue(forKey: key) }
        p.environment = env
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return account }

        // Don't let a stuck CLI hang the About box.
        let deadline = DispatchTime.now() + 8
        DispatchQueue.global().asyncAfter(deadline: deadline) { if p.isRunning { p.terminate() } }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()

        // Output may have shell noise before the JSON.
        guard let text = String(data: data, encoding: .utf8),
              let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"),
              let json = try? JSONSerialization.jsonObject(with: Data(text[start...end].utf8)) as? [String: Any]
        else { return account }

        account.loggedIn = json["loggedIn"] as? Bool ?? false
        account.email = json["email"] as? String
        account.organization = json["orgName"] as? String
        account.plan = (json["subscriptionType"] as? String) ?? (json["planTier"] as? String)
        account.authMethod = json["authMethod"] as? String
        account.name = displayNameFromConfig()
        return account
    }

    /// The CLI's JSON has no display name; the CLI's own config does.
    private static func displayNameFromConfig() -> String? {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude.json")
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = json["oauthAccount"] as? [String: Any] else { return nil }
        let name = (oauth["fullName"] as? String) ?? (oauth["displayName"] as? String)
        return (name?.isEmpty ?? true) ? nil : name
    }
}

enum AboutPanel {
    static func show() {
        DispatchQueue.global(qos: .userInitiated).async {
            let account = ClaudeAccount.fetch()
            DispatchQueue.main.async {
                NSApp.activate(ignoringOtherApps: true)
                NSApp.orderFrontStandardAboutPanel(options: [
                    .credits: credits(for: account),
                    .applicationName: "Claude Agent",
                ])
            }
        }
    }

    private static func credits(for account: ClaudeAccount) -> NSAttributedString {
        let center = NSMutableParagraphStyle()
        center.alignment = .center
        center.paragraphSpacing = 2
        let label: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: center]
        let value: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.labelColor, .paragraphStyle: center]
        let detail: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor, .paragraphStyle: center]

        let s = NSMutableAttributedString()
        if account.loggedIn {
            s.append(NSAttributedString(string: "Signed in to Claude as\n", attributes: label))
            let primary = account.name ?? account.email ?? "Unknown user"
            s.append(NSAttributedString(string: primary + "\n", attributes: value))
            var lines: [String] = []
            if account.name != nil, let email = account.email { lines.append(email) }
            let orgPlan = [account.organization, account.plan.map { $0.capitalized }].compactMap { $0 }
            if !orgPlan.isEmpty { lines.append(orgPlan.joined(separator: " · ")) }
            if !lines.isEmpty { s.append(NSAttributedString(string: lines.joined(separator: "\n") + "\n", attributes: detail)) }
        } else {
            s.append(NSAttributedString(string: "Not signed in to Claude\n", attributes: value))
            s.append(NSAttributedString(string: "Run `claude auth login` in a tab to sign in.\n", attributes: detail))
        }
        s.append(NSAttributedString(string: "\nMac user: \(NSFullUserName()) (\(NSUserName()))", attributes: label))
        let small: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.tertiaryLabelColor, .paragraphStyle: center]
        s.append(NSAttributedString(string: "\n\n" + BundledFonts.notice, attributes: small))
        return s
    }
}
