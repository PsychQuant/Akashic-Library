import Darwin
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
        try markRows()
    }

    /// 未動到的列刻意留出空號，完整重建會把它們重新編號。
    private func markRows() throws {
        let db = try SQLiteDB(path: store.indexURL.path, readOnly: false)
        try db.execute("UPDATE entries SET rowid = 9000 WHERE citekey = ?", bind: [other])
        try db.execute("UPDATE authors SET rowid = 9000 WHERE literal = 'Ulf Olsson'")
        db.closeForHandoff()
    }

    private func wasRebuilt() throws -> Bool {
        let db = try SQLiteDB(path: store.indexURL.path, readOnly: true)
        return try db.query("SELECT rowid FROM entries WHERE citekey = ?", bind: [other]).first?["rowid"] as? Int != 9000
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

    private func assertMatchesRebuild(file: StaticString = #filePath, line: UInt = #line) throws {
        try IndexTables.assertMatchesRebuild(index, store, file: file, line: line)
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

    // spectra-scenario: library-index / Another file changes during the edit / a second work gains a citation during the edit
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
        XCTAssertTrue(try service.search(tag: "local").contains(key))
        XCTAssertNil(try index.ensureFresh())
        try assertMatchesRebuild()
    }

    // spectra-scenario: library-index / An older rebuild finishes after a newer edit / status set while a rebuild is running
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

    // spectra-scenario: library-index / An incremental update fails part way / a table is missing from the index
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

    /// 按作品查書單成員的索引只由完整重建建立。增量更新不改既有索引的 schema，缺了它結果仍然正確。
    func testOnlyAFullRebuildCreatesTheMembershipIndex() throws {
        let name = "idx_entry_libraries_entry"
        func exists() throws -> Bool {
            let db = try SQLiteDB(path: store.indexURL.path, readOnly: true)
            return try !db.query("SELECT 1 FROM sqlite_master WHERE name = ?", bind: [name]).isEmpty
        }
        XCTAssertTrue(try exists())
        let prior = try SQLiteDB(path: store.indexURL.path, readOnly: false)
        try prior.execute("DROP INDEX \(name)")
        prior.closeForHandoff()
        _ = try service.setMembership(action: "add", key: "reading", citekeys: [key])
        try assertIncremental()
        XCTAssertFalse(try exists())
        try assertMatchesRebuild()
        XCTAssertTrue(try exists())
        let db = try SQLiteDB(path: store.indexURL.path, readOnly: true)
        let plan = try db.query("EXPLAIN QUERY PLAN SELECT library_key FROM entry_libraries WHERE entry_uuid = ?",
                                bind: ["target"])
        XCTAssertTrue(plan.contains { ($0["detail"] as? String)?.contains("SEARCH") == true })
    }

    // spectra-scenario: library-index / Editing works in place / tag added to a cited work
    func testTagOnACitedWorkKeepsIncomingCitations() throws {
        _ = try service.link(citekey: other, kind: "cites", add: [key], remove: [])
        try markRows()
        _ = try service.tag(citekey: key, add: ["methods"], remove: [])
        try assertIncremental()
        XCTAssertTrue(try service.search(tag: "methods").contains(key))
        XCTAssertEqual(try QueryEngine(indexPath: store.indexURL).citedBy(key).map(\.citekey), [other])
        try assertMatchesRebuild()
    }

    // spectra-scenario: library-index / Creating works in a batch / two works created in one batch
    func testTwoCreatedWorksRaiseTheEntryCountByTwo() throws {
        func count() throws -> Int {
            let db = try SQLiteDB(path: store.indexURL.path, readOnly: true)
            return try XCTUnwrap(db.query("SELECT entry_count FROM index_identity").first?["entry_count"] as? Int)
        }
        let before = try count()
        let report = try service.createEntries([
            .init(type: "book", title: "First new book", authors: ["Lee"], date: "2020"),
            .init(type: "book", title: "Second new book", authors: ["Liu"], date: "2021"),
        ])
        try assertIncremental()
        XCTAssertEqual(try count(), before + 2)
        let found = try QueryEngine(indexPath: store.indexURL).find(QueryFilter()).map(\.citekey)
        XCTAssertEqual(report.created.count, 2)
        for work in report.created { XCTAssertTrue(found.contains(work.citekey)) }
        try assertMatchesRebuild()
    }

    // spectra-scenario: library-index / A quarantined file is present / one quarantined file, then repaired
    func testAQuarantinedFileForcesRebuildsUntilItIsRepaired() throws {
        let broken = "chen2010gap"
        let id = try XCTUnwrap(store.load().entries.first { $0.citekey == broken }).id
        let file = store.entityURL(id: id)
        let good = try Data(contentsOf: file)
        try Data("bad: [".utf8).write(to: file, options: .atomic)
        _ = try service.tag(citekey: key, add: ["one"], remove: [])
        XCTAssertTrue(try wasRebuilt())
        try markRows()
        try good.write(to: file, options: .atomic)
        _ = try service.tag(citekey: key, add: ["two"], remove: [])
        XCTAssertTrue(try wasRebuilt())
        try markRows()
        _ = try service.tag(citekey: key, add: ["three"], remove: [])
        XCTAssertFalse(try wasRebuilt())
        for tag in ["one", "two", "three"] { XCTAssertTrue(try service.search(tag: tag).contains(key)) }
        let found = try QueryEngine(indexPath: store.indexURL).find(QueryFilter()).map(\.citekey)
        XCTAssertTrue(found.contains(broken))
        try assertMatchesRebuild()
    }

    /// 索引與磁碟相符時，擋下增量更新的就只剩隔離檔數。上面那個測試的索引在編輯前已經過期，分不出是哪一個條件。
    func testAQuarantinedFileForcesARebuildEvenWhenTheIndexIsCurrent() throws {
        try Data("bad: [".utf8).write(to: store.root.appendingPathComponent("entities/bad.yaml"))
        try index.rebuild()
        try markRows()
        XCTAssertNil(try index.ensureFresh())
        XCTAssertNil(index.prepareEdit(citekey: key))
        _ = try service.tag(citekey: key, add: ["one"], remove: [])
        XCTAssertTrue(try wasRebuilt())
        try assertMatchesRebuild()
    }

    /// 索引不是單純的資料庫檔時不沿用，換上重建的那一份之後，下一次編輯又能增量更新。
    func testAnIndexThatIsNotAPlainDatabaseIsReplaced() throws {
        let path = store.indexURL.path
        func alter(_ sql: String) -> () throws -> Void {
            { let db = try SQLiteDB(path: path, readOnly: false); try db.execute(sql); db.closeForHandoff() }
        }
        let cases: [(String, () throws -> Void)] = [
            ("trigger", alter("CREATE TRIGGER t AFTER INSERT ON entries BEGIN DELETE FROM tags; END")),
            ("view", alter("CREATE VIEW v AS SELECT 1")),
            ("link", {
                try FileManager.default.moveItem(atPath: path, toPath: path + ".real")
                try FileManager.default.createSymbolicLink(atPath: path, withDestinationPath: path + ".real")
            }),
            ("journal", { try Data().write(to: URL(fileURLWithPath: path + "-journal")) }),
        ]
        for (name, change) in cases {
            try index.rebuild()
            try markRows()
            try change()
            _ = try service.tag(citekey: key, add: [name], remove: [])
            XCTAssertTrue(try wasRebuilt(), name)
            XCTAssertFalse(FileManager.default.fileExists(atPath: path + "-journal"), name)
            try markRows()
            _ = try service.tag(citekey: key, add: [name + "-again"], remove: [])
            try assertIncremental()
            try assertMatchesRebuild()
        }
    }

    // spectra-scenario: library-index / An index of another schema version is present / an index one version behind
    func testAnOlderSchemaIsReplacedNotAltered() throws {
        let old = try SQLiteDB(path: store.indexURL.path, readOnly: false)
        try old.execute("PRAGMA user_version = \(LibraryIndex.schemaVersion - 1)")
        old.closeForHandoff()
        let inode = index.indexFileID()
        _ = try service.tag(citekey: key, add: ["upgraded"], remove: [])
        XCTAssertNotEqual(index.indexFileID(), inode)
        XCTAssertTrue(try wasRebuilt())
        let db = try SQLiteDB(path: store.indexURL.path, readOnly: true)
        XCTAssertEqual(try db.query("PRAGMA user_version").first?["user_version"] as? Int, Int(LibraryIndex.schemaVersion))
        XCTAssertTrue(try service.search(tag: "upgraded").contains(key))
    }

    // spectra-scenario: library-index / A file is changed outside Akashic / size and modification time are kept
    func testARewriteKeepingSizeAndTimeIsStillSeen() throws {
        let entry = try XCTUnwrap(store.load().entries.first { $0.citekey == other })
        let file = store.entityURL(id: entry.id)
        let path = file.path
        let text = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(text.contains("Maximum"))
        var before = stat(), after = stat()
        XCTAssertEqual(lstat(path, &before), 0)
        // 原地改寫，連 inode 都不變。
        let handle = try FileHandle(forWritingTo: file)
        try handle.write(contentsOf: Data(text.replacingOccurrences(of: "Maximum", with: "Minimum").utf8))
        try handle.close()
        // `Date` 裝不下奈秒，還原時間要用原本的 timespec。
        XCTAssertEqual(utimensat(AT_FDCWD, path, [before.st_atimespec, before.st_mtimespec], 0), 0)
        XCTAssertEqual(lstat(path, &after), 0)
        XCTAssertEqual(after.st_size, before.st_size)
        XCTAssertEqual(after.st_mtimespec.tv_sec, before.st_mtimespec.tv_sec)
        XCTAssertEqual(after.st_mtimespec.tv_nsec, before.st_mtimespec.tv_nsec)
        XCTAssertEqual(after.st_ino, before.st_ino)
        _ = try service.tag(citekey: key, add: ["local"], remove: [])
        XCTAssertTrue(try wasRebuilt())
        let titles = try QueryEngine(indexPath: store.indexURL).find(QueryFilter()).filter { $0.title.hasPrefix("Minimum") }
        XCTAssertEqual(titles.map(\.citekey), [other])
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
