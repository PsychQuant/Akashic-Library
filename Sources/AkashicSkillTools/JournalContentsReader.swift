import Foundation
import AkashicCore

/// 從期刊網站逐期讀目錄（#958）：`akashic journal-toc list` 與 `read` 的編排。步驟與判準是 `akashic-venue-works` 的 `references/journal-toc.md`、
/// 開分頁與停止的程序是 `web-access.md`；這裡是它們的程式，只透過 `SafariBrowser` 碰瀏覽器，所以每一條路徑都能對假瀏覽器跑。
///
/// **一個分頁、一次一頁**，頁與頁之間停頓。分頁以一次性記號（網址的 fragment）認，記號寫進資料夾：下一次執行接著用同一個分頁。
///
/// **兩種停下分開**：這台電腦讀不到（分頁沒到、讀回的東西斷掉）等一下在同一個分頁再試，間隔遞增、次數有限；網站起疑、要人驗證、到了別的主機
/// 一律不重試、分頁留著。2026-12-28 到 2027-01-02 讀 369 期時停下的 11 次全部是前一種。
public final class JournalContentsReader {
    /// 結束碼——**封閉列舉，只有這六個**（命令列打錯另是 64）。0 到 4 與 `web-read` 的同義。
    public enum ExitCode {
        /// 做完，或讀到指定的期數
        public static let done: Int32 = 0
        /// 這台電腦讀不到；重跑會接著讀
        public static let computer: Int32 = 1
        /// 網站起疑：整批暫停
        public static let pause: Int32 = 2
        /// 等人在那個分頁驗證
        public static let humanCheck: Int32 = 3
        /// 分頁在別的主機上
        public static let otherHost: Int32 = 4
        /// 要人看：標題第二次仍不同、連續兩期一篇都沒抓到、版面認不出來
        public static let look: Int32 = 5
        /// 呼叫或檔案不對
        public static let usage: Int32 = 64
    }

    /// 頁與頁之間的停頓：5 到 60 秒、一半不超過 10 秒（使用者 2026-12-27：「一頁一頁慢慢讀」）。沒有旗標可以改短。
    static let pauseArguments = ["wait", "--jitter", "cauchy", "--min", "5000", "--max", "60000", "--median", "10000"]
    /// 這台電腦讀不到時，連續第幾次失敗之後等幾秒。用完就停。
    public static let retryWaits: [Double] = [60, 120, 300, 600, 600, 600]
    /// 換頁之後等分頁出現新網址，最多看幾次（每次隔一秒），而且最多等這麼多秒：電腦忙的時候，看一次本身就要好幾秒。
    static let arrivalChecks = 180
    static let arrivalSeconds = 180.0
    static let loadTimeoutMilliseconds = 180_000
    static let maxContentPages = 200

    /// 以某個結束碼結束。
    struct Stop: Error { var code: Int32; var message: String }
    /// 這台電腦的失敗：可以再試。
    struct Computer: Error { var message: String }

    private let browser: SafariBrowser
    private let profile: String
    private let folder: JournalFolder
    private let sleeper: (Double) -> Void
    private let now: () -> Date
    private let newMark: () -> String
    private let out: (String) -> Void
    private let err: (String) -> Void

    /// 自己的分頁可能帶著的記號，舊的在前；空的是還沒有分頁。換頁之後、新網址出現之前，分頁還帶著舊的那一個，所以兩個都認
    private var marks: [String] = []
    /// 這次執行看到過自己的分頁：之後不見了就是被關掉
    private var sawTab = false
    private var requests = 0
    private var site = ""

    public init(browser: SafariBrowser, profile: String, folder: JournalFolder,
                sleeper: @escaping (Double) -> Void = { Thread.sleep(forTimeInterval: $0) }, now: @escaping () -> Date = Date.init,
                newMark: @escaping () -> String = FulltextFetch.newMark, out: @escaping (String) -> Void, err: @escaping (String) -> Void) {
        self.browser = browser; self.profile = profile; self.folder = folder
        self.sleeper = sleeper; self.now = now; self.newMark = newMark; self.out = out; self.err = err
    }

    // MARK: - list

    /// 取期別清單，寫 `issues.json`。`layoutText` 是 nil 時用資料夾裡的版面。
    public func list(index: String, layoutText: Data?) -> Int32 {
        run {
            let address = try self.checked(index, "the page of all issues")
            let old = try self.folder.list()
            if let old, old.source != address {
                throw Stop(code: ExitCode.usage, message: "this folder began with another page of all issues (\(Self.shown(old.source))): use a new folder")
            }
            let layout = try self.layout(layoutText)
            self.site = WebRead.origin(of: address)
            try self.lookAtTheTab()
            var waiting = [address], visited = Set<String>(), found: [JournalIssue] = [], known = Set<String>()
            while let url = waiting.first {
                waiting.removeFirst()
                guard visited.insert(url).inserted else { continue }
                guard visited.count <= Self.maxContentPages else { throw Stop(code: ExitCode.look, message: "the list of issues has more than \(Self.maxContentPages) pages") }
                let expression = JournalContentsPage.indexExpression(layout.index)
                var page = try self.patiently { try self.visit(url, expression) }
                var fresh = try page.issues.map { try self.issue($0, layout.index) }.filter { !known.contains($0.url) }
                if fresh.isEmpty, !known.isEmpty {
                    // 一期新的都沒有：可能還畫著清單的上一頁，同一頁等一下再讀一次
                    page = try self.patiently { try self.pause(); return try self.collect(expression) }
                    fresh = try page.issues.map { try self.issue($0, layout.index) }.filter { !known.contains($0.url) }
                }
                for issue in fresh where known.insert(issue.url).inserted { found.append(issue) }
                waiting += try page.more.map { try self.sameSite($0.url, "a further page of the list") }.filter { !visited.contains($0) }
            }
            guard !found.isEmpty else { throw Stop(code: ExitCode.look, message: "no link to an issue was found: look at the page and at index.issue of the layout") }
            let progress = try self.folder.progress()
            let merged = JournalFolder.merge(found: found, into: old, progress: progress)
            if let layoutText { try self.folder.writeLayout(layoutText) }   // 讀得出清單的版面才留下
            if merged.progress != progress { try self.folder.write(merged.progress) }
            try self.folder.write(JournalIssueList(source: address, retrieved: self.stamp(), issues: merged.issues))
            let before = Set((old?.issues ?? []).map(\.url))
            self.out("\(merged.issues.count) issues on the list, \(found.filter { !before.contains($0.url) }.count) new")
            self.closeTheTab()
        }
    }

    private func issue(_ link: JournalContentsPage.IssueLink, _ layout: JournalLayout.Index) throws -> JournalIssue {
        let text = link.group + "\n" + link.text
        guard let volume = JournalText.value(text, pattern: layout.volume), let year = JournalText.value(text, pattern: layout.year),
              let label = JournalText.value(link.text, pattern: layout.label) else {
            throw Stop(code: ExitCode.look, message: "no year, volume or label in the entry \"\(Self.shown(link.group)) / \(Self.shown(link.text))\": look at the index part of the layout")
        }
        return JournalIssue(year: year, volume: volume, label: label, url: try sameSite(link.url, "the issue \(volume) \(label)"))
    }

    // MARK: - read

    /// 讀還沒完成的期別，最多 `max` 期。
    public func read(max: Int?, layoutText: Data?) -> Int32 {
        run {
            guard let list = try self.folder.list() else { throw Stop(code: ExitCode.usage, message: "there is no issues.json: run journal-toc list first") }
            let layout = try self.layout(layoutText)
            if let layoutText { try self.folder.writeLayout(layoutText) }
            self.site = WebRead.origin(of: try self.checked(list.source, "the page of all issues"))
            let progress = try self.folder.progress()
            let done = Set(progress.filter(\.status.done).map(\.issue.key)), tried = Set(progress.map(\.issue.key))
            // 還沒讀過的先：一期一直對不上標題時，重跑仍會把其他的讀完，最後才回到它
            let open = list.issues.filter { !done.contains($0.key) }
            let left = open.filter { !tried.contains($0.key) } + open.filter { tried.contains($0.key) }
            let linkless = left.filter(\.url.isEmpty)
            for issue in linkless { self.err("no address for \(Self.shown(issue: issue)): read it by hand, or mark it absent") }
            let todo = left.filter { !$0.url.isEmpty }.prefix(max ?? Int.max)
            if !todo.isEmpty { try self.lookAtTheTab() }
            var emptyInARow = 0
            for issue in todo {
                let url = try self.sameSite(issue.url, Self.shown(issue: issue))
                let line = try self.patiently { try self.readIssue(issue, url, layout) }
                try self.folder.record(line)
                self.out("\(line.status.rawValue) \(Self.shown(issue: issue)): \(line.count)")
                switch line.status {
                case .mismatch:
                    throw Stop(code: ExitCode.look, message: "the page of \(Self.shown(issue: issue)) shows \(line.heading.map { "\"\(Self.shown($0))\"" } ?? "no heading that the layout finds")"
                               + " twice: look at the page, then at issue.headings of the layout")
                case .empty:
                    emptyInARow += 1
                    if emptyInARow == 2 { throw Stop(code: ExitCode.look, message: "two issues in a row without a single article: look at the page, then at issue.article of the layout") }
                case .read, .absent: emptyInARow = 0
                }
            }
            let remaining = left.count - todo.count
            self.out(remaining == 0 ? "every issue on the list is done" : "\(remaining) issues left")
            self.closeTheTab()
        }
    }

    /// 一期，含它的每一頁。全部讀完才回一行；途中停下什麼都不寫，下一次從第一頁重來。
    private func readIssue(_ issue: JournalIssue, _ url: String, _ layout: JournalLayout) throws -> JournalProgressLine {
        let expression = JournalContentsPage.issueExpression(layout.issue)
        var articles: [JournalArticle] = [], known = Set<String>(), shown: String?
        func take(_ address: String, number: Int) throws -> JournalContentsPage? {
            func right(_ page: JournalContentsPage) -> (heading: Bool, page: Bool) {
                let verdict = layout.judge(headings: page.headings, year: issue.year, volume: issue.volume, label: issue.label)
                shown = verdict.shown
                return (verdict.same, number == 1 || page.position(layout.issue)?.page == number)
            }
            var page = try visit(address, expression)
            var verdict = right(page)
            if !verdict.heading || !verdict.page {
                // 換頁之後頁面可能還畫著上一期，或同一期的上一頁：在同一頁等一下再讀一次，不再發請求
                try pause()
                page = try collect(expression)
                verdict = right(page)
            }
            guard verdict.heading else { return nil }
            guard verdict.page else { throw Stop(code: ExitCode.look, message: "the link to page \(number) of \(Self.shown(issue: issue)) leads to another page") }
            for article in page.articles(layout.issue) where known.insert(article.url).inserted { articles.append(article) }
            return page
        }
        func mismatch() -> JournalProgressLine { JournalProgressLine(issue: issue, retrieved: stamp(), status: .mismatch, heading: shown) }

        guard var page = try take(url, number: 1) else { return mismatch() }
        var total = 1
        if layout.issue.more != nil {
            if let position = page.position(layout.issue) {
                guard position.page == 1 else { throw Stop(code: ExitCode.look, message: "the address of \(Self.shown(issue: issue)) shows page \(position.page) of its contents") }
                total = position.of
            } else if !page.more.isEmpty {
                throw Stop(code: ExitCode.look, message: "the page of \(Self.shown(issue: issue)) links to further pages and does not say which page it is: look at issue.position of the layout")
            }
        }
        guard total <= Self.maxContentPages else { throw Stop(code: ExitCode.look, message: "\(Self.shown(issue: issue)) says it has \(total) pages of contents") }
        var visited: Set<String> = [url]
        for number in stride(from: 2, through: total, by: 1) {
            let links = try page.more.map { (url: try sameSite($0.url, "page \(number) of \(Self.shown(issue: issue))"), text: $0.text) }.filter { !visited.contains($0.url) }
            guard let next = links.first(where: { $0.text == String(number) }) ?? links.first else {
                throw Stop(code: ExitCode.look, message: "no link to page \(number) of \(total) of \(Self.shown(issue: issue))")
            }
            visited.insert(next.url)
            guard let following = try take(next.url, number: number) else { return mismatch() }
            page = following
        }
        return JournalProgressLine(issue: issue, retrieved: stamp(), status: articles.isEmpty ? .empty : .read, heading: shown, contentPages: total, articles: articles)
    }

    // MARK: - 一頁

    /// 到這個網址，確定是這一頁，收集。分頁已經在這一頁、而且是一小時內載入的（上一次讀到一半斷掉，或人剛在那裡驗證完）就不再發請求；
    /// 更久的重新載入——停下幾天之後重取清單，要的是現在的清單。
    private func visit(_ url: String, _ expression: String) throws -> JournalContentsPage {
        if let current = try tab(), JournalText.withoutFragment(current) == url, loaded(url, timeout: 1_000, within: 3_600_000) { return try collect(expression) }
        if requests > 0 { try pause() }
        try go(to: url)
        guard loaded(url, timeout: Self.loadTimeoutMilliseconds) else { throw try whyNotLoaded(url) }
        return try collect(expression)
    }

    /// 在自己的分頁換到 `url`；還沒有分頁就開一個（新版 safari-browser 開在背景）。
    private func go(to url: String) throws {
        let next = newMark()
        let address = url + "#" + next
        requests += 1
        if sawTab {
            // 網址只差 fragment 時瀏覽器不會重新載入，所以另外叫它載入
            let literal = PyJSON.javaScriptLiteral(address)
            let r = browser.run(["js"] + lock + ["(u => { const same = location.href.split('#')[0] === u.split('#')[0]; location.href = u; if (same) location.reload(); return 'going'; })(\(literal))"])
            marks.append(next)
            try folder.write(marks: marks)
            // 換頁會打斷回傳：結束碼不是 0 時只多等幾秒，看分頁是不是其實已經過去了
            if try arrived(next, checks: r.status == 0 ? Self.arrivalChecks : 5) { return }
            throw Computer(message: r.status == 0 ? "the tab did not reach the page" : "the tab could not be sent to the page: \(Self.firstLine(r.stderr))")
        }
        let before = (try? tabs(showing: url)) ?? 0
        let r = browser.run(["open", "--new-tab", "--profile", profile, address])
        guard r.status == 0 else { throw Computer(message: "a tab could not be opened: \(Self.firstLine(r.stderr))") }
        marks = [next]
        try folder.write(marks: marks)
        if try arrived(next, checks: Self.arrivalChecks) { return }
        if try tabs(showing: url) > before {
            throw Stop(code: ExitCode.look, message: "the website removes the end of the address, by which this command knows its own tab: this website cannot be read with it")
        }
        throw Computer(message: "the tab did not reach the page")
    }

    /// 分頁帶著這個記號了沒有，每隔一秒看一次。
    private func arrived(_ mark: String, checks: Int) throws -> Bool {
        let start = now()
        for _ in 0..<checks where now().timeIntervalSince(start) < Self.arrivalSeconds {
            if try tab() != nil, marks.first == mark { return true }
            sleeper(1)
        }
        return false
    }

    /// 分頁自己說：在這一頁、帶著這一次的記號、載完、內文不是空的。Safari 先回報新網址，內容可能還是上一頁的，所以問的是頁面自己的 `location`。
    /// `within`：另外要求這一頁是這麼多毫秒之內載入的。
    private func loaded(_ url: String, timeout: Int, within age: Int? = nil) -> Bool {
        guard let mark = marks.first else { return false }
        let path = String(url.dropFirst(site.count))
        let condition = "location.hash === '#\(mark)' && location.pathname + location.search === \(PyJSON.javaScriptLiteral(path.hasPrefix("/") ? path : "/" + path))"
            + " && document.readyState === 'complete' && !!document.body && document.body.innerText.length > 200"
            + (age.map { " && Date.now() - performance.timeOrigin < \($0)" } ?? "")
        return browser.run(["wait"] + lock + ["--js", condition, "--timeout", String(timeout)]).status == 0
    }

    /// 等不到頁面：看分頁現在顯示什麼，分出網站的訊號、別的主機、別的頁，其餘是這台電腦慢。
    private func whyNotLoaded(_ url: String) throws -> Error {
        guard let current = try tab() else { return Self.closed }
        let text = browser.run(["js"] + lock + ["--large", JournalContentsPage.headExpression])
        if text.status == 0, let page = try? JournalContentsPage.parse(text.value), let stop = suspicion(page, before: current, after: current) { return stop }
        if let stop = hostProblem(current, current) { return stop }
        if JournalText.withoutFragment(current) != url {
            if let look = BotSignals.urlGateLook(current) { return Stop(code: ExitCode.pause, message: "the website sent the tab to a \(look) page") }
            return Stop(code: ExitCode.look, message: "the website sent the tab to another page: \(Self.shown(JournalText.withoutFragment(current)))")
        }
        return Computer(message: "the page did not finish loading")
    }

    /// 在目前這一頁執行收集的運算式，前後都從 Safari 那一側看主機，先看停止訊號才交回。
    private func collect(_ expression: String) throws -> JournalContentsPage {
        guard let before = try tab() else { throw Self.closed }
        let r = browser.run(["js"] + lock + ["--large", expression])
        guard let after = try tab() else { throw Self.closed }
        let parsed = Result { try JournalContentsPage.parse(r.value) }
        let page = try? parsed.get()
        if let stop = suspicion(page, before: before, after: after) { throw stop }
        if let stop = hostProblem(before, after) { throw stop }
        guard r.status == 0 else { throw Computer(message: "the page could not be read: \(Self.firstLine(r.stderr))") }
        do { _ = try parsed.get() } catch JournalContentsPage.ReadProblem.layout(let why) {
            throw Stop(code: ExitCode.usage, message: "the browser refuses a selector of the layout: \(Self.shown(why))")
        } catch JournalContentsPage.ReadProblem.unusable(let why) { throw Computer(message: why) }
        guard let page, page.text.contains(where: { !$0.isWhitespace }) else { throw Computer(message: "the page has no text yet") }
        return page
    }

    /// 網站起疑的訊號（`web-access.md` 的中止條款）：分頁在已知的驗證服務上，或頁首文字命中。在驗證服務上而文字分不出是哪一種時整批暫停。
    private func suspicion(_ page: JournalContentsPage?, before: String, after: String) -> Stop? {
        let hit = page.flatMap { BotSignals.classify($0.text, status: $0.status) }
        let onService = [before, after].contains { WebRead.isVerificationServiceHost(WebRead.origin(of: $0)) }
        let human = hit?.response == .humanVerification && (!onService || WebRead.isVerificationServiceHost(WebRead.origin(of: after)))
        if human { return Stop(code: ExitCode.humanCheck, message: "the website asks for a human check (\(hit?.label ?? "")): do it in the tab, then run the same command again") }
        if let hit { return Stop(code: ExitCode.pause, message: "the website shows a sign of suspicion (\(hit.label)): the whole batch stops") }
        return onService ? Stop(code: ExitCode.pause, message: "the tab is on a verification service: the whole batch stops") : nil
    }

    private func hostProblem(_ before: String, _ after: String) -> Stop? {
        for url in [before, after] where WebRead.origin(of: url) != site {
            return Stop(code: ExitCode.otherHost, message: "the tab is on \(WebRead.shown(WebRead.origin(of: url))), not on \(WebRead.shown(site))")
        }
        return nil
    }

    /// 上一次停下的分頁還在：先看一眼，不發請求。訊號或別的主機還在就再停；關掉那個分頁，下一次就另開一個。
    private func lookAtTheTab() throws {
        marks = try folder.marks()
        guard !marks.isEmpty else { return }
        try patiently {
            guard let current = try self.tab() else { self.marks = []; self.folder.forgetMarks(); return }   // 分頁已經關了：這一次另開
            let r = self.browser.run(["js"] + self.lock + ["--large", JournalContentsPage.headExpression])
            guard let after = try self.tab() else { throw Self.closed }
            if let stop = self.suspicion(try? JournalContentsPage.parse(r.value), before: current, after: after) { throw stop }
            if let stop = self.hostProblem(current, after) { throw stop }
            guard r.status == 0 else { throw Computer(message: "the tab could not be read: \(Self.firstLine(r.stderr))") }
        }
    }

    // MARK: - 分頁

    /// 只認自己的分頁：這個 profile 裡、網址以目前的記號結尾的那一個。
    private var lock: [String] { ["--profile", profile, "--url-endswith", "#" + (marks.first ?? "akashic-no-tab")] }

    /// 這個 profile 每一個分頁的網址。
    private func addresses() throws -> [String] {
        let r = browser.run(["documents", "--json", "--profile", profile])
        guard r.status == 0, let rows = try? PyJSONParser.parse(Data(r.stdout.utf8), loneSurrogates: .replacementCharacter) as? [Any] else {
            throw Computer(message: "the tabs could not be listed: \(Self.firstLine(r.stderr))")
        }
        return rows.compactMap { ($0 as? [String: Any])?["url"] as? String }
    }

    /// 顯示這一頁、沒有記號的分頁有幾個。
    private func tabs(showing url: String) throws -> Int { try addresses().filter { $0 == url }.count }

    /// 自己的分頁現在的網址；還沒有就 nil，看到過而不見了就是被關掉。帶著新記號時，舊的就不再認。
    private func tab() throws -> String? {
        guard !marks.isEmpty else { return nil }
        let all = try addresses()
        for (i, mark) in marks.enumerated().reversed() {
            let hits = all.filter { $0.hasSuffix("#" + mark) }
            guard hits.count <= 1 else { throw Stop(code: ExitCode.look, message: "\(hits.count) tabs carry the mark of this run: close the copies") }
            if let url = hits.first { marks.removeFirst(i); sawTab = true; return url }
        }
        if sawTab { throw Self.closed }
        return nil
    }

    private static let closed = Stop(code: ExitCode.computer, message: "the tab was closed: run the same command again to go on in a new one")

    /// 做完了才關自己的分頁；停下的時候留著給人看。
    private func closeTheTab() {
        guard sawTab else { return }
        if browser.run(["close"] + lock).status == 0 { folder.forgetMarks() } else { err("the tab could not be closed; it is still open") }
    }

    // MARK: - 停頓與重試

    private func pause() throws {
        let r = browser.run(Self.pauseArguments)
        guard r.status == 0 else { throw Stop(code: ExitCode.computer, message: "the pause between two pages did not run: \(Self.firstLine(r.stderr))") }
    }

    /// 這台電腦讀不到就等一下再試，間隔遞增；次數用完才停。其他的停下原樣往外丟。
    private func patiently<T>(_ work: () throws -> T) throws -> T {
        for wait in Self.retryWaits {
            do { return try work() } catch let c as Computer {
                err("\(stamp()) \(c.message); trying again in \(Int(wait)) s")
                sleeper(wait)
            }
        }
        do { return try work() } catch let c as Computer {
            throw Stop(code: ExitCode.computer, message: "\(c.message), \(Self.retryWaits.count + 1) times in a row: run the same command again when this computer is less busy")   // display-safe-exempt: c.message 是本檔組成的句子，外來的字已過 shown
        }
    }

    // MARK: - 共用

    private func run(_ body: () throws -> Void) -> Int32 {
        do {
            guard let fd = try folder.lock() else { throw Stop(code: ExitCode.usage, message: "another journal-toc is working in this folder") }
            defer { close(fd) }
            try body()
            return ExitCode.done
        } catch let stop as Stop {
            err("✗ \(stop.message)")
            if stop.code != ExitCode.usage, sawTab, let mark = marks.first { err("  the tab stays open (its address ends with #\(mark))") }
            return stop.code
        } catch {
            err("✗ \(displaySafeErrorText(error))")
            return ExitCode.usage
        }
    }

    private func layout(_ text: Data?) throws -> JournalLayout {
        if let text { return try JournalLayout.parse(text) }
        guard let layout = try folder.layout() else { throw Stop(code: ExitCode.usage, message: "this folder has no layout yet: give --layout") }
        return layout
    }

    /// 要開的網址：形狀同 `web-read url`。
    private func checked(_ url: String, _ what: String) throws -> String {
        guard WebRead.judgeURL(url).code == 0 else { throw Stop(code: ExitCode.usage, message: "the address of \(what) has a shape that is not opened: \(Self.shown(url))") }
        return url
    }

    /// 頁面上的連結：去掉 fragment，形狀合格，而且與「所有卷期」頁同一個主機（`web-access.md`〈開哪個網址〉第 3 種）。
    private func sameSite(_ url: String, _ what: String) throws -> String {
        let plain = JournalText.withoutFragment(url)
        guard WebRead.judgeURL(plain).code == 0, WebRead.origin(of: plain) == site else {
            throw Stop(code: ExitCode.look, message: "the link to \(Self.shown(what)) is on another host or has a shape that is not opened: \(Self.shown(plain))")
        }
        return plain
    }

    private func stamp() -> String {
        let f = ISO8601DateFormatter()
        f.timeZone = .current
        return f.string(from: now())
    }

    private static func shown(issue: JournalIssue) -> String { shown("\(issue.year) v\(issue.volume) \(issue.label)") }
    private static func shown(_ s: String) -> String { displaySafeInvisible(s, max: 300) }
    private static func firstLine(_ s: String) -> String { shown(s.split(separator: "\n").first { !$0.hasPrefix("⚠") }.map(String.init) ?? "no message") }
}
