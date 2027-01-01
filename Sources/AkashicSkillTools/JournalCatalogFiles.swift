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

    public init(year: String, volume: String, label: String, url: String) {
        self.year = year; self.volume = volume; self.label = label; self.url = url
    }

    /// 進度檔以它對到清單：有網址就是網址，沒有就是卷與期別原文。
    public var key: String { url.isEmpty ? "\(volume)\n\(label)" : url }

    /// 同一卷、同一個期別原文（標點與大小寫不算）。
    func sameName(as other: JournalIssue) -> Bool {
        JournalText.words(volume) == JournalText.words(other.volume) && JournalText.words(label) == JournalText.words(other.label)
    }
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
    public var articles: [JournalArticle]

    public init(issue: JournalIssue, retrieved: String, status: JournalIssueState, heading: String? = nil, contentPages: Int? = nil, note: String? = nil,
                articles: [JournalArticle] = []) {
        url = issue.url; year = issue.year; volume = issue.volume; label = issue.label
        self.retrieved = retrieved; self.status = status; count = articles.count
        self.heading = heading; self.contentPages = contentPages; self.note = note; self.articles = articles
    }

    public var issue: JournalIssue { JournalIssue(year: year, volume: volume, label: label, url: url) }
}

/// 一個期刊網站的資料夾：`issues.json`、`progress.ndjson`、`layout.json`，讀取期間另有 `tab.txt`（自己的分頁的記號）與 `.lock`。
///
/// 每一次寫都是同目錄暫存檔加 `rename`（`OutputFile.replace`）：中斷時留下的是上一次完整的檔，不會有半行。
public struct JournalFolder {
    public let path: String
    public init(path: String) { self.path = path }

    var issuesFile: String { path + "/issues.json" }
    var progressFile: String { path + "/progress.ndjson" }
    var layoutFile: String { path + "/layout.json" }
    var tabFile: String { path + "/tab.txt" }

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
        if flock(fd, LOCK_EX | LOCK_NB) != 0 { close(fd); return nil }
        return fd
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

    func forgetMarks() { unlink(tabFile) }

    // MARK: 合併

    /// 新取的清單併進舊的：網站這次列的全部收下；人標過 `absent`、仍沒有連結的那幾期留著；這時有了連結的，連同它的 `absent` 那一行拿掉。
    static func merge(found: [JournalIssue], into old: JournalIssueList?, progress: [JournalProgressLine]) -> (issues: [JournalIssue], progress: [JournalProgressLine]) {
        let withoutLink = (old?.issues ?? []).filter(\.url.isEmpty)
        let linked = Set(withoutLink.filter { gone in found.contains { $0.sameName(as: gone) } }.map(\.key))
        return (found + withoutLink.filter { !linked.contains($0.key) }, progress.filter { !linked.contains($0.issue.key) })
    }

    // MARK: 人的判斷

    public enum Judgement: String, CaseIterable {
        /// 網站明說沒有這一期
        case absent
        /// 看過了，這一期確定沒有文章
        case noArticles = "no-articles"
    }

    /// `mark`：記下人看過的判斷。`absent` 的期別不在清單上就加進去（沒有網址）；`no-articles` 的要在清單上。
    public func mark(_ judgement: Judgement, year: String?, volume: String, label: String, note: String, at time: String) throws -> JournalProgressLine {
        let note = JournalText.collapsed(WebRead.clean(note, limit: 2000).text)
        guard !note.isEmpty else { throw SkillToolError.failure("a judgement needs a note: what was seen, and where") }
        guard let fd = try lock() else { throw SkillToolError.failure("another journal-toc is working in this folder") }
        defer { close(fd) }
        guard var list = try list() else { throw SkillToolError.failure("there is no issues.json in \(displaySafeInvisible(path, max: 300)): run journal-toc list first") }
        let named = JournalIssue(year: year ?? "", volume: volume, label: label, url: "")
        let hits = list.issues.filter { $0.sameName(as: named) }
        guard hits.count <= 1 else { throw SkillToolError.failure("\(hits.count) issues on the list have this volume and label") }
        let issue: JournalIssue
        if let hit = hits.first {
            guard judgement == .noArticles || hit.url.isEmpty else {
                throw SkillToolError.failure("the website links to this issue (\(displaySafeInvisible(hit.url, max: 300))), so it is not absent")
            }
            issue = hit
        } else {
            guard judgement == .absent else { throw SkillToolError.failure("no issue on the list has this volume and label") }
            guard let year, !JournalText.words(year).isEmpty, !JournalText.words(volume).isEmpty, !JournalText.words(label).isEmpty else {
                throw SkillToolError.failure("an issue that is not on the list needs a year, a volume and a label")
            }
            issue = named
            list.issues.append(issue)
            try write(list)
        }
        let line = JournalProgressLine(issue: issue, retrieved: time, status: judgement == .absent ? .absent : .read, note: note)
        try record(line)
        return line
    }
}
