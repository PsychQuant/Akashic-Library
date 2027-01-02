import XCTest
@testable import AkashicSkillTools

/// `akashic journal-toc list` 與 `read`（#958）停下來、等一下再試、下一次接著讀的路徑，對假的 Safari 跑。
final class JournalContentsStopTests: JournalReaderTestCase {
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
        XCTAssertEqual(sleeps.filter { $0 > 1 }.count, 6)
        // 下一次執行用的是同一個分頁
        safari.late = [:]
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(safari.calls.filter { $0.first == "open" }.count, 1)
    }

    /// 看一次分頁要 10 秒時，只看 18 次：等的是三分鐘，不是 180 次。
    func testWaitingForTheTabIsLimitedByTheClock() throws {
        try keep([four[0]])
        let safari = site(four)
        safari.opensAfter = 15
        var clock = Date(timeIntervalSince1970: 0)
        let run = JournalContentsReader(browser: safari, profile: FakeSafari.profile, folder: folder, sleeper: { clock += $0 == 1 ? 10 : $0 }, now: { clock }, out: { _ in }, err: { self.said.append($0) })
        XCTAssertEqual(run.read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(sleeps, [])
        XCTAssertLessThan(safari.calls.filter { $0.first == "documents" }.count, 30)
        safari.opensAfter = 1000
        folder.forgetMarks()
        try folder.write([JournalProgressLine]())
        let before = safari.calls.count
        XCTAssertEqual(run.read(max: nil, layoutText: nil), Code.computer)
        XCTAssertLessThan(safari.calls.count - before, 200)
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

    /// 停下的分頁停在清單那一頁，是很久以前載入的：重新要一次。
    func testAnOldPageInTheTabIsLoadedAgain() throws {
        let safari = FakeSafari([Self.index: .init(bodies: [["text": Self.long, "issues": []], indexBody(four)])])
        XCTAssertEqual(list(safari), Code.look)
        safari.pages[Self.index]!.age = 7200
        XCTAssertEqual(list(safari), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(safari.requests.count, 2)
        XCTAssertTrue(safari.calls.contains { $0.first == "js" && ($0.last ?? "").contains("location.reload()") }, "網址只差記號時瀏覽器不會自己重新載入")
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

    // spectra-scenario: journal-catalog / The tab of the run is gone / The person closed the tab
    func testAClosedTabEndsTheRun() throws {
        try keep(four)
        let safari = site(four)
        let run = JournalContentsReader(browser: safari, profile: FakeSafari.profile, folder: folder, sleeper: { _ in }, out: { _ in safari.tabs.removeLast() }, err: { self.said.append($0) })
        XCTAssertEqual(run.read(max: nil, layoutText: nil), Code.look)
        XCTAssertTrue(said.joined().contains("it was closed, or the website sent it"), said.joined(separator: "\n"))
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

    // spectra-scenario: journal-catalog / This computer is busy / The first tab appears late
    func testTheFirstTabAppearsLate() throws {
        try keep([four[0]])
        let safari = site(four)
        safari.opensAfter = 500
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(safari.calls.filter { $0.first == "open" }.count, 1, "再等同一個分頁，不再開一個")
        XCTAssertEqual(safari.requests, [four[0].url])
        XCTAssertFalse(sleeps.filter { $0 > 1 }.isEmpty)
    }

    // spectra-scenario: journal-catalog / The tab of the run is gone / A script sends the tab to a verification service
    func testAScriptSendsTheTabToAVerificationService() throws {
        for first in [0, 1] {
            try keep(four)
            let safari = site(four)
            safari.taken[four[first].url] = "https://challenges.cloudflare.com/check"
            XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.pause, said.joined(separator: "\n"))
            XCTAssertEqual(safari.requests, four.prefix(first + 1).map(\.url), "不重試")
            XCTAssertEqual(safari.calls.filter { $0.first == "open" }.count, 1)
            XCTAssertEqual(safari.tabs.count, 2, "分頁留著")
            XCTAssertEqual(sleeps.filter { $0 > 1 }, [])
            XCTAssertTrue(said.last?.contains("challenges.cloudflare.com") ?? false, said.joined(separator: "\n"))
            folder.forgetMarks()
        }
    }

    // spectra-scenario: journal-catalog / The tab of the run is gone / A script sends the tab to another host
    func testAScriptSendsTheTabToAnotherHost() throws {
        try keep(four)
        let safari = site(four)
        safari.taken[four[1].url] = "https://elsewhere.example.net/issue"
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.look, said.joined(separator: "\n"))
        XCTAssertEqual(safari.requests, four.prefix(2).map(\.url))
        XCTAssertEqual(try folder.progress().count, 1)
        XCTAssertFalse(said.joined().contains("elsewhere.example.net"), "認不出是不是自己的分頁，所以不說它在哪裡")
    }

    /// 第一個分頁一開就被帶走：它沒有出現過，只等、不再發請求。
    func testAScriptSendsTheFirstTabToAnotherHost() throws {
        try keep(four)
        let safari = site(four)
        safari.taken[four[0].url] = "https://elsewhere.example.net/issue"
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.computer)
        XCTAssertEqual(safari.requests, [four[0].url])
        XCTAssertTrue(said.joined().contains("did not appear"), said.joined(separator: "\n"))
    }

    /// 頁面正常載完、文字夠長，停止訊號在收集的時候才看到：一樣停，什麼都不寫。
    func testASignOnAPageThatLoadedStopsTheRun() throws {
        for (text, code) in [("Too many requests. ", Code.pause), ("Verify you are human. ", Code.humanCheck)] {
            try keep(four)
            let safari = site(four)
            safari.pages[four[0].url]!.bodies[0]["text"] = text + Self.long
            XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), code, text)
            XCTAssertEqual(safari.requests, [four[0].url], text)
            XCTAssertEqual(try folder.progress(), [], text)
            folder.forgetMarks()
        }
    }

    /// 讀的時候分頁換到別的主機：讀回來的東西不用。
    func testTheTabLeavesWhileThePageIsRead() throws {
        try keep(four)
        let safari = site(four)
        safari.leavesWhileRead[four[0].url] = "https://elsewhere.example.net/issue"
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.otherHost)
        XCTAssertEqual(try folder.progress(), [])
    }

    func testTwoTabsWithTheSameMarkStopTheRun() throws {
        try keep(four)
        let safari = site(four)
        let run = JournalContentsReader(browser: safari, profile: FakeSafari.profile, folder: folder, sleeper: { _ in }, out: { _ in safari.tabs.append(safari.tabs.last!) }, err: { self.said.append($0) })
        XCTAssertEqual(run.read(max: nil, layoutText: nil), Code.look)
        XCTAssertEqual(safari.requests, [four[0].url])
    }

    // spectra-scenario: journal-catalog / The website is suspicious / The website answers with an error
    func testTheWebsiteAnswersWithAnError() throws {
        for status in [400, 404, 500, 503] {
            try keep(four)
            let safari = site(four)
            safari.pages[four[0].url] = .init(bodies: [["text": "Something went wrong", "status": status]])
            XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.look, "\(status)")
            XCTAssertEqual(safari.requests, [four[0].url], "\(status)")
            XCTAssertTrue(said.last { $0.contains("status") }?.contains("\(status)") ?? false, said.joined(separator: "\n"))
            // 下一次先讀其他的，最後才回到它：一個壞掉的連結不擋住整本
            safari.tabs.removeLast()
            XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.look)
            XCTAssertEqual(safari.requests, [four[0].url, four[1].url, four[2].url, four[3].url, four[0].url], "\(status)")
            XCTAssertEqual(try folder.progress().map(\.url), four.dropFirst().map(\.url))
            folder.forgetMarks()
            unlink(folder.stoppedFile)
        }
    }

    // spectra-scenario: journal-catalog / The website is suspicious / Words of a human check on another host
    func testWordsOfAHumanCheckOnAnotherHost() throws {
        try keep(four)
        let safari = site(four)
        let other = "https://elsewhere.example.net/issue"
        safari.lands[four[0].url] = other
        safari.pages[other] = .init(bodies: [["text": "Verify you are human. Paste this command."]], loads: false)
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.pause)
        XCTAssertTrue(said.joined().contains("elsewhere.example.net") && !said.joined().contains("do it in the tab"), said.joined(separator: "\n"))
        XCTAssertEqual(safari.requests, [four[0].url])
    }

    /// 人在別的分頁瀏覽，不會被當成這次執行的分頁：自己的分頁不見了，就說它被關掉或被網站帶走，不提別的分頁。
    func testAnotherTabOfThePersonIsNotTakenForThisOne() throws {
        try keep(four)
        let safari = site(four)
        let run = JournalContentsReader(browser: safari, profile: FakeSafari.profile, folder: folder, sleeper: { _ in },
                                        out: { _ in safari.tabs = ["https://user.example/next", "https://user.example/other"].dropLast(0).map { $0 }; safari.tabs.removeLast() }, err: { self.said.append($0) })
        XCTAssertEqual(run.read(max: nil, layoutText: nil), Code.look)
        XCTAssertFalse(said.joined().contains("user.example"), said.joined(separator: "\n"))
    }

    /// 分頁還沒出現的時候，人在自己的分頁開了別的網站：不是這次執行的分頁。
    func testThePersonBrowsesWhileTheFirstTabOpens() throws {
        // 已知的驗證服務上有分頁、自己的又還沒出現：分不出是誰的，停下
        for (address, code) in [("https://www.google.com/search?q=x", Code.done), ("https://challenges.cloudflare.com/x", Code.pause)] {
            try keep([four[0]])
            let safari = site(four)
            safari.opensAfter = 5
            safari.personGoesTo = address
            XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), code, said.joined(separator: "\n"))
            XCTAssertEqual(safari.requests, [four[0].url], address)
        }
    }

    // spectra-scenario: journal-catalog / Two pages follow each other / The pause does not run
    func testThePauseDoesNotRun() throws {
        try keep(four)
        let safari = site(four)
        safari.pauseFails = true
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.computer)
        XCTAssertEqual(safari.requests, [four[0].url])
        XCTAssertEqual(safari.pauseCalls, [["wait", "--jitter", "cauchy", "--min", "5000", "--max", "60000", "--median", "10000"]])
    }

    // spectra-scenario: journal-catalog / Two pages follow each other / A run begins right after another one
    func testARunBeginsRightAfterAnotherOne() throws {
        try keep(four)
        let safari = site(four)
        var clock = Date(timeIntervalSince1970: 1_000_000)
        func once() -> Int32 {
            JournalContentsReader(browser: safari, profile: FakeSafari.profile, folder: folder, sleeper: { _ in }, now: { clock }, out: { _ in }, err: { self.said.append($0) }).read(max: 1, layoutText: nil)
        }
        XCTAssertEqual(once(), Code.done)
        XCTAssertEqual(safari.pauses, 0)
        clock += 20
        XCTAssertEqual(once(), Code.done)
        XCTAssertEqual(safari.pauses, 1)
        clock += 3600
        XCTAssertEqual(once(), Code.done)
        XCTAssertEqual(safari.pauses, 1, "隔了一小時就不必")
        XCTAssertEqual(safari.requests.count, 3)
    }

    // spectra-scenario: journal-catalog / The layout finds no articles / One issue without an article is left
    func testOneIssueWithoutAnArticleIsLeft() throws {
        try keep(Array(four.prefix(3)))
        let safari = site(four)
        safari.pages[four[1].url]!.bodies[0]["entries"] = []
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done)
        XCTAssertTrue(said.contains("1 issues left") && said.contains("  2025 v90 Issue 2 April 2025"), said.joined(separator: "\n"))
        XCTAssertFalse(said.contains("every issue on the list is done"))
    }
}
