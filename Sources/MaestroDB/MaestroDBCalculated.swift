import Foundation

// MARK: - Calculated Fields
//
// Read-only rollup and formula values. Stored as field config in the database,
// evaluated on read so the underlying rows stay the single source of truth.
//   rollup config: table, relationField, aggregation, valueField
//   formula config: lhs, op, rhs (field id) or rhsValue (constant)

enum MaestroDBCalculated {

    static func display(
        for field: DBField, row: DBRow, database: MaestroDBDatabase
    ) -> String {
        switch field.type {
        case .rollup: return rollup(field: field, row: row, database: database)
        case .formula: return formula(field: field, row: row)
        default: return row.display(for: field)
        }
    }

    // MARK: Rollup

    private static func rollup(
        field: DBField, row: DBRow, database: MaestroDBDatabase
    ) -> String {
        guard let tableID = field.config["table"],
              let relationFieldID = field.config["relationField"],
              let targetFields = try? database.fields(tableID: tableID),
              targetFields.contains(where: { $0.id == relationFieldID }),
              let targetRows = try? database.rows(tableID: tableID)
        else { return "" }

        let linked = targetRows.filter { $0.value(for: relationFieldID) == row.id }
        let aggregation = field.config["aggregation"] ?? "count"

        switch aggregation {
        case "sum":
            let valueField = field.config["valueField"] ?? ""
            let total = linked.reduce(0.0) { $0 + ($1.number(for: valueField) ?? 0) }
            return DBRow.store(total)
        case "latest", "earliest":
            let valueField = field.config["valueField"] ?? ""
            let dates = linked.compactMap { $0.date(for: valueField) }.sorted()
            guard let date = aggregation == "latest" ? dates.last : dates.first else { return "" }
            return date.formatted(date: .abbreviated, time: .omitted)
        default:
            return String(linked.count)
        }
    }

    // MARK: Formula

    private static func formula(field: DBField, row: DBRow) -> String {
        let lhs = row.number(for: field.config["lhs"] ?? "") ?? 0
        let rhs: Double
        if let constant = field.config["rhsValue"], let value = Double(constant) {
            rhs = value
        } else {
            rhs = row.number(for: field.config["rhs"] ?? "") ?? 0
        }
        let result: Double
        switch field.config["op"] ?? "+" {
        case "-": result = lhs - rhs
        case "*": result = lhs * rhs
        case "/": result = rhs == 0 ? 0 : lhs / rhs
        default: result = lhs + rhs
        }
        return DBRow.store(result)
    }
}
