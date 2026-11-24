import Foundation

// MARK: - Australian Parliament Service
//
// Public, machine-readable Australian political data with no scraping:
//   • OpenAustralia XML mirror   — MPs/senators, party, electorate, term dates
//   • APH RSS                    — live House division events
//   • AEC results CSV            — elected members by division/state
//   • They Vote For You API      — per-member vote stances + linked bills (key)
//
// aph.gov.au blocks a default curl User-Agent, so every APH request sends a
// browser-like UA. AEC CSVs start with a metadata comment line before the
// header — that line is skipped.

struct AUMember: Sendable {
    let id: String
    let firstName: String
    let lastName: String
    let electorate: String
    let party: String
    let house: String
    let fromDate: String
    let toDate: String
}

struct AUDivisionEvent: Sendable {
    let title: String
    let summary: String
    let link: String
    let published: String
}

struct AUElectedMember: Sendable {
    let name: String
    let party: String
    let partyAbbreviation: String
    let division: String
    let state: String
    let chamber: String
}

struct AUVoteRecord: Sendable {
    let divisionID: String
    let divisionName: String
    let date: String
    let memberName: String
    let electorate: String
    let party: String
    let stance: String
    let billTitle: String
    let billURL: String
}

struct AUVoteError: LocalizedError, Sendable {
    let message: String
    var errorDescription: String? { message }
}

actor AustralianParliamentService {

    static let shared = AustralianParliamentService()

    private let browserUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
        + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0 Safari/537.36"
    private let cacheTTL: TimeInterval = 1800

    private var cache: [String: (date: Date, data: Data)] = [:]

    // MARK: - OpenAustralia members

    /// `house` is "representatives", "senate" or "all". Current members have
    /// toDate "9999-12-31"; historical terms are retained for position history.
    func members(house: String) async -> [AUMember] {
        var urls: [String] = []
        switch house.lowercased() {
        case "representatives", "house":
            urls.append("https://data.openaustralia.org.au/members/representatives.xml")
        case "senate", "senators":
            urls.append("https://data.openaustralia.org.au/members/senators.xml")
        default:
            urls = [
                "https://data.openaustralia.org.au/members/representatives.xml",
                "https://data.openaustralia.org.au/members/senators.xml",
            ]
        }

        var result: [AUMember] = []
        for url in urls {
            guard let data = try? await fetch(url) else { continue }
            guard let tree = XMLTreeParser.parse(data) else { continue }
            for element in tree.descendants(named: "member") {
                let attribute = { (key: String) in element.attributes[key] ?? "" }
                let first = attribute("firstname")
                let last = attribute("lastname")
                let name = "\(first) \(last)".trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { continue }
                result.append(AUMember(
                    id: attribute("id"),
                    firstName: first, lastName: last,
                    electorate: attribute("division"),
                    party: attribute("party"),
                    house: attribute("house").isEmpty
                        ? (url.contains("senators") ? "senate" : "representatives")
                        : attribute("house"),
                    fromDate: attribute("fromdate"),
                    toDate: attribute("todate")))
            }
        }
        return result
    }

    // MARK: - State members (clean sources only)

    /// VIC publishes fresh member CSVs; QLD has an open JSON API. NSW's member
    /// list is Funnelback JSON behind Cloudflare and WA/SA are HTML-only, so
    /// only these two are wired as structured sources.
    func stateMembers(state: String) async -> [AUMember] {
        switch state.lowercased() {
        case "vic", "victoria":
            return await vicMembers()
        case "qld", "queensland":
            return await qldMembers()
        default:
            return await vicMembers() + qldMembers()
        }
    }

    private func vicMembers() async -> [AUMember] {
        guard let data = try? await fetch(
            "https://povwebsiteresourcestore.blob.core.windows.net/lists/members.csv"
        ), let text = String(data: data, encoding: .utf8) else { return [] }
        let rows = parseCSV(text.split(whereSeparator: \.isNewline).map(String.init))
        guard !rows.isEmpty else { return [] }
        let header = rows[0].map { $0.lowercased() }
        func column(_ name: String) -> Int? { header.firstIndex(of: name) }
        func value(_ row: [String], _ name: String) -> String {
            guard let index = column(name), index < row.count else { return "" }
            return row[index]
        }
        return rows.dropFirst().compactMap { row in
            let first = value(row, "preferredname")
            let last = value(row, "lastname")
            guard !first.isEmpty || !last.isEmpty else { return nil }
            return AUMember(
                id: "", firstName: first, lastName: last,
                electorate: value(row, "electorate"),
                party: value(row, "party"),
                house: value(row, "house"),
                fromDate: "", toDate: "9999-12-31")
        }
    }

    private func qldMembers() async -> [AUMember] {
        guard let data = try? await fetch(
            "https://data.parliament.qld.gov.au/api/members/current", forceFresh: true
        ), let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return [] }
        let raw = (json["data"] as? [[String: Any]])
            ?? (json["items"] as? [[String: Any]])
            ?? (json["value"] as? [[String: Any]])
            ?? (json["members"] as? [[String: Any]]) ?? []
        return raw.compactMap { member in
            func text(_ key: String) -> String { member[key] as? String ?? "" }
            let first = text("preferredName").isEmpty ? text("firstName") : text("preferredName")
            let last = text("lastName")
            guard !first.isEmpty || !last.isEmpty else { return nil }
            return AUMember(
                id: text("id"), firstName: first, lastName: last,
                electorate: text("electorate"), party: text("party"),
                house: "queensland", fromDate: "", toDate: "9999-12-31")
        }
    }

    // MARK: - APH divisions RSS

    func aphDivisions() async -> [AUDivisionEvent] {
        guard let data = try? await fetch(
            "https://www.aph.gov.au/house/rss/divisions", forceFresh: true
        ), let tree = XMLTreeParser.parse(data) else { return [] }
        return tree.descendants(named: "item").map { item in
            AUDivisionEvent(
                title: item.childText("title"),
                summary: item.childText("description"),
                link: item.childText("link"),
                published: item.childText("pubDate"))
        }
    }

    // MARK: - AEC elected members

    /// Election ids: 2025 = 31496, 2022 = 27966, 2019 = 24310.
    func aecElected(electionID: String, chamber: String) async -> [AUElectedMember] {
        let file: String
        switch chamber.lowercased() {
        case "senate", "senators":
            file = "SenateSenatorsElectedDownload-\(electionID).csv"
        default:
            file = "HouseMembersElectedDownload-\(electionID).csv"
        }
        let url = "https://results.aec.gov.au/\(electionID)/Website/Downloads/\(file)"
        guard let data = try? await fetch(url),
              let text = String(data: data, encoding: .utf8) else { return [] }

        // First line is an "[Event:… Generated:…]" metadata comment.
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        guard lines.count > 1 else { return [] }
        let rows = parseCSV(Array(lines.dropFirst()))
        guard !rows.isEmpty else { return [] }
        let header = rows[0]
        func column(_ names: [String]) -> Int? {
            header.firstIndex { name in names.contains(name.lowercased()) }
        }
        let given = column(["givennm", "firstname"])
        let surname = column(["surname", "lastname"])
        let party = column(["partynm"])
        let partyAb = column(["partyab"])
        let division = column(["divisionnm", "division"])
        let state = column(["stateab", "state"])
        return rows.dropFirst().compactMap { row in
            func value(_ index: Int?) -> String {
                guard let index, index < row.count else { return "" }
                return row[index]
            }
            let first = value(given), last = value(surname)
            let name = "\(first) \(last)".trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return nil }
            return AUElectedMember(
                name: name, party: value(party),
                partyAbbreviation: value(partyAb),
                division: value(division), state: value(state),
                chamber: chamber.lowercased() == "senate" ? "senate" : "representatives")
        }
    }

    // MARK: - They Vote For You votes

    /// Requires `secret://theyvoteforyou-api`. Returns every member's stance
    /// in one division, with the linked bill when recorded.
    func divisionVotes(divisionID: String) async -> Result<[AUVoteRecord], AUVoteError> {
        guard let key = SecretsStore.resolve(
            reference: "secret://theyvoteforyou-api", currentProject: nil
        ), !key.isEmpty else {
            return .failure(AUVoteError(message: "They Vote For You API key not configured. Add a secret named theyvoteforyou-api in Settings → Secrets."))
        }
        guard var components = URLComponents(
            string: "https://theyvoteforyou.org.au/api/v1/divisions/\(divisionID).json"
        ) else { return .failure(AUVoteError(message: "Invalid division id")) }
        components.queryItems = [URLQueryItem(name: "key", value: key)]

        guard let data = try? await fetch(components.url?.absoluteString ?? "", forceFresh: true),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return .failure(AUVoteError(message: "They Vote For You request failed")) }
        if let error = json["error"] as? String {
            return .failure(AUVoteError(message: error))
        }

        let divisionName = json["name"] as? String ?? ""
        let date = json["date"] as? String ?? ""
        let votes = (json["votes"] as? [[String: Any]]) ?? []
        let bills = (json["bills"] as? [[String: Any]]) ?? []
        let billTitle = bills.first?["title"] as? String ?? ""
        let billURL = bills.first?["url"] as? String ?? ""

        let records: [AUVoteRecord] = votes.compactMap { vote in
            guard let member = vote["member"] as? [String: Any] else { return nil }
            let first = member["first_name"] as? String ?? ""
            let last = member["last_name"] as? String ?? ""
            let name = "\(first) \(last)".trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return nil }
            return AUVoteRecord(
                divisionID: divisionID,
                divisionName: divisionName,
                date: date,
                memberName: name,
                electorate: member["electorate"] as? String ?? "",
                party: member["party"] as? String ?? "",
                stance: vote["vote"] as? String ?? "",
                billTitle: billTitle, billURL: billURL)
        }
        return .success(records)
    }

    // MARK: - HTTP / parsing

    private func fetch(_ urlString: String, forceFresh: Bool = false) async throws -> Data {
        guard let url = URL(string: urlString) else { return Data() }
        if !forceFresh, let cached = cache[urlString],
           Date().timeIntervalSince(cached.date) < cacheTTL { return cached.data }
        var request = URLRequest(url: url, timeoutInterval: 45)
        request.setValue(browserUA, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { return Data() }
        cache[urlString] = (Date(), data)
        return data
    }

    /// Minimal RFC 4180 parser — quoted commas and doubled quotes.
    private func parseCSV(_ lines: [String]) -> [[String]] {
        var rows: [[String]] = []
        var field = ""
        var row: [String] = []
        var inQuotes = false
        for line in lines {
            let characters = Array(line)
            var index = 0
            while index < characters.count {
                let character = characters[index]
                if character == "\"" {
                    if inQuotes, index + 1 < characters.count, characters[index + 1] == "\"" {
                        field.append("\"")
                        index += 1
                    } else {
                        inQuotes.toggle()
                    }
                } else if character == ",", !inQuotes {
                    row.append(field)
                    field = ""
                } else {
                    field.append(character)
                }
                index += 1
            }
            row.append(field)
            rows.append(row)
            row = []
            field = ""
            inQuotes = false
        }
        return rows
    }
}

// MARK: - Tiny XML tree

private struct XMLTreeNode {
    let name: String
    let attributes: [String: String]
    var children: [XMLTreeNode] = []
    var text = ""

    func descendants(named wanted: String) -> [XMLTreeNode] {
        var result: [XMLTreeNode] = []
        if name == wanted { result.append(self) }
        for child in children { result.append(contentsOf: child.descendants(named: wanted)) }
        return result
    }

    func childText(_ name: String) -> String {
        children.first(where: { $0.name == name })?.text
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}

private final class XMLTreeParser: NSObject, XMLParserDelegate, @unchecked Sendable {
    private var stack: [XMLTreeNode] = []
    private var root: XMLTreeNode?

    static func parse(_ data: Data) -> XMLTreeNode? {
        let parser = XMLParser(data: data)
        let delegate = XMLTreeParser()
        parser.delegate = delegate
        guard parser.parse() else { return nil }
        return delegate.root
    }

    func parser(
        _ parser: XMLParser, didStartElement elementName: String,
        namespaceURI: String?, qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let node = XMLTreeNode(name: elementName, attributes: attributeDict)
        stack.append(node)
    }

    func parser(
        _ parser: XMLParser, foundCharacters string: String
    ) {
        guard var top = stack.popLast() else { return }
        top.text += string
        stack.append(top)
    }

    func parser(
        _ parser: XMLParser, didEndElement elementName: String,
        namespaceURI: String?, qualifiedName qName: String?
    ) {
        guard let node = stack.popLast() else { return }
        if let parentIndex = stack.indices.last {
            stack[parentIndex].children.append(node)
        } else {
            root = node
        }
    }
}
