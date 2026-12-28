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

    // spectra-scenario: journal-catalog / The run stops halfway / The reference lists the three states
    func testTheReferenceListsTheThreeStates() throws {
        let section = SkillText.section(try reference(), "## 每期的狀態")
        let states = section.split(separator: "\n").filter { $0.hasPrefix("| `") }.compactMap { row in
            row.split(separator: "|").first?.trimmingCharacters(in: CharacterSet(charactersIn: " `"))
        }
        XCTAssertEqual(states, ["read", "empty", "mismatch"])
        XCTAssertTrue(section.contains("沒有這一行"), "沒有寫「沒讀到」怎麼認")
    }

    // spectra-scenario: journal-catalog / The tab still shows the previous issue / The reference compares the whole issue heading
    func testTheReferenceComparesTheWholeIssueHeading() throws {
        let text = try reference()
        XCTAssertTrue(SkillText.section(text, "## 逐期讀").contains("不只比卷號"))
        let row = try XCTUnwrap(SkillText.line(in: SkillText.section(text, "## 每期的狀態"), startingWith: "| `read`"))
        XCTAssertTrue(row.contains("卷期標題與清單完全相同"), row)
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
        for needle in ["akashic-fetch-fulltext", "Thurstonb"] {
            XCTAssertTrue(section.contains(needle), "〈目錄建好之後：逐篇以全文核對〉缺：\(needle)")
        }
    }
}
