import SwiftUI

// MARK: - Editable Record Side Panel
//
// Notion-style side peek: every property uses the same inline cell editors as
// the grid, and long-text notes get the markdown toolbar/editor.

struct MaestroDBRecordSidePanel: View {
    @Bindable var viewModel: MaestroDBViewModel
    @Environment(ThemeStore.self) private var theme

    @State private var row: DBRow?
    @State private var noteDraft = ""

    private var fields: [DBField] {
        guard let row else { return viewModel.fields }
        return (try? MaestroDBDatabase.shared.fields(tableID: row.tableID)) ?? viewModel.fields
    }

    private var relationData: [String: MaestroDBRelations.Context] {
        MaestroDBRelations.contexts(
            forFields: fields, database: MaestroDBDatabase.shared)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Record").font(.headline)
                Spacer()
                Button {
                    if let row { sendToAgent(row) }
                } label: {
                    Image(systemName: "sparkles")
                }
                .buttonStyle(.borderless)
                .help("Hand this record to an agent in chat")
                .disabled(row == nil)
                Button {
                    viewModel.editingRowID = nil
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .help("Close record panel")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(theme.secondaryBackground)

            Divider()

            if let row {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(MaestroDBProfileBuilder.summary(
                                for: row, fields: fields).title)
                                .font(.title3.weight(.semibold))
                            Text("All properties are editable — changes save when you leave the field.")
                                .font(.caption2)
                                .foregroundStyle(theme.chatText.opacity(0.55))
                        }

                        ForEach(fields) { field in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 4) {
                                    Image(systemName: field.type.icon)
                                        .font(.caption2)
                                        .foregroundStyle(theme.chatText.opacity(0.5))
                                    Text(field.name)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(theme.chatText.opacity(0.7))
                                }
                                MaestroDBCellView(
                                    field: field, row: row,
                                    relation: relationData[field.id],
                                    computedDisplay: MaestroDBCalculated.display(
                                        for: field, row: row,
                                        database: MaestroDBDatabase.shared)
                                ) { value in
                                    viewModel.setCell(
                                        rowID: row.id, fieldID: field.id, value: value)
                                    refreshRow()
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    theme.secondaryBackground.opacity(0.5),
                                    in: RoundedRectangle(cornerRadius: 6))
                            }
                        }

                        if let notesField = fields.first(where: { $0.type == .longText }) {
                            notesSection(notesField, row: row)
                        }

                        MaestroDBLinkedRecordsSection(row: row, viewModel: viewModel)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                ContentUnavailableView(
                    "Record Not Found",
                    systemImage: "exclamationmark.triangle",
                    description: Text("This row may have been deleted."))
            }
        }
        .background(theme.chatBackground)
        .onChange(of: viewModel.editingRowID) { _, _ in loadRow() }
        .onReceive(
            NotificationCenter.default.publisher(for: .maestroDBDidChange)
                .receive(on: DispatchQueue.main)
        ) { _ in
            if viewModel.editingRowID == nil { return }
            loadRow()
        }
        .onAppear { loadRow() }
    }

    private func loadRow() {
        guard let id = viewModel.editingRowID,
              let loaded = try? MaestroDBDatabase.shared.row(id) else {
            row = nil
            return
        }
        row = loaded
        noteDraft = fields.first(where: { $0.type == .longText })
            .map { loaded.value(for: $0.id) } ?? ""
    }

    private func sendToAgent(_ row: DBRow) {
        let summary = MaestroDBProfileBuilder.summary(for: row, fields: fields)
        var lines = [
            "Investigate this MaestroDB record using public sources only:",
            "",
            "Title: \(summary.title)",
            "Table: \(((try? MaestroDBDatabase.shared.table(row.tableID)) ?? nil)?.name ?? "Unknown")",
        ]
        if !summary.subtitle.isEmpty { lines.append("Role/Type: \(summary.subtitle)") }
        lines.append("")
        lines.append("Known properties:")
        for field in fields where !row.value(for: field.id).isEmpty {
            let value = MaestroDBCalculated.display(
                for: field, row: row, database: MaestroDBDatabase.shared)
            lines.append("- \(field.name): \(value)")
        }
        lines.append("")
        lines.append("Use OSINT tools where relevant, and record significant findings to the OSINT profile. Do not research private individuals.")
        NotificationCenter.default.post(
            name: .maestroAgentRecordPrompt,
            object: lines.joined(separator: "\n"))
    }

    private func refreshRow() {
        guard let id = viewModel.editingRowID,
              let updated = try? MaestroDBDatabase.shared.row(id) else { return }
        row = updated
    }

    private func notesSection(_ field: DBField, row: DBRow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Notes").font(.caption.weight(.semibold))
                Spacer()
                if noteDraft != row.value(for: field.id) {
                    Button("Save note") {
                        viewModel.setCell(
                            rowID: row.id, fieldID: field.id, value: noteDraft)
                        refreshRow()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
            MaestroDBNotesEditor(markdown: $noteDraft)
                .frame(minHeight: 180)
                .padding(8)
                .background(theme.secondaryBackground.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
        }
    }
}
