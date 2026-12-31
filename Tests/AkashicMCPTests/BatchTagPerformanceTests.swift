import Dispatch
import Foundation
import XCTest
import AkashicCore
import AkashicIndex
@testable import AkashicMCPKit
import AkashicQuery
import AkashicStoreIO

/// #988。AKASHIC_BENCH_988=1 swift test -c release --filter BatchTagPerformanceTests
/// 只在新建的暫存庫量測。時間供同機比較，驗收靠實際落盤資料和索引內容。
final class BatchTagPerformanceTests: XCTestCase {
    private func timed<T>(_ label: String, rows: Int, _ operation: () throws -> T) rethrows -> T {
        let start = DispatchTime.now().uptimeNanoseconds
        let result = try operation()
        let seconds = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
        print("bench988 operation=\(label) rows=\(rows) seconds=\(seconds) seconds_per_row=\(seconds / Double(rows))")
        return result
    }

    func testTagOn6000SyntheticWorks() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["AKASHIC_BENCH_988"] == "1",
                          "設定 AKASHIC_BENCH_988=1 執行 6,000 筆磁碟效能測試")
        let fm = FileManager.default
        let sandbox = fm.temporaryDirectory.appendingPathComponent("akashic-988-\(UUID().uuidString)")
        try fm.createDirectory(at: sandbox, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: sandbox) }
        let root = sandbox.appendingPathComponent("store")
        let env = ["AKASHIC_HOME": sandbox.appendingPathComponent("home").path]
        let store = LibraryStore(root: root, environment: env)
        try store.ensureLayout()
        guard store.indexURL.path.hasPrefix(sandbox.path + "/") else { throw CocoaError(.fileWriteNoPermission) }
        let service = AkashicService(root: root, environment: env)

        // 直接開唯讀索引。service.search 的自動重建可能掩蓋漏掉的更新。
        func indexed(_ tag: String) throws -> Set<String> {
            var filter = QueryFilter()
            filter.tag = tag
            return Set(try QueryEngine(indexPath: store.indexURL).find(filter).map(\.citekey))
        }

        let n = 6_000
        let drafts = (0..<n).map { i in
            AkashicService.EntryDraft(type: "periodical-article", title: "Study\(i) 合成文獻",
                                      authors: ["Test Author", "Second Writer"], date: "2026",
                                      fields: ["journaltitle": "Synthetic Journal", "volume": "\(i % 20 + 1)"],
                                      tags: ["合成", "pending"])
        }
        let created = try timed("create_with_tags", rows: n) { try service.createEntries(drafts) }
        let keys = created.created.map(\.citekey)
        guard created.writeFailures.isEmpty, keys.count == n, Set(keys).count == n else {
            return XCTFail("建檔異常：成功 \(keys.count) 筆，失敗 \(created.writeFailures.count) 筆")
        }
        XCTAssertEqual(try indexed("pending"), Set(keys))
        let before = try timed("load", rows: n) { try store.load() }
        XCTAssertEqual(before.entries.count, n)
        XCTAssertTrue(before.quarantined.isEmpty)
        XCTAssertTrue(before.entries.allSatisfy { $0.akashic.tags == ["合成", "pending"] })
        // 這個獨立量測包含 rebuild 內部的 load，不能再把上面的 load 算進同一次重建。
        let stats = try timed("rebuild_including_load", rows: n) { try LibraryIndex(store: store).rebuild() }
        XCTAssertEqual(stats.entries, n)

        // 同一程序與庫，四組互不重疊。另量 d4804fcc 的逐筆讀寫核心，避免把本版新增的
        // preflightWrite 計入舊基準。這段不含 CLI 啟動、JSON 序列化或 stdio。
        let baseline = Array(keys.prefix(5))
        try timed("pre988_single_io", rows: baseline.count) {
            for key in baseline {
                var entry = try service.requireEntry(key)
                if !entry.akashic.tags.contains("done") { entry.akashic.tags.append("done") }
                entry.akashic.tags.removeAll { $0 == "pending" }
                try service.writeAndReindex(entry)
            }
        }
        var changed = Set(baseline)
        XCTAssertEqual(try indexed("done"), changed)
        let single = Array(keys.dropFirst(changed.count).prefix(5))
        try timed("tag_single", rows: single.count) {
            for key in single {
                _ = try service.tag(citekey: key, add: ["done"], remove: ["pending"])
            }
        }
        changed.formUnion(single)
        XCTAssertEqual(try indexed("done"), changed)
        for count in [5, 300] {
            let batch = Array(keys.dropFirst(changed.count).prefix(count))
            let report = try timed("tag_batch", rows: count) {
                try service.tag(citekeys: batch, add: ["done"], remove: ["pending"])
            }
            XCTAssertFalse(report.hasFailures, report.indexRebuildError ?? "有寫入失敗")
            XCTAssertEqual(report.written, batch)
            changed.formUnion(batch)
            XCTAssertEqual(try indexed("done"), changed)
            XCTAssertEqual(try indexed("pending"), Set(keys).subtracting(changed))
        }

        // 逐筆比較完整模型，包含沒指定的 5,685 筆，避免只檢查成功數。
        let after = try store.load()
        XCTAssertEqual(after.entries.count, n)
        XCTAssertTrue(after.quarantined.isEmpty)
        let oldRows = before.entries.sorted { $0.citekey < $1.citekey }
        let newRows = after.entries.sorted { $0.citekey < $1.citekey }
        for (old, new) in zip(oldRows, newRows) {
            var expected = old
            if changed.contains(old.citekey) { expected.akashic.tags = ["合成", "done"] }
            XCTAssertEqual(new, expected)
        }
    }
}
