import Foundation

// MARK: - HIL Parsers
//
// HTML/PDF-text parsers for the three leftover HTML-only lobbyist registers
// and for NSW/VIC Votes & Proceedings PDF text. These are intentionally
// narrow: they only understand the structures verified 2026-11-25.

struct HILDivision: Sendable {
    let source: String
    let title: String
    let date: String
    let ayes: Int
    let noes: Int
    let outcome: String
    let ayeNames: [String]
    let noNames: [String]
    let sourceURL: String
}

enum HILParsers {

    // MARK: - Shared helpers

    private static func stripped(_ raw: String) -> String {
        var text = raw
        text = text.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "&nbsp;", with: " ")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func unescapeHTML(_ raw: String) -> String {
        raw.replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    private static func matches(
        _ pattern: String, in text: String, options: NSRegularExpression.Options = []
    ) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return [] }
        let nsRange = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: nsRange).map { match in
            (0..<match.numberOfRanges).compactMap { index in
                guard let range = Range(match.range(at: index), in: text) else { return nil }
                return String(text[range])
            }
        }
    }

    // MARK: - NSW lobbyists

    /// Four server-rendered tables. Clients live in an AJAX modal and are not
    /// included here — the register row itself is the reliable public record.
    static func nswLobbyists(_ html: String) -> [LobbyistEntry] {
        var entries: [LobbyistEntry] = []
        for match in matches(
            "<table[^>]*id=\"tableSort[2-5]\"[^>]*>([\\s\\S]*?)</table>", in: html
        ) {
            guard let table = match.safe(1) else { continue }
            for row in matches("<tr>([\\s\\S]*?)</tr>", in: table) {
                guard let body = row.safe(1), body.contains("<td") else { continue }
                let cells = matches("<td[^>]*>([\\s\\S]*?)</td>", in: body).compactMap { $0.safe(1) }
                guard cells.count >= 5 else { continue }
                let name = stripped(cells[0])
                guard !name.isEmpty else { continue }
                let abn = matches("SearchText=(\\d+)", in: cells[1]).first?.safe(1)
                    ?? stripped(cells[1])
                let trading = stripped(cells[2])
                let watchlist = cells[3].contains("alt=\"Checked\"") ? "Watchlist" : ""
                let status = stripped(cells[4])
                let lobbyists = cells.count > 5
                    ? stripped(cells[5]).components(separatedBy: "\n")
                        .map { $0.trimmingCharacters(in: .whitespaces) }
                        .filter { !$0.isEmpty }.joined(separator: ", ")
                    : ""
                entries.append(LobbyistEntry(
                    source: "nsw", name: name, role: lobbyists,
                    organisation: trading, abn: abn,
                    registered: "", status: [status, watchlist].filter { !$0.isEmpty }.joined(separator: " · "),
                    url: "https://lobbyists.elections.nsw.gov.au/whoisontheregister"))
            }
        }
        return entries
    }

    // MARK: - VIC lobbyists

    /// Vue SSR stores rows as HTML-escaped JSON in `:items` on rpl-data-table.
    static func vicLobbyists(_ html: String) -> [LobbyistEntry] {
        var entries: [LobbyistEntry] = []
        for attribute in matches(":items=\"([^\"]*)\"", in: html) {
            guard let raw = attribute.safe(1), raw.contains("employee_name") else { continue }
            guard let data = unescapeHTML(raw).data(using: .utf8),
                  let items = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]]
            else { continue }
            for item in items {
                let name = stripped(item["name"] as? String ?? "")
                guard !name.isEmpty else { continue }
                entries.append(LobbyistEntry(
                    source: "vic",
                    name: name,
                    role: item["record_type"] as? String ?? "",
                    organisation: name,
                    abn: "",
                    registered: stripped(item["last_updated"] as? String ?? ""),
                    status: "",
                    url: "https://www.lobbyists.vic.gov.au/lobbyists-and-government-affairs-directors-register"))
            }
        }
        return entries
    }

    // MARK: - WA lobbyists

    /// Inline `gridData.push({ name: `...`, abn: `...`, ... });` blocks.
    static func waLobbyists(_ html: String) -> [LobbyistEntry] {
        var entries: [LobbyistEntry] = []
        for block in matches("gridData\\.push\\(\\{([\\s\\S]*?)\\}\\);", in: html) {
            guard let body = block.safe(1) else { continue }
            var fields: [String: String] = [:]
            for pair in matches("(\\w+):\\s*(?:`([^`]*)`|'([^']*)')", in: body) {
                let key = pair.safe(1) ?? ""
                let value = pair.safe(2) ?? pair.safe(3) ?? ""
                fields[key] = value
            }
            let name = fields["name"] ?? ""
            guard !name.isEmpty else { continue }
            entries.append(LobbyistEntry(
                source: "wa", name: name, role: "",
                organisation: name, abn: fields["abn"] ?? "",
                registered: fields["lastUpdated"] ?? "", status: "",
                url: "https://www.lobbyists.wa.gov.au/searchdetails/?id=\(fields["companyId"] ?? "")"))
        }
        return entries
    }

    // MARK: - NSW Votes & Proceedings

    static func nswDivisions(_ text: String, sourceURL: String) -> [HILDivision] {
        let lines = text.components(separatedBy: .newlines).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        let number = matches("VOTES AND PROCEEDINGS\\s+No\\.?\\s*(\\d+)", in: text).first?.safe(1) ?? ""
        let date = lines.first(where: { $0.contains("NOVEMBER") || $0.contains("MARCH")
            || $0.contains("JUNE") || $0.contains("AUGUST") || $0.contains("DECEMBER") }) ?? ""

        var result: [HILDivision] = []
        var ayes = 0, noes = 0, outcome = ""
        var section = ""
        var ayeNames: [String] = []
        var noNames: [String] = []

        func flush() {
            guard ayes > 0 || noes > 0 else { return }
            result.append(HILDivision(
                source: "nsw",
                title: number.isEmpty ? "Division" : "V&P No. \(number) — division",
                date: date, ayes: ayes, noes: noes,
                outcome: outcome.isEmpty ? "Recorded" : outcome,
                ayeNames: ayeNames, noNames: noNames, sourceURL: sourceURL))
            ayes = 0; noes = 0; outcome = ""; section = ""
            ayeNames = []; noNames = []
        }

        for line in lines {
            if let value = matches("Ayes\\s*\\.+\\s*(\\d+)", in: line).first?.safe(1),
               let count = Int(value) { ayes = count }
            if let value = matches("Noes\\s*\\.+\\s*(\\d+)", in: line).first?.safe(1),
               let count = Int(value) { noes = count }
            if line.uppercased() == "AYES" { section = "ayes"; continue }
            if line.uppercased() == "NOES" { section = "noes"; continue }
            if line.uppercased() == "PAIRS" { section = "pairs"; continue }
            if line.lowercased().hasPrefix("question ") {
                if line.lowercased().contains("negatived") || line.lowercased().contains("agreed to") {
                    outcome = line.lowercased().contains("negatived") ? "Negatived" : "Agreed to"
                    flush()
                }
                continue
            }
            if line.isEmpty || line.lowercased().hasPrefix("majority") { continue }
            let names = line.split(whereSeparator: { $0.isWhitespace })
                .map { String($0).replacingOccurrences(of: "(teller)", with: "") }
                .filter { $0.count > 1 }
            switch section {
            case "ayes": ayeNames.append(contentsOf: names)
            case "noes": noNames.append(contentsOf: names)
            default: break
            }
        }
        flush()
        return result
    }

    // MARK: - VIC Votes & Proceedings

    static func vicDivisions(_ text: String, sourceURL: String) -> [HILDivision] {
        let lines = text.components(separatedBy: .newlines)
        var result: [HILDivision] = []
        var pendingAyes = 0, pendingNoes = 0, section = ""
        var ayeNames: [String] = [], noNames: [String] = []

        func flush(outcome: String) {
            guard pendingAyes > 0 || pendingNoes > 0 else { return }
            result.append(HILDivision(
                source: "vic", title: "Council division", date: "",
                ayes: pendingAyes, noes: pendingNoes, outcome: outcome,
                ayeNames: ayeNames, noNames: noNames, sourceURL: sourceURL))
            pendingAyes = 0; pendingNoes = 0; section = ""
            ayeNames = []; noNames = []
        }

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if let value = matches("AYES,?\\s*(\\d+)", in: line).first?.safe(1),
               let count = Int(value) {
                if pendingNoes > 0 { flush(outcome: "Recorded") }
                pendingAyes = count
                section = "ayes"
                continue
            }
            if let value = matches("NOES,?\\s*(\\d+)", in: line).first?.safe(1),
               let count = Int(value) {
                pendingNoes = count
                section = "noes"
                continue
            }
            let lowered = line.lowercased()
            if lowered.hasPrefix("question") && lowered.contains("agreed to") {
                flush(outcome: "Agreed to")
                continue
            }
            if lowered.hasPrefix("question") && lowered.contains("negatived") {
                flush(outcome: "Negatived")
                continue
            }
            if line.contains("(Recorded by Clerks") { continue }
            if section == "ayes" || section == "noes" {
                let names = line.components(separatedBy: ";")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty && !$0.lowercased().hasPrefix("question") }
                if section == "ayes" { ayeNames.append(contentsOf: names) }
                else { noNames.append(contentsOf: names) }
            }
        }
        flush(outcome: "Recorded")
        return result
    }
}

private extension Array where Element == String {
    func safe(_ index: Int) -> String? {
        guard index < count else { return nil }
        return self[index]
    }
}
