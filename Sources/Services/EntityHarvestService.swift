import Foundation

// MARK: - Entity Harvest Service
//
// HTTP-only OSINT harvester that combines two complementary public sources:
//   • Wikidata  — who someone is: occupations, party, positions held (via
//                 SPARQL with start/end qualifiers), websites and socials.
//   • OpenCorporates — the legal/official layer: registered companies, status,
//                 jurisdiction, officers/directorships.
//
// The bridge between them is the subject's name, plus any company registration
// number Wikidata carries (P3549 Australian Company Number, P2622 Companies
// House ID). No executable or Settings → OSINT Tools path is involved.
// OpenCorporates needs an API token, resolved from secret://opencorporates-api.

// MARK: - Result models

struct EntityHarvestAttribute: Sendable {
    let label: String
    let value: String
    let url: String?
}

struct EntityHarvestEntity: Sendable {
    let source: String          // "wikidata" | "opencorporates"
    let id: String
    let name: String
    let description: String?
    let url: String?
    let attributes: [EntityHarvestAttribute]
}

struct EntityHarvestSourceResult: Sendable {
    let source: String
    let ok: Bool
    let error: String?
    let entities: [EntityHarvestEntity]
}

struct EntityHarvestResult: Sendable {
    let query: String
    let sources: [EntityHarvestSourceResult]
}

private enum HarvestError: LocalizedError, Sendable {
    case http(Int, String)
    case invalidJSON
    case missingToken

    var errorDescription: String? {
        switch self {
        case .http(let code, let body):
            return "HTTP \(code): \(body)"
        case .invalidJSON:
            return "The API returned a response that could not be parsed."
        case .missingToken:
            return "OpenCorporates API token not configured. Add a secret named "
                + "opencorporates-api in Settings → Secrets (your account's API token)."
        }
    }
}

// MARK: - Service

actor EntityHarvestService {

    static let shared = EntityHarvestService()

    private let userAgent = "SwiftMaestro-EntityHarvest/1.0 (local OSINT; public APIs)"
    private let cacheTTL: TimeInterval = 600
    private let minimumRequestInterval: TimeInterval = 1.0

    private var cache: [String: (date: Date, value: [String: Any])] = [:]
    private var lastRequest: [String: Date] = [:]

    // MARK: Entry point

    /// Both sources are attempted independently: a missing token or a failed
    /// SPARQL query must not discard whatever the other source found.
    func harvest(query: String, kind: String?, jurisdiction: String?) async -> EntityHarvestResult {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else {
            return EntityHarvestResult(query: term, sources: [
                EntityHarvestSourceResult(source: "wikidata", ok: false,
                                          error: "Empty query", entities: []),
                EntityHarvestSourceResult(source: "opencorporates", ok: false,
                                          error: "Empty query", entities: []),
            ])
        }

        // Wikidata first: its claims carry company registration numbers that
        // let OpenCorporates do an exact company lookup instead of a name search.
        let wd = await wikidataSearch(term)
        let registration = Self.registration(from: wd.entities)
        let oc = await openCorporatesSearch(
            term, jurisdiction: jurisdiction, kind: kind,
            registration: registration)
        return EntityHarvestResult(query: term, sources: [wd, oc])
    }

    /// Pull an exact company number out of the Wikidata claims. P3549 is the
    /// Australian Company Number, P2622 is the Companies House ID.
    private static func registration(
        from entities: [EntityHarvestEntity]
    ) -> (number: String, jurisdiction: String)? {
        for entity in entities where entity.source == "wikidata" {
            for attribute in entity.attributes {
                let jurisdiction: String?
                switch attribute.label {
                case "Australian Company Number": jurisdiction = "au"
                case "Companies House ID": jurisdiction = "gb"
                default: continue
                }
                let number = attribute.value.split(separator: ",").first
                    .map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
                if !number.isEmpty { return (number, jurisdiction ?? "") }
            }
        }
        return nil
    }

    // MARK: - Wikidata

    private func wikidataSearch(_ term: String) async -> EntityHarvestSourceResult {
        var components = URLComponents(string: "https://www.wikidata.org/w/api.php")!
        components.queryItems = [
            URLQueryItem(name: "action", value: "wbsearchentities"),
            URLQueryItem(name: "search", value: term),
            URLQueryItem(name: "language", value: "en"),
            URLQueryItem(name: "type", value: "item"),
            URLQueryItem(name: "limit", value: "3"),
            URLQueryItem(name: "format", value: "json"),
        ]

        do {
            guard let url = components.url else { throw HarvestError.invalidJSON }
            let json = try await getJSON(url)
            let hits = (json["search"] as? [[String: Any]]) ?? []
            guard !hits.isEmpty else {
                return EntityHarvestSourceResult(
                    source: "wikidata", ok: true, error: nil, entities: [])
            }

            var entities: [EntityHarvestEntity] = []
            for hit in hits {
                guard let qid = hit["id"] as? String else { continue }
                let name = (hit["label"] as? String) ?? qid
                let description = hit["description"] as? String
                let entityURL = "https://www.wikidata.org/wiki/\(qid)"

                var attributes: [EntityHarvestAttribute] = []
                // Claim details and the SPARQL position timeline are best-effort:
                // keep the entity even if one of them fails.
                if let claims = await wikidataClaims(qid) {
                    attributes.append(contentsOf: claims)
                }
                attributes.append(contentsOf: await wikidataPositions(qid))

                entities.append(EntityHarvestEntity(
                    source: "wikidata", id: qid, name: name,
                    description: description, url: entityURL,
                    attributes: attributes))
            }
            return EntityHarvestSourceResult(
                source: "wikidata", ok: true, error: nil, entities: entities)
        } catch {
            return EntityHarvestSourceResult(
                source: "wikidata", ok: false,
                error: error.localizedDescription, entities: [])
        }
    }

    /// Claims from Special:EntityData, with Q-ids resolved to English labels in
    /// one batched wbgetentities call.
    private func wikidataClaims(_ qid: String) async -> [EntityHarvestAttribute]? {
        guard let url = URL(string: "https://www.wikidata.org/wiki/Special:EntityData/\(qid).json")
        else { return nil }
        guard let json = try? await getJSON(url),
              let entities = json["entities"] as? [String: Any],
              let entity = entities[qid] as? [String: Any],
              let claims = entity["claims"] as? [String: Any] else { return nil }

        let properties: [String: (label: String, kind: ValueKind)] = [
            "P31": ("Instance of", .entity),
            "P106": ("Occupation", .entity),
            "P102": ("Political party", .entity),
            "P1416": ("Affiliation", .entity),
            "P463": ("Member of", .entity),
            "P17": ("Country", .entity),
            "P131": ("Administrative area", .entity),
            "P569": ("Born", .time),
            "P570": ("Died", .time),
            "P856": ("Official website", .string),
            "P2397": ("X / Twitter", .string),
            "P2013": ("Facebook", .string),
            "P2003": ("Instagram", .string),
            "P3549": ("Australian Company Number", .string),
            "P2622": ("Companies House ID", .string),
        ]

        let ids = entityIDs(in: claims, properties: Array(properties.keys))
        let labels = await wikidataLabels(for: ids)

        var result: [EntityHarvestAttribute] = []
        for (pid, spec) in properties {
            guard let statements = claims[pid] as? [[String: Any]] else { continue }
            var values: [String] = []
            for statement in statements {
                guard let snak = statement["mainsnak"] as? [String: Any],
                      let datavalue = snak["datavalue"] as? [String: Any],
                      let value = datavalue["value"] else { continue }
                switch spec.kind {
                case .entity:
                    if let object = value as? [String: Any], let linkedID = object["id"] as? String {
                        values.append(labels[linkedID] ?? linkedID)
                    }
                case .time:
                    if let object = value as? [String: Any], let time = object["time"] as? String {
                        values.append(timeDate(time))
                    }
                case .string:
                    if let text = value as? String {
                        values.append(text)
                    } else if let object = value as? [String: Any],
                              let text = object["text"] as? String {
                        values.append(text)
                    }
                }
            }
            if !values.isEmpty {
                result.append(EntityHarvestAttribute(
                    label: spec.label, value: values.joined(separator: ", "), url: nil))
            }
        }
        return result.isEmpty ? nil : result
    }

    private enum ValueKind {
        case entity, time, string
    }

    private func entityIDs(in claims: [String: Any], properties: [String]) -> [String] {
        var ids: [String] = []
        for pid in properties {
            guard let statements = claims[pid] as? [[String: Any]] else { continue }
            for statement in statements {
                guard let snak = statement["mainsnak"] as? [String: Any],
                      let datavalue = snak["datavalue"] as? [String: Any],
                      let value = datavalue["value"] as? [String: Any],
                      let id = value["id"] as? String else { continue }
                ids.append(id)
            }
        }
        return ids
    }

    private func wikidataLabels(for ids: [String]) async -> [String: String] {
        let unique = Array(Set(ids).sorted().prefix(50))
        guard !unique.isEmpty else { return [:] }
        var components = URLComponents(string: "https://www.wikidata.org/w/api.php")!
        components.queryItems = [
            URLQueryItem(name: "action", value: "wbgetentities"),
            URLQueryItem(name: "ids", value: unique.joined(separator: "|")),
            URLQueryItem(name: "props", value: "labels"),
            URLQueryItem(name: "languages", value: "en"),
            URLQueryItem(name: "format", value: "json"),
        ]
        guard let url = components.url,
              let json = try? await getJSON(url),
              let entities = json["entities"] as? [String: Any] else { return [:] }
        var result: [String: String] = [:]
        for (id, raw) in entities {
            guard let entity = raw as? [String: Any],
                  let labels = entity["labels"] as? [String: Any],
                  let english = labels["en"] as? [String: Any],
                  let value = english["value"] as? String else { continue }
            result[id] = value
        }
        return result
    }

    /// The SPARQL Query Service gives positions held WITH their start/end
    /// qualifiers — the raw entity JSON only carries the position ids.
    private func wikidataPositions(_ qid: String) async -> [EntityHarvestAttribute] {
        let query = """
        SELECT ?positionLabel ?start ?end WHERE {
          wd:\(qid) p:P39 ?statement .
          ?statement ps:P39 ?position .
          OPTIONAL { ?statement pq:P580 ?start }
          OPTIONAL { ?statement pq:P582 ?end }
          SERVICE wikibase:label { bd:serviceParam wikibase:language "en". }
        }
        LIMIT 25
        """
        var components = URLComponents(string: "https://query.wikidata.org/sparql")!
        components.queryItems = [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "format", value: "json"),
        ]
        guard let url = components.url,
              let json = try? await getJSON(
                url, headers: ["Accept": "application/sparql-results+json"]),
              let bindings = ((json["results"] as? [String: Any])?["bindings"] as? [[String: Any]])
        else { return [] }

        return bindings.compactMap { binding in
            let label = ((binding["positionLabel"] as? [String: Any])?["value"] as? String) ?? ""
            guard !label.isEmpty else { return nil }
            let start = sparqlDate((binding["start"] as? [String: Any])?["value"] as? String)
            let end = sparqlDate((binding["end"] as? [String: Any])?["value"] as? String)
            var value = label
            if let start { value += " · from \(start)" }
            if let end { value += " · to \(end)" }
            return EntityHarvestAttribute(label: "Position held", value: value, url: nil)
        }
    }

    private func timeDate(_ raw: String) -> String {
        String(raw.dropFirst()).prefix(10).description
    }

    private func sparqlDate(_ raw: String?) -> String? {
        guard let raw, raw.count >= 10 else { return nil }
        return String(raw.prefix(10))
    }

    // MARK: - OpenCorporates

    private func openCorporatesSearch(
        _ term: String, jurisdiction: String?, kind: String?,
        registration: (number: String, jurisdiction: String)?
    ) async -> EntityHarvestSourceResult {
        do {
            guard let token = SecretsStore.resolve(
                reference: "secret://opencorporates-api", currentProject: nil
            ), !token.isEmpty else { throw HarvestError.missingToken }

            var components: URLComponents
            if let number = registration?.number,
               let jur = registration?.jurisdiction ?? jurisdiction,
               !number.isEmpty, !jur.isEmpty {
                components = URLComponents(
                    string: "https://api.opencorporates.com/v0.4/companies/\(jur)/\(number)")!
                components.queryItems = [URLQueryItem(name: "api_token", value: token)]
            } else {
                components = URLComponents(
                    string: "https://api.opencorporates.com/v0.4/companies/search")!
                var items = [
                    URLQueryItem(name: "q", value: term),
                    URLQueryItem(name: "per_page", value: "5"),
                    URLQueryItem(name: "api_token", value: token),
                ]
                if let jur = jurisdiction, !jur.isEmpty {
                    items.append(URLQueryItem(name: "jurisdiction_code", value: jur))
                }
                components.queryItems = items
            }
            guard let url = components.url else { throw HarvestError.invalidJSON }
            let json = try await getJSON(url)
            guard let results = json["results"] as? [String: Any] else {
                return EntityHarvestSourceResult(source: "opencorporates", ok: true,
                                                 error: nil, entities: [])
            }

            let companies: [[String: Any]]
            if let one = results["company"] as? [String: Any] {
                companies = [one]
            } else {
                companies = ((results["companies"] as? [[String: Any]]) ?? [])
                    .compactMap { $0["company"] as? [String: Any] }
            }

            var entities = companies.map { companyEntity($0) }

            // Officer/directorship search maps naturally onto staff, lobbyists
            // and backers. Some API plans restrict this endpoint — a failure
            // is reported as partial success, not a total harvest failure.
            var officerError: String?
            if kind?.lowercased() == "person" {
                do {
                    var officerComponents = URLComponents(
                        string: "https://api.opencorporates.com/v0.4/officers/search")!
                    officerComponents.queryItems = [
                        URLQueryItem(name: "q", value: term),
                        URLQueryItem(name: "per_page", value: "5"),
                        URLQueryItem(name: "api_token", value: token),
                    ]
                    if let officerURL = officerComponents.url,
                       let officerJSON = try? await getJSON(officerURL),
                       let officerResults = officerJSON["results"] as? [String: Any],
                       let officers = (officerResults["officers"] as? [[String: Any]]) {
                        entities += officers.compactMap {
                            guard let officer = $0["officer"] as? [String: Any] else { return nil }
                            return officerEntity(officer)
                        }
                    }
                } catch {
                    officerError = error.localizedDescription
                }
            }

            return EntityHarvestSourceResult(
                source: "opencorporates", ok: true, error: officerError,
                entities: entities)
        } catch {
            return EntityHarvestSourceResult(
                source: "opencorporates", ok: false,
                error: error.localizedDescription, entities: [])
        }
    }

    private func companyEntity(_ company: [String: Any]) -> EntityHarvestEntity {
        func field(_ key: String) -> String? {
            guard let value = company[key] else { return nil }
            if let text = value as? String, !text.isEmpty { return text }
            if let bool = value as? Bool { return bool ? "Yes" : "No" }
            if let number = value as? NSNumber { return number.stringValue }
            return nil
        }
        let name = field("name") ?? field("company_number") ?? "Unnamed company"
        let jurisdiction = field("jurisdiction_code") ?? ""
        let number = field("company_number") ?? ""
        var attributes: [EntityHarvestAttribute] = []
        if !number.isEmpty {
            attributes.append(EntityHarvestAttribute(
                label: "Company number", value: number, url: nil))
        }
        if !jurisdiction.isEmpty {
            attributes.append(EntityHarvestAttribute(
                label: "Jurisdiction", value: jurisdiction, url: nil))
        }
        for (key, label) in [
            ("status", "Status"), ("company_type", "Type"),
            ("incorporation_date", "Incorporated"), ("dissolution_date", "Dissolved"),
        ] {
            if let value = field(key) {
                attributes.append(EntityHarvestAttribute(label: label, value: value, url: nil))
            }
        }
        if let registry = field("registry_url") {
            attributes.append(EntityHarvestAttribute(
                label: "Registry record", value: registry, url: registry))
        }
        if let address = company["registered_address"] as? [String: Any] {
            let parts = ["street_address", "locality", "postal_code", "country"]
                .compactMap { stringField(in: address, $0) }
            if !parts.isEmpty {
                attributes.append(EntityHarvestAttribute(
                    label: "Registered address", value: parts.joined(separator: ", "), url: nil))
            }
        }
        let description = [field("status"), field("company_type")]
            .compactMap { $0 }.joined(separator: " · ")
        return EntityHarvestEntity(
            source: "opencorporates",
            id: [jurisdiction, number].filter { !$0.isEmpty }.joined(separator: "/"),
            name: name,
            description: description.isEmpty ? nil : description,
            url: field("opencorporates_url"),
            attributes: attributes)
    }

    private func officerEntity(_ officer: [String: Any]) -> EntityHarvestEntity? {
        func field(_ key: String) -> String? {
            guard let value = officer[key] as? String, !value.isEmpty else { return nil }
            return value
        }
        guard let name = field("name") else { return nil }
        var attributes: [EntityHarvestAttribute] = []
        if let position = field("position") {
            attributes.append(EntityHarvestAttribute(label: "Position", value: position, url: nil))
        }
        if let company = officer["company"] as? [String: Any],
           let companyName = company["name"] as? String {
            attributes.append(EntityHarvestAttribute(
                label: "Company", value: companyName,
                url: company["opencorporates_url"] as? String))
        }
        if let startDate = field("start_date") {
            attributes.append(EntityHarvestAttribute(label: "From", value: startDate, url: nil))
        }
        if let endDate = field("end_date") {
            attributes.append(EntityHarvestAttribute(label: "To", value: endDate, url: nil))
        }
        return EntityHarvestEntity(
            source: "opencorporates",
            id: field("id") ?? name,
            name: name,
            description: field("position"),
            url: field("opencorporates_url"),
            attributes: attributes)
    }

    private func stringField(in dictionary: [String: Any], _ key: String) -> String? {
        guard let value = dictionary[key] as? String, !value.isEmpty else { return nil }
        return value
    }

    // MARK: - HTTP plumbing

    private func getJSON(
        _ url: URL, headers: [String: String] = [:]
    ) async throws -> [String: Any] {
        let cacheKey = url.absoluteString
        if let cached = cache[cacheKey],
           Date().timeIntervalSince(cached.date) < cacheTTL { return cached.value }

        await throttle(host: url.host ?? "api")

        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "GET"
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }

        var (data, response) = try await URLSession.shared.data(for: request)
        var status = (response as? HTTPURLResponse)?.statusCode ?? 0

        // One polite retry on 429, honouring Retry-After up to 10 seconds.
        if status == 429 {
            let header = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After") ?? ""
            let delay = min(max(Double(header) ?? 2, 1), 10)
            try await Task.sleep(for: .seconds(delay))
            (data, response) = try await URLSession.shared.data(for: request)
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
        }

        guard (200..<300).contains(status) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw HarvestError.http(status, String(body.prefix(240)))
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw HarvestError.invalidJSON }

        cache[cacheKey] = (Date(), json)
        return json
    }

    private func throttle(host: String) async {
        let now = Date()
        if let last = lastRequest[host] {
            let elapsed = now.timeIntervalSince(last)
            if elapsed < minimumRequestInterval {
                try? await Task.sleep(for: .seconds(minimumRequestInterval - elapsed))
            }
        }
        lastRequest[host] = Date()
    }
}
