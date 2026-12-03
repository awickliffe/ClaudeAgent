import AppKit
import SwiftUI

/// What the user chose to start: the agent, the folder, and optionally a first message.
struct LaunchChoice {
    let agent: Agent
    let directory: String
    /// First message sent to the agent so it starts working; nil just opens it.
    let prompt: String?
    /// Short name of the chosen run option, shown in the tab title (e.g. "All").
    let runLabel: String?
}

struct AgentPickerView: View {
    let agents: [Agent]
    let onOpen: (LaunchChoice) -> Void
    let onCancel: () -> Void

    @State private var selection: String?
    @State private var directory: String
    /// Set once an agent is chosen: shows the "How should … run?" step.
    @State private var chosen: Agent?
    @FocusState private var listFocused: Bool

    init(agents: [Agent], initialSelection: String?, initialDirectory: String,
         onOpen: @escaping (LaunchChoice) -> Void, onCancel: @escaping () -> Void) {
        self.agents = agents
        self.onOpen = onOpen
        self.onCancel = onCancel
        let valid = agents.contains { $0.id == initialSelection } ? initialSelection : agents.first?.id
        _selection = State(initialValue: valid)
        _directory = State(initialValue: initialDirectory)
    }

    var body: some View {
        if let chosen {
            RunOptionsView(agent: chosen, directory: directory,
                           onBack: { self.chosen = nil },
                           onRun: onOpen)
        } else {
            agentList
        }
    }

    private var agentList: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Which agent would you like to run?")
                        .font(.title2.weight(.semibold))
                    Text("Opens the Claude CLI in this tab using the agent you pick.")
                        .foregroundStyle(.secondary)
                }
            }

            ScrollViewReader { proxy in
                List(agents, selection: $selection) { agent in
                    AgentRow(agent: agent).tag(agent.id).id(agent.id)
                }
                .listStyle(.inset(alternatesRowBackgrounds: false))
                .focused($listFocused)
                .contextMenu(forSelectionType: String.self, menu: { _ in EmptyView() },
                             primaryAction: { ids in open(ids.first) })
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
                .onAppear {
                    if let selection { proxy.scrollTo(selection, anchor: .center) }
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "folder").foregroundStyle(.secondary)
                Text(abbreviated(directory))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(directory)
                Spacer()
                Button("Choose Folder…", action: chooseFolder)
            }

            HStack {
                Text("Double-click an agent or press Return to choose how it runs")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Next") { open(selection) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(selection == nil)
            }
        }
        .padding(28)
        .frame(minWidth: 520, idealWidth: 640, maxWidth: 720, minHeight: 420, maxHeight: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            DispatchQueue.main.async { listFocused = true }
            // Work out run options in the background so the next step is instant.
            if AppSettings.shared.useClaudeForRunOptions { AgentOptionsStore.shared.prefetch(agents) }
        }
    }

    private func open(_ id: String?) {
        guard let id, let agent = agents.first(where: { $0.id == id }) else { return }
        if agent.cliName == nil {
            // Plain Claude has no run options: open it straight away.
            onOpen(LaunchChoice(agent: agent, directory: directory, prompt: nil, runLabel: nil))
        } else {
            chosen = agent
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: directory)
        panel.prompt = "Use Folder"
        panel.message = "Folder the Claude CLI starts in"
        if panel.runModal() == .OK, let url = panel.url {
            directory = url.path
        }
    }

    private func abbreviated(_ path: String) -> String {
        (path as NSString).abbreviatingWithTildeInPath
    }
}

private struct AgentRow: View {
    let agent: Agent

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(agent.displayName).font(.headline)
                if let role = agent.role {
                    Text(role)
                        .font(.caption.monospaced())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(.quaternary, in: Capsule())
                }
            }
            if !agent.summary.isEmpty {
                Text(agent.summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Step 2: how should the chosen agent run? Options come from Claude reading the
/// agent's definition, plus "Custom instructions" and "Just open", which are always there.
private struct RunOptionsView: View {
    let agent: Agent
    let directory: String
    let onBack: () -> Void
    let onRun: (LaunchChoice) -> Void

    private enum Load { case loading, loaded([RunOption]), failed(String), off }
    private static let customID = "__custom__"
    private static let openID = "__open__"

    @State private var load: Load = .loading
    @State private var selection: String?
    @State private var inputText = ""
    @FocusState private var listFocused: Bool
    @FocusState private var inputFocused: Bool

    private var options: [RunOption] {
        if case .loaded(let o) = load { return o }
        return []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text("How should \(agent.displayName) run?")
                        .font(.title2.weight(.semibold))
                    Text(subtitle).foregroundStyle(.secondary)
                }
                Spacer()
                if case .loading = load {} else if AppSettings.shared.useClaudeForRunOptions {
                    Button { fetch(force: true) } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.borderless)
                        .help("Ask Claude to read \(agent.displayName)'s definition again")
                }
            }

            List(selection: $selection) {
                if case .loading = load {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Reading \(agent.displayName)'s options…").foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }
                if case .failed(let why) = load {
                    Label("Couldn't read \(agent.displayName)'s options: \(why)", systemImage: "exclamationmark.triangle")
                        .font(.callout).foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                }
                ForEach(options) { option in
                    OptionRow(title: option.label, detail: option.detail, prompt: option.prompt).tag(option.id)
                }
                OptionRow(title: "Custom instructions…",
                          detail: "Type your own first message for \(agent.displayName).", prompt: nil)
                    .tag(Self.customID)
                OptionRow(title: "Just open",
                          detail: "Start \(agent.displayName) and wait for you to type.", prompt: nil)
                    .tag(Self.openID)
            }
            .listStyle(.inset(alternatesRowBackgrounds: false))
            .focused($listFocused)
            .contextMenu(forSelectionType: String.self, menu: { _ in EmptyView() },
                         primaryAction: { ids in if let id = ids.first, !needsInput(id) { run(id) } })
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))

            if let label = inputLabel {
                VStack(alignment: .leading, spacing: 4) {
                    Text(label).font(.callout.weight(.medium))
                    if selection == Self.customID {
                        TextEditor(text: $inputText)
                            .font(.body)
                            .frame(height: 64)
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
                            .focused($inputFocused)
                    } else {
                        TextField(label, text: $inputText)
                            .textFieldStyle(.roundedBorder)
                            .focused($inputFocused)
                            .onSubmit { if canRun { run(selection) } }
                    }
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "folder").foregroundStyle(.secondary)
                Text((directory as NSString).abbreviatingWithTildeInPath)
                    .lineLimit(1).truncationMode(.middle)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Back", action: onBack)
                    .keyboardShortcut(.cancelAction)
                Button("Run") { run(selection) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canRun)
            }
        }
        .padding(28)
        .frame(minWidth: 520, idealWidth: 640, maxWidth: 720, minHeight: 420, maxHeight: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { fetch(force: false) }
        .onChange(of: selection) { id in
            inputText = ""
            if let id, needsInput(id) { DispatchQueue.main.async { inputFocused = true } }
        }
    }

    private var subtitle: String {
        switch load {
        case .loading: return "Claude is reading \(agent.displayName)'s definition."
        case .loaded: return "Options read from \(agent.displayName)'s definition by Claude."
        case .failed: return "You can still give your own instructions or just open it."
        case .off: return "Give your own instructions or just open it."
        }
    }

    private func needsInput(_ id: String) -> Bool {
        id == Self.customID || options.first(where: { $0.id == id })?.needsInput == true
    }

    private var inputLabel: String? {
        guard let id = selection else { return nil }
        if id == Self.customID { return "What should \(agent.displayName) do?" }
        guard let o = options.first(where: { $0.id == id }), o.needsInput else { return nil }
        return o.input.isEmpty ? "Details" : o.input
    }

    private var canRun: Bool {
        guard let id = selection else { return false }
        if needsInput(id) { return !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return true
    }

    private func fetch(force: Bool) {
        guard AppSettings.shared.useClaudeForRunOptions else {
            load = .off
            if selection == nil { selection = Self.openID }
            return
        }
        if !force, let cached = AgentOptionsStore.shared.cachedOptions(for: agent) {
            apply(cached)
            return
        }
        load = .loading
        AgentOptionsStore.shared.options(for: agent, forceRefresh: force) { result in
            switch result {
            case .success(let opts): apply(opts)
            case .failure(let error):
                load = .failed(error.localizedDescription)
                if selection == nil { selection = Self.openID }
            }
        }
    }

    private func apply(_ opts: [RunOption]) {
        load = .loaded(opts)
        let last = AgentOptionsStore.shared.lastOptionID(for: agent)
        let ids = opts.map(\.id) + [Self.customID, Self.openID]
        if let current = selection, ids.contains(current) { return }
        selection = (last.flatMap { ids.contains($0) ? $0 : nil }) ?? opts.first?.id ?? Self.openID
        DispatchQueue.main.async { listFocused = true }
    }

    private func run(_ id: String?) {
        guard let id, canRun else { return }
        AgentOptionsStore.shared.rememberOption(id, for: agent)
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        switch id {
        case Self.openID:
            onRun(LaunchChoice(agent: agent, directory: directory, prompt: nil, runLabel: nil))
        case Self.customID:
            onRun(LaunchChoice(agent: agent, directory: directory, prompt: text, runLabel: "Custom"))
        default:
            guard let o = options.first(where: { $0.id == id }) else { return }
            onRun(LaunchChoice(agent: agent, directory: directory,
                               prompt: o.resolvedPrompt(with: text), runLabel: o.label))
        }
    }
}

private struct OptionRow: View {
    let title: String
    let detail: String
    let prompt: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(title).font(.headline)
                if let prompt {
                    Text(prompt.replacingOccurrences(of: "{input}", with: "…"))
                        .font(.caption.monospaced())
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(.quaternary, in: Capsule())
                }
            }
            if !detail.isEmpty {
                Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}
