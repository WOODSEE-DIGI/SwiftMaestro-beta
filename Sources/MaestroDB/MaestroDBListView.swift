import SwiftUI

// MARK: - List View
//
// A minimal, grouped layout for scanning many records quickly. Groups and
// sub-groups come from the active saved view.

struct MaestroDBListView: View {
    @Bindable var viewModel: MaestroDBViewModel
    @Environment(ThemeStore.self) private var theme
    @State private var collapsed: Set<String> = []

    private var groups: [MaestroDBRowGroup] {
        MaestroDBGrouping.groups(
            rows: viewModel.rows,
            fields: viewModel.fields,
            groupFieldID: viewModel.activeView?.groupFieldID,
            subGroupFieldID: viewModel.activeView?.subGroupFieldID)
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(groups) { group in
                    if groups.count == 1, group.id == "all" {
                        ForEach(group.rows) { row in rowCard(row) }
                    } else {
                        DisclosureGroup(
                            isExpanded: Binding(
                                get: { !collapsed.contains(group.id) },
                                set: { expanded in
                                    if expanded { collapsed.remove(group.id) }
                                    else { collapsed.insert(group.id) }
                                }
                            )
                        ) {
                            VStack(spacing: 4) {
                                ForEach(group.rows) { row in rowCard(row) }
                            }
                            .padding(.top, 4)
                        } label: {
                            HStack {
                                Text(group.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(theme.accent)
                                Text("\(group.rows.count)")
                                    .font(.caption2)
                                    .foregroundStyle(theme.chatText.opacity(0.5))
                            }
                        }
                    }
                }
                if viewModel.rows.isEmpty {
                    Text("No rows match this view")
                        .font(.caption)
                        .foregroundStyle(theme.chatText.opacity(0.6))
                        .padding(.top, 30)
                }
            }
            .padding(14)
            .frame(maxWidth: 760, alignment: .leading)
        }
        .background(theme.chatBackground)
    }

    private func rowCard(_ row: DBRow) -> some View {
        let summary = MaestroDBProfileBuilder.summary(for: row, fields: viewModel.fields)
        let details = viewModel.visibleFields.filter {
            $0.type != .longText && !row.value(for: $0.id).isEmpty
        }.prefix(5)
        return Button {
            viewModel.editingRowID = row.id
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "doc.text")
                    .foregroundStyle(theme.accent.opacity(0.8))
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 3) {
                    Text(summary.title.isEmpty ? "Untitled record" : summary.title)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    if !summary.subtitle.isEmpty {
                        Text(summary.subtitle)
                            .font(.caption)
                            .foregroundStyle(theme.chatText.opacity(0.6))
                            .lineLimit(1)
                    }
                    HStack(spacing: 12) {
                        ForEach(Array(details), id: \.id) { field in
                            HStack(spacing: 3) {
                                Image(systemName: field.type.icon)
                                    .font(.caption2)
                                    .foregroundStyle(theme.chatText.opacity(0.4))
                                Text(row.display(for: field))
                                    .font(.caption2)
                                    .foregroundStyle(theme.chatText.opacity(0.6))
                                    .lineLimit(1)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(theme.chatText.opacity(0.4))
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.secondaryBackground.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
