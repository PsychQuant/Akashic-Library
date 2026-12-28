import XCTest
import Foundation

/// #724：來源可靠度依問題類型排序，寫在 `source-of-truth-over-consent` 的〈來源可靠度的排序〉。
final class SourceReliabilityOrderTests: XCTestCase {
    private func section() throws -> String {
        var dir = URL(fileURLWithPath: #filePath)
        for _ in 0..<10 {
            dir.deleteLastPathComponent()
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("Package.swift").path) {
                let rule = dir.appendingPathComponent("plugin/rules/source-of-truth-over-consent.md")
                return SkillText.section(try String(contentsOf: rule, encoding: .utf8), "## 來源可靠度的排序")
            }
        }
        throw XCTSkip("找不到 repo root")
    }

    private func assertContains(_ text: String, _ needles: [String], _ place: String,
                                file: StaticString = #filePath, line: UInt = #line) {
        for needle in needles {
            XCTAssertTrue(text.contains(needle), "\(place) 缺：\(needle)", file: file, line: line)
        }
    }

    // spectra-scenario: source-reliability-order / A skill picks a source / The table has four questions with their bases
    func testTheTableHasFourQuestionsWithTheirBases() throws {
        let rows = try section().split(separator: "\n").map(String.init).filter { $0.hasPrefix("| (") }
        let bases = [("(a)", "原典"), ("(b)", "作者歸屬的兩種狀態"), ("(c)", "期刊自己的網站"), ("(d)", "原文")]
        XCTAssertEqual(rows.count, bases.count, "要剛好四類問題")
        for (row, (label, basis)) in zip(rows, bases) {
            XCTAssertTrue(row.hasPrefix("| \(label)"), "順序不對：\(row)")
            assertContains(row, [basis], label)
        }
    }

    // spectra-scenario: source-reliability-order / A search on Google Scholar returns nothing / The section states both limits
    func testCrawledAggregatorsOnlyFindCandidates() throws {
        let line = try XCTUnwrap(SkillText.line(in: try section(), startingWith: "- **爬蟲聚合**"), "沒有寫爬蟲聚合的那一點")
        assertContains(line, ["Google Scholar", "Semantic Scholar", "只用來找候選", "查無"], "爬蟲聚合")
    }

    // spectra-scenario: source-reliability-order / A novelty check is reported / The section lists the four parts of the coverage
    func testANoResultStatementCarriesItsCoverage() throws {
        let line = try XCTUnwrap(SkillText.line(in: try section(), containing: "覆蓋範圍"), "沒有寫覆蓋範圍")
        assertContains(line, ["查了哪些資料庫", "日期", "檢索式", "沒查"], "覆蓋範圍")
    }

    // spectra-scenario: source-reliability-order / A novelty check is reported / The section says that the number of sources is not the amount of evidence
    func testTheNumberOfSourcesIsNotTheAmountOfEvidence() throws {
        assertContains(try section(), ["來源數量不等於證據數量", "2026-08-21"], "〈來源可靠度的排序〉")
    }
}
