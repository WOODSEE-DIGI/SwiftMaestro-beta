import Foundation
import CryptoKit

// MARK: - Australian lobbying seed harvester
//
// Pulls only machine-readable public sources. HTML-only registers (NSW/VIC/WA)
// are deliberately excluded from unattended refresh: their HIL path needs a
// human to clear anti-bot walls, so it stays an interactive tool.

enum AULobbySeedHarvester {

    private static let maxLobbyists = 600
    private static let maxMembers = 400
    private static let maxElected = 300
    private static let maxCharityRows = 300
    private static let maxEntityHarvests = 12

    static func harvest() async -> AULobbySeedIndex {
        async let lobbyists = fetchAllLobbyistEntries()
        async let members = AustralianParliamentService.shared.members(house: "all")
        async let elected = AustralianParliamentService.shared.aecElected(
            electionID: "31496", chamber: "representatives")
        async let charityDatasets = CKANDataGovService.shared.search(query: "ACNC", rows: 5)

        let registerEntries = await lobbyists
        let parliamentMembers = await members
        let electedMembers = await elected
        let datasets = await charityDatasets

        var entities: [String: AULobbyEntity] = [:]
        var relations: [String: AULobbyRelation] = [:]
        var sources: [AULobbySourceMeta] = []
        let now = Date()

        func upsert(
            id: String,
            kind: AULobbyEntity.Kind,
            name: String,
            source: String,
            sourceURL: String? = nil,
            description: String? = nil,
            identifiers: [String: String] = [:],
            attributes: [String: String] = [:]
        ) -> AULobbyEntity {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if var existing = entities[id] {
                existing.lastSeenAt = now
                for (key, value) in identifiers where !value.isEmpty { existing.identifiers[key] = value }
                for (key, value) in attributes where !value.isEmpty { existing.attributes[key] = value }
                if existing.sourceURL == nil, let sourceURL { existing.sourceURL = sourceURL }
                entities[id] = existing
                return existing
            }
            let entity = AULobbyEntity(
                id: id, kind: kind, name: trimmed, description: description,
                source: source, sourceURL: sourceURL, identifiers: identifiers,
                attributes: attributes, firstSeenAt: now, lastSeenAt: now)
            entities[id] = entity
            return entity
        }

        func relate(
            from: AULobbyEntity, relation: String, to: AULobbyEntity,
            source: String, sourceURL: String? = nil, confidence: Double = 0.8
        ) {
            let id = "\(from.id)|\(relation)|\(to.id)"
            guard relations[id] == nil else { return }
            relations[id] = AULobbyRelation(
                id: id, sourceID: from.id, relation: relation, targetID: to.id,
                source: source, sourceURL: sourceURL, confidence: confidence,
                observedAt: now)
        }

        // 1. Lobbyist registers: lobbyist organisation/individual -> client.
        for entry in registerEntries.prefix(maxLobbyists) {
            let orgName = entry.organisation.isEmpty ? entry.name : entry.organisation
            let org = upsert(
                id: stableID("lobby:\(entry.source)", orgName),
                kind: .organisation,
                name: orgName,
                source: "lobbyist:\(entry.source)",
                sourceURL: entry.url,
                description: "Public lobbyist register entry",
                identifiers: ["abn": entry.abn],
                attributes: ["status": entry.status, "registered": entry.registered, "role": entry.role])
            if !entry.name.isEmpty, orgName.caseInsensitiveCompare(entry.name) != .orderedSame {
                let lobbyist = upsert(
                    id: stableID("lobby:\(entry.source)", entry.name),
                    kind: .person,
                    name: entry.name,
                    source: "lobbyist:\(entry.source)",
                    sourceURL: entry.url,
                    attributes: ["role": entry.role])
                relate(from: lobbyist, relation: "lobbies_for", to: org,
                       source: "lobbyist:\(entry.source)", sourceURL: entry.url)
            }
        }
        sources.append(sourceMeta(
            name: "lobbyist-registers", entries: registerEntries.map(\.name),
            count: registerEntries.count, retrievedAt: now,
            licence: "Public registers; attribution required"))

        // 2. Parliament members and election results: people -> parties.
        for member in parliamentMembers.prefix(maxMembers) {
            let person = upsert(
                id: "au:member:\(member.id)",
                kind: .person, name: "\(member.firstName) \(member.lastName)",
                source: "openaustralia", description: "Australian parliament member",
                attributes: ["party": member.party, "electorate": member.electorate,
                             "house": member.house, "from": member.fromDate, "to": member.toDate])
            if !member.party.isEmpty {
                let party = upsert(
                    id: stableID("au:party", member.party), kind: .politicalGroup,
                    name: member.party, source: "openaustralia")
                relate(from: person, relation: "member_of", to: party,
                       source: "openaustralia", confidence: 1.0)
            }
        }
        sources.append(sourceMeta(
            name: "parliament-members", entries: parliamentMembers.map(\.id),
            count: parliamentMembers.count, retrievedAt: now,
            licence: "OpenAustralia XML (public records)"))

        for member in electedMembers.prefix(maxElected) {
            let person = upsert(
                id: stableID("aec:31496", member.name),
                kind: .person, name: member.name, source: "aec",
                description: "Elected candidate, 2025 federal election",
                attributes: ["party": member.party, "division": member.division,
                             "state": member.state, "chamber": member.chamber])
            if !member.party.isEmpty {
                let party = upsert(
                    id: stableID("au:party", member.party), kind: .politicalGroup,
                    name: member.party, source: "aec")
                relate(from: person, relation: "elected_for", to: party,
                       source: "aec", confidence: 1.0)
            }
        }
        sources.append(sourceMeta(
            name: "aec-elected-2025", entries: electedMembers.map(\.name),
            count: electedMembers.count, retrievedAt: now,
            licence: "Australian Electoral Commission public results"))

        // 3. ACNC charity register via data.gov.au datastore resources.
        var charityRows: [String] = []
        for dataset in (datasets?.datasets ?? []).prefix(3) {
            guard let resource = dataset.resources.first(where: { $0.datastoreActive }) else { continue }
            let page = await CKANDataGovService.shared.records(
                resourceID: resource.id, limit: maxCharityRows)
            for record in (page?.records ?? []) {
                guard let name = record.first(where: { key, _ in
                    key.lowercased().contains("name") && !key.lowercased().contains("organisation")
                })?.value, !name.isEmpty else { continue }
                charityRows.append(name)
                let abn = record.first(where: { $0.key.lowercased().contains("abn") })?.value ?? ""
                _ = upsert(
                    id: stableID("acnc", name), kind: .charity, name: name,
                    source: "acnc", sourceURL: resource.downloadURL,
                    description: "ACNC registered charity",
                    identifiers: abn.isEmpty ? [:] : ["abn": abn],
                    attributes: ["dataset": dataset.title])
            }
        }
        sources.append(sourceMeta(
            name: "acnc-charity-register", entries: charityRows,
            count: charityRows.count, retrievedAt: now,
            licence: "ACNC data on data.gov.au; check dataset licence before republication"))

        // 4. Enrich the most prominent organisations with stable external IDs.
        // Bounded so an unattended refresh cannot run for many minutes.
        let candidates = entities.values
            .filter { $0.kind == .organisation || $0.kind == .charity }
            .sorted { $0.name < $1.name }
            .prefix(maxEntityHarvests)
        for entity in candidates {
            let result = await EntityHarvestService.shared.harvest(
                query: entity.name, kind: "company", jurisdiction: "au")
            let external = result.sources.flatMap(\.entities).prefix(3)
            guard !external.isEmpty else { continue }
            var identifiers = entity.identifiers
            for item in external {
                identifiers[item.source] = item.id
                if let url = item.url { identifiers["\(item.source)_url"] = url }
            }
            var updated = entity
            updated.identifiers = identifiers
            updated.lastSeenAt = now
            entities[entity.id] = updated
        }
        sources.append(sourceMeta(
            name: "wikidata-opencorporates", entries: candidates.map(\.name),
            count: candidates.count, retrievedAt: now,
            licence: "Wikidata CC0; OpenCorporates subject to API terms"))

        return AULobbySeedIndex(
            schemaVersion: 1,
            generatedAt: now,
            entities: entities.values.sorted { $0.name < $1.name },
            relations: relations.values.sorted { $0.id < $1.id },
            sources: sources
        )
    }

    // MARK: - Helpers

    /// Federal API pages of 100; state registers return their full public list.
    /// Bounded to 10 pages so a broken API cannot run forever.
    private static func fetchAllLobbyistEntries() async -> [LobbyistEntry] {
        async let federal = fetchFederalPages()
        async let sa = LobbyistRegisterService.shared.southAustralia()
        async let qld = LobbyistRegisterService.shared.queensland()
        return await (federal + sa + qld)
    }

    private static func fetchFederalPages() async -> [LobbyistEntry] {
        var all: [LobbyistEntry] = []
        var seen = Set<String>()
        for page in 1...10 {
            let batch = await LobbyistRegisterService.shared.federal(page: page, count: 100)
            if batch.isEmpty { break }
            for entry in batch {
                let key = "\(entry.source)|\(entry.name)|\(entry.organisation)|\(entry.abn)"
                if seen.insert(key).inserted { all.append(entry) }
            }
            if batch.count < 100 { break }
        }
        return all
    }

    private static func stableID(_ namespace: String, _ value: String) -> String {
        let clean = value.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "-")
        return "\(namespace):\(clean)"
    }

    private static func sourceMeta(
        name: String, entries: [String], count: Int,
        retrievedAt: Date, licence: String?
    ) -> AULobbySourceMeta {
        AULobbySourceMeta(
            name: name,
            retrievedAt: retrievedAt,
            count: count,
            sha256: hash(entries),
            licence: licence
        )
    }

    private static func hash(_ values: [String]) -> String {
        let data = Data(values.joined(separator: "\n").utf8)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
