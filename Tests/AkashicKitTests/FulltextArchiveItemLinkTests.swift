import XCTest
import JavaScriptCore
@testable import AkashicSkillTools

/// Internet Archive 的 item 頁（`https://archive.org/details/<item>`）同時列出影像版 PDF 與帶文字層的 `_text.pdf`，影像版在前。
/// `FulltextFetch.linkJS` 在這種頁面先選 `_text.pdf`；其他頁面的順序不變（#894，使用者 2026-12-17 選的做法 A）。
/// 做法同 `FulltextJavaScriptTests`：JavaScriptCore 沒有 DOM，所以在假的 `document` 與 `location` 上執行那一段 JS。
final class FulltextArchiveItemLinkTests: XCTestCase {
    /// 在位址 `page`、依序有 `links` 這幾個 `<a href>` 的頁面上執行 `linkJS`（`meta` 不是 nil 時頁面另有 `citation_pdf_url`）。
    /// 每個連結像瀏覽器的 `<a>` 一樣帶 `href`、`hostname`、`pathname`（不含查詢字串與片段）；假的 `querySelector` 認
    /// `linkJS` 用得到的屬性選擇器（`a[href$="…"]`、`a[href*="…"]`、`meta[name=citation_pdf_url]`），`querySelectorAll('a[href]')`
    /// 回全部連結；`form` 不是 nil 時頁面另有下載表單。連結也帶 `protocol`、`port`；以 `/` 開頭的連結是相對連結，`a.href` 是以頁面主機
    /// 解析後的網址，屬性選擇器比對的仍是原字串。
    /// `links` 放在 DOWNLOAD OPTIONS 區（`section.item-download-options`）裡，`outside` 放在那一區之外（例如上傳者寫的描述），
    /// 兩者都在整頁 `a[href]` 裡，`outside` 在前；`noSection` 為真時頁面沒有那一區（`links` 仍在整頁裡）。
    private func link(onPage page: String, links: [String], outside: [String] = [], noSection: Bool = false,
                      meta: String? = nil, form: String? = nil,
                      file: StaticString = #filePath, line: UInt = #line) throws -> String {
        let context = try XCTUnwrap(JSContext(), file: file, line: line)
        var thrown: String?
        context.exceptionHandler = { _, e in thrown = e?.toString() }
        let url = try XCTUnwrap(URLComponents(string: page), file: file, line: line)
        // 以 `/` 開頭的是相對連結：照瀏覽器以頁面的主機解析，`href` 屬性保留原字串（屬性選擇器比對的是它）。
        let anchor: (String) throws -> [String: String] = { h in
            // 瀏覽器解析後的 a.href 不帶預設埠號（https 的 :443）
            let resolved = (h.hasPrefix("/") ? "https://\(url.host ?? "")" + h : h).replacingOccurrences(of: "https://archive.org:443/", with: "https://archive.org/")
            let c = try XCTUnwrap(URLComponents(string: resolved), file: file, line: line)
            return ["attr": h, "href": resolved, "hostname": c.host ?? "", "pathname": c.percentEncodedPath,
                    "protocol": (c.scheme ?? "") + ":",
                    // 瀏覽器把 https 的 :443 正規化成空字串（預設埠號）
                    "port": c.port.flatMap { $0 == 443 && c.scheme == "https" ? nil : String($0) } ?? ""]
        }
        let inside = try links.map(anchor)
        context.setObject(try outside.map(anchor) + inside, forKeyedSubscript: "LINKS" as NSString)
        context.setObject(noSection ? [] : inside, forKeyedSubscript: "SECTION" as NSString)
        context.setObject(meta ?? "", forKeyedSubscript: "META" as NSString)
        context.setObject(form ?? "", forKeyedSubscript: "FORM" as NSString)
        context.setObject(url.host ?? "", forKeyedSubscript: "HOST" as NSString)
        context.setObject(url.percentEncodedPath, forKeyedSubscript: "PATH" as NSString)
        context.evaluateScript("""
        var location = { hostname: HOST, pathname: PATH, href: 'https://' + HOST + PATH };
        function URL(u, base) { this.href = u; }
        var document = { baseURI: location.href,
          querySelectorAll: function (s) { return s === 'a[href]' ? LINKS : s === 'section.item-download-options a[href]' ? SECTION : []; },
          querySelector: function (s) {
            if (s === 'meta[name=citation_pdf_url]') { return META ? { content: META } : null; }
            if (s === 'form.ft-download-content__form--pdf') { return FORM ? { action: FORM } : null; }
            var m = /^a\\[href(\\$|\\*)="([^"]*)"\\]$/.exec(s);
            if (!m) { return null; }
            for (var i = 0; i < LINKS.length; i++) {
              var h = LINKS[i].attr;
              var hit = m[1] === '$' ? h.slice(-m[2].length) === m[2] : h.indexOf(m[2]) !== -1;
              if (hit) { return LINKS[i]; }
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

    // spec-example: fulltext-archive-item-link / Item page links that are not this item's files
    // spectra-scenario: fulltext-archive-item-link / Only this item's download links are preferred
    // spectra-scenario: fulltext-archive-item-link / Only this item's download links are preferred / Item page links that are not this item's files
    func testOnlyThisItemsDownloadLinksArePreferred() throws {
        // 描述裡別的 item 的 _text.pdf 排在前面：取這個 item 自己的 _text.pdf
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: [
            "https://archive.org/download/other/x_text.pdf", "https://archive.org/download/book1/b.pdf",
            "https://archive.org/download/book1/b_text.pdf"]), "GET https://archive.org/download/book1/b_text.pdf")
        // 這個 item 沒有 _text.pdf：取它自己的影像版，不取別的 item 的 _text.pdf
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: [
            "https://archive.org/download/other/x_text.pdf", "https://archive.org/download/book1/b.pdf"]),
                       "GET https://archive.org/download/book1/b.pdf")
        // item 頁的子路徑；_text.pdf 帶查詢字串
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1/page/n5", links: [
            "https://archive.org/download/book1/b.pdf", "https://archive.org/download/book1/b_text.pdf?x=1"]),
                       "GET https://archive.org/download/book1/b_text.pdf?x=1")
        // www.archive.org
        XCTAssertEqual(try link(onPage: "https://www.archive.org/details/book1", links: [
            "https://www.archive.org/download/book1/b.pdf", "https://www.archive.org/download/book1/b_text.pdf"]),
                       "GET https://www.archive.org/download/book1/b_text.pdf")
        // 相對連結（真的 DOWNLOAD OPTIONS 是這樣寫的）
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: [
            "/download/book1/b.pdf", "/download/book1/b_text.pdf"]), "GET https://archive.org/download/book1/b_text.pdf")
        // http: 的連結不被偏好（同站檢查會拒絕它）
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: [
            "http://archive.org/download/book1/x_text.pdf", "https://archive.org/download/book1/b_text.pdf"]),
                       "GET https://archive.org/download/book1/b_text.pdf")
        // 副檔名分大小寫
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: [
            "https://archive.org/download/book1/B_TEXT.PDF", "https://archive.org/download/book1/b.pdf"]),
                       "GET https://archive.org/download/book1/b.pdf")
        // 非預設埠號不被偏好；:443 是預設埠號，仍可選
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: [
            "https://archive.org:8443/download/book1/x_text.pdf", "https://archive.org/download/book1/b_text.pdf"]),
                       "GET https://archive.org/download/book1/b_text.pdf")
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: [
            "https://archive.org:443/download/book1/b_text.pdf"]),
                       "GET https://archive.org/download/book1/b_text.pdf")
        // 前綴之後含編碼斜線的不收
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: [
            "https://archive.org/download/book1/..%2Fother/x_text.pdf", "https://archive.org/download/book1/b.pdf"]),
                       "GET https://archive.org/download/book1/b.pdf")
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: [
            "https://archive.org/download/book1/..%5Cother/x_text.pdf", "https://archive.org/download/book1/b.pdf"]),
                       "GET https://archive.org/download/book1/b.pdf")
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: [
            "https://archive.org/download/book1/..%2fother/x_text.pdf", "https://archive.org/download/book1/b.pdf"]),
                       "GET https://archive.org/download/book1/b.pdf")
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: [
            "https://archive.org/download/book1/..%252Fother/x_text.pdf", "https://archive.org/download/book1/b.pdf"]),
                       "GET https://archive.org/download/book1/b.pdf")
    }

    // spec-example: fulltext-archive-item-link / Links outside the download section are not chosen
    // spectra-scenario: fulltext-archive-item-link / An item page without its own PDF yields no link / Links outside the download section are not chosen
    func testLinksOutsideTheDownloadSectionAreNotChosen() throws {
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1",
                                links: ["https://archive.org/download/book1/b.pdf"],
                                outside: ["https://archive.org/download/book1/old_text.pdf"]),
                       "GET https://archive.org/download/book1/b.pdf")
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1",
                                links: ["https://archive.org/download/book1/b_text.pdf"], noSection: true), "")
    }

    // spec-example: fulltext-archive-item-link / Item pages that list no PDF of their own
    // spectra-scenario: fulltext-archive-item-link / An item page without its own PDF yields no link
    // spectra-scenario: fulltext-archive-item-link / An item page without its own PDF yields no link / Item pages that list no PDF of their own
    func testAnItemPageWithoutItsOwnPDFYieldsNoLink() throws {
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: ["https://archive.org/download/other/x_text.pdf"]), "")
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: [], meta: "https://archive.org/download/other/x.pdf"), "")
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: ["https://archive.org/download/book1/b.epub"]), "")
    }

    // spec-example: fulltext-archive-item-link / The item preference comes before the form and the meta tag
    // spectra-scenario: fulltext-archive-item-link / Only this item's download links are preferred / The item preference comes before the form and the meta tag
    func testTheItemPreferenceComesBeforeTheFormAndTheMetaTag() throws {
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: [
            "https://archive.org/download/book1/b.pdf", "https://archive.org/download/book1/b_text.pdf"],
                                meta: "https://archive.org/download/book1/b.pdf"),
                       "GET https://archive.org/download/book1/b_text.pdf")
        // 頁面另有下載表單：item 的偏好仍在表單之前
        XCTAssertEqual(try link(onPage: "https://archive.org/details/book1", links: [
            "https://archive.org/download/book1/b.pdf", "https://archive.org/download/book1/b_text.pdf"],
                                form: "https://archive.org/form-download"),
                       "GET https://archive.org/download/book1/b_text.pdf")
        // 負對照：同一個 meta 在別的主機的頁面上照原本的順序先被採用
        XCTAssertEqual(try link(onPage: "https://pub.example/details/book1", links: [
            "https://pub.example/download/book1/b_text.pdf"], meta: "https://pub.example/m.pdf"), "GET https://pub.example/m.pdf")
    }

    /// 假頁面的負對照：假的 `querySelector` 真的照順序回第一個符合的連結——否則上面幾支對任何 `linkJS` 都會過。
    func testTheStubPageReturnsTheFirstMatchingLink() throws {
        XCTAssertEqual(try link(onPage: "https://pub.example/a", links: ["https://pub.example/x.html", "https://pub.example/b.pdf", "https://pub.example/c.pdf"]),
                       "GET https://pub.example/b.pdf")
        XCTAssertEqual(try link(onPage: "https://pub.example/a", links: ["https://pub.example/x.html"]), "")
    }

    private func itemSection() throws -> String {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let skill = try String(contentsOf: repo.appendingPathComponent("plugin/skills/akashic-fetch-fulltext/SKILL.md"), encoding: .utf8)
        let start = try XCTUnwrap(skill.range(of: "\n## Internet Archive 的 item 頁"), "SKILL.md 要有〈Internet Archive 的 item 頁〉一節")
        let rest = skill[start.upperBound...]
        let end = rest.range(of: "\n## ", range: rest.index(after: rest.startIndex)..<rest.endIndex)?.lowerBound ?? rest.endIndex
        return String(rest[..<end])
    }

    // spec-example: fulltext-archive-item-link / The work comes before the fetch
    // spectra-scenario: fulltext-archive-item-link / The model is given an item address / The work comes before the fetch
    func testTheWorkComesBeforeTheFetch() throws {
        let section = try itemSection()
        let boot = try XCTUnwrap(section.range(of: "akashic-bootstrap"), "那一節要寫到 akashic-bootstrap")
        let fetch = try XCTUnwrap(section.range(of: "akashic fulltext fetch"), "那一節要寫到 akashic fulltext fetch")
        XCTAssertLessThan(boot.lowerBound, fetch.lowerBound, "先建 work，再 fetch")
        XCTAssertTrue(section.contains("pdf:"), "那一節要叫模型核對 fetch 印的 pdf: 一行")
    }

    // spec-example: fulltext-archive-item-link / The section hands over exit 3 on an item page
    // spectra-scenario: fulltext-archive-item-link / The model is given an item address / The section hands over exit 3 on an item page
    func testTheSectionHandsOverExitThreeOnAnItemPage() throws {
        let section = try itemSection()
        XCTAssertTrue(section.contains("結束碼 3"))
        XCTAssertTrue(section.contains("不走〈一層層按〉"), "item 頁的結束碼 3 交給使用者，不走〈一層層按〉")
    }

    // spec-example: fulltext-archive-item-link / The section stops on a pdf line outside the item
    // spectra-scenario: fulltext-archive-item-link / The model is given an item address / The section stops on a pdf line outside the item
    func testTheSectionStopsOnAPdfLineOutsideTheItem() throws {
        let section = try itemSection()
        XCTAssertTrue(section.contains("attempt:"))
        let bullet = section.split(separator: "\n").first { $0.contains("不在使用者給的網址那個 item 的 `/download/<item>/` 底下") }
        XCTAssertTrue(bullet?.contains("不 save-pdf") ?? false, "pdf: 一行不在這個 item 的路徑底下的那一條要寫不 save-pdf")
    }

    // spec-example: fulltext-archive-item-link / The description names item addresses
    // spectra-scenario: fulltext-archive-item-link / The model is given an item address / The description names item addresses
    func testTheDescriptionNamesItemAddresses() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let skill = try String(contentsOf: repo.appendingPathComponent("plugin/skills/akashic-fetch-fulltext/SKILL.md"), encoding: .utf8)
        let description = try XCTUnwrap(skill.split(separator: "\n").first { $0.hasPrefix("description:") })
        XCTAssertTrue(description.contains("archive.org/details"))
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
