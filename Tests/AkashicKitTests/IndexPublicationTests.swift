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

    private func doctor() throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(service.doctor().utf8)) as? [String: Any])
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
