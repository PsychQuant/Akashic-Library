import XCTest
import Foundation

/// #852、#866、#845、#853 第 1 項：2026-12-02、12-04、12-05 的站別實測寫回 `publishers.md`，以及 SKILL「同一個 DOI 前綴當成同一個站」
/// 那兩句的例外註。這些是模型照著讀的紀錄，這裡只釘住可以機械檢查的事：每一節在、每一站一列、列裡寫了 issue 號；檔裡沒有完整的 DOI
/// （`site-knowledge-goes-back-into-the-plugin` 第 5 條〈不寫的〉：寫成 `<DOI>` 的範本或 DOI 前綴）；SKILL 兩處都指到例外、而且說判法沒有改。
final class PublishersDatedObservationsTests: XCTestCase {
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

    private func publishers() throws -> String {
        try file("plugin/skills/akashic-fetch-fulltext/references/publishers.md")
    }

    private func skill() throws -> String { try file("plugin/skills/akashic-fetch-fulltext/SKILL.md") }

    private func dated(_ heading: String) throws -> String {
        let section = SkillText.section(try publishers(), heading)
        XCTAssertFalse(section.isEmpty, "publishers.md 沒有〈\(heading.dropFirst(3))〉一節")
        return section
    }

    private func assertRow(_ section: String, startingWith prefix: String, _ needles: [String], _ place: String,
                           file: StaticString = #filePath, line: UInt = #line) {
        guard let row = SkillText.line(in: section, startingWith: prefix) else {
            XCTFail("\(place) 沒有以 \(prefix) 開頭的一列", file: file, line: line)
            return
        }
        for needle in needles {
            XCTAssertTrue(row.contains(needle), "\(place) 那一列缺：\(needle)", file: file, line: line)
        }
    }

    /// #852 與 #845 同一天：一節、四列（arXiv 一篇，T&F、SAGE、SIAM 各一篇），每一列寫明是哪一張 issue 的。
    func testTheDecember2SectionHasOneRowPerSite() throws {
        let s = try dated("## 2026-12-02 的實測")
        assertRow(s, startingWith: "| arXiv（`arxiv.org`", ["#852", "`pdf-shown`", "`dialog=unknown`", "#853 的第 2 項"], "arXiv")
        assertRow(s, startingWith: "| Taylor & Francis（`www.tandfonline.com`", ["#845", "結束碼 3", "<機構>"], "Taylor & Francis")
        assertRow(s, startingWith: "| SAGE（`journals.sagepub.com`", ["#845", "`html-page`", "`www.google.com/search`"], "SAGE")
        assertRow(s, startingWith: "| SIAM（`epubs.siam.org`", ["#845", "`html-page`", "green OA"], "SIAM")
        let gap = try XCTUnwrap(SkillText.paragraph(in: s, startingWith: "**SAGE 這一篇碰到起點那一段的一條規則**"), "沒有 SAGE 流程缺口那一段")
        XCTAssertTrue(gap.contains("交給維護者") && gap.contains("流程沒有改"), "SAGE 那一段要寫明交給維護者、流程沒有改")
    }

    /// #853 第 1 項：Cambridge Core 上開放取用的一篇，與 2026-11-20 那三篇（沒有權限、`tab-unchanged`）分開記。
    func testTheDecember4SectionRecordsTheOpenAccessPsychometrikaArticle() throws {
        let s = try dated("## 2026-12-04 的實測")
        assertRow(s, startingWith: "| Cambridge Core（`www.cambridge.org`", ["Psychometrika 2023", "`10.1007/s11336-…`", "`pdf-shown`", "CC BY 4.0"],
                  "Cambridge Core")
        XCTAssertNotNil(SkillText.paragraph(in: s, startingWith: "**與〈2026-11-20 的實測〉Cambridge Core 那一列不同**"),
                        "沒有與 2026-11-20 那一列對照的一段")
    }

    /// #866：Oxford Academic 沒有權限的一篇，`html-page`、分頁仍在摘要頁。
    func testTheDecember5SectionRecordsTheOxfordAcademicAbstractPage() throws {
        let s = try dated("## 2026-12-05 的實測")
        assertRow(s, startingWith: "| Oxford Academic（`academic.oup.com`", ["Biometrika 2014", "`html-page`", "`/article-abstract/…`", "落點表第 7 種"],
                  "Oxford Academic")
    }

    /// 新的三節排在 2026-11-22 與 2026-12-07 兩節之間（實測節依日期排）。
    func testTheNewSectionsAreInDateOrder() throws {
        let text = try publishers()
        let headings = ["## 2026-11-22 的實測", "## 2026-12-02 的實測", "## 2026-12-04 的實測", "## 2026-12-05 的實測", "## 2026-12-07 的實測"]
        let offsets = try headings.map { h -> String.Index in
            try XCTUnwrap(text.range(of: h)?.lowerBound, "publishers.md 沒有 \(h)")
        }
        XCTAssertEqual(offsets, offsets.sorted(), "實測節沒有依日期排")
    }

    /// 第 5 條〈不寫的〉：文章的完整 DOI 不寫，寫成 `<DOI>` 的範本或前綴（`10.1007/…`、`10.1007/s11336-…`）。#853 的正文有完整的 DOI，
    /// 這一條擋住照抄。判法：`10.<登記碼>/` 之後有字、而且後面沒有接 `…` 的，就是完整的 DOI。
    func testPublishersHoldsNoCompleteDOI() throws {
        let text = try publishers()
        let pattern = try NSRegularExpression(pattern: "10\\.[0-9]{4,9}/[^\\s`<…|）)，、]+")
        let found = pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { m -> String? in
            guard let r = Range(m.range, in: text) else { return nil }
            return r.upperBound < text.endIndex && text[r.upperBound] == "…" ? nil : String(text[r])
        }
        XCTAssertEqual(found, [], "publishers.md 有完整的 DOI（第 5 條〈不寫的〉）：\(found)")
    }

    /// #853 第 1 項：SKILL 的兩處「同一個 DOI 前綴當成同一個站」都指到量到過的例外，而且不改判法。
    func testBothSamePrefixSentencesNoteThePsychometrikaException() throws {
        let skill = try skill()
        let stop = SkillText.section(skill, "## 中止條款")
        XCTAssertTrue(stop.contains("量到過不成立的例子"), "〈中止條款〉沒有記同前綴的例外")
        XCTAssertTrue(stop.contains("Psychometrika 的 DOI（前綴 `10.1007`）經 `doi.org` 落在 `www.cambridge.org`"), "〈中止條款〉的例外缺主機")
        XCTAssertTrue(stop.contains("判法沒有改"), "〈中止條款〉的例外要說判法沒有改")
        let cap = SkillText.section(skill, "## 每站每天 10 次嘗試")
        XCTAssertTrue(cap.contains("不成立的例子見〈中止條款〉等人驗證的第一點"), "〈每站每天 10 次嘗試〉沒有指到例外")
    }
}
