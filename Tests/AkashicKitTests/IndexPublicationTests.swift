import Darwin
import XCTest
import AkashicCore
import AkashicStoreIO
import AkashicMCPKit
import AkashicSQLite
@testable import AkashicIndex

/// 發布索引時的鎖、來源核對，以及 `doctor` 對增量更新是否可用的回報（#893）。
final class IndexPublicationTests: XCTestCase {
    private var root: URL!
    private var store: LibraryStore!
    private var service: AkashicService!
    private var index: LibraryIndex!
    private let a = "cheng2025identifiability"
    private let b = "olsson1979maximum"

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("publication-\(UUID())")
        let env = ["AKASHIC_HOME": root.appendingPathComponent("home").path]
        store = LibraryStore(root: root, key: "test", environment: env)
        service = AkashicService(root: root, key: "test", environment: env)
        try store.ensureLayout()
        try QueryFixture.populate(store)
        index = LibraryIndex(store: store)
        try index.rebuild()
        try markRow()
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    /// 完整重建會重新編號，增量更新不會。
    private func markRow() throws {
        let db = try SQLiteDB(path: store.indexURL.path, readOnly: false)
        try db.execute("UPDATE entries SET rowid = 9000 WHERE citekey = ?", bind: [b])
        db.closeForHandoff()
    }

    private func wasRebuilt() throws -> Bool {
        let db = try SQLiteDB(path: store.indexURL.path, readOnly: true)
        return try db.query("SELECT rowid FROM entries WHERE citekey = ?", bind: [b]).first?["rowid"] as? Int != 9000
    }

    private func doctor() throws -> [String: Any] { try object(service.doctor()) }

    private func object(_ json: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    // spectra-scenario: library-index / Locking is not supported / edit on a file system without locking
    func testEditsRebuildInFullWithoutLocking() throws {
        for code in [ENOTSUP, EOPNOTSUPP] {
            let tag = "nolock\(code)"
            try IndexPublicationIO.$tryLock.withValue({ _, _ in code }) {
                _ = try service.tag(citekey: a, add: [tag], remove: [])
            }
            XCTAssertTrue(try wasRebuilt())
            XCTAssertTrue(try service.search(tag: tag).contains(a))
            try markRow()
        }
    }

    /// 不支援以外的錯誤不是可以略過的限制。
    func testOtherLockErrorsAreReported() throws {
        let before = try Data(contentsOf: store.indexURL)
        try IndexPublicationIO.$tryLock.withValue({ _, _ in EIO }) {
            XCTAssertThrowsError(try service.tag(citekey: a, add: ["io"], remove: []))
        }
        XCTAssertEqual(try Data(contentsOf: store.indexURL), before)
    }

    // spectra-scenario: library-index / The lock is held for too long / lock never released
    func testALockThatIsNeverReleasedIsReported() throws {
        let before = try Data(contentsOf: store.indexURL)
        let holder = open(store.indexURL.deletingLastPathComponent().path, O_RDONLY | O_DIRECTORY)
        XCTAssertGreaterThanOrEqual(holder, 0)
        defer { close(holder) }
        XCTAssertEqual(flock(holder, LOCK_EX | LOCK_NB), 0)
        let clock = ContinuousClock()
        let elapsed = try clock.measure {
            try IndexPublicationIO.$lockWait.withValue(0.2) {
                XCTAssertThrowsError(try service.tag(citekey: a, add: ["kept"], remove: [])) {
                    XCTAssertEqual($0 as? IndexError, .lockTimedOut)
                }
            }
        }
        XCTAssertLessThan(elapsed, .seconds(9), "注入的等候上限沒有生效")
        XCTAssertEqual(try Data(contentsOf: store.indexURL), before)
        XCTAssertEqual(try store.load().entries.first { $0.citekey == a }?.akashic.tags.contains("kept"), true)
    }

    /// 增量更新等不到鎖就直接回報，不再改走完整重建重等一次。
    func testATimedOutUpdateDoesNotWaitTwice() throws {
        let edit = try XCTUnwrap(index.prepareEdit(citekey: a))
        var entry = edit.entry
        entry.akashic.tags.append("once")
        try store.writeEntry(entry)
        let calls = Counter()
        try IndexPublicationIO.$lockWait.withValue(0) {
            try IndexPublicationIO.$tryLock.withValue({ _, _ in calls.add(); return EWOULDBLOCK }) {
                XCTAssertThrowsError(try index.updateAfterWrite(edit.update))
            }
        }
        XCTAssertEqual(calls.value, 1)
    }

    /// 等不到鎖時，索引過期的查詢仍答得出「找不到」。
    func testAMissingKeyIsAnsweredWhileTheLockIsHeld() throws {
        try store.writeEntry(Entry(id: UUID(), citekey: "later", type: .book, title: "Later"))
        try IndexPublicationIO.$lockWait.withValue(0) {
            try IndexPublicationIO.$tryLock.withValue({ _, _ in EWOULDBLOCK }) {
                for read in [{ try self.service.getEntry(citekey: "absent") }, { try self.service.venue(key: "absent") }] {
                    XCTAssertThrowsError(try read()) {
                        guard case ServiceError.notFound = $0 else { return XCTFail("\($0)") }
                    }
                }
            }
        }
    }

    /// 作品已經建立而索引沒更新時，要交回剛產生的 citekey。只擲錯的話，呼叫端會重試而建出第二筆。
    // spectra-scenario: library-index / The lock is held for too long / works created while the lock is held
    func testCreatedWorksAreReportedWhenTheIndexIsNotUpdated() throws {
        let busy: @Sendable (Int32, Int32) -> Int32? = { _, _ in EWOULDBLOCK }
        let out = try IndexPublicationIO.$lockWait.withValue(0) {
            try IndexPublicationIO.$tryLock.withValue(busy) {
                try service.createEntry(type: "book", title: "Quux", authors: ["Ann Quux"], date: "2031", fields: [:])
            }
        }
        let report = try object(out)
        let citekey = try XCTUnwrap(report["citekey"] as? String)
        XCTAssertEqual(report["indexRebuilt"] as? Bool, false, out)
        XCTAssertNotNil(report["indexRebuildError"], out)
        XCTAssertTrue((report["indexNote"] as? String)?.contains("不要重試") == true, out)
        XCTAssertEqual(try store.load().entries.filter { $0.title == "Quux" }.map(\.citekey), [citekey])
        // 索引之後照常追上，成功時不多出這幾個鍵
        XCTAssertTrue(try service.search(type: "book").contains(citekey))
        let next = try object(service.createEntry(type: "book", title: "Corge", authors: [], date: nil, fields: [:]))
        XCTAssertNil(next["indexRebuilt"])
    }

    /// 書單同樣要交回哪些寫入、哪些沒寫。
    func testMembershipIsReportedWhenTheIndexIsNotUpdated() throws {
        _ = try service.libraries(action: "create", key: "lib", name: "L", description: nil, citekey: nil,
                                  membership: .init(kind: "topic", venue: nil, types: [], excluded: [], document: nil, source: nil))
        try IndexPublicationIO.$lockWait.withValue(0) {
            try IndexPublicationIO.$tryLock.withValue({ _, _ in EWOULDBLOCK }) {
                let report = try service.setMembership(action: "add", key: "lib", citekeys: [a, b])
                XCTAssertEqual(report.written, [a, b])
                XCTAssertNotNil(report.indexFailure)
                let out = try service.libraries(action: "remove", key: "lib", name: nil, description: nil, citekey: a)
                XCTAssertEqual(try object(out)["indexRebuilt"] as? Bool, false, out)
            }
        }
        XCTAssertEqual(try store.load().entries.filter { $0.akashic.libraries == ["lib"] }.map(\.citekey), [b])
    }

    func testSourcesThatKeepChangingAreReportedAfterThreeAttempts() throws {
        let before = try Data(contentsOf: store.indexURL)
        let file = store.entityURL(id: try XCTUnwrap(store.load().entries.first { $0.citekey == b }).id)
        let calls = Counter()
        try IndexPublicationIO.$tryLock.withValue({ _, _ in
            calls.add()
            // 每次要換檔時，另一個程式又改了一次。
            if let h = try? FileHandle(forWritingTo: file) {
                _ = try? h.seekToEnd()
                try? h.write(contentsOf: Data("# \(calls.value)\n".utf8))
                try? h.close()
            }
            return nil
        }) {
            XCTAssertThrowsError(try index.rebuild()) {
                XCTAssertEqual($0 as? IndexError, .changedDuringUpdate)
            }
        }
        XCTAssertEqual(calls.value, 3)
        XCTAssertEqual(try Data(contentsOf: store.indexURL), before)
    }

    /// 建好的副本過期了，而另一個程式發布的索引與磁碟相符：更新已經完成，不必再建一次。
    // spectra-scenario: library-index / Another process has already published a matching index / the second attempt loses to a published index
    func testAnotherWritersCurrentIndexIsAcceptedInsteadOfRebuildingAgain() throws {
        nonisolated(unsafe) let store = self.store!   // 鎖的替身在同一條執行緒上執行
        let file = store.entityURL(id: try XCTUnwrap(store.load().entries.first { $0.citekey == b }).id)
        let calls = Counter()
        let stats = try IndexPublicationIO.$tryLock.withValue({ _, _ in
            calls.add()
            if let h = try? FileHandle(forWritingTo: file) {
                _ = try? h.seekToEnd()
                try? h.write(contentsOf: Data("# \(calls.value)\n".utf8))
                try? h.close()
            }
            if calls.value == 2 {
                _ = try? IndexPublicationIO.$tryLock.withValue({ _, _ in nil }) { try LibraryIndex(store: store).rebuild() }
            }
            return nil
        }) { try index.rebuild() }
        XCTAssertEqual(calls.value, 2, "第一次換檔前沒有相符的索引，要重建第二次；第二次之後就有了")
        XCTAssertEqual(stats.entries, try store.load().entries.count)
        XCTAssertNil(try index.ensureFresh(), "索引應該已經與磁碟相符")
    }

    /// 單筆讀取重建索引時，另一個程式先寫了同一筆並發布索引：改用它的索引，答案是新值，也不再重建。
    func testASingleReadUsesTheIndexAnotherWriterJustPublished() throws {
        nonisolated(unsafe) let store = self.store!   // 鎖的替身在同一條執行緒上執行
        let b = self.b
        var work = try XCTUnwrap(store.load().entries.first { $0.citekey == b })
        work.title = "First edit"
        try store.writeEntry(work)
        work.title = "Second edit"
        let edited = work, calls = Counter()
        let title = try IndexPublicationIO.$tryLock.withValue({ _, _ in
            calls.add()
            _ = try? store.writeEntry(edited)
            _ = try? IndexPublicationIO.$tryLock.withValue({ _, _ in nil }) { try LibraryIndex(store: store).rebuild() }
            return nil
        }) { try index.withEntry(citekey: b) { $0.record?.title } }
        XCTAssertEqual(title, "Second edit")
        XCTAssertEqual(calls.value, 1)
    }

    // spectra-scenario: library-index / Doctor runs on stores in different states / availability by store state
    func testDoctorReportsAvailabilityByStoreState() throws {
        func assertReport(_ blockers: [IncrementalBlocker], _ reasons: [String], line: UInt = #line) throws {
            let report = try XCTUnwrap(doctor()["incrementalIndex"] as? [String: Any], line: line)
            XCTAssertEqual(report["available"] as? Bool, reasons.isEmpty, line: line)
            XCTAssertEqual(report["reasons"] as? [String], reasons, line: line)
            let bytes = try Data(contentsOf: store.indexURL)
            XCTAssertEqual(index.incrementalBlockers(), blockers, line: line)
            XCTAssertEqual(try Data(contentsOf: store.indexURL), bytes, "檢查不得改動索引", line: line)
        }
        try assertReport([], [])
        try IndexPublicationIO.$tryLock.withValue({ _, _ in ENOTSUP }) {
            try assertReport([.lockingUnsupported], ["檔案系統不支援鎖"])
        }
        let broken = store.entityURL(id: UUID())
        try Data("bad: [".utf8).write(to: broken)
        try assertReport([.quarantined(1)], ["隔離檔 1 個"])
        let legacy = store.entriesDir.appendingPathComponent("legacy2000.yaml")
        try FileManager.default.createDirectory(at: store.entriesDir, withIntermediateDirectories: true)
        let work = Entry(id: UUID(), citekey: "legacy2000", type: .book, title: "Legacy")
        try Data(EntryYAML.encode(work).utf8).write(to: legacy)
        try assertReport([.quarantined(1), .legacyWorks], ["隔離檔 1 個", "舊佈局的作品檔"])
        try FileManager.default.removeItem(at: broken)
        try assertReport([.legacyWorks], ["舊佈局的作品檔"])
    }

    func testAnInventoryThatCannotBeTakenIsABlocker() throws {
        // 斷掉的符號連結列得出名字、讀不到狀態。
        try FileManager.default.createSymbolicLink(at: store.entityURL(id: UUID()),
                                                   withDestinationURL: root.appendingPathComponent("absent.yaml"))
        XCTAssertTrue(index.incrementalBlockers().contains(.sourcesUnreadable))
    }

    func testDoctorOmitsAvailabilityWhenItDoesNotRebuild() throws {
        try store.writeEntry(Entry(id: UUID(), citekey: a, type: .book, title: "Duplicate"))
        let report = try doctor()
        XCTAssertEqual(report["indexRebuilt"] as? Bool, false)
        XCTAssertNil(report["incrementalIndex"])
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    var value: Int { lock.withLock { n } }
    func add() { lock.withLock { n += 1 } }
}
