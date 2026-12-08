import Foundation
import CryptoKit

// MARK: - Import compiled Australian influence CSVs into the seed index
//
// The downloaded files share one edge-list schema:
// Entity Name, Alternative Entity Name, Location, Connection Type,
// Connected Entity, Alternative Connected Entity Name, Year, Source,
// Detail, Details of Relationship.
//
// These files are a THIRD-PARTY COMPILATION. They are fine to use locally for
// research, but rows carry an `it:` source prefix so a future publish step can
// exclude them until redistribution terms are confirmed.

struct AULobbyCSVImportReport: Codable, Sendable {
    var files: Int
    var rowsRead: Int
    var entitiesAdded: Int
    var relationsAdded: Int
    var skippedRows: Int
    var sources: [String]
}

enum AULobbySeedCSVImporter {

    static func `import`(
        directory: String,
        into seedIndex: AULobbySeedIndex
    ) async -> (index: AULobbySeedIndex, report: AULobbyCSVImportReport) {
        var index = seedIndex
        let fm = FileManager.default
        let baseURL = URL(fileURLWithPath: directory.expandingTildeInPath)
        let files = (try? fm.contentsOfDirectory(at: baseURL, includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension.lowercased() == "csv" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent } ?? []

        var entities = Dictionary(uniqueKeysWithValues: index.entities.map { ($0.id, $0) })
        var relations = Set(index.relations.map(\.id))
        var relationList = index.relations
        var sourceNames: [String] = []
        var rowsRead = 0
        var fileRows = 0
        var skipped = 0
        var entitiesAdded = 0
        var relationsAdded = 0
        let now = Date()

        for file in files {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            let rows = parseCSV(text)
            guard let header = rows.first else { continue }
            let columns = Dictionary(
                uniqueKeysWithValues: header.enumerated().map { ($1.trimmingCharacters(in: .whitespaces), $0) })
            func field(_ name: String, in row: [String]) -> String {
                guard let i = columns[name], i < row.count else { return "" }
                return row[i].trimmingCharacters(in: .whitespacesAndNewlines)
            }

            let sourceName = "it:\(file.deletingPathExtension().lastPathComponent)"
            sourceNames.append(sourceName)
            var fileHashInput: [String] = []
            fileRows = 0

            for row in rows.dropFirst() {
                rowsRead += 1
                fileRows += 1
                let entityName = field("Entity Name", in: row)
                let connectedName = field("Connected Entity", in: row)
                guard !entityName.isEmpty, !connectedName.isEmpty else { skipped += 1; continue }

                let connection = field("Connection Type", in: row)
                let year = field("Year", in: row)
                let sourceURL = field("Source", in: row)
                let detail = field("Detail", in: row)
                let relationship = field("Details of Relationship", in: row)
                fileHashInput.append("\(entityName)|\(connection)|\(connectedName)|\(year)")

                let aID = stableID(entityName)
                let bID = stableID(connectedName)
                upsert(&entities, id: aID, name: entityName,
                       alias: field("Alternative Entity Name", in: row),
                       location: field("Location", in: row), source: sourceName,
                       sourceURL: sourceURL, detail: detail,
                       now: now, added: &entitiesAdded)
                upsert(&entities, id: bID, name: connectedName,
                       alias: field("Alternative Connected Entity Name", in: row),
                       location: field("Location", in: row), source: sourceName,
                       sourceURL: sourceURL, detail: detail,
                       now: now, added: &entitiesAdded)

                let relationID = "\(aID)|\(connection)|\(bID)|\(year)"
                guard relations.insert(relationID).inserted else { continue }
                relationList.append(AULobbyRelation(
                    id: relationID,
                    sourceID: aID,
                    relation: connection.isEmpty ? "related_to" : connection,
                    targetID: bID,
                    source: sourceName,
                    sourceURL: sourceURL.isEmpty ? nil : sourceURL,
                    confidence: 0.8,
                    observedAt: now
                ))
                relationsAdded += 1
                _ = relationship // provenance is already carried by source + sourceURL
            }

            let data = Data(fileHashInput.joined(separator: "\n").utf8)
            let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            index.sources.append(AULobbySourceMeta(
                name: sourceName,
                retrievedAt: now,
                count: fileRows,
                sha256: hash,
                licence: "Third-party compilation — verify redistribution terms before publishing"
            ))
        }

        var updated = index
        updated.entities = entities.values.sorted { $0.name < $1.name }
        updated.relations = relationList
        updated.generatedAt = now
        return (updated, AULobbyCSVImportReport(
            files: files.count,
            rowsRead: rowsRead,
            entitiesAdded: entitiesAdded,
            relationsAdded: relationsAdded,
            skippedRows: skipped,
            sources: sourceNames
        ))
    }

    // MARK: - Helpers

    private static func stableID(_ name: String) -> String {
        let clean = name.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "-")
        return "it:\(clean)"
    }

    private static func upsert(
        _ entities: inout [String: AULobbyEntity],
        id: String,
        name: String,
        alias: String,
        location: String,
        source: String,
        sourceURL: String,
        detail: String,
        now: Date,
        added: inout Int
    ) {
        var attributes: [String: String] = [:]
        if !location.isEmpty { attributes["location"] = location }
        if !detail.isEmpty { attributes["detail"] = String(detail.prefix(300)) }
        if var existing = entities[id] {
            existing.lastSeenAt = now
            if existing.sourceURL == nil, !sourceURL.isEmpty { existing.sourceURL = sourceURL }
            if !alias.isEmpty, alias != name {
                let aliases = (existing.identifiers["alias"] ?? "").split(separator: "|").map(String.init)
                if !aliases.contains(alias) {
                    existing.identifiers["alias"] = (aliases + [alias]).joined(separator: "|")
                }
            }
            for (key, value) in attributes where !existing.attributes.keys.contains(key) {
                existing.attributes[key] = value
            }
            entities[id] = existing
            return
        }
        var identifiers: [String: String] = [:]
        if !alias.isEmpty, alias != name { identifiers["alias"] = alias }
        entities[id] = AULobbyEntity(
            id: id,
            kind: likelyKind(name),
            name: name,
            description: "Compiled public-record entity",
            source: source,
            sourceURL: sourceURL.isEmpty ? nil : sourceURL,
            identifiers: identifiers,
            attributes: attributes,
            firstSeenAt: now,
            lastSeenAt: now
        )
        added += 1
    }

    private static func likelyKind(_ name: String) -> AULobbyEntity.Kind {
        let lower = name.lowercased()
        let organisationMarkers = ["ltd", "limited", "pty", "inc", "association", "council",
                                   "university", "party", "group", "institute", "foundation",
                                   "trust", "company", "corporation", "union", "club",
                                   "charity", "committee", "department", "authority"]
        if organisationMarkers.contains(where: { lower.contains($0) }) { return .organisation }
        return .other
    }

    /// RFC-4180-style CSV reader with support for quoted commas, doubled
    /// quotes and embedded newlines. Bounded to the fields in these exports.
    private static func parseCSV(_ text: String) -> [[String]] {
        let chars = Array(text)
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var i = 0

        func finishField() {
            row.append(field)
            field = ""
        }
        func finishRow() {
            finishField()
            if !row.allSatisfy({ $0.isEmpty }) { rows.append(row) }
            row = []
        }

        while i < chars.count {
            let c = chars[i]
            if quoted {
                if c == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" {
                        field.append("\"")
                        i += 2
                        continue
                    }
                    quoted = false
                    i += 1
                    continue
                }
                field.append(c)
                i += 1
                continue
            }
            switch c {
            case "\"": quoted = true; i += 1
            case ",": finishField(); i += 1
            case "\r":
                if i + 1 < chars.count, chars[i + 1] == "\n" { i += 1 }
                finishRow(); i += 1
            case "\n": finishRow(); i += 1
            default: field.append(c); i += 1
            }
        }
        if !field.isEmpty || !row.isEmpty { finishRow() }
        return rows
    }
}
