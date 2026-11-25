import SwiftUI

// MARK: - Icon Picker
//
// Searchable icon chooser for the database page: SF Symbols by name and a
// broad emoji catalogue by keyword. Used from MaestroDBDatabasePageHeader.

struct MaestroDBIconPicker: View {
    let sfSymbols: [String]
    let emojis: [(emoji: String, name: String)]
    let onSelect: (String) -> Void

    @Environment(ThemeStore.self) private var theme
    @State private var query = ""

    private var filteredEmojis: [(emoji: String, name: String)] {
        let term = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !term.isEmpty else { return emojis }
        return emojis.filter { $0.name.localizedCaseInsensitiveContains(term) }
    }

    private var filteredSymbols: [String] {
        let term = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !term.isEmpty else { return sfSymbols }
        return sfSymbols.filter { $0.localizedCaseInsensitiveContains(term) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Search symbols or emoji…", text: $query)
                .textFieldStyle(.roundedBorder)

            if !filteredSymbols.isEmpty {
                sectionTitle("Symbols")
                iconGrid {
                    ForEach(filteredSymbols, id: \.self) { symbol in
                        Button { onSelect(symbol) } label: {
                            Image(systemName: symbol)
                                .font(.title3)
                                .frame(width: 40, height: 36)
                        }
                        .buttonStyle(.plain)
                        .help(symbol)
                    }
                }
            }

            if !filteredEmojis.isEmpty {
                sectionTitle("Emoji")
                iconGrid {
                    ForEach(filteredEmojis, id: \.emoji) { item in
                        Button { onSelect(item.emoji) } label: {
                            Text(item.emoji)
                                .font(.title2)
                                .frame(width: 40, height: 36)
                        }
                        .buttonStyle(.plain)
                        .help(item.name)
                    }
                }
            }

            if filteredSymbols.isEmpty && filteredEmojis.isEmpty {
                Text("No matches")
                    .font(.caption)
                    .foregroundStyle(theme.chatText.opacity(0.6))
            }
        }
        .padding(12)
        .background(theme.chatBackground)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(theme.chatText.opacity(0.55))
    }

    private func iconGrid<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.fixed(40), spacing: 4), count: 7),
            spacing: 4
        ) {
            content()
        }
    }
}
