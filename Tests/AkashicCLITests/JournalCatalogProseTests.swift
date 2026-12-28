import XCTest
import Foundation

/// #955：期刊有哪些文章以期刊自己的網站為依據；資料庫只供對照；欄位的值以文章本身為準。
final class JournalCatalogProseTests: XCTestCase {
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

    private func skill() throws -> String { try file("plugin/skills/akashic-venue-works/SKILL.md") }
    private func reference() throws -> String { try file("plugin/skills/akashic-venue-works/references/journal-toc.md") }

    // spectra-scenario: journal-catalog / OpenAlex knows an article that the website does not list / The skill has a section for the website and calls OpenAlex a comparison
    func testTheWebsiteGivesTheListAndOpenAlexIsAComparison() throws {
        let text = try skill()
        XCTAssertTrue(try XCTUnwrap(SkillText.paragraph(in: text, startingWith: "**篇目（期刊自己的網站）**")).contains("references/journal-toc.md"))
        XCTAssertTrue(try XCTUnwrap(SkillText.paragraph(in: text, startingWith: "**階段 A（對照，API）**")).contains("不直接採用"))
    }

    // spectra-scenario: journal-catalog / OpenAlex knows an article that the website does not list / The rule no longer says that the skill lags behind
    func testTheRuleNoLongerSaysThatTheSkillLagsBehind() throws {
        let section = SkillText.section(try file("plugin/rules/source-of-truth-over-consent.md"), "## 來源可靠度的排序")
        let row = try XCTUnwrap(SkillText.line(in: section, startingWith: "| (c)"), "沒有 (c) 列")
        XCTAssertTrue(row.contains("期刊自己的網站"), row)
        XCTAssertFalse(row.contains("不是現況"), row)
    }

    // spectra-scenario: journal-catalog / The run stops halfway / The reference lists the four states
    func testTheReferenceListsTheFourStates() throws {
        let section = SkillText.section(try reference(), "## 每期的狀態")
        XCTAssertEqual(SkillText.firstColumn(section), ["`read`", "`absent`", "`empty`", "`mismatch`"])
        XCTAssertTrue(section.contains("只有 `read` 與 `absent` 算完成"), "沒有寫哪幾種算完成")
        XCTAssertTrue(section.contains("沒有這一行"), "沒有寫「沒讀到」怎麼認")
    }

    // spectra-scenario: journal-catalog / The tab still shows the previous issue / The reference compares the whole issue heading
    func testTheReferenceComparesTheWholeIssueHeading() throws {
        let text = try reference()
        XCTAssertTrue(SkillText.section(text, "## 逐期讀").contains("不只比卷號"))
        let row = try XCTUnwrap(SkillText.line(in: SkillText.section(text, "## 每期的狀態"), startingWith: "| `read`"))
        XCTAssertTrue(row.contains("卷期標題與清單完全相同"), row)
    }

    // spectra-scenario: journal-catalog / An issue has several pages of contents / The read state needs every page
    func testTheReadStateNeedsEveryPage() throws {
        let row = try XCTUnwrap(SkillText.line(in: SkillText.section(try reference(), "## 每期的狀態"), startingWith: "| `read`"))
        for needle in ["每一頁都讀完", "篇數 0"] { XCTAssertTrue(row.contains(needle), row) }
    }

    // spectra-scenario: journal-catalog / The run stops halfway / The progress file has a fixed place and the trial is done once
    func testTheProgressFileHasAFixedPlaceAndTheTrialIsDoneOnce() throws {
        let text = try reference()
        let list = SkillText.section(text, "## 期別清單")
        for needle in ["~/.cache/akashic-venue-works/<venue-key>/", "讀第一期之前就建好", "含主機"] { XCTAssertTrue(list.contains(needle), "〈期別清單〉缺：\(needle)") }
        XCTAssertTrue(SkillText.section(text, "## 開始前").contains("只在第一次做"))
    }

    // spectra-scenario: journal-catalog / The terms of the website changed / The first step is the present terms
    func testTheFirstStepIsThePresentTerms() throws {
        let start = SkillText.section(try reference(), "## 開始前")
        let first = try XCTUnwrap(SkillText.line(in: start, startingWith: "1. "))
        for needle in ["使用條款", "現在", "停下來問使用者"] { XCTAssertTrue(first.contains(needle), first) }
        XCTAssertTrue(start.contains("第一次開一個新的主機之前，列給使用者確認"))
        XCTAssertFalse(try reference().contains("不設每天的頁數上限"), "這一句沒有依據")
    }

    // spectra-scenario: journal-catalog / Only one side has a DOI / The comparison nominates without a DOI
    func testTheComparisonNominatesWithoutADOI() throws {
        let section = SkillText.section(try reference(), "## 對照")
        for needle in ["沒有 DOI，或只有一邊有 DOI", "不自動配對", "在匯入之前回期刊網站查完"] { XCTAssertTrue(section.contains(needle), "〈對照〉缺：\(needle)") }
        XCTAssertFalse(try file("plugin/skills/akashic-venue-works/references/site-access.md").contains("永遠先試"))
    }

    // spectra-scenario: journal-catalog / A journal has a section called Report / The boundary goes by content
    func testTheBoundaryGoesByContent() throws {
        let section = SkillText.section(try skill(), "## 收錄邊界")
        XCTAssertEqual(SkillText.firstColumn(section).count, 3, "要剛好三類")
        XCTAssertFalse(SkillText.firstColumn(section).contains { $0.contains("Report") }, "`Report` 不該整欄排除")
        for needle in ["依內容分類", "對不上的問使用者，不猜"] { XCTAssertTrue(section.contains(needle), "〈收錄邊界〉缺：\(needle)") }
    }

    // spectra-scenario: journal-catalog / A run over several hundred issues / The reference names the pause and the stop rule
    func testTheReferenceNamesThePauseAndTheStopRule() throws {
        let section = SkillText.section(try reference(), "## 逐期讀")
        for needle in ["--jitter cauchy", "一次一頁", "中止條款"] {
            XCTAssertTrue(section.contains(needle), "〈逐期讀〉缺：\(needle)")
        }
    }

    // spectra-scenario: journal-catalog / The website misprints an author / The skill has a section on checking with the full text
    func testTheSkillChecksFieldsWithTheFullText() throws {
        let section = SkillText.section(try skill(), "## 目錄建好之後：逐篇以全文核對")
        for needle in ["akashic-fetch-fulltext", "Thurstonb", "akashic-verify-work", "checked:fulltext", "不用來決定要不要試"] {
            XCTAssertTrue(section.contains(needle), "〈目錄建好之後：逐篇以全文核對〉缺：\(needle)")
        }
    }
}
