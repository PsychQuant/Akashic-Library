import Foundation
import XCTest
import AkashicCore
import AkashicStoreIO
import AkashicQuery
@testable import AkashicMCPKit

/// #988：用真正的 store、編碼器與索引，只在需要計次或模擬故障的那一步包一層。
final class BatchTagTests: XCTestCase {
    private var sandbox: URL!
    private var store: LibraryStore!
    private var service: AkashicService!

    override func setUpWithError() throws {
        sandbox = FileManager.default.temporaryDirectory.appendingPathComponent("akashic-tags-\(UUID().uuidString)")
        let root = sandbox.appendingPathComponent("store")
        let env = ["AKASHIC_HOME": sandbox.appendingPathComponent("home").path]
        store = LibraryStore(root: root, environment: env)
        try store.ensureLayout()
        guard store.indexURL.path.hasPrefix(sandbox.path + "/") else { throw CocoaError(.fileWriteNoPermission) }
        service = AkashicService(root: root, environment: env)
    }

    override func tearDownWithError() throws {
        if let sandbox { try FileManager.default.removeItem(at: sandbox) }
    }

    private func seed() throws -> [Entry] {
        var a = Entry(id: UUID(), citekey: "a2026", type: .periodicalArticle,
                      title: "量測 α：A & B", authors: [.literal("A. Chen"), .literal("林乙")],
                      venues: [.literal("Synthetic Journal")], date: "2026-06",
                      fields: ["journaltitle": "Synthetic Journal", "volume": "001", "abstract": "一\n二"],
                      attachments: [.init(kind: .zotero, path: "storage/ABCD2345/sample.pdf")],
                      provenance: .init(zoteroKey: "ABCD2345", zoteroVersion: 2, libraryID: 1),
                      akashic: .init(tags: ["舊", "keep", "keep"], libraries: ["reading"], status: "read",
                                     relations: .init(cites: ["b2026"], related: ["c2026"])),
                      doi: [try XCTUnwrap(DOI("10.1000/test"))])
        a.unknownFields = [.init(key: "rating", raw: "rating: 5\n")]
        a.akashic.unknownFields = [.init(key: "future-policy", raw: "  future-policy:\n    mode: retained\n")]
        try store.writeEntry(a)
        for key in ["b2026", "c2026"] {
            try store.writeEntry(Entry(id: UUID(), citekey: key, type: .report, title: key, date: "2026"))
        }
        let load = try store.load()
        XCTAssertTrue(load.quarantined.isEmpty)
        guard load.entries.count == 3 else { throw CocoaError(.fileReadCorruptFile) }
        let entries = load.entries.sorted { $0.citekey < $1.citekey }
        XCTAssertEqual(entries[0].unknownFields.map(\.key), ["rating"])
        XCTAssertEqual(entries[0].akashic.unknownFields.map(\.key), ["future-policy"])
        return entries
    }

    private func bytes(_ entry: Entry) throws -> Data {
        try Data(contentsOf: store.entityURL(id: entry.id))
    }

    private func indexed(_ tag: String) throws -> Set<String> {
        var filter = QueryFilter()
        filter.tag = tag
        return Set(try QueryEngine(indexPath: store.indexURL).find(filter).map(\.citekey))
    }

    func testBatchUsesCanonicalYAMLAndPreservesAllOtherContent() throws {
        let before = try seed()
        let untouched = try bytes(before[2])
        var expected = before
        expected[0].akashic.tags = ["keep", "keep", "001", "來源"]
        expected[1].akashic.tags = ["001", "keep", "來源"]
        let report = try service.tag(citekeys: ["b2026", "a2026", "b2026"],
                                     add: ["001", "keep", "來源", "來源", "drop"], remove: ["舊", "drop"])
        XCTAssertFalse(report.hasFailures)
        XCTAssertEqual(report.written, ["b2026", "a2026"])
        let after = try store.load().entries.sorted { $0.citekey < $1.citekey }
        XCTAssertEqual(after, expected)
        for e in expected.prefix(2) {
            XCTAssertEqual(try bytes(e), Data(try EntryYAML.encode(e).utf8))
        }
        XCTAssertEqual(try bytes(before[2]), untouched)
        XCTAssertEqual(try indexed("來源"), ["a2026", "b2026"])
        XCTAssertTrue(try indexed("舊").isEmpty)
        XCTAssertTrue(try indexed("drop").isEmpty)
    }

    func testCreateWithTagsMatchesSeparateTagByteForByte() throws {
        let id = UUID()
        var draft = AkashicService.EntryDraft(type: "periodical-article", title: "Same title", authors: ["T. Lin"],
                                              date: "2026", fields: ["volume": "002"], doi: ["10.1000/example"],
                                              tags: ["001", "來源", "001"], id: id)
        let created = try service.createEntries([draft])
        let key = try XCTUnwrap(created.created.first?.citekey)
        XCTAssertEqual(try indexed("來源"), [key])
        let withTags = try Data(contentsOf: store.entityURL(id: id))

        let otherRoot = sandbox.appendingPathComponent("separate")
        let env = ["AKASHIC_HOME": sandbox.appendingPathComponent("other-home").path]
        let other = LibraryStore(root: otherRoot, environment: env)
        try other.ensureLayout()
        guard other.indexURL.path.hasPrefix(sandbox.path + "/") else { throw CocoaError(.fileWriteNoPermission) }
        let separate = AkashicService(root: otherRoot, environment: env)
        let tags = draft.tags
        draft.tags = []
        XCTAssertEqual(try separate.createEntries([draft]).created.first?.citekey, key)
        _ = try separate.tag(citekey: key, add: tags, remove: [])
        XCTAssertEqual(try Data(contentsOf: other.entityURL(id: id)), withTags)
    }

    func testInvalidArgumentsAndLatePreflightFailuresNeverWriteOrRebuild() throws {
        let before = try seed()
        let original = try before.map(bytes)
        var io = AkashicService.TagBatchIO(store: store)
        let load = io.load
        var loads = 0
        io.load = { loads += 1; return try load() }
        io.write = { _ in XCTFail("預檢失敗時不得寫入") }
        io.rebuild = { XCTFail("沒有成功寫入時不得重建") }
        XCTAssertThrowsError(try service.tag(citekeys: [], add: ["x"], remove: [], using: io))
        XCTAssertThrowsError(try service.tag(citekeys: ["a2026"], add: [], remove: [], using: io))
        XCTAssertEqual(loads, 0)
        XCTAssertThrowsError(try service.tag(citekeys: ["a2026", "missing"], add: ["x"], remove: [], using: io))
        // 真實格式檢查：b 無 venues 可寫，第二筆 a 的 venues 需要 format >= 11。
        try StoreVersion.write(root: store.root, format: 10)
        XCTAssertThrowsError(try service.tag(citekeys: ["b2026", "a2026"], add: ["x"], remove: [], using: io)) {
            XCTAssertTrue($0.localizedDescription.contains("a2026"))
            XCTAssertTrue($0.localizedDescription.contains("venues"), $0.localizedDescription)
        }
        XCTAssertEqual(loads, 2)
        XCTAssertEqual(try before.map(bytes), original)
    }

    func testAmbiguousTargetBlocksEarlierValidWorkEvenIfSiblingWasNotRequested() throws {
        let entries = try seed()
        let original = try entries.map(bytes)
        var io = AkashicService.TagBatchIO(store: store)
        for sharedID in [true, false] {
            var sibling = entries[1]
            if sharedID { sibling.citekey = "sibling" } else { sibling.id = UUID() }
            io.load = { entries + [sibling] }
            XCTAssertThrowsError(try service.tag(citekeys: ["a2026", "b2026"], add: ["x"], remove: [], using: io)) {
                XCTAssertTrue($0.localizedDescription.contains("#628"))
            }
            XCTAssertEqual(try entries.map(bytes), original)
        }
    }

    func testPartialIOFailureContinuesAndOnlySuccessfulWritesReachIndex() throws {
        let entries = try seed()
        let failedBytes = try bytes(entries[1])
        var io = AkashicService.TagBatchIO(store: store)
        let load = io.load, write = io.write, rebuild = io.rebuild, preflight = io.preflight
        var calls: [String] = []
        io.load = { calls.append("load"); return try load() }
        io.preflight = { calls.append("check " + $0.citekey); try preflight($0) }
        io.write = { entry in
            calls.append("write " + entry.citekey)
            if entry.citekey == "b2026" { throw CocoaError(.fileWriteOutOfSpace) }
            try write(entry)
        }
        io.rebuild = { calls.append("rebuild"); try rebuild() }
        let report = try service.tag(citekeys: ["a2026", "b2026", "b2026", "c2026"],
                                     add: ["done"], remove: [], using: io)
        XCTAssertTrue(report.hasFailures)
        XCTAssertEqual(report.written, ["a2026", "c2026"])
        XCTAssertEqual(report.writeFailures.map(\.citekey), ["b2026"])
        XCTAssertNil(report.indexRebuildError)
        XCTAssertEqual(calls, ["load", "check a2026", "check b2026", "check c2026",
                               "write a2026", "write b2026", "write c2026", "rebuild"])
        XCTAssertEqual(try bytes(entries[1]), failedBytes)
        XCTAssertEqual(try indexed("done"), ["a2026", "c2026"])
    }

    func testLongCitekeysStayDistinctInSuccessAndFailureLists() throws {
        let prefix = String(repeating: "a", count: 201)
        let keys = [prefix + "1", prefix + "2"]
        for key in keys {
            try store.writeEntry(Entry(id: UUID(), citekey: key, type: .report, title: "Long key"))
        }
        var io = AkashicService.TagBatchIO(store: store)
        let write = io.write
        io.write = { entry in
            if entry.citekey == keys[1] { throw CocoaError(.fileWriteNoPermission) }
            try write(entry)
        }
        let report = try service.tag(citekeys: keys, add: ["x"], remove: [], using: io)
        let data = Data(try service.tagPayload(report).utf8)
        let payload = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(payload["written"] as? [String], [keys[0]])
        let failures = try XCTUnwrap(payload["writeFailures"] as? [[String: String]])
        XCTAssertEqual(failures.first?["citekey"], keys[1])
    }

    func testAllWritesFailSkipRebuildAndFailedRebuildKeepsWrittenKeys() throws {
        let entries = try seed()
        var io = AkashicService.TagBatchIO(store: store)
        let write = io.write
        var rebuilds = 0
        io.write = { _ in throw CocoaError(.fileWriteNoPermission) }
        io.rebuild = { rebuilds += 1; throw CocoaError(.fileWriteOutOfSpace) }
        let keys = entries.map(\.citekey)
        let failed = try service.tag(citekeys: keys, add: ["x"], remove: [], using: io)
        XCTAssertEqual(failed.writeFailures.map(\.citekey), keys)
        XCTAssertTrue(failed.written.isEmpty)
        XCTAssertEqual(rebuilds, 0)
        io.write = write
        let report = try service.tag(citekeys: keys, add: ["x"], remove: [], using: io)
        XCTAssertEqual(rebuilds, 1)
        XCTAssertTrue(report.hasFailures)
        XCTAssertTrue(report.writeFailures.isEmpty)
        let json = try service.tagPayload(report)
        let payload = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        XCTAssertEqual(payload["written"] as? [String], keys)
        XCTAssertNotNil(payload["indexRebuildError"] as? String)
        XCTAssertTrue(try store.load().entries.allSatisfy { $0.akashic.tags.contains("x") })
    }
}
