import XCTest
import AkashicCore
import AkashicStoreIO
import AkashicMCPKit
import AkashicQuery
import AkashicSQLite
@testable import AkashicIndex

final class IncrementalIndexTests: XCTestCase {
    private var root: URL!
    private var store: LibraryStore!
    private var service: AkashicService!
    private var index: LibraryIndex!
    private let key = "cheng2025identifiability"
    private let other = "olsson1979maximum"

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("incremental-\(UUID())")
        let env = ["AKASHIC_HOME": root.appendingPathComponent("home").path]
        store = LibraryStore(root: root, key: "test", environment: env)
        service = AkashicService(root: root, key: "test", environment: env)
        try store.ensureLayout()
        try QueryFixture.populate(store)
        try store.writeLibrary(Library(key: "reading", name: "Reading", membership: .topic))
        index = LibraryIndex(store: store)
        try index.rebuild()
        // 未動到的列刻意留出空號，完整重建會把它們重新編號。
        let db = try SQLiteDB(path: store.indexURL.path, readOnly: false)
        try db.execute("UPDATE entries SET rowid = 9000 WHERE citekey = ?", bind: [other])
        try db.execute("UPDATE authors SET rowid = 9000 WHERE literal = 'Ulf Olsson'")
        db.closeForHandoff()
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    private func assertIncremental(file: StaticString = #filePath, line: UInt = #line) throws {
        let db = try SQLiteDB(path: store.indexURL.path, readOnly: true)
        XCTAssertEqual(try db.query("SELECT rowid FROM entries WHERE citekey = ?", bind: [other]).first?["rowid"] as? Int,
                       9000, file: file, line: line)
        XCTAssertEqual(try db.query("SELECT rowid FROM authors WHERE literal = 'Ulf Olsson'").first?["rowid"] as? Int,
                       9000, file: file, line: line)
        XCTAssertNil(try index.ensureFresh(), "發布後須可直接查詢", file: file, line: line)
    }

    private func contents() throws -> [String: [String]] {
        let db = try SQLiteDB(path: store.indexURL.path, readOnly: true)
        var tables: [String: [String]] = [:]
        for name in ["entries", "authors", "venue_refs", "tags", "entry_libraries", "relations",
                     "people", "venues", "index_identity"] {
            tables[name] = try db.query("SELECT * FROM \(name)").map { row in
                var value = row
                value.removeValue(forKey: "built_at")
                let data = try JSONSerialization.data(withJSONObject: value, options: .sortedKeys)
                return String(decoding: data, as: UTF8.self)
            }.sorted()
        }
        return tables
    }

    private func assertMatchesRebuild(file: StaticString = #filePath, line: UInt = #line) throws {
        let updated = try contents()
        try index.rebuild()
        XCTAssertEqual(try contents(), updated, file: file, line: line)
    }

    func testSingleEditsRetainOtherRowsAndRefreshReverseRelations() throws {
        _ = try service.tag(citekey: key, add: ["new", "second"], remove: ["identifiability"])
        try assertIncremental()
        _ = try service.setStatus(citekey: key, status: "done")
        try assertIncremental()
        _ = try service.link(citekey: key, kind: "cites", add: ["chen2010gap"], remove: [other])
        _ = try service.link(citekey: key, kind: "related", add: [other], remove: ["foldnes2019bivariate"])
        try assertIncremental()
        let query = try QueryEngine(indexPath: store.indexURL)
        XCTAssertEqual(try query.citedBy("chen2010gap").map(\.citekey), [key])
        XCTAssertTrue(try query.citedBy(other).isEmpty)
        XCTAssertEqual(try query.related(to: other).map(\.citekey), [key])
        XCTAssertTrue(try service.search(tag: "new").contains(key))
        XCTAssertFalse(try service.search(tag: "identifiability").contains(key))
        try assertMatchesRebuild()
    }

    func testBatchCreateAndMembershipKeepUntouchedRows() throws {
        let created = try service.createEntries([
            .init(type: "book", title: "First new book", authors: ["Lee"], date: "2020"),
            .init(type: "book", title: "Second new book", authors: ["Liu"], date: "2021"),
        ])
        XCTAssertTrue(created.writeFailures.isEmpty)
        XCTAssertEqual(created.created.count, 2)
        try assertIncremental()
        let keys = created.created.map(\.citekey)
        let joined = try service.setMembership(action: "add", key: "reading", citekeys: keys + [key, key])
        XCTAssertEqual(joined.written, keys + [key])
        try assertIncremental()
        let removed = try service.setMembership(action: "remove", key: "reading", citekeys: keys)
        XCTAssertEqual(removed.written, keys)
        try assertIncremental()
        try assertMatchesRebuild()
    }

    func testExternalEditsAreNotMaskedByARealWrite() throws {
        var b = try XCTUnwrap(store.load().entries.first { $0.citekey == other })
        b.akashic.tags = ["external"]
        try store.writeEntry(b)
        _ = try service.tag(citekey: key, add: ["local"], remove: [])
        XCTAssertTrue(try service.search(tag: "external").contains(other))
        XCTAssertTrue(try service.search(tag: "local").contains(key))
        try assertMatchesRebuild()
    }

    func testEnrichmentAndFieldRemovalUpdateOnlyTheirWorks() throws {
        _ = try service.enrich(proposals: [
            .init(citekey: key, fields: ["abstract": "Text"]),
            .init(citekey: key, fields: ["volume": "5"]),
            .init(citekey: "chen2010gap", fields: ["journaltitle": "New journal"]),
        ], dryRun: false, includeAbsentAuthors: false)
        try assertIncremental()
        XCTAssertTrue(try service.search(journal: "New journal").contains("chen2010gap"))
        GitFixture.initAndCommit(root)
        _ = try service.updateEntry(citekey: "chen2010gap", removeFields: ["journaltitle=Wrong journal"], dryRun: false)
        try assertIncremental()
        XCTAssertFalse(try service.search(journal: "New journal").contains("chen2010gap"))
        try assertMatchesRebuild()
    }

    func testExternalChangeAfterPreparationDoesNotGetStampedAsIndexed() throws {
        let edit = try XCTUnwrap(index.prepareEdit(citekey: key))
        var entry = edit.entry
        var sibling = try XCTUnwrap(store.load().entries.first { $0.citekey == other })
        entry.akashic.tags.append("local")
        sibling.akashic.relations.cites.append(key)
        try store.writeEntry(entry)
        try store.writeEntry(sibling)
        try index.updateAfterWrite(edit.update)
        let query = try QueryEngine(indexPath: store.indexURL)
        XCTAssertEqual(try query.citedBy(key).map(\.citekey), [other])
        XCTAssertNil(try index.ensureFresh())
        try assertMatchesRebuild()
    }

    func testEarlierFullRebuildCannotUndoANewerEdit() throws {
        // 第一個程序已取完資料，第二個程序先完成寫入並換好索引，第一個程序才要換檔。
        let earlier = try index.readRecords()
        _ = try service.setStatus(citekey: other, status: "published")
        let result = try index.rebuildAndLoad(startingWith: earlier)
        let db = try SQLiteDB(path: store.indexURL.path, readOnly: true)
        let row = try db.query("SELECT status FROM entries WHERE citekey = ?", bind: [other]).first
        XCTAssertEqual(row?["status"] as? String, "published")
        XCTAssertTrue(result.records.matches(store))
        XCTAssertEqual(result.records.load.entries.first { $0.citekey == other }?.akashic.status, "published")
        XCTAssertNil(try index.ensureFresh())
    }

    func testFailedDeltaRecoversWithoutPublishingPartialTables() throws {
        let edit = try XCTUnwrap(index.prepareEdit(citekey: key))
        var entry = edit.entry
        entry.akashic.tags.append("recovered")
        try store.writeEntry(entry)
        let db = try SQLiteDB(path: store.indexURL.path, readOnly: false)
        try db.execute("DROP TABLE tags")
        db.closeForHandoff()
        try index.updateAfterWrite(edit.update)
        XCTAssertTrue(try service.search(tag: "recovered").contains(key))
        let siblings = try FileManager.default.contentsOfDirectory(atPath: store.indexURL.deletingLastPathComponent().path)
        XCTAssertFalse(siblings.contains { $0.contains(".update-") })
        try assertMatchesRebuild()
    }

    func testFailedFallbackLeavesPreviousIndexIntact() throws {
        let edit = try XCTUnwrap(index.prepareEdit(citekey: key))
        let original = try Data(contentsOf: store.indexURL)
        var entry = edit.entry
        entry.akashic.tags.append("local")
        try store.writeEntry(entry)
        try store.writeEntry(Entry(id: UUID(), citekey: key, type: .book, title: "Duplicate"))
        XCTAssertThrowsError(try index.updateAfterWrite(edit.update))
        XCTAssertEqual(try Data(contentsOf: store.indexURL), original)
        XCTAssertNil(index.prepareEdit(citekey: key))
    }

    func testMembershipUpdatesAreIndexedByEntryID() throws {
        // 第 6 版既有索引只有按 library_key 查詢的索引。
        let prior = try SQLiteDB(path: store.indexURL.path, readOnly: false)
        try prior.execute("DROP INDEX IF EXISTS idx_entry_libraries_entry")
        prior.closeForHandoff()
        _ = try service.setMembership(action: "add", key: "reading", citekeys: [key])
        try assertIncremental()
        let db = try SQLiteDB(path: store.indexURL.path, readOnly: true)
        let plan = try db.query("EXPLAIN QUERY PLAN SELECT library_key FROM entry_libraries WHERE entry_uuid = ?",
                                bind: ["target"])
        XCTAssertTrue(plan.contains { ($0["detail"] as? String)?.contains("SEARCH") == true })
        try assertMatchesRebuild()
    }

    func testBatchSelectionIncludesOnlyRequestedRecordsAndRequiresEveryKey() throws {
        let batch = try XCTUnwrap(index.prepareEdits(citekeys: [key, other], topic: "reading"))
        XCTAssertEqual(Set(batch.load.entries.map(\.citekey)), [key, other])
        XCTAssertTrue(batch.load.people.isEmpty)
        XCTAssertEqual(batch.load.libraries.map(\.key), ["reading"])
        XCTAssertNil(index.prepareEdits(citekeys: [key, "missing"]))
        XCTAssertNil(index.prepareEdits(citekeys: [key], topic: "absent"))
        XCTAssertNil(index.prepareEdits(citekeys: []))
        try store.writeLibrary(Library(key: "document", name: "Document", membership: .document(citekey: key)))
        try index.rebuild()
        XCTAssertNil(index.prepareEdits(citekeys: [other], topic: "document"))
        let report = try service.setMembership(action: "add", key: "document", citekeys: [other, "chen2010gap"])
        XCTAssertEqual(report.written, [other])
        XCTAssertEqual(report.skipped.map(\.citekey), ["chen2010gap"])
        try assertMatchesRebuild()
    }
}
