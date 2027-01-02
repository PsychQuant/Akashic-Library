import Foundation
import AkashicCore

/// 從期刊網站的頁面收集原文（#958）：在頁面裡執行的運算式，與讀回來的值。
///
/// 運算式是固定的，版面只以 JSON 字面值放進去（選擇器、屬性名）。它**只收集，不判斷**：標題相不相同、第幾頁、DOI 長什麼樣，都在 Swift 比。
/// 頁首的文字與文章在**同一次求值**裡取回，所以停止訊號檢查的與採用的是同一個畫面。
///
/// 信任的界線同 `WebRead`：運算式在頁面自己的 JS 環境裡求值，頁面能偽造每一個回傳值。所以主機從 Safari 那一側取（`JournalContentsReader`），
/// 這裡的字串一律剔除不可見字元、限長度、限個數。要開的網址另外檢查形狀與主機（`JournalContentsReader.sameSite`）；文章的網址只記下來、不開，所以照原樣存。
struct JournalContentsPage {
    struct Link: Equatable { var url: String; var text: String }
    struct Entry: Equatable { var url: String; var title: String?; var section: String?; var authors: [String]; var pages: String?; var doi: String?; var published: String? }
    struct IssueLink: Equatable { var url: String; var text: String; var group: String }

    /// 頁首文字（標題加內文的前段）
    var text = ""
    var status: Int?
    /// 已經叫這個分頁換頁，而畫面還是舊的那一頁（`JournalContentsReader.go` 留的字）
    var leaving = false
    /// 頁面說自己載完了，與它的內文有多少個 UTF-16 單位（只有讀頁首時才問）
    var ready = false
    var length: Int?
    /// 每一個標題位置找到的文字
    var headings: [[String]] = []
    var entries: [Entry] = []
    var issues: [IssueLink] = []
    var more: [Link] = []
    /// 分頁位置那幾個元素的文字
    var positions: [String] = []

    /// 停止訊號看頁首多少個 UTF-16 單位：與 `web-access.md` 讀頁面的上限同一個數。
    static let headLimit = 3000
    static let maxItems = 5000
    static let maxBytes = 16_000_000

    // MARK: 運算式

    private static let helpers = #"""
      const one = (x, n) => x == null ? null : String(x).replace(/\s+/g, ' ').trim().slice(0, n);
      const all = s => s ? [...document.querySelectorAll(s)].slice(0, MAX) : [];
      const val = (e, f, n) => e ? one(f.attribute ? e.getAttribute(f.attribute) : e.textContent, n) : null;
      const nav = performance.getEntriesByType('navigation')[0];
      const head = () => (document.title + '\n' + (document.body ? document.body.innerText : '')).slice(0, HEAD);
      const links = s => all(s).filter(a => a.href).map(a => ({url: String(a.href).slice(0, 4000), text: one(a.textContent, 100)}));
    """#

    private static func expression(_ config: [String: Any], _ body: String) -> String {
        // JSONSerialization 的輸出是合法的 JavaScript 字面值（ES2019 起含 U+2028／2029）
        let json = (try? JSONSerialization.data(withJSONObject: config, options: [.sortedKeys, .withoutEscapingSlashes])).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        return "((C, HEAD, MAX) => { try {\n\(helpers)\n\(body)\n} catch (e) { return JSON.stringify({error: String(e && e.message).slice(0, 300)}); } })(\(json), \(headLimit), \(maxItems))"
    }

    private static func object(_ f: JournalLayout.Field) -> [String: Any] {
        var o: [String: Any] = [:]
        if let s = f.selector { o["selector"] = s }
        if let a = f.attribute { o["attribute"] = a }
        return o
    }

    /// 只讀頁首：看上一次停下的分頁、或等不到頁面時看它現在顯示什麼。
    static let headExpression = expression([:], "return JSON.stringify({text: head(), status: nav ? nav.responseStatus : null, ready: document.readyState === 'complete', length: document.body ? document.body.innerText.length : 0, leaving: !!window.akashicLeaving});")

    /// 一期的目錄頁。一篇文章的區塊是從它的連結往上走、還沒有碰到別篇文章的最大元素；同一篇有兩個連結（圖與標題）時算一篇。
    /// 只有一篇時沒有別篇擋著，就不越過卷期標題、欄目標題與分頁列：欄位寧可空著，不從頁面別處抓。
    static func issueExpression(_ l: JournalLayout.Issue) -> String {
        var c: [String: Any] = ["headings": l.headings.map { object($0.field) }, "article": l.article]
        for (key, field) in [("title", l.title), ("pages", l.pages), ("doi", l.doi), ("published", l.published), ("position", l.position)] { if let field { c[key] = object(field) } }
        for (key, selector) in [("section", l.section), ("authors", l.authors), ("more", l.more)] { if let selector { c[key] = selector } }
        return expression(c, #"""
          const arts = all(C.article).filter(a => a.href), sections = all(C.section), seen = new Map();
          for (const a of arts) { const o = seen.get(a.href); if (!o || (!one(o.textContent, 9) && one(a.textContent, 9))) seen.set(a.href, a); }
          const edges = seen.size === 1 ? [...sections, ...C.headings.flatMap(h => all(h.selector)), ...all(C.more), ...(C.position ? all(C.position.selector) : [])] : [];
          const block = a => { let e = a; while (e.parentElement && e.parentElement !== document.body && e.parentElement !== document.documentElement
            && [...e.parentElement.querySelectorAll(C.article)].every(x => !x.href || x.href === a.href) && !edges.some(x => e.parentElement.contains(x))) e = e.parentElement; return e; };
          const get = (a, b, f, n) => f ? val(f.selector ? b.querySelector(f.selector) : a, f, n) : null;
          const entries = [...seen.values()].map(a => { const b = block(a);
            const s = sections.filter(h => h.compareDocumentPosition(a) & 4).pop();
            return {url: String(a.href).slice(0, 4000), title: C.title ? get(a, b, C.title, 2000) : one(a.textContent, 2000), section: s ? one(s.textContent, 300) : null,
              authors: C.authors ? [...b.querySelectorAll(C.authors)].slice(0, 500).map(x => one(x.textContent, 300)).filter(Boolean) : [],
              pages: get(a, b, C.pages, 300), doi: get(a, b, C.doi, 500), published: get(a, b, C.published, 300)}; });
          return JSON.stringify({text: head(), status: nav ? nav.responseStatus : null, entries,
            headings: C.headings.map(h => all(h.selector).slice(0, 50).map(e => val(e, h, 1000)).filter(Boolean)),
            more: links(C.more), positions: C.position ? all(C.position.selector).slice(0, 20).map(e => val(e, C.position, 300)).filter(Boolean) : []});
        """#)
    }

    /// 「所有卷期」頁。
    static func indexExpression(_ l: JournalLayout.Index) -> String {
        var c: [String: Any] = ["issue": l.issue]
        if let g = l.group { c["group"] = g }
        if let m = l.more { c["more"] = m }
        return expression(c, #"""
          const groups = all(C.group);
          const issues = all(C.issue).filter(a => a.href).map(a => { const g = groups.filter(x => x !== a && (x.compareDocumentPosition(a) & 4)).pop();
            return {url: String(a.href).slice(0, 4000), text: one(a.textContent, 1000), group: g ? one(g.textContent, 300) : ''}; });
          return JSON.stringify({text: head(), status: nav ? nav.responseStatus : null, issues, more: links(C.more)});
        """#)
    }

    // MARK: 讀回

    enum ReadProblem: Error, Equatable {
        /// 讀回的東西不能用：斷掉、不是 JSON、太大
        case unusable(String)
        /// 瀏覽器不認得版面的選擇器
        case layout(String)
    }

    /// 頁面交回的 JSON → 值。字串剔除不可見字元、空白折成一個。
    static func parse(_ raw: String) throws -> JournalContentsPage {
        guard raw.utf8.count <= maxBytes else { throw ReadProblem.unusable("the page returned more than \(maxBytes) bytes") }
        guard let o = try? PyJSONParser.parse(Data(raw.utf8), loneSurrogates: .drop) as? [String: Any] else { throw ReadProblem.unusable("what came back is not JSON") }
        if let message = o["error"] as? String { throw ReadProblem.layout(clean(message, 300)) }
        guard let text = o["text"] as? String else { throw ReadProblem.unusable("what came back has no text") }
        var page = JournalContentsPage()
        page.text = WebRead.clean(text, limit: headLimit).text
        page.status = (o["status"] as? Int).flatMap { $0 > 0 ? $0 : nil }
        page.leaving = o["leaving"] as? Bool ?? false
        page.ready = o["ready"] as? Bool ?? false
        page.length = o["length"] as? Int
        page.headings = (o["headings"] as? [Any] ?? []).map { ($0 as? [Any] ?? []).compactMap { string($0, 1000) } }
        page.positions = (o["positions"] as? [Any] ?? []).compactMap { string($0, 300) }
        page.more = rows(o["more"]).compactMap { r in string(r["url"], 4000).map { Link(url: $0, text: string(r["text"], 100) ?? "") } }
        page.issues = rows(o["issues"]).compactMap { r in
            string(r["url"], 4000).map { IssueLink(url: $0, text: string(r["text"], 1000) ?? "", group: string(r["group"], 300) ?? "") }
        }
        page.entries = rows(o["entries"]).compactMap { r in
            string(r["url"], 4000).map {
                Entry(url: $0, title: string(r["title"], 2000), section: string(r["section"], 300), authors: (r["authors"] as? [Any] ?? []).prefix(500).compactMap { string($0, 300) },
                      pages: string(r["pages"], 300), doi: string(r["doi"], 500), published: string(r["published"], 300))
            }
        }
        return page
    }

    private static func rows(_ any: Any?) -> [[String: Any]] { (any as? [Any] ?? []).prefix(maxItems).compactMap { $0 as? [String: Any] } }
    private static func clean(_ s: String, _ limit: Int) -> String { JournalText.collapsed(WebRead.clean(s, limit: limit).text) }
    private static func string(_ any: Any?, _ limit: Int) -> String? {
        guard let s = any as? String else { return nil }
        let t = clean(s, limit)
        return t.isEmpty ? nil : t
    }

    // MARK: 值

    /// 版面的樣式取出來的文章。沒有標題的項目留著、標題寫空字串不行——回報個數，讓人知道選擇器抓錯了。
    func articles(_ l: JournalLayout.Issue) -> [JournalArticle] {
        entries.map { e in
            JournalArticle(section: e.section, title: JournalText.value(e.title, pattern: l.title?.pattern) ?? "", authors: e.authors,
                           pages: JournalText.value(e.pages, pattern: l.pages?.pattern), doi: JournalText.value(e.doi, pattern: l.doi?.pattern),
                           published: JournalText.value(e.published, pattern: l.published?.pattern), url: e.url)
        }
    }

    /// 這是第幾頁、一共幾頁；頁面沒有寫就 nil。
    func position(_ l: JournalLayout.Issue) -> (page: Int, of: Int)? {
        guard let pattern = l.position?.pattern else { return nil }
        for text in positions {
            if let g = JournalText.groups(text, pattern), g.count > 2, let k = Int(g[1]), let n = Int(g[2]), k >= 1, n >= k { return (k, n) }
        }
        return nil
    }
}
