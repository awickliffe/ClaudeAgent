import Foundation

/// One-time carry-over from when this app was called "Claude Agent"
/// (bundle ID com.wickliffe.ClaudeAgent): settings, agent usage counts and
/// last choices, window positions, and the cached agent run options.
enum Migration {
    private static let oldBundleID = "com.wickliffe.ClaudeAgent"
    private static let doneKey = "migratedFromClaudeAgent"

    static func run() {
        let defaults = UserDefaults.standard
        guard let newID = Bundle.main.bundleIdentifier, newID != oldBundleID,
              !defaults.bool(forKey: doneKey) else { return }

        if let old = defaults.persistentDomain(forName: oldBundleID), !old.isEmpty {
            var merged = old
            // Window frames were saved under the old autosave names.
            for (key, value) in old where key.contains("ClaudeAgent") {
                merged.removeValue(forKey: key)
                merged[key.replacingOccurrences(of: "ClaudeAgent", with: "AgentCLI")] = value
            }
            // Anything the new app already saved wins.
            for (key, value) in defaults.persistentDomain(forName: newID) ?? [:] { merged[key] = value }
            defaults.setPersistentDomain(merged, forName: newID)
        }

        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let oldDir = base.appendingPathComponent("Claude Agent", isDirectory: true)
        let newDir = base.appendingPathComponent("Agent CLI", isDirectory: true)
        if fm.fileExists(atPath: oldDir.path), !fm.fileExists(atPath: newDir.path) {
            try? fm.moveItem(at: oldDir, to: newDir)
        }

        defaults.set(true, forKey: doneKey)
    }
}
