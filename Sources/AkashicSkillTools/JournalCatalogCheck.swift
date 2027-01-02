import Foundation
import AkashicCore

/// `akashic journal-toc check`（#958）：只看檔案，列出還沒完成的期別，與可能讀錯的地方。不碰瀏覽器、不寫任何檔。
///
/// **完成**看的是清單上的每一期有沒有 `read` 或 `absent`，不是進度檔有幾行。其餘都是**線索**，不是錯誤：會議議程沒有作者、空白頁讓頁碼接不起來，
/// 都是正常的。只有同一個 DOI、或同一個網站的同一個文章網址出現在兩個不同的期別算矛盾——通常有一期讀到別期的頁面。
public struct JournalCatalogCheck: Encodable, Equatable {
    public struct Unfinished: Encodable, Equatable { public var issue: String; public var state: String; public var url: String }
    public struct Hint: Encodable, Equatable { public var issue: String; public var title: String }
    public struct Gap: Encodable, Equatable { public var issue: String; public var after: String; public var before: String }
    public struct Contradiction: Encodable, Equatable { public var doi: String; public var issues: [String] }
    public struct SameAddress: Encodable, Equatable { public var url: String; public var issues: [String] }

    /// 清單上的期數（同一期出現在兩個網站只算一次）
    public var issues = 0
    public var articles = 0
    public var unfinished: [Unfinished] = []
    /// 進度檔有、清單上沒有的期別（網站換了網址，或檔案被手改過）
    public var notOnTheList: [String] = []
    /// 清單上有、最近一次取清單時網站那一頁沒有的期別
    public var notShown: [String] = []
    /// 兩個網站都有的期別；兩邊的寫法不同、由文章認出來的，兩個名稱都寫
    public var onTwoWebsites: [String] = []
    /// 同一個網站上，一項換了名稱或網址之後又讀了一次：舊的那一項網站已經不列，文章都在新的那一項裡。只算一期
    public var listedTwice: [String] = []
    /// 讀完而一篇都沒有的期別，與人寫的說明
    public var noArticles: [String] = []
    public var contradictions: [Contradiction] = []
    /// 同一個網站的兩期有同一個文章網址，而那一篇沒有因為 DOI 列在 `contradictions`：沒有 DOI 的文章只看得出這個
    public var sameAddress: [SameAddress] = []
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
    /// **一項一項算**：同一個資料夾裡，期號相同的兩項仍是兩期，各自讀完才算。**不同網站**之間，有期號、寫法逐字相同（`identity`）而且每一邊恰好一項的是同一期，
    /// 一邊讀到文章就不必在另一邊再讀。`absent` 與「看過沒有文章」不算：那說的是這個網站，不是那一期。沒有期號的（`Supplement`）同一卷可以有好幾個，
    /// 和寫法不同的一樣，兩邊都要讀，讀完之後文章相同才算成一期（`joined`）。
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
            let onePerSite = Set(same.map(\.site)).count == same.count && Self.parts(same[0].issue).number != nil
            groups += onePerSite ? [same] : same.map { [$0] }
        }
        let order = Dictionary(rows.enumerated().map { ("\($1.site)\n\($1.issue.key)", $0) }, uniquingKeysWith: min)
        groups.sort { (order["\($0[0].site)\n\($0[0].issue.key)"] ?? 0) < (order["\($1[0].site)\n\($1[0].issue.key)"] ?? 0) }
        groups = Self.joined(groups)

        issues = groups.count
        var dois: [String: [(group: Int, row: Row)]] = [:]   // DOI → 印它的每一項，依出現的順序
        var addresses: [String: (rows: [(group: Int, row: Row)], dois: Set<String>)] = [:]   // 網站與文章的網址 → 有它的每一項，與那裡印的 DOI
        for (g, group) in groups.enumerated() {
            let read = group.contains { $0.line?.status == .read && $0.line?.articles.isEmpty == false }
            for row in group where !(row.line?.status.done ?? false) && !read {
                unfinished.append(Unfinished(issue: Self.name(row.issue), state: row.line?.status.rawValue ?? "not read", url: row.issue.url))
            }
            let names = group.map { Self.name($0.issue) }, told = Set(group.map(\.identity)).count == 1 ? names[0] : names.joined(separator: " | ")
            if Set(group.map(\.site)).count > 1 { onTwoWebsites.append(told) }
            if Set(group.map(\.site)).count < group.count { listedTwice.append(group.map { Self.name($0.issue) + " " + $0.issue.url }.joined(separator: " | ")) }
            var elsewhere = Set<String>()   // 前面的網站已經算過的文章
            for row in group {
                guard let line = row.line, line.status == .read else { continue }
                func ids(_ a: JournalArticle) -> [String] { [a.doi?.lowercased(), a.url].compactMap { $0 } }
                articles += line.articles.filter { elsewhere.isDisjoint(with: ids($0)) }.count
                elsewhere.formUnion(line.articles.flatMap(ids))
                for doi in Set(line.articles.compactMap { $0.doi?.lowercased() }) { dois[doi, default: []].append((g, row)) }
                for (url, same) in Dictionary(grouping: line.articles, by: \.url) {
                    var seen = addresses["\(row.site)\n" + url] ?? ([], [])
                    seen.rows.append((g, row))
                    seen.dois.formUnion(same.compactMap { $0.doi?.lowercased() })
                    addresses["\(row.site)\n" + url] = seen
                }
                if line.articles.isEmpty { noArticles.append(Self.name(row.issue) + ": " + (line.note ?? "")) }
                look(at: line)
            }
        }
        // 兩個網站把同一個期號分成不同的幾項，而一項的文章全在另一項裡：不是讀到別期的頁面
        func explained(_ a: Row, _ b: Row) -> Bool {
            a.site != b.site && Self.number(a.issue) == Self.number(b.issue) && Self.sameArticles(a.line?.articles ?? [], b.line?.articles ?? [])
        }
        contradictions = dois.compactMap { doi, found in
            let odd = found.filter { a in found.contains { $0.group != a.group && !explained(a.row, $0.row) } }
            var told = Set<String>()   // 兩個網站的同一期、同一個寫法，只寫一次
            return odd.isEmpty ? nil : Contradiction(doi: doi, issues: odd.filter { told.insert("\($0.group)\n" + Self.name($0.row.issue)).inserted }.map { Self.name($0.row.issue) })
        }.sorted { $0.doi < $1.doi }
        let told = Set(contradictions.map(\.doi))
        sameAddress = addresses.compactMap { key, seen in
            guard Set(seen.rows.map(\.group)).count > 1, told.isDisjoint(with: seen.dois) else { return nil }
            return SameAddress(url: String(key.drop { $0 != "\n" }.dropFirst()), issues: seen.rows.map { Self.name($0.row.issue) })
        }.sorted { $0.url < $1.url }
    }

    private static func number(_ issue: JournalIssue) -> String { let p = parts(issue); return p.volume + "|" + (p.number?.value ?? "") }

    /// `few` 的每一篇都在 `many` 裡，以 DOI 或網址認。有一篇不在就不是，不論它有沒有 DOI。
    static func within(_ few: [JournalArticle], _ many: [JournalArticle]) -> Bool {
        let dois = Set(many.compactMap { $0.doi?.lowercased() }), urls = Set(many.map(\.url))
        return few.allSatisfy { urls.contains($0.url) || ($0.doi.map { dois.contains($0.lowercased()) } ?? false) }
    }

    /// 一項的每一篇都在另一項裡。
    private static func sameArticles(_ a: [JournalArticle], _ b: [JournalArticle]) -> Bool { !a.isEmpty && !b.isEmpty && (within(a, b) || within(b, a)) }

    /// 讀完之後才看得出來的同一期：年、卷、期號相同，一項的文章全在另一項裡，而且兩項在不同的網站，或其中一項網站已經不列（換了名稱或網址，重讀過）。
    /// 同一個網站現在都列著的兩項不算：那是其中一期讀到別期的頁面，要列成矛盾。只併讀過的，所以不會讓沒讀過的算讀完。
    private static func joined(_ groups: [[Row]]) -> [[Row]] {
        var out: [(rows: [Row], articles: [JournalArticle])] = [], byNumber: [String: [Int]] = [:]
        for group in groups {
            let number = number(group[0].issue), articles = group.compactMap(\.line).filter { $0.status == .read }.flatMap(\.articles)
            let same = byNumber[number, default: []].first { k in
                sameArticles(out[k].articles, articles)
                    && group.allSatisfy { r in out[k].rows.allSatisfy { $0.site != r.site || $0.issue.notShown == true || r.issue.notShown == true } }
            }
            if let k = same { out[k] = (out[k].rows + group, out[k].articles + articles) } else {
                byNumber[number, default: []].append(out.count)
                out.append((group, articles))
            }
        }
        return out.map(\.rows)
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

    /// 期別的身分：年、卷與期別的每一個字都相同，只有期號在前在後（`Issue 4 December 2024`、`December 2024, issue 4`）、標點與大小寫不算。
    ///
    /// **不猜寫法**：月份、括號裡的名稱、`Part` 的寫法，有一個字不同就不是同一期，那一期要讀。網站的寫法列不完，猜「其實是同一期」猜錯時，
    /// 沒讀過的會算讀完（#958 三輪驗證都找到這一類）；不猜，最多多讀一頁，讀完之後由文章認出來（`joined`）。
    static func identity(_ issue: JournalIssue) -> String { let p = parts(issue); return ([p.volume, p.number?.written ?? ""] + p.rest).joined(separator: "|") }

    /// 年與卷、期號（認不出來是 nil；`written` 連同前面的字，`value` 只有號碼）、期別其餘的字。期號先在括號外面找：專刊的名稱裡也會有 `No. 5`。
    static func parts(_ issue: JournalIssue) -> (volume: String, number: (written: String, value: String)?, rest: [String]) {
        let volume = JournalText.words(issue.year).joined(separator: " ") + "|" + JournalText.words(issue.volume).joined(separator: " ")
        let label = JournalText.plainHyphens(issue.label), pattern = #"(?i)\b(?:issues?|numbers?|nos?|nr)\b[. ]*([A-Z]?[0-9]+[A-Z]?(?: *[-/] *[0-9]+[A-Z]?)?)(?![A-Za-z0-9])"#
        var outside = label
        while case let plain = JournalText.splitName(outside).plain, plain != outside { outside = plain }
        guard let g = JournalText.groups(outside, pattern) ?? JournalText.groups(label, pattern), let range = label.range(of: g[0]) else { return (volume, nil, JournalText.words(label)) }
        return (volume, (JournalText.words(g[0]).joined(separator: " "), JournalText.words(g[1]).joined(separator: "-")), JournalText.words(label.replacingCharacters(in: range, with: " ")))
    }

    /// 人寫的期別會不會就是清單上的這一項，只是字比較少：期號相同，而且除了月份、季節、年與括號裡的名稱，寫出來的字清單上都有。兩邊都寫了月份或季節而不同的，是兩期。
    ///
    /// 只用在判錯了也不會把沒讀過的算讀完的地方：拒絕人把清單上已經有的期別另外記成 `absent`，與網站有了連結時拿掉沒有網址的 `absent`。
    static func mayBe(_ written: JournalIssue, _ listed: JournalIssue) -> Bool {
        func split(_ issue: JournalIssue) -> (words: Set<String>, time: Set<String>) {
            var label = issue.label, names = ""
            while true {
                let (plain, name) = JournalText.splitName(label)
                guard plain != label else { break }
                label = plain
                if JournalText.groups(name, #"(?i)\A(?:part|pt|supp)"#) != nil { names += " " + name }
            }
            let words = parts(JournalIssue(year: issue.year, volume: issue.volume, label: label + names, url: "")).rest.filter { $0.range(of: "^(1[89]|20)[0-9]{2}$", options: .regularExpression) == nil }
            return (Set(words.filter { time($0) == nil }), Set(words.compactMap(time)))
        }
        let a = parts(written), b = parts(listed), x = split(written), y = split(listed)
        guard a.volume == b.volume, a.number?.value == b.number?.value, x.words.isSubset(of: y.words) else { return false }
        if a.number == nil, x.words.isEmpty { return x.time == y.time }
        return x.time.isEmpty || y.time.isEmpty || !x.time.isDisjoint(with: y.time)
    }

    /// 月份或季節（全名、前三個字母或 `Sept`）的前三個字母；不是就 nil。
    private static func time(_ word: String) -> String? {
        let names = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december", "spring", "summer", "autumn", "fall", "winter"]
        return word == "sept" || names.contains { $0 == word || $0.prefix(3) == word } ? String(word.prefix(3)) : nil
    }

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
        section("the same address of an article under two issues", sameAddress.map { "\(safe($0.url)): \($0.issues.map(safe).joined(separator: " | "))" })
        section("the same DOI twice in one issue", sameDOITwice.map { "\(safe($0.issue)): \(displaySafeInvisible($0.title, max: 300))" })
        section("in the progress file but not on the list", notOnTheList.map(safe))
        section("not on the website's page of all issues any more", notShown.map(safe))
        section("on two websites", onTwoWebsites.map(safe))
        section("read again under another name or address, counted once", listedTwice.map(safe))
        section("no article, on a person's word: look at the note", noArticles.map(safe))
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
