import Foundation

// MARK: - MaestroDB Profile
//
// A read-only, LinkedIn-style presentation of ANY MaestroDB row. Nothing here
// is political-specific: the layout is derived from the table's own fields and
// from relations pointing at the row from other tables. The Political Watch
// starter base (see MaestroDBStarterTemplates) is just one schema that happens
// to look good through this view.
//
// Two directions of relationship are shown:
//   • forward  — relation FIELDS on this row (e.g. "Reports To")
//   • reverse  — relation fields on OTHER rows that point at this row
//                (e.g. every Position, Vote and Electorate naming a person)
// Reverse lookup is what turns a flat row into a profile.

/// Identity of one row in one table. Hashable so it can drive NavigationStack.
struct MaestroDBProfileTarget: Hashable, Sendable {
    let tableID: String
    let rowID: String
}

/// Time bucket used for dated related records (positions in particular).
enum MaestroDBProfileBucket: String, CaseIterable, Sendable {
    case present, upcoming, past, undated

    var label: String {
        switch self {
        case .present: return "Current"
        case .upcoming: return "Announced / Upcoming"
        case .past: return "Past"
        case .undated: return "Other"
        }
    }

    var sortRank: Int {
        switch self {
        case .present: return 0
        case .upcoming: return 1
        case .past: return 2
        case .undated: return 3
        }
    }
}

/// One label/value pair rendered in the profile body.
struct MaestroDBProfileValue: Identifiable, Sendable {
    let id: String
    let name: String
    let display: String
    let type: DBFieldType
    let url: URL?
}

/// A forward relation: this row links out to another row.
struct MaestroDBProfileLink: Identifiable, Sendable {
    let id: String          // field id
    let name: String        // field name, e.g. "Reports To"
    let title: String       // linked row's title
    let tableName: String
    let target: MaestroDBProfileTarget
}

/// A row in another table that links back to this one.
struct MaestroDBProfileRelatedRow: Identifiable, Sendable {
    let id: String
    let target: MaestroDBProfileTarget
    let title: String
    let subtitle: String
    let badge: String?
    let date: Date?
    let bucket: MaestroDBProfileBucket
}

/// All reverse links from one field of one table, grouped for display.
struct MaestroDBProfileRelatedGroup: Identifiable, Sendable {
    let id: String                 // "\(tableID)|\(fieldID)"
    let tableName: String
    let fieldName: String
    /// True when the group has a status field or two+ dates — worth bucketing.
    let groupByTime: Bool
    let rows: [MaestroDBProfileRelatedRow]
}

/// Everything the profile UI needs for one row, built once per selection.
struct MaestroDBProfile: Sendable {
    let target: MaestroDBProfileTarget
    let tableName: String
    let title: String
    let subtitle: String
    let initials: String
    let badges: [String]
    let contacts: [MaestroDBProfileValue]
    let details: [MaestroDBProfileValue]
    let notes: [MaestroDBProfileValue]
    let links: [MaestroDBProfileLink]
    let related: [MaestroDBProfileRelatedGroup]
}

// MARK: - Builder

enum MaestroDBProfileBuilder {

    /// Names that make a good one-line subtitle when present.
    private static let subtitleHints = [
        "role", "title", "position", "party", "electorate",
        "status", "type", "organisation", "organization", "employer", "chamber"
    ]

    static func build(
        target: MaestroDBProfileTarget,
        database: MaestroDBDatabase
    ) -> MaestroDBProfile? {
        guard let table = try? database.table(target.tableID),
              let row = try? database.row(target.rowID),
              row.tableID == target.tableID else { return nil }

        let fields = (try? database.fields(tableID: table.id)) ?? []
        let titleField = titleFieldID(for: row, fields: fields)
        let title = MaestroDBRelations.title(for: row, fields: fields)
        let subtitle = subtitle(for: row, fields: fields, excluding: titleField)

        let badges = fields.compactMap { field -> [String]? in
            switch field.type {
            case .select:
                let value = row.value(for: field.id)
                return value.isEmpty ? nil : [value]
            case .multiSelect:
                let values = row.multiValues(for: field.id)
                return values.isEmpty ? nil : values
            default:
                return nil
            }
        }.flatMap { $0 }

        var contacts: [MaestroDBProfileValue] = []
        var details: [MaestroDBProfileValue] = []
        var notes: [MaestroDBProfileValue] = []
        var links: [MaestroDBProfileLink] = []

        for field in fields where field.id != titleField {
            let raw = row.value(for: field.id)
            let isComputed = [.rollup, .formula].contains(field.type)
            if !isComputed, raw.isEmpty { continue }
            switch field.type {
            case .url, .email, .phone:
                contacts.append(MaestroDBProfileValue(
                    id: field.id, name: field.name, display: raw,
                    type: field.type, url: Self.linkURL(raw, type: field.type)))
            case .longText:
                notes.append(MaestroDBProfileValue(
                    id: field.id, name: field.name, display: raw,
                    type: field.type, url: nil))
            case .relation:
                if let link = Self.forwardLink(
                    row: row, field: field, database: database
                ) {
                    links.append(link)
                }
            case .attachment:
                details.append(MaestroDBProfileValue(
                    id: field.id, name: field.name, display: raw,
                    type: field.type, url: nil))
            case .rollup, .formula:
                let display = MaestroDBCalculated.display(
                    for: field, row: row, database: database)
                guard !display.isEmpty else { continue }
                details.append(MaestroDBProfileValue(
                    id: field.id, name: field.name, display: display,
                    type: field.type, url: nil))
            default:
                let display = field.type == .checkbox
                    ? (row.bool(for: field.id) ? "Yes" : "No")
                    : row.display(for: field)
                guard !display.isEmpty else { continue }
                details.append(MaestroDBProfileValue(
                    id: field.id, name: field.name, display: display,
                    type: field.type, url: nil))
            }
        }

        let related = Self.reverseGroups(
            target: target, table: table, database: database)

        return MaestroDBProfile(
            target: target,
            tableName: table.name,
            title: title,
            subtitle: subtitle,
            initials: Self.initials(for: title),
            badges: badges,
            contacts: contacts,
            details: details,
            notes: notes,
            links: links,
            related: related
        )
    }

    /// Cheap title/subtitle for list rows — no reverse-relation scan.
    static func summary(for row: DBRow, fields: [DBField]) -> (title: String, subtitle: String) {
        let titleField = titleFieldID(for: row, fields: fields)
        return (
            MaestroDBRelations.title(for: row, fields: fields),
            subtitle(for: row, fields: fields, excluding: titleField)
        )
    }

    // MARK: Title / subtitle

    /// Mirrors MaestroDBRelations.title's choice so the subtitle can skip it.
    private static func titleFieldID(for row: DBRow, fields: [DBField]) -> String? {
        fields.first(where: { field in
            [.text, .url, .email, .phone].contains(field.type)
                && !row.value(for: field.id).isEmpty
        })?.id
    }

    private static func subtitle(
        for row: DBRow, fields: [DBField], excluding titleFieldID: String?
    ) -> String {
        func eligible(_ field: DBField) -> Bool {
            field.id != titleFieldID
                && ![.relation, .attachment, .longText, .checkbox].contains(field.type)
                && !row.value(for: field.id).isEmpty
        }
        let preferred = fields.filter { field in
            eligible(field) && subtitleHints.contains { hint in
                field.name.lowercased().contains(hint)
            }
        }
        if let field = preferred.first { return row.display(for: field) }
        if let field = fields.first(where: {
            eligible($0) && [.text, .select, .url, .email, .phone].contains($0.type)
        }) {
            return row.display(for: field)
        }
        return ""
    }

    private static func initials(for title: String) -> String {
        let words = title.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        return words.prefix(2).compactMap { $0.first }
            .map { String($0).uppercased() }.joined()
    }

    // MARK: Values

    private static func linkURL(_ raw: String, type: DBFieldType) -> URL? {
        switch type {
        case .email:
            return URL(string: "mailto:\(raw)")
        case .phone:
            let digits = raw.filter { $0.isNumber || $0 == "+" }
            return URL(string: "tel:\(digits)")
        default:
            return URL(string: raw)
        }
    }

    // MARK: Forward relations

    private static func forwardLink(
        row: DBRow, field: DBField, database: MaestroDBDatabase
    ) -> MaestroDBProfileLink? {
        let linkedID = row.value(for: field.id)
        guard !linkedID.isEmpty,
              let targetTableID = field.config["table"],
              let targetTable = try? database.table(targetTableID),
              let linkedRow = try? database.row(linkedID),
              linkedRow.tableID == targetTableID else { return nil }
        let targetFields = (try? database.fields(tableID: targetTableID)) ?? []
        return MaestroDBProfileLink(
            id: field.id,
            name: field.name,
            title: MaestroDBRelations.title(for: linkedRow, fields: targetFields),
            tableName: targetTable.name,
            target: MaestroDBProfileTarget(tableID: targetTableID, rowID: linkedID)
        )
    }

    // MARK: Reverse relations

    private static func reverseGroups(
        target: MaestroDBProfileTarget,
        table: DBTable,
        database: MaestroDBDatabase
    ) -> [MaestroDBProfileRelatedGroup] {
        let tables = (try? database.tables(baseID: table.baseID)) ?? [table]
        var groups: [MaestroDBProfileRelatedGroup] = []

        for otherTable in tables {
            let otherFields = (try? database.fields(tableID: otherTable.id)) ?? []
            let linkingFields = otherFields.filter { field in
                field.type == .relation && field.config["table"] == target.tableID
            }
            guard !linkingFields.isEmpty else { continue }
            let otherRows = (try? database.rows(tableID: otherTable.id)) ?? []
            guard !otherRows.isEmpty else { continue }

            let dateFields = otherFields.filter { $0.type == .date }
            let statusField = otherFields.first { field in
                field.type == .select
                    && ["status", "state", "stage"].contains(field.name.lowercased())
            }
            let groupByTime = dateFields.count >= 2 || statusField != nil

            for field in linkingFields {
                let matches = otherRows.filter { $0.value(for: field.id) == target.rowID }
                guard !matches.isEmpty else { continue }

                let items = matches.map { row -> MaestroDBProfileRelatedRow in
                    let titleField = titleFieldID(for: row, fields: otherFields)
                    let date = dateFields.compactMap { row.date(for: $0.id) }.last
                        ?? dateFields.first.flatMap { row.date(for: $0.id) }
                    let badgeField = statusField ?? otherFields.first { f in
                        f.type == .select && f.id != titleField && !row.value(for: f.id).isEmpty
                    }
                    let badge = badgeField.flatMap { f -> String? in
                        let value = row.value(for: f.id)
                        return value.isEmpty ? nil : value
                    }
                    return MaestroDBProfileRelatedRow(
                        id: row.id,
                        target: MaestroDBProfileTarget(tableID: otherTable.id, rowID: row.id),
                        title: MaestroDBRelations.title(for: row, fields: otherFields),
                        subtitle: subtitle(for: row, fields: otherFields, excluding: titleField),
                        badge: badge,
                        date: date,
                        bucket: bucket(
                            for: row, dateFields: dateFields,
                            statusField: statusField, date: date)
                    )
                }.sorted { a, b in
                    let ar = a.bucket.sortRank, br = b.bucket.sortRank
                    if ar != br { return ar < br }
                    return (a.date ?? .distantPast) > (b.date ?? .distantPast)
                }

                groups.append(MaestroDBProfileRelatedGroup(
                    id: "\(otherTable.id)|\(field.id)",
                    tableName: otherTable.name,
                    fieldName: field.name,
                    groupByTime: groupByTime,
                    rows: items
                ))
            }
        }
        return groups.sorted { $0.tableName.localizedStandardCompare($1.tableName) == .orderedAscending }
    }

    private static func bucket(
        for row: DBRow,
        dateFields: [DBField],
        statusField: DBField?,
        date: Date?
    ) -> MaestroDBProfileBucket {
        if let statusField {
            let value = row.value(for: statusField.id).lowercased()
            if value.contains("past") || value.contains("former") || value.contains("completed") {
                return .past
            }
            if value.contains("announc") || value.contains("future")
                || value.contains("planned") || value.contains("upcoming") {
                return .upcoming
            }
            if value.contains("current") || value.contains("present") || value.contains("active") {
                return .present
            }
        }
        guard let date else { return .undated }
        let now = Date()
        // A row with an explicit end date in the past is finished, whatever
        // its "current" label says. Positions store Start then End.
        if dateFields.count >= 2,
           let end = dateFields.last.flatMap({ row.date(for: $0.id) }),
           end < now { return .past }
        if date > now.addingTimeInterval(86_400) { return .upcoming }
        if date < now.addingTimeInterval(-86_400 * 90) { return .past }
        return .present
    }
}
