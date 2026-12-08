import Foundation

// MARK: - ArtCraft Crafting Apps — models
//
// SwiftMaestro controls the ArtCraft team's open-source "Crafting Apps"
// (https://getartcraft.com) when the user installs them. It no longer ships
// the 6.5 GB payload: the authored `craft-apps-manifest.json` describes the
// apps, their MCP args and file-type routing, and the launcher/MCP code
// resolves a user-installed desktop app and its CLI via LaunchServices.
//
// `craft-apps-versions.json` is still read when an older install's staged
// payload exists, for backwards compatibility; it is no longer required.
//
// Attribution: see the `attribution` string in the manifest, surfaced in
// Settings. The ArtCraft name/logos are trademarks of the ArtCraft Team used
// only to identify their official builds; SwiftMaestro is not affiliated with
// or endorsed by ArtCraft.

/// One Craft app as described by the authored manifest.
struct CraftApp: Codable, Identifiable, Sendable, Hashable {
    let id: String
    let name: String
    /// GitHub repo, e.g. `storytold/photocraft` — used by the updater.
    let repo: String
    /// One-line human description (Settings UI).
    let summary: String
    /// Bundle identifier of the desktop app (fallback launch lookup).
    let bundleID: String
    /// Argument vector for the CLI's MCP server subcommand.
    let mcpArgs: [String]
    /// Lowercased file extensions this app should handle — drives MaestroDAM's
    /// "Open in Craft App" routing.
    let fileExtensions: [String]
    /// Whether this server's tools are advertised to interactive chats.
    /// Large tool tables dominate the prompt (see MCPServerEntry.advertise),
    /// so only the headline apps default to true.
    let advertise: Bool
    /// Whether the MCP server entry starts enabled.
    let enabledByDefault: Bool

    /// MCP server entry name registered in Settings → MCP.
    var mcpEntryName: String { "craft-\(id)" }
}

/// Per-app facts recorded by the fetch script after its scans passed.
struct CraftAppVersion: Codable, Sendable, Hashable {
    /// Release tag, e.g. `v0.3.0`.
    let version: String
    /// Actual CLI binary filename inside the payload dir (renames happen —
    /// pdfcraft's release assets currently use a `printcraft` prefix).
    let cliExecutable: String?
    /// `.app` bundle filename inside the payload dir, if the GUI was fetched.
    let guiApp: String?
    /// SHA-256 of the downloaded CLI zip (from the release's SHA256SUMS.txt).
    let sha256: String?
    /// Whether `<cli> --help` advertises an `mcp` subcommand.
    let mcpSupported: Bool?
    /// ISO-8601 timestamp of when the two-stage scan completed.
    let verifiedAt: String?
}

/// Top-level authored manifest.
struct CraftAppManifest: Codable, Sendable {
    let schemaVersion: Int
    let attribution: String
    let apps: [CraftApp]
}

// MARK: - Catalog (static loading + routing)

enum CraftAppCatalog {

    /// Cached manifest — the context-menu builder consults this on every
    /// right-click; decoding JSON each time would be wasteful.
    static let manifest: CraftAppManifest? = {
        guard let url = Bundle.main.url(forResource: "craft-apps-manifest", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(CraftAppManifest.self, from: data)
        else {
            NSLog("[CraftApp] No craft-apps-manifest.json in bundle — Crafting Apps disabled")
            return nil
        }
        return decoded
    }()

    /// All configured apps, manifest order.
    static var apps: [CraftApp] { manifest?.apps ?? [] }

    /// Apps eligible for the Apps panel: only ones actually installed and
    /// usable right now. The full manifest is still used for MCP registration
    /// and for the Settings install/discovery list.
    static var launcherApps: [CraftApp] {
        let candidates = versions.isEmpty ? apps : apps.filter { versions[$0.id] != nil }
        return candidates.filter { CraftAppInstallService.shared.isInstalled($0) }
    }

    /// Expected CLI filename for a manually installed app. Release asset names
    /// are inconsistent (pdfcraft ships `printcraft-cli`), so this is only a
    /// first guess — the installer also probes Contents/MacOS for a `*cli` binary.
    static func defaultCLIName(for app: CraftApp) -> String {
        app.id == "pdfcraft" ? "printcraft-cli" : "\(app.id)-cli"
    }

    /// Attribution notice for Settings / About.
    static var attribution: String { manifest?.attribution ?? "" }

    /// Root of the fetched payload inside the app bundle (may be absent when
    /// `scripts/fetch-craft-apps.sh` hasn't run).
    static var bundlePayloadURL: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("craft-apps", isDirectory: true)
    }

    /// Version record for one app. Falls back to manifest-derived defaults
    /// when no bundled payload exists, so MCP registration and launcher rows
    /// work with a manually installed app.
    static func fetchedVersion(for app: CraftApp) -> CraftAppVersion? {
        if let recorded = versions[app.id] { return recorded }
        return CraftAppVersion(
            version: "manual",
            cliExecutable: defaultCLIName(for: app),
            guiApp: nil,
            sha256: nil,
            mcpSupported: app.mcpArgs.isEmpty ? false : true,
            verifiedAt: nil
        )
    }

    /// Parsed `craft-apps-versions.json` from the bundle payload (cached).
    static let versions: [String: CraftAppVersion] = {
        guard let payload = bundlePayloadURL else { return [:] }
        let url = payload.appendingPathComponent("craft-apps-versions.json")
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: CraftAppVersion].self, from: data)
        else { return [:] }
        return decoded
    }()

    /// Apps whose file-type routing matches at least one of the given assets.
    /// Manifest order is preserved so PhotoCraft (the common case) stays on
    /// top. Result is order-unique by app id.
    static func matchingApps(for assets: [DAMAsset]) -> [CraftApp] {
        guard !apps.isEmpty, !assets.isEmpty else { return [] }
        let assetExtensions = Set(assets.map {
            URL(fileURLWithPath: $0.path).pathExtension.lowercased()
        }).filter { !$0.isEmpty }
        guard !assetExtensions.isEmpty else { return [] }
        return apps.filter { app in
            !assetExtensions.isDisjoint(with: app.fileExtensions)
        }
    }
}
