import Foundation
import MLXLMCommon
import SwiftMaestroKit

// MARK: - Australian Government Data Tools
//
// Pre-wired readers for data.gov.au's CKAN catalogue. Agents can discover a
// dataset, inspect its datastore-backed resources, and import clean rows
// straight into a MaestroDB table — no CSV round-trip through the filesystem.

extension MaestroTools {

    static func registerAustralianDataTools() async {
        await ToolRegistry.shared.register([
            ToolDefinition(
                name: "ckan_search",
                spec: australianDataToolSpecs[0],
                category: ToolCategory.osint.rawValue,
                handler: { call in await ckanSearch(call) }),
            ToolDefinition(
                name: "ckan_records",
                spec: australianDataToolSpecs[1],
                category: ToolCategory.osint.rawValue,
                handler: { call in await ckanRecords(call) }),
            ToolDefinition(
                name: "ckan_import_maestrodb",
                spec: australianDataToolSpecs[2],
                category: ToolCategory.osint.rawValue,
                handler: { call in await ckanImportMaestroDB(call) }),
            ToolDefinition(
                name: "au_members",
                spec: australianDataToolSpecs[3],
                category: ToolCategory.osint.rawValue,
                handler: { call in await auMembers(call) }),
            ToolDefinition(
                name: "au_divisions",
                spec: australianDataToolSpecs[4],
                category: ToolCategory.osint.rawValue,
                handler: { call in await auDivisions(call) }),
            ToolDefinition(
                name: "aec_elected",
                spec: australianDataToolSpecs[5],
                category: ToolCategory.osint.rawValue,
                handler: { call in await aecElected(call) }),
            ToolDefinition(
                name: "tvfy_division_votes",
                spec: australianDataToolSpecs[6],
                category: ToolCategory.osint.rawValue,
                handler: { call in await tvfyDivisionVotes(call) }),
            ToolDefinition(
                name: "au_import_members",
                spec: australianDataToolSpecs[7],
                category: ToolCategory.osint.rawValue,
                handler: { call in await auImportMembers(call) }),
            ToolDefinition(
                name: "lobbyist_search",
                spec: australianDataToolSpecs[8],
                category: ToolCategory.osint.rawValue,
                handler: { call in await lobbyistSearch(call) }),
            ToolDefinition(
                name: "lobbyist_import_maestrodb",
                spec: australianDataToolSpecs[9],
                category: ToolCategory.osint.rawValue,
                handler: { call in await lobbyistImportMaestroDB(call) }),
            ToolDefinition(
                name: "au_state_members",
                spec: australianDataToolSpecs[10],
                category: ToolCategory.osint.rawValue,
                handler: { call in await auStateMembers(call) }),
            ToolDefinition(
                name: "au_lobby_sweep",
                spec: auLobbySweepSpec,
                category: ToolCategory.memory.rawValue,
                handler: { call in await auLobbySweep(call) }),
        ])
    }

    private static var australianDataToolSpecs: [ToolSpec] {
        [
            rawSpec("ckan_search",
                "Search data.gov.au (Australian Government CKAN catalogue) for "
                + "datasets. Returns titles, ids and resources; only resources "
                + "with datastore_active true have queryable rows. Useful for "
                + "ASIC company data, ACNC charity statements, FOI statistics, "
                + "electoral boundaries and parliamentary records.",
                properties: [
                    "query": ["type": "string", "description": "Search term, e.g. 'ASIC', 'political donations', 'electorate'."],
                    "rows": ["type": "integer", "description": "Maximum datasets to return (default 20, max 1000)."],
                ], required: ["query"]),
            rawSpec("ckan_records",
                "Read rows from a datastore-backed data.gov.au resource. Use "
                + "ckan_search then the dataset's resource id. Supports full-text "
                + "q and offset paging.",
                properties: [
                    "resource_id": ["type": "string", "description": "CKAN resource UUID with datastore_active true."],
                    "query": ["type": "string", "description": "Optional full-text search within the resource."],
                    "limit": ["type": "integer", "description": "Rows to return (default 50, max 1000)."],
                    "offset": ["type": "integer", "description": "Rows to skip for paging."],
                ], required: ["resource_id"]),
            rawSpec("ckan_import_maestrodb",
                "Import rows from a data.gov.au datastore resource directly into "
                + "a MaestroDB table. Creates the base/table/fields if needed, "
                + "infers field types and coerces every value. Use for building "
                + "a local copy of ASIC, ACNC or other government datasets.",
                properties: [
                    "resource_id": ["type": "string", "description": "CKAN resource UUID with datastore_active true."],
                    "table": ["type": "string", "description": "MaestroDB table name to create or reuse."],
                    "base": ["type": "string", "description": "MaestroDB base name (default 'Research')."],
                    "query": ["type": "string", "description": "Optional full-text filter on the source rows."],
                    "limit": ["type": "integer", "description": "Rows to import (default 200, max 1000)."],
                ], required: ["resource_id", "table"]),
            rawSpec("au_members",
                "List Australian federal MPs and senators from the no-auth "
                + "OpenAustralia XML mirror. Includes party, electorate/state and "
                + "term dates; historical terms are available for position history.",
                properties: [
                    "house": ["type": "string", "description": "'representatives', 'senate' or 'all' (default)."],
                    "current_only": ["type": "boolean", "description": "Only members whose term ends 9999-12-31 (default true)."],
                ], required: []),
            rawSpec("au_divisions",
                "Read the official APH House divisions RSS feed: live division "
                + "titles, motion text, result (ayes/noes), mover and detail URL. "
                + "Aggregate only — use tvfy_division_votes for per-MP stances.",
                properties: [:], required: []),
            rawSpec("aec_elected",
                "Read elected members from the AEC results archive CSV. Election "
                + "ids: 2025 = 31496, 2022 = 27966, 2019 = 24310.",
                properties: [
                    "election_id": ["type": "string", "description": "AEC election id, e.g. '31496'."],
                    "chamber": ["type": "string", "description": "'house' (default) or 'senate'."],
                ], required: ["election_id"]),
            rawSpec("tvfy_division_votes",
                "Get every MP's vote stance in one They Vote For You division, "
                + "with the linked bill. Needs a theyvoteforyou-api secret (free "
                + "account on theyvoteforyou.org.au). Use au_divisions to find "
                + "recent division ids, or tvfy division listings with your key.",
                properties: [
                    "division_id": ["type": "string", "description": "They Vote For You division id."],
                ], required: ["division_id"]),
            rawSpec("au_import_members",
                "Import Australian MPs/senators from OpenAustralia XML straight "
                + "into a MaestroDB table, with Name, Party, Electorate, Chamber, "
                + "Start and End fields.",
                properties: [
                    "house": ["type": "string", "description": "'representatives', 'senate' or 'all' (default)."],
                    "current_only": ["type": "boolean", "description": "Only current members (default true)."],
                    "base": ["type": "string", "description": "MaestroDB base name (default 'Political Watch')."],
                    "table": ["type": "string", "description": "MaestroDB table name (default 'People')."],
                ], required: []),
            rawSpec("lobbyist_search",
                "Search Australian lobbyist registers. 'federal' uses the "
                + "Attorney-General's Department JSON API (clients, lobbyists, "
                + "organisations); 'sa' and 'qld' use their public APIs; 'all' "
                + "queries all three. NSW/VIC/WA are HTML-only — use lobbyist_hil_scan for those.",
                properties: [
                    "source": ["type": "string", "description": "'federal', 'sa', 'qld' or 'all' (default)."],
                    "query": ["type": "string", "description": "Optional name filter (federal only)."],
                    "page": ["type": "integer", "description": "Federal result page (default 1)."],
                ], required: []),
            rawSpec("lobbyist_import_maestrodb",
                "Import lobbyist register entries into a MaestroDB table with "
                + "Name, Role, Organisation, ABN, Registered and Status fields.",
                properties: [
                    "source": ["type": "string", "description": "'federal', 'sa', 'qld' or 'all' (default)."],
                    "query": ["type": "string", "description": "Optional name filter (federal only)."],
                    "base": ["type": "string", "description": "MaestroDB base name (default 'Political Watch')."],
                    "table": ["type": "string", "description": "MaestroDB table name (default 'Organisations')."],
                ], required: []),
            rawSpec("au_state_members",
                "List current state MPs from clean machine-readable sources: "
                + "Victoria's official members CSV and Queensland Parliament's "
                + "open members API. Other states publish HTML/PDF only.",
                properties: [
                    "state": ["type": "string", "description": "'vic', 'qld' or 'all' (default)."],
                ], required: []),
        ]
    }

    // MARK: - Args

    private struct CKANSearchArgs: Decodable {
        let query: String?
        let rows: LenientInt?
    }

    private struct CKANRecordsArgs: Decodable {
        let resource_id: String?
        let query: String?
        let limit: LenientInt?
        let offset: LenientInt?
    }

    private struct CKANImportArgs: Decodable {
        let resource_id: String?
        let table: String?
        let base: String?
        let query: String?
        let limit: LenientInt?
    }

    private struct AUMembersArgs: Decodable {
        let house: String?
        let current_only: LenientBool?
    }

    private struct AEElectedArgs: Decodable {
        let election_id: String?
        let chamber: String?
    }

    private struct TVFYVotesArgs: Decodable {
        let division_id: String?
    }

    private struct AUImportArgs: Decodable {
        let house: String?
        let current_only: LenientBool?
        let base: String?
        let table: String?
    }

    private struct LobbyistArgs: Decodable {
        let source: String?
        let query: String?
        let page: LenientInt?
        let base: String?
        let table: String?
    }

    private struct AUStateMembersArgs: Decodable {
        let state: String?
    }

    // MARK: - Handlers

    private static func ckanSearch(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: CKANSearchArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        let query = args.query?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !query.isEmpty else { return errorJSON("provide a 'query'") }
        guard let page = await CKANDataGovService.shared.search(
            query: query, rows: args.rows?.value ?? 20) else {
            return errorJSON("data.gov.au search failed")
        }
        return jsonString([
            "success": true,
            "count": page.count,
            "datasets": page.datasets.map { dataset in
                [
                    "id": dataset.id,
                    "name": dataset.name,
                    "title": dataset.title,
                    "organization": dataset.organization ?? NSNull(),
                    "modified": dataset.modified ?? NSNull(),
                    "notes": dataset.notes ?? NSNull(),
                    "resources": dataset.resources.map { resource in
                        [
                            "id": resource.id,
                            "name": resource.name,
                            "format": resource.format,
                            "datastore_active": resource.datastoreActive,
                            "url": resource.downloadURL ?? NSNull(),
                        ] as [String: Any]
                    },
                ] as [String: Any]
            },
        ])
    }

    private static func ckanRecords(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: CKANRecordsArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        let resourceID = args.resource_id?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !resourceID.isEmpty else { return errorJSON("provide a 'resource_id'") }
        guard let page = await CKANDataGovService.shared.records(
            resourceID: resourceID,
            query: args.query,
            limit: args.limit?.value ?? 50,
            offset: args.offset?.value ?? 0) else {
            return errorJSON("datastore_search failed for this resource (it may not be datastore-backed)")
        }
        return jsonString([
            "success": true,
            "total": page.total,
            "fields": page.fields,
            "records": page.records,
        ])
    }

    private static func ckanImportMaestroDB(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: CKANImportArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        let resourceID = args.resource_id?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let tableName = args.table?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !resourceID.isEmpty, !tableName.isEmpty else {
            return errorJSON("provide 'resource_id' and 'table'")
        }
        guard let page = await CKANDataGovService.shared.records(
            resourceID: resourceID, query: args.query,
            limit: args.limit?.value ?? 200, offset: 0) else {
            return errorJSON("datastore_search failed for this resource")
        }
        do {
            let report = try importCKANRows(
                page,
                baseName: args.base?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                    ? args.base! : "Research",
                tableName: tableName)
            return jsonString(report)
        } catch {
            return errorJSON(error.localizedDescription)
        }
    }

    private static func auStateMembers(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: AUStateMembersArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        let members = await AustralianParliamentService.shared.stateMembers(
            state: args.state ?? "all")
        return jsonString([
            "success": true,
            "count": members.count,
            "members": members.map { member in
                [
                    "name": "\(member.firstName) \(member.lastName)",
                    "party": member.party,
                    "electorate": member.electorate,
                    "house": member.house,
                ] as [String: Any]
            },
        ])
    }

    // MARK: - Lobbyist handlers

    private static func lobbyistEntries(
        source: String?, query: String?, page: Int?
    ) async -> [LobbyistEntry] {
        switch (source ?? "all").lowercased() {
        case "federal":
            return await LobbyistRegisterService.shared.federal(
                query: query ?? "", page: page ?? 1)
        case "sa", "south australia":
            return await LobbyistRegisterService.shared.southAustralia()
        case "qld", "queensland":
            return await LobbyistRegisterService.shared.queensland()
        default:
            return await LobbyistRegisterService.shared.all(query: query ?? "")
        }
    }

    private static func lobbyistSearch(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: LobbyistArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        let entries = await lobbyistEntries(
            source: args.source, query: args.query, page: args.page?.value)
        return jsonString([
            "success": true,
            "count": entries.count,
            "entries": entries.map { entry in
                [
                    "source": entry.source,
                    "name": entry.name,
                    "role": entry.role,
                    "organisation": entry.organisation,
                    "abn": entry.abn,
                    "registered": entry.registered,
                    "status": entry.status,
                    "url": entry.url ?? NSNull(),
                ] as [String: Any]
            },
        ])
    }

    private static func lobbyistImportMaestroDB(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: LobbyistArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        let entries = await lobbyistEntries(
            source: args.source, query: args.query, page: args.page?.value)
        do {
            let report = try importLobbyistEntries(
                entries,
                baseName: args.base?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                    ? args.base! : "Political Watch",
                tableName: args.table?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                    ? args.table! : "Organisations")
            return jsonString(report)
        } catch {
            return errorJSON(error.localizedDescription)
        }
    }

    // MARK: - Australian parliament handlers

    private static func auMembers(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: AUMembersArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        var members = await AustralianParliamentService.shared.members(
            house: args.house ?? "all")
        if args.current_only?.value ?? true {
            members = members.filter { $0.toDate == "9999-12-31" }
        }
        return jsonString([
            "success": true,
            "count": members.count,
            "members": members.map { member in
                [
                    "id": member.id,
                    "name": "\(member.firstName) \(member.lastName)",
                    "party": member.party,
                    "electorate": member.electorate,
                    "house": member.house,
                    "from": member.fromDate,
                    "to": member.toDate,
                ] as [String: Any]
            },
        ])
    }

    private static func auDivisions(_ call: ToolCall) async -> String {
        _ = call
        let divisions = await AustralianParliamentService.shared.aphDivisions()
        return jsonString([
            "success": true,
            "count": divisions.count,
            "divisions": divisions.map { division in
                [
                    "title": division.title,
                    "summary": division.summary,
                    "url": division.link,
                    "published": division.published,
                ] as [String: Any]
            },
        ])
    }

    private static func aecElected(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: AEElectedArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        let electionID = args.election_id?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !electionID.isEmpty else { return errorJSON("provide an 'election_id'") }
        let members = await AustralianParliamentService.shared.aecElected(
            electionID: electionID, chamber: args.chamber ?? "house")
        return jsonString([
            "success": true,
            "election_id": electionID,
            "count": members.count,
            "members": members.map { member in
                [
                    "name": member.name,
                    "party": member.party,
                    "party_abbreviation": member.partyAbbreviation,
                    "division": member.division,
                    "state": member.state,
                    "chamber": member.chamber,
                ] as [String: Any]
            },
        ])
    }

    private static func tvfyDivisionVotes(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: TVFYVotesArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        let divisionID = args.division_id?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !divisionID.isEmpty else { return errorJSON("provide a 'division_id'") }
        switch await AustralianParliamentService.shared.divisionVotes(divisionID: divisionID) {
        case .success(let votes):
            return jsonString([
                "success": true,
                "division_id": divisionID,
                "count": votes.count,
                "votes": votes.map { vote in
                    [
                        "division": vote.divisionName,
                        "date": vote.date,
                        "member": vote.memberName,
                        "electorate": vote.electorate,
                        "party": vote.party,
                        "stance": vote.stance,
                        "bill": vote.billTitle,
                        "bill_url": vote.billURL,
                    ] as [String: Any]
                },
            ])
        case .failure(let error):
            return errorJSON(error.localizedDescription)
        }
    }

    private static func auImportMembers(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: AUImportArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        var members = await AustralianParliamentService.shared.members(
            house: args.house ?? "all")
        if args.current_only?.value ?? true {
            members = members.filter { $0.toDate == "9999-12-31" }
        }
        do {
            let report = try importAUMembers(
                members,
                baseName: args.base?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                    ? args.base! : "Political Watch",
                tableName: args.table?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                    ? args.table! : "People")
            return jsonString(report)
        } catch {
            return errorJSON(error.localizedDescription)
        }
    }

    // MARK: - Import

    private static func importLobbyistEntries(
        _ entries: [LobbyistEntry], baseName: String, tableName: String
    ) throws -> [String: Any] {
        let database = MaestroDBDatabase.shared
        let base: MaestroBase
        if let existing = (try database.bases()).first(where: {
            $0.name.caseInsensitiveCompare(baseName) == .orderedSame
        }) {
            base = existing
        } else {
            base = try database.createBase(name: baseName, icon: "building.columns")
        }
        let table: DBTable
        if let existing = (try database.tables(baseID: base.id)).first(where: {
            $0.name.caseInsensitiveCompare(tableName) == .orderedSame
        }) {
            table = existing
        } else {
            table = try database.createTable(baseID: base.id, name: tableName)
        }

        var fieldID: [String: String] = [:]
        for field in try database.fields(tableID: table.id) {
            if fieldID[field.name.lowercased()] == nil { fieldID[field.name.lowercased()] = field.id }
        }
        var created: [String] = []
        for name in ["Name", "Role", "Organisation", "ABN", "Registered", "Status", "Source"] {
            if fieldID[name.lowercased()] == nil {
                let field = try database.addField(tableID: table.id, name: name, type: .text)
                fieldID[name.lowercased()] = field.id
                created.append(name)
            }
        }

        var added = 0
        for entry in entries {
            var values: [String: String] = [:]
            values[fieldID["name"] ?? ""] = entry.name
            values[fieldID["role"] ?? ""] = entry.role
            values[fieldID["organisation"] ?? ""] = entry.organisation
            values[fieldID["abn"] ?? ""] = entry.abn
            values[fieldID["registered"] ?? ""] = entry.registered
            values[fieldID["status"] ?? ""] = entry.status
            values[fieldID["source"] ?? ""] = entry.source
            _ = try database.addRow(tableID: table.id, values: values)
            added += 1
        }
        return [
            "success": true,
            "base": base.name,
            "table": table.name,
            "table_id": table.id,
            "rows_imported": added,
            "fields_created": created,
        ]
    }

    private static func importAUMembers(
        _ members: [AUMember], baseName: String, tableName: String
    ) throws -> [String: Any] {
        let database = MaestroDBDatabase.shared
        let base: MaestroBase
        if let existing = (try database.bases()).first(where: {
            $0.name.caseInsensitiveCompare(baseName) == .orderedSame
        }) {
            base = existing
        } else {
            base = try database.createBase(name: baseName, icon: "building.columns")
        }
        let table: DBTable
        if let existing = (try database.tables(baseID: base.id)).first(where: {
            $0.name.caseInsensitiveCompare(tableName) == .orderedSame
        }) {
            table = existing
        } else {
            table = try database.createTable(baseID: base.id, name: tableName)
        }

        var fieldID: [String: String] = [:]
        for field in try database.fields(tableID: table.id) {
            if fieldID[field.name.lowercased()] == nil { fieldID[field.name.lowercased()] = field.id }
        }
        var created: [String] = []
        for (name, type) in [
            ("Name", DBFieldType.text), ("Party", .text), ("Electorate", .text),
            ("Chamber", .text), ("Start", .date), ("End", .date),
        ] {
            if fieldID[name.lowercased()] == nil {
                let field = try database.addField(tableID: table.id, name: name, type: type)
                fieldID[name.lowercased()] = field.id
                created.append(name)
            }
        }

        var added = 0
        for member in members {
            var values: [String: String] = [:]
            values[fieldID["name"] ?? ""] = "\(member.firstName) \(member.lastName)".trimmingCharacters(in: .whitespaces)
            values[fieldID["party"] ?? ""] = member.party
            values[fieldID["electorate"] ?? ""] = member.electorate
            values[fieldID["chamber"] ?? ""] = member.house
            if let start = MaestroDBCoercion.canonical(member.fromDate, for: .date) {
                values[fieldID["start"] ?? ""] = start
            }
            // "9999-12-31" means still in office — leave End empty.
            if member.toDate != "9999-12-31",
               let end = MaestroDBCoercion.canonical(member.toDate, for: .date) {
                values[fieldID["end"] ?? ""] = end
            }
            _ = try database.addRow(tableID: table.id, values: values)
            added += 1
        }
        return [
            "success": true,
            "base": base.name,
            "table": table.name,
            "rows_imported": added,
            "fields_created": created,
            "table_id": table.id,
        ]
    }

    private static func importCKANRows(
        _ page: CKANRecordPage, baseName: String, tableName: String
    ) throws -> [String: Any] {
        let database = MaestroDBDatabase.shared

        let base: MaestroBase
        if let existing = (try database.bases()).first(where: {
            $0.name.caseInsensitiveCompare(baseName) == .orderedSame
        }) {
            base = existing
        } else {
            base = try database.createBase(name: baseName, icon: "building.columns")
        }

        let table: DBTable
        if let existing = (try database.tables(baseID: base.id)).first(where: {
            $0.name.caseInsensitiveCompare(tableName) == .orderedSame
        }) {
            table = existing
        } else {
            table = try database.createTable(baseID: base.id, name: tableName)
        }

        var fieldsByName: [String: DBField] = [:]
        for field in try database.fields(tableID: table.id) {
            if fieldsByName[field.name.lowercased()] == nil {
                fieldsByName[field.name.lowercased()] = field
            }
        }

        var createdFields: [String] = []
        for name in page.fields where !name.hasPrefix("_") {
            guard fieldsByName[name.lowercased()] == nil else { continue }
            let samples = page.records.compactMap { $0[name] }
            let type = MaestroDBCSV.inferType(values: samples)
            let field = try database.addField(tableID: table.id, name: name, type: type)
            fieldsByName[name.lowercased()] = field
            createdFields.append(name)
        }

        var added = 0
        var skippedCells = 0
        for record in page.records {
            var values: [String: String] = [:]
            for (key, raw) in record where !key.hasPrefix("_") {
                guard let field = fieldsByName[key.lowercased()] else { continue }
                guard let canonical = MaestroDBCoercion.canonical(raw, for: field.type) else {
                    skippedCells += 1
                    continue
                }
                values[field.id] = canonical
            }
            _ = try database.addRow(tableID: table.id, values: values)
            added += 1
        }

        return [
            "success": true,
            "base": base.name,
            "table": table.name,
            "table_id": table.id,
            "source_total": page.total,
            "rows_imported": added,
            "fields_created": createdFields,
            "skipped_cells": skippedCells,
        ]
    }

    // MARK: - Australian political-lobbying sweep
    //
    // One call to the public registers and corporate/charity sources most
    // relevant to the Australian lobbying supply chain. Tool-level fan-out
    // replaces several model-driven calls and needs no second model.

    private static var auLobbySweepSpec: ToolSpec {
        rawSpec("au_lobby_sweep",
            "One-call Australian political-lobbying sweep for a company, "
            + "co-operative, charity, religious group, political group, or a person "
            + "in the lobbying supply chain. Queries the federal/SA/QLD lobbyist "
            + "registers, Wikidata + OpenCorporates (jurisdiction au) and the "
            + "data.gov.au ASIC/ACNC catalogue in parallel, then records deduplicated "
            + "source-linked findings. Use public records only; do not target private "
            + "individuals unconnected to political lobbying.",
            properties: [
                "query": ["type": "string", "description": "Name of the organisation or lobbying-linked individual."],
                "kind": ["type": "string", "description": "'person', 'company' or 'auto' (default)."],
                "parent_finding_id": ["type": "string", "description": "Source finding id to link results to in the profile graph."],
            ], required: ["query"])
    }

    private struct AULobbySweepArgs: Decodable {
        let query: String?
        let kind: String?
        let parent_finding_id: String?
        let agent_id: String?
    }

    private static func auLobbySweep(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: AULobbySweepArgs.self),
              let query = args.query?.trimmingCharacters(in: .whitespacesAndNewlines),
              !query.isEmpty else {
            return errorJSON("'query' is required")
        }
        guard let agentID = args.agent_id, let agentUUID = UUID(uuidString: agentID) else {
            return errorJSON("agent_id unavailable")
        }
        let parentID = args.parent_finding_id.flatMap(UUID.init(uuidString:))

        async let registerEntries = lobbyistEntries(source: "all", query: query, page: 1)
        async let harvestJSON = MaestroTools.execute(ToolCall(function: .init(
            name: "entity_harvest",
            arguments: ["query": query, "kind": args.kind ?? "auto",
                        "jurisdiction": "au", "auto_record": false, "agent_id": agentID])))
        async let asicDatasets = MaestroTools.execute(ToolCall(function: .init(
            name: "ckan_search", arguments: ["query": "ASIC", "rows": 5])))
        async let acncDatasets = MaestroTools.execute(ToolCall(function: .init(
            name: "ckan_search", arguments: ["query": "ACNC", "rows": 5])))

        let entries = await registerEntries
        let harvest = await harvestJSON
        let asic = await asicDatasets
        let acnc = await acncDatasets

        var findings: [OSINTProfileFinding] = []
        var seen = Set<String>()
        for entry in entries {
            let labelRole = entry.role.isEmpty ? "" : " (\(entry.role))"
            let finding = OSINTProfileFinding(
                entityType: entry.organisation.isEmpty ? .name : .organization,
                value: entry.organisation.isEmpty ? entry.name : entry.organisation,
                label: "\(entry.source) lobbyist register — \(entry.name)\(labelRole)",
                source: "lobbyist:\(entry.source)",
                sourceURL: entry.url,
                confidence: .high,
                verificationStatus: .unverified,
                notes: [entry.role, entry.abn, entry.registered, entry.status]
                    .filter { !$0.isEmpty }.joined(separator: " · "),
                relatedFindingIDs: parentID.map { [$0] } ?? []
            )
            let key = "\(finding.source)|\(finding.value.lowercased())"
            if seen.insert(key).inserted { findings.append(finding) }
        }

        // entity_harvest ran with auto_record=false so results can be linked to
        // the source finding in the profile graph.
        let harvestDict = auSweepJSON(harvest)
        if let rawFindings = harvestDict["findings"] as? [[String: Any]] {
            for raw in rawFindings {
                guard let finding = auSweepFinding(from: raw, parentID: parentID) else { continue }
                let key = "\(finding.source)|\(finding.value.lowercased())"
                if seen.insert(key).inserted { findings.append(finding) }
            }
        }
        await ExternalOSINTToolService.shared.record(findings: findings, forAgent: agentUUID)

        return jsonString([
            "query": query,
            "register_entries": entries.count,
            "entity_harvest_success": harvestDict["success"] as? Bool ?? false,
            "entity_summaries": harvestDict["entities"] as? [Any] ?? [],
            "datasets": [
                "asic": auSweepDatasetTitles(asic),
                "acnc": auSweepDatasetTitles(acnc),
            ],
            "profile_count": findings.count,
            "findings": findings.map(findingDict),
            "note": "Australian public-register sweep. Follow lobbyist clients and "
                + "officers, then harvest each organisation and repeat. Never target "
                + "private individuals unconnected to the lobbying supply chain.",
        ])
    }

    private static func auSweepJSON(_ json: String) -> [String: Any] {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else { return [:] }
        return dict
    }

    private static func auSweepDatasetTitles(_ json: String) -> [String] {
        let datasets = auSweepJSON(json)["datasets"] as? [[String: Any]] ?? []
        return datasets.compactMap { $0["title"] as? String }
    }

    private static func auSweepFinding(
        from raw: [String: Any], parentID: UUID?
    ) -> OSINTProfileFinding? {
        guard let value = raw["value"] as? String, !value.isEmpty else { return nil }
        return OSINTProfileFinding(
            entityType: OSINTEntityType(rawValue: raw["entity_type"] as? String ?? "") ?? .organization,
            value: value,
            label: raw["label"] as? String,
            source: raw["source"] as? String ?? "entity_harvest",
            sourceURL: raw["source_url"] as? String,
            confidence: OSINTConfidence(rawValue: raw["confidence"] as? String ?? "") ?? .medium,
            verificationStatus: .unverified,
            notes: raw["notes"] as? String,
            relatedFindingIDs: parentID.map { [$0] } ?? []
        )
    }
}
