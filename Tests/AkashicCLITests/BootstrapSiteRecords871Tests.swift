import XCTest
import Foundation

/// #871：2026-12-06 一批書目建檔量到的站別行為，記進 work-sources.md（來源）與 web-access.md（取得程序）。
/// work-sources.md 依來源或主題分節（`site-knowledge-goes-back-into-the-plugin` 第 1 條），所以七列分在三個小節、各帶日期：
/// Crossref 的三列在〈Crossref — 書目的主力〉底下，OpenLibrary 的兩列與版次、JMLR 與 JSTOR 的兩列在〈補回缺的 DOI〉底下，
/// 建檔依據存成 source（第 5 項）在〈反向驗證（寫入前必做）〉。
/// 中止條款要不要分出「API 自己的驗證失敗」（第 1 項）、要不要多一個讀 `citation_*` meta 的固定運算式（第 4 項）、
/// 建檔依據的 source 不要用 `--add-source` 連要不要寫進 SKILL（第 5 項）都還開著，這裡釘住每一處寫明交給維護者。
/// 第 5 條〈不寫的〉：沒有完整的 DOI、沒有 profile。
final class BootstrapSiteRecords871Tests: XCTestCase {
    private func text(_ relative: String) throws -> String {
        var dir = URL(fileURLWithPath: #filePath)
        for _ in 0..<10 {
            dir.deleteLastPathComponent()
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("Package.swift").path) {
                return try String(contentsOf: dir.appendingPathComponent(relative), encoding: .utf8)
            }
        }
        throw XCTSkip("找不到 repo root")
    }

    private func workSources() throws -> String { try text("plugin/skills/akashic-bootstrap/references/work-sources.md") }
    private func webAccess() throws -> String { try text("plugin/skills/akashic-bootstrap/references/web-access.md") }

    private static let crossrefHeading = "### `select` 與書的 `edition-number`（2026-12-06"
    private static let bookHeading = "### 書：OpenLibrary 的端點與版次（2026-12-06"
    private static let pagesHeading = "### Crossref 沒有記錄時讀頁面：JMLR、JSTOR（2026-12-06"

    /// `parent` 那一節底下以 `heading` 開頭的小節（找不到就是空字串）。
    private func subsection(_ parent: String, _ heading: String) throws -> String {
        let s = SkillText.section(SkillText.section(try workSources(), parent), heading)
        XCTAssertFalse(s.isEmpty, "work-sources.md 的〈\(parent)〉底下沒有 \(heading)")
        return s
    }

    private func rows(_ s: String) -> [String] { s.split(separator: "\n").map(String.init).filter { $0.hasPrefix("| `") } }

    /// issue 的表七列分在三個小節，每一個小節都在講那個來源或主題的節底下、標題帶日期；沒有另一個以日期為名的總節。
    func testTheSevenMeasurementsSitUnderTheirSourceSections() throws {
        let crossref = try subsection("## Crossref — 書目的主力", Self.crossrefHeading)
        let book = try subsection("## 補回缺的 DOI", Self.bookHeading)
        let pages = try subsection("## 補回缺的 DOI", Self.pagesHeading)
        let (c, b, p) = (rows(crossref), rows(book), rows(pages))
        XCTAssertEqual(c.count, 3, "Crossref 那一小節應有三列：\(c)")
        XCTAssertEqual(b.count, 2, "OpenLibrary 那一小節應有兩列：\(b)")
        XCTAssertEqual(p.count, 2, "JMLR、JSTOR 那一小節應有兩列：\(p)")
        XCTAssertTrue(c.allSatisfy { $0.hasPrefix("| `api.crossref.org`") }, "\(c)")
        XCTAssertTrue(b.allSatisfy { $0.hasPrefix("| `openlibrary.org`") }, "\(b)")
        XCTAssertTrue(p.contains { $0.hasPrefix("| `jmlr.org`") } && p.contains { $0.hasPrefix("| `www.jstor.org`") }, "\(p)")
        for (rowsText, needles) in [
            (c.joined(separator: "\n"), ["select-not-available", "`edition-number`", "HTTP 400", "`work-list`", "`/works/<DOI>`"]),
            (b.joined(separator: "\n"), ["`/api/books?bibkeys=ISBN:<a>,ISBN:<b>&format=json&jscmd=data`", "`/isbn/<ISBN-13>.json`", "`edition_name`"]),
            (p.joined(separator: "\n"), ["`/papers/v<卷>/<id>.html`", "`meta[name=\"citation_journal_title\"]`", "`/stable/<id>`"]),
        ] {
            for needle in needles { XCTAssertTrue(rowsText.contains(needle), "表缺：\(needle)") }
        }
        let headings = try workSources().split(separator: "\n").filter { $0.hasPrefix("## 2026-") }
        XCTAssertEqual(headings, [], "work-sources.md 還有以日期為名的總節：\(headings)")
    }

    /// 第 2 項：OpenLibrary 的兩個端點寫成範本（〈開哪個網址〉第 1 種「本檔與各 skill 寫的端點」），寫明現在照那一種可以開、
    /// 擋住的只剩〈插值前先驗形狀〉沒有 ISBN 的一列；ISBN 那一列指到這一小節。
    func testOpenLibraryEndpointsAreWritten() throws {
        let s = try subsection("## 補回缺的 DOI", Self.bookHeading)
        XCTAssertTrue(s.contains("https://openlibrary.org/api/books?bibkeys=ISBN:<ISBN>&format=json&jscmd=data"), "沒有 OpenLibrary 的 books 端點範本")
        XCTAssertTrue(s.contains("https://openlibrary.org/isbn/<ISBN-13>.json"), "沒有 OpenLibrary 的 isbn 端點範本（帶的是 ISBN-13）")
        XCTAssertFalse(s.contains("/isbn/<ISBN>.json"), "isbn 端點的範本應寫 <ISBN-13>：ISBN-10 沒有量過")
        let after = try XCTUnwrap(SkillText.paragraph(in: s, startingWith: "第一個可以一次帶多個號"), "沒有端點之後那一段")
        XCTAssertTrue(after.contains("〈開哪個網址〉第 1 種") && after.contains("沒有 ISBN 的一列") && after.contains("由維護者決定"), after)
        let isbnRow = try XCTUnwrap(SkillText.line(in: try workSources(), startingWith: "| ISBN |"))
        XCTAssertTrue(isbnRow.contains("〈書：OpenLibrary 的端點與版次〉") && isbnRow.contains("2026-12-06"), "ISBN 那一列沒有指到端點與版次的紀錄：\(isbnRow)")
    }

    /// 第 1、3、4、5 項：400 與 JMLR 的問題交給維護者；版次這一批只在出版商頁讀到；建檔依據的 source 那一段標明是 #871 的推斷。
    func testEditionJmlrAndAddSourceRecordsLeaveTheQuestionsOpen() throws {
        let crossref = try subsection("## Crossref — 書目的主力", Self.crossrefHeading)
        let p400 = try XCTUnwrap(SkillText.paragraph(in: crossref, startingWith: "**400（第 1 項）**"), "沒有 400 那一段")
        XCTAssertTrue(p400.contains("由維護者決定"), p400)
        let book = try subsection("## 補回缺的 DOI", Self.bookHeading)
        let edition = try XCTUnwrap(SkillText.paragraph(in: book, startingWith: "**書的版次（第 3 項）**"), "沒有版次那一段")
        XCTAssertTrue(edition.contains("second edition") && edition.contains("出版商頁"), edition)
        let pages = try subsection("## 補回缺的 DOI", Self.pagesHeading)
        let jmlr = try XCTUnwrap(SkillText.paragraph(in: pages, startingWith: "**JMLR 的刊名（第 4 項）**"), "沒有 JMLR 那一段")
        XCTAssertTrue(jmlr.contains("`citation_journal_title`") && jmlr.contains("由維護者決定"), jmlr)
        let verify = SkillText.section(try workSources(), "### 反向驗證（寫入前必做）")
        let src = try XCTUnwrap(SkillText.paragraph(in: verify, startingWith: "**建檔依據存成 source（第 5 項；2026-12-06"), "〈反向驗證〉沒有 `--add-source` 那一段")
        XCTAssertTrue(src.contains("`--add-source`") && src.contains("由維護者決定") && src.contains("SKILL 沒有改"), src)
        XCTAssertTrue(src.contains("（#871 的回報這樣推斷；fetch-fulltext 怎麼判沒有查）"), "「連了會讓 fetch-fulltext 以為已有副本」沒有標明是推斷：\(src)")
    }

    /// 第 1 項：web-access.md 的中止條款在「其他非 200」那一條旁記下這次的 400，判法沒有改；第 4 項在運算式那一節記一句。兩句都指到 work-sources.md 的小節。
    func testWebAccessNotesPointToTheRecordsWithoutChangingTheRules() throws {
        let stop = SkillText.section(try webAccess(), "## 中止條款")
        let note = try XCTUnwrap(SkillText.line(in: stop, containing: "#871"), "中止條款沒有 #871 的紀錄")
        XCTAssertTrue(note.contains("select-not-available") && note.contains("由維護者決定") && note.contains("判法沒有改"), note)
        XCTAssertTrue(note.contains("〈`select` 與書的 `edition-number`〉"), note)
        let expr = SkillText.section(try webAccess(), "### 讀頁面文字用的運算式與檢查")
        let line = try XCTUnwrap(SkillText.line(in: expr, containing: "#871"), "運算式那一節沒有 #871 的紀錄")
        XCTAssertTrue(line.contains("citation_journal_title") && line.contains("由維護者決定"), line)
        XCTAssertTrue(line.contains("〈Crossref 沒有記錄時讀頁面：JMLR、JSTOR〉"), line)
    }

    /// 第 5 條〈不寫的〉：這三個小節與第 5 項那一段沒有完整的 DOI、沒有 profile。
    func testTheRecordsHoldNoCompleteDOIAndNoProfile() throws {
        let verify = SkillText.section(try workSources(), "### 反向驗證（寫入前必做）")
        let src = try XCTUnwrap(SkillText.paragraph(in: verify, startingWith: "**建檔依據存成 source（第 5 項；2026-12-06"))
        let parts = [try subsection("## Crossref — 書目的主力", Self.crossrefHeading),
                     try subsection("## 補回缺的 DOI", Self.bookHeading),
                     try subsection("## 補回缺的 DOI", Self.pagesHeading), src]
        let pattern = try NSRegularExpression(pattern: "10\\.[0-9]{4,9}/[^\\s`<…|）)，、]+")
        for s in parts {
            let found = pattern.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range, in: s).map { String(s[$0]) } }
            XCTAssertEqual(found, [], "有完整的 DOI：\(found)")
            XCTAssertFalse(s.contains("profile"), "#871 的紀錄寫了 profile")
        }
    }

    /// 三個小節的前言照 #871 原本的說法（當天、safari-browser v2.9.0 的頁內 fetch 或 DOM 讀取；issue 寫的 profile 照第 5 條不寫），
    /// 不寫「照 web-access.md 量到的」：當時那份檔沒有 OpenLibrary 的端點，400 之後照中止條款應該停（PR #917 verify 第 1 輪第 6 列）。
    func testThePreamblesUseTheIssuesWording() throws {
        let doc = try text("plugin/skills/akashic-bootstrap/references/work-sources.md")
        XCTAssertFalse(doc.contains("照 [web-access.md](web-access.md) 經 safari-browser"), "前言仍寫照 web-access.md 量到的")
        let fetch = "量到的（#871）：當天、經 safari-browser v2.9.0 的頁內 fetch。"
        let dom = "量到的（#871）：當天、經 safari-browser v2.9.0 的 DOM 讀取。"
        XCTAssertEqual(doc.components(separatedBy: fetch).count - 1, 2, "頁內 fetch 的前言應該有兩處")
        XCTAssertEqual(doc.components(separatedBy: dom).count - 1, 1, "DOM 讀取的前言應該有一處")
    }
}
