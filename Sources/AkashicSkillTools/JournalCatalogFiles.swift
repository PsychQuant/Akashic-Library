import Foundation
import AkashicCore

/// 期別清單的一期。`url` 是空字串的，是網站明說沒有的那一期（人以 `mark` 記下）。
public struct JournalIssue: Codable, Equatable {
    public var year: String
    public var volume: String
    /// 網站上的原文，例如 `Issue 3 June 2026`
    public var label: String
    /// 含主機的完整網址，不含 `#`
    public var url: String
    /// 最近一次取清單時，「所有卷期」頁上沒有它（只在 true 時寫）。期別留著：那一頁可能只畫出一部分
    public var notShown: Bool?

    public init(year: String, volume: String, label: String, url: String, notShown: Bool? = nil) {
        self.year = year; self.volume = volume; self.label = label; self.url = url; self.notShown = notShown
    }

    /// 進度檔以它對到清單：年、卷、期別原文與網址四樣都相同。只看網址不夠：網站會把同一個網址改給下一期（`…/issue/current`），
    /// 也會讓兩期連到同一頁；只看名稱也不夠：同一卷可以有兩項都叫 `Supplement`。值裡沒有 tab（讀進來時空白都折成一個）。
    public var key: String { [year, volume, label, url].joined(separator: "\t") }

    /// 同一卷、同一個期別原文（標點與大小寫不算）。
    func isCalled(_ label: String, volume: String) -> Bool { JournalText.words(self.volume) == JournalText.words(volume) && JournalText.words(self.label) == JournalText.words(label) }
}

/// `issues.json`：這個資料夾讀的是哪一個「所有卷期」頁、列了哪些期別。
public struct JournalIssueList: Codable, Equatable {
    /// 「所有卷期」頁的網址
    public var source: String
    /// 最後一次取清單的時間
    public var retrieved: String
    public var issues: [JournalIssue]

    public init(source: String, retrieved: String, issues: [JournalIssue]) {
        self.source = source; self.retrieved = retrieved; self.issues = issues
    }

    /// 人指名的那一項：卷與期別原文，另外給了年或網址就也要相同。沒有是 nil；不只一項時說出怎麼分。
    func named(year: String?, volume: String, label: String, url: String?) throws -> JournalIssue? {
        let hits = issues.filter { i in
            i.isCalled(label, volume: volume) && year.map { JournalText.words($0) == JournalText.words(i.year) } != false && url.map { JournalText.address(JournalText.withoutFragment($0)) == i.url } != false
        }
        guard hits.count > 1 else { return hits.first }
        guard Set(hits.map { JournalText.words($0.year) }).count == 1 else { throw SkillToolError.failure("\(hits.count) issues on the list have this volume and label: give --year too") }
        let addresses = hits.map { $0.url.isEmpty ? "one without an address" : $0.url }.joined(separator: " and ")
        throw SkillToolError.failure("\(hits.count) issues on the list have this year, volume and label: give the address of the one you mean with --url-file. They are \(displaySafeInvisible(addresses, max: 1000))")
    }
}

/// 一篇文章在目錄頁上的樣子：值照頁面印的，不推導、不改寫。頁面沒有的是 nil。
public struct JournalArticle: Codable, Equatable {
    public var section: String?
    public var title: String
    public var authors: [String]
    public var pages: String?
    public var doi: String?
    /// 頁面印的日期（多半是線上日期，不是卷期日期）
    public var published: String?
    /// 完整網址，含查詢參數
    public var url: String

    public init(section: String? = nil, title: String, authors: [String] = [], pages: String? = nil, doi: String? = nil, published: String? = nil, url: String) {
        self.section = section; self.title = title; self.authors = authors; self.pages = pages; self.doi = doi; self.published = published; self.url = url
    }
}

/// 一期的狀態（規格 journal-catalog「Every issue SHALL have a state」的四種；沒有那一行就是沒讀到）。
public enum JournalIssueState: String, Codable, CaseIterable {
    case read, absent, empty, mismatch
    /// 完成的只有 `read` 與 `absent`
    public var done: Bool { self == .read || self == .absent }
}

/// `progress.ndjson` 的一行。
public struct JournalProgressLine: Codable, Equatable {
    public var url: String
    public var year: String
    public var volume: String
    public var label: String
    public var retrieved: String
    public var status: JournalIssueState
    public var count: Int
    /// 頁面上的卷期標題；沒找到是 nil
    public var heading: String?
    /// 這一期的目錄有幾頁
    public var contentPages: Int?
    /// 人的判斷（`mark`）：看到什麼、在哪裡
    public var note: String?
    /// 人看過、說 `heading` 是網站印錯的，這一頁就是這一期（只在 true 時寫）：下一次 `read` 遇到同一個標題就採用
    public var headingAccepted: Bool?
    /// 人認可過 `heading` 之後，頁面又顯示的另一個標題：再 `mark` 一次，認可的就是這一個
    public var headingSeen: String?
    public var articles: [JournalArticle]

    public init(issue: JournalIssue, retrieved: String, status: JournalIssueState, heading: String? = nil, contentPages: Int? = nil, note: String? = nil,
                headingAccepted: Bool? = nil, articles: [JournalArticle] = []) {
        url = issue.url; year = issue.year; volume = issue.volume; label = issue.label
        self.retrieved = retrieved; self.status = status; count = articles.count
        self.heading = heading; self.contentPages = contentPages; self.note = note; self.headingAccepted = headingAccepted; self.articles = articles
    }

    public var issue: JournalIssue { JournalIssue(year: year, volume: volume, label: label, url: url) }
}

/// 一個期刊網站的資料夾：`issues.json`、`progress.ndjson`、`layout.json`，讀取期間另有 `tab.txt`（自己的分頁的記號）、`.page-before`
/// （換頁之前分頁上有哪些文章）、`.last-request`（最後一次對網站發請求的時間）、`.stopped-at`（試過而沒有讀完的期別：結束碼、第幾次與分頁的網址）與 `.lock`。
///
/// 每一次寫都是同目錄暫存檔加 `rename`（`OutputFile.replace`）：中斷時留下的是上一次完整的檔，不會有半行。
public struct JournalFolder {
    public let path: String
    public init(path: String) { self.path = path }

    var issuesFile: String { path + "/issues.json" }
    var progressFile: String { path + "/progress.ndjson" }
    var layoutFile: String { path + "/layout.json" }
    var tabFile: String { path + "/tab.txt" }
    var beforeFile: String { path + "/.page-before" }
    var requestFile: String { path + "/.last-request" }
    var stoppedFile: String { path + "/.stopped-at" }

    public func create() throws {
        do { try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true) } catch {
            throw SkillToolError.failure("cannot create the folder \(displaySafeInvisible(path, max: 300)): \(displaySafeError(error, max: 200))")
        }
    }

    /// 同一個資料夾一次只有一個讀取：兩個行程同時讀就不是「一個分頁、一次一頁」。拿不到鎖回 nil。回傳的檔案描述子由呼叫端關。
    func lock() throws -> Int32? {
        let fd = open(path + "/.lock", O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard fd >= 0 else {
            throw SkillToolError.failure(errno == ENOENT ? "there is no folder \(displaySafeInvisible(path, max: 300)): run journal-toc list first"
                                                         : "cannot open the lock file in \(displaySafeInvisible(path, max: 300)): \(displaySafeInvisible(String(cString: strerror(errno)), max: 200))")
        }
        guard flock(fd, LOCK_EX | LOCK_NB) != 0 else { return fd }
        let code = errno
        close(fd)
        if code == EWOULDBLOCK { return nil }
        throw SkillToolError.failure("cannot lock the folder \(displaySafeInvisible(path, max: 300)): \(displaySafeInvisible(String(cString: strerror(code)), max: 200))")
    }

    private func data(_ file: String) throws -> Data? {
        guard FileManager.default.fileExists(atPath: file) else { return nil }
        do { return try Data(contentsOf: URL(fileURLWithPath: file)) } catch {
            throw SkillToolError.failure("cannot read \(displaySafeInvisible(file, max: 300)): \(displaySafeError(error, max: 200))")
        }
    }

    // MARK: 期別清單

    public func list() throws -> JournalIssueList? {
        guard let data = try data(issuesFile) else { return nil }
        do { return try JSONDecoder().decode(JournalIssueList.self, from: data) } catch {
            throw SkillToolError.failure("\(displaySafeInvisible(issuesFile, max: 300)) is not a list this command wrote: \(displaySafeError(error, max: 200))")
        }
    }

    func write(_ list: JournalIssueList) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try OutputFile.replace(path: issuesFile, with: try encoder.encode(list) + Data("\n".utf8))
    }

    // MARK: 進度

    /// 進度檔的每一行。讀不懂的行具名失敗、不略過：略過一行等於把讀過的一期說成沒讀過，或反過來。
    public func progress() throws -> [JournalProgressLine] {
        guard let data = try data(progressFile) else { return [] }
        let decoder = JSONDecoder()
        var lines: [JournalProgressLine] = []
        var seen = Set<String>()
        for (i, raw) in data.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false).enumerated() where !raw.isEmpty {
            let line: JournalProgressLine
            do { line = try decoder.decode(JournalProgressLine.self, from: Data(raw)) } catch {
                throw SkillToolError.failure("line \(i + 1) of \(displaySafeInvisible(progressFile, max: 300)) is not a line this command wrote: \(displaySafeError(error, max: 200))")
            }
            guard line.count == line.articles.count else {
                throw SkillToolError.failure("line \(i + 1) of \(displaySafeInvisible(progressFile, max: 300)) says \(line.count) articles and holds \(line.articles.count)")
            }
            guard seen.insert(line.issue.key).inserted else {
                throw SkillToolError.failure("line \(i + 1) of \(displaySafeInvisible(progressFile, max: 300)) is a second line for \(displaySafeInvisible(line.volume + " " + line.label, max: 120)): one line for each issue")
            }
            lines.append(line)
        }
        return lines
    }

    func write(_ lines: [JournalProgressLine]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var data = Data()
        for line in lines { data.append(try encoder.encode(line)); data.append(UInt8(ascii: "\n")) }
        try OutputFile.replace(path: progressFile, with: data)
    }

    /// 寫下一期的結果：同一期的舊行換掉，新的接在最後。
    func record(_ line: JournalProgressLine) throws {
        try write(try progress().filter { $0.issue.key != line.issue.key } + [line])
    }

    // MARK: 版面與分頁

    public func layout() throws -> JournalLayout? { try data(layoutFile).map(JournalLayout.parse) }

    func writeLayout(_ text: Data) throws { try OutputFile.replace(path: layoutFile, with: text) }

    /// 上一次留下的分頁可能帶著的記號（一行一個，舊的在前）；形狀不對的當成沒有。
    func marks() throws -> [String] {
        guard let data = try data(tabFile) else { return [] }
        return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init).filter { FulltextFetch.markShapeProblem($0) == nil }
    }

    func write(marks: [String]) throws { try OutputFile.replace(path: tabFile, with: Data(marks.map { $0 + "\n" }.joined().utf8)) }

    /// 分頁沒有了：記號與換頁之前的文章一起忘掉。
    func forgetMarks() { unlink(tabFile); unlink(beforeFile) }

    /// 換頁之前分頁上有哪些文章（網址，一行一個）。寫下來是因為執行可能在換頁與採用之間中斷，下一次接著用同一個分頁。
    func pageBefore() throws -> Set<String> { Set(try data(beforeFile).map { String(decoding: $0, as: UTF8.self).split(separator: "\n").map(String.init) } ?? []) }

    func write(pageBefore articles: Set<String>) throws { try OutputFile.replace(path: beforeFile, with: Data(articles.sorted().map { $0 + "\n" }.joined().utf8)) }

    /// 最後一次對網站發請求的時間（1970 年起的秒數）；沒有或讀不懂就 nil。
    func lastRequest() -> Double? { (try? data(requestFile)).flatMap { $0 }.flatMap { Double(String(decoding: $0, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)) } }

    func write(lastRequest time: Double) throws { try OutputFile.replace(path: requestFile, with: Data("\(time)\n".utf8)) }

    /// 試過一期而沒有讀完的那一次：結束碼、這個資料夾的第幾次（越大越晚；不記時間，時鐘會往回調）、分頁那時要去的網址。
    struct Stopped: Equatable { var code: Int32; var order: Int; var address: String }

    /// 試過而沒有讀完的期別（一行一期：結束碼、第幾次、網址、`JournalIssue.key`，以 tab 隔開）。讀不懂的行略過：它只影響次序。
    func stoppedAt() throws -> [String: Stopped] {
        let lines = try data(stoppedFile).map { String(decoding: $0, as: UTF8.self).split(separator: "\n") } ?? []
        return Dictionary(lines.compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 3, omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 4, let code = Int32(parts[0]), let order = Int(parts[1]) else { return nil }
            return (parts[3], Stopped(code: code, order: order, address: parts[2]))
        }, uniquingKeysWith: { $1 })
    }

    func write(stoppedAt issues: [String: Stopped]) throws {
        let lines = issues.sorted { $0.key < $1.key }.map { "\($0.value.code)\t\($0.value.order)\t\($0.value.address)\t\($0.key)\n" }   // display-safe-exempt: $0.key 與網址寫進這個資料夾自己的檔，不印出來
        try OutputFile.replace(path: stoppedFile, with: Data(lines.joined().utf8))
    }

    /// 還沒有進度檔就寫一份空的。
    func startProgress() throws { if !FileManager.default.fileExists(atPath: progressFile) { try write([JournalProgressLine]()) } }

    // MARK: 合併

    /// 新取的清單併進舊的：網站這次列的全部收下；舊的一項若是這次的某一項，就由它取代，讀過的那一行跟著換成它的年、卷、期別與網址，不必重讀。
    /// 配不上的舊項目留著——有連結的記成 `notShown`（頁面可能只畫出一部分），人標過 `absent` 的照舊。
    ///
    /// 一項只配一項，而且期別的每一個字都要相同（`JournalCatalogCheck.identity`）：網址也相同；或換了網址，而這一期有期號，在舊的與新的清單裡都恰好一項——
    /// 沒有期號的名稱（`Supplement`）同一卷可以有好幾個，分不出是不是同一個。有一個字不同就不配，寧可重讀一期，不把一期的文章算到另一期。
    /// 人記的 `absent`（沒有網址）這時可能有了連結（`mayBe`），就連同那一行拿掉，要讀：那一行沒有文章，不會算錯。
    static func merge(found: [JournalIssue], into old: JournalIssueList?, progress: [JournalProgressLine]) -> (issues: [JournalIssue], progress: [JournalProgressLine], new: Int) {
        let before = old?.issues ?? []
        let names = before.map(JournalCatalogCheck.identity), foundNames = found.map(JournalCatalogCheck.identity)
        let byName = Dictionary(grouping: found.indices, by: { foundNames[$0] }), howMany = Dictionary(names.map { ($0, 1) }, uniquingKeysWith: +)
        var match: [Int: Int] = [:], taken = Set<Int>()
        func pair(_ fits: (Int, Int) -> Bool) {
            for i in before.indices where match[i] == nil {
                if let f = byName[names[i]]?.first(where: { !taken.contains($0) && fits(i, $0) }) { match[i] = f; taken.insert(f) }
            }
        }
        pair { before[$0].key == found[$1].key }
        pair { before[$0].url == found[$1].url }
        pair { i, _ in JournalCatalogCheck.parts(before[i]).number != nil && howMany[names[i]] == 1 && byName[names[i]]?.count == 1 }
        for i in before.indices where match[i] == nil && before[i].url.isEmpty {
            if let f = found.indices.first(where: { !taken.contains($0) && JournalCatalogCheck.mayBe(before[i], found[$0]) }) { match[i] = f; taken.insert(f) }
        }
        let kept = before.indices.filter { match[$0] == nil }.map { i -> JournalIssue in
            var issue = before[i]
            if !issue.url.isEmpty { issue.notShown = true }
            return issue
        }
        let now = Dictionary(match.map { (before[$0.key].key, found[$0.value]) }, uniquingKeysWith: { first, _ in first }), lineKeys = Set(progress.map(\.issue.key))
        let lines = progress.compactMap { line -> JournalProgressLine? in
            guard let issue = now[line.issue.key] else { return line }
            if line.status == .absent || line.url.isEmpty { return nil }
            guard issue.key != line.issue.key, !lineKeys.contains(issue.key) else { return line }
            var moved = line
            moved.year = issue.year; moved.volume = issue.volume; moved.label = issue.label; moved.url = issue.url
            return moved
        }
        return (found + kept, lines, found.count - taken.count)
    }

    // MARK: 人的判斷

    public enum Judgement: String, CaseIterable {
        /// 網站明說沒有這一期
        case absent
        /// 看過了，這一期沒有自己的文章：真的沒有，或網站給的是清單上另一項的同一份目錄、文章已經記在那一項
        case noArticles = "no-articles"
        /// 看過了，這一頁就是這一期，只是網站把卷期標題印錯
        case wrongHeading = "wrong-heading"
    }

    /// `mark`：記下人看過的判斷。`absent` 的期別不在清單上就加進去（沒有網址）；另外兩種要在清單上。已經讀到文章的那一行不會被蓋掉。
    /// `url`：同一年、卷、期別在清單上不只一項時，指出是哪一項。
    public func mark(_ judgement: Judgement, year: String?, volume: String, label: String, url: String? = nil, note: String, at time: String) throws -> JournalProgressLine {
        let note = JournalText.collapsed(WebRead.clean(note, limit: 2000).text)
        guard !note.isEmpty else { throw SkillToolError.failure("a judgement needs a note: what was seen, and where") }
        guard let fd = try lock() else { throw SkillToolError.failure("another journal-toc is working in this folder") }
        defer { close(fd) }
        guard var list = try list() else { throw SkillToolError.failure("there is no issues.json in \(displaySafeInvisible(path, max: 300)): run journal-toc list first") }
        let named = JournalIssue(year: JournalText.collapsed(year ?? ""), volume: JournalText.collapsed(volume), label: JournalText.collapsed(label), url: "")
        let hit = try list.named(year: year, volume: volume, label: label, url: url)
        let lines = try progress()   // 在寫任何檔之前讀：進度檔壞了就什麼都不改
        let issue: JournalIssue
        var heading: String?
        if let hit {
            guard judgement != .absent || hit.url.isEmpty || hit.notShown == true else {
                throw SkillToolError.failure("the website links to this issue (\(displaySafeInvisible(hit.url, max: 300))), so it is not absent")
            }
            guard judgement != .noArticles || !hit.url.isEmpty else {
                throw SkillToolError.failure("this issue has no address, so there is no page of it that could be looked at: it stays absent")
            }
            let line = lines.first { $0.issue.key == hit.key }
            if let line, !line.articles.isEmpty {
                throw SkillToolError.failure("this issue was read and has \(line.articles.count) articles: nothing was changed. To read it again, give journal-toc read its --volume and --label")
            }
            if judgement == .wrongHeading {
                guard let line, line.status == .mismatch, let shown = line.headingSeen ?? line.heading else {
                    throw SkillToolError.failure("only an issue with the state mismatch and a heading on its page can have a wrong heading: run journal-toc read first")
                }
                heading = shown
            }
            issue = hit
        } else {
            guard judgement == .absent, url == nil else { throw SkillToolError.failure("no issue on the list has this volume and label\(url == nil ? "" : ", and this address")") }
            guard !JournalText.words(named.year).isEmpty, !JournalText.words(volume).isEmpty, !JournalText.words(label).isEmpty else {
                throw SkillToolError.failure("an issue that is not on the list needs a year, a volume and a label")
            }
            // 多半是少打了月份或 `Part 1`：加進去會讓真的那一期看起來有兩筆
            if let close = list.issues.first(where: { JournalCatalogCheck.mayBe(named, $0) }) {
                throw SkillToolError.failure("the list has this volume and number as \"\(displaySafeInvisible(close.label, max: 300))\": give that label")
            }
            issue = named
            list.issues.append(issue)
        }
        let state: JournalIssueState = judgement == .absent ? .absent : judgement == .noArticles ? .read : .mismatch
        let line = JournalProgressLine(issue: issue, retrieved: time, status: state, heading: heading, note: note, headingAccepted: judgement == .wrongHeading ? true : nil)
        try record(line)
        // 新加的一項：清單最後才寫。寫不進去就把那一行也拿掉——拒絕的時候兩個檔都和原來一樣
        if hit == nil { do { try write(list) } catch { try? write(lines); throw error } }
        return line
    }
}
