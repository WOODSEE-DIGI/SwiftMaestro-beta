import Foundation

// MARK: - Australian lobbying seed index
//
// A curated, publishable index of public-record entities and the relationships
// between them. It is a pointer/index layer, not a rival to the official
// registers: every row carries the source it came from and when it was seen.

/// One public-record entity relevant to the Australian political lobbying
/// supply chain. IDs are stable and namespaced, e.g. `lobby:federal:acme`,
/// `wikidata:Q123`, `oc:au/ACN123`, `au:member:1234`.
struct AULobbyEntity: Codable, Sendable, Hashable, Identifiable {
    enum Kind: String, Codable, Sendable {
        case organisation
        case person
        case charity
        case cooperative
        case religiousGroup
        case politicalGroup
        case other
    }

    var id: String
    var kind: Kind
    var name: String
    var description: String?
    /// Register/dataset the row was harvested from.
    var source: String
    var sourceURL: String?
    /// External identifiers: abn, acn, wikidata, opencorporates, register ids.
    var identifiers: [String: String]
    /// Additional public-record attributes (role, status, party, electorate…).
    var attributes: [String: String]
    var firstSeenAt: Date
    var lastSeenAt: Date

    /// Values usable as aliases when resolving a name against this entity.
    var searchTerms: Set<String> {
        var terms: Set<String> = []
        let add: (String) -> Void = { value in
            let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if cleaned.count > 1 { terms.insert(cleaned.lowercased()) }
        }
        add(name)
        identifiers.values.forEach(add)
        if let description { add(description) }
        return terms
    }
}

/// A directed, sourced relationship between two indexed entities.
struct AULobbyRelation: Codable, Sendable, Hashable, Identifiable {
    var id: String
    var sourceID: String
    /// e.g. "client", "officer", "member_of", "elected_for", "donor".
    var relation: String
    var targetID: String
    var source: String
    var sourceURL: String?
    var confidence: Double
    var observedAt: Date
}

/// Provenance for one harvest pass. `sha256` covers that source's rows so a
/// published pack can be verified without trusting the host.
struct AULobbySourceMeta: Codable, Sendable, Hashable {
    var name: String
    var retrievedAt: Date
    var count: Int
    var sha256: String
    var licence: String?
}

struct AULobbySeedIndex: Codable, Sendable {
    var schemaVersion: Int
    var generatedAt: Date
    var entities: [AULobbyEntity]
    var relations: [AULobbyRelation]
    var sources: [AULobbySourceMeta]

    static var empty: AULobbySeedIndex {
        AULobbySeedIndex(
            schemaVersion: 1,
            generatedAt: Date(),
            entities: [],
            relations: [],
            sources: []
        )
    }

    /// Case-insensitive name/alias lookup. Ranks exact name matches first.
    func entities(matching query: String) -> [AULobbyEntity] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return [] }
        return entities
            .filter { entity in
                entity.name.lowercased().contains(needle)
                    || entity.searchTerms.contains { $0.contains(needle) }
            }
            .sorted { a, b in
                let aExact = a.name.lowercased() == needle
                let bExact = b.name.lowercased() == needle
                if aExact != bExact { return aExact }
                return a.name < b.name
            }
    }

    func relations(involving entityID: String) -> [AULobbyRelation] {
        relations.filter { $0.sourceID == entityID || $0.targetID == entityID }
    }

    func entity(withID id: String) -> AULobbyEntity? {
        entities.first { $0.id == id }
    }
}
