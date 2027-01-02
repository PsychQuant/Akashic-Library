import XCTest
import WebKit
@testable import AkashicSkillTools

/// 重跑時先讀哪一期、舊的那一頁不會被當成新的、登入頁與要人驗證的頁面（#958 第 3 輪驗證）。
final class JournalContentsOrderTests: JournalReaderTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        clock = Date(timeIntervalSince1970: 1_800_000_000)
    }

    private func run(_ safari: FakeSafari) -> Int32 { reader(safari).read(max: nil, layoutText: nil) }

    // MARK: 次序

    // spectra-scenario: journal-catalog / A run continues where an earlier one stopped / A page that never opens does not hold back another
    func testAPageThatNeverOpensDoesNotHoldBackAnother() throws {
        try keep(four)
        let safari = site(four)
        safari.pages[four[0].url] = .init(bodies: [["text": "Not found", "status": 404]])
        XCTAssertEqual(run(safari), Code.look)
        safari.late[four[1].url] = 7   // 只有這一次，這台電腦忙
        XCTAssertEqual(run(safari), Code.computer)
        XCTAssertEqual(run(safari), Code.look, "剩下的先讀，再回到打不開的")
        let before = safari.requests.count
        XCTAssertEqual(run(safari), Code.look)
        XCTAssertEqual(Array(safari.requests.dropFirst(before)), [four[1].url, four[0].url], "最久沒試的先")
        XCTAssertEqual(try folder.progress().count, 3)
    }

    /// 前面兩期一篇都抓不到，每次都以 5 停：後面停過的那一期仍然輪得到。
    func testTwoIssuesWithoutArticlesDoNotHoldBackAnother() throws {
        try keep(four)
        let safari = site(four)
        for k in [0, 1] { safari.pages[four[k].url]!.bodies[0]["entries"] = [] }
        XCTAssertEqual(run(safari), Code.look)
        safari.late[four[2].url] = 7
        XCTAssertEqual(run(safari), Code.computer)
        for _ in 1...2 { XCTAssertEqual(run(safari), Code.look) }
        XCTAssertEqual(try four.map { try state($0) }, [.empty, .empty, .read, .read])
    }

    // spectra-scenario: journal-catalog / A run continues where an earlier one stopped / An issue that was read after its human check
    func testAnIssueThatWasReadAfterItsHumanCheckDoesNotHoldBackAnother() throws {
        try keep(Array(four.prefix(2)))
        let safari = site(four)
        safari.pages[four[0].url] = .init(bodies: [["text": "Verify you are human"]], loads: false)
        XCTAssertEqual(run(safari), Code.humanCheck)
        safari.pages[four[0].url] = .init(bodies: [body("Volume 89 - Issue 4 - December 2024", of: "89-4")])
        XCTAssertEqual(run(safari), Code.look)
        XCTAssertEqual(try state(four[0]), .mismatch)
        XCTAssertEqual(run(safari), Code.look)
        XCTAssertEqual(try state(four[1]), .read)
    }

    /// 先前一篇都沒有抓到、後來又打不開的那一期：以最後一次的時間排。
    func testAnIssueThatStoppedAfterItWasReadIsPlacedByTheStop() throws {
        try keep(Array(four.prefix(2)))
        let safari = site(four), second = safari.pages[four[1].url]
        for k in [0, 1] { safari.pages[four[k].url]!.bodies[0]["entries"] = [] }
        XCTAssertEqual(run(safari), Code.look)
        safari.pages[four[0].url] = .init(bodies: [["text": "Not found", "status": 404]])
        safari.pages[four[1].url] = second
        XCTAssertEqual(run(safari), Code.look)
        XCTAssertEqual(try state(four[1]), .empty)
        XCTAssertEqual(run(safari), Code.look)
        XCTAssertEqual(try state(four[1]), .read)
    }

    /// 不論哪幾期打不開、標題不對或要人驗證、每次停在哪裡：期數的兩倍那麼多次之內，讀得到的每一期都讀到了。
    func testEveryIssueGetsItsTurn() throws {
        for seed in 1...40 as ClosedRange<UInt64> {
            var random = SeededNumbers(seed)
            let issues = (1...Int.random(in: 3...7, using: &random)).map { issue("90", $0, "March 2025") }, bad = Set(issues.filter { _ in Int.random(in: 0..<3, using: &random) == 0 }.map(\.url))
            try keep(issues)
            startOver()
            let safari = site(issues)
            for url in bad {
                switch Int.random(in: 0..<3, using: &random) {
                case 0: safari.pages[url] = .init(bodies: [["text": "Not found", "status": 404]])
                case 1: safari.pages[url]!.bodies[0]["entries"] = []
                default: safari.pages[url] = .init(bodies: [body("Volume 89 - Issue 4 - December 2024", of: "89-4")])
                }
            }
            for i in issues where !bad.contains(i.url) { safari.late[i.url] = [0, 0, 7].randomElement(using: &random)! }
            // 有幾期先要人驗證；人做完之後，才看得到原來的那一頁
            var behind: [String: FakeSafari.Page] = [:]
            for i in issues where Int.random(in: 0..<4, using: &random) == 0 {
                behind[i.url] = safari.pages[i.url]
                safari.pages[i.url] = .init(bodies: [["text": "Verify you are human"]], loads: false)
            }
            for _ in 1...(2 * issues.count + behind.count) { if run(safari) == Code.humanCheck, let url = safari.requests.last, let page = behind[url] { safari.pages[url] = page } }
            let done = Set(try folder.progress().filter(\.status.done).map(\.url))
            XCTAssertEqual(done, Set(issues.map(\.url)).subtracting(bad), "seed \(seed): \(issues.count) issues, bad \(bad.map { $0.suffix(4) }), \(safari.requests.map { $0.suffix(4) })")
        }
    }

    // spectra-scenario: journal-catalog / The website is suspicious / A human check on the second page of an issue
    func testAHumanCheckOnTheSecondPage() throws {
        let heading = "Volume 90 - Issue 1 - March 2025", second = four[0].url + "?pageNum=2"
        try keep(Array(four.prefix(2)))
        let safari = site(four)
        safari.pages[four[0].url] = .init(bodies: [body(heading, articles: 1...20, of: "90-1", page: (1, 2))])
        safari.pages[second] = .init(bodies: [["text": "Verify you are human"]], loads: false)
        XCTAssertEqual(run(safari), Code.humanCheck)
        safari.pages[second] = .init(bodies: [body(heading, articles: 21...26, of: "90-1", page: (2, 2))])
        XCTAssertEqual(run(safari), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(safari.requests, [four[0].url, second, four[0].url, second, four[1].url], "照原來的次序，這一期從第一頁重來")
    }

    /// 時鐘在兩次執行之間往回調：次序不看時間，打不開的那一期不會每次都排最前。
    func testTheClockGoesBack() throws {
        try keep(Array(four.prefix(2)))
        let safari = site(four)
        safari.late[four[0].url] = 7
        safari.pages[four[1].url] = .init(bodies: [["text": "Not found", "status": 404]])
        for time in [2_000_000.0, 1_000_000, 500_000] {
            clock = Date(timeIntervalSince1970: time)
            unlink(folder.requestFile)
            XCTAssertNotEqual(run(safari), Code.done)
        }
        XCTAssertEqual(try folder.progress().map(\.url), [four[0].url])
    }

    // MARK: 舊的那一頁

    // spectra-scenario: journal-catalog / This computer is busy / The website does not answer when an old error page is loaded again
    func testTheWebsiteDoesNotAnswerWhenAnOldErrorPageIsLoadedAgain() throws {
        for old in [["text": "Something went wrong", "status": 500], ["text": "Please wait"]] as [[String: Any]] {
            try keep([four[0]])
            startOver()
            let safari = FakeSafari([four[0].url: .init(bodies: [old])])
            safari.tabs.append(four[0].url + "#akashic-0123456789abcdef")
            try folder.write(marks: ["akashic-0123456789abcdef"])
            safari.pages[four[0].url]!.age = 7200
            safari.reloadsAfter = 1
            safari.silent = true
            XCTAssertEqual(run(safari), Code.computer, said.joined(separator: "\n"))
            XCTAssertFalse(said.joined().contains("500"), "那是上一次的狀態碼：" + said.joined(separator: "\n"))
        }
    }

    // spectra-scenario: journal-catalog / This computer is busy / An old page is loaded again and the website is slow
    func testAnOldPageIsLoadedAgainAndTheWebsiteIsSlow() throws {
        let safari = FakeSafari([Self.index: .init(bodies: [indexBody(Array(four.prefix(3))), indexBody(four)])])
        XCTAssertEqual(list(safari), Code.done)
        safari.tabs.append(Self.index + "#akashic-0123456789abcdef")   // 上一次停下時留著的分頁
        try folder.write(marks: ["akashic-0123456789abcdef"])
        safari.pages[Self.index]!.age = 7200
        safari.reloadsAfter = 3
        said = []
        XCTAssertEqual(list(safari), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.list()?.issues, four, "讀到的是新的那一頁")
        XCTAssertTrue(said.contains("4 issues on the list, 1 new"), said.joined(separator: "\n"))
    }

    /// 同一件事在真的網頁引擎裡：重新載入之後、伺服器回應之前，新記號已經在網址上，畫面仍是舊的；這時條件不成立，新的一頁到了才成立。
    @MainActor
    func testTheConditionInARealEngineWhileThePageIsLoadedAgain() throws {
        final class Slow: NSObject, WKURLSchemeHandler {
            var answers = 0, waiting: [() -> Void] = []
            func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
                answers += 1
                let text = "<!doctype html><body><p>VERSION \(answers)</p><p>\(String(repeating: "words ", count: 100))</p>"
                let send = {
                    task.didReceive(URLResponse(url: task.request.url!, mimeType: "text/html", expectedContentLength: -1, textEncodingName: "utf-8"))
                    task.didReceive(Data(text.utf8))
                    task.didFinish()
                }
                if answers == 1 { send() } else { waiting.append(send) }
            }
            func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
        }
        let server = Slow(), configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(server, forURLScheme: "journal")
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 900, height: 700), configuration: configuration)
        func ask(_ script: String) -> String {
            var answer: String?
            view.evaluateJavaScript(script) { v, e in answer = v.map { "\($0)" } ?? "error \(String(describing: e))" }
            let end = Date(timeIntervalSinceNow: 60)
            while answer == nil, Date() < end { RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01)) }
            return answer ?? "no answer"
        }
        func wait(_ what: String, until done: () -> Bool) {
            let end = Date(timeIntervalSinceNow: 60)
            while !done(), Date() < end { RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02)) }
            XCTAssertTrue(done(), what)
        }
        let address = "journal://site/all"
        func holds(_ mark: String) -> Bool { ask("String(\(JournalContentsReader.loadedCondition("/all", mark: mark, within: nil)))") == "true" }
        view.load(URLRequest(url: URL(string: address + "#akashic-old")!))
        wait("the first page") { holds("akashic-old") }
        // `go` 送出的那一段，照原樣
        let safari = FakeSafari([Self.index: .init(bodies: [indexBody(four)])])
        XCTAssertEqual(list(safari), Code.done)
        safari.tabs.append(Self.index + "#akashic-0123456789abcdef")
        try folder.write(marks: ["akashic-0123456789abcdef"])
        safari.pages[Self.index]!.age = 7200
        XCTAssertEqual(list(safari), Code.done)
        let sent = try XCTUnwrap(safari.calls.last { $0.first == "js" && !$0.contains("--large") }?.last)
        let literal = try XCTUnwrap(sent.range(of: "})(", options: .backwards))
        _ = ask(sent[..<literal.upperBound] + "\"\(address)#akashic-new\")")
        wait("the second request") { !server.waiting.isEmpty }
        XCTAssertEqual(ask("location.hash + ' ' + document.body.innerText.slice(0, 9)"), "#akashic-new VERSION 1", "舊的那一頁帶著新記號：要擋的就是這個")
        XCTAssertFalse(holds("akashic-new"))
        server.waiting.forEach { $0() }
        wait("the second page") { holds("akashic-new") }
        XCTAssertEqual(ask("document.body.innerText.slice(0, 9)"), "VERSION 2")
    }

    // MARK: 登入頁

    // spectra-scenario: journal-catalog / The website is suspicious / A login page
    func testALoginPage() throws {
        for text in ["Verify you are human", "Sign in to continue", "Verify you are human. " + Self.long] {
            try keep(four)
            startOver()
            let safari = site(four), login = "https://journal.example.org/login?token=SECRET123"
            safari.lands[four[0].url] = login
            safari.pages[login] = .init(bodies: [["text": text]])
            XCTAssertEqual(run(safari), Code.pause, text)
            XCTAssertEqual(safari.requests, [four[0].url], text)
            XCTAssertTrue(said.joined().contains("login page") && !said.joined().contains("do it in the tab") && !said.joined().contains("SECRET123"), said.joined(separator: "\n"))
            // 分頁還在登入頁：再跑幾次都不對網站發請求，`list` 也一樣
            for _ in 1...2 { XCTAssertEqual(run(safari), Code.pause, text) }
            XCTAssertEqual(list(safari), Code.pause, text)
            XCTAssertEqual(safari.requests, [four[0].url], text)
        }
    }

    // spectra-scenario: journal-catalog / The website is suspicious / The tab goes to a login page during the pause
    func testTheTabGoesToALoginPageDuringThePause() throws {
        for login in ["https://journal.example.org/login?next=x", "https://journal.example.org/captcha"] {
            try keep(four)
            startOver()
            let safari = site(four)
            safari.pages[login] = .init(bodies: [["text": Self.long]])
            safari.duringPause = { s in s.tabs[1] = login + s.tabs[1].drop { $0 != "#" } }
            XCTAssertEqual(run(safari), Code.pause, said.joined(separator: "\n"))
            XCTAssertEqual(safari.requests, [four[0].url], login)
        }
    }

    /// 登入頁在別的主機上：和別的主機一樣是 4，分頁留著，下一次也不發請求。
    func testALoginPageOnAnotherHost() throws {
        try keep(four)
        let safari = site(four), login = "https://idp.elsewhere.example.net/login"
        safari.lands[four[0].url] = login
        safari.pages[login] = .init(bodies: [["text": "Choose your institution. " + Self.long]])
        for _ in 1...2 { XCTAssertEqual(run(safari), Code.otherHost, said.joined(separator: "\n")) }
        XCTAssertEqual(safari.requests, [four[0].url])
    }

    /// 期刊自己的網址裡有登入頁用的字（刊名縮寫剛好是 `login`），目錄有兩頁：照讀。
    func testAnAddressOfTheJournalThatLooksLikeALoginPage() throws {
        let issues = [1, 2].map { JournalIssue(year: "2025", volume: "90", label: "Issue \($0) March 2025", url: "https://journal.example.org/login/\($0)") }
        try keep(issues)
        let safari = FakeSafari(Dictionary(uniqueKeysWithValues: issues.enumerated().map { ($1.url, .init(bodies: [body("Volume 90 - \($1.label)", of: "n\($0)")])) })), second = issues[0].url + "?pageNum=2"
        for k in 1...2 {
            var b = body("Volume 90 - \(issues[0].label)", articles: (k * 20 - 19)...(k * 20), of: "n0", page: (k, 2))
            b["more"] = [["url": second, "text": "2"]]
            safari.pages[k == 1 ? issues[0].url : second] = .init(bodies: [b])
        }
        XCTAssertEqual(run(safari), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(safari.requests, [issues[0].url, second, issues[1].url])
    }

    /// 網址檔裡的網址形狀不合：不印帳密與查詢字串。
    func testAnAddressThatIsRefusedIsPrintedWithoutItsSecrets() throws {
        XCTAssertEqual(list(FakeSafari([:]), "https://me:SECRET123@journal.example.org:99999/x?sid=SECRET456#frag"), Code.usage)
        XCTAssertFalse(said.joined().contains("SECRET"), said.joined(separator: "\n"))
    }

    /// 網站帶分頁去的網址，與連到別處的連結：不印帳密與查詢字串。
    func testAQueryIsNotPrinted() throws {
        try keep(four)
        let safari = site(four), other = "https://journal.example.org/other?sid=SECRET123"
        safari.lands[four[0].url] = other
        safari.pages[other] = .init(bodies: [["text": "Something else"]])
        XCTAssertEqual(run(safari), Code.look)
        XCTAssertTrue(said.joined().contains("https://journal.example.org/other") && !said.joined().contains("SECRET123"), said.joined(separator: "\n"))
        startOver()
        var away = four
        away[0].url = "https://me:SECRET123@elsewhere.example.net/x?sid=SECRET123"
        XCTAssertEqual(list(FakeSafari([Self.index: .init(bodies: [indexBody(away)])])), Code.look)
        XCTAssertTrue(said.joined().contains("elsewhere.example.net") && !said.joined().contains("SECRET123"), said.joined(separator: "\n"))
    }
}
