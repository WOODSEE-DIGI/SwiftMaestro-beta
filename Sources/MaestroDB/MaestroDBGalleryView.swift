import SwiftUI

// MARK: - Gallery View
//
// Notion-style card grid: each row is a card showing its title, a subtitle,
// select badges and a couple of key fields. Click opens the editable side panel.

struct MaestroDBGalleryView: View {
    @Bindable var viewModel: MaestroDBViewModel
    @Environment(ThemeStore.self) private var theme

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: 230), spacing: 14)]
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                ForEach(viewModel.rows) { row in
                    card(row)
                }
                if viewModel.rows.isEmpty {
                    Text("No rows match this view")
                        .font(.caption)
                        .foregroundStyle(theme.chatText.opacity(0.6))
                        .padding(.top, 30)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(theme.chatBackground)
    }

    private func card(_ row: DBRow) -> some View {
        let summary = MaestroDBProfileBuilder.summary(for: row, fields: viewModel.fields)
        let badges = viewModel.visibleFields.compactMap { field -> String? in
            switch field.type {
            case .select:
                let value = row.value(for: field.id)
                return value.isEmpty ? nil : value
            case .multiSelect:
                let values = row.multiValues(for: field.id)
                return values.isEmpty ? nil : values.joined(separator: ", ")
            default:
                return nil
            }
        }
        let details = viewModel.visibleFields.filter {
            [.date, .number, .url, .email, .phone].contains($0.type)
                && !row.value(for: $0.id).isEmpty
        }.prefix(3)

        return Button {
            viewModel.editingRowID = row.id
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(theme.accent.opacity(0.16))
                        Text(summary.title.isEmpty ? "?" : String(summary.title.prefix(1)).uppercased())
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(theme.accent)
                    }
                    .frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(summary.title.isEmpty ? "Untitled record" : summary.title)
                            .font(.callout.weight(.semibold))
                            .lineLimit(2)
                        if !summary.subtitle.isEmpty {
                            Text(summary.subtitle)
                                .font(.caption)
                                .foregroundStyle(theme.chatText.opacity(0.65))
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                if !badges.isEmpty {
                    FlowLayout(spacing: 5) {
                        ForEach(badges.prefix(3), id: \.self) { badge in
                            Text(badge)
                                .font(.caption2)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(theme.accent.opacity(0.14), in: Capsule())
                                .foregroundStyle(theme.accent)
                        }
                    }
                }
                if !details.isEmpty {
                    Divider().opacity(0.5)
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(details), id: \.id) { field in
                            HStack(spacing: 5) {
                                Image(systemName: field.type.icon)
                                    .font(.caption2)
                                    .foregroundStyle(theme.chatText.opacity(0.45))
                                Text(field.name + ": ")
                                    .font(.caption2)
                                    .foregroundStyle(theme.chatText.opacity(0.55))
                                Text(row.display(for: field))
                                    .font(.caption2)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.secondaryBackground.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .stroke(viewModel.editingRowID == row.id
                            ? theme.accent.opacity(0.5) : theme.chatText.opacity(0.08),
                            lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
