import XCTest
@testable import AkashicSkillTools

/// `akashic journal-toc list` 與 `read`（#958）讀得成的路徑，對假的 Safari 跑。停下與重來的在 `JournalContentsStopTests`。
final class JournalContentsReaderTests: JournalReaderTestCase {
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
        XCTAssertEqual(safari.pauses, 1, "重讀之前停頓")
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

    // spectra-scenario: journal-catalog / The contents span two pages / The second page brings nothing new
    func testTheSecondPageBringsNothingNew() throws {
        let heading = "Volume 90 - Issue 1 - March 2025"
        let first = body(heading, articles: 1...20, of: "90-1", page: (1, 2)), stale = body(heading, articles: 1...20, of: "90-1", page: (2, 2))
        let second = body(heading, articles: 21...26, of: "90-1", page: (2, 2))
        for (pages, code, counts) in [([stale, second], Code.done, [26]), ([stale], Code.look, [])] {
            try keep([four[0]])
            XCTAssertEqual(reader(FakeSafari([four[0].url: .init(bodies: [first]), four[0].url + "?pageNum=2": .init(bodies: pages)])).read(max: nil, layoutText: nil), code, said.joined(separator: "\n"))
            XCTAssertEqual(try folder.progress().map(\.count), counts)
        }
    }

    // spectra-scenario: journal-catalog / The contents span two pages / The second page states another number of pages
    func testTheSecondPageStatesAnotherNumberOfPages() throws {
        try keep([four[0]])
        let heading = "Volume 90 - Issue 1 - March 2025"
        let safari = FakeSafari([four[0].url: .init(bodies: [body(heading, articles: 1...20, of: "90-1", page: (1, 2))]),
                                 four[0].url + "?pageNum=2": .init(bodies: [body(heading, articles: 21...40, of: "90-1", page: (2, 3))])])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.look)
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

    // MARK: 重讀

    // spectra-scenario: journal-catalog / One issue is read again / A finished issue is read again
    func testAFinishedIssueIsReadAgain() throws {
        try keep(four, done: four.map { JournalProgressLine(issue: $0, retrieved: "t", status: .read, articles: [article("wrong")]) })
        let safari = site(four)
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil, only: (nil, "90", "Issue 2 April 2025")), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(safari.requests, [four[1].url])
        XCTAssertEqual(try folder.progress().filter { $0.articles.first?.title == "wrong" }.map(\.url), [four[0].url, four[2].url, four[3].url])
        XCTAssertEqual(try folder.progress().first { $0.url == four[1].url }?.articles.map(\.doi), ["10.9999/90-2.1", "10.9999/90-2.2"])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil, only: (nil, "90", "Issue 7")), Code.usage)
    }

    // spectra-scenario: journal-catalog / One issue is read again / The second reading finds nothing
    func testTheSecondReadingFindsNothing() throws {
        let line = JournalProgressLine(issue: four[0], retrieved: "t", status: .read, articles: [article("x")])
        try keep([four[0]], done: [line])
        for page in [page(four[2]), FakeSafari.Page(bodies: [body("Volume 90 - Issue 1 - March 2025", articles: nil)])] {
            let safari = site(four)
            safari.pages[four[0].url] = page
            XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil, only: (nil, "90", four[0].label)), Code.look)
            XCTAssertEqual(try folder.progress(), [line])
            folder.forgetMarks()
        }
    }

    // spectra-scenario: journal-catalog / The website printed a wrong heading / A person says that the page is right
    func testAPersonSaysThatThePageIsRight() throws {
        try keep([four[0]])
        let safari = site(four)
        safari.pages[four[0].url] = page(four[2])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.look)
        let marked = try folder.mark(.wrongHeading, year: nil, volume: "90", label: four[0].label, note: "The PDF of the first article says issue 1.", at: "t")
        XCTAssertEqual(marked.status, .mismatch, "還沒有讀到文章，不算完成")
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        let line = try XCTUnwrap(folder.progress().first)
        XCTAssertEqual([line.status.rawValue, line.heading, line.note, String(line.count)], ["read", "Volume 90 - Issue 3 - June 2025", "The PDF of the first article says issue 1.", "2"])
        // 網站後來改對了：不再說標題是印錯的
        safari.pages[four[0].url] = page(four[0])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil, only: (nil, "90", four[0].label)), Code.done)
        XCTAssertEqual(try folder.progress().first?.headingAccepted, nil)
        try folder.write([line])
        // 之後又變成別的標題，就不是人看過的那一個了
        safari.pages[four[0].url] = page(four[3])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil, only: (nil, "90", four[0].label)), Code.look)
        XCTAssertEqual(try folder.progress(), [line])
    }

    // spectra-scenario: journal-catalog / The website printed a wrong heading / The accepted heading is not there for once
    func testTheAcceptedHeadingIsNotThereForOnce() throws {
        let line = JournalProgressLine(issue: four[0], retrieved: "2027-01-01T00:00:00+09:00", status: .mismatch, heading: "Volume 90 - Issue 3 - June 2025", note: "looked", headingAccepted: true)
        try keep([four[0]], done: [line])
        let safari = site(four)
        safari.pages[four[0].url] = page(four[3])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.look)
        var kept = line
        kept.headingSeen = "Volume 90 - Issue 4 - September 2025"
        XCTAssertEqual(try folder.progress(), [kept])
        XCTAssertTrue(said.joined().contains("that judgement stays"), said.joined(separator: "\n"))
        // 標題對了而一篇都沒有抓到：判斷也留著
        safari.pages[four[0].url] = .init(bodies: [body("Volume 90 - Issue 1 - March 2025", articles: nil)])
        startOver()
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.look)
        XCTAssertEqual(try folder.progress(), [line])
        safari.pages[four[0].url] = page(four[2])
        startOver()
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.progress().map(\.note), ["looked"])
    }

    // spectra-scenario: journal-catalog / The website printed a wrong heading / The website printed another wrong heading later
    func testTheWebsitePrintedAnotherWrongHeadingLater() throws {
        try keep([four[0]], done: [JournalProgressLine(issue: four[0], retrieved: "t", status: .mismatch, heading: "Volume 90 - Issue 3 - June 2025", note: "looked", headingAccepted: true)])
        let safari = site(four)
        safari.pages[four[0].url] = .init(bodies: [body("Issue 1 - Marhc 2025", of: "90-1")])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.look)
        let again = try folder.mark(.wrongHeading, year: "2025", volume: "90", label: four[0].label, note: "another misprint", at: "t")
        XCTAssertEqual([again.heading, again.headingSeen], ["Issue 1 - Marhc 2025", nil])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.progress().map(\.count), [2])
    }

    // spectra-scenario: journal-catalog / The website printed a wrong heading / Only the first of two pages has the wrong heading
    func testOnlyTheFirstOfTwoPagesHasTheWrongHeading() throws {
        let wrong = "Volume 90 - Issue 3 - June 2025"
        try keep([four[0]], done: [JournalProgressLine(issue: four[0], retrieved: "t", status: .mismatch, heading: wrong, note: "looked", headingAccepted: true)])
        let safari = FakeSafari([four[0].url: .init(bodies: [body(wrong, articles: 1...20, of: "90-1", page: (1, 2))]),
                                 four[0].url + "?pageNum=2": .init(bodies: [body("Volume 90 - Issue 1 - March 2025", articles: 21...26, of: "90-1", page: (2, 2))])])
        for _ in 1...2 {   // 第二次是重讀
            XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil, only: (nil, "90", four[0].label)), Code.done, said.joined(separator: "\n"))
            let line = try XCTUnwrap(folder.progress().first)
            XCTAssertEqual([line.status.rawValue, line.heading, line.note, String(line.count)], ["read", wrong, "looked", "26"])
            XCTAssertEqual(line.headingAccepted, true)
        }
    }

    /// 連結只寫上一頁與下一頁、沒有頁碼的四頁：讀過的不再走回去。
    func testFourPagesWithLinksBackAndForthOnly() throws {
        try keep([four[0]])
        let pages = [four[0].url] + (2...4).map { four[0].url + "?pageNum=\($0)" }
        func contents(_ k: Int) -> [String: Any] {
            var b = body("Volume 90 - Issue 1 - March 2025", articles: (k * 5 - 4)...(k * 5), of: "90-1", page: (k, 4))
            b["more"] = [k - 1, k + 1].filter { (1...4).contains($0) }.map { ["url": pages[$0 - 1], "text": $0 < k ? "Previous" : "Next"] }
            return b
        }
        let safari = FakeSafari(Dictionary(uniqueKeysWithValues: pages.enumerated().map { ($1, .init(bodies: [contents($0 + 1)])) }))
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(safari.requests, pages)
        XCTAssertEqual(try folder.progress().map(\.count), [20])
    }

    // spectra-scenario: journal-catalog / One issue is read again / One of two entries with the same name
    func testOneOfTwoEntriesWithTheSameNameIsRead() throws {
        let twins = ["90-1", "90-2"].map { JournalIssue(year: "2025", volume: "90", label: "Supplement", url: url($0)) }
        try keep(twins)
        let safari = FakeSafari(Dictionary(uniqueKeysWithValues: twins.map { ($0.url, .init(bodies: [body("Volume 90 - Supplement", of: String($0.url.suffix(4)))])) }))
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil, only: ("2025", "90", "Supplement")), Code.usage)
        XCTAssertTrue(said.joined().contains("--url-file"), said.joined(separator: "\n"))
        // 兩項的標題也相同：人看過是這一項才採用
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil, only: ("2025", "90", "Supplement"), address: twins[1].url), Code.look)
        _ = try folder.mark(.wrongHeading, year: "2025", volume: "90", label: "Supplement", url: twins[1].url, note: "looked", at: "t")
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil, only: ("2025", "90", "Supplement"), address: twins[1].url), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(Set(safari.requests), [twins[1].url])
        XCTAssertEqual(try folder.progress().map(\.url), [twins[1].url])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil, only: ("2025", "90", "Supplement"), address: url("90-9")), Code.usage)
    }

    /// 第三頁讀不到時只重試第三頁，不從第一頁重來。
    func testOnlyThePageThatFailedIsTriedAgain() throws {
        try keep([four[0]])
        let heading = "Volume 90 - Issue 1 - March 2025"
        let pages = [four[0].url, four[0].url + "?pageNum=2", four[0].url + "?pageNum=3"]
        func contents(_ k: Int) -> [String: Any] {
            var b = body(heading, articles: (k * 20 - 19)...(k * 20), of: "90-1", page: (k, 3))
            b["more"] = (1...3).map { ["url": $0 == 1 ? four[0].url : four[0].url + "?pageNum=\($0)", "text": String($0)] }
            return b
        }
        let safari = FakeSafari(Dictionary(uniqueKeysWithValues: pages.enumerated().map { ($1, .init(bodies: [contents($0 + 1)])) }))
        safari.late[pages[2]] = 2
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(safari.requests, [pages[0], pages[1], pages[2], pages[2], pages[2]])
        XCTAssertEqual(try folder.progress().map(\.count), [60])
    }

    /// 下一頁的連結在別的主機：不開。
    func testAFurtherPageOnAnotherHostIsNotOpened() throws {
        try keep([four[0]])
        var first = body("Volume 90 - Issue 1 - March 2025", articles: 1...20, of: "90-1", page: (1, 2))
        first["more"] = [["url": "https://elsewhere.example.net/?pageNum=2", "text": "2"]]
        let safari = FakeSafari([four[0].url: .init(bodies: [first])])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.look)
        XCTAssertEqual(safari.requests, [four[0].url])
        XCTAssertEqual(try folder.progress(), [])
    }

    // spectra-scenario: journal-catalog / The layout finds no articles / One file holds the whole issue
    func testOneFileHoldsTheWholeIssue() throws {
        try keep([four[0]])
        let safari = site(four)
        var contents = body("Volume 90 - Issue 1 - March 2025", articles: nil)
        contents["entries"] = [1, 11, 21].map { ["url": "https://journal.example.org/90-1.pdf#page=\($0)", "title": "Title \($0)", "authors": ["A. Author"]] as [String: Any] }
        safari.pages[four[0].url] = .init(bodies: [contents])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done)
        XCTAssertEqual(try folder.progress().first?.articles.map(\.url), [1, 11, 21].map { "https://journal.example.org/90-1.pdf#page=\($0)" })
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

    // MARK: 期別清單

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

    // spectra-scenario: journal-catalog / The page shows fewer issues than before / Two of four issues are missing
    func testTwoOfFourIssuesAreMissing() throws {
        try keep(four, done: [JournalProgressLine(issue: four[2], retrieved: "t", status: .read, articles: [article("x")])])
        XCTAssertEqual(list(FakeSafari([Self.index: .init(bodies: [indexBody(Array(four.prefix(2)))])])), Code.done)
        XCTAssertEqual(try folder.list()?.issues.map(\.url), four.map(\.url))
        XCTAssertEqual(try folder.list()?.issues.map(\.notShown), [nil, nil, true, true])
        XCTAssertTrue(said.contains("  2025 v90 Issue 3 June 2025") && said.contains("  2025 v90 Issue 4 September 2025"), said.joined(separator: "\n"))
        XCTAssertEqual(try JournalCatalogCheck(folders: [folder]).unfinished.map(\.url), [four[0].url, four[1].url, four[3].url])
        // 下一次又列出來
        XCTAssertEqual(list(FakeSafari([Self.index: .init(bodies: [indexBody(four)])])), Code.done)
        XCTAssertEqual(try folder.list()?.issues, four)
        XCTAssertEqual(try folder.progress().count, 1)
    }

    // spectra-scenario: journal-catalog / The journal published another issue / The address of an issue changed
    func testTheAddressOfAnIssueChanged() throws {
        let line = JournalProgressLine(issue: four[0], retrieved: "t", status: .read, articles: [article("x")])
        try keep([four[0]], done: [line])
        var moved = four[0]
        moved.url = "https://journal.example.org/core/journals/j/issue/new-address"
        XCTAssertEqual(list(FakeSafari([Self.index: .init(bodies: [indexBody([moved])])])), Code.done)
        XCTAssertEqual(try folder.list()?.issues, [moved])
        XCTAssertEqual(try folder.progress().map(\.url), [moved.url])
        XCTAssertTrue(try JournalCatalogCheck(folders: [folder]).complete)
    }

    /// 第一次取清單之後，讀第一期之前，進度檔就在。
    func testTheProgressFileExistsBeforeTheFirstIssueIsRead() throws {
        XCTAssertEqual(list(FakeSafari([Self.index: .init(bodies: [indexBody(four)])])), Code.done)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.progressFile))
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

    /// 圍出文章範圍的是哪一種元素：卷期標題、欄目標題、第幾頁的字、下一頁的連結
    private enum Edge: CaseIterable { case heading, section, position, more }

    /// 內建版面的一頁：`count` 篇沒有作者、頁碼、DOI、日期的文章，同一個區塊裡旁邊那一塊有這些欄位；`edge` 是這個區塊裡唯一的界線。
    private func pageWithASidebar(_ count: Int, wrap: Int, aside before: Bool, edge: Edge) -> String {
        let side = "<div class=side><h3>Most read</h3><ul><li class=author><a href='/s'>S. Else</a></li><li><span class=pages>, pp. 400-420</span><span class=date>1 March 2025</span><a data-doi='10.1/other' href='#'>Cite</a></li></ul></div>"
        let items = (1...count).map { "<div><ul class=details><li class=title><h5><a class=part-link href='/core/journals/j/article/\($0)'>Editorial \($0)</a></h5></li></ul></div>" }.joined()
        let list = String(repeating: "<div>", count: wrap) + items + String(repeating: "</div>", count: wrap)
        let heading = "<div class='issue overview'><h2>Volume 90 - Issue 1 - March 2025</h2></div>"
        let inside = switch edge {
        case .heading: heading
        case .section: "<h4 class=journal-article-listing-type>Editorial</h4>"
        case .position: "<div class=pagination-centered><p>Page 1 of 1</p></div>"
        case .more: "<ul class=pagination><li><a href='?pageNum=1'>1</a></li></ul>"
        }
        // 有下一頁的連結就要說這是第幾頁；那一行放在區塊外面，區塊裡的界線仍只有連結
        let outside = (edge == .heading ? "" : heading) + (edge == .more ? "<div class=pagination-centered><p>Page 1 of 1</p></div>" : "")
        return "\(outside)<div id=page>\(inside)\(before ? side : "")\(list)\(before ? "" : side)</div><p>\(Self.long)</p>"
    }

    // spectra-scenario: journal-catalog / The layout finds no articles / An issue with one article that lacks its fields
    func testAnIssueWithOneArticleThatLacksItsFields() throws {
        try keep([four[0]])
        XCTAssertEqual(reader(FakeSafari([four[0].url: .init(html: pageWithASidebar(1, wrap: 2, aside: false, edge: .section))])).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.progress().first?.articles, [JournalArticle(section: "Editorial", title: "Editorial 1", url: "https://journal.example.org/core/journals/j/article/1")])
        XCTAssertEqual(try JournalCatalogCheck(folders: [folder]).withoutAuthors.count, 1)
    }

    /// 隨機的頁面：一到三篇、不同的巢狀層數、旁邊那一塊在前或在後、界線是哪一種。文章自己沒有的欄位一律是空的。
    func testFieldsNeverComeFromBesideTheArticles() throws {
        for seed in 1...40 as ClosedRange<UInt64> {
            var random = SeededNumbers(seed)
            let count = Int.random(in: 1...3, using: &random), edge = Edge.allCases.randomElement(using: &random)!
            let html = pageWithASidebar(count, wrap: Int.random(in: 0...4, using: &random), aside: Bool.random(using: &random), edge: edge)
            try keep([four[0]])
            startOver()
            XCTAssertEqual(reader(FakeSafari([four[0].url: .init(html: html)])).read(max: nil, layoutText: nil), Code.done, "seed \(seed): \(html)\n\(said)")
            let articles = try XCTUnwrap(folder.progress().first, "seed \(seed)").articles
            XCTAssertEqual(articles.map(\.title), (1...count).map { "Editorial \($0)" }, "seed \(seed): \(html)")
            XCTAssertTrue(articles.allSatisfy { $0.authors.isEmpty && $0.pages == nil && $0.doi == nil && $0.published == nil }, "seed \(seed): \(html)")
        }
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
