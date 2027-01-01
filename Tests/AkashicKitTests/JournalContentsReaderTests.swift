import XCTest
@testable import AkashicSkillTools

/// `akashic journal-toc list` 與 `read`（#958）的每一條路徑，對假的 Safari 跑。
final class JournalContentsReaderTests: XCTestCase {
    private typealias Code = JournalContentsReader.ExitCode
    private static let index = "https://journal.example.org/core/journals/j/all-issues"
    private static let long = String(repeating: "Contents of the journal. ", count: 20)
    private var folder: JournalFolder!
    private var sleeps: [Double] = []
    private var said: [String] = []

    override func setUpWithError() throws {
        folder = JournalFolder(path: FileManager.default.temporaryDirectory.appendingPathComponent("journal-toc-\(UUID().uuidString)").path)
        try folder.create()
        sleeps = []; said = []
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(atPath: folder.path) }

    // MARK: 材料

    private func url(_ name: String) -> String { "https://journal.example.org/core/journals/j/issue/\(name)" }

    private func issue(_ volume: String, _ number: Int, _ when: String) -> JournalIssue {
        JournalIssue(year: String(when.suffix(4)), volume: volume, label: "Issue \(number) \(when)", url: url("\(volume)-\(number)"))
    }

    private var four: [JournalIssue] { [issue("90", 1, "March 2025"), issue("90", 2, "April 2025"), issue("90", 3, "June 2025"), issue("90", 4, "September 2025")] }

    private func keep(_ issues: [JournalIssue], done: [JournalProgressLine] = []) throws {
        try folder.write(JournalIssueList(source: Self.index, retrieved: "2027-01-02T00:00:00+09:00", issues: issues))
        try folder.write(done)
        try folder.writeLayout(Data(JournalLayout.cambridgeCore.utf8))
    }

    private func article(_ name: String) -> JournalArticle { JournalArticle(title: name, url: "https://journal.example.org/core/journals/j/article/\(name)") }

    /// 收集運算式交回的一頁：內建版面的兩個標題位置是〔旁邊的卷期、大標題〕。
    private func body(_ heading: String, beside: String? = nil, articles: ClosedRange<Int>? = 1...2, of name: String = "a", page: (Int, Int)? = nil) -> [String: Any] {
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

    private func page(_ issue: JournalIssue) -> FakeSafari.Page {
        let words = issue.label.split(separator: " ")
        return .init(bodies: [body("Volume \(issue.volume) - Issue \(words[1]) - \(words[2...].joined(separator: " "))", of: "\(issue.volume)-\(words[1])")])
    }

    private func site(_ issues: [JournalIssue]) -> FakeSafari { FakeSafari(Dictionary(uniqueKeysWithValues: issues.map { ($0.url, page($0)) })) }

    private func reader(_ browser: FakeSafari) -> JournalContentsReader {
        JournalContentsReader(browser: browser, profile: FakeSafari.profile, folder: folder, sleeper: { self.sleeps.append($0) },
                              out: { self.said.append($0) }, err: { self.said.append($0) })
    }

    private func state(_ issue: JournalIssue) throws -> JournalIssueState? { try folder.progress().first { $0.issue.key == issue.key }?.status }

    // MARK: 讀

    // spectra-scenario: journal-catalog / A run continues where an earlier one stopped / Only the issues that are not done are opened
    func testOnlyTheIssuesThatAreNotDoneAreOpened() throws {
        let issues = Array(four.prefix(3))
        try keep(issues, done: [JournalProgressLine(issue: issues[0], retrieved: "t", status: .read, articles: [article("x")])])
        let safari = site(issues)
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(safari.requests, [issues[1].url, issues[2].url])
        XCTAssertEqual(try folder.progress().map(\.url), issues.map(\.url))
        XCTAssertEqual(try folder.progress().map(\.count), [1, 2, 2])
        XCTAssertEqual(safari.pauses, 1, "兩頁之間停一次，第一頁之前不停")
        XCTAssertEqual(safari.tabs, ["https://user.example/mine"], "做完要關掉自己的分頁，別人的不動")
    }

    /// 欄位照頁面印的存：頁碼去掉「pp.」，其餘不動；`--max` 只讀指定的期數。
    func testTheFieldsAreKeptAsPrintedAndMaxLimitsTheRun() throws {
        try keep(four)
        let safari = site(four)
        XCTAssertEqual(reader(safari).read(max: 1, layoutText: nil), Code.done)
        let line = try XCTUnwrap(folder.progress().first)
        XCTAssertEqual(try folder.progress().count, 1)
        XCTAssertEqual(line.heading, "Volume 90 - Issue 1 - March 2025")
        XCTAssertEqual(line.articles.first, JournalArticle(section: "Articles", title: "Title 1", authors: ["A. Author"], pages: "1-1", doi: "10.9999/90-1.1", published: "1 January 2025",
                                                           url: "https://journal.example.org/core/journals/j/article/90-1-1"))
        XCTAssertTrue(said.contains("3 issues left"), said.joined(separator: "\n"))
    }

    // spectra-scenario: journal-catalog / The page shows another issue / The heading is wrong twice
    func testTheHeadingIsWrongTwice() throws {
        try keep(four)
        let safari = site(four)
        safari.pages[four[0].url] = page(four[2])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.look)
        let line = try XCTUnwrap(folder.progress().first)
        XCTAssertEqual([line.status.rawValue, line.heading, String(line.articles.count)], ["mismatch", "Volume 90 - Issue 3 - June 2025", "0"])
        XCTAssertEqual(safari.requests, [four[0].url], "重讀的是同一頁，不再發請求")
        XCTAssertEqual(safari.tabs.count, 2, "停下時分頁留著")
        // 重跑先讀還沒讀過的，最後才回到它
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.look)
        XCTAssertEqual(safari.requests.dropFirst().map { $0 }, [four[1].url, four[2].url, four[3].url, four[0].url])
        XCTAssertEqual(try four.map { try state($0) }, [.mismatch, .read, .read, .read])
    }

    // spectra-scenario: journal-catalog / The page shows another issue / The heading is right at the second reading
    func testTheHeadingIsRightAtTheSecondReading() throws {
        try keep([four[0]])
        let safari = site(four)
        safari.pages[four[0].url] = .init(bodies: page(four[2]).bodies + page(four[0]).bodies)
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done)
        XCTAssertEqual(try folder.progress().first?.articles.map(\.doi), ["10.9999/90-1.1", "10.9999/90-1.2"])
        XCTAssertEqual(safari.requests.count, 1)
    }

    // spectra-scenario: journal-catalog / The page shows another issue / A special issue prints its number beside its name
    func testASpecialIssuePrintsItsNumberBesideItsName() throws {
        let special = JournalIssue(year: "2022", volume: "87", label: "Issue 2 (Special Issue on Forecasting) June 2022", url: url("87-2"))
        try keep([special])
        let safari = FakeSafari([special.url: .init(bodies: [body("Special Issue on Forecasting", beside: "Volume 87 - Issue 2 - June 2022")])])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try state(special), .read)
    }

    // spectra-scenario: journal-catalog / The contents span two pages / Twenty-six articles on two pages
    func testTwentySixArticlesOnTwoPages() throws {
        try keep([four[0]])
        let heading = "Volume 90 - Issue 1 - March 2025"
        let second = four[0].url + "?pageNum=2"
        let safari = FakeSafari([four[0].url: .init(bodies: [body(heading, articles: 1...20, of: "90-1", page: (1, 2))]),
                                 second: .init(bodies: [body(heading, articles: 21...26, of: "90-1", page: (2, 2))])])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        let line = try XCTUnwrap(folder.progress().first)
        XCTAssertEqual([line.count, line.contentPages], [26, 2])
        XCTAssertEqual(line.status, .read)
        XCTAssertEqual(safari.requests, [four[0].url, second])
    }

    // spectra-scenario: journal-catalog / The contents span two pages / The run stops before the second page
    func testTheRunStopsBeforeTheSecondPage() throws {
        try keep([four[0]])
        let safari = FakeSafari([four[0].url: .init(bodies: [body("Volume 90 - Issue 1 - March 2025", articles: 1...20, of: "90-1", page: (1, 2))]),
                                 four[0].url + "?pageNum=2": .init(bodies: [["text": "Too many requests"]], loads: false)])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.pause)
        XCTAssertEqual(try folder.progress(), [])
    }

    /// 換到第二頁，內容還是第一頁：標題相同，只有頁碼看得出來。等一下再讀一次；第二次仍是第一頁就停，不少收。
    func testTheSecondPageStillShowsTheFirst() throws {
        try keep([four[0]])
        let heading = "Volume 90 - Issue 1 - March 2025"
        let first = body(heading, articles: 1...20, of: "90-1", page: (1, 2)), second = body(heading, articles: 21...26, of: "90-1", page: (2, 2))
        let safari = FakeSafari([four[0].url: .init(bodies: [first]), four[0].url + "?pageNum=2": .init(bodies: [first, second])])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.progress().map(\.count), [26])

        try keep([four[0]])
        XCTAssertEqual(reader(FakeSafari([four[0].url: .init(bodies: [first]), four[0].url + "?pageNum=2": .init(bodies: [first])])).read(max: nil, layoutText: nil), Code.look)
        XCTAssertEqual(try folder.progress(), [])
    }

    /// 頁面有下一頁的連結，卻沒有說自己是第幾頁：不當成讀完。
    func testFurtherPagesWithoutAPositionStopTheRun() throws {
        try keep([four[0]])
        var first = body("Volume 90 - Issue 1 - March 2025", of: "90-1", page: (1, 2))
        first["positions"] = []
        XCTAssertEqual(reader(FakeSafari([four[0].url: .init(bodies: [first])])).read(max: nil, layoutText: nil), Code.look)
        XCTAssertEqual(try folder.progress(), [])
    }

    // spectra-scenario: journal-catalog / The layout finds no articles / Two empty issues in a row
    func testTwoEmptyIssuesInARow() throws {
        try keep(four)
        let safari = site(four)
        for i in four { safari.pages[i.url]!.bodies[0]["entries"] = [] }
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.look)
        XCTAssertEqual(try folder.progress().map(\.status), [.empty, .empty])
        XCTAssertEqual(safari.requests, [four[0].url, four[1].url])
    }

    // MARK: 停下

    // spectra-scenario: journal-catalog / This computer is busy / The tab arrives at the third try
    func testTheTabArrivesAtTheThirdTry() throws {
        try keep(Array(four.prefix(2)))
        let safari = site(four)
        safari.late[four[1].url] = 2
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        let waits = sleeps.filter { $0 > 1 }
        XCTAssertEqual(waits.count, 2)
        XCTAssertLessThan(waits[0], waits[1])
        XCTAssertEqual(safari.requests, [four[0].url, four[1].url, four[1].url, four[1].url])
        XCTAssertEqual(safari.calls.filter { $0.first == "open" }.count, 1, "重試在同一個分頁")
    }

    // spectra-scenario: journal-catalog / This computer is busy / The computer stays busy
    func testTheComputerStaysBusy() throws {
        try keep(Array(four.prefix(2)))
        let safari = site(four)
        safari.late[four[1].url] = 1000
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.computer)
        XCTAssertEqual(try folder.progress().map(\.url), [four[0].url])
        XCTAssertEqual(sleeps.filter { $0 > 1 }, JournalContentsReader.retryWaits)
        // 下一次執行用的是同一個分頁
        safari.late = [:]
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(safari.calls.filter { $0.first == "open" }.count, 1)
    }

    /// 看一次分頁要 10 秒時，只看 18 次：等的是三分鐘，不是 180 次。
    func testWaitingForTheTabIsLimitedByTheClock() throws {
        try keep([four[0]])
        let safari = site(four)
        safari.late[four[0].url] = 1
        var clock = Date(timeIntervalSince1970: 0)
        let run = JournalContentsReader(browser: safari, profile: FakeSafari.profile, folder: folder, sleeper: { clock += $0 == 1 ? 10 : $0 }, now: { clock }, out: { _ in }, err: { self.said.append($0) })
        XCTAssertEqual(run.read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertLessThan(safari.calls.filter { $0.first == "documents" }.count, 30)
    }

    // spectra-scenario: journal-catalog / The website is suspicious / A human check and a block have different exit codes
    func testAHumanCheckAndABlockHaveDifferentExitCodes() throws {
        for (text, code) in [("Verify you are human", Code.humanCheck), ("Too many requests", Code.pause)] {
            try keep(four)
            let safari = site(four)
            safari.pages[four[0].url] = .init(bodies: [["text": text]], loads: false)
            XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), code, text)
            XCTAssertEqual(safari.requests, [four[0].url], text)
            XCTAssertEqual(safari.tabs.count, 2, text)
            XCTAssertEqual(sleeps.filter { $0 > 1 }, [], "不重試：\(text)")
            try? FileManager.default.removeItem(atPath: folder.tabFile)
        }
    }

    // spectra-scenario: journal-catalog / The website is suspicious / The sign is still there at the next run
    func testTheSignIsStillThereAtTheNextRun() throws {
        try keep(four)
        let safari = site(four)
        let good = safari.pages[four[0].url]!
        safari.pages[four[0].url] = .init(bodies: [["text": "Verify you are human"]], loads: false)
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.humanCheck)
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.humanCheck)
        XCTAssertEqual(safari.requests, [four[0].url], "第二次沒有發請求")
        // 人驗證完，分頁顯示那一頁：接著讀，那一頁不再要一次
        safari.pages[four[0].url] = good
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(safari.requests, four.map(\.url))
    }

    /// 停下的分頁停在清單那一頁：剛載入的直接讀，很久以前載入的重新要一次。
    func testAnOldPageInTheTabIsLoadedAgain() throws {
        for (old, requests) in [(false, 1), (true, 2)] {
            try? FileManager.default.removeItem(atPath: folder.path)
            try folder.create()
            let safari = FakeSafari([Self.index: .init(bodies: [["text": Self.long, "issues": []], indexBody(four)])])
            XCTAssertEqual(list(safari), Code.look)
            safari.pages[Self.index]!.old = old
            XCTAssertEqual(list(safari), Code.done, said.joined(separator: "\n"))
            XCTAssertEqual(safari.requests.count, requests, "old=\(old)")
        }
    }

    // spectra-scenario: journal-catalog / The website is suspicious / The tab ends up on another host
    func testTheTabEndsUpOnAnotherHost() throws {
        try keep(four)
        let safari = site(four)
        safari.lands[four[0].url] = "https://elsewhere.example.net/issue"
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.otherHost)
        XCTAssertEqual(try folder.progress(), [])
        XCTAssertEqual(safari.tabs.count, 2)
    }

    /// 讀到一半分頁被關掉：停下，不自己再開；重跑才另開一個。
    func testAClosedTabEndsTheRun() throws {
        try keep(four)
        let safari = site(four)
        let run = JournalContentsReader(browser: safari, profile: FakeSafari.profile, folder: folder, sleeper: { _ in }, out: { _ in safari.tabs.removeLast() }, err: { self.said.append($0) })
        XCTAssertEqual(run.read(max: nil, layoutText: nil), Code.computer)
        XCTAssertEqual(safari.requests, [four[0].url])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
    }

    /// 網站把網址的 `#` 之後去掉：認不出自己的分頁，說明原因、不重試。
    func testAWebsiteThatRemovesTheMarkIsNamed() throws {
        try keep(four)
        let safari = site(four)
        safari.removesFragment = true
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.look)
        XCTAssertEqual(safari.requests.count, 1)
        XCTAssertTrue(said.joined().contains("removes the end of the address"), said.joined(separator: "\n"))
    }

    /// 兩個行程不同時讀同一個資料夾。
    func testASecondRunInTheSameFolderIsRefused() throws {
        try keep(four)
        let fd = try XCTUnwrap(folder.lock())
        defer { close(fd) }
        let safari = site(four)
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.usage)
        XCTAssertEqual(safari.calls.count, 0)
    }

    // MARK: 期別清單

    private func indexBody(_ issues: [JournalIssue]) -> [String: Any] {
        ["text": Self.long, "issues": issues.map { ["url": $0.url, "text": $0.label, "group": "\($0.year) - Volume \($0.volume)"] }]
    }

    private func list(_ safari: FakeSafari, _ address: String = JournalContentsReaderTests.index) -> Int32 {
        reader(safari).list(index: address, layoutText: Data(JournalLayout.cambridgeCore.utf8))
    }

    // spectra-scenario: journal-catalog / The journal published another issue / One more issue than last time
    func testOneMoreIssueThanLastTime() throws {
        let before = Array(four.prefix(2))
        let lines = before.map { JournalProgressLine(issue: $0, retrieved: "t", status: .read, articles: [article("x")]) }
        try keep(before, done: lines)
        XCTAssertEqual(list(FakeSafari([Self.index: .init(bodies: [indexBody(Array(four.prefix(3)))])])), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.list()?.issues, Array(four.prefix(3)))
        XCTAssertEqual(try folder.progress(), lines)
        XCTAssertEqual(try JournalCatalogCheck(folders: [folder]).unfinished, [.init(issue: "2025 v90 Issue 3 June 2025", state: "not read", url: four[2].url)])
        XCTAssertTrue(said.contains("3 issues on the list, 1 new"), said.joined(separator: "\n"))
    }

    // spectra-scenario: journal-catalog / The journal published another issue / An absent issue has a link now
    func testAnAbsentIssueHasALinkNow() throws {
        let gone = JournalIssue(year: "2025", volume: "90", label: "Issue 3 June 2025", url: ""), other = JournalIssue(year: "1942", volume: "7", label: "Issue 9", url: "")
        try keep([four[0], gone, other], done: [gone, other].map { JournalProgressLine(issue: $0, retrieved: "t", status: .absent, note: "the page says so") })
        XCTAssertEqual(list(FakeSafari([Self.index: .init(bodies: [indexBody([four[0], four[2]])])])), Code.done)
        XCTAssertEqual(try folder.list()?.issues, [four[0], four[2], other])
        XCTAssertEqual(try folder.progress().map(\.issue), [other])
    }

    // spectra-scenario: journal-catalog / The folder belongs to another page of all issues / The address of the index changed
    func testTheAddressOfTheIndexChanged() throws {
        try keep(four)
        let before = try Data(contentsOf: URL(fileURLWithPath: folder.issuesFile))
        let safari = site(four)
        XCTAssertEqual(list(safari, "https://journal.example.org/core/journals/k/all-issues"), Code.usage)
        XCTAssertEqual(safari.calls.count, 0)
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: folder.issuesFile)), before)
    }

    /// 清單有後續頁時每一頁都讀；連結在別的主機就停、檔案不變。
    func testEveryPageOfTheIndexIsReadAndALinkToAnotherHostIsRefused() throws {
        let second = Self.index + "?page=2"
        var first = indexBody([four[0]]), last = indexBody([four[1]])
        first["more"] = [["url": second, "text": "2"]]
        last["more"] = [["url": Self.index, "text": "1"]]
        let safari = FakeSafari([Self.index: .init(bodies: [first]), second: .init(bodies: [last])])
        XCTAssertEqual(list(safari), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.list()?.issues, Array(four.prefix(2)))
        XCTAssertEqual(safari.requests, [Self.index, second])

        // 第二頁第一次讀到的還是第一頁
        let slow = FakeSafari([Self.index: .init(bodies: [first]), second: .init(bodies: [first, last])])
        XCTAssertEqual(list(slow), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.list()?.issues, Array(four.prefix(2)))

        let kept = try folder.list()
        let foreign = JournalIssue(year: "2025", volume: "90", label: "Issue 9", url: "https://elsewhere.example.net/issue/9")
        XCTAssertEqual(list(FakeSafari([Self.index: .init(bodies: [indexBody([four[0], foreign])])])), Code.look)
        XCTAssertEqual(try folder.list(), kept)
    }

    // MARK: 真的網頁引擎

    /// 一個虛構的出版社：自己的選擇器、自己的標題寫法，DOI 在文章網址裡。
    private static let otherLayout = #"""
    {"name": "made-up-press",
     "index": {"issue": "ol.issues a", "group": "h3", "volume": "Vol\\. ([0-9]+)", "year": "\\(([0-9]{4})\\)", "label": "^(No\\. [0-9]+)"},
     "issue": {"headings": [{"selector": "header p.where", "expected": "Vol. {volume} {label}"}],
               "article": "h4 > a[href*=\"/doi/\"]", "section": "h2", "authors": "span.by",
               "pages": {"selector": "em", "pattern": "pages? (.+)"}, "doi": {"attribute": "href", "pattern": "/doi/(10\\.[0-9]+/.+)$"}}}
    """#

    // spectra-scenario: journal-catalog / A journal on another website / Another website is read with a layout file
    func testAnotherWebsiteIsReadWithALayoutFile() throws {
        let home = "https://press.example.com/jour/all"
        let filler = "<p>\(Self.long)</p>"
        let safari = FakeSafari([
            home: .init(html: "<h1>All issues</h1><h3>Vol. 12 (1998)</h3><ol class=issues><li><a href='/jour/12/2'>No. 2, autumn</a></li><li><a href='/jour/12/1'>No. 1, spring</a></li></ol>"
                        + "<h3>Vol. 11 (1997)</h3><ol class=issues><li><a href='/jour/11/1'>No. 1</a></li></ol>\(filler)"),
            "https://press.example.com/jour/12/2": .init(html: """
                <header><p class=where>Vol. 12, No. 2</p></header><h2>Articles</h2>
                <div><h4><a href='/doi/10.5555/mp.12.2.1'>On  the first
                  thing</a></h4><span class=by>Ann Example</span> and <span class=by>Bo Sample</span> <em>pages 101–118</em></div>
                <h2>Notes</h2><div><h4><a href='/doi/10.5555/mp.12.2.2'>A note</a></h4><em>page 119</em></div>\(filler)
                """)])
        let code = reader(safari).list(index: home, layoutText: Data(Self.otherLayout.utf8))
        XCTAssertEqual(code, Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.list()?.issues.map { [$0.year, $0.volume, $0.label, $0.url] },
                       [["1998", "12", "No. 2", "https://press.example.com/jour/12/2"], ["1998", "12", "No. 1", "https://press.example.com/jour/12/1"], ["1997", "11", "No. 1", "https://press.example.com/jour/11/1"]])
        XCTAssertEqual(reader(safari).read(max: 1, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.progress().first?.articles, [
            JournalArticle(section: "Articles", title: "On the first thing", authors: ["Ann Example", "Bo Sample"], pages: "101–118", doi: "10.5555/mp.12.2.1", url: "https://press.example.com/doi/10.5555/mp.12.2.1"),
            JournalArticle(section: "Notes", title: "A note", pages: "119", doi: "10.5555/mp.12.2.2", url: "https://press.example.com/doi/10.5555/mp.12.2.2")])
    }

    /// 內建的 Cambridge Core 版面對一份照量到的結構縮成的頁面：欄目、作者、頁碼、日期、DOI、分頁，與「同一篇有兩個連結」。
    func testTheBuiltInLayoutReadsTheStructureThatWasMeasured() throws {
        let item = { (id: String, title: String, pages: String) in """
            <ul class="details"><li class="title"><h5><a class="part-link" href="/core/journals/j/article/\(id)">\(title)</a></h5></li>
            <li class="author"><a href="/core/search?a=1">First Author</a>, <a href="/core/search?a=2">Second Author</a></li>
            <li class="published"><span>Published online by Cambridge University Press:</span> <span class="date">25 June 2026</span><span class="pages">, \(pages)</span></li>
            <li class="links"><a class="part-link" href="/core/journals/j/article/\(id)"></a><a data-doi="10.1017/psy.2026.\(id)" href="#">Cite</a></li></ul>
            """ }
        let html = """
            <div class="issue overview"><div><h2 class="heading_07">Volume 91 - Issue 5 - December 2026</h2></div></div>
            <h4 class="journal-article-listing-type">Theory and Methods</h4><div>\(item("1", "A <i>model</i>", "pp. 745-746"))</div><div>\(item("2", "Another", "p. 747"))</div>
            <h4 class="journal-article-listing-type">Erratum</h4><div>\(item("3", "Erratum", "pp. 748-749"))</div>
            <div class="pagination-centered"><p>Page 1 of 2</p><ul class="pagination"><li class="current"><a href="?pageNum=1">1</a></li><li><a href="?pageNum=2">2</a></li><li><a href="?pageNum=2">Next »</a></li></ul></div>
            <p>\(Self.long)</p>
            """
        let layout = try JournalLayout.parse(Data(JournalLayout.cambridgeCore.utf8))
        let page = try JournalContentsPage.parse(PageScripts.run(JournalContentsPage.issueExpression(layout.issue), html: html, at: url("91-5")))
        XCTAssertEqual(page.articles(layout.issue).map { [$0.section, $0.title, $0.authors.joined(separator: "|"), $0.pages, $0.doi, $0.published, $0.url] }, [
            ["Theory and Methods", "A model", "First Author|Second Author", "745-746", "10.1017/psy.2026.1", "25 June 2026", "https://journal.example.org/core/journals/j/article/1"],
            ["Theory and Methods", "Another", "First Author|Second Author", "747", "10.1017/psy.2026.2", "25 June 2026", "https://journal.example.org/core/journals/j/article/2"],
            ["Erratum", "Erratum", "First Author|Second Author", "748-749", "10.1017/psy.2026.3", "25 June 2026", "https://journal.example.org/core/journals/j/article/3"]])
        XCTAssertTrue(layout.judge(headings: page.headings, year: "2026", volume: "91", label: "Issue 5 December 2026").same)
        let position = try XCTUnwrap(page.position(layout.issue))
        XCTAssertEqual([position.page, position.of], [1, 2])
        XCTAssertEqual(page.more.map(\.text), ["1", "2", "Next »"])
        XCTAssertEqual(page.more[1].url, url("91-5") + "?pageNum=2")
    }

    /// 瀏覽器不認得的選擇器：說是版面的錯（64），不當成這台電腦慢而一直重試。
    func testABadSelectorIsTheFaultOfTheLayout() throws {
        try keep([four[0]])
        let text = JournalLayout.cambridgeCore.replacingOccurrences(of: #""h4.journal-article-listing-type""#, with: #""h4..x""#)
        let safari = FakeSafari([four[0].url: .init(html: "<div class='issue overview'><h2>Volume 90 - Issue 1 - March 2025</h2></div><p>\(Self.long)</p>")])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: Data(text.utf8)), Code.usage)
        XCTAssertEqual(sleeps.filter { $0 > 1 }, [])
        XCTAssertTrue(said.joined().contains("selector"), said.joined(separator: "\n"))
    }
}
