import SwiftUI

// MARK: - SwiftWeaver View
//
// Shell for the SwiftWeaver panel: project file rail on the left, the
// Dreamweaver-style editor filling the rest. The project rail is a folder
// browser — selecting a file loads it into the editor in place. Clean-room
// replacement for OverlayBuilderView — no overlays, no sliders, no
// fixed-canvas machinery.

struct SwiftWeaverView: View {
    @State private var store = SwiftWeaverStore.shared
    @State private var pendingSwitch: PendingSwitch?

    private enum PendingSwitch {
        case file(SwiftWeaverProjectFile)
        case newFile
        case closeProject
    }

    var body: some View {
        HStack(spacing: 0) {
            leftRail
                .frame(minWidth: 150, idealWidth: 190, maxWidth: 240)
            Divider()
            SwiftWeaverEditorView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            loadPendingFile()
        }
        .onReceive(NotificationCenter.default.publisher(for: .swiftWeaverOpenFileRequested)) { _ in
            loadPendingFile()
        }
        .alert("SwiftWeaver", isPresented: Binding(
            get: { store.alertMessage != nil },
            set: { if !$0 { store.alertMessage = nil } }
        )) {
            Button("OK") { store.alertMessage = nil }
        } message: {
            Text(store.alertMessage ?? "")
        }
        .alert("Unsaved Changes", isPresented: Binding(
            get: { pendingSwitch != nil },
            set: { if !$0 { pendingSwitch = nil } }
        ), presenting: pendingSwitch) { pending in
            Button("Save") {
                store.saveCurrentDocument { success in
                    guard success else { return }
                    performSwitch(pending)
                }
            }
            Button("Discard", role: .destructive) {
                performSwitch(pending)
            }
            Button("Cancel", role: .cancel) {
                pendingSwitch = nil
            }
        } message: { _ in
            Text("The current document has unsaved changes. Save them before switching files?")
        }
    }

    // MARK: - Pending file handling

    private func loadPendingFile() {
        guard let url = store.pendingOpenFileURL else { return }
        store.pendingOpenFileURL = nil
        let file = SwiftWeaverProjectFile(url: url, relativePath: url.lastPathComponent)
        requestSwitch(.file(file))
    }

    private func requestSwitch(_ pending: PendingSwitch) {
        if store.hasUnsavedChanges {
            pendingSwitch = pending
        } else {
            performSwitch(pending)
        }
    }

    private func performSwitch(_ pending: PendingSwitch) {
        switch pending {
        case .file(let file):
            do {
                try store.openDocument(from: file.url)
            } catch {
                store.alertMessage = "Could not open \(file.name): \(error.localizedDescription)"
            }
        case .newFile:
            do {
                let url = try store.createFileInProject()
                if let file = store.project?.files.first(where: { $0.url.path == url.path }) {
                    try store.openDocument(from: file.url)
                }
            } catch {
                store.alertMessage = "Could not create file: \(error.localizedDescription)"
            }
        case .closeProject:
            store.closeProject()
        }
        pendingSwitch = nil
    }

    // MARK: - Left rail

    private var leftRail: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                projectSection
                Divider()
                    .padding(.vertical, 6)
                templatesSection
            }
            .padding(.vertical, 6)
        }
        .background(.ultraThinMaterial)
    }

    private var projectSection: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text("PROJECT")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    Button {
                        store.createNewProject()
                    } label: {
                        Label("New Project…", systemImage: "folder.badge.plus")
                    }
                    Button {
                        store.chooseProjectFolder()
                    } label: {
                        Label("Open Folder…", systemImage: "folder")
                    }
                    Divider()
                    Button {
                        requestSwitch(.newFile)
                    } label: {
                        Label("New File in Project", systemImage: "doc.badge.plus")
                    }
                    .disabled(store.project == nil)
                    Button {
                        store.refreshProject()
                    } label: {
                        Label("Refresh File List", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(store.project == nil)
                    Divider()
                    Button {
                        requestSwitch(.closeProject)
                    } label: {
                        Label("Close Project", systemImage: "xmark")
                    }
                    .disabled(store.project == nil)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .padding(.horizontal, 10)

            if let project = store.project {
                HStack(spacing: 5) {
                    Image(systemName: "folder.fill")
                        .foregroundStyle(.tertiary)
                        .font(.caption2)
                    Text(project.name)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text("\(project.files.count)")
                        .font(.caption2)
                        .foregroundStyle(.quaternary)
                        .monospacedDigit()
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 2)
                .help(project.rootURL.path)

                ForEach(project.files) { file in
                    Button {
                        guard store.selectedFileURL != file.url else { return }
                        requestSwitch(.file(file))
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: file.name.lowercased() == "index.html"
                                  ? "doc.text.fill" : "doc.text")
                                .font(.caption2)
                                .foregroundStyle(
                                    store.selectedFileURL == file.url
                                    ? Color.accentColor : Color.secondary
                                )
                                .frame(width: 14)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(file.name)
                                    .font(.caption)
                                    .lineLimit(1)
                                if !file.folder.isEmpty {
                                    Text(file.folder)
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 0)
                            if store.selectedFileURL == file.url && store.hasUnsavedChanges {
                                Circle()
                                    .fill(Color.orange)
                                    .frame(width: 5, height: 5)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(
                            store.selectedFileURL == file.url
                            ? RoundedRectangle(cornerRadius: 4)
                                .fill(Color.accentColor.opacity(0.15))
                            : nil
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Button {
                    store.chooseProjectFolder()
                } label: {
                    Label("Open Folder…", systemImage: "folder.badge.plus")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 10)
                Text("No project open")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 10)
            }
        }
    }

    private var templatesSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("TEMPLATES")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.top, 2)
            ForEach(WebsiteTemplates.all) { tpl in
                Button {
                    store.applyWebsiteTemplate(tpl)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Image(systemName: tpl.icon)
                                .frame(width: 20)
                                .foregroundStyle(.secondary)
                            Text(tpl.name).font(.subheadline)
                            Spacer()
                        }
                        Text(tpl.description)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .lineLimit(2)
                            .padding(.leading, 28)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}
