import XCTest
import JavaScriptCore
import WebKit
@testable import AkashicSkillTools

/// 期刊目錄測試用的假 Safari（#958）：一個網站就是「網址 → 頁面」。每一頁交回的東西有兩種給法——直接給收集運算式的結果（`bodies`），
/// 或給 HTML、由真的 WebKit 執行收集運算式（`html`，見 `PageScripts`）。引數逐字是 `safari-browser` 會收到的那一串，不連網、不需要 Safari。
final class FakeSafari: SafariBrowser {
    struct Page {
        /// 第一次讀到第一個，第二次讀到第二個，之後一直是最後一個
        var bodies: [[String: Any]] = []
        var html: String?
        /// 這麼多秒之前載入的
        var age = 0.0
        /// 頁面說自己載完了（`document.readyState`）。`wait --js` 的條件是真的求值的，內文太短、狀態碼是錯誤時一樣不成立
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
    /// 同一個網址重新載入時，伺服器要等問過這麼多次「載完了沒有」才回應；之前畫面仍是舊的那一頁
    var reloadsAfter = 0
    /// 重新載入之後，伺服器一直沒有回應
    var silent = false
    private var stale = 0
    /// 在同一個分頁換到這個網址之後，前幾次讀到的仍是換頁之前最後讀到的那一頁
    var stillDraws: [String: Int] = [:]
    private var lastRead: [String: Any]?
    private var drawn: (times: Int, body: [String: Any])?
    /// 換頁的運算式在舊的那一頁留了字
    private var leaving = false
    /// 新開的分頁要再看這麼多次才出現
    var opensAfter = 0
    /// 停頓的工具跑不起來
    var pauseFails = false
    /// 開新分頁的同時，人在自己的分頁換到這個網址
    var personGoesTo: String?
    /// 開新分頁的同時，人另外開了這一個分頁
    var personOpens: String?
    /// 停頓的時候發生的事
    var duringPause: ((FakeSafari) -> Void)?
    /// 頁面載完之後、第一次再看分頁時，分頁正好在這個網址；再看一次又回來了
    var passesThrough: String?
    /// 讀頁面時 `safari-browser` 失敗，錯誤輸出是這些字
    var readingFails: String?
    /// 讀這一頁的時候，分頁換到了另一個網址（記號還在）
    var leavesWhileRead: [String: String] = [:]
    var tabs = ["https://user.example/mine"]
    private(set) var calls: [[String]] = []
    /// 對網站發出的請求，依序，不含記號
    private(set) var requests: [String] = []
    private(set) var pauses: Int = 0
    private(set) var pauseCalls: [[String]] = []
    /// 等頁面載完的每一次給了多久（毫秒）
    private(set) var loadTimeouts: [String] = []
    private var passing = false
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

    /// 人或網站把這個命令自己的分頁換到這個網址，記號還在。
    func ownTabGoes(to url: String) {
        guard let i = tabs.lastIndex(where: { $0.contains("#akashic-") }) else { return }
        tabs[i] = url + tabs[i].drop { $0 != "#" }
        (drawn, stale) = (nil, 0)
    }

    /// 還沒出現的分頁現在出現。
    func appear() { coming = coming.map { (0, $0.url) } }

    /// 這一頁現在的內容。
    private func body(_ url: String) -> [String: Any]? {
        if let drawn, drawn.times > 0 { return drawn.body }
        return pages[url].flatMap { p in p.bodies.isEmpty ? nil : p.bodies[min(max(reads[url, default: 0] - (stale > 0 ? 1 : 0), 0), p.bodies.count - 1)] }
    }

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
            var shown = tabs
            if passing, let passesThrough, let i = shown.lastIndex(where: { $0.contains("#akashic-") }) { shown[i] = passesThrough + shown[i].drop { $0 != "#" } }
            passing = false
            let rows = try! JSONSerialization.data(withJSONObject: shown.enumerated().map { ["url": $1, "window_id": 7, "window": 1, "tab_in_window": $0 + 1] as [String: Any] })
            return SafariRun(status: 0, stdout: String(decoding: rows, as: UTF8.self) + "\n")
        case "open":
            guard args.contains("--new-tab"), opt(args, "--profile") == Self.profile, let url = args.last else { return SafariRun(status: 1, stderr: "Error: no target") }
            if let personGoesTo { tabs[0] = personGoesTo }
            if let personOpens { tabs.insert(personOpens, at: 0) }
            if let shown = go(url) { if opensAfter > 0 { coming.append((opensAfter, shown)) } else { tabs.append(shown) } }
            return SafariRun(status: 0)
        case "close":
            guard let i = target(args) else { return Self.notFound }
            tabs.remove(at: i)
            drawn = nil
            return SafariRun(status: 0)
        case "wait":
            if args.contains("--jitter") {
                pauseCalls.append(args)
                if pauseFails { return SafariRun(status: 64, stderr: "Error: Unknown option '--jitter'\n") }
                pauses += 1
                duringPause?(self)
                return SafariRun(status: 0)
            }
            guard let i = target(args), let condition = opt(args, "--js"), let timeout = opt(args, "--timeout") else { return Self.notFound }
            loadTimeouts.append(timeout)
            let url = plain(tabs[i])
            func asked() -> Bool {
                pages[url].map { page in
                    page.html.map { PageScripts.run("String(\(condition))", html: $0, at: tabs[i]) == "true" } ?? PageScripts.holds(condition, at: tabs[i], page, body(url) ?? [:], leaving: stale > 0 && leaving)
                } ?? false
            }
            // 真的 `wait` 會一直問到時間用完；伺服器在這段時間裡回應
            var holds = asked()
            while !holds, stale > 0, !silent, timeout != "1000" { stale -= 1; holds = asked() }
            passing = holds
            return holds ? SafariRun(status: 0) : SafariRun(status: 1, stderr: "Error: timeout")
        case "js":
            guard let i = target(args), let script = args.last else { return Self.notFound }
            if !args.contains("--large") {
                let literal = script[script.range(of: "})(", options: .backwards)!.upperBound...].dropLast()
                let address = try! JSONSerialization.jsonObject(with: Data(literal.utf8), options: .fragmentsAllowed) as! String
                leaving = PageScripts.leavesAWord(script, at: tabs[i])
                let now = plain(tabs[i]) == plain(address) ? nil : lastRead
                if plain(tabs[i]) == plain(address) { stale = reloadsAfter } else { stale = 0 }
                if let shown = go(address) {
                    tabs[i] = shown
                    drawn = now.map { (stillDraws[plain(address), default: 0], $0) }
                }
                pages[plain(address)]?.age = 0
                return SafariRun(status: 0, stdout: "going\n")
            }
            if let readingFails { return SafariRun(status: 1, stderr: readingFails) }
            let url = plain(tabs[i])
            guard let page = pages[url] else { return SafariRun(status: 0, stdout: #"{"text":"another page","ready":true,"length":12}"#) }
            if let html = page.html { return SafariRun(status: 0, stdout: PageScripts.run(script, html: html, at: tabs[i]) + "\n") }
            var body = body(url)!
            lastRead = body
            if script == JournalContentsPage.headExpression {
                body["ready"] = page.loads
                body["length"] = (body["text"] as? String ?? "").utf16.count
                body["leaving"] = stale > 0 && leaving
            } else if let d = drawn, d.times > 0 { drawn = (d.times - 1, d.body) } else if stale == 0 { reads[url, default: 0] += 1 }
            if let elsewhere = leavesWhileRead[url] { tabs[i] = elsewhere + tabs[i].drop { $0 != "#" } }
            return SafariRun(status: 0, stdout: String(decoding: try! JSONSerialization.data(withJSONObject: body), as: UTF8.self) + "\n")
        default: return SafariRun(status: 64, stderr: "Error: unexpected \(args)")
        }
    }

    static let notFound = SafariRun(status: 1, stderr: "Error: No Safari document matches\n")
}

/// 在真的網頁引擎裡執行收集運算式：HTML 直接載入，不連網。JavaScriptCore 沒有 DOM，而這裡要驗的正是選擇器與 DOM 走訪。
enum PageScripts {
    /// `wait --js` 的條件對一個沒有 HTML 的假頁面成不成立：條件照原樣執行，只有它會問的三個物件是替身。
    static func holds(_ condition: String, at address: String, _ page: FakeSafari.Page, _ body: [String: Any], leaving: Bool = false) -> Bool {
        let u = URLComponents(string: address)!
        let state: [String: Any] = ["hash": u.percentEncodedFragment.map { "#" + $0 } ?? "", "pathname": u.percentEncodedPath, "search": u.percentEncodedQuery.map { "?" + $0 } ?? "",
                                    "ready": page.loads ? "complete" : "interactive", "text": body["text"] as? String ?? "", "status": body["status"] ?? NSNull(), "age": page.age]
        let js = JSContext()!
        js.evaluateScript("const S = \(String(decoding: try! JSONSerialization.data(withJSONObject: state), as: UTF8.self)), window = {akashicLeaving: \(leaving ? "true" : "undefined")}, location = S, document = {readyState: S.ready, body: {innerText: S.text}},"
                          + " performance = {timeOrigin: Date.now() - S.age * 1000, getEntriesByType: () => [{responseStatus: S.status === null ? undefined : S.status}]};")
        let answer = js.evaluateScript("!!(\(condition))")
        precondition(js.exception == nil, "the condition does not run: \(js.exception!)")
        return answer!.toBool()
    }

    /// 換頁的運算式有沒有在它離開的那一頁留下字：照原樣執行，`window` 與 `location` 是替身。
    static func leavesAWord(_ script: String, at address: String) -> Bool {
        let js = JSContext()!
        js.evaluateScript("const window = {}, location = {href: '\(address)', reload() {}};")
        js.evaluateScript(script)
        precondition(js.exception == nil, "the script does not run: \(js.exception!)")
        return js.evaluateScript("!!window.akashicLeaving")!.toBool()
    }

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
