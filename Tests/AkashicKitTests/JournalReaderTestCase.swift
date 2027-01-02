import XCTest
@testable import AkashicSkillTools

/// 讀期刊目錄的測試共用的材料：一個暫存的資料夾、四個期別、假的 Safari 與讀取器。
class JournalReaderTestCase: XCTestCase {
    typealias Code = JournalContentsReader.ExitCode
    static let index = "https://journal.example.org/core/journals/j/all-issues"
    static let long = String(repeating: "Contents of the journal. ", count: 20)
    var folder: JournalFolder!
    var sleeps: [Double] = []
    var said: [String] = []
    /// 給了就用這個時鐘，每問一次走一秒；沒給就是真的時間
    var clock: Date?

    override func setUpWithError() throws {
        folder = JournalFolder(path: FileManager.default.temporaryDirectory.appendingPathComponent("journal-toc-\(UUID().uuidString)").path)
        try folder.create()
        sleeps = []; said = []; clock = nil
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(atPath: folder.path) }

    // MARK: 材料

    func url(_ name: String) -> String { "https://journal.example.org/core/journals/j/issue/\(name)" }

    func issue(_ volume: String, _ number: Int, _ when: String) -> JournalIssue {
        JournalIssue(year: String(when.suffix(4)), volume: volume, label: "Issue \(number) \(when)", url: url("\(volume)-\(number)"))
    }

    var four: [JournalIssue] { [issue("90", 1, "March 2025"), issue("90", 2, "April 2025"), issue("90", 3, "June 2025"), issue("90", 4, "September 2025")] }

    func keep(_ issues: [JournalIssue], done: [JournalProgressLine] = []) throws {
        try folder.write(JournalIssueList(source: Self.index, retrieved: "2027-01-02T00:00:00+09:00", issues: issues))
        try folder.write(done)
        unlink(folder.stoppedFile)
        try folder.writeLayout(Data(JournalLayout.cambridgeCore.utf8))
    }

    /// 忘掉上一次執行：分頁的記號、停下的期別、最後一次請求的時間，與說過的話。
    func startOver() { folder.forgetMarks(); unlink(folder.stoppedFile); unlink(folder.requestFile); said = [] }

    func article(_ name: String) -> JournalArticle { JournalArticle(title: name, url: "https://journal.example.org/core/journals/j/article/\(name)") }

    /// 收集運算式交回的一頁：內建版面的兩個標題位置是〔旁邊的卷期、大標題〕。
    func body(_ heading: String, beside: String? = nil, articles: ClosedRange<Int>? = 1...2, of name: String = "a", page: (Int, Int)? = nil) -> [String: Any] {
        var b: [String: Any] = ["text": Self.long, "status": NSNull(), "headings": [beside.map { [$0] } ?? [], [heading]]]
        let numbers: [Int] = articles.map { Array($0) } ?? []
        b["entries"] = numbers.map { k in
            ["url": "https://journal.example.org/core/journals/j/article/\(name)-\(k)", "title": "Title \(k)", "section": "Articles", "authors": ["A. Author"],
             "pages": ", pp. \(k)-\(k)", "doi": "10.9999/\(name).\(k)", "published": "1 January 2025"] as [String: Any]
        }
        if let page {
            b["positions"] = ["Page \(page.0) of \(page.1)"]
            b["more"] = (1...page.1).map { ["url": url(name) + "?pageNum=\($0)", "text": String($0)] } + [["url": url(name) + "?pageNum=2", "text": "Next »"]]
        }
        return b
    }

    func page(_ issue: JournalIssue) -> FakeSafari.Page {
        let words = issue.label.split(separator: " ")
        return .init(bodies: [body("Volume \(issue.volume) - Issue \(words[1]) - \(words[2...].joined(separator: " "))", of: "\(issue.volume)-\(words[1])")])
    }

    func site(_ issues: [JournalIssue]) -> FakeSafari { FakeSafari(Dictionary(uniqueKeysWithValues: issues.map { ($0.url, page($0)) })) }

    func reader(_ browser: FakeSafari) -> JournalContentsReader {
        JournalContentsReader(browser: browser, profile: FakeSafari.profile, folder: folder, sleeper: { self.sleeps.append($0); self.clock?.addTimeInterval($0) }, now: { self.clock?.addTimeInterval(1); return self.clock ?? Date() },
                              out: { self.said.append($0) }, err: { self.said.append($0) })
    }

    func state(_ issue: JournalIssue) throws -> JournalIssueState? { try folder.progress().first { $0.issue.key == issue.key }?.status }

    func indexBody(_ issues: [JournalIssue]) -> [String: Any] {
        ["text": Self.long, "issues": issues.map { ["url": $0.url, "text": $0.label, "group": "\($0.year) - Volume \($0.volume)"] }]
    }

    func list(_ safari: FakeSafari, _ address: String = JournalReaderTestCase.index) -> Int32 {
        reader(safari).list(index: address, layoutText: Data(JournalLayout.cambridgeCore.utf8))
    }
}
