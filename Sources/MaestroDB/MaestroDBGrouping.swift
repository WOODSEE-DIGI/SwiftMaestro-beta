import Foundation

// MARK: - Row grouping helper

struct MaestroDBRowGroup: Identifiable, Sendable {
    let id: String
    let title: String
    let rows: [DBRow]
}

enum MaestroDBGrouping {

    /// Group rows by a field value, optionally sub-grouping within each group.
    /// Empty group values are labelled "No value" rather than dropped.
    static func groups(
        rows: [DBRow],
        fields: [DBField],
        groupFieldID: String?,
        subGroupFieldID: String? = nil
    ) -> [MaestroDBRowGroup] {
        guard let groupFieldID,
              let field = fields.first(where: { $0.id == groupFieldID }) else {
            return rows.isEmpty ? [] : [
                MaestroDBRowGroup(id: "all", title: "All rows", rows: rows)
            ]
        }

        var buckets: [String: [DBRow]] = [:]
        var order: [String] = []
        for row in rows {
            let value = row.display(for: field)
            let key = value.isEmpty ? "No value" : value
            if buckets[key] == nil { order.append(key) }
            buckets[key, default: []].append(row)
        }

        guard let subID = subGroupFieldID,
              let subField = fields.first(where: { $0.id == subID }) else {
            return order.map {
                MaestroDBRowGroup(id: $0, title: $0, rows: buckets[$0] ?? [])
            }
        }

        var result: [MaestroDBRowGroup] = []
        for key in order {
            guard let groupRows = buckets[key] else { continue }
            var subBuckets: [String: [DBRow]] = [:]
            var subOrder: [String] = []
            for row in groupRows {
                let value = row.display(for: subField)
                let subKey = value.isEmpty ? "No value" : value
                if subBuckets[subKey] == nil { subOrder.append(subKey) }
                subBuckets[subKey, default: []].append(row)
            }
            for subKey in subOrder {
                result.append(MaestroDBRowGroup(
                    id: "\(key)|\(subKey)",
                    title: "\(key) › \(subKey)",
                    rows: subBuckets[subKey] ?? []))
            }
        }
        return result
    }
}
