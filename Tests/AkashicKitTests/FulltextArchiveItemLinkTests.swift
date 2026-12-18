import XCTest
import JavaScriptCore
@testable import AkashicSkillTools

/// Internet Archive 的 item 頁（`https://archive.org/details/<item>`）同時列出影像版 PDF 與帶文字層的 `_text.pdf`，影像版在前。
/// `FulltextFetch.linkJS` 在這種頁面先選 `_text.pdf`；其他頁面的順序不變（#894，使用者 2026-12-17 選的做法 A）。
/// 做法同 `FulltextJavaScriptTests`：JavaScriptCore 沒有 DOM，所以在假的 `document` 與 `location` 上執行那一段 JS。
final class FulltextArchiveItemLinkTests: XCTestCase {
    /// 在位址 `page`、依序有 `links` 這幾個 `<a href>` 的頁面上執行 `linkJS`。假的 `querySelector` 只認 `linkJS` 用得到的
    /// 幾種選擇器（`a[href$="…"]`、`a[href*="…"]`），其餘回 null（頁面沒有下載表單、沒有 `citation_pdf_url`）。
    private func link(onPage page: String, links: [String], file: StaticString = #filePath, line: UInt = #line) throws -> String {
        let context = try XCTUnwrap(JSContext(), file: file, line: line)
        var thrown: String?
        context.exceptionHandler = { _, e in thrown = e?.toString() }
        let url = try XCTUnwrap(URLComponents(string: page), file: file, line: line)
        context.setObject(links, forKeyedSubscript: "LINKS" as NSString)
        context.setObject(url.host ?? "", forKeyedSubscript: "HOST" as NSString)
        context.setObject(url.path, forKeyedSubscript: "PATH" as NSString)
        context.evaluateScript("""
        var location = { hostname: HOST, pathname: PATH, href: 'https://' + HOST + PATH };
        var document = { baseURI: location.href,
          querySelector: function (s) {
            var m = /^a\\[href(\\$|\\*)="([^"]*)"\\]$/.exec(s);
            if (!m) { return null; }
            for (var i = 0; i < LINKS.length; i++) {
              var h = LINKS[i];
              var hit = m[1] === '$' ? h.slice(-m[2].length) === m[2] : h.indexOf(m[2]) !== -1;
              if (hit) { return { href: h }; }
            }
            return null;
          } };
        """)
        let answer = context.evaluateScript("'' + (\n\(FulltextFetch.linkJS)\n)")?.toString() ?? ""
        XCTAssertNil(thrown, file: file, line: line)
        return answer
    }

    // spec-example: fulltext-archive-item-link / An item page with both files yields the text-layer PDF
    // spectra-scenario: fulltext-archive-item-link / Item page with both PDF links
    // spectra-scenario: fulltext-archive-item-link / Item page with both PDF links / An item page with both files yields the text-layer PDF
    func testItemPageWithBothFilesYieldsTheTextLayerPDF() throws {
        let answer = try link(onPage: "https://archive.org/details/dli.ernet.17775", links: [
            "https://archive.org/download/dli.ernet.17775/book.pdf",
            "https://archive.org/download/dli.ernet.17775/book_text.pdf",
        ])
        XCTAssertEqual(answer, "GET https://archive.org/download/dli.ernet.17775/book_text.pdf")
    }

    // spec-example: fulltext-archive-item-link / An item page with only the image PDF yields that PDF
    // spectra-scenario: fulltext-archive-item-link / Item page with both PDF links / An item page with only the image PDF yields that PDF
    func testItemPageWithOnlyTheImagePDFYieldsThatPDF() throws {
        let answer = try link(onPage: "https://archive.org/details/someitem", links: ["https://archive.org/download/someitem/book.pdf"])
        XCTAssertEqual(answer, "GET https://archive.org/download/someitem/book.pdf")
    }

    // spec-example: fulltext-archive-item-link / Pages that are not item pages keep the old order
    // spectra-scenario: fulltext-archive-item-link / Item page with both PDF links / Pages that are not item pages keep the old order
    func testPagesThatAreNotItemPagesKeepTheOldOrder() throws {
        // 別的主機，路徑恰好也是 /details/
        XCTAssertEqual(try link(onPage: "https://pub.example/details/x", links: ["https://pub.example/a.pdf", "https://pub.example/a_text.pdf"]),
                       "GET https://pub.example/a.pdf")
        // archive.org 上不是 item 頁的路徑
        XCTAssertEqual(try link(onPage: "https://archive.org/search?query=x", links: ["https://archive.org/a.pdf", "https://archive.org/a_text.pdf"]),
                       "GET https://archive.org/a.pdf")
        // archive.org 的子網域（Wayback Machine）
        XCTAssertEqual(try link(onPage: "https://web.archive.org/details/x", links: ["https://web.archive.org/a.pdf", "https://web.archive.org/a_text.pdf"]),
                       "GET https://web.archive.org/a.pdf")
    }

    /// 假頁面的負對照：假的 `querySelector` 真的照順序回第一個符合的連結——否則上面幾支對任何 `linkJS` 都會過。
    func testTheStubPageReturnsTheFirstMatchingLink() throws {
        XCTAssertEqual(try link(onPage: "https://pub.example/a", links: ["https://pub.example/x.html", "https://pub.example/b.pdf", "https://pub.example/c.pdf"]),
                       "GET https://pub.example/b.pdf")
        XCTAssertEqual(try link(onPage: "https://pub.example/a", links: ["https://pub.example/x.html"]), "")
    }

    // spec-example: fulltext-archive-item-link / The section names the item address, the excluded files and the hand-overs
    // spectra-scenario: fulltext-archive-item-link / The model is given an item address
    // spectra-scenario: fulltext-archive-item-link / The model is given an item address / The section names the item address, the excluded files and the hand-overs
    func testTheSkillSectionNamesTheItemAddressTheExcludedFilesAndTheHandOvers() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let skill = try String(contentsOf: repo.appendingPathComponent("plugin/skills/akashic-fetch-fulltext/SKILL.md"), encoding: .utf8)
        let heading = "## Internet Archive 的 item 頁"
        let start = try XCTUnwrap(skill.range(of: "\n" + heading), "SKILL.md 要有〈Internet Archive 的 item 頁〉一節")
        let rest = skill[start.upperBound...]
        // 一節到下一個同級或更高級的標題為止
        let end = rest.range(of: "\n## ", range: rest.index(after: rest.startIndex)..<rest.endIndex)?.lowerBound ?? rest.endIndex
        let section = String(rest[..<end])
        for needle in ["https://archive.org/details/", "_text.pdf", "akashic web-read url", "/compress/", "akashic-bootstrap", "#872"] {
            XCTAssertTrue(section.contains(needle), "那一節要寫到 \(needle)")
        }
    }
}
