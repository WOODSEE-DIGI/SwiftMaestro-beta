import Foundation

// MARK: - Lobbyist Register Service
//
// Three machine-readable Australian lobbyist registers, normalised to one
// shape. All are anonymous; the federal endpoint is undocumented and its
// request body was recovered from the register's own Angular bundle, so it
// may change without notice.
//   • Federal — https://api.lobbyists.ag.gov.au/search/all (POST JSON)
//   • SA      — https://saglobbyistapi02prdaue.azurewebsites.net/api/lobbyist
//   • QLD     — https://lobbyists.integrity.qld.gov.au/_api/dpc_lobbyists (OData)
//
// NSW, VIC and WA registers are HTML/embedded-JS only, so they are not wired
// here — scraping them would be brittle.

struct LobbyistEntry: Sendable {
    let source: String      // "federal" | "sa" | "qld"
    let name: String
    let role: String
    let organisation: String
    let abn: String
    let registered: String
    let status: String
    let url: String?
}

actor LobbyistRegisterService {

    static let shared = LobbyistRegisterService()

    private let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
        + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0 Safari/537.36"

    // MARK: - Federal

    func federal(query: String = "", page: Int = 1, count: Int = 50) async -> [LobbyistEntry] {
        let body: [String: Any] = [
            "entity": "all",
            "query": query,
            "pageNumber": max(page, 1),
            "pagingCookie": NSNull(),
            "count": min(max(count, 1), 100),
            "sortCriteria": ["fieldName": "", "sortOrder": 0],
            "isDeregistered": false,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: body),
              let json = try? await requestJSON(
                URL(string: "https://api.lobbyists.ag.gov.au/search/all")!,
                method: "POST", body: data,
                headers: ["Content-Type": "application/json"])
        else { return [] }

        let results = (json["resultSet"] as? [[String: Any]]) ?? []
        return results.compactMap { raw in
            func text(_ key: String) -> String {
                guard let value = raw[key] as? String else { return "" }
                return value.trimmingCharacters(in: .whitespaces)
            }
            let name = text("displayName")
            guard !name.isEmpty else { return nil }
            let organisation = (raw["organisation"] as? [String: Any])?["displayName"] as? String ?? ""
            return LobbyistEntry(
                source: "federal",
                name: name,
                role: text("recordType"),
                organisation: organisation,
                abn: text("abn"),
                registered: text("registeredOn").isEmpty ? text("stringDatePublished") : text("registeredOn"),
                status: text("dateDeregistered").isEmpty ? "Registered" : "Deregistered",
                url: "https://lobbyists.ag.gov.au/")
        }
    }

    // MARK: - South Australia

    func southAustralia() async -> [LobbyistEntry] {
        guard let json = try? await requestJSON(
            URL(string: "https://saglobbyistapi02prdaue.azurewebsites.net/api/lobbyist")!
        ) else { return [] }
        let items: [[String: Any]]
        if let array = json as? [[String: Any]] { items = array }
        else if let wrapped = json["$values"] as? [[String: Any]] { items = wrapped }
        else if let wrapped = json["value"] as? [[String: Any]] { items = wrapped }
        else { items = (json["items"] as? [[String: Any]]) ?? [] }
        return items.compactMap { raw in
            func text(_ key: String) -> String {
                guard let value = raw[key] as? String else { return "" }
                return value.trimmingCharacters(in: .whitespaces)
            }
            let name = text("BusinessName")
            guard !name.isEmpty else { return nil }
            return LobbyistEntry(
                source: "sa",
                name: name,
                role: text("TradingName"),
                organisation: text("BusinessName"),
                abn: text("Abn"),
                registered: text("ModifiedDate"),
                status: text("StatusDescription").isEmpty ? text("StatusCode") : text("StatusDescription"),
                url: "https://www.lobbyists.sa.gov.au/")
        }
    }

    // MARK: - Queensland (OData)

    func queensland() async -> [LobbyistEntry] {
        guard let json = try? await requestJSON(
            URL(string: "https://lobbyists.integrity.qld.gov.au/_api/dpc_lobbyists?$top=100")!
        ) else { return [] }
        let items = (json["value"] as? [[String: Any]]) ?? []
        return items.compactMap { raw in
            func text(_ key: String) -> String {
                if let value = raw[key] as? String {
                    return value.trimmingCharacters(in: .whitespaces)
                }
                if let number = raw[key] as? NSNumber { return number.stringValue }
                return ""
            }
            let name = text("dpc_lobbyistname")
            let composed = "\(text("dpc_givenname")) \(text("dpc_familyname"))"
                .trimmingCharacters(in: .whitespaces)
            let display = name.isEmpty ? composed : name
            guard !display.isEmpty else { return nil }
            return LobbyistEntry(
                source: "qld",
                name: display,
                role: text("dpc_positiontitle"),
                organisation: text("dpc_organisationname"),
                abn: text("dpc_abn"),
                registered: text("dpc_registrationdate"),
                status: text("statecode"),
                url: "https://lobbyists.integrity.qld.gov.au/Lobbying-Register/")
        }
    }

    // MARK: - All

    func all(query: String = "") async -> [LobbyistEntry] {
        async let federal = federal(query: query)
        async let sa = southAustralia()
        async let qld = queensland()
        return await federal + sa + qld
    }

    // MARK: - HTTP

    private func requestJSON(
        _ url: URL, method: String = "GET", body: Data? = nil,
        headers: [String: String] = [:]
    ) async throws -> [String: Any] {
        var request = URLRequest(url: url, timeoutInterval: 45)
        request.httpMethod = method
        request.httpBody = body
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { return [:] }
        // SA can return a top-level JSON array; wrap it so callers get one shape.
        if let array = try? JSONSerialization.jsonObject(with: data) as? [Any] {
            return ["items": array]
        }
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }
}
