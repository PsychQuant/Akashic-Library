import XCTest
import Foundation

/// #854：arXiv 預印本查正式發表的版本。程序是模型照著執行的文字（`akashic-bootstrap` 的 `references/work-sources.md`，
/// 兩個 SKILL.md 寫入口與摘要），這裡只釘住可以機械檢查的事：三份文字對同一條規則說同一句話、被取代的說法不在、
/// arXiv 編號的形狀正則收與拒的樣本。照字面做會不會得到驗收條件寫的結果，要實跑（#856）。
final class ArxivPublishedVersionProseTests: XCTestCase {
    private func file(_ relative: String) throws -> String {
        var dir = URL(fileURLWithPath: #filePath)
        for _ in 0..<10 {
            dir.deleteLastPathComponent()
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("Package.swift").path) {
                return try String(contentsOf: dir.appendingPathComponent(relative), encoding: .utf8)
            }
        }
        throw XCTSkip("找不到 repo root")
    }

    private func procedure() throws -> String {
        let text = try file("plugin/skills/akashic-bootstrap/references/work-sources.md")
        let section = SkillText.section(text, "## arXiv 預印本：查正式發表的版本")
        XCTAssertFalse(section.isEmpty, "work-sources.md 沒有〈arXiv 預印本：查正式發表的版本〉一節")
        return section
    }

    private func bootstrap() throws -> String { try file("plugin/skills/akashic-bootstrap/SKILL.md") }
    private func fetch() throws -> String { try file("plugin/skills/akashic-fetch-fulltext/SKILL.md") }

    private func assertContains(_ text: String, _ needles: [String], _ place: String,
                                file: StaticString = #filePath, line: UInt = #line) {
        for needle in needles {
            XCTAssertTrue(text.contains(needle), "\(place) 缺：\(needle)", file: file, line: line)
        }
    }

    // spec-example: arxiv-published-version / Triggers are listed in the procedure and both skills
    func testTriggersAreListedInTheProcedureAndBothSkills() throws {
        assertContains(try procedure(),
                       ["`fields.eprinttype`", "`10.48550/arXiv.`", "`arxiv.org`", "版本戳記", "條目本身已是正式版時不查", "不得依性質相似類推"],
                       "程序的觸發條件")
        assertContains(try bootstrap(), ["〈arXiv 預印本：查正式發表的版本〉"], "akashic-bootstrap/SKILL.md")
        assertContains(try fetch(), ["〈arXiv 預印本：查正式發表的版本〉"], "akashic-fetch-fulltext/SKILL.md")
    }

    // spec-example: arxiv-published-version / A stamp on an unconfirmed file does not drive the lookup
    func testAStampOnAnUnconfirmedFileDoesNotDriveTheLookup() throws {
        assertContains(try procedure(), ["查詢用的標題與第一作者一律取自條目", "被判為別篇的檔不查"], "程序的第四個觸發條件")
    }

    // spec-example: arxiv-published-version / Fetch-fulltext looks up at step one even without a DOI
    func testFetchFulltextLooksUpAtStepOneEvenWithoutADOI() throws {
        let step = SkillText.section(try fetch(), "### 1. 從 store 取書目")
        assertContains(step, ["在第 1 步就查", "沒有 DOI 的條目也查"], "fetch-fulltext 第 1 步")
    }

    // spec-example: arxiv-published-version / Crossref only when neither earlier source gives a candidate
    func testCrossrefOnlyWhenNeitherEarlierSourceGivesACandidate() throws {
        let procedure = try procedure()
        assertContains(procedure, ["來源 1、2 都沒有給出任何候選時才查"], "程序")
        assertContains(try bootstrap(), ["來源 1、2 都沒有給出任何候選時"], "akashic-bootstrap/SKILL.md")
        for retired in ["前兩個都沒有候選時才查", "給的候選都沒有通過（含「待人工判定」），就往下一個", "沒有候選或都沒過才往下一個"] {
            XCTAssertFalse(procedure.contains(retired), "程序還留著被取代的停止規則：\(retired)")
            XCTAssertFalse(try bootstrap().contains(retired), "bootstrap 還留著被取代的停止規則：\(retired)")
        }
    }

    // spec-example: arxiv-published-version / Both DataCite relation types give candidates
    func testBothDataCiteRelationTypesGiveCandidates() throws {
        let procedure = try procedure()
        assertContains(procedure, ["`IsVersionOf` 或 `IsPreviousVersionOf`", "**`IsPreviousVersionOf` 這個關係沒有量過**"], "程序的 DataCite 那一列")
        XCTAssertFalse(procedure.contains("看到時不當候選"), "程序還把 IsPreviousVersionOf 排除在候選之外")
    }

    // spec-example: arxiv-published-version / arXiv identifier shapes
    func testArxivIdentifierShapes() throws {
        let row = try XCTUnwrap(SkillText.line(in: try file("plugin/skills/akashic-bootstrap/references/web-access.md"),
                                               containing: "| arXiv 編號 |"), "web-access.md 的形狀表沒有 arXiv 編號一列")
        let patterns = row.components(separatedBy: "`").filter { $0.hasPrefix("^") && $0.hasSuffix("$") }
        XCTAssertEqual(patterns.count, 2, "arXiv 編號一列應有新式與舊式兩條正則：\(row)")
        let regexes = try patterns.map { try NSRegularExpression(pattern: $0) }
        func accepted(_ id: String) -> Bool {
            regexes.contains { $0.firstMatch(in: id, range: NSRange(id.startIndex..., in: id)) != nil }
        }
        for good in ["2301.00001", "math/0601001", "math.GT/0309136"] {
            XCTAssertTrue(accepted(good), "應該收：\(good)")
        }
        for bad in ["arXiv:2301.00001", "2301.00001#x", "math/../0601001", "2301.00001 ", "2301.00001v2"] {
            XCTAssertFalse(accepted(bad), "應該拒：\(bad)")
        }
    }

    // spec-example: arxiv-published-version / The first author is compared on every candidate
    func testTheFirstAuthorIsComparedOnEveryCandidate() throws {
        assertContains(try procedure(), ["| 第一作者 |"], "程序的反向驗證表")
    }

    // spec-example: arxiv-published-version / The year baseline comes from DataCite
    func testTheYearBaselineComesFromDataCite() throws {
        assertContains(try procedure(), ["年份需要首次投稿日時一律讀 DataCite", "沒有這筆紀錄時年份不算通過"], "程序的年份那一列")
    }

    // spec-example: arxiv-published-version / New published-version works wait for the dry run
    func testNewPublishedVersionWorksWaitForTheDryRun() throws {
        assertContains(try procedure(), ["來源 3 的候選一律是挑出來的", "不寫進預印本條目"], "程序的乾跑分類")
        assertContains(SkillText.section(try fetch(), "### 1. 從 store 取書目"), ["批次中不建條目"], "fetch-fulltext 第 1 步")
        XCTAssertFalse(try fetch().contains("找到時正式版另建（或對到）一筆、取它的全文"), "fetch-fulltext 還在批次中途建條目")
    }

    // spec-example: arxiv-published-version / The arXiv file is stored only after confirmation
    func testTheArxivFileIsStoredOnlyAfterConfirmation() throws {
        assertContains(try procedure(), ["第 6 步確認通過才存"], "程序的正式版排除那一段")
    }

    // spec-example: arxiv-published-version / Five closed outcomes
    func testFiveClosedOutcomes() throws {
        let outcomes = SkillText.section(try procedure(), "### 結局")
        assertContains(outcomes, ["封閉列舉，只有這五種", "找到", "有候選但沒有通過", "查完沒有候選", "沒有查完", "依規則不查"], "程序的〈結局〉")
        let note = SkillText.section(try fetch(), "### 5. 存進 store")
        assertContains(note, ["有候選但沒有通過", "查完沒有候選", "沒有查完", "依規則不查", "查詢日期"], "fetch-fulltext 第 5 步的 note")
    }

    // spec-example: arxiv-published-version / An identifier that fails the shape check is not a search
    func testAnIdentifierThatFailsTheShapeCheckIsNotASearch() throws {
        assertContains(try procedure(), ["形狀不合的屬於「沒有查完」"], "程序的取號")
    }
}
