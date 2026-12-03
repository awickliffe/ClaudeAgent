import Foundation

/// One choice in the agent picker.
struct Agent: Identifiable, Hashable {
    /// Stable id used for selection and to remember the last choice.
    let id: String
    /// Value passed to `claude --agent`. `nil` runs plain Claude.
    let cliName: String?
    /// Friendly name, e.g. "Moriarty".
    let displayName: String
    /// Short role shown in parentheses, e.g. "qa".
    let role: String?
    let summary: String
    /// The agent's definition file, and for an alias the base agent's file it points to.
    var fileURL: URL? = nil
    var baseFileURL: URL? = nil

    var label: String {
        if let role { return "\(displayName) (\(role))" }
        return displayName
    }

    static let plainClaude = Agent(
        id: "__plain__",
        cliName: nil,
        displayName: "Claude",
        role: nil,
        summary: "A plain Claude Code session with your default settings, no agent."
    )
}

/// Reads agents from ~/.claude/agents/*.md (the same files `claude --agent` uses).
enum AgentCatalog {
    static var agentsDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/agents", isDirectory: true)
    }

    static func load() -> [Agent] {
        struct Entry { let name: String; let description: String; let fileBase: String; let url: URL }

        let files = (try? FileManager.default.contentsOfDirectory(
            at: agentsDirectory, includingPropertiesForKeys: nil)) ?? []

        // Dedupe by agent name; prefer the file whose name matches the agent name.
        var byName: [String: Entry] = [:]
        for url in files where url.pathExtension.lowercased() == "md" {
            guard let text = try? String(contentsOf: url, encoding: .utf8),
                  let fm = frontMatter(text),
                  let name = fm["name"], !name.isEmpty else { continue }
            let entry = Entry(name: name,
                              description: fm["description"] ?? "",
                              fileBase: url.deletingPathExtension().lastPathComponent,
                              url: url)
            if let existing = byName[name],
               existing.fileBase.lowercased() == name.lowercased() { continue }
            byName[name] = entry
        }

        // "Alias for the qa agent (display name moriarty). <rest>"
        let aliasPattern = try! NSRegularExpression(
            pattern: #"^Alias for the ([\w:-]+) agent \(display name ([^)]+)\)\.?\s*(.*)$"#,
            options: [.dotMatchesLineSeparators])

        var aliasTargets = Set<String>()
        var agents: [Agent] = []
        for entry in byName.values {
            let d = entry.description
            let range = NSRange(d.startIndex..., in: d)
            if let m = aliasPattern.firstMatch(in: d, range: range),
               let target = Range(m.range(at: 1), in: d),
               let display = Range(m.range(at: 2), in: d),
               let rest = Range(m.range(at: 3), in: d) {
                aliasTargets.insert(String(d[target]))
                agents.append(Agent(id: entry.name,
                                    cliName: entry.name,
                                    displayName: capitalized(String(d[display])),
                                    role: String(d[target]),
                                    summary: String(d[rest]),
                                    fileURL: entry.url,
                                    baseFileURL: byName[String(d[target])]?.url))
            } else {
                agents.append(Agent(id: entry.name,
                                    cliName: entry.name,
                                    displayName: capitalized(entry.name),
                                    role: nil,
                                    summary: d,
                                    fileURL: entry.url))
            }
        }

        // Base agents that have a named alias (qa -> Moriarty) are shown once, by name.
        agents.removeAll { $0.role == nil && aliasTargets.contains($0.id) }
        // Most-used agents first (by sessions started from the picker), then the rest A–Z.
        let uses = Prefs.agentUseCounts
        agents.sort { a, b in
            let ua = uses[a.id] ?? 0, ub = uses[b.id] ?? 0
            if ua != ub { return ua > ub }
            return a.displayName.localizedCaseInsensitiveCompare(b.displayName) == .orderedAscending
        }
        return [Agent.plainClaude] + agents
    }

    private static func capitalized(_ s: String) -> String {
        guard let first = s.first else { return s }
        return first.uppercased() + s.dropFirst()
    }

    /// Minimal YAML front matter reader: top-level `key: value` pairs, including block values
    /// written as `key: |` (lines kept) or `key: >` (lines folded into one), and plain values
    /// continued on indented lines.
    private static func frontMatter(_ text: String) -> [String: String]? {
        let lines = text.components(separatedBy: .newlines)
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return nil }
        let body = Array(lines.dropFirst().prefix { $0.trimmingCharacters(in: .whitespaces) != "---" })

        var result: [String: String] = [:]
        var i = 0
        while i < body.count {
            let line = body[i]
            i += 1
            guard let colon = line.firstIndex(of: ":"),
                  !line.hasPrefix(" "), !line.hasPrefix("\t") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces)
            var value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)

            // Indented lines (and blank lines between them) that follow belong to this key.
            var continuation: [String] = []
            while i < body.count,
                  body[i].hasPrefix(" ") || body[i].hasPrefix("\t") || body[i].trimmingCharacters(in: .whitespaces).isEmpty {
                continuation.append(body[i].trimmingCharacters(in: .whitespaces))
                i += 1
            }
            while continuation.last?.isEmpty == true { continuation.removeLast() }

            if let style = value.first, style == "|" || style == ">", value.count <= 2 {
                // Block scalar: "|" keeps line breaks, ">" folds lines into spaces.
                value = style == "|"
                    ? continuation.joined(separator: "\n")
                    : continuation.split(separator: "", omittingEmptySubsequences: true)
                        .map { $0.joined(separator: " ") }.joined(separator: "\n")
            } else {
                if !continuation.isEmpty {
                    value = ([value] + continuation.filter { !$0.isEmpty }).joined(separator: " ")
                }
                if value.count >= 2,
                   let f = value.first, let l = value.last,
                   (f == "\"" && l == "\"") || (f == "'" && l == "'") {
                    value = String(value.dropFirst().dropLast())
                }
            }
            result[key] = value
        }
        return result
    }
}

enum Prefs {
    private static let agentKey = "lastAgentID"
    private static let useCountsKey = "agentUseCounts"

    /// How many sessions each agent has been started with, keyed by agent id.
    static var agentUseCounts: [String: Int] {
        (UserDefaults.standard.dictionary(forKey: useCountsKey) as? [String: Int]) ?? [:]
    }

    static func recordUse(of agentID: String) {
        var counts = agentUseCounts
        counts[agentID, default: 0] += 1
        UserDefaults.standard.set(counts, forKey: useCountsKey)
    }
    private static let dirKey = "lastDirectory"

    static var lastAgentID: String? {
        get { UserDefaults.standard.string(forKey: agentKey) }
        set { UserDefaults.standard.set(newValue, forKey: agentKey) }
    }

    static var lastDirectory: String {
        // Don't check the folder here: looking inside a protected folder (Documents, Desktop…)
        // makes macOS ask for access. It's checked only when a session actually starts.
        get {
            UserDefaults.standard.string(forKey: dirKey)
                ?? FileManager.default.homeDirectoryForCurrentUser.path
        }
        set { UserDefaults.standard.set(newValue, forKey: dirKey) }
    }
}
