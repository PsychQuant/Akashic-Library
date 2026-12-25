import XCTest
import Foundation

/// #872：2026-12-06 一批 16 篇的站別觀察寫回 `publishers.md`（一節、一站一列），規則表裡已有的五站在觀察欄指到那一節。
/// 這些是模型照著讀的紀錄，這裡只釘住可以機械檢查的事：節在、依日期排、每一站一列而且帶篇數與結果、SAGE 兩篇的差別那一段在；
/// 這一節沒有完整的 DOI、沒有 profile 的名稱（`site-knowledge-goes-back-into-the-plugin` 第 5 條〈不寫的〉）；
/// issue 裡要維護者決定的四點留在 #872，這一節寫明 SKILL 沒有改。
/// PR #916 verify 第 1 輪第 1 到 6 列之後另外釘住：偏離停止規則的兩處寫明碰到哪一條、節首只說「其他讀數」在 #828、
/// 規則表 ScienceDirect 那一句加註日期、再量到的四站寫明與哪一列相同、#872 第 2、4 點的事實、每一列 `take` 的結束碼、沒有具體的文章路徑。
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
        for word in ["profile", "設定檔", "個人"] {
            XCTAssertNil(s.range(of: word, options: .caseInsensitive), "〈2026-12-06 的實測〉寫了 \(word)")
        }
    }

    /// 第 5 條〈不寫的〉：文章網址只寫路徑範本。Statistica Sinica 的路徑由一篇的網址寫成範本，卷、期、篇不寫成數字。
    func testTheSectionHoldsNoConcreteArticlePath() throws {
        let s = try section()
        let pattern = try NSRegularExpression(pattern: "J[0-9]+N[0-9]|A[0-9]+n[0-9]|(vol|num|art)=[0-9]")
        let found = pattern.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range, in: s).map { String(s[$0]) } }
        XCTAssertEqual(found, [], "〈2026-12-06 的實測〉有具體的文章路徑：\(found)")
    }

    /// 每一列第三欄（之後做了什麼）的 `take` 結束碼照 issue：寫反了（0 與 5 對調）要抓得到。
    func testTheTakeResultIsPinnedPerRow() throws {
        let s = try section()
        let expected: [(String, [String], [String])] = [
            ("| Taylor & Francis（`www.tandfonline.com`", ["`take` 仍判頁數吻合，結束碼 0"], ["結束碼 5"]),
            ("| Project Euclid（`projecteuclid.org`", ["`take` 結束碼 0（首頁的 DOI 與頁數）"], ["`take` 結束碼 5"]),
            ("| SpringerLink 的期刊（`link.springer.com`", ["兩篇 `take` 結束碼 0（XMP DOI）", "1987 年的一篇是掃描檔，`take` 結束碼 5"], []),
            ("| SpringerLink 的書（`link.springer.com`", ["`take` 結束碼 5：`title_match` 是 null"], ["`take` 結束碼 0"]),
            ("| Oxford Academic（`academic.oup.com`", ["2023 年那篇 `take` 結束碼 0", "2007、2016 年兩篇結束碼 5"], []),
            ("| ScienceDirect（`www.sciencedirect.com`", ["`take` 結束碼 0（XMP DOI）"], ["`take` 結束碼 5"]),
            ("| Statistica Sinica（`www3.stat.sinica.edu.tw`", ["`take` 結束碼 5"], ["`take` 結束碼 0"]),
            ("| SAGE（`journals.sagepub.com`", ["兩篇的 `take` 都是結束碼 0"], ["`take` 都是結束碼 5"]),
        ]
        for (prefix, present, absent) in expected {
            let row = try XCTUnwrap(SkillText.line(in: s, startingWith: prefix), "沒有 \(prefix)")
            let cells = row.components(separatedBy: "|")  // ["", 站, fetch 的結果, 之後, 觀察, ""]
            let after = cells.count > 3 ? cells[3] : ""
            for needle in present { XCTAssertTrue(after.contains(needle), "\(prefix) 第三欄缺：\(needle)") }
            for needle in absent { XCTAssertFalse(after.contains(needle), "\(prefix) 第三欄不該有：\(needle)") }
        }
    }

    /// plugin 規則第 3 條：量到的事實碰到處置規則時指出是哪一條。這裡釘 Statistica Sinica 與 SAGE 兩處沒有照停止規則停下的，寫明是哪一條、為什麼沒有停（13 篇 `pdf-shown` 的 `unknown` 寫在節首）。
    func testDeviationsFromStopRulesAreNamed() throws {
        let s = try section()
        let row = try XCTUnwrap(SkillText.line(in: s, startingWith: "| Statistica Sinica（`www3.stat.sinica.edu.tw`"))
        for needle in ["落點表第 5 種", "應停下整批", "沒有停", "#828"] {
            XCTAssertTrue(row.contains(needle), "Statistica Sinica 那一列缺：\(needle)")
        }
        let p = try XCTUnwrap(SkillText.paragraph(in: s, startingWith: "**SAGE 兩篇按「Download PDF」之後。**"))
        for needle in ["`rc=142`", "〈人機分工〉停下整批的第 (5) 種", "沒有停下", "#872 第 3 點"] {
            XCTAssertTrue(p.contains(needle), "SAGE 那一段缺：\(needle)")
        }
    }

    /// 節首寫了兩筆對話框讀數，所以只說「其他讀數」在 #828，不說這一節不寫。
    func testTheHeadSaysOnlyOtherReadingsAreIn828() throws {
        let s = try section()
        XCTAssertTrue(s.contains("對話框探測的其他讀數記在 #828"), "節首沒有寫「其他讀數記在 #828」")
        XCTAssertFalse(s.contains("這一節不寫"), "節首仍寫「這一節不寫」")
    }

    /// 規則表 ScienceDirect 那一列的粗體舊句加註 2026-12-06 的兩篇，不刪。
    func testScienceDirectRuleRowDatesItsOldClaim() throws {
        let table = SkillText.section(try publishers(), "## 規則表")
        let row = try XCTUnwrap(SkillText.line(in: table, startingWith: "| ScienceDirect（sciencedirect.com）"))
        XCTAssertTrue(row.contains("**這一站目前沒有自動走得完的路**（2026-12-06 補：那一天兩篇走完了"), "ScienceDirect 那一句沒有加註 2026-12-06")
    }

    /// 第 1 條：再量到已知行為的四站，寫明與哪一天的哪一列相同，而且那一列真的在。
    func testRemeasuredRowsNameTheEarlierRow() throws {
        let text = try publishers()
        let s = try section()
        let refs: [(String, [(String, String)])] = [
            ("| Taylor & Francis（`www.tandfonline.com`", [("2026-11-20 的實測", "| Taylor & Francis")]),
            ("| Project Euclid（`projecteuclid.org`", [("2026-11-10、2026-11-19 的實測", "| Project Euclid")]),
            ("| SpringerLink 的期刊（`link.springer.com`", [("2026-11-21 的實測", "| SpringerLink")]),
            ("| Oxford Academic（`academic.oup.com`", [("2026-11-10、2026-11-19 的實測", "| Oxford Academic"), ("2026-11-20 的實測", "| Oxford Academic")]),
        ]
        for (prefix, targets) in refs {
            let row = try XCTUnwrap(SkillText.line(in: s, startingWith: prefix), "沒有 \(prefix)")
            XCTAssertTrue(row.contains("同一個樣子"), "\(prefix) 沒有寫與哪一列相同")
            for (heading, site) in targets {
                let siteName = site.dropFirst(2)
                XCTAssertTrue(row.contains("〈\(heading)〉") && row.contains("\(siteName) 那"), "\(prefix) 沒有指到〈\(heading)〉\(siteName)")
                let other = SkillText.section(text, "## \(heading)")
                XCTAssertNotNil(SkillText.line(in: other, startingWith: site), "〈\(heading)〉沒有以 \(site) 開頭的一列")
            }
        }
    }

    /// #872 第 2、4 點的事實寫回這一節（SKILL 怎麼改由維護者決定）。
    func testPointsTwoAndFourAreWrittenBackAsFacts() throws {
        let s = try section()
        let start = try XCTUnwrap(SkillText.line(in: s, startingWith: "- **回頭按先前跳過的一篇時找下載檔**"), "沒有第 2 點的事實")
        for needle in ["`.start`", "落點表第 4 種", "`.handover`", "重新 `touch`"] {
            XCTAssertTrue(start.contains(needle), "第 2 點缺：\(needle)")
        }
        let oa = try XCTUnwrap(SkillText.line(in: s, startingWith: "- **第 2 步的 OpenAlex 一次查多個 DOI**"), "沒有第 4 點的事實")
        for needle in ["`/works?filter=doi:<a>|<b>|…", "`%7C`", "`web-read url`", "回來 16 筆", "`works/doi:<DOI>`"] {
            XCTAssertTrue(oa.contains(needle), "第 4 點缺：\(needle)")
        }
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
