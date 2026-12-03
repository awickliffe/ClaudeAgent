import AppKit
import SwiftUI

struct AgentPickerView: View {
    let agents: [Agent]
    let onOpen: (Agent, String) -> Void
    let onCancel: () -> Void

    @State private var selection: String?
    @State private var directory: String
    @FocusState private var listFocused: Bool

    init(agents: [Agent], initialSelection: String?, initialDirectory: String,
         onOpen: @escaping (Agent, String) -> Void, onCancel: @escaping () -> Void) {
        self.agents = agents
        self.onOpen = onOpen
        self.onCancel = onCancel
        let valid = agents.contains { $0.id == initialSelection } ? initialSelection : agents.first?.id
        _selection = State(initialValue: valid)
        _directory = State(initialValue: initialDirectory)
    }

    var body: some View {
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
                Text("Double-click an agent or press Return")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Open") { open(selection) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(selection == nil)
            }
        }
        .padding(28)
        .frame(minWidth: 520, idealWidth: 640, maxWidth: 720, minHeight: 420, maxHeight: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { DispatchQueue.main.async { listFocused = true } }
    }

    private func open(_ id: String?) {
        guard let id, let agent = agents.first(where: { $0.id == id }) else { return }
        onOpen(agent, directory)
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
