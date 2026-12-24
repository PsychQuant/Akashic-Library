import XCTest
import Foundation

/// #872：2026-12-06 一批 16 篇的站別觀察寫回 `publishers.md`（一節、一站一列），規則表裡已有的五站在觀察欄指到那一節。
/// 這些是模型照著讀的紀錄，這裡只釘住可以機械檢查的事：節在、依日期排、每一站一列而且帶篇數與結果、SAGE 兩篇的差別那一段在；
/// 這一節沒有完整的 DOI、沒有 profile 的名稱（`site-knowledge-goes-back-into-the-plugin` 第 5 條〈不寫的〉）；
/// issue 裡要維護者決定的四點留在 #872，這一節寫明 SKILL 沒有改。
final class PublishersDecember6ObservationsTests: XCTestCase {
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

    private func section() throws -> String {
        let s = SkillText.section(try publishers(), "## 2026-12-06 的實測")
        XCTAssertFalse(s.isEmpty, "publishers.md 沒有〈2026-12-06 的實測〉一節")
        return s
    }

    private func assertRow(_ section: String, startingWith prefix: String, _ needles: [String],
                           file: StaticString = #filePath, line: UInt = #line) {
        guard let row = SkillText.line(in: section, startingWith: prefix) else {
            XCTFail("〈2026-12-06 的實測〉沒有以 \(prefix) 開頭的一列", file: file, line: line)
            return
        }
        for needle in needles {
            XCTAssertTrue(row.contains(needle), "\(prefix) 那一列缺：\(needle)", file: file, line: line)
        }
    }

    /// issue 的站別表八列，各帶主機、DOI 前綴、`fetch` 的結果與篇數。
    func testTheSectionHasOneRowPerSiteFromTheIssue() throws {
        let s = try section()
        assertRow(s, startingWith: "| Taylor & Francis（`www.tandfonline.com`", ["`10.1198/…`", "`pdf-shown`", "封面頁", "1 篇成功"])
        assertRow(s, startingWith: "| Project Euclid（`projecteuclid.org`", ["`10.1214/…`", "`pdf-shown`", "3 篇成功"])
        assertRow(s, startingWith: "| SpringerLink 的期刊（`link.springer.com`", ["`10.1007/…`", "`/content/pdf/<DOI>.pdf`", "1987", "3 篇成功"])
        assertRow(s, startingWith: "| SpringerLink 的書（`link.springer.com`", ["`10.1007/b…`", "`/book/<DOI>`", "432 頁", "ISBN", "#872 的第 1 點", "沒有確認"])
        assertRow(s, startingWith: "| Oxford Academic（`academic.oup.com`", ["`10.1093/…`", "`10.1111/…`", "`watermark02.silverchair.com/<檔名>.pdf`", "3 篇成功"])
        assertRow(s, startingWith: "| ScienceDirect（`www.sciencedirect.com`", ["`10.1016/…`", "`by=position`", "Preparing your download", "2 篇成功"])
        assertRow(s, startingWith: "| Statistica Sinica（`www3.stat.sinica.edu.tw`", ["`10.5705/…`", "結束碼 3", "`../../password.asp?vol=<卷>&num=<期>&art=<篇>`",
                                                                                     "沒有出現密碼頁", "`url-changed=true dialog=unknown`", "1 篇成功"])
        assertRow(s, startingWith: "| SAGE（`journals.sagepub.com`", ["`10.1177/…`", "`points off-site`", "`/doi/reader/<DOI>`", "`/doi/epub/<DOI>`",
                                                                     "`/doi/pdf/<DOI>?download=true`", "4 次嘗試", "2 篇成功"])
    }

    /// SAGE「Download PDF」按了之後兩篇不同的那一段（含 `get text` 的 `rc=142`）。
    func testTheSageParagraphRecordsBothClicks() throws {
        let p = try XCTUnwrap(SkillText.paragraph(in: try section(), startingWith: "**SAGE 兩篇按「Download PDF」之後。**"), "沒有 SAGE 兩篇的那一段")
        for needle in ["`url-changed=false … dialog=clear`", "`url-changed=true`", "結束碼 2", "`rc=142`", "沒有查"] {
            XCTAssertTrue(p.contains(needle), "SAGE 那一段缺：\(needle)")
        }
    }

    /// issue 的四點（書的確認、回頭找下載檔、`rc=142`、OpenAlex 一次查多個）由維護者決定：這一節寫明 SKILL 沒有改。
    func testTheFourSkillPointsAreLeftToTheMaintainer() throws {
        let p = try XCTUnwrap(SkillText.paragraph(in: try section(), startingWith: "**這一批另外回報了四處"), "沒有交給維護者的那一段")
        XCTAssertTrue(p.contains("由維護者決定") && p.contains("#872") && p.contains("SKILL 沒有改"), p)
    }

    /// 實測節依日期排：2026-12-06 在 2026-11-22 之後、2026-12-07 之前。
    func testTheSectionIsInDateOrder() throws {
        let text = try publishers()
        let offsets = try ["## 2026-11-22 的實測", "## 2026-12-06 的實測", "## 2026-12-07 的實測"].map { h -> String.Index in
            try XCTUnwrap(text.range(of: h)?.lowerBound, "publishers.md 沒有 \(h)")
        }
        XCTAssertEqual(offsets, offsets.sorted(), "實測節沒有依日期排")
    }

    /// 第 5 條〈不寫的〉：完整的 DOI 不寫（寫成 `<DOI>` 的範本或前綴），profile 的名稱不寫。
    func testTheSectionHoldsNoCompleteDOIAndNoProfileName() throws {
        let s = try section()
        let pattern = try NSRegularExpression(pattern: "10\\.[0-9]{4,9}/[^\\s`<…|）)，、]+")
        let found = pattern.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { m -> String? in
            guard let r = Range(m.range, in: s) else { return nil }
            return r.upperBound < s.endIndex && s[r.upperBound] == "…" ? nil : String(s[r])
        }
        XCTAssertEqual(found, [], "〈2026-12-06 的實測〉有完整的 DOI：\(found)")
        XCTAssertFalse(s.contains("profile"), "〈2026-12-06 的實測〉寫了 profile")
    }

    /// 第 1 條：再量到的站，規則表那一站的列在觀察欄加一句指到那一節。
    func testRuleTableRowsPointToTheSection() throws {
        let table = SkillText.section(try publishers(), "## 規則表")
        for prefix in ["| Taylor & Francis（tandfonline.com）", "| SAGE（journals.sagepub.com）", "| Oxford Academic（academic.oup.com）",
                       "| Springer（link.springer.com）", "| ScienceDirect（sciencedirect.com）"] {
            let row = try XCTUnwrap(SkillText.line(in: table, startingWith: prefix), "規則表沒有 \(prefix)")
            XCTAssertTrue(row.contains("〈2026-12-06 的實測〉"), "\(prefix) 那一列沒有指到〈2026-12-06 的實測〉")
        }
    }
}
