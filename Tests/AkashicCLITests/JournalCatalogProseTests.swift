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
        XCTAssertTrue(section.contains("只是清單上沒列的不算"), "清單沒列不等於網站說沒有")
        XCTAssertTrue(SkillText.section(try skill(), "## 匯入序（全部走既有面——不另寫 importer）").contains("每一期都是 `read` 或 `absent`、兩個資料庫的清單都取完"))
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

    // spectra-scenario: journal-catalog / The run stops halfway / The progress file has a fixed place
    func testTheProgressFileHasAFixedPlace() throws {
        let text = try reference()
        let list = SkillText.section(text, "## 期別清單")
        for needle in ["~/.cache/akashic-venue-works/<venue-key>/", "讀第一期之前就建好", "含主機", "每次重跑先重新取一次清單", "每一頁都讀"] { XCTAssertTrue(list.contains(needle), "〈期別清單〉缺：\(needle)") }
    }

    /// #958：讀取由子命令做，skill 不再要人自己寫腳本；結束碼的表要與程式的七個相同。
    func testTheReadingIsDoneByTheSubcommand() throws {
        let text = try reference()
        for needle in ["akashic journal-toc list", "akashic journal-toc read", "akashic journal-toc check", "akashic journal-toc mark", "akashic journal-toc layout"] {
            XCTAssertTrue(text.contains(needle), "journal-toc.md 缺：\(needle)")
        }
        XCTAssertFalse(text.contains("寫成腳本跑"), "還在教人自己寫腳本")
        XCTAssertEqual(SkillText.firstColumn(SkillText.section(text, "## 逐期讀")), ["0", "1", "2", "3", "4", "5", "64"])
        XCTAssertTrue(try XCTUnwrap(SkillText.paragraph(in: skill(), startingWith: "**篇目（期刊自己的網站）**")).contains("akashic journal-toc"))
    }

    // spectra-scenario: journal-catalog / The terms of the website changed / The present terms are read before the first issue
    func testThePresentTermsAreReadBeforeTheFirstIssue() throws {
        let start = SkillText.section(try reference(), "## 開始前")
        let steps = start.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.first?.isNumber ?? false }
        XCTAssertEqual(steps.map { $0.split(separator: "*", omittingEmptySubsequences: true).dropFirst().first.map(String.init) ?? "" }, ["網站", "使用條款", "主機"])
        guard steps.count == 3 else { return }
        for needle in ["讀第一期之前", "現在", "停下來問使用者"] { XCTAssertTrue(steps[1].contains(needle), steps[1]) }
        XCTAssertTrue(steps[2].contains("落地主機檢查") && steps[2].contains("EXPECT"), steps[2])
        // 開網址的總規則也要放行目錄頁上的連結，不然這份程序照規則做不下去
        let which = SkillText.section(try file("plugin/skills/akashic-bootstrap/references/web-access.md"), "## 開哪個網址")
        XCTAssertTrue(which.contains("只開三種") && which.contains("使用條款，而且與使用者給的「所有卷期」頁在同一個主機上"), which)
        XCTAssertTrue(try file(".claude/rules/web-access-via-safari-browser.md").contains("分頁只開三種"))
        // 三種上限分開寫：目錄頁沒有另訂（使用者 2026-12-28）、網站條款的照條款、全文取檔的不變
        let reading = SkillText.section(try reference(), "## 逐期讀")
        for needle in ["目錄頁沒有另外訂每天的上限", "網站條款有上限時照條款", "全文取檔的上限不變"] { XCTAssertTrue(reading.contains(needle), "〈逐期讀〉缺：\(needle)") }
    }

    // spectra-scenario: journal-catalog / An issue cannot be read / The skill asks for each issue
    func testTheSkillAsksForEachIssueThatCannotBeRead() throws {
        for section in [SkillText.section(try skill(), "## 匯入序（全部走既有面——不另寫 importer）"), SkillText.section(try reference(), "## 存檔")] {
            for needle in ["逐期同意", "為什麼讀不到"] { XCTAssertTrue(section.contains(needle), "缺：\(needle)\n\(section.prefix(300))") }
        }
    }

    // spectra-scenario: journal-catalog / Only one side has a DOI / The comparison nominates without a DOI
    func testTheComparisonNominatesWithoutADOI() throws {
        let section = SkillText.section(try reference(), "## 對照")
        for needle in ["沒有 DOI，或只有一邊有 DOI", "不自動配對", "在匯入之前回期刊網站查完", "total-results", "標題、作者與起始頁"] { XCTAssertTrue(section.contains(needle), "〈對照〉缺：\(needle)") }
        XCTAssertFalse(try file("plugin/skills/akashic-venue-works/references/site-access.md").contains("永遠先試"))
    }

    // spectra-scenario: journal-catalog / The first catalogue read from a website / Both ways to create it take the address of the page of all issues
    func testBothWaysToCreateItTakeTheAddressOfThePageOfAllIssues() throws {
        let text = try skill()
        for needle in ["source:\"<「所有卷期」頁的網址>\"", "--source '<「所有卷期」頁的網址>'"] { XCTAssertTrue(text.contains(needle), "SKILL.md 缺：\(needle)") }
        XCTAssertTrue(SkillText.section(try reference(), "## 存檔").contains("akashic store-source"))
    }

    // spectra-scenario: journal-catalog / A journal has a section called Report / The boundary goes by content
    func testTheBoundaryGoesByContent() throws {
        let section = SkillText.section(try skill(), "## 收錄邊界")
        XCTAssertEqual(SkillText.firstColumn(section).count, 3, "要剛好三類")
        XCTAssertFalse(section.split(separator: "\n").contains { $0.hasPrefix("|") && $0.contains("Report") }, "`Report` 不該整欄排除")
        for needle in ["依內容分類", "對不上的問使用者，不猜"] { XCTAssertTrue(section.contains(needle), "〈收錄邊界〉缺：\(needle)") }
    }

    // spectra-scenario: journal-catalog / A run over several hundred issues / The reference names the pause and the stop rule
    func testTheReferenceNamesThePauseAndTheStopRule() throws {
        let section = SkillText.section(try reference(), "## 逐期讀")
        for needle in ["--jitter cauchy", "一次一頁", "停下這一批，包括等人驗證的那幾種", "再看頁碼"] {
            XCTAssertTrue(section.contains(needle), "〈逐期讀〉缺：\(needle)")
        }
    }

    // spectra-scenario: journal-catalog / The website misprints an author / The skill has a section on checking with the full text
    func testTheSkillChecksFieldsWithTheFullText() throws {
        let section = SkillText.section(try skill(), "## 目錄建好之後：逐篇以全文核對")
        for needle in ["akashic-fetch-fulltext", "Thurstonb", "akashic-verify-work", "checked:fulltext", "不用來決定要不要試", "庫裡存的值"] {
            XCTAssertTrue(section.contains(needle), "〈目錄建好之後：逐篇以全文核對〉缺：\(needle)")
        }
    }
}
