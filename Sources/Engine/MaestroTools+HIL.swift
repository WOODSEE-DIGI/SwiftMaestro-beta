import Foundation
import MLXLMCommon
import SwiftMaestroKit

// MARK: - Human-in-the-Loop Crawler Tools
//
// Pages that block automated fetches are handed to the user in the visible
// SwiftBrowser tab. The tool suspends until the user presses "Solved — resume",
// then continues with the session the human just established. No automated
// CAPTCHA solving is attempted.

extension MaestroTools {

    static func registerHILTools() async {
        await ToolRegistry.shared.register([
            ToolDefinition(name: "hil_fetch", spec: hilSpecs[0],
                           category: ToolCategory.web.rawValue,
                           handler: { call in await hilFetch(call) }),
            ToolDefinition(name: "lobbyist_hil_scan", spec: hilSpecs[1],
                           category: ToolCategory.osint.rawValue,
                           handler: { call in await lobbyistHILScan(call) }),
            ToolDefinition(name: "state_votes_hil", spec: hilSpecs[2],
                           category: ToolCategory.osint.rawValue,
                           handler: { call in await stateVotesHIL(call) }),
        ])
    }

    private static var hilSpecs: [ToolSpec] {
        [
            rawSpec("hil_fetch",
                "Fetch a public page with a human fallback. If a bot challenge "
                + "or 403/429 is detected, the page opens in a visible SwiftBrowser "
                + "tab and the tool suspends until the user solves it and presses "
                + "'Solved — resume'. Never tries to solve a CAPTCHA automatically. "
                + "format 'pdf' downloads the PDF and returns extracted text.",
                properties: [
                    "url": ["type": "string", "description": "Public URL to fetch."],
                    "format": ["type": "string", "description": "'html' (default), 'text' or 'pdf'."],
                ], required: ["url"]),
            rawSpec("lobbyist_hil_scan",
                "Read an HTML-only lobbyist register (NSW, VIC or WA) with a "
                + "human fallback for bot challenges and return structured "
                + "entries. Optionally imports them into a MaestroDB table.",
                properties: [
                    "state": ["type": "string", "description": "'nsw', 'vic', 'wa' or 'all' (default)."],
                    "pages": ["type": "integer", "description": "VIC pages to scan (15 rows each, default 1)."],
                    "import": ["type": "boolean", "description": "Also write rows into MaestroDB (default false)."],
                    "base": ["type": "string", "description": "MaestroDB base (default 'Political Watch')."],
                    "table": ["type": "string", "description": "MaestroDB table (default 'Organisations')."],
                ], required: []),
            rawSpec("state_votes_hil",
                "Read a state Votes & Proceedings PDF (NSW or VIC) with a human "
                + "fallback, extract divisions (ayes/noes/member lists) from the "
                + "PDF text, and optionally write them into a MaestroDB Votes table.",
                properties: [
                    "state": ["type": "string", "description": "'nsw' (default) or 'vic'."],
                    "pdf_url": ["type": "string", "description": "Optional explicit PDF URL; otherwise a recent verified document is used."],
                    "import": ["type": "boolean", "description": "Also write divisions into MaestroDB (default false)."],
                    "base": ["type": "string", "description": "MaestroDB base (default 'Political Watch')."],
                    "table": ["type": "string", "description": "MaestroDB table (default 'Votes')."],
                ], required: []),
        ]
    }

    // MARK: - Args

    private struct HILFetchArgs: Decodable {
        let url: String?
        let format: String?
    }

    private struct LobbyistHILArgs: Decodable {
        let state: String?
        let pages: LenientInt?
        let importRows: LenientBool?
        let base: String?
        let table: String?

        enum CodingKeys: String, CodingKey {
            case state, pages, base, table
            case importRows = "import"
        }
    }

    private struct StateVotesArgs: Decodable {
        let state: String?
        let pdf_url: String?
        let importRows: LenientBool?
        let base: String?
        let table: String?

        enum CodingKeys: String, CodingKey {
            case state, pdf_url, base, table
            case importRows = "import"
        }
    }

    // MARK: - hil_fetch

    private static func hilFetch(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: HILFetchArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        let url = args.url?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !url.isEmpty else { return errorJSON("provide a 'url'") }
        let format = args.format?.lowercased() ?? "html"
        let result = await HILCrawlService.shared.fetch(url, wantPDF: format == "pdf")

        var output: [String: Any] = [
            "success": result.error == nil,
            "url": result.url,
            "http_status": result.status ?? NSNull(),
            "outcome": result.outcome,
            "human_intervention": result.humanIntervention,
            "detected_signals": result.signals,
        ]
        if let error = result.error { output["error"] = error }
        switch format {
        case "pdf":
            output["pdf_path"] = result.pdfPath ?? NSNull()
            output["text"] = result.pdfText ?? NSNull()
        case "text":
            output["text"] = result.html.map { plainText($0) } ?? NSNull()
        default:
            output["html"] = result.html ?? NSNull()
        }
        return jsonString(output)
    }

    private static func plainText(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<script[\\s\\S]*?</script>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "<style[\\s\\S]*?</style>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "<[^>]+>", with: " ")
        return text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Lobbyist scan

    private static func lobbyistHILScan(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: LobbyistHILArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        let state = (args.state ?? "all").lowercased()
        var entries: [LobbyistEntry] = []
        var notes: [String] = []

        if state == "nsw" || state == "all" {
            let result = await HILCrawlService.shared.fetch(
                "https://lobbyists.elections.nsw.gov.au/whoisontheregister")
            if let html = result.html {
                entries += HILParsers.nswLobbyists(html)
            } else {
                notes.append("NSW fetch failed: \(result.error ?? result.outcome)")
            }
        }
        if state == "vic" || state == "all" {
            let pageCount = min(max(args.pages?.value ?? 1, 1), 17)
            for page in 0..<pageCount {
                let result = await HILCrawlService.shared.fetch(
                    "https://www.lobbyists.vic.gov.au/lobbyists-and-government-affairs-directors-register?page=\(page)")
                if let html = result.html {
                    entries += HILParsers.vicLobbyists(html)
                } else {
                    notes.append("VIC page \(page) failed: \(result.error ?? result.outcome)")
                    break
                }
            }
        }
        if state == "wa" || state == "all" {
            let result = await HILCrawlService.shared.fetch("https://www.lobbyists.wa.gov.au/")
            if let html = result.html {
                entries += HILParsers.waLobbyists(html)
            } else {
                notes.append("WA fetch failed: \(result.error ?? result.outcome)")
            }
        }

        var output: [String: Any] = [
            "success": !entries.isEmpty,
            "state": state,
            "count": entries.count,
            "entries": entries.map { entry in
                [
                    "source": entry.source, "name": entry.name, "role": entry.role,
                    "organisation": entry.organisation, "abn": entry.abn,
                    "registered": entry.registered, "status": entry.status,
                    "url": entry.url ?? NSNull(),
                ] as [String: Any]
            },
        ]
        if !notes.isEmpty { output["notes"] = notes }
        if args.importRows?.value == true, !entries.isEmpty {
            do {
                output["import"] = try importHILLobbyists(
                    entries,
                    baseName: args.base ?? "Political Watch",
                    tableName: args.table ?? "Organisations")
            } catch {
                output["import_error"] = error.localizedDescription
            }
        }
        return jsonString(output)
    }

    // MARK: - State votes

    private static func stateVotesHIL(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: StateVotesArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        let state = (args.state ?? "nsw").lowercased()
        let pdfURL = args.pdf_url?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? args.pdf_url! : defaultPDFURL(for: state)
        guard let pdfURL else {
            return errorJSON("unsupported state '\(state)' — provide a pdf_url for other states")
        }

        let result = await HILCrawlService.shared.fetch(pdfURL, wantPDF: true)
        guard let text = result.pdfText else {
            return jsonString([
                "success": false, "state": state, "pdf_url": pdfURL,
                "error": result.error ?? "PDF text extraction failed",
                "human_intervention": result.humanIntervention,
            ])
        }
        let divisions = state == "vic"
            ? HILParsers.vicDivisions(text, sourceURL: pdfURL)
            : HILParsers.nswDivisions(text, sourceURL: pdfURL)

        var output: [String: Any] = [
            "success": true,
            "state": state,
            "pdf_url": pdfURL,
            "pdf_path": result.pdfPath ?? NSNull(),
            "pages_of_text": text.count,
            "human_intervention": result.humanIntervention,
            "count": divisions.count,
            "divisions": divisions.map { division in
                [
                    "source": division.source, "title": division.title,
                    "date": division.date, "ayes": division.ayes, "noes": division.noes,
                    "outcome": division.outcome,
                    "aye_members": division.ayeNames, "no_members": division.noNames,
                    "source_url": division.sourceURL,
                ] as [String: Any]
            },
        ]
        if args.importRows?.value == true, !divisions.isEmpty {
            do {
                output["import"] = try importHILDivisions(
                    divisions,
                    baseName: args.base ?? "Political Watch",
                    tableName: args.table ?? "Votes")
            } catch {
                output["import_error"] = error.localizedDescription
            }
        }
        return jsonString(output)
    }

    /// Recent verified documents. Both can be overridden with `pdf_url` —
    /// these are deliberately explicit so the source stays checkable.
    private static func defaultPDFURL(for state: String) -> String? {
        switch state {
        case "nsw":
            return "https://files.parliament.nsw.gov.au/fileapi/ParlFiles/GetArtifact"
                + "?serverRelativeUrl=%2Fhp%2Fhousepaper%2F31577%2F191-VAP-Proof.pdf"
        case "vic":
            return "https://www.parliament.vic.gov.au/4a9317/globalassets/"
                + "house-paper-documents/house-paper-7217/m180m181m182m183.pdf"
        default:
            return nil
        }
    }

    // MARK: - MaestroDB import

    private static func ensureHILTable(
        baseName: String, tableName: String
    ) throws -> DBTable {
        let database = MaestroDBDatabase.shared
        let base: MaestroBase
        if let existing = (try database.bases()).first(where: {
            $0.name.caseInsensitiveCompare(baseName) == .orderedSame
        }) {
            base = existing
        } else {
            base = try database.createBase(name: baseName, icon: "building.columns")
        }
        if let existing = (try database.tables(baseID: base.id)).first(where: {
            $0.name.caseInsensitiveCompare(tableName) == .orderedSame
        }) {
            return existing
        }
        return try database.createTable(baseID: base.id, name: tableName)
    }

    private static func fieldIDs(
        _ names: [String], in tableID: String, types: [DBFieldType]
    ) throws -> [String: String] {
        let database = MaestroDBDatabase.shared
        var result: [String: String] = [:]
        for field in try database.fields(tableID: tableID) {
            if result[field.name.lowercased()] == nil {
                result[field.name.lowercased()] = field.id
            }
        }
        for (index, name) in names.enumerated() where result[name.lowercased()] == nil {
            let field = try database.addField(
                tableID: tableID, name: name, type: types[index])
            result[name.lowercased()] = field.id
        }
        return result
    }

    private static func importHILLobbyists(
        _ entries: [LobbyistEntry], baseName: String, tableName: String
    ) throws -> [String: Any] {
        let database = MaestroDBDatabase.shared
        let table = try ensureHILTable(baseName: baseName, tableName: tableName)
        let names = ["Name", "Role", "Organisation", "ABN", "Registered", "Status", "Source"]
        let fields = try fieldIDs(names, in: table.id, types: Array(repeating: .text, count: names.count))
        var added = 0
        for entry in entries {
            var values: [String: String] = [:]
            values[fields["name"] ?? ""] = entry.name
            values[fields["role"] ?? ""] = entry.role
            values[fields["organisation"] ?? ""] = entry.organisation
            values[fields["abn"] ?? ""] = entry.abn
            values[fields["registered"] ?? ""] = entry.registered
            values[fields["status"] ?? ""] = entry.status
            values[fields["source"] ?? ""] = entry.source
            _ = try database.addRow(tableID: table.id, values: values)
            added += 1
        }
        return ["table": table.name, "rows_imported": added]
    }

    private static func importHILDivisions(
        _ divisions: [HILDivision], baseName: String, tableName: String
    ) throws -> [String: Any] {
        let database = MaestroDBDatabase.shared
        let table = try ensureHILTable(baseName: baseName, tableName: tableName)
        let names = ["Bill", "Date", "Position", "Chamber", "Source", "Notes"]
        let types: [DBFieldType] = [.text, .date, .select, .select, .url, .longText]
        let fields = try fieldIDs(names, in: table.id, types: types)
        var added = 0
        for division in divisions {
            var values: [String: String] = [:]
            values[fields["bill"] ?? ""] = division.title
            if let date = MaestroDBCoercion.canonical(division.date, for: .date) {
                values[fields["date"] ?? ""] = date
            }
            values[fields["position"] ?? ""] = division.outcome
            values[fields["chamber"] ?? ""] = division.source
            values[fields["source"] ?? ""] = division.sourceURL
            values[fields["notes"] ?? ""] =
                "Ayes \(division.ayes): \(division.ayeNames.joined(separator: ", "))\n"
                + "Noes \(division.noes): \(division.noNames.joined(separator: ", "))"
            _ = try database.addRow(tableID: table.id, values: values)
            added += 1
        }
        return ["table": table.name, "rows_imported": added]
    }
}
