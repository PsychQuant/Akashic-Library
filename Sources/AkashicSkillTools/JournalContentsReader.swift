import Foundation
import AkashicCore

/// 從期刊網站逐期讀目錄（#958）：`akashic journal-toc list` 與 `read` 的編排。步驟與判準是 `akashic-venue-works` 的 `references/journal-toc.md`、
/// 開分頁與停止的程序是 `web-access.md`；這裡是它們的程式，只透過 `SafariBrowser` 碰瀏覽器，所以每一條路徑都能對假瀏覽器跑。
///
/// **一個分頁、一次一頁**，頁與頁之間停頓。分頁以一次性記號（網址的 fragment）認，記號寫進資料夾：下一次執行接著用同一個分頁。
///
/// **兩種停下分開**：這台電腦讀不到（分頁沒到、讀回的東西斷掉）等一下在同一個分頁再試，間隔遞增、次數有限；網站起疑、要人驗證、到了別的主機
/// 一律不重試、分頁留著。2026-12-28 到 2027-01-02 讀一本 369 期的期刊時停下 11 次，都是分頁沒有到、換不了頁或讀不到，沒有一次是網站的訊號。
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

    /// 頁與頁之間的停頓：5 到 60 秒、一半不超過 10 秒（使用者 2026-12-28：「一頁一頁慢慢讀」）。沒有旗標可以改短。
    static let pauseArguments = ["wait", "--jitter", "cauchy", "--min", "5000", "--max", "60000", "--median", "10000"]
    /// 這台電腦讀不到時，連續第幾次失敗之後等幾秒。用完就停。
    public static let retryWaits: [Double] = [60, 120, 300, 600, 600, 600]
    /// 換頁之後等分頁出現新網址，最多看幾次（每次隔一秒），而且最多等這麼多秒：電腦忙的時候，看一次本身就要好幾秒。
    static let arrivalChecks = 180
    static let arrivalSeconds = 180.0
    static let loadTimeoutMilliseconds = 180_000
    /// 上一次執行最後的請求在這麼多秒之內，這一次的第一頁之前也停頓：連著跑兩次不能比一次跑兩頁快
    static let recentRequestSeconds = 60.0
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
    /// 這次執行看到過自己的分頁
    private var sawTab = false
    /// 開了、還沒出現的分頁的記號：再等它，不再開一個
    private var opened: String?
    /// 上一次看分頁時，別的分頁的網址，與自己的分頁在哪個視窗、第幾個。自己的分頁認不出來時，靠它們分出「被關掉」與「被網站帶走」
    private var others: [String] = []
    private var lastLook: [Tab] = []
    private var place: (window: Int, tab: Int)?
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
            try self.folder.startProgress()
            if let layoutText { try self.folder.writeLayout(layoutText) }   // 讀得出清單的版面才留下
            if merged.progress != progress { try self.folder.write(merged.progress) }
            try self.folder.write(JournalIssueList(source: address, retrieved: self.stamp(), issues: merged.issues))
            let before = Set((old?.issues ?? []).map(\.url))
            self.out("\(merged.issues.count) issues on the list, \(found.filter { !before.contains($0.url) }.count) new")
            let gone = merged.issues.filter { $0.notShown == true }
            if !gone.isEmpty {
                self.out("\(gone.count) issues that were on the list are not on the page this time; they stay on the list. Look at the page: it may not have been drawn completely")
                gone.forEach { self.out("  \(Self.shown(issue: $0))") }
            }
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

    /// 讀還沒完成的期別，最多 `max` 期。`only` 指定一期時只讀那一期，已經讀完的也重讀；重讀沒有讀成就留著原來的那一行。
    public func read(max: Int?, layoutText: Data?, only: (year: String?, volume: String, label: String)? = nil) -> Int32 {
        run {
            guard let list = try self.folder.list() else { throw Stop(code: ExitCode.usage, message: "there is no issues.json: run journal-toc list first") }
            let layout = try self.layout(layoutText)
            if let layoutText { try self.folder.writeLayout(layoutText) }
            self.site = WebRead.origin(of: try self.checked(list.source, "the page of all issues"))
            let progress = try self.folder.progress()
            let done = Set(progress.filter(\.status.done).map(\.issue.key)), tried = Set(progress.map(\.issue.key)).union(try self.folder.stoppedAt())
            // 還沒試過的先：一期一直對不上標題、或它的頁面打不開時，重跑仍會把其他的讀完，最後才回到它
            let open = list.issues.filter { !done.contains($0.key) }
            let left = open.filter { !tried.contains($0.key) } + open.filter { tried.contains($0.key) }
            let linkless = left.filter(\.url.isEmpty)
            for issue in linkless where only == nil { self.err("no address for \(Self.shown(issue: issue)): read it by hand, or mark it absent") }
            var todo = Array(left.filter { !$0.url.isEmpty }.prefix(max ?? Int.max))
            if let only {
                todo = list.find(year: only.year, volume: only.volume, label: only.label)
                guard todo.count == 1, !todo[0].url.isEmpty else {
                    throw Stop(code: ExitCode.usage, message: "\(todo.count) issues on the list have this volume and label\(todo.count == 1 ? ", and it has no address" : "")")
                }
            }
            if !todo.isEmpty { try self.lookAtTheTab() }
            var emptyInARow = 0
            for issue in todo {
                let url = try self.sameSite(issue.url, Self.shown(issue: issue))
                let earlier = try self.folder.progress().first { $0.issue.key == issue.key }
                let line: JournalProgressLine
                do { line = try self.readIssue(issue, url, layout, earlier) } catch let stop as Stop where stop.code == ExitCode.look {
                    try self.folder.write(stoppedAt: try self.folder.stoppedAt().union([issue.url]))
                    throw stop
                }
                if let earlier, !earlier.articles.isEmpty, line.articles.isEmpty {
                    throw Stop(code: ExitCode.look, message: "\(Self.shown(issue: issue)) is \(line.status.rawValue) this time; the line with \(earlier.articles.count) articles stays as it was")
                }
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
            let states = Dictionary(try self.folder.progress().map { ($0.issue.key, $0.status) }, uniquingKeysWith: { $1 })
            let notDone = list.issues.filter { !(states[$0.key]?.done ?? false) }, withoutArticles = notDone.filter { states[$0.key] == .empty }
            self.out(notDone.isEmpty ? "every issue on the list is done" : "\(notDone.count) issues left")
            if !withoutArticles.isEmpty {
                self.out("\(withoutArticles.count) of them showed no article: look at the page, then read them again or mark them no-articles")
                withoutArticles.forEach { self.out("  \(Self.shown(issue: $0))") }
            }
            self.closeTheTab()
        }
    }

    /// 一期，含它的每一頁。全部讀完才回一行；途中停下什麼都不寫，下一次從第一頁重來。`earlier` 是這一期原來的那一行：
    /// 人說過它的標題是網站印錯的（`mark --as wrong-heading`），頁面上仍是同一個標題就採用。
    private func readIssue(_ issue: JournalIssue, _ url: String, _ layout: JournalLayout, _ earlier: JournalProgressLine?) throws -> JournalProgressLine {
        let accepted = earlier?.headingAccepted == true ? earlier?.heading : nil
        let expression = JournalContentsPage.issueExpression(layout.issue)
        var articles: [JournalArticle] = [], known = Set<String>(), shown: String?, usedAccepted = false
        func take(_ address: String, number: Int) throws -> JournalContentsPage? {
            func right(_ page: JournalContentsPage) -> (heading: Bool, page: Bool, fresh: Bool) {
                let verdict = layout.judge(headings: page.headings, year: issue.year, volume: issue.volume, label: issue.label)
                shown = verdict.shown
                usedAccepted = !verdict.same && accepted != nil && verdict.shown == accepted
                return (verdict.same || usedAccepted, number == 1 || page.position(layout.issue)?.page == number,
                        number == 1 || page.articles(layout.issue).contains { !known.contains($0.url) })
            }
            var page = try patiently { try visit(address, expression) }   // 一頁一頁重試：第 3 頁讀不到時不必從第 1 頁重來
            var verdict = right(page)
            if !verdict.heading || !verdict.page || !verdict.fresh {
                // 換頁之後頁面可能還畫著上一期，或同一期的上一頁：在同一頁等一下再讀一次，不再發請求
                page = try patiently { try pause(); return try collect(expression) }
                verdict = right(page)
            }
            guard verdict.heading else { return nil }
            guard verdict.page else { throw Stop(code: ExitCode.look, message: "the link to page \(number) of \(Self.shown(issue: issue)) leads to another page") }
            guard verdict.fresh else { throw Stop(code: ExitCode.look, message: "page \(number) of \(Self.shown(issue: issue)) shows no article that the pages before it did not show") }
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
            guard following.position(layout.issue)?.of == total else {
                throw Stop(code: ExitCode.look, message: "\(Self.shown(issue: issue)) said that it has \(total) pages of contents, and page \(number) says another number")
            }
            page = following
        }
        return JournalProgressLine(issue: issue, retrieved: stamp(), status: articles.isEmpty ? .empty : .read, heading: shown, contentPages: total,
                                   note: usedAccepted ? earlier?.note : nil, headingAccepted: usedAccepted ? true : nil, articles: articles)
    }

    // MARK: - 一頁

    /// 到這個網址，確定是這一頁，收集。分頁已經在這一頁、而且是一小時內載入的（上一次讀到一半斷掉，或人剛在那裡驗證完）就不再發請求；
    /// 更久的重新載入——停下幾天之後重取清單，要的是現在的清單。
    private func visit(_ url: String, _ expression: String) throws -> JournalContentsPage {
        if let current = try tab(), JournalText.withoutFragment(current) == url, loaded(url, timeout: 1_000, within: 3_600_000) { return try collect(expression) }
        if try requests > 0 || sinceLastRequest() < Self.recentRequestSeconds { try pause() }
        try go(to: url)
        guard loaded(url, timeout: Self.loadTimeoutMilliseconds) else { throw try whyNotLoaded(url) }
        return try collect(expression)
    }

    /// 上一次對網站發請求到現在幾秒；沒有紀錄、或時鐘往回調過，就當成很久。
    private func sinceLastRequest() throws -> Double {
        guard let last = folder.lastRequest() else { return .infinity }
        let gone = now().timeIntervalSince1970 - last
        return gone >= 0 ? gone : .infinity
    }

    /// 在自己的分頁換到 `url`；還沒有分頁就開一個（新版 safari-browser 開在背景）。記號與時間在送出之前寫下：在兩者之間被中斷，
    /// 下一次執行仍認得那個分頁。
    private func go(to url: String) throws {
        if let waiting = opened {
            // 上一次已經開了，只是還沒出現：再等它，不再發請求
            if try arrived(waiting, checks: Self.arrivalChecks, opening: url) { opened = nil; return }
            throw Computer(message: "the tab that was opened did not appear")
        }
        let next = newMark()
        let address = url + "#" + next
        marks.append(next)
        try folder.write(marks: marks)
        try folder.write(lastRequest: now().timeIntervalSince1970)
        requests += 1
        if sawTab {
            // 網址只差 fragment 時瀏覽器不會重新載入，所以另外叫它載入
            let literal = PyJSON.javaScriptLiteral(address)
            let r = browser.run(["js"] + lock + ["(u => { const same = location.href.split('#')[0] === u.split('#')[0]; location.href = u; if (same) location.reload(); return 'going'; })(\(literal))"])
            // 換頁會打斷回傳：結束碼不是 0 時只多等幾秒，看分頁是不是其實已經過去了
            if try arrived(next, checks: r.status == 0 ? Self.arrivalChecks : 5) { return }
            throw Computer(message: r.status == 0 ? "the tab did not reach the page" : "the tab could not be sent to the page: \(Self.firstLine(r.stderr))")
        }
        others = try addresses().map(\.url)
        let r = browser.run(["open", "--new-tab", "--profile", profile, address])
        guard r.status == 0 else { throw Computer(message: "a tab could not be opened: \(Self.firstLine(r.stderr))") }
        opened = next
        if try arrived(next, checks: Self.arrivalChecks, opening: url) { opened = nil; return }
        throw Computer(message: "the tab did not reach the page")
    }

    /// 分頁帶著這個記號了沒有，每隔一秒看一次。`opening`：這是剛開的分頁，還沒見過；它可能一開始就被網站帶走而沒有記號，所以也看有沒有多出別的分頁。
    private func arrived(_ mark: String, checks: Int, opening url: String? = nil) throws -> Bool {
        let start = now()
        for _ in 0..<checks where now().timeIntervalSince(start) < Self.arrivalSeconds {
            if try tab() != nil, marks.first == mark { return true }
            if url != nil, let service = newTab({ BotSignals.isKnownVerificationService(url: $0) }) { throw taken(to: service) }
            sleeper(1)
        }
        if url != nil, let stranger = newTab({ _ in true }) { throw taken(to: stranger) }
        return false
    }

    /// 開分頁之後多出來、沒有記號的那一個。分頁的個數沒有變多就不是：那是人在自己的分頁裡換了網址。
    private func newTab(_ fits: (String) -> Bool) -> String? { lastLook.count > others.count ? strangers(among: lastLook).map(\.url).first(where: fits) : nil }

    /// 分頁自己說：在這一頁、帶著這一次的記號、載完、伺服器沒有回錯誤、內文不是空的。Safari 先回報新網址，內容可能還是上一頁的，所以問的是頁面自己的 `location`。
    /// `within`：另外要求這一頁是這麼多毫秒之內載入的。
    private func loaded(_ url: String, timeout: Int, within age: Int? = nil) -> Bool {
        guard let mark = marks.first else { return false }
        let path = String(url.dropFirst(site.count))
        let condition = "location.hash === '#\(mark)' && location.pathname + location.search === \(PyJSON.javaScriptLiteral(path.hasPrefix("/") ? path : "/" + path))"
            + " && document.readyState === 'complete' && !!document.body && document.body.innerText.length > 200"
            + " && ((performance.getEntriesByType('navigation')[0] || {}).responseStatus || 200) < 400"
            + (age.map { " && Date.now() - performance.timeOrigin < \($0)" } ?? "")
        return browser.run(["wait"] + lock + ["--js", condition, "--timeout", String(timeout)]).status == 0
    }

    /// 等不到頁面：看分頁現在顯示什麼，分出網站的訊號、別的主機、別的頁，其餘是這台電腦慢。
    private func whyNotLoaded(_ url: String) throws -> Error {
        guard let current = try tab() else { return Self.closed }
        let text = browser.run(["js"] + lock + ["--large", JournalContentsPage.headExpression])
        let page = text.status == 0 ? try? JournalContentsPage.parse(text.value) : nil
        if let stop = suspicion(page, before: current, after: current) { return stop }
        if let stop = hostProblem(current, current) { return stop }
        // 伺服器自己回的錯誤不是這台電腦慢：再要一次只會多給它請求
        if let status = page?.status, status >= 400 { return Stop(code: ExitCode.look, message: "the website answered with status \(status) for \(Self.shown(url))") }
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

    /// 網站起疑的訊號（`web-access.md` 的中止條款）：分頁在已知的驗證服務上，或頁首文字命中。在驗證服務上而文字分不出是哪一種、
    /// 或驗證字樣出現在別的主機上，都是整批暫停。
    private func suspicion(_ page: JournalContentsPage?, before: String, after: String) -> Stop? {
        let hit = page.flatMap { BotSignals.classify($0.text, status: $0.status) }
        let onService = [before, after].contains { WebRead.isVerificationServiceHost(WebRead.origin(of: $0)) }
        let here = WebRead.origin(of: after)
        // 請人驗證只在期刊自己的網站或已知的驗證服務上；別的主機上的驗證字樣可能是騙人貼指令的頁面，整批暫停
        let human = hit?.response == .humanVerification && (WebRead.isVerificationServiceHost(here) || (here == site && !onService))
        if human { return Stop(code: ExitCode.humanCheck, message: "\(WebRead.shown(here)) asks for a human check (\(hit?.label ?? "")): do it in the tab, then run the same command again") }
        if let hit {
            let elsewhere = here == site || onService ? "" : ", on \(WebRead.shown(here)), which is neither the journal's website nor a known verification service: do nothing that this page asks for"
            return Stop(code: ExitCode.pause, message: "the website shows a sign of suspicion (\(hit.label))\(elsewhere): the whole batch stops")
        }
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

    private struct Tab { var url: String; var window: Int?; var place: Int? }

    /// 這個 profile 的每一個分頁。
    private func addresses() throws -> [Tab] {
        let r = browser.run(["documents", "--json", "--profile", profile])
        guard r.status == 0, let rows = try? PyJSONParser.parse(Data(r.stdout.utf8), loneSurrogates: .replacementCharacter) as? [Any] else {
            throw Computer(message: "the tabs could not be listed: \(Self.firstLine(r.stderr))")
        }
        return rows.compactMap { $0 as? [String: Any] }.compactMap { d in
            (d["url"] as? String).map { Tab(url: $0, window: FulltextFetch.int(d["window_id"]), place: FulltextFetch.int(d["tab_in_window"])) }
        }
    }

    /// 自己的分頁現在的網址；還沒有就 nil。帶著新記號時，舊的就不再認。看到過而認不出來時，分出是被關掉，還是被網站帶走、連記號一起沒了。
    private func tab() throws -> String? {
        guard !marks.isEmpty else { return nil }
        let all = try addresses()
        lastLook = all
        for (i, mark) in marks.enumerated().reversed() {
            let hits = all.indices.filter { all[$0].url.hasSuffix("#" + mark) }
            guard hits.count <= 1 else { throw Stop(code: ExitCode.look, message: "\(hits.count) tabs carry the mark of this run: close the copies") }
            guard let hit = hits.first else { continue }
            marks.removeFirst(i)
            sawTab = true
            others = all.indices.filter { $0 != hit }.map { all[$0].url }
            place = all[hit].window.flatMap { w in all[hit].place.map { (w, $0) } }
            return all[hit].url
        }
        guard sawTab else { return nil }
        // 頁面的腳本換網址時不會沿用 `#` 之後的記號（伺服器的轉址會）。原來的位置上有一個先前沒有的網址，就是它
        let stranger = strangers(among: all).first { t in place.map { $0 == (t.window ?? -1, t.place ?? -1) } ?? true }
        sawTab = false
        throw stranger.map { taken(to: $0.url) } ?? Self.closed
    }

    /// 上一次看的時候沒有的分頁；還沒有網址的空白分頁不算。
    private func strangers(among all: [Tab]) -> [Tab] {
        var known = Dictionary(others.map { ($0, 1) }, uniquingKeysWith: +)
        return all.filter { t in
            if let n = known[t.url], n > 0 { known[t.url] = n - 1; return false }
            return t.url.hasPrefix("http://") || t.url.hasPrefix("https://")
        }
    }

    /// 分頁被網站帶到 `url`，記號沒有了。讀不到它的文字，所以驗證服務一律整批暫停。都不重試：再要一次就是在網站起疑時重複開頁。
    private func taken(to url: String) -> Stop {
        let origin = WebRead.origin(of: url), end = "; the end of its address is gone, so this command does not follow it: look at that tab, and close it before the next run"
        if BotSignals.isKnownVerificationService(url: url) { return Stop(code: ExitCode.pause, message: "the website sent the tab to the verification service \(WebRead.shown(origin)): the whole batch stops\(end)") }
        if origin != site { return Stop(code: ExitCode.otherHost, message: "the tab is on \(WebRead.shown(origin)), not on \(WebRead.shown(site))\(end)") }
        if let look = BotSignals.urlGateLook(url) { return Stop(code: ExitCode.pause, message: "the website sent the tab to a \(look) page: the whole batch stops\(end)") }
        return Stop(code: ExitCode.look, message: "the website removes the end of the address, by which this command knows its own tab: this website cannot be read with it (\(Self.shown(JournalText.withoutFragment(url))))")
    }

    private static let closed = Stop(code: ExitCode.computer, message: "the tab was closed: run the same command again to go on in a new one")

    /// 做完了才關自己的分頁；停下的時候留著給人看。
    private func closeTheTab() {
        guard sawTab else { return }
        if browser.run(["close"] + lock).status == 0 { folder.forgetMarks(); sawTab = false; marks = [] } else { err("the tab could not be closed; it is still open") }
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
