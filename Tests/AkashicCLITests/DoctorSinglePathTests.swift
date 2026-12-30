import Foundation
import XCTest

/// #504：CLI `doctor` 是 `StoreHealth` 之外的第四條讀取路徑——它自己算 cross-record、殘留、sources audit
/// 並自行渲染，而 MCP `doctor()`、CLI `validate`、App 都走 `health(from:)`。`entity-backlink-completeness`
/// 執行細節 2 的分岔形：#453／#464 加進 health 的掃描，CLI doctor 一個都看不到。本測試以源碼掃描釘住
/// 「`Doctor.run` 只讀 `health.*`」；輸出文字不在本測試範圍（那由既有 CLI 測試釘）。
final class DoctorSinglePathTests: XCTestCase {
    private func commandsSource() throws -> String {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: repo.appendingPathComponent("Sources/akashic/Commands.swift"), encoding: .utf8)
    }

    private func doctorBody() throws -> String {
        let src = try commandsSource()
        guard let start = src.range(of: "struct Doctor: ParsableCommand {"),
              let end = src.range(of: "struct Validate: ParsableCommand {") else {
            XCTFail("找不到 Doctor／Validate 的邊界——本測試的前提不成立"); return ""
        }
        return String(src[start.lowerBound..<end.lowerBound])
    }

    func testDoctorReadsHealthFactsFromStoreHealth() throws {
        let body = try doctorBody()
        for needle in ["store.health(from:", "health.crossRecordIssues", "health.fatalCrossRecordIssues",
                       "health.layoutResidue", "health.sourcesAudit", "health.sourcesAuditError",
                       // #609：兩張 orphan 清單都讀 health——CLI doctor 先前自己推導 `provenance?.orphanedAt != nil`，是第二份判準
                       "health.orphanedCitekeys", "health.orphanedAdditionalSourceCitekeys"] {
            XCTAssertTrue(body.contains(needle), "Doctor.run 沒有從 StoreHealth 讀 \(needle)")
        }
    }

    func testDoctorDoesNotRecomputeWhatStoreHealthAlreadyHolds() throws {
        let body = try doctorBody()
        for forbidden in ["auditSourceIndex()", "layoutResidue()", "crossRecordIssues()", "provenance?.orphanedAt"] {
            XCTAssertFalse(body.contains(forbidden),
                           "Doctor.run 仍直接呼叫 \(forbidden)——那是 health(from:) 之外的第二條路徑（#504）")
        }
    }

    /// #893：可用、不可用都要印；不重建索引時不印。說法與 MCP 的 `incrementalIndex.reasons` 相同（`IndexPublicationTests` 釘同一組字）。
    func testDoctorPrintsIncrementalAvailability() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("doctor-\(UUID().uuidString)")
        let entities = root.appendingPathComponent("lib/entities")
        try FileManager.default.createDirectory(at: entities, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let lib = root.appendingPathComponent("lib")
        try Data("format: 23\n".utf8).write(to: lib.appendingPathComponent("store.yaml"))
        func doctor() throws -> (status: Int32, out: String) {
            let r = try CLITestHarness.run(["doctor", "--library", lib.path],
                                           env: ["AKASHIC_HOME": root.appendingPathComponent("home").path])
            return (r.status, r.output)
        }
        func work(_ key: String) throws {
            let id = UUID().uuidString
            try Data("work:\nid: \(id)\ncitekey: \(key)\ntype: book\ntitle: \(key)\n".utf8)
                .write(to: entities.appendingPathComponent("\(id).yaml"))
        }
        try work("a2020x")
        var r = try doctor()
        XCTAssertTrue(r.out.contains("增量更新索引：可用\n"), r.out)
        let broken = entities.appendingPathComponent("\(UUID().uuidString).yaml")
        try Data("bad: [".utf8).write(to: broken)
        r = try doctor()
        XCTAssertTrue(r.out.contains("增量更新索引：不可用（隔離檔 1 個）\n"), r.out)
        try FileManager.default.removeItem(at: broken)
        try work("a2020x")
        r = try doctor()
        XCTAssertNotEqual(r.status, 0)
        XCTAssertTrue(r.out.contains("未重建 index"), r.out)
        XCTAssertFalse(r.out.contains("增量更新索引"), r.out)
    }
}
