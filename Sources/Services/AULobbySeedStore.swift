import Foundation
import CryptoKit

// MARK: - Local cache / publishable pack for the Australian lobbying seed index
//
// The same JSON file is both the local cache and the publishable pack: it is
// versioned, deterministic enough to checksum, and every row carries provenance.
// Writes are fail-closed — ChangeGuard must snapshot the old bytes first.

actor AULobbySeedStore {

    static let shared = AULobbySeedStore()

    struct Manifest: Codable, Sendable {
        var schemaVersion: Int
        var generatedAt: Date
        var sha256: String
        var entityCount: Int
        var relationCount: Int
        var sourceCount: Int
    }

    private var cached: AULobbySeedIndex?
    private var lastRefreshAt: Date?
    private var refreshTask: Task<AULobbySeedIndex, Error>?

    private static func directory() -> URL {
        let dir = SwiftMaestroPaths.dataDir
            .appendingPathComponent("au-lobby-seed", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static var indexURL: URL {
        directory().appendingPathComponent("index.json")
    }

    private static var manifestURL: URL {
        directory().appendingPathComponent("manifest.json")
    }

    // MARK: - Read

    func current() async -> AULobbySeedIndex {
        if let cached { return cached }
        let loaded = Self.load()
        cached = loaded
        if lastRefreshAt == nil { lastRefreshAt = loaded.generatedAt }
        return loaded
    }

    /// JSON string rather than `[String: Any]` — dictionaries are not
    /// Sendable, so they cannot cross the actor boundary under Swift 6.
    func status() async -> String {
        let index = await current()
        let payload: [String: Any] = [
            "schema_version": index.schemaVersion,
            "generated_at": ISO8601DateFormatter().string(from: index.generatedAt),
            "entity_count": index.entities.count,
            "relation_count": index.relations.count,
            "source_count": index.sources.count,
            "sources": index.sources.map { [
                "name": $0.name, "count": $0.count,
                "retrieved_at": ISO8601DateFormatter().string(from: $0.retrievedAt),
                "sha256": $0.sha256,
                "licence": $0.licence ?? NSNull(),
            ] as [String: Any] },
            "index_path": Self.indexURL.path,
            "manifest_path": Self.manifestURL.path,
            "last_refresh_at": lastRefreshAt.map {
                ISO8601DateFormatter().string(from: $0)
            } as Any,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let string = String(data: data, encoding: .utf8) else {
            return #"{"error":"failed to encode seed status"}"#
        }
        return string
    }

    func exportPaths() -> [String] {
        [Self.indexURL.path, Self.manifestURL.path]
    }

    // MARK: - Refresh

    /// Refreshes once per `maxAge` window and never stacks concurrent passes.
    /// Pass `force: true` for the explicit agent tool or a manual button.
    func refreshIfStale(
        maxAge: TimeInterval = 24 * 60 * 60,
        force: Bool = false
    ) async throws -> AULobbySeedIndex {
        if !force, let last = lastRefreshAt,
           Date().timeIntervalSince(last) < maxAge {
            return await current()
        }
        if let existing = refreshTask {
            return try await existing.value
        }
        let task = Task {
            let index = await AULobbySeedHarvester.harvest()
            try await self.save(index)
            return index
        }
        refreshTask = task
        defer { refreshTask = nil }
        return try await task.value
    }

    /// Load an externally published pack. The caller verifies SHA-256 first;
    /// this method never fetches anything by itself.
    func install(_ index: AULobbySeedIndex) async throws {
        try await save(index)
    }

    // MARK: - Persistence

    private func save(_ index: AULobbySeedIndex) async throws {
        let data = try JSONEncoder().encode(index)
        let url = Self.indexURL
        // Fail closed: an unsnapshotable overwrite is an unrollbackable one.
        try ChangeGuard.shared.snapshotForMutation(
            path: url.path, kind: .overwrite,
            tool: "au_lobby_seed_refresh")
        try data.write(to: url, options: .atomic)

        let manifest = Manifest(
            schemaVersion: index.schemaVersion,
            generatedAt: index.generatedAt,
            sha256: Self.sha256Hex(data),
            entityCount: index.entities.count,
            relationCount: index.relations.count,
            sourceCount: index.sources.count)
        let manifestData = try JSONEncoder().encode(manifest)
        try manifestData.write(to: Self.manifestURL, options: .atomic)

        cached = index
        lastRefreshAt = Date()
    }

    private static func load() -> AULobbySeedIndex {
        guard let data = try? Data(contentsOf: indexURL),
              let index = try? JSONDecoder().decode(AULobbySeedIndex.self, from: data) else {
            return .empty
        }
        return index
    }

    private static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
