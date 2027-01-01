import Foundation
import AkashicCore

/// `akashic journal-toc check`（#958）：只看檔案，列出還沒完成的期別，與可能讀錯的地方。不碰瀏覽器、不寫任何檔。
///
/// **完成**看的是清單上的每一期有沒有 `read` 或 `absent`，不是進度檔有幾行。其餘都是**線索**，不是錯誤：會議議程沒有作者、空白頁讓頁碼接不起來，
/// 都是正常的。只有同一個 DOI 出現在兩個不同的期別算矛盾——通常有一期讀到別期的頁面。
public struct JournalCatalogCheck: Encodable, Equatable {
    public struct Unfinished: Encodable, Equatable { public var issue: String; public var state: String; public var url: String }
    public struct Hint: Encodable, Equatable { public var issue: String; public var title: String }
    public struct Gap: Encodable, Equatable { public var issue: String; public var after: String; public var before: String }
    public struct Contradiction: Encodable, Equatable { public var doi: String; public var issues: [String] }

    /// 清單上的期數（同一期出現在兩個網站只算一次）
    public var issues = 0
    public var articles = 0
    public var unfinished: [Unfinished] = []
    /// 進度檔有、清單上沒有的期別（網站換了網址，或清單重取之後不列了）
    public var notOnTheList: [String] = []
    /// 兩個網站都有的期別
    public var onTwoWebsites: [String] = []
    public var contradictions: [Contradiction] = []
    public var withoutTitle: [Hint] = []
    /// 標題裡混著數學式的原始碼（`\documentclass…`、`{l}_z^{\ast }`）：網頁把看得見的與看不見的寫法放在一起
    public var titleWithMarkup: [Hint] = []
    public var withoutDOI: [Hint] = []
    public var withoutPages: [Hint] = []
    public var withoutAuthors: [Hint] = []
    public var pagesDoNotJoin: [Gap] = []

    public var complete: Bool { unfinished.isEmpty }

    /// 一個或兩個以上的資料夾，各是一個網站。
    public init(folders: [JournalFolder]) throws {
        var sites: [String: Set<String>] = [:]            // 期別的身分 → 哪幾個網站有
        var names: [String: String] = [:]
        var finished = Set<String>()
        var pending: [(id: String, row: Unfinished)] = []
        var dois: [String: [String]] = [:]                // DOI → 期別的身分，依出現的順序
        var counted = Set<String>()
        for folder in folders {
            guard let list = try folder.list() else { throw SkillToolError.failure("there is no issues.json in \(displaySafeInvisible(folder.path, max: 300))") }
            // unique-keys: `progress()` 遇到同一期的第二行就丟錯，所以鍵一定不重複
            let lines = Dictionary(uniqueKeysWithValues: try folder.progress().map { ($0.issue.key, $0) })
            let keys = Set(list.issues.map(\.key))
            notOnTheList += lines.values.filter { !keys.contains($0.issue.key) }.map { Self.name($0.issue) }.sorted()
            for issue in list.issues {
                let id = Self.identity(issue)
                if names[id] == nil { names[id] = Self.name(issue) }
                sites[id, default: []].insert(list.source)
                let line = lines[issue.key]
                if let line, line.status.done { finished.insert(id) } else {
                    pending.append((id, Unfinished(issue: Self.name(issue), state: line?.status.rawValue ?? "not read", url: issue.url)))
                }
                guard let line, line.status == .read else { continue }
                look(at: line, id: id, dois: &dois, counted: &counted)
            }
        }
        issues = sites.count
        // 換過出版社的期刊：在一個網站讀完的期別，不必在另一個網站再讀一次
        unfinished = pending.filter { !finished.contains($0.id) }.map(\.row)
        onTwoWebsites = sites.filter { $0.value.count > 1 }.keys.sorted().compactMap { names[$0] }
        contradictions = dois.filter { Set($0.value).count > 1 }.map { doi, ids in
            var seen = Set<String>()
            return Contradiction(doi: doi, issues: ids.filter { seen.insert($0).inserted }.compactMap { names[$0] })
        }.sorted { $0.doi < $1.doi }
    }

    private mutating func look(at line: JournalProgressLine, id: String, dois: inout [String: [String]], counted: inout Set<String>) {
        let name = Self.name(line.issue)
        var previous: (title: String, last: Int, prefix: String)?
        for article in line.articles {
            let doi = article.doi?.lowercased()
            if let doi { dois[doi, default: []].append(id) }
            // 同一期在兩個網站：同一個 DOI 是同一篇的兩次觀察，只算一篇
            if counted.insert(id + "\n" + (doi ?? article.url)).inserted { articles += 1 }
            let hint = Hint(issue: name, title: article.title)
            if article.title.isEmpty { withoutTitle.append(Hint(issue: name, title: article.url)) }
            if JournalText.groups(article.title, #"\\[a-z]+"#) != nil { titleWithMarkup.append(hint) }
            if doi == nil { withoutDOI.append(hint) }
            if article.authors.isEmpty { withoutAuthors.append(hint) }
            guard let pages = article.pages else { withoutPages.append(hint); previous = nil; continue }
            guard let range = Self.range(pages) else { previous = nil; continue }
            if let p = previous, p.prefix == range.prefix, !Self.joins(p.last, range.first) {
                pagesDoNotJoin.append(Gap(issue: name, after: p.title, before: article.title))
            }
            previous = (article.title, range.last, range.prefix)
        }
    }

    // MARK: 比對

    static func name(_ issue: JournalIssue) -> String { "\(issue.year) v\(issue.volume) \(issue.label)" }

    /// 期別的身分：卷加期號。網站的寫法不同（`Issue 4 December 2024`、`December 2024, issue 4`），期號相同就是同一期；
    /// 認不出期號時用整個期別原文。不看網址、不看月份。
    static func identity(_ issue: JournalIssue) -> String {
        let volume = JournalText.words(issue.volume).joined(separator: " ")
        let pattern = #"(?i)\b(?:issue|number|no|nr)\b[. ]*([A-Z]?[0-9]+(?: *[-–/] *[0-9]+)?)"#
        if let number = JournalText.groups(issue.label, pattern)?[1] { return volume + "|" + JournalText.words(number).joined(separator: "-") }
        return volume + "|" + JournalText.words(issue.label).joined(separator: " ")
    }

    /// 下一篇接著上一篇：下一頁、同一頁，或隔一頁空白而從奇數頁開始。最後一種是期刊從右頁起新的一篇：*Psychometrika* 348 期的 3,921 篇裡，
    /// 隔一頁的有 1,182 處，其中 1,181 處是奇數頁（2027-01-02）；都報出來的話，真的該看的三十幾處就找不到了。
    static func joins(_ last: Int, _ next: Int) -> Bool { next == last || next == last + 1 || (next == last + 2 && next % 2 == 1) }

    /// 頁碼範圍的第一頁與最後一頁；`S12–S20` 的字母要相同才比。羅馬數字或認不出來的是 nil。
    static func range(_ pages: String) -> (prefix: String, first: Int, last: Int)? {
        guard let g = JournalText.groups(pages, #"^([A-Za-z]?)([0-9]+)(?: *[-–—] *([A-Za-z]?)([0-9]+))?$"#), let first = Int(g[2]) else { return nil }
        guard !g[4].isEmpty else { return (g[1].uppercased(), first, first) }
        guard let last = Int(g[4]), last >= first, g[3].isEmpty || g[3].uppercased() == g[1].uppercased() else { return nil }
        return (g[1].uppercased(), first, last)
    }

    // MARK: 印給人看

    public func lines() -> [String] {
        func safe(_ s: String) -> String { displaySafeInvisible(s, max: 300) }
        var out = ["\(issues) issues, \(articles) articles, \(unfinished.count) issues not done"]
        out += unfinished.map { "  \($0.state): \(safe($0.issue)) \(safe($0.url))" }
        func section(_ title: String, _ rows: [String]) { if !rows.isEmpty { out.append("\(title): \(rows.count)"); out += rows.map { "  " + $0 } } }
        section("the same DOI under two issues", contradictions.map { "\(safe($0.doi)): \($0.issues.map(safe).joined(separator: " | "))" })
        section("in the progress file but not on the list", notOnTheList.map(safe))
        section("on two websites", onTwoWebsites.map(safe))
        section("without a title", withoutTitle.map { "\(safe($0.issue)): \(displaySafeInvisible($0.title, max: 300))" })
        section("source of a formula in the title", titleWithMarkup.map { "\(safe($0.issue)): \(displaySafeInvisible($0.title, max: 300))" })
        section("without a DOI", withoutDOI.map { "\(safe($0.issue)): \(displaySafeInvisible($0.title, max: 300))" })
        section("without page numbers", withoutPages.map { "\(safe($0.issue)): \(displaySafeInvisible($0.title, max: 300))" })
        section("without authors", withoutAuthors.map { "\(safe($0.issue)): \(displaySafeInvisible($0.title, max: 300))" })
        section("page numbers do not join", pagesDoNotJoin.map { "\(safe($0.issue)): \(safe($0.after)) → \(safe($0.before))" })
        return out
    }
}
