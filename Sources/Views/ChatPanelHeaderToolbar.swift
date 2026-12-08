import SwiftUI

/// Header toolbar for an agent chat panel: Plans, Todo, Open in Window,
/// Inbox, Clear Chat. Lives in the panel header (not the window title bar)
/// so it stays visible when the chat is docked in the workspace grid.
struct ChatPanelHeaderToolbar: View {
    let agentID: UUID
    /// The exact view-model the visible ChatView holds. Passing it in prevents
    /// a restored window (keyed by a persisted agent UUID) from clearing a
    /// freshly minted cache instance instead of the conversation on screen.
    var chatViewModel: ChatViewModel? = nil

    @Environment(WorkspaceStore.self) private var workspace
    @Environment(AgentMessageStore.self) private var messageStore
    @Environment(PlanStore.self) private var planStore
    @Environment(MacroStore.self) private var macroStore
    @Environment(\.openWindow) private var openWindow
    @State private var layout = WorkspaceLayoutState.shared
    @Environment(PanelLayoutState.self) private var panelLayout
    @State private var showingMessages = false
    @State private var showingClearChatConfirm = false
    @State private var showingNewPlan = false

    private var agent: AgentRecord? {
        workspace.agent(id: agentID)
    }

    private var hasMacros: Bool {
        guard let agent else { return false }
        return !macroStore.macros(for: agent.kind).isEmpty
    }

    var body: some View {
        HStack(spacing: 6) {
            // Plans toggle — show/hide the Plans side panel
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    panelLayout.toggleVisibility(.plans)
                }
            } label: {
                Image(systemName: panelLayout.hiddenPanels.contains(.plans)
                    ? "list.bullet.rectangle" : "list.bullet.rectangle.fill")
            }
            .help(panelLayout.hiddenPanels.contains(.plans)
                ? "Show Plans panel" : "Hide Plans panel")

            // New plan — create a plan manually without asking the agent
            Button {
                showingNewPlan = true
            } label: {
                Image(systemName: "doc.badge.plus")
            }
            .buttonStyle(.plain)
            .help("Create a new plan")
            .sheet(isPresented: $showingNewPlan) {
                NewPlanSheet(
                    agentId: agentID,
                    projects: newPlanScopeProjects,
                    defaultProjectName: defaultProjectName
                )
                .environment(planStore)
            }

            // Macros toggle — show/hide the Macros side panel.
            // Available for any agent that has macros scoped to its kind.
            if hasMacros {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        panelLayout.toggleVisibility(.macros)
                    }
                } label: {
                    Image(systemName: panelLayout.hiddenPanels.contains(.macros)
                        ? "button.programmable" : "button.programmable.fill")
                }
                .help(panelLayout.hiddenPanels.contains(.macros)
                    ? "Show Macros panel" : "Hide Macros panel")
            }

            Button {
                floatOrFocus()
            } label: {
                Image(systemName: "macwindow.on.rectangle")
            }
            .help("Open this agent's chat in a floating window")

            Button { showingMessages = true } label: {
                let unread = messageStore.unreadCount(for: agentID)
                Image(systemName: unread > 0 ? "tray.full.fill" : "tray")
                    .overlay(alignment: .topTrailing) {
                        if unread > 0 {
                            Text("\(unread)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 3).padding(.vertical, 1)
                                .background(Capsule().fill(.red))
                                .offset(x: 8, y: -7)
                        }
                    }
            }
            .help("Inbox")

            Button(role: .destructive) { showingClearChatConfirm = true } label: {
                Image(systemName: "trash")
            }
            .help("Clear this agent's conversation and start fresh")
        }
        .buttonStyle(.plain)
        .font(.caption)
        .confirmationDialog(
            "Clear this conversation?",
            isPresented: $showingClearChatConfirm,
            titleVisibility: .visible
        ) {
            Button("Clear Chat", role: .destructive) { clearChat() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes \(agentName)'s chat history. Project memory, plans, and tasks are untouched.")
        }
        .sheet(isPresented: $showingMessages) {
            MessagesSheet(agentId: agentID, agentName: agentName)
                .environment(messageStore)
        }
    }

    private var agentName: String {
        agent?.name ?? "Agent"
    }

    /// Project names selectable as plan scopes in the new-plan sheet: Maestro
    /// sees workspace projects; project agents see only their own project.
    /// Keeping the list short avoids the confusing horizontal scope picker.
    private var newPlanScopeProjects: [String] {
        guard let agent else { return [] }
        return agent.kind == .navigator
            ? workspace.visibleProjects.map(\.name)
            : (workspace.projectName(for: agent).map { [$0] } ?? [])
    }

    private var defaultProjectName: String? {
        guard let agent, agent.kind != .navigator else { return nil }
        return workspace.projectName(for: agent)
    }

    /// Open this agent's chat in a tracked floating workspace panel, or bring
    /// the existing floating panel to the front. This keeps the sidebar's
    /// "open" indicator and the focus notification in sync, instead of opening
    /// an untracked `AgentChatWindow` that the sidebar can't find later.
    private func floatOrFocus() {
        let kind = WorkspacePanelKind.agentChat(agentID)
        if layout.isOpen(kind) {
            // Front an existing window; `openWindow` below is the reliable
            // fallback when the notification arrives before the window exists.
            NotificationCenter.default.post(name: .bringWorkspacePanelToFront, object: kind)
        } else {
            layout.open(kind)
        }
        openWindow(id: "workspace-panel-window", value: WorkspacePanelWindowID(kind: kind))
    }

    private func clearChat() {
        // Clear by ID unconditionally: previously this guarded on the agent
        // record existing, so a panel whose agent lookup failed (stale layout
        // tile, unpersisted agent, or an agent restored differently after
        // relaunch) silently did NOTHING — the dialog dismissed and the chat
        // stayed. Clear by ID instead: drop the cached view-model (the panel
        // re-creates a fresh one on next render) and remove any persisted
        // history file for the same id.
        ChatViewModelCache.shared.invalidateHistory(for: agentID)
        ChatHistoryStore.clear(agentId: agentID)
        // Prefer the VM supplied by the hosting window — it is the instance
        // bound to the visible @StateObject, whatever ID the saved tile used.
        let vm = chatViewModel ?? ChatViewModelCache.shared.existingViewModel(for: agentID)
        if let vm {
            NSLog("[CLEARCHAT] clearing \(vm.agent.name) (\(agentID)) — \(vm.messages.count) messages before clear")
            vm.clearChat()
        } else if let agent = workspace.agent(id: agentID) {
            let fresh = ChatViewModelCache.shared.viewModel(
                for: agent, projectName: workspace.projectName(for: agent))
            NSLog("[CLEARCHAT] clearing cached VM for \(agent.name) (\(agentID)) — \(fresh.messages.count) messages")
            fresh.clearChat()
        } else {
            NSLog("[CLEARCHAT] agent \(agentID) not found in workspace — cleared history file and dropped cached VM only")
            ChatViewModelCache.shared.drop(agentID)
        }
    }
}
