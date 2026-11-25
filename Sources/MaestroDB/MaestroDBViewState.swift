import Foundation

extension Notification.Name {
    /// Posted by the record side panel to hand a record to the chat composer.
    static let maestroAgentRecordPrompt = Notification.Name(
        "com.woodseedigi.swiftmaestro.agentRecordPrompt")
}

// MARK: - Saved Views / Filter State
//
// Notion-style named views per MaestroDB table: each remembers its view type,
// filters, sort and date field. Persisted as JSON beside the database so a
// group can share a base and still open it the way they want.

enum MaestroDBViewType: String, Codable, CaseIterable, Sendable {
    case grid, board, gallery, calendar, profile, list, timeline, chart

    var label: String {
        switch self {
        case .grid: return "Table"
        case .board: return "Board"
        case .gallery: return "Gallery"
        case .calendar: return "Calendar"
        case .profile: return "Profile"
        case .list: return "List"
        case .timeline: return "Timeline"
        case .chart: return "Chart"
        }
    }

    var icon: String {
        switch self {
        case .grid: return "tablecells"
        case .board: return "rectangle.split.3x1"
        case .gallery: return "square.grid.2x2"
        case .calendar: return "calendar"
        case .profile: return "person.text.rectangle"
        case .list: return "list.bullet"
        case .timeline: return "calendar.day.timeline.left"
        case .chart: return "chart.bar"
        }
    }
}

enum MaestroDBFilterOperator: String, Codable, CaseIterable, Sendable {
    case contains, notContains, equals, notEquals
    case isEmpty, isNotEmpty, isChecked, greaterThan, lessThan

    var label: String {
        switch self {
        case .contains: return "contains"
        case .notContains: return "does not contain"
        case .equals: return "is"
        case .notEquals: return "is not"
        case .isEmpty: return "is empty"
        case .isNotEmpty: return "is not empty"
        case .isChecked: return "is checked"
        case .greaterThan: return "is greater than"
        case .lessThan: return "is less than"
        }
    }

    var needsValue: Bool {
        ![.isEmpty, .isNotEmpty, .isChecked].contains(self)
    }
}

enum MaestroDBFilterJoin: String, Codable, Sendable {
    case all, any

    var label: String { self == .all ? "All conditions" : "Any condition" }
}

struct MaestroDBFilterRule: Identifiable, Codable, Sendable {
    var id: UUID = UUID()
    var fieldID: String
    var op: MaestroDBFilterOperator = .contains
    var value: String = ""
}

enum MaestroDBChartKind: String, Codable, CaseIterable, Sendable {
    case countBySelect, sumByNumber, donutCount, donutSum, lineCount, lineSum

    var label: String {
        switch self {
        case .countBySelect: return "Bars · count"
        case .sumByNumber: return "Bars · sum"
        case .donutCount: return "Donut · count"
        case .donutSum: return "Donut · sum"
        case .lineCount: return "Line · by date"
        case .lineSum: return "Line · sum by date"
        }
    }

    var isSum: Bool { [.sumByNumber, .donutSum, .lineSum].contains(self) }
    var isDonut: Bool { [.donutCount, .donutSum].contains(self) }
    var isLine: Bool { [.lineCount, .lineSum].contains(self) }
}

struct MaestroDBSavedView: Identifiable, Codable, Sendable {
    var id: UUID = UUID()
    var name: String
    var type: MaestroDBViewType
    var rules: [MaestroDBFilterRule] = []
    var join: MaestroDBFilterJoin = .all
    var sortFieldID: String?
    var sortAscending: Bool = true
    var dateFieldID: String?
    /// First grouping level (select or text field).
    var groupFieldID: String?
    /// Optional second grouping level.
    var subGroupFieldID: String?
    /// Fields hidden from table/list/gallery layouts for this view.
    var hiddenFieldIDs: [String] = []
    /// Timeline bounds; falls back to the first two date fields.
    var timelineStartFieldID: String?
    var timelineEndFieldID: String?
    /// Chart layout and the field being counted/summed.
    var chartKind: MaestroDBChartKind = .countBySelect
    var chartFieldID: String?

    init(name: String, type: MaestroDBViewType) {
        self.id = UUID()
        self.name = name
        self.type = type
    }

    /// Tolerate view files written before grouping/chart settings existed.
    enum CodingKeys: String, CodingKey {
        case id, name, type, rules, join, sortFieldID, sortAscending, dateFieldID
        case groupFieldID, subGroupFieldID, hiddenFieldIDs
        case timelineStartFieldID, timelineEndFieldID, chartKind, chartFieldID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Untitled"
        type = try container.decodeIfPresent(MaestroDBViewType.self, forKey: .type) ?? .grid
        rules = try container.decodeIfPresent([MaestroDBFilterRule].self, forKey: .rules) ?? []
        join = try container.decodeIfPresent(MaestroDBFilterJoin.self, forKey: .join) ?? .all
        sortFieldID = try container.decodeIfPresent(String.self, forKey: .sortFieldID)
        sortAscending = try container.decodeIfPresent(Bool.self, forKey: .sortAscending) ?? true
        dateFieldID = try container.decodeIfPresent(String.self, forKey: .dateFieldID)
        groupFieldID = try container.decodeIfPresent(String.self, forKey: .groupFieldID)
        subGroupFieldID = try container.decodeIfPresent(String.self, forKey: .subGroupFieldID)
        hiddenFieldIDs = try container.decodeIfPresent([String].self, forKey: .hiddenFieldIDs) ?? []
        timelineStartFieldID = try container.decodeIfPresent(String.self, forKey: .timelineStartFieldID)
        timelineEndFieldID = try container.decodeIfPresent(String.self, forKey: .timelineEndFieldID)
        chartKind = try container.decodeIfPresent(
            MaestroDBChartKind.self, forKey: .chartKind) ?? .countBySelect
        chartFieldID = try container.decodeIfPresent(String.self, forKey: .chartFieldID)
    }
}

struct MaestroDBTableAppearance: Codable, Sendable {
    var icon: String = "tablecells"
    var cover: String = "accent"
    var description: String = ""
    /// Optional local cover image; stored as a file path outside the database.
    var coverImagePath: String?

    enum CodingKeys: String, CodingKey {
        case icon, cover, description, coverImagePath
    }

    init(icon: String = "tablecells", cover: String = "accent",
         description: String = "", coverImagePath: String? = nil) {
        self.icon = icon
        self.cover = cover
        self.description = description
        self.coverImagePath = coverImagePath
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        icon = try container.decodeIfPresent(String.self, forKey: .icon) ?? "tablecells"
        cover = try container.decodeIfPresent(String.self, forKey: .cover) ?? "accent"
        description = try container.decodeIfPresent(String.self, forKey: .description) ?? ""
        coverImagePath = try container.decodeIfPresent(String.self, forKey: .coverImagePath)
    }
}

// MARK: - Filter evaluation

enum MaestroDBFilterEvaluator {
    static func matches(row: DBRow, field: DBField, rule: MaestroDBFilterRule) -> Bool {
        let raw = row.value(for: field.id)
        switch rule.op {
        case .contains:
            return rule.value.isEmpty || raw.localizedCaseInsensitiveContains(rule.value)
        case .notContains:
            return rule.value.isEmpty || !raw.localizedCaseInsensitiveContains(rule.value)
        case .equals:
            return raw.caseInsensitiveCompare(rule.value) == .orderedSame
        case .notEquals:
            return raw.caseInsensitiveCompare(rule.value) != .orderedSame
        case .isEmpty:
            return raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .isNotEmpty:
            return !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .isChecked:
            return field.type == .checkbox && row.bool(for: field.id)
        case .greaterThan, .lessThan:
            let left: Double?
            let right = Double(rule.value)
            switch field.type {
            case .date:
                left = row.date(for: field.id)?.timeIntervalSince1970
            default:
                left = row.number(for: field.id)
            }
            guard let left, let right else { return false }
            return rule.op == .greaterThan ? left > right : left < right
        }
    }
}

// MARK: - Store

@MainActor
@Observable
final class MaestroDBViewStore {

    static let shared = MaestroDBViewStore()

    private(set) var viewsByTable: [String: [MaestroDBSavedView]] = [:]
    private(set) var activeIDByTable: [String: UUID] = [:]
    private(set) var appearanceByTable: [String: MaestroDBTableAppearance] = [:]
    /// Row ids marked as templates for quick "New from template" creation.
    private(set) var templateIDsByTable: [String: [String]] = [:]

    private let fileURL: URL
    private var file: StoredFile = StoredFile()

    private struct StoredFile: Codable {
        var views: [String: [MaestroDBSavedView]] = [:]
        var active: [String: UUID] = [:]
        var appearance: [String: MaestroDBTableAppearance] = [:]
        var templates: [String: [String]] = [:]
    }

    private init() {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SwiftMaestro", isDirectory: true)
        fileURL = support.appendingPathComponent("maestrodb-views.json")
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(StoredFile.self, from: data) {
            file = decoded
            viewsByTable = decoded.views
            activeIDByTable = decoded.active
            appearanceByTable = decoded.appearance
            templateIDsByTable = decoded.templates
        }
    }

    // MARK: Views

    func views(for tableID: String) -> [MaestroDBSavedView] {
        if let existing = viewsByTable[tableID], !existing.isEmpty { return existing }
        let defaults = MaestroDBViewType.allCases.map {
            MaestroDBSavedView(name: $0.label, type: $0)
        }
        viewsByTable[tableID] = defaults
        activeIDByTable[tableID] = defaults[0].id
        save()
        return defaults
    }

    func activeView(for tableID: String) -> MaestroDBSavedView {
        let all = views(for: tableID)
        return all.first { $0.id == activeIDByTable[tableID] } ?? all[0]
    }

    func selectView(_ viewID: UUID, for tableID: String) {
        activeIDByTable[tableID] = viewID
        save()
    }

    @discardableResult
    func addView(type: MaestroDBViewType, for tableID: String) -> MaestroDBSavedView {
        var all = views(for: tableID)
        let view = MaestroDBSavedView(
            name: "\(type.label) \(all.filter { $0.type == type }.count + 1)", type: type)
        all.append(view)
        viewsByTable[tableID] = all
        activeIDByTable[tableID] = view.id
        save()
        return view
    }

    func updateView(_ view: MaestroDBSavedView, for tableID: String) {
        guard var all = viewsByTable[tableID],
              let index = all.firstIndex(where: { $0.id == view.id }) else { return }
        all[index] = view
        viewsByTable[tableID] = all
        save()
    }

    func deleteView(_ viewID: UUID, for tableID: String) {
        guard var all = viewsByTable[tableID], all.count > 1 else { return }
        all.removeAll { $0.id == viewID }
        viewsByTable[tableID] = all
        if activeIDByTable[tableID] == viewID { activeIDByTable[tableID] = all[0].id }
        save()
    }

    // MARK: Appearance

    func appearance(for tableID: String) -> MaestroDBTableAppearance {
        appearanceByTable[tableID] ?? MaestroDBTableAppearance()
    }

    func setAppearance(_ appearance: MaestroDBTableAppearance, for tableID: String) {
        appearanceByTable[tableID] = appearance
        save()
    }

    // MARK: Templates

    func templateIDs(for tableID: String) -> [String] {
        templateIDsByTable[tableID] ?? []
    }

    func toggleTemplate(rowID: String, for tableID: String) {
        var ids = templateIDs(for: tableID)
        if ids.contains(rowID) {
            ids.removeAll { $0 == rowID }
        } else {
            ids.append(rowID)
        }
        templateIDsByTable[tableID] = ids
        save()
    }

    // MARK: Persistence

    private func save() {
        file = StoredFile(
            views: viewsByTable, active: activeIDByTable,
            appearance: appearanceByTable, templates: templateIDsByTable)
        guard let data = try? JSONEncoder().encode(file) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
