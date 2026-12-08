import Foundation
import MLXLMCommon
import SwiftMaestroKit

// MARK: - Australian lobbying seed index tools
//
// The seed index gives the OSINT agent a warm start: known entities arrive with
// their public-record relationships already drawn in the profile graph.

extension MaestroTools {

    static func registerAULobbySeedTools() async {
        await ToolRegistry.shared.register([
            ToolDefinition(
                name: "au_lobby_seed_refresh", spec: auLobbySeedSpecs[0],
                category: ToolCategory.memory.rawValue,
                handler: { call in await auLobbySeedRefresh(call) }),
            ToolDefinition(
                name: "au_lobby_seed_status", spec: auLobbySeedSpecs[1],
                category: ToolCategory.memory.rawValue,
                handler: { _ in await auLobbySeedStatus() }),
            ToolDefinition(
                name: "au_lobby_seed_lookup", spec: auLobbySeedSpecs[2],
                category: ToolCategory.memory.rawValue,
                handler: { call in await auLobbySeedLookup(call) }),
            ToolDefinition(
                name: "au_lobby_seed_export", spec: auLobbySeedSpecs[3],
                category: ToolCategory.memory.rawValue,
                handler: { _ in await auLobbySeedExport() }),
            ToolDefinition(
                name: "au_lobby_seed_import_csv", spec: auLobbySeedSpecs[4],
                category: ToolCategory.memory.rawValue,
                handler: { call in await auLobbySeedImportCSV(call) }),
            ToolDefinition(
                name: "au_lobby_seed_import_maestrodb",
                spec: auLobbySeedSpecs[5],
                category: ToolCategory.osint.rawValue,
                handler: { call in await auLobbySeedImportMaestroDB(call) }),
            ToolDefinition(
                name: "au_lobby_seed_build_clean_view",
                spec: auLobbySeedSpecs[6],
                category: ToolCategory.osint.rawValue,
                handler: { call in await auLobbySeedBuildCleanView(call) }),
        ])
    }

    private static var auLobbySeedSpecs: [ToolSpec] {
        [
            rawSpec("au_lobby_seed_refresh",
                "Refresh the local Australian lobbying seed index from machine-readable "
                + "public sources (lobbyist registers, Parliament, AEC, ACNC via data.gov.au). "
                + "Use when the index is stale or the user asks for an update. Returns counts "
                + "per source; refresh runs at most once per 24 hours unless force is true.",
                properties: [
                    "force": ["type": "boolean", "description": "Refresh even if recently updated."],
                ], required: []),
            rawSpec("au_lobby_seed_status",
                "Report the age, counts and per-source provenance of the local Australian "
                + "lobbying seed index.",
                properties: [:], required: []),
            rawSpec("au_lobby_seed_lookup",
                "Look up an organisation, charity, co-operative, religious or political group, "
                + "or a lobbying-linked person in the seed index. Call this BEFORE "
                + "au_lobby_sweep when the name may already be known: it imports confirmed "
                + "entities and their relationships into the active OSINT profile with graph "
                + "edges already drawn.",
                properties: [
                    "query": ["type": "string", "description": "Name or alias to resolve."],
                ], required: ["query"]),
            rawSpec("au_lobby_seed_export",
                "Return the paths of the publishable seed pack (index.json + manifest.json). "
                + "The manifest carries a SHA-256 checksum; publish both files together.",
                properties: [:], required: []),
            rawSpec("au_lobby_seed_import_csv",
                "Import a directory of compiled Australian influence CSVs into the seed index. "
                + "Each row is an edge (Entity Name -> Connected Entity, Connection Type, Year, "
                + "Source). Only use files that have passed the two-stage malware scan. Rows are "
                + "tagged with an 'it:' source so third-party data is not republished by accident.",
                properties: [
                    "directory": ["type": "string", "description": "Folder containing the CSV files."],
                ], required: ["directory"]),
            rawSpec("au_lobby_seed_import_maestrodb",
                "Turn the Australian lobbying seed index into a real, queryable MaestroDB base. "
                + "Creates or updates Entities, Relations and Sources tables and upserts rows by "
                + "stable ID, so re-running never duplicates records. Use this when the "
                + "investigator wants a persistent case DB rather than OSINT Profile cards.",
                properties: [
                    "base": ["type": "string", "description": "MaestroDB base name (default 'Australian Lobbying Seed')."],
                    "limit": ["type": "integer", "description": "Optional cap on entities/relations imported (0 = all)."],
                ], required: []),
            rawSpec("au_lobby_seed_build_clean_view",
                "Build a SEPARATE, cleaned MaestroDB base from the seed index. The original "
                + "base is left untouched. Self-loops and noisy descriptive entity names "
                + "(job titles, long diary lists) are excluded and recorded in an Excluded "
                + "table with the reason, so nothing is silently lost. Relations carry a "
                + "Source Class (diary / donation / register) for filtering. Always writes "
                + "to its own dedicated base; it can never modify the original import.",
                properties: [:], required: []),
        ]
    }

    private struct SeedRefreshArgs: Decodable {
        let force: Bool?
    }

    private struct SeedLookupArgs: Decodable {
        let query: String?
        let agent_id: String?
    }

    private struct SeedImportArgs: Decodable {
        let directory: String?
    }

    private struct SeedDBImportArgs: Decodable {
        let base: String?
        let limit: LenientInt?
    }

    // MARK: - Handlers

    private static func auLobbySeedRefresh(_ call: ToolCall) async -> String {
        let force = decodeArgs(call, as: SeedRefreshArgs.self)?.force ?? false
        do {
            let index = try await AULobbySeedStore.shared.refreshIfStale(force: force)
            return jsonString([
                "success": true,
                "generated_at": ISO8601DateFormatter().string(from: index.generatedAt),
                "entity_count": index.entities.count,
                "relation_count": index.relations.count,
                "sources": index.sources.map { [
                    "name": $0.name, "count": $0.count, "sha256": $0.sha256,
                ] as [String: Any] },
                "note": "NSW/VIC/WA lobby registers are HTML-only and need the interactive "
                    + "lobbyist_hil_scan tool; they are not part of unattended refresh.",
            ])
        } catch {
            return errorJSON("seed refresh failed: \(error.localizedDescription)")
        }
    }

    private static func auLobbySeedStatus() async -> String {
        await AULobbySeedStore.shared.status()
    }

    private static func auLobbySeedExport() async -> String {
        let paths = await AULobbySeedStore.shared.exportPaths()
        return jsonString([
            "index": paths.first ?? "",
            "manifest": paths.count > 1 ? paths[1] : "",
            "note": "Publish both files over HTTPS together. Verify SHA-256 from manifest "
                + "before importing on another machine.",
        ])
    }

    private static func auLobbySeedLookup(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: SeedLookupArgs.self),
              let query = args.query?.trimmingCharacters(in: .whitespacesAndNewlines),
              !query.isEmpty else {
            return errorJSON("'query' is required")
        }
        guard let agentID = args.agent_id, let agentUUID = UUID(uuidString: agentID) else {
            return errorJSON("agent_id unavailable")
        }

        let index = await AULobbySeedStore.shared.current()
        let matches = Array(index.entities(matching: query).prefix(12))
        guard !matches.isEmpty else {
            return jsonString([
                "query": query, "count": 0,
                "note": "No indexed entity yet — proceed with au_lobby_sweep and "
                    + "add new findings to the profile.",
            ])
        }

        // Pull direct neighbours so the imported subgraph has edges.
        var entityByID: [String: AULobbyEntity] = [:]
        for entity in matches { entityByID[entity.id] = entity }
        var relationList: [AULobbyRelation] = []
        for match in matches {
            for relation in index.relations(involving: match.id).prefix(25) {
                guard relationList.count < 60 else { break }
                relationList.append(relation)
                let otherID = relation.sourceID == match.id ? relation.targetID : relation.sourceID
                if entityByID[otherID] == nil, let other = index.entity(withID: otherID),
                   entityByID.count < 24 { entityByID[otherID] = other }
            }
        }

        // Build findings first, then wire relatedFindingIDs so OSINTGraphBuilder
        // draws "linked profile" edges between the imported entities.
        var findingsByEntity: [String: OSINTProfileFinding] = [:]
        var findingIDByEntity: [String: UUID] = [:]
        for entity in entityByID.values {
            var notes: [String] = []
            for (key, value) in entity.identifiers where !value.isEmpty {
                notes.append("\(key): \(value)")
            }
            for (key, value) in entity.attributes where !value.isEmpty {
                notes.append("\(key): \(value)")
            }
            let finding = OSINTProfileFinding(
                entityType: seedEntityType(entity.kind),
                value: entity.name,
                label: "Seed index — \(entity.source)",
                source: "au_lobby_seed",
                sourceURL: entity.sourceURL,
                confidence: .high,
                verificationStatus: .unverified,
                notes: notes.isEmpty ? nil : notes.joined(separator: " · ")
            )
            findingsByEntity[entity.id] = finding
            findingIDByEntity[entity.id] = finding.id
        }
        for relation in relationList {
            guard var sourceFinding = findingsByEntity[relation.sourceID],
                  let targetFindingID = findingIDByEntity[relation.targetID],
                  !sourceFinding.relatedFindingIDs.contains(targetFindingID) else { continue }
            sourceFinding.relatedFindingIDs.append(targetFindingID)
            findingsByEntity[relation.sourceID] = sourceFinding
        }

        let findings = findingsByEntity.values.sorted { $0.nameOrder < $1.nameOrder }
        let imported: UUID? = await MainActor.run {
            guard let store = osintProfileStore else { return nil }
            store.addFindings(findings, for: agentUUID)
            return store.activeProfileID(for: agentUUID)
        }

        let payload: [String: Any] = [
            "query": query,
            "entity_count": findings.count,
            "relation_count": relationList.count,
            "entities": entityByID.values.sorted { $0.name < $1.name }.map { entity in
                [
                    "id": entity.id, "kind": entity.kind.rawValue, "name": entity.name,
                    "source": entity.source, "source_url": entity.sourceURL as Any,
                    "identifiers": entity.identifiers,
                ] as [String: Any]
            },
            "relations": relationList.map { [
                "from": $0.sourceID, "relation": $0.relation, "to": $0.targetID,
                "source": $0.source, "confidence": $0.confidence,
            ] as [String: Any] },
            "profile_id": imported?.uuidString as Any,
            "note": "Imported as unverified findings with graph edges. Review them in the "
                + "Profile panel, then call au_lobby_sweep for live corroboration.",
        ]
        return jsonString(payload)
    }

    private static func auLobbySeedImportCSV(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: SeedImportArgs.self),
              let directory = args.directory?.trimmingCharacters(in: .whitespacesAndNewlines),
              !directory.isEmpty else {
            return errorJSON("'directory' is required")
        }
        let store = AULobbySeedStore.shared
        let current = await store.current()
        let (updated, report) = await AULobbySeedCSVImporter.import(directory: directory, into: current)
        do {
            try await store.install(updated)
        } catch {
            return errorJSON("imported in memory but failed to save: \(error.localizedDescription)")
        }
        return jsonString([
            "success": true,
            "files": report.files,
            "rows_read": report.rowsRead,
            "entities_added": report.entitiesAdded,
            "relations_added": report.relationsAdded,
            "skipped_rows": report.skippedRows,
            "sources": report.sources,
            "note": "Third-party compiled data is tagged 'it:'. Verify redistribution terms "
                + "before publishing a pack that contains it.",
        ])
    }

    /// Deterministic seed index → MaestroDB import. Uses stable IDs as upsert
    /// keys so repeated runs update the case DB instead of duplicating it.
    private static func auLobbySeedImportMaestroDB(_ call: ToolCall) async -> String {
        let args = decodeArgs(call, as: SeedDBImportArgs.self)
        let baseName = args?.base?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedBase = baseName?.isEmpty == false ? baseName! : "Australian Lobbying Seed"
        let limit = max(args?.limit?.value ?? 0, 0)
        let index = await AULobbySeedStore.shared.current()

        do {
            let database = MaestroDBDatabase.shared
            let base: MaestroBase
            if let existing = (try database.bases()).first(where: {
                $0.name.caseInsensitiveCompare(resolvedBase) == .orderedSame
            }) {
                base = existing
            } else {
                base = try database.createBase(name: resolvedBase, icon: "building.columns")
            }

            func table(named name: String) throws -> DBTable {
                if let existing = (try database.tables(baseID: base.id)).first(where: {
                    $0.name.caseInsensitiveCompare(name) == .orderedSame
                }) { return existing }
                return try database.createTable(baseID: base.id, name: name)
            }
            let entitiesTable = try table(named: "Entities")
            let relationsTable = try table(named: "Relations")
            let sourcesTable = try table(named: "Sources")

            var entityFields = try seedFieldMap(entitiesTable.id, database)
            var relationFields = try seedFieldMap(relationsTable.id, database)
            var sourceFields = try seedFieldMap(sourcesTable.id, database)
            var createdFields: [String] = []

            let dateFormatter = ISO8601DateFormatter()
            func dateValue(_ date: Date) -> String {
                MaestroDBCoercion.canonical(dateFormatter.string(from: date), for: .date) ?? ""
            }

            let entityIDField = try seedEnsureField("Entity ID", .text, entitiesTable.id,
                                                     &entityFields, &createdFields, database)
            _ = try seedEnsureField("Name", .text, entitiesTable.id, &entityFields, &createdFields, database)
            _ = try seedEnsureField("Kind", .text, entitiesTable.id, &entityFields, &createdFields, database)
            _ = try seedEnsureField("Source", .text, entitiesTable.id, &entityFields, &createdFields, database)
            _ = try seedEnsureField("Source URL", .url, entitiesTable.id, &entityFields, &createdFields, database)
            _ = try seedEnsureField("Description", .longText, entitiesTable.id, &entityFields, &createdFields, database)
            _ = try seedEnsureField("Identifiers", .longText, entitiesTable.id, &entityFields, &createdFields, database)
            _ = try seedEnsureField("Attributes", .longText, entitiesTable.id, &entityFields, &createdFields, database)
            _ = try seedEnsureField("First Seen", .date, entitiesTable.id, &entityFields, &createdFields, database)
            _ = try seedEnsureField("Last Seen", .date, entitiesTable.id, &entityFields, &createdFields, database)

            _ = try seedEnsureField("Relation ID", .text, relationsTable.id,
                                                       &relationFields, &createdFields, database)
            _ = try seedEnsureField("From", .relation, relationsTable.id, &relationFields,
                                    &createdFields, database, config: ["table": entitiesTable.id])
            _ = try seedEnsureField("Relation", .text, relationsTable.id, &relationFields, &createdFields, database)
            _ = try seedEnsureField("To", .relation, relationsTable.id, &relationFields,
                                    &createdFields, database, config: ["table": entitiesTable.id])
            _ = try seedEnsureField("Source", .text, relationsTable.id, &relationFields, &createdFields, database)
            _ = try seedEnsureField("Source URL", .url, relationsTable.id, &relationFields, &createdFields, database)
            _ = try seedEnsureField("Confidence", .number, relationsTable.id, &relationFields, &createdFields, database)
            _ = try seedEnsureField("Observed At", .date, relationsTable.id, &relationFields, &createdFields, database)

            _ = try seedEnsureField("Name", .text, sourcesTable.id, &sourceFields, &createdFields, database)
            _ = try seedEnsureField("Count", .number, sourcesTable.id, &sourceFields, &createdFields, database)
            _ = try seedEnsureField("Retrieved At", .date, sourcesTable.id, &sourceFields, &createdFields, database)
            _ = try seedEnsureField("SHA256", .text, sourcesTable.id, &sourceFields, &createdFields, database)
            _ = try seedEnsureField("Licence", .longText, sourcesTable.id, &sourceFields, &createdFields, database)

            let entities = limit > 0 ? Array(index.entities.prefix(limit)) : index.entities
            let relations = limit > 0 ? Array(index.relations.prefix(limit)) : index.relations

            let entityRecords: [[String: String]] = entities.map { entity in
                [
                    "entity id": entity.id,
                    "name": entity.name,
                    "kind": entity.kind.rawValue,
                    "source": entity.source,
                    "source url": entity.sourceURL ?? "",
                    "description": entity.description ?? "",
                    "identifiers": Self.seedJSONString(entity.identifiers),
                    "attributes": Self.seedJSONString(entity.attributes),
                    "first seen": dateValue(entity.firstSeenAt),
                    "last seen": dateValue(entity.lastSeenAt),
                ]
            }
            let entityUpsert = try seedUpsertRows(
                tableID: entitiesTable.id, fieldIDs: entityFields,
                keyField: "entity id", records: entityRecords, database: database)

            var entityRowIDs: [String: String] = [:]
            for row in try database.rows(tableID: entitiesTable.id) {
                let key = row.value(for: entityIDField).lowercased()
                if !key.isEmpty, entityRowIDs[key] == nil { entityRowIDs[key] = row.id }
            }

            let relationRecords: [[String: String]] = relations.compactMap { relation in
                guard let from = entityRowIDs[relation.sourceID.lowercased()],
                      let to = entityRowIDs[relation.targetID.lowercased()] else { return nil }
                return [
                    "relation id": relation.id,
                    "from": from,
                    "relation": relation.relation,
                    "to": to,
                    "source": relation.source,
                    "source url": relation.sourceURL ?? "",
                    "confidence": String(format: "%.2f", relation.confidence),
                    "observed at": dateValue(relation.observedAt),
                ]
            }
            let relationUpsert = try seedUpsertRows(
                tableID: relationsTable.id, fieldIDs: relationFields,
                keyField: "relation id", records: relationRecords, database: database)

            let sourceRecords: [[String: String]] = index.sources.map { source in
                [
                    "name": source.name,
                    "count": String(source.count),
                    "retrieved at": dateValue(source.retrievedAt),
                    "sha256": source.sha256,
                    "licence": source.licence ?? "",
                ]
            }
            _ = try seedEnsureField("Name", .text, sourcesTable.id, &sourceFields, &createdFields, database)
            let sourceUpsert = try seedUpsertRows(
                tableID: sourcesTable.id, fieldIDs: sourceFields,
                keyField: "name", records: sourceRecords, database: database)

            return jsonString([
                "success": true,
                "base": base.name,
                "base_id": base.id,
                "tables": [
                    "entities": entitiesTable.id,
                    "relations": relationsTable.id,
                    "sources": sourcesTable.id,
                ],
                "entities_in_index": index.entities.count,
                "entities_inserted": entityUpsert.inserted,
                "entities_updated": entityUpsert.updated,
                "relations_in_index": index.relations.count,
                "relations_inserted": relationUpsert.inserted,
                "relations_updated": relationUpsert.updated,
                "relations_unresolved": relations.count - relationRecords.count,
                "sources_inserted": sourceUpsert.inserted,
                "sources_updated": sourceUpsert.updated,
                "fields_created": createdFields,
                "generated_at": dateFormatter.string(from: index.generatedAt),
                "note": "MaestroDB is now the persistent case DB. OSINT Profile cards remain "
                    + "working notes for investigator review.",
            ])
        } catch {
            return errorJSON("MaestroDB import failed: \(error.localizedDescription)")
        }
    }

    /// Build a separate cleaned base without touching the original import.
    private static func auLobbySeedBuildCleanView(_ call: ToolCall) async -> String {
        // Never accept a base name from the model: a small model previously
        // passed the original import base and polluted it with Excluded rows
        // instead of creating a separate cleaned base.
        let baseName = "Australian Lobbying Seed — Clean"
        let index = await AULobbySeedStore.shared.current()

        do {
            let database = MaestroDBDatabase.shared
            let base: MaestroBase
            if let existing = (try database.bases()).first(where: {
                $0.name.caseInsensitiveCompare(baseName) == .orderedSame
            }) {
                base = existing
            } else {
                base = try database.createBase(name: baseName, icon: "building.columns")
            }

            func table(named name: String) throws -> DBTable {
                if let existing = (try database.tables(baseID: base.id)).first(where: {
                    $0.name.caseInsensitiveCompare(name) == .orderedSame
                }) { return existing }
                return try database.createTable(baseID: base.id, name: name)
            }
            let entitiesTable = try table(named: "Entities")
            let relationsTable = try table(named: "Relations")
            let excludedTable = try table(named: "Excluded")

            var entityFields = try seedFieldMap(entitiesTable.id, database)
            var relationFields = try seedFieldMap(relationsTable.id, database)
            var excludedFields = try seedFieldMap(excludedTable.id, database)
            var created: [String] = []

            _ = try seedEnsureField("Entity ID", .text, entitiesTable.id, &entityFields, &created, database)
            _ = try seedEnsureField("Name", .text, entitiesTable.id, &entityFields, &created, database)
            _ = try seedEnsureField("Kind", .text, entitiesTable.id, &entityFields, &created, database)
            _ = try seedEnsureField("Source", .text, entitiesTable.id, &entityFields, &created, database)
            _ = try seedEnsureField("Source URL", .url, entitiesTable.id, &entityFields, &created, database)
            _ = try seedEnsureField("Source Class", .text, entitiesTable.id, &entityFields, &created, database)
            _ = try seedEnsureField("Relation ID", .text, relationsTable.id, &relationFields, &created, database)
            _ = try seedEnsureField("From", .relation, relationsTable.id, &relationFields,
                                    &created, database, config: ["table": entitiesTable.id])
            _ = try seedEnsureField("Relation", .text, relationsTable.id, &relationFields, &created, database)
            _ = try seedEnsureField("To", .relation, relationsTable.id, &relationFields,
                                    &created, database, config: ["table": entitiesTable.id])
            _ = try seedEnsureField("Source", .text, relationsTable.id, &relationFields, &created, database)
            _ = try seedEnsureField("Source Class", .text, relationsTable.id, &relationFields, &created, database)
            _ = try seedEnsureField("Confidence", .number, relationsTable.id, &relationFields, &created, database)
            _ = try seedEnsureField("Item ID", .text, excludedTable.id, &excludedFields, &created, database)
            _ = try seedEnsureField("Kind", .text, excludedTable.id, &excludedFields, &created, database)
            _ = try seedEnsureField("Reason", .text, excludedTable.id, &excludedFields, &created, database)
            _ = try seedEnsureField("Value", .longText, excludedTable.id, &excludedFields, &created, database)

            var excludedRecords: [[String: String]] = []
            func exclude(id: String, kind: String, reason: String, value: String) {
                guard excludedRecords.count < 5_000 else { return }
                excludedRecords.append([
                    "item id": id, "kind": kind,
                    "reason": reason, "value": String(value.prefix(500)),
                ])
            }

            let cleanEntities = index.entities.filter { entity in
                if seedCleanName(entity.name) { return true }
                exclude(id: entity.id, kind: "entity", reason: "descriptive or overlong name", value: entity.name)
                return false
            }
            let cleanEntityIDs = Set(cleanEntities.map(\.id))

            let cleanRelations = index.relations.filter { relation in
                if relation.sourceID == relation.targetID {
                    exclude(id: relation.id, kind: "relation", reason: "self-loop", value: relation.id)
                    return false
                }
                guard cleanEntityIDs.contains(relation.sourceID),
                      cleanEntityIDs.contains(relation.targetID) else {
                    exclude(id: relation.id, kind: "relation", reason: "noisy endpoint", value: relation.id)
                    return false
                }
                return true
            }

            let entityRecords: [[String: String]] = cleanEntities.map { entity in
                [
                    "entity id": entity.id,
                    "name": entity.name,
                    "kind": entity.kind.rawValue,
                    "source": entity.source,
                    "source url": entity.sourceURL ?? "",
                    "source class": seedSourceClass(entity.source),
                ]
            }
            let entityUpsert = try seedUpsertRows(
                tableID: entitiesTable.id, fieldIDs: entityFields,
                keyField: "entity id", records: entityRecords, database: database)

            let entityRowField = entityFields["entity id"]?.id ?? ""
            var entityRowIDs: [String: String] = [:]
            for row in try database.rows(tableID: entitiesTable.id) {
                let key = row.value(for: entityRowField)
                if !key.isEmpty, entityRowIDs[key] == nil { entityRowIDs[key] = row.id }
            }
            let relationRecords: [[String: String]] = cleanRelations.compactMap { relation in
                guard let from = entityRowIDs[relation.sourceID],
                      let to = entityRowIDs[relation.targetID] else { return nil }
                return [
                    "relation id": relation.id,
                    "from": from,
                    "relation": relation.relation,
                    "to": to,
                    "source": relation.source,
                    "source class": seedSourceClass(relation.source),
                    "confidence": String(format: "%.2f", relation.confidence),
                ]
            }
            let relationUpsert = try seedUpsertRows(
                tableID: relationsTable.id, fieldIDs: relationFields,
                keyField: "relation id", records: relationRecords, database: database)
            let excludedUpsert = try seedUpsertRows(
                tableID: excludedTable.id, fieldIDs: excludedFields,
                keyField: "item id", records: excludedRecords, database: database)

            return jsonString([
                "success": true,
                "base": base.name,
                "base_id": base.id,
                "tables": [
                    "entities": entitiesTable.id,
                    "relations": relationsTable.id,
                    "excluded": excludedTable.id,
                ],
                "entities_kept": cleanEntities.count,
                "entities_excluded": index.entities.count - cleanEntities.count,
                "entities_inserted": entityUpsert.inserted,
                "entities_updated": entityUpsert.updated,
                "relations_kept": cleanRelations.count,
                "relations_excluded": index.relations.count - cleanRelations.count,
                "relations_inserted": relationUpsert.inserted,
                "relations_updated": relationUpsert.updated,
                "excluded_rows": excludedUpsert.inserted + excludedUpsert.updated,
                "fields_created": created,
                "note": "Original 'Australian Lobbying Seed' base untouched. Excluded rows "
                    + "retain the reason; Source Class lets you filter diary noise.",
            ])
        } catch {
            return errorJSON("clean view failed: \(error.localizedDescription)")
        }
    }

    private static func seedCleanName(_ name: String) -> Bool {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.count >= 2, value.count <= 60 else { return false }
        // Quoted event titles and hashtag blobs are source-format noise too.
        return !value.contains(",") && !value.contains(";") && !value.contains("\n")
            && !value.contains("\"") && !value.contains("#")
    }

    private static func seedSourceClass(_ source: String) -> String {
        let lower = source.lowercased()
        if lower.contains("ministerial_diar") { return "diary" }
        if lower.contains("donation") || lower.contains("donor") { return "donation" }
        return "register"
    }

    // MARK: - Seed → MaestroDB helpers

    private static func seedFieldMap(
        _ tableID: String, _ database: MaestroDBDatabase
    ) throws -> [String: DBField] {
        var map: [String: DBField] = [:]
        for field in try database.fields(tableID: tableID) {
            let key = field.name.lowercased()
            if map[key] == nil { map[key] = field }
        }
        return map
    }

    @discardableResult
    private static func seedEnsureField(
        _ name: String,
        _ type: DBFieldType,
        _ tableID: String,
        _ fields: inout [String: DBField],
        _ created: inout [String],
        _ database: MaestroDBDatabase,
        config: [String: String] = [:]
    ) throws -> String {
        let key = name.lowercased()
        if let existing = fields[key] { return existing.id }
        let field = try database.addField(
            tableID: tableID, name: name, type: type, config: config)
        fields[key] = field
        created.append(name)
        return field.id
    }

    private static func seedUpsertRows(
        tableID: String,
        fieldIDs: [String: DBField],
        keyField: String,
        records: [[String: String]],
        database: MaestroDBDatabase
    ) throws -> (inserted: Int, updated: Int) {
        guard let keyFieldID = fieldIDs[keyField]?.id else { return (0, 0) }
        var rowsByKey: [String: DBRow] = [:]
        for row in try database.rows(tableID: tableID) {
            // Keys such as Relation ID are case-sensitive: 'works for' and
            // 'Works for' are distinct source rows. Never lowercase them.
            let key = row.value(for: keyFieldID).trimmingCharacters(in: .whitespacesAndNewlines)
            if !key.isEmpty, rowsByKey[key] == nil { rowsByKey[key] = row }
        }
        var inserted = 0
        var updated = 0
        for record in records {
            guard let key = record[keyField]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !key.isEmpty else { continue }
            if let row = rowsByKey[key] {
                for (name, value) in record {
                    guard let fieldID = fieldIDs[name]?.id else { continue }
                    try database.setCell(rowID: row.id, fieldID: fieldID, value: value)
                }
                updated += 1
            } else {
                var values: [String: String] = [:]
                for (name, value) in record {
                    if let fieldID = fieldIDs[name]?.id { values[fieldID] = value }
                }
                let row = try database.addRow(tableID: tableID, values: values)
                rowsByKey[key] = row
                inserted += 1
            }
        }
        return (inserted, updated)
    }

    private static func seedJSONString(_ value: [String: String]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: value),
              let string = String(data: data, encoding: .utf8) else { return "{}" }
        return string
    }

    private static func seedEntityType(_ kind: AULobbyEntity.Kind) -> OSINTEntityType {
        switch kind {
        case .person: return .name
        case .organisation, .charity, .cooperative, .religiousGroup, .politicalGroup:
            return .organization
        case .other: return .other
        }
    }
}

private extension OSINTProfileFinding {
    /// Stable sort key used only for deterministic tool output.
    var nameOrder: String { "\(value)|\(id.uuidString)" }
}
