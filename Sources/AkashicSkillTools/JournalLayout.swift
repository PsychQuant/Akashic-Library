import Foundation
import AkashicCore

/// 一個期刊網站的版面（#958）：選擇器、樣式與卷期標題的寫法。隨網站改變的東西全部在這裡，讀取的步驟（`JournalContentsReader`）不變。
///
/// **不收 JavaScript**：版面檔只有資料。選擇器與屬性名以 JSON 字面值放進固定的收集運算式（`JournalContentsPage`），樣式與樣板在 Swift 這一側比對。
/// 不認得的欄位具名拒絕——打錯一個字的欄位若被忽略，結果是整本期刊少一種資料而沒有人知道。
///
/// **內建的只有讀過的網站**（`assertions-must-be-measured`）：沒讀過的出版社寫一份版面檔，不在這裡猜。
public struct JournalLayout: Equatable {
    /// 從一個元素取一個值：`selector` 是 nil 時取文章的連結自己；`attribute` 是 nil 時取文字；`pattern` 有括號群組時取第一組，沒有就取整個符合的部分。
    public struct Field: Equatable {
        public var selector: String?
        public var attribute: String?
        public var pattern: String?
        public init(selector: String? = nil, attribute: String? = nil, pattern: String? = nil) {
            self.selector = selector; self.attribute = attribute; self.pattern = pattern
        }
    }

    /// 卷期標題的一個位置與它應該寫什麼。`expected` 的代號：`{volume}`、`{year}`、`{label}`（期別原文）、`{plain}`（去掉括號裡的名稱）、`{name}`（括號裡的名稱）。
    public struct Heading: Equatable {
        public var field: Field
        public var expected: String
        public init(field: Field, expected: String) { self.field = field; self.expected = expected }
    }

    /// 「所有卷期」頁。`volume`、`year`、`label` 是樣式，比對的文字是「這個連結前面最近的 `group` 的文字」換行接「連結的文字」。
    public struct Index: Equatable {
        public var issue: String
        public var group: String?
        public var volume: String
        public var year: String
        public var label: String?
        public var more: String?
    }

    /// 一期的目錄頁。`article` 是每一篇的連結；其他欄位在那一篇自己的區塊裡找。
    public struct Issue: Equatable {
        public var headings: [Heading]
        public var article: String
        public var title: Field?
        public var section: String?
        public var authors: String?
        public var pages: Field?
        public var doi: Field?
        public var published: Field?
        public var more: String?
        public var position: Field?
    }

    public var name: String
    public var index: Index
    public var issue: Issue

    // MARK: - 內建

    /// Cambridge Core：2026-12-28 與 2027-01-02 讀 *Psychometrika* 的 369 期量到的版面。裡面沒有這本期刊專屬的東西，但同一個網站的其他期刊
    /// 還沒有讀過。專刊頁的大標題是專刊名稱，卷、期、年月在旁邊的 `.number`；一般的期別只有大標題。超過 20 篇時分頁，頁面印「Page 1 of 2」。
    static let cambridgeCore = #"""
    {
      "name": "cambridge-core",
      "index": {
        "issue": "a[href*=\"/issue/\"]",
        "group": "a[href^=\"#panel\"]",
        "volume": "Volume ([0-9A-Za-z]+)",
        "year": "^([0-9]{4}) - Volume"
      },
      "issue": {
        "headings": [
          {"selector": ".issue.overview .number", "expected": "Volume {volume} {plain}"},
          {"selector": ".issue.overview h2", "expected": "Volume {volume} {plain}"}
        ],
        "article": "a.part-link[href*=\"/article/\"]",
        "section": "h4.journal-article-listing-type",
        "authors": ".author a",
        "pages": {"selector": ".pages", "pattern": "pp?\\. *(.+)$"},
        "doi": {"selector": "[data-doi]", "attribute": "data-doi"},
        "published": {"selector": ".date"},
        "more": ".pagination a",
        "position": {"selector": ".pagination-centered p", "pattern": "Page ([0-9]+) of ([0-9]+)"}
      }
    }
    """#

    static let builtInTexts: [(name: String, text: String)] = [("cambridge-core", cambridgeCore)]

    public static var builtInNames: [String] { builtInTexts.map(\.name) }

    /// 內建版面的 JSON 原文（給人當範本）；沒有這個名稱就 nil。
    public static func builtInText(_ name: String) -> String? { builtInTexts.first { $0.name == name }?.text }

    // MARK: - 讀

    /// JSON → 版面。形狀不合、欄位不認得、樣式編不過、樣板的代號不認得，都具名失敗。
    public static func parse(_ data: Data) throws -> JournalLayout {
        let any: Any
        do { any = try JSONSerialization.jsonObject(with: data) } catch {
            throw SkillToolError.failure("the layout is not JSON: \(displaySafeError(error, max: 200))")
        }
        let root = try Reader(any, at: "layout", allowed: ["name", "index", "issue"])
        let index = try Reader(try root.need("index"), at: "index", allowed: ["issue", "group", "volume", "year", "label", "more"])
        let issue = try Reader(try root.need("issue"), at: "issue",
                               allowed: ["headings", "article", "title", "section", "authors", "pages", "doi", "published", "more", "position"])
        guard let rows = try issue.need("headings") as? [Any], !rows.isEmpty else { throw Reader.problem("issue.headings", "needs at least one entry") }
        let headings = try rows.enumerated().map { i, row -> Heading in
            let r = try Reader(row, at: "issue.headings[\(i)]", allowed: ["selector", "attribute", "pattern", "expected"])
            let expected = try r.text("expected")
            try checkTemplate(expected, at: "issue.headings[\(i)].expected")
            return Heading(field: Field(selector: try r.text("selector"), attribute: try r.optionalText("attribute"), pattern: try r.pattern("pattern")), expected: expected)
        }
        let layout = JournalLayout(
            name: try root.text("name"),
            index: Index(issue: try index.text("issue"), group: try index.optionalText("group"), volume: try index.needPattern("volume"),
                         year: try index.needPattern("year"), label: try index.pattern("label"), more: try index.optionalText("more")),
            issue: Issue(headings: headings, article: try issue.text("article"), title: try issue.field("title"), section: try issue.optionalText("section"),
                         authors: try issue.optionalText("authors"), pages: try issue.field("pages"), doi: try issue.field("doi"),
                         published: try issue.field("published"), more: try issue.optionalText("more"), position: try issue.field("position")))
        guard layout.name.range(of: "^[a-z0-9][a-z0-9-]{0,60}$", options: .regularExpression) != nil else {
            throw Reader.problem("name", "needs lowercase letters, digits and hyphens")
        }
        // 沒有 `more` 而有 `position` 也要寫對：寫壞的一直讀不出總頁數，和沒有寫一樣，多頁的一期會只讀第一頁（#999）
        if layout.issue.more != nil || layout.issue.position != nil {
            guard let position = layout.issue.position, position.selector != nil, let p = position.pattern,
                  let re = try? NSRegularExpression(pattern: p), re.numberOfCaptureGroups >= 2 else {
                throw Reader.problem("issue.position", "needs a selector and a pattern with two groups, the number of the page and how many there are; issue.more is not used without it")
            }
        }
        return layout
    }

    static let placeholders: Set<String> = ["volume", "year", "label", "plain", "name"]

    private static func checkTemplate(_ template: String, at place: String) throws {
        let used = JournalText.matches(template, #"\{([^{}]*)\}"#)
        for name in used where !placeholders.contains(name) { throw Reader.problem(place, "has the unknown placeholder {\(displaySafeInvisible(name, max: 40))}") }
        // 卷號，加上期別的原文或它的一部分：少了任何一個，同一卷的另一期也會「相同」
        guard used.contains("volume"), !Set(used).isDisjoint(with: ["label", "plain", "name"]) else {
            throw Reader.problem(place, "needs {volume} and one of {label}, {plain}, {name}: the whole issue heading is compared")
        }
    }

    /// 一層 JSON 物件：欄位要在清單裡，值要是對的型別。
    private struct Reader {
        let object: [String: Any]
        let place: String

        static func problem(_ place: String, _ what: String) -> SkillToolError {
            .failure("layout: \(displaySafeInvisible(place, max: 120)) \(what)")   // display-safe-exempt: what 由呼叫端組成，外來的字已逃過一次
        }

        init(_ any: Any, at place: String, allowed: Set<String>) throws {
            guard let object = any as? [String: Any] else { throw Self.problem(place, "is not an object") }
            for key in object.keys.sorted() where !allowed.contains(key) {
                throw Self.problem(place, "has the unknown field \"\(displaySafeInvisible(key, max: 60))\" (known: \(allowed.sorted().joined(separator: ", ")))")
            }
            self.object = object; self.place = place
        }

        func need(_ key: String) throws -> Any {
            guard let value = object[key], !(value is NSNull) else { throw Self.problem("\(place).\(key)", "is missing") }
            return value
        }

        func text(_ key: String) throws -> String {
            guard let s = try need(key) as? String, !s.isEmpty, s.utf16.count <= 500, !s.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) else {
                throw Self.problem("\(place).\(key)", "needs a text of 1 to 500 characters without control characters")
            }
            return s
        }

        func optionalText(_ key: String) throws -> String? {
            if object[key] == nil || object[key] is NSNull { return nil }
            return try text(key)
        }

        func pattern(_ key: String) throws -> String? {
            guard let p = try optionalText(key) else { return nil }
            guard (try? NSRegularExpression(pattern: p)) != nil else { throw Self.problem("\(place).\(key)", "is not a regular expression") }
            return p
        }

        func needPattern(_ key: String) throws -> String {
            guard let p = try pattern(key) else { throw Self.problem("\(place).\(key)", "is missing") }
            return p
        }

        func field(_ key: String) throws -> Field? {
            guard let any = object[key], !(any is NSNull) else { return nil }
            let r = try Reader(any, at: "\(place).\(key)", allowed: ["selector", "attribute", "pattern"])
            guard !r.object.isEmpty else { throw Self.problem("\(place).\(key)", "is empty") }
            return Field(selector: try r.optionalText("selector"), attribute: try r.optionalText("attribute"), pattern: try r.pattern("pattern"))
        }
    }

    // MARK: - 卷期標題

    /// 頁面上的標題與清單的這一期相不相同。`found[i]` 是第 i 個位置找到的文字（依頁面順序）。第一個找得到文字的位置決定；都找不到時 `shown` 是 nil。
    ///
    /// 比的是整個標題的字與數字（標點、空白、大小寫不算）：卷、期、月、年都要相同。只比卷號時，連續 10 期有 5 期讀到別期的內容（#955）。
    ///
    /// `others` 是清單上的其他期：同一個標題對其中一期也相同時，標題分不出是哪一期（樣板去掉了括號、沒有寫年），`alsoOf` 是那一期。
    func judge(headings found: [[String]], year: String, volume: String, label: String, others: [JournalIssue] = []) -> (shown: String?, same: Bool, alsoOf: JournalIssue?) {
        for (i, heading) in issue.headings.enumerated() where i < found.count {
            guard let text = found[i].lazy.compactMap({ JournalText.value($0, pattern: heading.field.pattern) }).first else { continue }
            let words = JournalText.words(text)
            func right(_ year: String, _ volume: String, _ label: String) -> Bool {
                let (plain, name) = JournalText.splitName(label)
                var want = heading.expected
                for (key, value) in [("volume", volume), ("year", year), ("label", label), ("plain", plain), ("name", name)] {
                    want = want.replacingOccurrences(of: "{\(key)}", with: " \(value) ")
                }
                return words == JournalText.words(want)
            }
            guard right(year, volume, label) else { return (text, false, nil) }
            return (text, true, others.first { right($0.year, $0.volume, $0.label) })
        }
        return (nil, false, nil)
    }
}

/// 目錄頁的文字處理，都是純函式。
enum JournalText {
    /// 空白折成一個、兩端去掉。
    static func collapsed(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    /// 字與數字，小寫；標點與空白只當分隔。
    static func words(_ s: String) -> [String] { s.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init) }

    /// `pattern` 在 `text` 裡第一個符合的：有括號群組取第一組，沒有取整個。沒有樣式就是原文。不符合或取到空字串是 nil。
    static func value(_ text: String?, pattern: String?) -> String? {
        guard let text else { return nil }
        guard let pattern else { let t = collapsed(text); return t.isEmpty ? nil : t }
        guard let groups = groups(text, pattern) else { return nil }
        let t = collapsed(groups.count > 1 ? groups[1] : groups[0])
        return t.isEmpty ? nil : t
    }

    /// 第一個符合的各個群組（第 0 個是整個符合的部分）；`^`、`$` 也在每一行的開頭與結尾成立。沒有參加比對的群組是空字串。
    static func groups(_ text: String, _ pattern: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else { return nil }
        // 樣式來自版面檔，巢狀的重複（`(\w+\s?)*$`）遇到某些標題會跑不完：過了時限就當成不符合
        let start = Date()
        var match: NSTextCheckingResult?
        re.enumerateMatches(in: text, options: .reportProgress, range: NSRange(text.startIndex..., in: text)) { m, _, stop in
            if let m { match = m; stop.pointee = true } else if Date().timeIntervalSince(start) > patternSeconds { stop.pointee = true }
        }
        guard let m = match else { return nil }
        return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: text).map { String(text[$0]) } ?? "" }
    }

    /// 一個樣式在一段文字上最多跑幾秒。
    static let patternSeconds = 2.0

    /// 每一個符合的第一組。
    static func matches(_ text: String, _ pattern: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        return re.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { m in
            Range(m.range(at: m.numberOfRanges > 1 ? 1 : 0), in: text).map { String(text[$0]) }
        }
    }

    /// 期別原文拆成「去掉括號裡的名稱」與「名稱」。括號可以是巢狀的（`(… (PROMIS®) Initiative)`）；沒有成對的括號就不拆。
    static func splitName(_ label: String) -> (plain: String, name: String) {
        guard let open = label.firstIndex(of: "(") else { return (label, "") }
        var depth = 0
        var i = open
        while i < label.endIndex {
            if label[i] == "(" { depth += 1 } else if label[i] == ")" { depth -= 1 }
            if depth == 0 {
                let plain = label[..<open] + " " + label[label.index(after: i)...]
                return (collapsed(String(plain)), collapsed(String(label[label.index(after: open)..<i])))
            }
            i = label.index(after: i)
        }
        return (label, "")
    }

    /// 各種連字號與破折號換成 `-`：網站印頁碼與合刊的期號時用的不只一種。
    static func plainHyphens(_ s: String) -> String { String(s.map { "\u{2010}\u{2011}\u{2012}\u{2013}\u{2014}\u{2212}".contains($0) ? "-" : $0 }) }

    /// 網址照瀏覽器回報的寫法：主機小寫，沒有路徑的補上 `/`。比網址之前兩邊都要是這一種。
    static func address(_ url: String) -> String {
        guard let start = url.range(of: "://") else { return url }
        let end = url[start.upperBound...].firstIndex { "/?#".contains($0) } ?? url.endIndex, rest = url[end...]
        return url[..<end].lowercased() + (rest.hasPrefix("/") ? "" : "/") + rest
    }

    /// 網址去掉 `#` 之後的部分。
    static func withoutFragment(_ url: String) -> String { url.firstIndex(of: "#").map { String(url[..<$0]) } ?? url }
}
