import SwiftUI

// MARK: - Linked Records Section
//
// The record-panel equivalent of Notion's linked databases: records in other
// tables that point at this one, plus records this one points at. Tapping a
// linked record opens it in the same side panel.

struct MaestroDBLinkedRecordsSection: View {
    let row: DBRow
    @Bindable var viewModel: MaestroDBViewModel
    @Environment(ThemeStore.self) private var theme

    private let database = MaestroDBDatabase.shared

    private struct LinkGroup: Identifiable {
        let id: String
        let title: String
        let rows: [(row: DBRow, table: DBTable, fields: [DBField])]
    }

    private var groups: [LinkGroup] {
        var result: [LinkGroup] = []
        guard let table = try? database.table(row.tableID) else { return result }

        // Reverse: other tables' relation fields pointing at this table.
        for otherTable in (try? database.tables(baseID: table.baseID)) ?? [] {
            let otherFields = (try? database.fields(tableID: otherTable.id)) ?? []
            let linkingFields = otherFields.filter {
                $0.type == .relation && $0.config["table"] == row.tableID
            }
            guard !linkingFields.isEmpty else { continue }
            let otherRows = (try? database.rows(tableID: otherTable.id)) ?? []
            for field in linkingFields {
                let matches = otherRows.filter { $0.value(for: field.id) == row.id }
                guard !matches.isEmpty else { continue }
                result.append(LinkGroup(
                    id: "reverse|\(otherTable.id)|\(field.id)",
                    title: "\(otherTable.name) · \(field.name)",
                    rows: matches.map { ($0, otherTable, otherFields) }))
            }
        }

        // Forward: this row's relation fields pointing at another table.
        let ownFields = (try? database.fields(tableID: row.tableID)) ?? []
        for field in ownFields where field.type == .relation {
            let linkedID = row.value(for: field.id)
            guard !linkedID.isEmpty,
                  let targetTableID = field.config["table"],
                  let targetTable = try? database.table(targetTableID),
                  let linkedRow = try? database.row(linkedID),
                  linkedRow.tableID == targetTableID else { continue }
            let targetFields = (try? database.fields(tableID: targetTableID)) ?? []
            result.append(LinkGroup(
                id: "forward|\(field.id)",
                title: "\(field.name) · \(targetTable.name)",
                rows: [(linkedRow, targetTable, targetFields)]))
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !groups.isEmpty {
                Text("LINKED RECORDS")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(theme.chatText.opacity(0.55))
            }
            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 5) {
                    Text(group.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.accent)
                    ForEach(group.rows, id: \.row.id) { item in
                        Button {
                            viewModel.editingRowID = item.row.id
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.triangle.branch")
                                    .font(.caption2)
                                    .foregroundStyle(theme.accent.opacity(0.7))
                                Text(MaestroDBRelations.title(
                                    for: item.row, fields: item.fields))
                                    .font(.caption)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundStyle(theme.chatText.opacity(0.4))
                            }
                            .padding(7)
                            .background(
                                theme.secondaryBackground.opacity(0.6),
                                in: RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
