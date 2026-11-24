import Foundation

// MARK: - MaestroDB Starter Templates
//
// Opt-in, idempotent bases that show off what a dynamic-schema database can do
// and give advocacy groups a real starting point to edit, rename and extend.
// All rows are SYNTHETIC — fictional people, organisations, bills and donors,
// with example.org/example.com links. Safe for screenshots and public repos.

enum MaestroDBStarterTemplates {

    static let politicalWatchName = "Political Watch"

    /// Creates the base once. Re-running returns the existing base untouched so
    /// a user's edits are never overwritten by a template refresh.
    @discardableResult
    static func installPoliticalWatch(
        _ database: MaestroDBDatabase
    ) throws -> MaestroBase {
        if let existing = try database.bases().first(where: {
            $0.name.caseInsensitiveCompare(politicalWatchName) == .orderedSame
        }) {
            return existing
        }

        let base = try database.createBase(name: politicalWatchName, icon: "building.columns")

        // MARK: Tables

        let people = try database.createTable(baseID: base.id, name: "People")
        let organisations = try database.createTable(baseID: base.id, name: "Organisations")
        let positions = try database.createTable(baseID: base.id, name: "Positions")
        let votes = try database.createTable(baseID: base.id, name: "Votes")
        let electorates = try database.createTable(baseID: base.id, name: "Electorates")
        let donors = try database.createTable(baseID: base.id, name: "Financial Backers")
        let sources = try database.createTable(baseID: base.id, name: "Sources")

        // MARK: Fields

        let peopleFields = try makeFields([
            FieldDef("Full Name", .text),
            FieldDef("Party", .select, options: ["Demo Party A", "Demo Party B", "Independent"]),
            FieldDef("Role", .select, options: ["Politician", "Staffer", "Lobbyist", "Donor", "Candidate", "Journalist"]),
            FieldDef("Chamber", .select, options: ["Local", "State", "Federal"]),
            FieldDef("Electorate", .text),
            FieldDef("Status", .select, options: ["Current", "Former", "Announced"]),
            FieldDef("Website", .url),
            FieldDef("X", .url),
            FieldDef("Facebook", .url),
            FieldDef("Instagram", .url),
            FieldDef("LinkedIn", .url),
            FieldDef("Email", .email),
            FieldDef("Phone", .phone),
            FieldDef("Reports To", .relation, config: ["table": people.id]),
            FieldDef("Bio", .longText),
            FieldDef("Source", .url),
            FieldDef("Verified", .checkbox),
        ], tableID: people.id, database: database)

        let orgFields = try makeFields([
            FieldDef("Name", .text),
            FieldDef("Type", .select, options: ["Party", "Agency", "Lobby Firm", "PAC", "Union", "Media", "Council"]),
            FieldDef("Website", .url),
            FieldDef("Parent", .relation, config: ["table": organisations.id]),
            FieldDef("Notes", .longText),
        ], tableID: organisations.id, database: database)

        let positionFields = try makeFields([
            FieldDef("Title", .text),
            FieldDef("Person", .relation, config: ["table": people.id]),
            FieldDef("Organisation", .relation, config: ["table": organisations.id]),
            FieldDef("Start", .date),
            FieldDef("End", .date),
            FieldDef("Status", .select, options: ["Past", "Current", "Announced"]),
            FieldDef("Electorate", .text),
            FieldDef("Chamber", .select, options: ["Local", "State", "Federal"]),
            FieldDef("Source", .url),
            FieldDef("Notes", .longText),
        ], tableID: positions.id, database: database)

        let voteFields = try makeFields([
            FieldDef("Bill", .text),
            FieldDef("Person", .relation, config: ["table": people.id]),
            FieldDef("Date", .date),
            FieldDef("Position", .select, options: ["For", "Against", "Abstained", "Absent"]),
            FieldDef("Chamber", .select, options: ["Local", "State", "Federal"]),
            FieldDef("Bill URL", .url),
            FieldDef("Source", .url),
            FieldDef("Notes", .longText),
        ], tableID: votes.id, database: database)

        let electorateFields = try makeFields([
            FieldDef("Name", .text),
            FieldDef("Level", .select, options: ["Local", "State", "Federal"]),
            FieldDef("Representative", .relation, config: ["table": people.id]),
            FieldDef("Region", .text),
            FieldDef("Population", .number),
            FieldDef("Website", .url),
            FieldDef("Notes", .longText),
        ], tableID: electorates.id, database: database)

        let donorFields = try makeFields([
            FieldDef("Name", .text),
            FieldDef("Type", .select, options: ["Individual", "PAC", "Company", "Union"]),
            FieldDef("Recipient", .relation, config: ["table": people.id]),
            FieldDef("Organisation", .relation, config: ["table": organisations.id]),
            FieldDef("Amount", .number),
            FieldDef("Year", .number),
            FieldDef("Source", .url),
            FieldDef("Notes", .longText),
        ], tableID: donors.id, database: database)

        let sourceFields = try makeFields([
            FieldDef("Title", .text),
            FieldDef("URL", .url),
            FieldDef("Type", .select, options: ["Official", "News", "FOI", "Register", "Other"]),
            FieldDef("Published", .date),
            FieldDef("Notes", .longText),
        ], tableID: sources.id, database: database)

        // MARK: Organisations

        let demoPartyA = try add(organisations.id, orgFields, [
            "Name": "Demo Party A", "Type": "Party",
            "Website": "https://example.org/demo-party-a",
        ], database: database)
        let demoPartyB = try add(organisations.id, orgFields, [
            "Name": "Demo Party B", "Type": "Party",
            "Website": "https://example.org/demo-party-b",
        ], database: database)
        let federalParliament = try add(organisations.id, orgFields, [
            "Name": "Federal Parliament", "Type": "Agency",
            "Website": "https://example.org/federal-parliament",
        ], database: database)
        let stateParliament = try add(organisations.id, orgFields, [
            "Name": "State Parliament", "Type": "Agency",
            "Website": "https://example.org/state-parliament",
            "Parent": federalParliament.id,
        ], database: database)
        let council = try add(organisations.id, orgFields, [
            "Name": "Harbour City Council", "Type": "Council",
            "Website": "https://example.org/harbour-council",
        ], database: database)
        let lobbyFirm = try add(organisations.id, orgFields, [
            "Name": "Demo Strategy Group", "Type": "Lobby Firm",
            "Website": "https://example.org/demo-strategy",
            "Notes": "Fictional lobbying firm used to demonstrate client registers.",
        ], database: database)
        let pac = try add(organisations.id, orgFields, [
            "Name": "Demo Futures Fund", "Type": "PAC",
            "Website": "https://example.org/demo-futures",
        ], database: database)

        // MARK: People (Samira first so Alex's "Reports To" can point at her)

        let samira = try add(people.id, peopleFields, [
            "Full Name": "Samira Haddad",
            "Party": "Demo Party A", "Role": "Politician", "Chamber": "Federal",
            "Electorate": "Western Metro", "Status": "Current",
            "Website": "https://example.org/samira-haddad",
            "X": "https://x.com/example_samira",
            "Email": "samira.haddad@example.org",
            "Bio": "Fictional federal member used to demonstrate the profile view.",
            "Source": "https://example.org/register/members",
            "Verified": DBRow.store(true),
        ], database: database)

        let alex = try add(people.id, peopleFields, [
            "Full Name": "Alex Rivera",
            "Party": "Demo Party A", "Role": "Politician", "Chamber": "State",
            "Electorate": "Harbour North", "Status": "Current",
            "Website": "https://example.org/alex-rivera",
            "X": "https://x.com/example_alex",
            "Facebook": "https://example.org/alex-rivera/fb",
            "Email": "alex.rivera@example.org",
            "Phone": "+61 2 9000 1001",
            "Reports To": samira.id,
            "Bio": "Fictional state member. Three positions, five votes and two electorate links are seeded so Past / Current / Announced all render.",
            "Source": "https://example.org/register/members",
            "Verified": DBRow.store(true),
        ], database: database)

        let jordan = try add(people.id, peopleFields, [
            "Full Name": "Jordan Lee",
            "Party": "Demo Party A", "Role": "Staffer", "Chamber": "State",
            "Electorate": "Harbour North", "Status": "Current",
            "Email": "jordan.lee@example.org",
            "Reports To": alex.id,
            "Bio": "Fictional chief of staff — demonstrates that reporting lines are ordinary self-relations.",
        ], database: database)

        let priya = try add(people.id, peopleFields, [
            "Full Name": "Priya Nair",
            "Party": "Independent", "Role": "Lobbyist", "Chamber": "State",
            "Electorate": "Statewide", "Status": "Current",
            "Website": "https://example.org/priya-nair",
            "LinkedIn": "https://example.org/priya-nair/linkedin",
            "Email": "priya.nair@example.org",
            "Bio": "Fictional lobbyist linked to a client register in Sources.",
        ], database: database)

        let casey = try add(people.id, peopleFields, [
            "Full Name": "Casey Morgan",
            "Party": "Demo Party B", "Role": "Politician", "Chamber": "Local",
            "Electorate": "Riverside Ward", "Status": "Former",
            "Email": "casey.morgan@example.org",
            "Bio": "Fictional former councillor with a completed term.",
        ], database: database)

        let devon = try add(people.id, peopleFields, [
            "Full Name": "Devon Price",
            "Party": "Independent", "Role": "Donor", "Chamber": "State",
            "Electorate": "Statewide", "Status": "Current",
            "Email": "devon.price@example.org",
            "Bio": "Fictional individual donor.",
        ], database: database)

        // MARK: Positions (past / current / announced)

        func position(
            _ title: String, _ person: DBRow, _ org: DBRow,
            _ start: Int, _ end: Int?, _ status: String,
            _ electorate: String, _ chamber: String
        ) throws {
            var values: [String: String] = [
                "Title": title, "Person": person.id, "Organisation": org.id,
                "Start": days(start), "Status": status,
                "Electorate": electorate, "Chamber": chamber,
                "Source": "https://example.org/register/members",
            ]
            if let end { values["End"] = days(end) }
            _ = try add(positions.id, positionFields, values, database: database)
        }

        try position("Member for Harbour North", alex, stateParliament, -900, nil, "Current", "Harbour North", "State")
        try position("Councillor, Riverside Ward", alex, council, -1800, -1000, "Past", "Riverside Ward", "Local")
        try position("Shadow Minister for Transport", alex, stateParliament, 45, nil, "Announced", "Harbour North", "State")
        try position("Federal Member for Western Metro", samira, federalParliament, -1500, nil, "Current", "Western Metro", "Federal")
        try position("Chief of Staff", jordan, stateParliament, -400, nil, "Current", "Harbour North", "State")
        try position("Senior Adviser", priya, lobbyFirm, -700, -120, "Past", "Statewide", "State")
        try position("Councillor", casey, council, -2200, -1100, "Past", "Riverside Ward", "Local")

        // MARK: Voting history

        func vote(
            _ bill: String, _ person: DBRow, _ date: Int,
            _ stance: String, _ chamber: String, _ billURL: String
        ) throws {
            _ = try add(votes.id, voteFields, [
                "Bill": bill, "Person": person.id, "Date": days(date),
                "Position": stance, "Chamber": chamber,
                "Bill URL": billURL,
                "Source": "https://example.org/bills/register",
            ], database: database)
        }

        let transit = "https://example.org/bills/harbour-transit-2026"
        try vote("Harbour Transit Bill 2026", alex, -120, "For", "State", transit)
        try vote("Local Housing Standards Bill", alex, -300, "Against", "State", "https://example.org/bills/housing-standards")
        try vote("Community Safety Levy", alex, -450, "Absent", "State", "https://example.org/bills/safety-levy")
        try vote("National Privacy Amendment", samira, -60, "For", "Federal", "https://example.org/bills/privacy")
        try vote("Harbour Transit Bill 2026", casey, -120, "Abstained", "State", transit)

        // MARK: Electorates

        _ = try add(electorates.id, electorateFields, [
            "Name": "Harbour North", "Level": "State",
            "Representative": alex.id, "Region": "Metro",
            "Population": "62000", "Website": "https://example.org/harbour-north",
        ], database: database)
        _ = try add(electorates.id, electorateFields, [
            "Name": "Western Metro", "Level": "Federal",
            "Representative": samira.id, "Region": "Metro",
            "Population": "98000", "Website": "https://example.org/western-metro",
        ], database: database)
        _ = try add(electorates.id, electorateFields, [
            "Name": "Riverside Ward", "Level": "Local",
            "Representative": casey.id, "Region": "Inner",
            "Population": "21000", "Website": "https://example.org/riverside-ward",
        ], database: database)

        // MARK: Financial backers

        _ = try add(donors.id, donorFields, [
            "Name": "Demo Futures Fund", "Type": "PAC", "Recipient": alex.id,
            "Organisation": pac.id, "Amount": "25000", "Year": "2025",
            "Source": "https://example.org/register/donations",
        ], database: database)
        _ = try add(donors.id, donorFields, [
            "Name": "Demo Strategy Group", "Type": "Company", "Recipient": alex.id,
            "Organisation": lobbyFirm.id, "Amount": "8000", "Year": "2026",
            "Source": "https://example.org/register/donations",
        ], database: database)
        _ = try add(donors.id, donorFields, [
            "Name": "Devon Price", "Type": "Individual", "Recipient": samira.id,
            "Amount": "1500", "Year": "2026",
            "Source": "https://example.org/register/donations",
        ], database: database)

        // MARK: Sources

        _ = try add(sources.id, sourceFields, [
            "Title": "Register of members — State Parliament",
            "URL": "https://example.org/register/members",
            "Type": "Official", "Published": days(-30),
        ], database: database)
        _ = try add(sources.id, sourceFields, [
            "Title": "Harbour North electoral profile",
            "URL": "https://example.org/harbour-north/profile",
            "Type": "Official", "Published": days(-100),
        ], database: database)
        _ = try add(sources.id, sourceFields, [
            "Title": "Bill register — Harbour Transit 2026",
            "URL": transit, "Type": "Register", "Published": days(-120),
        ], database: database)
        _ = try add(sources.id, sourceFields, [
            "Title": "Demo Strategy Group client register",
            "URL": "https://example.org/register/lobbyists",
            "Type": "Register", "Published": days(-45),
        ], database: database)

        NSLog("[MaestroDB] Starter base seeded: \(politicalWatchName) (7 tables, synthetic data)")
        return base
    }

    // MARK: - Helpers

    private struct FieldDef {
        let name: String
        let type: DBFieldType
        let options: [String]
        let config: [String: String]

        init(
            _ name: String, _ type: DBFieldType,
            options: [String] = [], config: [String: String] = [:]
        ) {
            self.name = name
            self.type = type
            self.options = options
            self.config = config
        }
    }

    @discardableResult
    private static func makeFields(
        _ defs: [FieldDef], tableID: String, database: MaestroDBDatabase
    ) throws -> [String: DBField] {
        var result: [String: DBField] = [:]
        for def in defs {
            result[def.name] = try database.addField(
                tableID: tableID, name: def.name, type: def.type,
                options: def.options, config: def.config)
        }
        return result
    }

    @discardableResult
    private static func add(
        _ tableID: String,
        _ fields: [String: DBField],
        _ values: [String: String],
        database: MaestroDBDatabase
    ) throws -> DBRow {
        var resolved: [String: String] = [:]
        for (name, value) in values {
            guard let field = fields[name] else { continue }
            resolved[field.id] = value
        }
        return try database.addRow(tableID: tableID, values: resolved)
    }

    private static func days(_ offset: Int) -> String {
        DBRow.store(Date().addingTimeInterval(Double(offset) * 86_400))
    }
}
