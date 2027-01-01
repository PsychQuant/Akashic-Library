import XCTest
import WebKit
@testable import AkashicSkillTools

/// 期刊目錄測試用的假 Safari（#958）：一個網站就是「網址 → 頁面」。每一頁交回的東西有兩種給法——直接給收集運算式的結果（`bodies`），
/// 或給 HTML、由真的 WebKit 執行收集運算式（`html`，見 `PageScripts`）。引數逐字是 `safari-browser` 會收到的那一串，不連網、不需要 Safari。
final class FakeSafari: SafariBrowser {
    struct Page {
        /// 第一次讀到第一個，第二次讀到第二個，之後一直是最後一個
        var bodies: [[String: Any]] = []
        var html: String?
        /// 一小時之前就載入的
        var old = false
        /// 頁面載得完（`wait --js` 的條件成立）；驗證頁、封鎖頁的內文很短，條件不成立
        var loads = true
    }

    static let profile = "測試"
    var pages: [String: Page]
    /// 要了這個網址、分頁卻停在另一個網址（轉址）
    var lands: [String: String] = [:]
    /// 這個網址前幾次換頁都沒有到
    var late: [String: Int] = [:]
    /// 要了這個網址，頁面的腳本把分頁帶到另一個網址：`#` 之後的記號也沒有了（伺服器的轉址會沿用，見 `lands`）
    var taken: [String: String] = [:]
    /// 網站把網址的 `#` 之後去掉
    var removesFragment = false
    /// 新開的分頁要再看這麼多次才出現
    var opensAfter = 0
    /// 停頓的工具跑不起來
    var pauseFails = false
    /// 開新分頁的同時，人在自己的分頁換到這個網址
    var personGoesTo: String?
    /// 讀這一頁的時候，分頁換到了另一個網址（記號還在）
    var leavesWhileRead: [String: String] = [:]
    var tabs = ["https://user.example/mine"]
    private(set) var calls: [[String]] = []
    /// 對網站發出的請求，依序，不含記號
    private(set) var requests: [String] = []
    private(set) var pauses: Int = 0
    private(set) var pauseCalls: [[String]] = []
    private var coming: [(looks: Int, url: String)] = []
    private var reads: [String: Int] = [:]
    private var own: Int?

    init(_ pages: [String: Page]) { self.pages = pages }

    private func opt(_ args: [String], _ name: String) -> String? { args.firstIndex(of: name).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }

    private func target(_ args: [String]) -> Int? {
        guard opt(args, "--profile") == Self.profile, let suffix = opt(args, "--url-endswith") else { return nil }
        let hits = tabs.indices.filter { tabs[$0].hasSuffix(suffix) }
        return hits.count == 1 ? hits[0] : nil
    }

    private func plain(_ url: String) -> String { String(url.prefix { $0 != "#" }) }

    /// 分頁要去 `address`（帶記號）：記下請求，回它停在哪裡；nil 是這一次沒有到。
    private func go(_ address: String) -> String? {
        let url = plain(address)
        requests.append(url)
        if let n = late[url], n > 0 { late[url] = n - 1; return nil }
        if let elsewhere = taken[url] { return elsewhere }
        return (lands[url] ?? url) + (removesFragment ? "" : address.dropFirst(url.count))
    }

    func run(_ args: [String]) -> SafariRun {
        calls.append(args)
        switch args.first {
        case "documents":
            guard opt(args, "--profile") == Self.profile else { return SafariRun(status: 1, stderr: "Error: no such profile") }
            tabs += coming.filter { $0.looks <= 0 }.map(\.url)
            coming = coming.filter { $0.looks > 0 }.map { ($0.looks - 1, $0.url) }
            let rows = try! JSONSerialization.data(withJSONObject: tabs.enumerated().map { ["url": $1, "window_id": 7, "window": 1, "tab_in_window": $0 + 1] as [String: Any] })
            return SafariRun(status: 0, stdout: String(decoding: rows, as: UTF8.self) + "\n")
        case "open":
            guard args.contains("--new-tab"), opt(args, "--profile") == Self.profile, let url = args.last else { return SafariRun(status: 1, stderr: "Error: no target") }
            if let personGoesTo { tabs[0] = personGoesTo }
            if let shown = go(url) { if opensAfter > 0 { coming.append((opensAfter, shown)) } else { tabs.append(shown) } }
            return SafariRun(status: 0)
        case "close":
            guard let i = target(args) else { return Self.notFound }
            tabs.remove(at: i)
            return SafariRun(status: 0)
        case "wait":
            if args.contains("--jitter") {
                pauseCalls.append(args)
                if pauseFails { return SafariRun(status: 64, stderr: "Error: Unknown option '--jitter'\n") }
                pauses += 1
                return SafariRun(status: 0)
            }
            guard let i = target(args), let condition = opt(args, "--js"), let page = pages[plain(tabs[i])], page.loads, !(page.old && condition.contains("timeOrigin")),
                  !(condition.contains("responseStatus") && (page.bodies.first?["status"] as? Int ?? 200) >= 400) else {
                return SafariRun(status: 1, stderr: "Error: timeout")
            }
            // 條件裡要有這個分頁自己的記號與路徑：問的是頁面自己的 location，不是 Safari 回報的網址
            let path = plain(tabs[i]).drop { $0 != "/" }.dropFirst(2).drop { $0 != "/" }
            return SafariRun(status: condition.contains(tabs[i].drop { $0 != "#" }) && condition.contains("\"\(path)\"") ? 0 : 1)
        case "js":
            guard let i = target(args), let script = args.last else { return Self.notFound }
            if !args.contains("--large") {
                let literal = script[script.range(of: "})(", options: .backwards)!.upperBound...].dropLast()
                let address = try! JSONSerialization.jsonObject(with: Data(literal.utf8), options: .fragmentsAllowed) as! String
                if let shown = go(address) { tabs[i] = shown }
                return SafariRun(status: 0, stdout: "going\n")
            }
            let url = plain(tabs[i])
            guard let page = pages[url] else { return SafariRun(status: 0, stdout: #"{"text":"another page"}"#) }
            if let html = page.html { return SafariRun(status: 0, stdout: PageScripts.run(script, html: html, at: tabs[i]) + "\n") }
            let n = reads[url, default: 0]
            if script != JournalContentsPage.headExpression { reads[url] = n + 1 }
            let body = page.bodies[min(n, page.bodies.count - 1)]
            if let elsewhere = leavesWhileRead[url] { tabs[i] = elsewhere + tabs[i].drop { $0 != "#" } }
            return SafariRun(status: 0, stdout: String(decoding: try! JSONSerialization.data(withJSONObject: body), as: UTF8.self) + "\n")
        default: return SafariRun(status: 64, stderr: "Error: unexpected \(args)")
        }
    }

    static let notFound = SafariRun(status: 1, stderr: "Error: No Safari document matches\n")
}

/// 在真的網頁引擎裡執行收集運算式：HTML 直接載入，不連網。JavaScriptCore 沒有 DOM，而這裡要驗的正是選擇器與 DOM 走訪。
enum PageScripts {
    static func run(_ expression: String, html: String, at address: String) -> String {
        MainActor.assumeIsolated {
            let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 1200, height: 900))
            view.loadHTMLString(html, baseURL: URL(string: address))
            func spin(until done: () -> Bool) -> Bool {
                let end = Date(timeIntervalSinceNow: 120)
                while !done(), Date() < end { RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02)) }
                return done()
            }
            var ready = false, answer: String?
            guard spin(until: {
                if !view.isLoading { view.evaluateJavaScript("document.readyState === 'complete' && !!document.body && document.body.childElementCount > 0") { v, _ in if v as? Bool == true { ready = true } } }
                return ready
            }) else { return "the page did not load in the test" }
            view.evaluateJavaScript(expression) { value, error in answer = value as? String ?? "no value: \(String(describing: error))" }
            return spin(until: { answer != nil }) ? answer! : "the script did not answer in the test"
        }
    }
}
