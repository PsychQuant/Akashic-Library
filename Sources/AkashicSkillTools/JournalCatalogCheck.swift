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
    /// 進度檔有、清單上沒有的期別（網站換了網址，或檔案被手改過）
    public var notOnTheList: [String] = []
    /// 清單上有、最近一次取清單時網站那一頁沒有的期別
    public var notShown: [String] = []
    /// 兩個網站都有的期別
    public var onTwoWebsites: [String] = []
    public var contradictions: [Contradiction] = []
    /// 同一期裡兩篇印同一個 DOI
    public var sameDOITwice: [Hint] = []
    public var withoutTitle: [Hint] = []
    /// 標題裡混著數學式的原始碼（`\documentclass…`、`{l}_z^{\ast }`）：網頁把看得見的與看不見的寫法放在一起
    public var titleWithMarkup: [Hint] = []
    public var withoutDOI: [Hint] = []
    public var withoutPages: [Hint] = []
    public var withoutAuthors: [Hint] = []
    public var pagesDoNotJoin: [Gap] = []
    /// 一期只有一篇：沒有別篇文章圍出它的範圍，它缺的欄位可能是從頁面別處抓來的
    public var onlyArticle: [Hint] = []

    public var complete: Bool { unfinished.isEmpty }

    /// 清單上的一項，和它的那一行。
    private struct Row { var site: Int; var issue: JournalIssue; var line: JournalProgressLine?; var identity: String }

    /// 一個或兩個以上的資料夾，各是一個網站。
    ///
    /// **一項一項算**：同一個資料夾裡，期號相同的兩項仍是兩期，各自讀完才算。只有**不同網站**之間才把兩項當成同一期，而且每一邊都恰好一項；
    /// 一邊 `read` 就不必在另一邊再讀。`absent` 不算：那說的是這個網站沒有，不是那一期不存在。
    public init(folders: [JournalFolder]) throws {
        var rows: [Row] = []
        for (site, folder) in folders.enumerated() {
            guard let list = try folder.list() else { throw SkillToolError.failure("there is no issues.json in \(displaySafeInvisible(folder.path, max: 300))") }
            // unique-keys: `progress()` 遇到同一期的第二行就丟錯，所以鍵一定不重複
            let lines = Dictionary(uniqueKeysWithValues: try folder.progress().map { ($0.issue.key, $0) })
            let keys = Set(list.issues.map(\.key))
            notOnTheList += lines.values.filter { !keys.contains($0.issue.key) }.map { Self.name($0.issue) }.sorted()
            notShown += list.issues.filter { $0.notShown == true }.map(Self.name)
            rows += list.issues.map { Row(site: site, issue: $0, line: lines[$0.key], identity: Self.identity($0)) }
        }
        var groups: [[Row]] = []
        for (_, same) in Dictionary(grouping: rows, by: \.identity) {
            let onePerSite = Set(same.map(\.site)).count == same.count
            groups += onePerSite ? [same] : same.map { [$0] }
        }
        let order = Dictionary(rows.enumerated().map { ("\($1.site)\n\($1.issue.key)", $0) }, uniquingKeysWith: min)
        groups.sort { (order["\($0[0].site)\n\($0[0].issue.key)"] ?? 0) < (order["\($1[0].site)\n\($1[0].issue.key)"] ?? 0) }

        issues = groups.count
        var dois: [String: [Int]] = [:]   // DOI → 第幾組，依出現的順序
        for (g, group) in groups.enumerated() {
            let read = group.contains { $0.line?.status == .read }
            for row in group where !(row.line?.status.done ?? false) && !read {
                unfinished.append(Unfinished(issue: Self.name(row.issue), state: row.line?.status.rawValue ?? "not read", url: row.issue.url))
            }
            if group.count > 1 { onTwoWebsites.append(Self.name(group[0].issue)) }
            var elsewhere = Set<String>()   // 前面的網站已經算過的文章
            for row in group {
                guard let line = row.line, line.status == .read else { continue }
                let ids = line.articles.map { $0.doi?.lowercased() ?? $0.url }
                articles += ids.filter { !elsewhere.contains($0) }.count
                elsewhere.formUnion(ids)
                for doi in line.articles.compactMap({ $0.doi?.lowercased() }) where dois[doi]?.last != g { dois[doi, default: []].append(g) }
                look(at: line)
            }
        }
        contradictions = dois.filter { $0.value.count > 1 }.map { doi, found in Contradiction(doi: doi, issues: found.map { Self.name(groups[$0][0].issue) }) }.sorted { $0.doi < $1.doi }
    }

    private mutating func look(at line: JournalProgressLine) {
        let name = Self.name(line.issue)
        if line.articles.count == 1 { onlyArticle.append(Hint(issue: name, title: line.articles[0].title)) }
        var previous: (title: String, last: Int, prefix: String)?
        var printed = Set<String>()
        for article in line.articles {
            let hint = Hint(issue: name, title: article.title)
            if article.title.isEmpty { withoutTitle.append(Hint(issue: name, title: article.url)) }
            if Self.holdsFormulaSource(article.title) { titleWithMarkup.append(hint) }
            if let doi = article.doi?.lowercased() { if !printed.insert(doi).inserted { sameDOITwice.append(hint) } } else { withoutDOI.append(hint) }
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

    /// 期別的身分：年、卷、期號，加上期別原文其餘的字（`Part 2`、`Supplement`）。網站的寫法不同（`Issue 4 December 2024`、`December 2024, issue 4`）
    /// 仍是同一期：月份、季節、四位數的年與括號裡的專刊名稱不算。認不出期號時用整個期別原文。
    static func identity(_ issue: JournalIssue) -> String { let p = parts(issue); return ([p.volume, p.number ?? ""] + p.rest).joined(separator: "|") }

    /// 身分的各部分：年與卷、期號（認不出來是 nil，這時其餘的字是整個期別原文）、其餘的字。括號裡的名稱可以是巢狀的；括號裡只寫 `Part 1`、`Supplement` 這類的，是期別的一部分，不是名稱。
    static func parts(_ issue: JournalIssue) -> (volume: String, number: String?, rest: [String]) {
        let volume = JournalText.words(issue.year).joined(separator: " ") + "|" + JournalText.words(issue.volume).joined(separator: " ")
        var label = JournalText.plainHyphens(issue.label), partNames = ""
        while true {
            let (plain, name) = JournalText.splitName(label)
            guard plain != label else { break }
            label = plain
            if JournalText.groups(name, #"(?i)\A(?:part|pt|suppl(?:ement)?)\b[. ]*(?:[0-9]+|[IVX]+|[A-Z])?\z"#) != nil { partNames += " " + name }
        }
        label += partNames
        let pattern = #"(?i)\b(?:issues?|numbers?|nos?|nr)\b[. ]*([A-Z]?[0-9]+[A-Z]?(?: *[-/] *[0-9]+[A-Z]?)?)(?![A-Za-z0-9])"#
        guard let g = JournalText.groups(label, pattern), let range = label.range(of: g[0]) else { return (volume, nil, JournalText.words(issue.label)) }
        let rest = JournalText.words(label.replacingCharacters(in: range, with: " "))
        return (volume, JournalText.words(g[1]).joined(separator: "-"), rest.filter { !timeWords.contains($0) && $0.range(of: "^(1[89]|20)[0-9]{2}$", options: .regularExpression) == nil })
    }

    private static let timeWords: Set<String> = {
        let months = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]
        return Set(months + months.map { String($0.prefix(3)) } + ["sept", "spring", "summer", "autumn", "fall", "winter"])
    }()

    /// 標題裡有沒有數學式的原始碼：小寫開頭的指令、大寫的希臘字母、`_{`／`^{`，或錢字號夾著的式子。`Hall\CRC` 這種名稱不算。
    static func holdsFormulaSource(_ title: String) -> Bool {
        JournalText.groups(title, #"\\[a-z]+|\\(?:Gamma|Delta|Theta|Lambda|Xi|Pi|Sigma|Upsilon|Phi|Psi|Omega)(?![A-Za-z])|[_^]\{|\$[^$]*[\\_^{][^$]*\$"#) != nil
    }

    /// 下一篇接著上一篇：下一頁、同一頁，或隔一頁空白而從奇數頁開始。最後一種是期刊從右頁起新的一篇：*Psychometrika* 348 期的 3,921 篇裡，
    /// 隔一頁的有 1,182 處，其中 1,181 處是奇數頁（2027-01-02）；都報出來的話，真的該看的三十幾處就找不到了。
    static func joins(_ last: Int, _ next: Int) -> Bool { next == last || next == last + 1 || (next == last + 2 && next % 2 == 1) }

    /// 頁碼範圍的第一頁與最後一頁；`S12–S20` 的字母要相同才比。羅馬數字、超過九位數或認不出來的是 nil。
    static func range(_ pages: String) -> (prefix: String, first: Int, last: Int)? {
        guard let g = JournalText.groups(JournalText.plainHyphens(pages), #"^([A-Za-z]?)([0-9]{1,9})(?: *- *([A-Za-z]?)([0-9]{1,9}))?$"#), let first = Int(g[2]) else { return nil }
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
        section("the same DOI twice in one issue", sameDOITwice.map { "\(safe($0.issue)): \(displaySafeInvisible($0.title, max: 300))" })
        section("in the progress file but not on the list", notOnTheList.map(safe))
        section("not on the website's page of all issues any more", notShown.map(safe))
        section("on two websites", onTwoWebsites.map(safe))
        section("without a title", withoutTitle.map { "\(safe($0.issue)): \(displaySafeInvisible($0.title, max: 300))" })
        section("source of a formula in the title", titleWithMarkup.map { "\(safe($0.issue)): \(displaySafeInvisible($0.title, max: 300))" })
        section("without a DOI", withoutDOI.map { "\(safe($0.issue)): \(displaySafeInvisible($0.title, max: 300))" })
        section("without page numbers", withoutPages.map { "\(safe($0.issue)): \(displaySafeInvisible($0.title, max: 300))" })
        section("without authors", withoutAuthors.map { "\(safe($0.issue)): \(displaySafeInvisible($0.title, max: 300))" })
        section("the only article of its issue: look whether its authors, pages and DOI are its own", onlyArticle.map { "\(safe($0.issue)): \(displaySafeInvisible($0.title, max: 300))" })
        section("page numbers do not join", pagesDoNotJoin.map { "\(safe($0.issue)): \(safe($0.after)) → \(safe($0.before))" })
        return out
    }
}
