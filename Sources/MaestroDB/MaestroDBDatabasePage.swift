import SwiftUI
import AppKit

// MARK: - Database Page Header
//
// The Notion-like shell for MaestroDB: cover, icon, breadcrumb, editable
// description and a saved-view bar with filters. Sits above the existing
// grid/board/gallery/calendar/profile content.

struct MaestroDBDatabasePageHeader: View {
    @Bindable var viewModel: MaestroDBViewModel
    @Environment(ThemeStore.self) private var theme
    @State private var iconPickerPresented = false

    private var tableID: String? { viewModel.selectedTableID }
    private var appearance: MaestroDBTableAppearance {
        guard let tableID else { return MaestroDBTableAppearance() }
        return MaestroDBViewStore.shared.appearance(for: tableID)
    }

    private var tableName: String {
        viewModel.tables.first { $0.id == viewModel.selectedTableID }?.name ?? "Table"
    }

    private var baseName: String {
        viewModel.bases.first { $0.id == viewModel.selectedBaseID }?.name ?? "Base"
    }

    var body: some View {
        VStack(spacing: 0) {
            cover
            HStack(alignment: .lastTextBaseline, spacing: 12) {
                iconMenu
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(baseName).font(.caption).foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
                        Text(tableName).font(.caption.weight(.semibold)).foregroundStyle(theme.accent)
                    }
                    if let tableID {
                        TextField(
                            "Add a description…",
                            text: Binding(
                                get: { MaestroDBViewStore.shared.appearance(for: tableID).description },
                                set: {
                                    var appearance = MaestroDBViewStore.shared.appearance(for: tableID)
                                    appearance.description = $0
                                    MaestroDBViewStore.shared.setAppearance(appearance, for: tableID)
                                }
                            )
                        )
                        .textFieldStyle(.plain)
                        .font(.callout)
                        .foregroundStyle(theme.chatText.opacity(0.75))
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            Divider()
            MaestroDBViewBar(viewModel: viewModel)
        }
    }

    private var cover: some View {
        ZStack(alignment: .trailing) {
            if let path = appearance.coverImagePath,
               let image = NSImage(contentsOfFile: path) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 64)
                    .clipped()
            } else {
                Rectangle()
                    .fill(Self.coverGradient(appearance.cover, accent: theme.accent))
                    .frame(height: 64)
            }
            Menu {
                Button("Choose Image…") { chooseCoverImage() }
                if appearance.coverImagePath != nil {
                    Button("Remove Image") {
                        guard let tableID else { return }
                        var updated = appearance
                        updated.coverImagePath = nil
                        MaestroDBViewStore.shared.setAppearance(updated, for: tableID)
                    }
                }
                Divider()
                ForEach(Self.coverNames, id: \.self) { name in
                        Button {
                            guard let tableID else { return }
                            var updated = appearance
                            updated.cover = name
                            MaestroDBViewStore.shared.setAppearance(updated, for: tableID)
                        } label: {
                            Label(name.capitalized, systemImage: appearance.cover == name
                                  ? "checkmark" : "paintbrush")
                        }
                    }
                } label: {
                    Image(systemName: "paintbrush")
                        .font(.caption)
                        .padding(8)
                        .foregroundStyle(.white)
                        .background(.black.opacity(0.25), in: Circle())
                }
                .menuStyle(.borderlessButton)
                .padding(.trailing, 12)
                .help("Change cover")
            }
    }

    private func chooseCoverImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose a cover image"
        guard panel.runModal() == .OK, let url = panel.url, let tableID else { return }
        var updated = appearance
        updated.coverImagePath = url.path
        MaestroDBViewStore.shared.setAppearance(updated, for: tableID)
    }

    private var iconMenu: some View {
        Button {
            iconPickerPresented = true
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(theme.secondaryBackground)
                iconGlyph
            }
            .frame(width: 48, height: 48)
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .stroke(theme.chatText.opacity(0.15), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .help("Change database icon")
        .popover(isPresented: $iconPickerPresented, arrowEdge: .bottom) {
            MaestroDBIconPicker(
                sfSymbols: Self.iconNames,
                emojis: Self.emojiCatalog,
                onSelect: { setIcon($0); iconPickerPresented = false }
            )
            .frame(width: 360, height: 380)
        }
    }

    private func setIcon(_ value: String) {
        guard let tableID else { return }
        var updated = appearance
        updated.icon = value
        MaestroDBViewStore.shared.setAppearance(updated, for: tableID)
    }

    @ViewBuilder
    private var iconGlyph: some View {
        if let scalar = appearance.icon.unicodeScalars.first,
           scalar.value > 0x1F000 {
            Text(appearance.icon).font(.system(size: 26))
        } else {
            Image(systemName: appearance.icon)
                .font(.system(size: 24))
                .foregroundStyle(theme.accent)
        }
    }

    static let iconNames = [
        "tablecells", "building.columns", "folder", "person.3", "globe",
        "chart.bar", "bookmark", "star", "flag", "doc.text", "shield", "network"
    ]
    static let emojiCatalog: [(emoji: String, name: String)] = [
        ("🏛️", "building government parliament capital"), ("🗳️", "vote election ballot"),
        ("👥", "people group team community"), ("📊", "chart data statistics"),
        ("🌍", "world globe earth global"), ("⚖️", "law justice legal court"),
        ("📄", "document page file"), ("🔍", "search investigate find"),
        ("🕵️", "detective spy investigation"), ("💼", "business briefcase work"),
        ("📰", "news media paper"), ("🧭", "compass explore navigate"),
        ("🏙️", "city urban buildings"), ("🇦🇺", "australia flag"),
        ("🧩", "puzzle piece problem"), ("📌", "pin important"),
        ("🚨", "alert warning urgent"), ("🎯", "target goal aim"),
        ("📈", "chart growth increase"), ("📉", "decline decrease"),
        ("🧾", "receipt invoice money"), ("💰", "money finance donation"),
        ("🏦", "bank finance institution"), ("🗂️", "folders files organize"),
        ("📚", "books library research"), ("✍️", "write notes author"),
        ("💡", "idea idea tip"), ("🔒", "lock secure private"),
        ("🔑", "key access password"), ("🌐", "web internet network"),
        ("📡", "signal broadcast antenna"), ("🛰️", "satellite space"),
        ("🤝", "agreement partnership deal"), ("📞", "phone contact call"),
        ("✉️", "email mail message"), ("🗓️", "calendar schedule date"),
        ("⏰", "time clock deadline"), ("🚩", "flag marker issue"),
        ("🧠", "brain think intelligence"), ("🎭", "mask theatre performance"),
        ("🛡️", "shield protect security"), ("⚡", "lightning fast energy"),
        ("🔥", "fire hot urgent"), ("🌟", "star favourite highlight"),
        ("📋", "clipboard list tasks"), ("🗃️", "archive records storage"),
        ("🔗", "link connection chain"), ("🧪", "experiment test lab"),
        ("📐", "rules measurement design"), ("🪄", "magic trick automate"),
        ("🐝", "bee busy network"), ("🦅", "eagle bird watch"),
        ("🐋", "whale large data"), ("🌱", "seed growth start")
    ]
    static let coverNames = ["accent", "orange", "purple", "teal", "slate"]

    static func coverGradient(_ name: String, accent: Color) -> LinearGradient {
        let colors: [Color]
        switch name {
        case "orange": colors = [.orange.opacity(0.85), .red.opacity(0.55)]
        case "purple": colors = [.purple.opacity(0.85), .blue.opacity(0.55)]
        case "teal": colors = [.teal.opacity(0.85), .green.opacity(0.55)]
        case "slate": colors = [.gray.opacity(0.65), .black.opacity(0.45)]
        default: colors = [accent.opacity(0.85), accent.opacity(0.45)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - View bar

private struct MaestroDBViewBar: View {
    @Bindable var viewModel: MaestroDBViewModel
    @Environment(ThemeStore.self) private var theme
    @State private var filterPresented = false

    private var tableID: String? { viewModel.selectedTableID }

    private func updateActiveView(_ mutate: (inout MaestroDBSavedView) -> Void) {
        guard var view = viewModel.activeView, let tableID else { return }
        mutate(&view)
        MaestroDBViewStore.shared.updateView(view, for: tableID)
        viewModel.applySavedView(view)
        Task { await viewModel.loadRows() }
    }

    private var views: [MaestroDBSavedView] {
        guard let tableID else { return [] }
        return MaestroDBViewStore.shared.views(for: tableID)
    }

    var body: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(views) { view in
                        Button {
                            viewModel.selectView(view.id)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: view.type.icon).font(.caption)
                                Text(view.name).font(.callout)
                                if view.id == viewModel.activeView?.id, !view.rules.isEmpty {
                                    Text("\(view.rules.count)")
                                        .font(.caption2)
                                        .foregroundStyle(theme.accent)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                view.id == viewModel.activeView?.id
                                    ? theme.accent.opacity(0.16) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Rename…") {
                                guard let tableID,
                                      let newName = NSAlert.prompt(
                                        "Rename view", defaultValue: view.name) else { return }
                                var updated = view
                                updated.name = newName
                                MaestroDBViewStore.shared.updateView(updated, for: tableID)
                            }
                            Divider()
                            Button("Delete view", role: .destructive) {
                                guard let tableID else { return }
                                MaestroDBViewStore.shared.deleteView(view.id, for: tableID)
                                if let first = MaestroDBViewStore.shared.views(for: tableID).first {
                                    viewModel.selectView(first.id)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
            }

            Menu {
                ForEach(MaestroDBViewType.allCases, id: \.self) { type in
                    Button {
                        guard let tableID else { return }
                        let view = MaestroDBViewStore.shared.addView(type: type, for: tableID)
                        viewModel.selectView(view.id)
                    } label: {
                        Label(type.label, systemImage: type.icon)
                    }
                }
            } label: {
                Image(systemName: "plus")
            }
            .menuStyle(.borderlessButton)
            .help("Add a view")

            Divider().frame(height: 18)

            Menu {
                ForEach(viewModel.fields) { field in
                    Button {
                        updateActiveView { view in
                            if view.hiddenFieldIDs.contains(field.id) {
                                view.hiddenFieldIDs.removeAll { $0 == field.id }
                            } else {
                                view.hiddenFieldIDs.append(field.id)
                            }
                        }
                    } label: {
                        Label(
                            field.name,
                            systemImage: viewModel.visibleFields.contains(where: { $0.id == field.id })
                                ? "checkmark" : "square")
                    }
                }
            } label: {
                Image(systemName: "eye.slash")
            }
            .menuStyle(.borderlessButton)
            .help("Show or hide properties in this view")

            Menu {
                Button("No grouping") {
                    updateActiveView {
                        $0.groupFieldID = nil
                        $0.subGroupFieldID = nil
                    }
                }
                Divider()
                ForEach(viewModel.fields.filter {
                    [.select, .text, .multiSelect, .date].contains($0.type)
                }) { field in
                    Button {
                        updateActiveView { $0.groupFieldID = field.id }
                    } label: {
                        Label(field.name, systemImage: viewModel.activeView?.groupFieldID == field.id
                              ? "checkmark" : "arrow.triangle.branch")
                    }
                }
                Divider()
                Menu("Sub-group") {
                    Button("None") { updateActiveView { $0.subGroupFieldID = nil } }
                    ForEach(viewModel.fields.filter {
                        [.select, .text, .multiSelect].contains($0.type)
                    }) { field in
                        Button(field.name) {
                            updateActiveView { $0.subGroupFieldID = field.id }
                        }
                    }
                }
            } label: {
                Image(systemName: "square.grid.3x3")
            }
            .menuStyle(.borderlessButton)
            .help("Group rows in this view")

            Divider().frame(height: 18)

            Button {
                filterPresented = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                    if !viewModel.filterRules.isEmpty {
                        Text("\(viewModel.filterRules.count)")
                            .font(.caption2.weight(.semibold))
                    }
                }
            }
            .buttonStyle(.borderless)
            .popover(isPresented: $filterPresented, arrowEdge: .bottom) {
                MaestroDBFilterPopover(viewModel: viewModel)
                    .frame(width: 420)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(theme.secondaryBackground.opacity(0.55))
    }
}

// MARK: - Filter popover

struct MaestroDBFilterPopover: View {
    @Bindable var viewModel: MaestroDBViewModel
    @Environment(ThemeStore.self) private var theme
    @State private var rules: [MaestroDBFilterRule] = []
    @State private var join: MaestroDBFilterJoin = .all

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Filter").font(.headline)
                Spacer()
                Picker("Join", selection: $join) {
                    Text("All").tag(MaestroDBFilterJoin.all)
                    Text("Any").tag(MaestroDBFilterJoin.any)
                }
                .pickerStyle(.segmented)
                .frame(width: 140)
            }

            ForEach($rules) { $rule in
                HStack(spacing: 6) {
                    Picker("", selection: $rule.fieldID) {
                        ForEach(viewModel.fields) { field in
                            Text(field.name).tag(field.id)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 150)

                    Picker("", selection: $rule.op) {
                        ForEach(MaestroDBFilterOperator.allCases, id: \.self) { op in
                            Text(op.label).tag(op)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 150)

                    if rule.op.needsValue {
                        TextField("value", text: $rule.value)
                            .textFieldStyle(.roundedBorder)
                    }
                    Button {
                        rules.removeAll { $0.id == rule.id }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.plain)
                }
            }

            if rules.isEmpty {
                Text("No conditions — showing every row.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Button("Add condition") {
                    guard let field = viewModel.fields.first else { return }
                    rules.append(MaestroDBFilterRule(fieldID: field.id))
                }
                Spacer()
                Button("Clear") {
                    rules = []
                    viewModel.setFilterRules([], join: join)
                }
                Button("Apply") {
                    viewModel.setFilterRules(rules, join: join)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(14)
        .background(theme.chatBackground)
        .onAppear {
            rules = viewModel.filterRules
            join = viewModel.filterJoin
        }
    }
}
