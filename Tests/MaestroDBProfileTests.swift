import Foundation
import Testing
@testable import SwiftMaestro

// MARK: - MaestroDB Profile tests
//
// The profile is derived entirely from a table's schema + relations, so these
// tests exercise the generic builder through a real (throwaway) starter base.
// The shared singleton is never touched.

@Suite("MaestroDBProfile")
struct MaestroDBProfileTests {

    private func makeTempDB() throws -> (MaestroDBDatabase, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("maestrodb-profile-test-\(UUID().uuidString)", isDirectory: true)
        return (try MaestroDBDatabase.open(dir.appendingPathComponent("test.sqlite")), dir)
    }

    private func cleanup(_ dir: URL) {
        try? FileManager.default.removeItem(at: dir)
    }

    @Test func starterIsIdempotentAndFullySynthetic() throws {
        let (db, dir) = try makeTempDB()
        defer { cleanup(dir) }

        let first = try MaestroDBStarterTemplates.installPoliticalWatch(db)
        let second = try MaestroDBStarterTemplates.installPoliticalWatch(db)

        #expect(first.id == second.id)
        #expect(try db.bases().count == 1)
        #expect(try db.tables(baseID: first.id).count == 7)

        let peopleID = try #require(try db.tables(baseID: first.id)
            .first(where: { $0.name == "People" })?.id)
        #expect(try db.rows(tableID: peopleID).count == 6)
    }

    @Test func profileShowsForwardAndReverseRelations() throws {
        let (db, dir) = try makeTempDB()
        defer { cleanup(dir) }

        let base = try MaestroDBStarterTemplates.installPoliticalWatch(db)
        let peopleID = try #require(try db.tables(baseID: base.id)
            .first(where: { $0.name == "People" })?.id)
        let alex = try #require(try db.rows(tableID: peopleID)
            .first(where: { MaestroDBRelations.title(for: $0, fields: try db.fields(tableID: peopleID)) == "Alex Rivera" }))

        let profile = try #require(MaestroDBProfileBuilder.build(
            target: MaestroDBProfileTarget(tableID: peopleID, rowID: alex.id),
            database: db))

        #expect(profile.title == "Alex Rivera")
        #expect(profile.subtitle == "Demo Party A")
        #expect(profile.initials == "AR")
        #expect(profile.contacts.count >= 3)          // website, email, phone, socials
        #expect(profile.badges.contains("Politician"))

        // Forward: "Reports To" resolves to a title, not a raw UUID.
        let reportsTo = try #require(profile.links.first(where: { $0.name == "Reports To" }))
        #expect(reportsTo.title == "Samira Haddad")

        // Reverse: the profile gathers every linked record from sibling tables.
        let byTable = Dictionary(uniqueKeysWithValues: profile.related.map { ($0.tableName, $0) })
        #expect(byTable["Positions"]?.rows.count == 3)
        #expect(byTable["Votes"]?.rows.count == 3)
        #expect(byTable["Electorates"]?.rows.count == 1)
        #expect(byTable["Financial Backers"]?.rows.count == 2)
        #expect(byTable["Positions"]?.groupByTime == true)
        #expect(byTable["Votes"]?.groupByTime == false)
    }

    @Test func positionsAreGroupedPastPresentAndAnnounced() throws {
        let (db, dir) = try makeTempDB()
        defer { cleanup(dir) }

        let base = try MaestroDBStarterTemplates.installPoliticalWatch(db)
        let peopleID = try #require(try db.tables(baseID: base.id)
            .first(where: { $0.name == "People" })?.id)
        let alex = try #require(try db.rows(tableID: peopleID)
            .first(where: { MaestroDBRelations.title(for: $0, fields: try db.fields(tableID: peopleID)) == "Alex Rivera" }))

        let profile = try #require(MaestroDBProfileBuilder.build(
            target: MaestroDBProfileTarget(tableID: peopleID, rowID: alex.id),
            database: db))
        let positions = try #require(profile.related.first(where: { $0.tableName == "Positions" }))

        func count(_ bucket: MaestroDBProfileBucket) -> Int {
            positions.rows.filter { $0.bucket == bucket }.count
        }
        #expect(count(.present) == 1)
        #expect(count(.upcoming) == 1)
        #expect(count(.past) == 1)
        #expect(positions.rows.first?.bucket == .present)   // sorted Present → Upcoming → Past
    }

    @Test func danglingRelationAndDeletedRowAreIgnored() throws {
        let (db, dir) = try makeTempDB()
        defer { cleanup(dir) }

        let base = try MaestroDBStarterTemplates.installPoliticalWatch(db)
        let peopleID = try #require(try db.tables(baseID: base.id)
            .first(where: { $0.name == "People" })?.id)
        let samira = try #require(try db.rows(tableID: peopleID)
            .first(where: { MaestroDBRelations.title(for: $0, fields: try db.fields(tableID: peopleID)) == "Samira Haddad" }))

        // A relation cell pointing at a row that no longer exists must not
        // break the profile build (dangling links are common after deletions).
        let votesID = try #require(try db.tables(baseID: base.id)
            .first(where: { $0.name == "Votes" })?.id)
        let personField = try #require(try db.fields(tableID: votesID)
            .first(where: { $0.name == "Person" }))
        _ = try db.addRow(tableID: votesID, values: [
            personField.id: "no-such-row-id",
        ])

        let profile = try #require(MaestroDBProfileBuilder.build(
            target: MaestroDBProfileTarget(tableID: peopleID, rowID: samira.id),
            database: db))
        #expect(profile.related.first(where: { $0.tableName == "Votes" })?.rows.count == 1)
        #expect(MaestroDBProfileBuilder.build(
            target: MaestroDBProfileTarget(tableID: peopleID, rowID: "no-such-row"),
            database: db) == nil)
    }
}
