import Foundation

// MARK: - data.gov.au CKAN Service
//
// Read-only access to the Australian Government's CKAN 2.11 catalogue.
// The API lives under /data (the bare /api/3 path is a 404). All read actions
// are anonymous. Discovery flow:
//   package_search → package_show → datastore_search (or resource download)
//
// Only resources with datastore_active: true have queryable rows; the rest
// are links, PDFs or GIS bundles and are returned as pointers only.

struct CKANResourceSummary: Sendable {
    let id: String
    let name: String
    let format: String
    let datastoreActive: Bool
    let downloadURL: String?
}

struct CKANDatasetSummary: Sendable {
    let id: String
    let name: String
    let title: String
    let notes: String?
    let modified: String?
    let organization: String?
    let resources: [CKANResourceSummary]
}

struct CKANDatasetPage: Sendable {
    let count: Int
    let datasets: [CKANDatasetSummary]
}

struct CKANRecordPage: Sendable {
    let total: Int
    let fields: [String]
    let records: [[String: String]]
}

actor CKANDataGovService {

    static let shared = CKANDataGovService()

    private let base = "https://data.gov.au/data/api/3/action"
    private let userAgent = "SwiftMaestro-CKAN/1.0 (local research; data.gov.au)"
    private let cacheTTL: TimeInterval = 900
    private let minimumRequestInterval: TimeInterval = 0.5

    private var cache: [String: (date: Date, value: [String: Any])] = [:]
    private var lastRequest: Date?

    // MARK: Dataset discovery

    /// Search the catalogue. `rows` is capped at 1000 by CKAN.
    func search(query: String, rows: Int = 20) async -> CKANDatasetPage? {
        var components = URLComponents(string: "\(base)/package_search")!
        components.queryItems = [
            URLQueryItem(name: "q", value: query.isEmpty ? "*:*" : query),
            URLQueryItem(name: "rows", value: String(min(max(rows, 1), 1000))),
        ]
        guard let json = try? await getJSON(components.url),
              json["success"] as? Bool == true,
              let result = json["result"] as? [String: Any],
              let rawDatasets = result["results"] as? [[String: Any]] else { return nil }
        return CKANDatasetPage(
            count: (result["count"] as? Int) ?? rawDatasets.count,
            datasets: rawDatasets.map(datasetSummary))
    }

    /// Full metadata + resources for one dataset id or slug.
    func dataset(id: String) async -> CKANDatasetSummary? {
        var components = URLComponents(string: "\(base)/package_show")!
        components.queryItems = [URLQueryItem(name: "id", value: id)]
        guard let json = try? await getJSON(components.url),
              json["success"] as? Bool == true,
              let result = json["result"] as? [String: Any] else { return nil }
        return datasetSummary(result)
    }

    // MARK: Datastore rows

    /// Queryable rows for a datastore-backed resource. `query` is CKAN's
    /// full-text `q` parameter; use offset/limit for paging (the SQL endpoint
    /// has a hard 32,001-row ceiling, so paging is the safe bulk path).
    func records(
        resourceID: String, query: String? = nil,
        limit: Int = 100, offset: Int = 0
    ) async -> CKANRecordPage? {
        var components = URLComponents(string: "\(base)/datastore_search")!
        var items = [
            URLQueryItem(name: "resource_id", value: resourceID),
            URLQueryItem(name: "limit", value: String(min(max(limit, 1), 1000))),
            URLQueryItem(name: "offset", value: String(max(offset, 0))),
        ]
        if let query, !query.isEmpty {
            items.append(URLQueryItem(name: "q", value: query))
        }
        components.queryItems = items

        guard let json = try? await getJSON(components.url),
              json["success"] as? Bool == true,
              let result = json["result"] as? [String: Any],
              let rawRecords = result["records"] as? [[String: Any]] else { return nil }

        let fields = ((result["fields"] as? [[String: Any]]) ?? [])
            .compactMap { $0["id"] as? String }
        return CKANRecordPage(
            total: (result["total"] as? Int) ?? rawRecords.count,
            fields: fields,
            records: rawRecords.map { raw in
                var flattened: [String: String] = [:]
                for (key, value) in raw where key != "_id" {
                    flattened[key] = CKANDataGovService.flatten(value)
                }
                return flattened
            })
    }

    // MARK: Parsing

    private func datasetSummary(_ raw: [String: Any]) -> CKANDatasetSummary {
        let organization = (raw["organization"] as? [String: Any])
        let resources = (raw["resources"] as? [[String: Any]]) ?? []
        return CKANDatasetSummary(
            id: string(raw, "id") ?? "",
            name: string(raw, "name") ?? "",
            title: string(raw, "title") ?? string(raw, "name") ?? "Untitled dataset",
            notes: string(raw, "notes"),
            modified: string(raw, "metadata_modified"),
            organization: organization.flatMap { string($0, "title") ?? string($0, "name") },
            resources: resources.map { resource in
                CKANResourceSummary(
                    id: string(resource, "id") ?? "",
                    name: string(resource, "name") ?? string(resource, "description") ?? "Resource",
                    format: (string(resource, "format") ?? "").uppercased(),
                    datastoreActive: resource["datastore_active"] as? Bool ?? false,
                    downloadURL: string(resource, "url"))
            })
    }

    private func string(_ dictionary: [String: Any], _ key: String) -> String? {
        guard let value = dictionary[key] else { return nil }
        if let text = value as? String, !text.isEmpty { return text }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    private static func flatten(_ value: Any?) -> String {
        guard let value else { return "" }
        if let text = value as? String { return text }
        if let bool = value as? Bool { return bool ? "true" : "false" }
        if let number = value as? NSNumber { return number.stringValue }
        if let array = value as? [Any] {
            return (try? String(decoding: JSONSerialization.data(withJSONObject: array), as: UTF8.self)) ?? ""
        }
        if let object = value as? [String: Any] {
            return (try? String(decoding: JSONSerialization.data(withJSONObject: object), as: UTF8.self)) ?? ""
        }
        return String(describing: value)
    }

    // MARK: HTTP

    private func getJSON(_ url: URL?) async throws -> [String: Any] {
        guard let url else { return [:] }
        let key = url.absoluteString
        if let cached = cache[key], Date().timeIntervalSince(cached.date) < cacheTTL {
            return cached.value
        }

        if let last = lastRequest {
            let elapsed = Date().timeIntervalSince(last)
            if elapsed < minimumRequestInterval {
                try? await Task.sleep(for: .seconds(minimumRequestInterval - elapsed))
            }
        }
        lastRequest = Date()

        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { return [:] }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        cache[key] = (Date(), json)
        return json
    }
}
