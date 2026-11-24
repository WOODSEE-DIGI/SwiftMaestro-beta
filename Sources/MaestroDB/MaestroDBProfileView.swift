import SwiftUI

// MARK: - MaestroDB Profile View
//
// A record browser: the left pane lists the current table's rows (already
// filtered/sorted by the MaestroDB header), the right pane renders one row as
// a LinkedIn-style profile. Tapping a related record pushes another profile
// onto the NavigationStack, so connections are explorable in both directions.

struct MaestroDBProfileView: View {
    @Bindable var viewModel: MaestroDBViewModel
    @Environment(ThemeStore.self) private var theme
    @State private var path: [MaestroDBProfileTarget] = []

    private var selection: Binding<MaestroDBProfileTarget?> {
        Binding(
            get: { viewModel.profileTarget },
            set: { viewModel.profileTarget = $0 }
        )
    }

    var body: some View {
        NavigationStack(path: $path) {
            HStack(spacing: 0) {
                listPane
                Divider()
                detailPane
            }
            .background(theme.chatBackground)
            .navigationDestination(for: MaestroDBProfileTarget.self) { target in
                MaestroDBProfileDetailView(target: target, path: $path)
            }
        }
        .onAppear { ensureSelection() }
        .onChange(of: viewModel.selectedTableID) { _, _ in
            path = []
            ensureSelection()
        }
    }

    private func ensureSelection() {
        guard let tableID = viewModel.selectedTableID else {
            viewModel.profileTarget = nil
            return
        }
        if viewModel.profileTarget?.tableID != tableID {
            viewModel.profileTarget = viewModel.rows.first.map {
                MaestroDBProfileTarget(tableID: tableID, rowID: $0.id)
            }
        }
    }

    // MARK: - Row list

    private var listPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(theme.chatText.opacity(0.6))
                TextField("Filter records…", text: $viewModel.searchQuery)
                    .textFieldStyle(.plain)
                if !viewModel.searchQuery.isEmpty {
                    Button {
                        viewModel.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(theme.chatText.opacity(0.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
            .background(theme.secondaryBackground)

            Divider()

            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(viewModel.rows) { row in
                        let target = MaestroDBProfileTarget(
                            tableID: viewModel.selectedTableID ?? "", rowID: row.id)
                        Button {
                            path = []
                            viewModel.profileTarget = target
                        } label: {
                            listCard(row: row, target: target)
                        }
                        .buttonStyle(.plain)
                    }
                    if viewModel.rows.isEmpty {
                        Text("No matching records")
                            .font(.caption)
                            .foregroundStyle(theme.chatText.opacity(0.6))
                            .padding(.top, 24)
                    }
                }
                .padding(8)
            }
        }
        .frame(minWidth: 230, idealWidth: 270, maxWidth: 320)
    }

    private func listCard(row: DBRow, target: MaestroDBProfileTarget) -> some View {
        let summary = MaestroDBProfileBuilder.summary(
            for: row, fields: viewModel.fields)
        let isSelected = viewModel.profileTarget == target
        return VStack(alignment: .leading, spacing: 3) {
            Text(summary.title.isEmpty ? "Untitled record" : summary.title)
                .font(.callout.weight(.medium))
                .lineLimit(1)
            if !summary.subtitle.isEmpty {
                Text(summary.subtitle)
                    .font(.caption)
                    .foregroundStyle(theme.chatText.opacity(0.65))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? theme.accent.opacity(0.16) : theme.secondaryBackground.opacity(0.55))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(isSelected ? theme.accent.opacity(0.5) : .clear, lineWidth: 1)
        }
        .contentShape(Rectangle())
    }

    // MARK: - Detail

    @ViewBuilder
    private var detailPane: some View {
        if let target = selection.wrappedValue,
           target.tableID == viewModel.selectedTableID {
            MaestroDBProfileDetailView(target: target, path: $path)
        } else {
            ContentUnavailableView(
                "No Record Selected",
                systemImage: "person.crop.square",
                description: Text("Choose a record from the list to see its profile.")
            )
        }
    }
}

// MARK: - Detail loader

struct MaestroDBProfileDetailView: View {
    let target: MaestroDBProfileTarget
    @Binding var path: [MaestroDBProfileTarget]
    @Environment(ThemeStore.self) private var theme
    @State private var profile: MaestroDBProfile?
    @State private var notFound = false

    var body: some View {
        Group {
            if let profile {
                MaestroDBProfileBody(profile: profile)
                    .environment(\.maestroProfilePath, $path)
            } else if notFound {
                ContentUnavailableView(
                    "Record Not Found",
                    systemImage: "exclamationmark.triangle",
                    description: Text("This record may have been deleted from the database.")
                )
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: target) {
            if let built = MaestroDBProfileBuilder.build(
                target: target, database: MaestroDBDatabase.shared
            ) {
                profile = built
                notFound = false
            } else {
                profile = nil
                notFound = true
            }
        }
        .background(theme.chatBackground)
    }
}

/// Navigation path shared with the body without threading a Binding through
/// every helper view. Only ever set by the detail loader above.
private struct MaestroProfilePathKey: EnvironmentKey {
    static let defaultValue: Binding<[MaestroDBProfileTarget]>? = nil
}

extension EnvironmentValues {
    fileprivate var maestroProfilePath: Binding<[MaestroDBProfileTarget]>? {
        get { self[MaestroProfilePathKey.self] }
        set { self[MaestroProfilePathKey.self] = newValue }
    }
}

// MARK: - Profile body

private struct MaestroDBProfileBody: View {
    let profile: MaestroDBProfile
    @Environment(ThemeStore.self) private var theme
    @Environment(\.maestroProfilePath) private var path

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if !profile.badges.isEmpty { badges }
                if !profile.contacts.isEmpty { contacts }
                if !profile.details.isEmpty {
                    section("Overview") { detailsGrid }
                }
                if !profile.links.isEmpty {
                    section("Connections") { linksList }
                }
                ForEach(profile.related) { group in
                    relatedSection(group)
                }
                if !profile.notes.isEmpty { notesSection }
            }
            .padding(24)
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [theme.accent, theme.accent.opacity(0.55)],
                            startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .frame(width: 76, height: 76)
                Text(profile.initials.isEmpty ? "?" : profile.initials)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(profile.title)
                    .font(.title2.weight(.semibold))
                    .textSelection(.enabled)
                if !profile.subtitle.isEmpty {
                    Text(profile.subtitle)
                        .font(.callout)
                        .foregroundStyle(theme.chatText.opacity(0.75))
                        .textSelection(.enabled)
                }
                Text(profile.tableName)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(theme.accent)
            }
            Spacer(minLength: 0)
        }
    }

    private var badges: some View {
        FlowLayout(spacing: 6) {
            ForEach(profile.badges, id: \.self) { badge in
                Text(badge)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(theme.accent.opacity(0.14), in: Capsule())
                    .foregroundStyle(theme.accent)
            }
        }
    }

    private var contacts: some View {
        FlowLayout(spacing: 8) {
            ForEach(profile.contacts) { value in
                Group {
                    if let url = value.url {
                        Link(destination: url) { contactChip(value) }
                    } else {
                        contactChip(value)
                    }
                }
            }
        }
    }

    private func contactChip(_ value: MaestroDBProfileValue) -> some View {
        HStack(spacing: 5) {
            Image(systemName: contactIcon(value.type))
                .font(.caption)
            Text(value.display)
                .font(.caption)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(theme.secondaryBackground.opacity(0.7), in: Capsule())
    }

    private func contactIcon(_ type: DBFieldType) -> String {
        switch type {
        case .email: return "envelope"
        case .phone: return "phone"
        default: return "globe"
        }
    }

    // MARK: Sections

    private func section<Content: View>(
        _ title: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(theme.chatText.opacity(0.55))
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var detailsGrid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 230), spacing: 16)],
            alignment: .leading, spacing: 14
        ) {
            ForEach(profile.details) { value in
                VStack(alignment: .leading, spacing: 3) {
                    Text(value.name)
                        .font(.caption)
                        .foregroundStyle(theme.chatText.opacity(0.55))
                    Text(value.display)
                        .font(.callout)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var linksList: some View {
        VStack(spacing: 6) {
            ForEach(profile.links) { link in
                NavigationLink(value: link.target) {
                    HStack(spacing: 10) {
                        Image(systemName: "link")
                            .foregroundStyle(theme.accent)
                            .frame(width: 18)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(link.name)
                                .font(.caption)
                                .foregroundStyle(theme.chatText.opacity(0.55))
                            Text(link.title)
                                .font(.callout.weight(.medium))
                        }
                        Spacer()
                        Text(link.tableName)
                            .font(.caption2)
                            .foregroundStyle(theme.chatText.opacity(0.5))
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(theme.chatText.opacity(0.4))
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        theme.secondaryBackground.opacity(0.6),
                        in: RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Reverse relations

    private func relatedSection(_ group: MaestroDBProfileRelatedGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.branch")
                    .foregroundStyle(theme.accent)
                    .font(.caption)
                Text("\(group.tableName) · \(group.fieldName)")
                    .font(.headline)
                Text("\(group.rows.count)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(theme.chatText.opacity(0.5))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(theme.secondaryBackground, in: Capsule())
            }

            if group.groupByTime {
                ForEach(MaestroDBProfileBucket.allCases, id: \.self) { bucket in
                    let items = group.rows.filter { $0.bucket == bucket }
                    if !items.isEmpty {
                        Text(bucket.label.uppercased())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(theme.accent)
                            .padding(.top, 4)
                        ForEach(items) { relatedRow($0) }
                    }
                }
            } else {
                ForEach(group.rows) { relatedRow($0) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func relatedRow(_ item: MaestroDBProfileRelatedRow) -> some View {
        NavigationLink(value: item.target) {
            HStack(spacing: 10) {
                Image(systemName: "doc.text")
                    .foregroundStyle(theme.accent.opacity(0.8))
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(item.title)
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                        if let badge = item.badge {
                            Text(badge)
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.quaternary, in: Capsule())
                        }
                    }
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .font(.caption)
                            .foregroundStyle(theme.chatText.opacity(0.6))
                            .lineLimit(1)
                    }
                }
                Spacer()
                if let date = item.date {
                    Text(date.formatted(date: .abbreviated, time: .omitted))
                        .font(.caption2)
                        .foregroundStyle(theme.chatText.opacity(0.5))
                }
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(theme.chatText.opacity(0.4))
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                theme.secondaryBackground.opacity(0.6),
                in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Notes

    private var notesSection: some View {
        section("Notes") {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(profile.notes) { note in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(note.name)
                            .font(.caption)
                            .foregroundStyle(theme.chatText.opacity(0.55))
                        Text(note.display)
                            .font(.callout)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.secondaryBackground.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        }
    }
}
