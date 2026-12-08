import Foundation
import MLXLMCommon
import SwiftMaestroKit

// MARK: - OSINT profile tools

extension MaestroTools {

    /// Categorized as `.memory` alongside todo/plan tools because building an
    /// OSINT profile is a form of structured memory about the investigation.
    static func registerOSINTProfileTools() async {
        await ToolRegistry.shared.register([
            ToolDefinition(
                name: "add_profile_finding",
                spec: osintProfileToolSpecs[0],
                category: ToolCategory.memory.rawValue,
                handler: { call in await addProfileFinding(call) }),
            ToolDefinition(
                name: "read_profile",
                spec: osintProfileToolSpecs[1],
                category: ToolCategory.memory.rawValue,
                handler: { call in await readProfile(call) }),
            ToolDefinition(
                name: "update_finding_status",
                spec: osintProfileToolSpecs[2],
                category: ToolCategory.memory.rawValue,
                handler: { call in await updateFindingStatus(call) }),
            ToolDefinition(
                name: "create_osint_profile",
                spec: osintProfileToolSpecs[3],
                category: ToolCategory.memory.rawValue,
                handler: { call in await createOSINTProfile(call) }),
            ToolDefinition(
                name: "switch_osint_profile",
                spec: osintProfileToolSpecs[4],
                category: ToolCategory.memory.rawValue,
                handler: { call in await switchOSINTProfile(call) }),
            ToolDefinition(
                name: "list_osint_profiles",
                spec: osintProfileToolSpecs[5],
                category: ToolCategory.memory.rawValue,
                handler: { call in await listOSINTProfiles(call) }),
            ToolDefinition(
                name: "rename_osint_profile",
                spec: osintProfileToolSpecs[6],
                category: ToolCategory.memory.rawValue,
                handler: { call in await renameOSINTProfile(call) }),
            ToolDefinition(
                name: "delete_osint_profile",
                spec: osintProfileToolSpecs[7],
                category: ToolCategory.memory.rawValue,
                handler: { call in await deleteOSINTProfile(call) }),
            ToolDefinition(
                name: "open_platform_profile",
                spec: osintProfileToolSpecs[8],
                category: ToolCategory.memory.rawValue,
                handler: { call in await openPlatformProfile(call) }),
            ToolDefinition(
                name: "map_profile_references",
                spec: osintProfileToolSpecs[9],
                category: ToolCategory.memory.rawValue,
                handler: { call in await mapProfileReferences(call) }),
            ToolDefinition(
                name: "osint_domain_sweep",
                spec: osintProfileToolSpecs[10],
                category: ToolCategory.memory.rawValue,
                handler: { call in await osintDomainSweep(call) }),
            ToolDefinition(
                name: "osint_email_sweep",
                spec: osintProfileToolSpecs[11],
                category: ToolCategory.memory.rawValue,
                handler: { call in await osintEmailSweep(call) }),
        ])
    }

    private static var osintProfileToolSpecs: [ToolSpec] {
        let entityTypeEnum: [String: any Sendable] = [
            "type": "string",
            "enum": OSINTEntityType.allCases.map(\.rawValue) as [any Sendable],
            "description": "Kind of information: name, account, email, phone, address, location, organization, website, image, document, relationship, alias, or other.",
        ]
        let confidenceEnum: [String: any Sendable] = [
            "type": "string",
            "enum": OSINTConfidence.allCases.map(\.rawValue) as [any Sendable],
            "description": "Model confidence in this finding.",
        ]
        let statusEnum: [String: any Sendable] = [
            "type": "string",
            "enum": OSINTVerificationStatus.allCases.map(\.rawValue) as [any Sendable],
            "description": "Investigator review status.",
        ]
        let statusFilterEnum: [String: any Sendable] = [
            "type": "string",
            "enum": ["all", "accepted", "unverified", "unsure", "rejected"] as [any Sendable],
            "description": "Filter by verification status.",
        ]
        return [
            rawSpec("add_profile_finding",
                "Record a discovered OSINT finding to the subject profile. The investigator "
                + "reviews it in the profile panel. Only record publicly available information "
                + "from lawful sources. Cite the source and URL when possible.",
                properties: [
                    "entity_type": entityTypeEnum,
                    "value": ["type": "string", "description": "The actual value: username, email, address, URL, name, etc."],
                    "label": ["type": "string", "description": "Optional short label, e.g. 'Instagram — professional account'."],
                    "source": ["type": "string", "description": "Where this was found, e.g. 'web_search', 'Instagram public profile', 'company registry'."],
                    "source_url": ["type": "string", "description": "Direct URL to the source, if available."],
                    "confidence": confidenceEnum,
                    "notes": ["type": "string", "description": "Optional context, caveats, or why this matters."],
                ], required: ["entity_type", "value", "source"]),
            rawSpec("read_profile",
                "Read the current OSINT profile for this chat, including all recorded findings "
                + "and their verification status. Use this before planning the next search so "
                + "you build on accepted leads and avoid rejected false positives.",
                properties: [
                    "status_filter": statusFilterEnum,
                ], required: []),
            rawSpec("update_finding_status",
                "Update the verification status or notes of an existing profile finding. "
                + "Usually called in response to the investigator's review, but the agent may "
                + "also refine confidence as more evidence emerges.",
                properties: [
                    "finding_id": ["type": "string", "description": "The UUID of the finding to update."],
                    "status": statusEnum,
                    "notes": ["type": "string", "description": "Updated notes or rationale."],
                ], required: ["finding_id"]),
            rawSpec("create_osint_profile",
                "Create a new OSINT subject profile for this agent. Use this when the user "
                + "wants to investigate a different person/entity without losing the current "
                + "profile. The new profile becomes active by default.",
                properties: [
                    "name": ["type": "string", "description": "Optional subject name, e.g. 'John Doe' or 'Acme Corp'."],
                    "activate": ["type": "boolean", "description": "Make this profile active immediately (default true)."],
                ], required: []),
            rawSpec("switch_osint_profile",
                "Switch the active OSINT profile for this agent. New findings will be recorded "
                + "to the selected profile and its accepted findings will guide the next search.",
                properties: [
                    "profile_id": ["type": "string", "description": "UUID of the profile to activate. Use list_osint_profiles to discover ids."],
                ], required: ["profile_id"]),
            rawSpec("list_osint_profiles",
                "List all saved OSINT profiles for this agent, including ids, subject names, "
                + "finding counts, and which one is active.",
                properties: [:], required: []),
            rawSpec("rename_osint_profile",
                "Rename an existing OSINT profile's subject name.",
                properties: [
                    "profile_id": ["type": "string", "description": "UUID of the profile to rename."],
                    "name": ["type": "string", "description": "New subject name."],
                ], required: ["profile_id", "name"]),
            rawSpec("delete_osint_profile",
                "Permanently delete an OSINT profile and all its findings. Use with care.",
                properties: [
                    "profile_id": ["type": "string", "description": "UUID of the profile to delete."],
                ], required: ["profile_id"]),
            rawSpec("open_platform_profile",
                "Open a public profile page DIRECTLY from a platform name and an exact "
                + "username/handle. Use this INSTEAD of web_search whenever the user has already "
                + "given you a platform + handle (e.g. 'YouTube user @lynch_horror'). It builds the "
                + "canonical URL from an allowlist, opens it in SwiftBrowser and records the account "
                + "in the OSINT profile — no search, no guessing, no lookalike accounts. Copy the "
                + "handle EXACTLY as supplied: underscores, dots, hyphens and capitalisation are "
                + "significant (@lynch_horror and @lynchhorror are DIFFERENT accounts). Then use "
                + "browser_read on the returned tab_id for page content.",
                properties: [
                    "platform": ["type": "string", "description": "Platform: youtube, x/twitter, instagram, linkedin, linkedin_company, facebook, reddit, tiktok, threads, twitch, github, telegram, vimeo, dailymotion, vk, or a Mastodon host such as mastodon.social."],
                    "handle": ["type": "string", "description": "Exact username/handle as the user wrote it, with or without a leading @. Do not change or normalise it."],
                    "background": ["type": "boolean", "description": "Open without focusing the tab (default false)."],
                ], required: ["platform", "handle"]),
            rawSpec("map_profile_references",
                "Map the links and references on an already-open profile page into the OSINT "
                + "profile. Call this right after open_platform_profile + browser_read: it extracts "
                + "linked platform profiles, @mentions and email addresses, records them as new "
                + "unverified findings linked to the source account, and returns each reference "
                + "with its platform and exact handle. Feed each handle into the closest matching "
                + "installed OSINT tool, then call open_platform_profile on linked profiles and "
                + "repeat the loop.",
                properties: [
                    "tab_id": ["type": "string", "description": "Tab to map (default: active tab). Use the tab_id returned by open_platform_profile."],
                    "parent_finding_id": ["type": "string", "description": "Finding id of the source account, so new references are linked to it in the profile graph."],
                ], required: []),
            rawSpec("osint_domain_sweep",
                "Fan a domain out to subfinder, theharvester, dnsrecon and sublist3r in "
                + "parallel. Use this for a company or organisation's domain to find "
                + "subdomains, hosts, emails and DNS records in one call instead of "
                + "four model-driven calls. Returns per-source timeouts and all findings.",
                properties: [
                    "domain": ["type": "string", "description": "Bare domain, e.g. example.com.au."],
                    "parent_finding_id": ["type": "string", "description": "Optional source finding id for context."],
                ], required: ["domain"]),
            rawSpec("osint_email_sweep",
                "Fan an email address out to holehe, ghunt_email and prot1ntelligence in "
                + "parallel to find account registrations and linked public information. "
                + "Only use for addresses connected to the political lobbying investigation. "
                + "Returns per-source timeouts and all findings.",
                properties: [
                    "email": ["type": "string", "description": "Email address to check."],
                    "parent_finding_id": ["type": "string", "description": "Optional source finding id for context."],
                ], required: ["email"]),
        ]
    }

    // MARK: - Args

    private struct AddProfileFindingArgs: Codable {
        let entity_type: String
        let value: String
        let label: String?
        let source: String
        let source_url: String?
        let confidence: String?
        let notes: String?
        let agent_id: String?
    }

    private struct ReadProfileArgs: Codable {
        let status_filter: String?
        let agent_id: String?
    }

    private struct UpdateFindingStatusArgs: Codable {
        let finding_id: String
        let status: String?
        let notes: String?
        let agent_id: String?
    }

    private struct CreateOSINTProfileArgs: Codable {
        let name: String?
        let activate: Bool?
        let agent_id: String?
    }

    private struct SwitchOSINTProfileArgs: Codable {
        let profile_id: String
        let agent_id: String?
    }

    private struct ListOSINTProfilesArgs: Codable {
        let agent_id: String?
    }

    private struct RenameOSINTProfileArgs: Codable {
        let profile_id: String
        let name: String
        let agent_id: String?
    }

    private struct DeleteOSINTProfileArgs: Codable {
        let profile_id: String
        let agent_id: String?
    }

    private struct OpenPlatformProfileArgs: Codable {
        let platform: String
        let handle: String
        let background: Bool?
        let agent_id: String?
    }

    private struct MapProfileReferencesArgs: Codable {
        let tab_id: String?
        let parent_finding_id: String?
        let agent_id: String?
    }

    private struct ProfileReference: Sendable {
        let type: OSINTEntityType
        let value: String
        let label: String
        let platform: String?
        let handle: String?
        let sourceURL: String?
    }

    private struct SweepTargetArgs: Decodable {
        let domain: String?
        let email: String?
        let parent_finding_id: String?
        let agent_id: String?
    }

    // MARK: - Handlers

    private static func addProfileFinding(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: AddProfileFindingArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        guard let agentID = args.agent_id, let agentUUID = UUID(uuidString: agentID) else {
            return errorJSON("agent_id unavailable")
        }
        guard let entityType = OSINTEntityType(rawValue: args.entity_type) else {
            return errorJSON("invalid entity_type '\(args.entity_type)'")
        }
        let value = sanitizeModelText(args.value)
        guard !value.isEmpty else {
            return errorJSON("missing or empty value")
        }
        let source = sanitizeModelText(args.source)
        let confidence = args.confidence.flatMap(OSINTConfidence.init(rawValue:)) ?? .medium

        return await MainActor.run {
            guard let store = osintProfileStore else { return errorJSON("OSINT profile store unavailable") }
            let finding = OSINTProfileFinding(
                entityType: entityType,
                value: value,
                label: args.label.map(sanitizeModelText),
                source: source,
                sourceURL: args.source_url.map(sanitizeModelText),
                confidence: confidence,
                notes: args.notes.map(sanitizeModelText)
            )
            store.addFinding(finding, for: agentUUID)
            return jsonString(["finding_id": finding.id.uuidString, "recorded": true])
        }
    }

    private static func readProfile(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: ReadProfileArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        guard let agentID = args.agent_id, let agentUUID = UUID(uuidString: agentID) else {
            return errorJSON("agent_id unavailable")
        }
        let filterRaw = args.status_filter ?? "all"
        return await MainActor.run {
            guard let store = osintProfileStore else { return errorJSON("OSINT profile store unavailable") }
            let profile = store.profile(for: agentUUID)
            let findings: [OSINTProfileFinding]
            switch filterRaw {
            case "accepted": findings = profile.findings.filter { $0.verificationStatus == .accepted }
            case "unverified": findings = profile.findings.filter { $0.verificationStatus == .unverified }
            case "unsure": findings = profile.findings.filter { $0.verificationStatus == .unsure }
            case "rejected": findings = profile.findings.filter { $0.verificationStatus == .rejected }
            default: findings = profile.findings
            }
            let payload: [String: Any] = [
                "subject_name": profile.subjectName as Any,
                "finding_count": findings.count,
                "findings": findings.map(findingDict),
            ]
            guard let data = try? JSONSerialization.data(withJSONObject: payload),
                  let string = String(data: data, encoding: .utf8) else {
                return errorJSON("failed to serialize profile")
            }
            return string
        }
    }

    private static func updateFindingStatus(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: UpdateFindingStatusArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        guard let agentID = args.agent_id, let agentUUID = UUID(uuidString: agentID) else {
            return errorJSON("agent_id unavailable")
        }
        guard let findingUUID = UUID(uuidString: args.finding_id) else {
            return errorJSON("invalid finding_id")
        }
        let status = args.status.flatMap(OSINTVerificationStatus.init(rawValue:))
        let notes = args.notes.map(sanitizeModelText)
        return await MainActor.run {
            guard let store = osintProfileStore else { return errorJSON("OSINT profile store unavailable") }
            guard store.updateFinding(id: findingUUID, verificationStatus: status, notes: notes, for: agentUUID) != nil else {
                return errorJSON("finding not found")
            }
            return jsonString(["updated": true])
        }
    }

    private static func createOSINTProfile(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: CreateOSINTProfileArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        guard let agentID = args.agent_id, let agentUUID = UUID(uuidString: agentID) else {
            return errorJSON("agent_id unavailable")
        }
        let name = args.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let activate = args.activate ?? true
        return await MainActor.run {
            guard let store = osintProfileStore else { return errorJSON("OSINT profile store unavailable") }
            let profile = store.createProfile(name: name?.isEmpty == false ? name : nil, activate: activate, for: agentUUID)
            return jsonString([
                "profile_id": profile.id.uuidString,
                "subject_name": profile.subjectName as Any,
                "active": activate,
            ])
        }
    }

    private static func switchOSINTProfile(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: SwitchOSINTProfileArgs.self),
              let profileUUID = UUID(uuidString: args.profile_id) else {
            return errorJSON("'profile_id' is required")
        }
        guard let agentID = args.agent_id, let agentUUID = UUID(uuidString: agentID) else {
            return errorJSON("agent_id unavailable")
        }
        return await MainActor.run {
            guard let store = osintProfileStore else { return errorJSON("OSINT profile store unavailable") }
            let success = store.switchProfile(id: profileUUID, for: agentUUID)
            return jsonString(["switched": success])
        }
    }

    private static func listOSINTProfiles(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: ListOSINTProfilesArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        guard let agentID = args.agent_id, let agentUUID = UUID(uuidString: agentID) else {
            return errorJSON("agent_id unavailable")
        }
        return await MainActor.run {
            guard let store = osintProfileStore else { return errorJSON("OSINT profile store unavailable") }
            let activeID = store.activeProfileID(for: agentUUID)
            let profiles = store.allProfiles(for: agentUUID)
            let payload: [String: Any] = [
                "active_profile_id": activeID?.uuidString as Any,
                "profile_count": profiles.count,
                "profiles": profiles.map { p in
                    [
                        "id": p.id.uuidString,
                        "subject_name": p.subjectName as Any,
                        "finding_count": p.findings.count,
                        "accepted_count": p.findings.filter { $0.verificationStatus == .accepted }.count,
                        "active": p.id == activeID,
                        "updated_at": ISO8601DateFormatter().string(from: p.updatedAt),
                    ] as [String: Any]
                },
            ]
            return jsonString(payload)
        }
    }

    private static func renameOSINTProfile(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: RenameOSINTProfileArgs.self),
              let profileUUID = UUID(uuidString: args.profile_id) else {
            return errorJSON("'profile_id' is required")
        }
        guard let agentID = args.agent_id, let agentUUID = UUID(uuidString: agentID) else {
            return errorJSON("agent_id unavailable")
        }
        return await MainActor.run {
            guard let store = osintProfileStore else { return errorJSON("OSINT profile store unavailable") }
            let success = store.renameProfile(id: profileUUID, name: args.name, for: agentUUID)
            return jsonString(["renamed": success])
        }
    }

    private static func deleteOSINTProfile(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: DeleteOSINTProfileArgs.self),
              let profileUUID = UUID(uuidString: args.profile_id) else {
            return errorJSON("'profile_id' is required")
        }
        guard let agentID = args.agent_id, let agentUUID = UUID(uuidString: agentID) else {
            return errorJSON("agent_id unavailable")
        }
        return await MainActor.run {
            guard let store = osintProfileStore else { return errorJSON("OSINT profile store unavailable") }
            let success = store.deleteProfile(id: profileUUID, for: agentUUID)
            return jsonString(["deleted": success])
        }
    }

    /// Deterministic fast path for "platform + handle" lookups. The handle is
    /// investigator-supplied data: it is copied through verbatim, never
    /// lowercased, spell-corrected or "tidied" by the model.
    private static func openPlatformProfile(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: OpenPlatformProfileArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        guard let agentID = args.agent_id, let agentUUID = UUID(uuidString: agentID) else {
            return errorJSON("agent_id unavailable")
        }

        let platform = args.platform.trimmingCharacters(in: .whitespacesAndNewlines)
        var handle = args.handle.trimmingCharacters(in: .whitespacesAndNewlines)
        if handle.hasPrefix("@") { handle.removeFirst() }
        handle = handle.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !platform.isEmpty, !handle.isEmpty else {
            return errorJSON("both 'platform' and 'handle' are required")
        }
        // Accept only characters legal in a profile path segment. Crucially,
        // `_`, `.` and `-` are preserved exactly — never normalised away.
        let legalHandleCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_.-"))
        guard handle.unicodeScalars.allSatisfy({ legalHandleCharacters.contains($0) }) else {
            return errorJSON("invalid handle '\(handle)': use only letters, numbers, _, . and -")
        }
        guard let url = platformProfileURL(platform: platform, handle: handle) else {
            return errorJSON("unsupported platform '\(platform)'. Use one of: youtube, x/twitter, "
                + "instagram, linkedin, linkedin_company, facebook, reddit, tiktok, threads, "
                + "twitch, github, telegram, vimeo, dailymotion, vk, or a Mastodon host.")
        }

        // Reuse browser_open's tab reuse, panel surfacing and dead-link checks.
        let browserResult = await openBrowserURL(
            url.absoluteString, background: args.background ?? false)
        var result = decodeJSONObject(browserResult)
        result["platform"] = platform
        result["handle"] = handle
        // Report the canonical URL, not WebKit's possibly normalised one, so
        // the exact handle survives in the tool output.
        result["url"] = url.absoluteString

        let findingID: UUID? = await MainActor.run {
            guard let store = osintProfileStore else { return nil }
            let finding = OSINTProfileFinding(
                entityType: .account,
                value: url.absoluteString,
                label: "\(platform) — \(handle)",
                source: OSINTProfileFinding.directURLSource,
                sourceURL: url.absoluteString,
                confidence: .high,
                verificationStatus: .accepted,
                notes: "Opened directly at the canonical profile URL; handle preserved exactly."
            )
            store.addFinding(finding, for: agentUUID)
            return finding.id
        }
        result["finding_id"] = findingID?.uuidString
        return jsonString(result)
    }

    /// Canonical profile URL templates. Allowlisted deliberately: the model
    /// must never invent a URL, and a known handle must survive byte-for-byte.
    static func platformProfileURL(platform: String, handle: String) -> URL? {
        var normalized = platform.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        normalized = normalized.replacingOccurrences(of: "@", with: "")
        if normalized == "t.me" || normalized == "telegram.me" { normalized = "telegram" }
        let knownHosts = ["twitter.com", "x.com", "youtube.com", "instagram.com", "facebook.com",
                          "linkedin.com", "reddit.com", "tiktok.com", "threads.net", "twitch.tv",
                          "github.com", "telegram.me", "t.me"]
        if knownHosts.contains(normalized) {
            normalized = normalized.replacingOccurrences(of: ".com", with: "")
                .replacingOccurrences(of: ".net", with: "")
                .replacingOccurrences(of: ".tv", with: "")
                .replacingOccurrences(of: ".me", with: "")
        }
        let path: String
        switch normalized {
        case "youtube", "yt": path = "https://www.youtube.com/@\(handle)"
        case "x", "twitter": path = "https://x.com/\(handle)"
        case "instagram": path = "https://www.instagram.com/\(handle)/"
        case "linkedin": path = "https://www.linkedin.com/in/\(handle)/"
        case "linkedin_company", "linkedin-company": path = "https://www.linkedin.com/company/\(handle)/"
        case "facebook", "fb": path = "https://www.facebook.com/\(handle)"
        case "reddit": path = "https://www.reddit.com/user/\(handle)/"
        case "tiktok": path = "https://www.tiktok.com/@\(handle)"
        case "threads": path = "https://www.threads.net/@\(handle)"
        case "twitch": path = "https://www.twitch.tv/\(handle)"
        case "github": path = "https://github.com/\(handle)"
        case "telegram", "tg": path = "https://t.me/\(handle)"
        case "vimeo": path = "https://vimeo.com/\(handle)"
        case "dailymotion": path = "https://www.dailymotion.com/\(handle)"
        case "vk": path = "https://vk.com/\(handle)"
        default:
            // Mastodon handles need their instance: pass the host as `platform`,
            // e.g. "mastodon.social" -> https://mastodon.social/@handle
            let hostCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-"))
            guard normalized.contains("."),
                  normalized.unicodeScalars.allSatisfy({ hostCharacters.contains($0) }) else {
                return nil
            }
            path = "https://\(normalized)/@\(handle)"
        }
        return URL(string: path)
    }

    private static func decodeJSONObject(_ json: String) -> [String: Any] {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else { return [:] }
        return dict
    }

    /// Extract linked platform profiles, @mentions and emails from a profile
    /// page, record them as findings linked to the source account, and hand the
    /// model a compact list it can route to the right OSINT tools.
    @MainActor
    private static func mapProfileReferences(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: MapProfileReferencesArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        guard let agentID = args.agent_id, let agentUUID = UUID(uuidString: agentID) else {
            return errorJSON("agent_id unavailable")
        }
        guard let store = osintProfileStore else { return errorJSON("OSINT profile store unavailable") }
        let browserStore = WebBrowserStore.shared
        guard let tab = resolveTab(args.tab_id, in: browserStore) else { return errorJSON("No active tab") }
        await waitForRenderedContent(tab)
        let pageURL = tab.currentURL?.absoluteString ?? ""

        let script = #"""
        (function() {
            var out = [], seen = {};
            function add(kind, value, label) {
                var key = kind + '|' + value.toLowerCase();
                if (seen[key]) return;
                seen[key] = 1;
                out.push({ kind: kind, value: value, label: label || '' });
            }
            var anchors = document.querySelectorAll('a[href]');
            for (var i = 0; i < anchors.length; i++) {
                var href = anchors[i].href;
                if (!href || href.indexOf('javascript:') === 0 || href.indexOf('#') === 0) continue;
                var text = (anchors[i].innerText || anchors[i].textContent || '').trim().replace(/\s+/g, ' ').slice(0, 120);
                var kind = /[?&]v=/.test(href) && /youtube\.com\/watch|youtu\.be/.test(href) ? 'video' : 'link';
                add(kind, href, text);
            }
            var body = (document.body && (document.body.innerText || document.body.textContent) || '').slice(0, 200000);
            var emails = body.match(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g) || [];
            for (var k = 0; k < emails.length; k++) add('email', emails[k], 'Email seen on page');
            var mentions = body.match(/@[A-Za-z0-9_.-]{2,40}/g) || [];
            for (var j = 0; j < mentions.length; j++) {
                var tail = false;
                for (var e = 0; e < emails.length; e++) {
                    if (emails[e].indexOf(mentions[j]) > 0) { tail = true; break; }
                }
                if (!tail) add('handle', mentions[j], 'Handle seen on page');
            }
            return out.slice(0, 300);
        })()
        """#

        guard let data = try? await tab.evaluateJavaScript(script),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return errorJSON("Could not extract references from the page")
        }

        let parentID = args.parent_finding_id.flatMap(UUID.init(uuidString:))
        let alreadyRecorded = Set(store.profile(for: agentUUID).findings.map { referenceKey($0.value) })
        var seen = alreadyRecorded
        var references: [ProfileReference] = []
        var activity: [[String: Any]] = []
        var activitySeen = Set<String>()
        var externalSiteCount = 0

        // Links that are page chrome, not intelligence. Recording these was
        // the source of "https://www.youtube.com/" and Google login noise.
        let ignoredHosts: Set<String> = [
            "youtube.com", "m.youtube.com", "youtu.be", "google.com", "accounts.google.com",
            "support.google.com", "policies.google.com", "gstatic.com", "googleusercontent.com",
            "ytimg.com", "doubleclick.net", "googlesyndication.com", "googleadservices.com",
        ]
        let pageHost = URL(string: pageURL)?.host?.lowercased()

        for item in raw {
            let kind = item["kind"] as? String ?? ""
            let value = (item["value"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            let label = (item["label"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let key = referenceKey(value)

            // Videos are investigation leads, not identity findings. Return
            // them separately so the agent can open and map their pages.
            if kind == "video" {
                guard activity.count < 12, activitySeen.insert(key).inserted else { continue }
                activity.append([
                    "title": label.isEmpty ? value : label,
                    "url": value,
                    "platform": "youtube",
                ])
                continue
            }

            let reference: ProfileReference?
            if kind == "email" {
                reference = ProfileReference(
                    type: .email, value: value,
                    label: label.isEmpty ? "Email seen on profile" : label,
                    platform: nil, handle: nil, sourceURL: pageURL)
            } else if let detected = platformAndHandle(from: value) {
                reference = ProfileReference(
                    type: .account, value: value,
                    label: "\(detected.platform) — @\(detected.handle)",
                    platform: detected.platform, handle: detected.handle, sourceURL: value)
            } else if kind == "handle" {
                let handle = String(value.dropFirst())
                reference = ProfileReference(
                    type: .account, value: value,
                    label: label.isEmpty ? "Handle seen on page" : label,
                    platform: nil, handle: handle, sourceURL: pageURL)
            } else {
                // Keep only genuinely external, informative websites.
                guard let url = URL(string: value), let host = url.host?.lowercased() else { continue }
                let bareHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
                guard !ignoredHosts.contains(host), !ignoredHosts.contains(bareHost) else { continue }
                if let pageHost {
                    let barePageHost = pageHost.hasPrefix("www.") ? String(pageHost.dropFirst(4)) : pageHost
                    guard bareHost != barePageHost else { continue }
                }
                guard label.count >= 3 || url.pathComponents.filter({ $0 != "/" }).count > 1 else { continue }
                guard externalSiteCount < 8 else { continue }
                externalSiteCount += 1
                reference = ProfileReference(
                    type: .website, value: value,
                    label: label.isEmpty ? bareHost : label,
                    platform: nil, handle: nil, sourceURL: value)
            }
            guard let reference, seen.insert(key).inserted else { continue }
            references.append(reference)
        }

        var created: [[String: Any]] = []
        var newFindings: [OSINTProfileFinding] = []
        for reference in references {
            let finding = OSINTProfileFinding(
                entityType: reference.type,
                value: reference.value,
                label: reference.label,
                source: "profile reference map",
                sourceURL: reference.sourceURL,
                confidence: .medium,
                verificationStatus: .unverified,
                notes: "Linked from \(pageURL)",
                relatedFindingIDs: parentID.map { [$0] } ?? []
            )
            newFindings.append(finding)
            var entry: [String: Any] = [
                "type": reference.type.rawValue,
                "value": reference.value,
                "label": reference.label,
                "finding_id": finding.id.uuidString,
            ]
            if let platform = reference.platform { entry["platform"] = platform }
            if let handle = reference.handle { entry["handle"] = handle }
            created.append(entry)
        }
        store.addFindings(newFindings, for: agentUUID)

        return jsonString([
            "tab_id": tab.id.uuidString,
            "page_url": pageURL,
            "reference_count": created.count,
            "references": created,
            "activity_count": activity.count,
            "activity": activity,
            "note": "Ignore page chrome and boilerplate — only references and activity are "
                + "useful. For each handle call osint_handle_sweep once, then open linked "
                + "profiles with open_platform_profile and repeat the loop. Open activity "
                + "videos with browser_read to find further leads. Keep web_search alongside.",
        ])
    }

    /// Dedup key for references: same host/path with different scheme, `www`,
    /// trailing slash, query or fragment is the same lead.
    private static func referenceKey(_ value: String) -> String {
        var cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: cleaned), let host = url.host {
            let bareHost = host.lowercased().hasPrefix("www.")
                ? String(host.lowercased().dropFirst(4)) : host.lowercased()
            var path = url.path
            while path.hasSuffix("/") { path.removeLast() }
            cleaned = bareHost + path
        } else {
            cleaned = cleaned.lowercased()
            while cleaned.hasSuffix("/") { cleaned.removeLast() }
        }
        return cleaned
    }

    /// Recognise a linked platform profile URL and return the platform key plus
    /// the verbatim handle, ready for `open_platform_profile` or an OSINT tool.
    private static func platformAndHandle(from raw: String) -> (platform: String, handle: String)? {
        guard let url = URL(string: raw), let host = url.host?.lowercased() else { return nil }
        let cleanHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let parts = url.pathComponents.filter { $0 != "/" }
        guard let first = parts.first else { return nil }

        let platform: String
        let handle: String
        switch cleanHost {
        case "youtube.com", "m.youtube.com":
            guard first.hasPrefix("@") else { return nil }
            platform = "youtube"
            handle = String(first.dropFirst())
        case "x.com", "twitter.com": platform = "x"; handle = first
        case "instagram.com": platform = "instagram"; handle = first
        case "tiktok.com": platform = "tiktok"; handle = first.hasPrefix("@") ? String(first.dropFirst()) : first
        case "threads.net": platform = "threads"; handle = first.hasPrefix("@") ? String(first.dropFirst()) : first
        case "twitch.tv": platform = "twitch"; handle = first
        case "github.com": platform = "github"; handle = first
        case "facebook.com": platform = "facebook"; handle = first
        case "vk.com": platform = "vk"; handle = first
        case "vimeo.com": platform = "vimeo"; handle = first
        case "dailymotion.com": platform = "dailymotion"; handle = first
        case "t.me": platform = "telegram"; handle = first
        case "reddit.com":
            guard (first == "user" || first == "u"), parts.count > 1 else { return nil }
            platform = "reddit"
            handle = parts[1]
        case "linkedin.com":
            guard (first == "in" || first == "company"), parts.count > 1 else { return nil }
            platform = first == "in" ? "linkedin" : "linkedin_company"
            handle = parts[1]
        default:
            return nil
        }
        guard !handle.isEmpty else { return nil }
        return (platform, handle.removingPercentEncoding ?? handle)
    }

    /// One call to the domain-reconnaissance engine family. Each tool records
    /// its own findings; the store now suppresses exact value+source duplicates.
    private static func osintDomainSweep(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: SweepTargetArgs.self),
              let domain = args.domain?.trimmingCharacters(in: .whitespacesAndNewlines),
              !domain.isEmpty else {
            return errorJSON("'domain' is required")
        }
        guard let agentID = args.agent_id, UUID(uuidString: agentID) != nil else {
            return errorJSON("agent_id unavailable")
        }
        let cleanDomain = domain.lowercased()
            .replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "http://", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        async let subfinder = executeSweepTool("subfinder_lookup", [
            "domain": cleanDomain, "agent_id": agentID, "timeout": 30])
        async let harvester = executeSweepTool("theharvester_lookup", [
            "domain": cleanDomain, "agent_id": agentID, "timeout": 30])
        async let dnsrecon = executeSweepTool("dnsrecon_lookup", [
            "domain": cleanDomain, "agent_id": agentID, "timeout": 30])
        async let sublist3r = executeSweepTool("sublist3r_lookup", [
            "domain": cleanDomain, "agent_id": agentID, "timeout": 30])
        let responses = await [subfinder, harvester, dnsrecon, sublist3r]
        return sweepSummary(
            target: cleanDomain,
            engines: ["subfinder", "theharvester", "dnsrecon", "sublist3r"],
            responses: responses)
    }

    /// One call to the email-account engine family. Restricted by the persona
    /// to addresses connected to the lobbying investigation.
    private static func osintEmailSweep(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: SweepTargetArgs.self),
              let email = args.email?.trimmingCharacters(in: .whitespacesAndNewlines),
              !email.isEmpty else {
            return errorJSON("'email' is required")
        }
        guard let agentID = args.agent_id, UUID(uuidString: agentID) != nil else {
            return errorJSON("agent_id unavailable")
        }
        async let holehe = executeSweepTool("holehe_lookup", [
            "email": email, "agent_id": agentID, "timeout": 30])
        async let ghunt = executeSweepTool("ghunt_email", [
            "email": email, "agent_id": agentID, "timeout": 30])
        async let prot1nt = executeSweepTool("prot1ntelligence_lookup", [
            "email": email, "agent_id": agentID, "timeout": 30])
        let responses = await [holehe, ghunt, prot1nt]
        return sweepSummary(
            target: email,
            engines: ["holehe", "ghunt", "prot1ntelligence"],
            responses: responses)
    }

    private static func executeSweepTool(
        _ name: String, _ arguments: [String: any Sendable]
    ) async -> String {
        await MaestroTools.execute(
            ToolCall(function: .init(name: name, arguments: arguments)))
    }

    private static func sweepSummary(
        target: String, engines: [String], responses: [String]
    ) -> String {
        var statuses: [[String: Any]] = []
        var findings: [[String: Any]] = []
        for (engine, response) in zip(engines, responses) {
            let payload = decodeJSONObject(response)
            let rawFindings = payload["findings"] as? [[String: Any]] ?? []
            statuses.append([
                "source": engine,
                "success": payload["success"] as? Bool ?? false,
                "timed_out": payload["timed_out"] as? Bool ?? false,
                "count": rawFindings.count,
            ])
            findings.append(contentsOf: rawFindings)
        }
        return jsonString([
            "target": target,
            "sources": statuses,
            "profile_count": findings.count,
            "findings": findings,
            "note": "Each engine recorded its own findings; exact value+source duplicates "
                + "are suppressed by the profile store. timed_out means partial coverage, "
                + "NOT that nothing was found.",
        ])
    }

    // MARK: - Helpers

    static func findingDict(_ finding: OSINTProfileFinding) -> [String: Any] {
        var dict: [String: Any] = [
            "id": finding.id.uuidString,
            "entity_type": finding.entityType.rawValue,
            "value": finding.value,
            "source": finding.source,
            "confidence": finding.confidence.rawValue,
            "verification_status": finding.verificationStatus.rawValue,
            "timestamp": ISO8601DateFormatter().string(from: finding.timestamp),
        ]
        if let label = finding.label { dict["label"] = label }
        if let sourceURL = finding.sourceURL { dict["source_url"] = sourceURL }
        if let notes = finding.notes { dict["notes"] = notes }
        return dict
    }
}
