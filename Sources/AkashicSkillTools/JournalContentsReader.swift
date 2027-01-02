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
        /// 要人看：標題第二次仍不同、連續兩期一篇都沒抓到、版面認不出來、頁面載完了而幾乎沒有文字、自己的分頁認不出來了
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
    /// 開了、還沒出現的分頁：再等它，不再開一個。`before` 是開之前停在同一個網址的分頁有幾個
    private var opened: (mark: String, before: Int)?
    private var requests = 0
    /// 換頁之前，自己的分頁上那一頁的文章（網址）。新的一頁有這裡面的文章時，畫面可能還是那一頁
    private var shownBefore: Set<String> = []
    /// 下一次 `visit` 一定重新載入，即使分頁已經在那一頁
    private var loadAgain = false
    /// 正在讀的這一頁：停下時記下來，下一次才知道分頁還停在這裡
    private var visiting = ""
    /// 期刊自己的頁：「所有卷期」頁、清單上的每一期，與這一次去過的每一頁。網址長得像登入頁也不算登入頁
    private var ours: Set<String> = []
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
            let address = JournalText.address(try self.checked(index, "the page of all issues"))
            let old = try self.folder.list()
            if let old, JournalText.address(old.source) != address {
                throw Stop(code: ExitCode.usage, message: "this folder began with another page of all issues (\(Self.shown(old.source))): use a new folder")
            }
            let layout = try self.layout(layoutText)
            self.site = WebRead.origin(of: address)
            self.ours = Set([address] + (old?.issues ?? []).map(\.url))
            _ = try self.lookAtTheTab()
            var waiting = [address], visited = Set<String>(), found: [JournalIssue] = [], known = Set<String>()
            while let url = waiting.first {
                waiting.removeFirst()
                guard visited.insert(url).inserted else { continue }
                guard visited.count <= Self.maxContentPages else { throw Stop(code: ExitCode.look, message: "the list of issues has more than \(Self.maxContentPages) pages") }
                let expression = JournalContentsPage.indexExpression(layout.index)
                var page = try self.patiently { try self.visit(url, expression) }
                var fresh = try page.issues.map { try self.issue($0, layout.index) }.filter { !known.contains($0.key) }
                if fresh.isEmpty, !known.isEmpty {
                    // 一期新的都沒有：可能還畫著清單的上一頁，同一頁等一下再讀一次
                    page = try self.patiently { try self.pause(); return try self.collect(expression) }
                    fresh = try page.issues.map { try self.issue($0, layout.index) }.filter { !known.contains($0.key) }
                    guard !fresh.isEmpty else {
                        throw Stop(code: ExitCode.look, message: "a further page of the list shows no issue that the pages before it did not show: look at \(Self.shown(url)), then at index.more of the layout, which has to leave out a link back to a page that was read")
                    }
                }
                for issue in fresh where known.insert(issue.key).inserted { found.append(issue) }
                waiting += try page.more.map { try self.sameSite($0.url, "a further page of the list") }.filter { !visited.contains($0) }
            }
            guard !found.isEmpty else { throw Stop(code: ExitCode.look, message: "no link to an issue was found: look at the page and at index.issue of the layout") }
            let progress = try self.folder.progress()
            let merged = JournalFolder.merge(found: found, into: old, progress: progress)
            try self.folder.startProgress()
            if let layoutText { try self.folder.writeLayout(layoutText) }   // 讀得出清單的版面才留下
            if merged.progress != progress { try self.folder.write(merged.progress) }
            try self.folder.write(JournalIssueList(source: address, retrieved: self.stamp(), issues: merged.issues))
            self.out("\(merged.issues.count) issues on the list, \(merged.new) new")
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
    /// 同一年、卷、期別在清單上不只一項時，`address` 指出是哪一項。
    public func read(max: Int?, layoutText: Data?, only: (year: String?, volume: String, label: String)? = nil, address: String? = nil) -> Int32 {
        run {
            guard let list = try self.folder.list() else { throw Stop(code: ExitCode.usage, message: "there is no issues.json: run journal-toc list first") }
            let layout = try self.layout(layoutText)
            if let layoutText { try self.folder.writeLayout(layoutText) }
            self.site = WebRead.origin(of: try self.checked(list.source, "the page of all issues"))
            let progress = try self.folder.progress(), stopped = try self.folder.stoppedAt()
            let done = Set(progress.filter(\.status.done).map(\.issue.key))
            let open = list.issues.filter { !done.contains($0.key) }
            self.ours = Set(([list.source] + list.issues.map(\.url)).map { JournalText.address(JournalText.withoutFragment($0)) })
            // 分頁上可能還畫著的期別：網站列著的，與還沒讀完、這一次會去開的
            let others = list.issues.filter { !$0.url.isEmpty && ($0.notShown != true || !done.contains($0.key)) }
            var todo: [JournalIssue] = []
            if let only {
                guard let issue = try list.named(year: only.year, volume: only.volume, label: only.label, url: address) else {
                    throw Stop(code: ExitCode.usage, message: "no issue on the list has this volume and label\(address == nil ? "" : ", and this address")")
                }
                guard !issue.url.isEmpty else { throw Stop(code: ExitCode.usage, message: "this issue has no address") }
                todo = [issue]
            } else {
                for issue in open where issue.url.isEmpty { self.err("no address for \(Self.shown(issue: issue)): read it by hand, or mark it absent") }
            }
            if only != nil || open.contains(where: { !$0.url.isEmpty }) {
                let shows = try self.lookAtTheTab()
                // 還沒試過的先，試過的照上一次試的先後、最久的先：不論一期為什麼停下、停下幾次，重跑都會輪到每一期。
                // 等人驗證的那一期例外：分頁還停在它那裡，就是人驗證完了，照原來的次序接著讀；人把分頁關了就排到後面
                func lastTry(_ issue: JournalIssue) -> Int {
                    guard let stop = stopped[issue.key] else { return progress.contains { $0.issue.key == issue.key } ? 0 : -1 }
                    return stop.code == ExitCode.humanCheck && shows == stop.address ? -1 : stop.order
                }
                let left = open.filter { !$0.url.isEmpty }.map { (issue: $0, order: lastTry($0)) }
                if only == nil { todo = Array(left.enumerated().sorted { ($0.element.order, $0.offset) < ($1.element.order, $1.offset) }.map(\.element.issue).prefix(max ?? Int.max)) }
            }
            var emptyInARow = 0
            for issue in todo {
                let url = try self.sameSite(issue.url, Self.shown(issue: issue))
                let earlier = try self.folder.progress().first { $0.issue.key == issue.key }
                let line: JournalProgressLine
                do {
                    line = try self.readIssue(issue, url, layout, earlier, others.filter { $0.key != issue.key })
                    try self.mayReplace(earlier, line, Self.shown(issue: issue))
                } catch let stop as Stop where stop.code != ExitCode.usage {
                    self.remember(issue, code: stop.code)
                    throw stop
                }
                try self.folder.record(line)
                if !line.status.done { self.remember(issue, code: line.status == .mismatch ? ExitCode.look : ExitCode.done) }
                self.out("\(line.status.rawValue) \(Self.shown(issue: issue)): \(line.count)")
                switch line.status {
                case .mismatch:
                    if let other = self.alsoRight {
                        throw Stop(code: ExitCode.look, message: "the heading of the page of \(Self.shown(issue: issue)) (\"\(Self.shown(line.heading ?? ""))\") would be right for \(Self.shown(issue: other)) too: look at the page; "
                                   + "when it is the right one, mark it wrong-heading and read it again. When this happens to many issues, compare more of the heading in the layout")
                    }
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

    /// 這一期試過而沒有讀完。只影響下一次的次序：記不下來時說一聲，停下的原因與結束碼照舊。
    private func remember(_ issue: JournalIssue, code: Int32) {
        do {
            let stopped = try folder.stoppedAt(), here = JournalFolder.Stopped(code: code, order: (stopped.values.map(\.order).max() ?? 0) + 1, address: visiting)
            try folder.write(stoppedAt: stopped.merging([issue.key: here]) { $1 })
        } catch { err("where this run stopped could not be written down: \(displaySafeErrorText(error))") }
    }

    /// 最近一次 `readIssue` 回 `mismatch` 是因為標題對這一期也對：分不出是哪一期
    private var alsoRight: JournalIssue?

    /// 原來的那一行可不可以換成這一行：讀完的不換成比較少的，人認可過的標題只在這一期真的讀完時才換掉。
    private func mayReplace(_ earlier: JournalProgressLine?, _ line: JournalProgressLine, _ name: String) throws {
        guard let earlier else { return }
        if earlier.status.done, line.articles.count < Swift.max(earlier.articles.count, 1) {
            throw Stop(code: ExitCode.look, message: "\(name) is \(line.status.rawValue), with \(line.articles.count) articles this time; the line with \(earlier.articles.count) articles stays as it was: look at the page")
        }
        if earlier.headingAccepted == true, line.status != .read {
            var kept = earlier
            kept.headingSeen = line.status == .mismatch ? line.heading : nil
            try folder.record(kept)
            throw Stop(code: ExitCode.look, message: line.status == .empty ? "the page of \(name) shows no article; the heading that a person accepted stays: look at the page"
                       : "the page of \(name) shows \(line.heading.map { "\"\(Self.shown($0))\"" } ?? "no heading that the layout finds") twice, and not the heading that a person accepted; that judgement stays: look at the page, "
                       + "and when it is the right one, mark it wrong-heading again")
        }
    }

    /// 一期，含它的每一頁。全部讀完才回一行；途中停下什麼都不寫，下一次從第一頁重來。`earlier` 是這一期原來的那一行：
    /// 人說過它的標題是網站印錯的（`mark --as wrong-heading`），頁面上仍是同一個標題就採用。
    /// `others`：分頁上可能還畫著的其他期。標題對其中一期也對時分不出是哪一期，和標題不同一樣停下，人看過才採用。
    private func readIssue(_ issue: JournalIssue, _ url: String, _ layout: JournalLayout, _ earlier: JournalProgressLine?, _ others: [JournalIssue]) throws -> JournalProgressLine {
        alsoRight = nil
        let accepted = earlier?.headingAccepted == true ? earlier?.heading : nil
        let expression = JournalContentsPage.issueExpression(layout.issue)
        var articles: [JournalArticle] = [], known = Set<String>(), shown: String?, usedAccepted = false, neededAPerson = false
        func take(_ address: String, number: Int) throws -> JournalContentsPage? {
            func right(_ page: JournalContentsPage) -> (heading: Bool, page: Bool, fresh: Bool) {
                let verdict = layout.judge(headings: page.headings, year: issue.year, volume: issue.volume, label: issue.label, others: others), same = verdict.same && verdict.alsoOf == nil
                shown = verdict.shown
                alsoRight = verdict.alsoOf
                usedAccepted = !same && accepted != nil && verdict.shown == accepted
                // 後面的頁要帶來新的文章；第一頁不能有換頁之前就在分頁上的文章：標題會印錯、會兩期相同，文章不會（#998）
                return (same || usedAccepted, page.position(layout.issue)?.page ?? (number == 1 ? 1 : 0) == number,
                        number == 1 ? page.entries.allSatisfy { !shownBefore.contains($0.url) } : page.entries.contains { !known.contains($0.url) })
            }
            func settled() throws -> (page: JournalContentsPage, verdict: (heading: Bool, page: Bool, fresh: Bool)) {
                let first = try patiently { try visit(address, expression) }   // 一頁一頁重試：第 3 頁讀不到時不必從第 1 頁重來
                let verdict = right(first)
                guard !verdict.heading || usedAccepted || !verdict.page || !verdict.fresh else { return (first, verdict) }
                // 換頁之後頁面可能還畫著上一期，或同一期的別一頁：在同一頁等一下再讀一次，不再發請求。標題要靠人說過的話才算數時也是：
                // 印錯的標題常常正是另一期的標題，分不出是這一期印錯、還是仍畫著那一期
                let second = try patiently { try pause(); return try collect(expression) }
                return (second, right(second))
            }
            var (page, verdict) = try settled()
            if number == 1, !verdict.fresh {
                // 還是換頁之前的文章。可能是還沒畫出來，也可能是清單的兩項通往同一份目錄，從內容分不出來：重新載入一次，
                // 之後畫面上的就是這個網址自己的內容。不停下：停下的話，一個連錯的連結會讓被連到的那一期永遠讀不到
                loadAgain = true
                shownBefore = []
                (page, verdict) = try settled()   // 資料夾裡那一份留著：在載入之前中斷，下一次仍然要比
            }
            guard verdict.heading else { return nil }
            guard verdict.page else {
                throw Stop(code: ExitCode.look, message: number == 1 ? "the address of \(Self.shown(issue: issue)) shows page \(page.position(layout.issue)?.page ?? 0) of its contents"
                           : "the link to page \(number) of \(Self.shown(issue: issue)) leads to another page")
            }
            guard verdict.fresh else { throw Stop(code: ExitCode.look, message: "page \(number) of \(Self.shown(issue: issue)) shows no article that the pages before it did not show") }
            let here = page.articles(layout.issue)
            if usedAccepted {
                neededAPerson = true   // 只要有一頁是靠人的判斷才採用的，那個判斷就留在這一行
                if !here.isEmpty, let other = try holder(of: here, among: others) {
                    throw Stop(code: ExitCode.look, message: "every article on the page of \(Self.shown(issue: issue)) was read for \(Self.shown(issue: other)) (\(Self.shown(other.url))): look at the tab and at that entry. "
                               + "When the articles are those of this issue, the other line is wrong: read that one again with its --volume and --label. When the website gives both entries the same contents, mark this one no-articles and say so in the note")
                }
            }
            for article in here where known.insert(article.url).inserted { articles.append(article) }
            return page
        }
        func mismatch() -> JournalProgressLine { JournalProgressLine(issue: issue, retrieved: stamp(), status: .mismatch, heading: shown) }

        guard var page = try take(url, number: 1) else { return mismatch() }
        let position = page.position(layout.issue), total = position?.of ?? 1
        guard position != nil || page.more.isEmpty else {
            throw Stop(code: ExitCode.look, message: "the page of \(Self.shown(issue: issue)) links to further pages and does not say which page it is: look at issue.position of the layout")
        }
        guard total <= Self.maxContentPages else { throw Stop(code: ExitCode.look, message: "\(Self.shown(issue: issue)) says it has \(total) pages of contents") }
        var visited: Set<String> = [url]
        for number in stride(from: 2, through: total, by: 1) {
            let links = try page.more.map { (url: try sameSite($0.url, "page \(number) of \(Self.shown(issue: issue))"), text: $0.text) }.filter { !visited.contains($0.url) }
            guard let next = links.first(where: { $0.text == String(number) }) ?? links.first else {
                throw Stop(code: ExitCode.look, message: "no link to page \(number) of \(total) of \(Self.shown(issue: issue))" + (layout.issue.more == nil ? ": the layout has no issue.more, which finds the links to further pages" : ""))
            }
            visited.insert(next.url)
            guard let following = try take(next.url, number: number) else { return mismatch() }
            guard following.position(layout.issue)?.of == total else {
                throw Stop(code: ExitCode.look, message: "\(Self.shown(issue: issue)) said that it has \(total) pages of contents, and page \(number) says another number")
            }
            page = following
        }
        return JournalProgressLine(issue: issue, retrieved: stamp(), status: articles.isEmpty ? .empty : .read, heading: neededAPerson ? accepted : shown, contentPages: total,
                                   note: neededAPerson ? earlier?.note : nil, headingAccepted: neededAPerson ? true : nil, articles: articles)
    }

    /// 這幾篇全都已經在哪一期的那一行裡（`others` 之中）；沒有就 nil。
    private func holder(of articles: [JournalArticle], among others: [JournalIssue]) throws -> JournalIssue? {
        let lines = try folder.progress()
        return others.first { other in lines.contains { $0.issue.key == other.key && JournalCatalogCheck.within(articles, $0.articles) } }
    }

    // MARK: - 一頁

    /// 到這個網址，確定是這一頁，收集。分頁已經在這一頁、而且是一小時內載入的（上一次讀到一半斷掉，或人剛在那裡驗證完）就不再發請求；
    /// 更久的重新載入——停下幾天之後重取清單，要的是現在的清單。
    private func visit(_ url: String, _ expression: String) throws -> JournalContentsPage {
        visiting = url
        ours.insert(url)
        let here = try !loadAgain && tab().map(JournalText.withoutFragment) == url && loaded(url, timeout: 1_000, within: 3_600_000)
        if here { opened = nil } else {   // 開的那個分頁在等的時候出現了，而且已經用得到：下一次是換頁，不是再等它
            if try requests > 0 || sinceLastRequest() < Self.recentRequestSeconds { try pause() }
            try go(to: url, expression)
            loadAgain = false
            guard loaded(url, timeout: Self.loadTimeoutMilliseconds) else { throw try whyNotLoaded(url) }
        }
        return try collect(expression)
    }

    /// 上一次對網站發請求到現在幾秒；沒有紀錄、或時鐘往回調過，就當成很久。
    private func sinceLastRequest() throws -> Double {
        guard let last = folder.lastRequest() else { return .infinity }
        let gone = now().timeIntervalSince1970 - last
        return gone >= 0 ? gone : .infinity
    }

    /// 在自己的分頁換到 `url`；還沒有分頁就開一個（新版 safari-browser 開在背景）。換頁之前先看一眼分頁：停頓或等待的時候它可能到了別的主機、
    /// 或出現要人驗證的頁面，再發請求就是蓋掉它。記號與時間在送出之前寫下：在兩者之間被中斷，下一次執行仍認得那個分頁。
    /// `expression` 是要在新的一頁執行的那一個：看那一眼時也用它，一起記下換頁之前有哪些文章。
    private func go(to url: String, _ expression: String) throws {
        if opened == nil {
            if let current = try tab() {
                let seen = try look(from: current, expression)
                // 已經在這個網址的（重新載入，或上一次換頁其實到了）不算換頁之前：留著原來那一份
                if JournalText.withoutFragment(seen.url) != url {
                    shownBefore = Set(seen.page.entries.map(\.url))
                    try folder.write(pageBefore: shownBefore)
                }
            }
            let next = newMark(), address = url + "#" + next, before = sawTab ? 0 : try copies(of: url)
            marks.append(next)
            try folder.write(marks: marks)
            try folder.write(lastRequest: now().timeIntervalSince1970)
            requests += 1
            if sawTab {
                // 網址只差 fragment 時瀏覽器不會重新載入，所以另外叫它載入。這時新記號立刻生效，而伺服器回應之前畫面仍是舊的那一頁：
                // 先在舊的那一頁留一個字，`loadedCondition` 看到它就知道新的還沒到（換了一頁，`window` 就是新的）
                let literal = PyJSON.javaScriptLiteral(address)
                let r = browser.run(["js"] + lock + ["(u => { const same = location.href.split('#')[0] === u.split('#')[0]; window.akashicLeaving = true; location.href = u; if (same) location.reload(); return 'going'; })(\(literal))"])
                // 換頁會打斷回傳：結束碼不是 0 時只多等幾秒，看分頁是不是其實已經過去了
                if try arrived(next, checks: r.status == 0 ? Self.arrivalChecks : 5) { return }
                throw Computer(message: r.status == 0 ? "the tab did not reach the page" : "the tab could not be sent to the page: \(Self.firstLine(r.stderr))")
            }
            let r = browser.run(["open", "--new-tab", "--profile", profile, address])
            guard r.status == 0 else { throw Computer(message: "a tab could not be opened: \(Self.firstLine(r.stderr))") }
            opened = (next, before)
        }
        guard let waiting = opened else { return }
        if try arrived(waiting.mark, checks: Self.arrivalChecks) { opened = nil; return }
        // 多出一個停在同一個網址、沒有記號的分頁：網站把網址的 `#` 之後去掉了，這個命令認不出自己的分頁
        guard try copies(of: url) <= waiting.before else {
            throw Stop(code: ExitCode.look, message: "the website removes the end of the address, by which this command knows its own tab: this website cannot be read with it (\(Self.shown(url)))")
        }
        throw Computer(message: "the tab that was opened did not appear")
    }

    /// 停在這個網址的分頁有幾個。
    private func copies(of url: String) throws -> Int { try addresses().filter { JournalText.withoutFragment($0) == url }.count }

    /// 分頁帶著這個記號了沒有，每隔一秒看一次。
    private func arrived(_ mark: String, checks: Int) throws -> Bool {
        let start = now()
        for _ in 0..<checks where now().timeIntervalSince(start) < Self.arrivalSeconds {
            if try tab() != nil, marks.first == mark { return true }
            sleeper(1)
        }
        return false
    }

    /// 分頁自己說：在這一頁、帶著這一次的記號、載完、伺服器沒有回錯誤、內文不是空的。Safari 先回報新網址，內容可能還是上一頁的，所以問的是頁面自己的 `location`。
    /// `within`：另外要求這一頁是這麼多毫秒之內載入的。
    private func loaded(_ url: String, timeout: Int, within age: Int? = nil) -> Bool {
        guard let mark = marks.first else { return false }
        return browser.run(["wait"] + lock + ["--js", Self.loadedCondition(String(url.dropFirst(site.count)), mark: mark, within: age), "--timeout", String(timeout)]).status == 0
    }

    /// 內文比這麼多個字還短的頁面不算載完：驗證頁、封鎖頁、錯誤頁與還沒畫出來的頁面都這麼短
    static let shortText = 200

    static func loadedCondition(_ path: String, mark: String, within age: Int?) -> String {
        "!window.akashicLeaving && location.hash === '#\(mark)' && location.pathname + location.search === \(PyJSON.javaScriptLiteral(path))"
            + " && document.readyState === 'complete' && !!document.body && document.body.innerText.length > \(shortText)"
            + " && ((performance.getEntriesByType('navigation')[0] || {}).responseStatus || 200) < 400"
            + (age.map { " && Date.now() - performance.timeOrigin < \($0)" } ?? "")
    }

    /// 看分頁現在顯示什麼，不發請求：網站的訊號、別的主機都停。回頁首；讀不到是 nil，連同為什麼。
    private func head(from before: String, _ expression: String = JournalContentsPage.headExpression) throws -> (url: String, page: JournalContentsPage?, problem: String) {
        let r = browser.run(["js"] + lock + ["--large", expression])
        guard let after = try tab() else { throw Self.gone }
        let parsed = Result { try JournalContentsPage.parse(r.value) }, page = r.status == 0 ? try? parsed.get() : nil
        if let stop = suspicion(page, before: before, after: after) { throw stop }
        if let stop = hostProblem(before, after) { throw stop }
        if r.status == 0, case .failure(JournalContentsPage.ReadProblem.layout(let why)) = parsed { throw Self.refused(why) }
        return (after, page, r.status == 0 ? "" : Self.firstLine(r.stderr))
    }

    /// 同上，而且一定要讀得到：讀不到的分頁也換不了頁。
    private func look(from before: String, _ expression: String = JournalContentsPage.headExpression) throws -> (url: String, page: JournalContentsPage) {
        let seen = try head(from: before, expression)
        guard let page = seen.page else { throw Computer(message: "the tab could not be read: \(seen.problem)") }   // display-safe-exempt: problem 是 firstLine 的結果，已過 shown
        return (seen.url, page)
    }

    private static func refused(_ why: String) -> Stop { Stop(code: ExitCode.usage, message: "the browser refuses a selector of the layout: \(shown(why))") }

    /// 等不到頁面：看分頁現在顯示什麼，分出網站的訊號、別的主機、別的頁、載完而幾乎沒有文字的頁，其餘是這台電腦慢。
    private func whyNotLoaded(_ url: String) throws -> Error {
        guard let current = try tab() else { return Self.gone }
        let seen = try head(from: current)
        // 還畫著舊的那一頁：它的狀態碼與文字說的是上一次
        if seen.page?.leaving ?? false { return Computer(message: "the page did not finish loading") }
        // 伺服器自己回的錯誤不是這台電腦慢：再要一次只會多給它請求
        if let status = seen.page?.status, status >= 400 { return Stop(code: ExitCode.look, message: "the website answered with status \(status) for \(Self.shown(url))") }
        if JournalText.withoutFragment(seen.url) != url {
            return Stop(code: ExitCode.look, message: "the website sent the tab to another page: \(Self.plain(seen.url))")
        }
        func short(_ page: JournalContentsPage?) -> Bool { page.map { $0.ready && ($0.length ?? .max) <= Self.shortText } ?? false }
        if short(seen.page) {
            // 載完了而幾乎沒有文字，也沒有狀態碼可以看：等一下再看一次，仍是這樣就請人看。不再要一次
            try pause()
            if let page = try head(from: seen.url).page, short(page) {
                let text = page.text.filter { !$0.isNewline }.trimmingCharacters(in: .whitespaces)
                return Stop(code: ExitCode.look, message: "the page finished loading and has \(text.isEmpty ? "no text" : "only this text: \"\(Self.shown(text))\"") (\(Self.shown(url)))")
            }
        }
        return Computer(message: "the page did not finish loading")
    }

    /// 在目前這一頁執行收集的運算式，前後都從 Safari 那一側看主機，先看停止訊號才交回。
    private func collect(_ expression: String) throws -> JournalContentsPage {
        guard let before = try tab() else { throw Self.gone }
        let r = browser.run(["js"] + lock + ["--large", expression])
        guard let after = try tab() else { throw Self.gone }
        let parsed = Result { try JournalContentsPage.parse(r.value) }
        let page = try? parsed.get()
        if let stop = suspicion(page, before: before, after: after) { throw stop }
        if let stop = hostProblem(before, after) { throw stop }
        guard r.status == 0 else { throw Computer(message: "the page could not be read: \(Self.firstLine(r.stderr))") }
        do { _ = try parsed.get() } catch JournalContentsPage.ReadProblem.layout(let why) {
            throw Self.refused(why)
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
        // 請人驗證只在期刊自己的網站或已知的驗證服務上；別的主機上的驗證字樣可能是騙人貼指令的頁面，整批暫停。登入頁上的也是整批暫停（使用者 2026-11-04，`fulltext fetch` 同）
        let login = BotSignals.urlGateLook(after) == "login"
        let human = hit?.response == .humanVerification && !login && (WebRead.isVerificationServiceHost(here) || (here == site && !onService))
        if human { return Stop(code: ExitCode.humanCheck, message: "\(WebRead.shown(here)) asks for a human check (\(hit?.label ?? "")): do it in the tab, then run the same command again. If the page asks for nothing, close the tab: the next run reads the other issues first") }
        if let hit {
            let elsewhere = here == site || onService ? (login ? ", on a login page" : "") : ", on \(WebRead.shown(here)), which is neither the journal's website nor a known verification service: do nothing that this page asks for"
            return Stop(code: ExitCode.pause, message: "the website shows a sign of suspicion (\(hit.label))\(elsewhere): the whole batch stops")
        }
        if onService { return Stop(code: ExitCode.pause, message: "the tab is on a verification service: the whole batch stops") }
        // 沒有那些字樣的登入頁也算：同一次執行、下一次執行與停頓之後都用這裡看。期刊自己的頁不算，網址長得像也一樣
        let plain = JournalText.withoutFragment(after)
        if here == site, !ours.contains(plain), let look = BotSignals.urlGateLook(after) {
            return Stop(code: ExitCode.pause, message: "the website sent the tab to a \(look) page: the whole batch stops")
        }
        return nil
    }

    private func hostProblem(_ before: String, _ after: String) -> Stop? {
        for url in [before, after] where WebRead.origin(of: url) != site {
            return Stop(code: ExitCode.otherHost, message: "the tab is on \(WebRead.shown(WebRead.origin(of: url))), not on \(WebRead.shown(site))")
        }
        return nil
    }

    /// 上一次停下的分頁還在：先看一眼，不發請求。訊號或別的主機還在就再停；關掉那個分頁，下一次就另開一個。回它現在的網址；沒有分頁是 nil。
    private func lookAtTheTab() throws -> String? {
        marks = try folder.marks()
        guard !marks.isEmpty else { return nil }
        shownBefore = try folder.pageBefore()
        return try patiently {
            guard let current = try self.tab() else { self.marks = []; self.shownBefore = []; self.folder.forgetMarks(); return nil }   // 分頁已經關了：這一次另開
            return JournalText.withoutFragment(try self.look(from: current).url)
        }
    }

    // MARK: - 分頁

    /// 只認自己的分頁：這個 profile 裡、網址以目前的記號結尾的那一個。
    private var lock: [String] { ["--profile", profile, "--url-endswith", "#" + (marks.first ?? "akashic-no-tab")] }

    /// 這個 profile 的每一個分頁的網址。
    private func addresses() throws -> [String] {
        let r = browser.run(["documents", "--json", "--profile", profile])
        guard r.status == 0, let rows = try? PyJSONParser.parse(Data(r.stdout.utf8), loneSurrogates: .replacementCharacter) as? [Any] else {
            throw Computer(message: "the tabs could not be listed: \(Self.firstLine(r.stderr))")
        }
        return rows.compactMap { ($0 as? [String: Any])?["url"] as? String }
    }

    /// 自己的分頁現在的網址；還沒有就 nil。帶著新記號時，舊的就不再認。
    ///
    /// 只認記號。記號不見了就停，不從分頁的個數與位置猜它去了哪裡：人隨時會開、關、移動分頁，猜錯就會把人的分頁說成自己的，或在網站起疑時再發請求。
    /// 只有一件事另外看：這個 profile 有分頁停在已知的驗證服務上。自己的分頁認不出來的時候，那就是網站起疑。
    private func tab() throws -> String? {
        guard !marks.isEmpty else { return nil }
        let all = try addresses()
        for (i, mark) in marks.enumerated().reversed() {
            let hits = all.filter { $0.hasSuffix("#" + mark) }
            guard hits.count <= 1 else { throw Stop(code: ExitCode.look, message: "\(hits.count) tabs carry the mark of this run: close the copies") }
            guard let hit = hits.first else { continue }
            marks.removeFirst(i)
            sawTab = true
            return hit
        }
        let seen = sawTab
        sawTab = false
        if let service = all.first(where: { BotSignals.isKnownVerificationService(url: $0) }) {
            throw Stop(code: ExitCode.pause, message: "a tab is on the verification service \(WebRead.shown(WebRead.origin(of: service))), and no tab carries the mark of this run: the whole batch stops. Look at that tab; the next run goes on after it is closed")
        }
        guard seen else { return nil }
        throw Self.gone
    }

    private static let gone = Stop(code: ExitCode.look, message: "no tab carries the mark of this run any more: it was closed, or the website sent it to another page or took the end off its address. "
                                   + "Look at the tabs and close the one that the website sent away, then run the same command again: it goes on in a new tab")

    /// 做完了才關自己的分頁；停下的時候留著給人看。
    private func closeTheTab() {
        guard sawTab else { return }
        if browser.run(["close"] + lock).status == 0 { folder.forgetMarks(); sawTab = false; marks = []; shownBefore = [] } else { err("the tab could not be closed; it is still open") }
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
            throw Stop(code: ExitCode.computer, message: "\(c.message), \(Self.retryWaits.count + 1) times in a row: look at the tab, and close it when it shows a PDF or an error page; then run the same command again, when this computer is less busy")   // display-safe-exempt: c.message 是本檔組成的句子，外來的字已過 shown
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
        guard WebRead.judgeURL(url).code == 0 else { throw Stop(code: ExitCode.usage, message: "the address of \(what) has a shape that is not opened: \(Self.plain(url))") }
        return url
    }

    /// 頁面上的連結：去掉 fragment，形狀合格，而且與「所有卷期」頁同一個主機（`web-access.md`〈開哪個網址〉第 3 種）。
    private func sameSite(_ url: String, _ what: String) throws -> String {
        let plain = JournalText.address(JournalText.withoutFragment(url))
        guard WebRead.judgeURL(plain).code == 0, WebRead.origin(of: plain) == site else {
            throw Stop(code: ExitCode.look, message: "the link to \(Self.shown(what)) is on another host or has a shape that is not opened: \(Self.plain(plain))")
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
    /// 網站把分頁帶去的、或頁面上連到別處的網址：不印帳密與查詢字串，那裡可能有登入的資料。
    private static func plain(_ url: String) -> String { shown(FulltextFetch.plainURL(url)) + (JournalText.withoutFragment(url).contains("?") ? " (and a query, which is not printed)" : "") }
    /// `safari-browser` 的錯誤只印它自己的那一行（與 `fulltext fetch` 同一條規則）：其餘的行可能有別的分頁、頁面對話框的字或網址的查詢字串。
    private static func firstLine(_ s: String) -> String { shown(FulltextFetch.safariFailure(s, command: "").line) }
}
