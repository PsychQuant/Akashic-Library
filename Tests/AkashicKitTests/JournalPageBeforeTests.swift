import XCTest
@testable import AkashicSkillTools

/// 換頁之後，畫面可能還是換頁之前分頁上的那一頁（#998）；頁面說有好幾頁、版面卻沒有其他頁的連結（#999）。
final class JournalPageBeforeTests: JournalReaderTestCase {
    private func run(_ safari: FakeSafari) -> Int32 { reader(safari).read(max: nil, layoutText: nil) }

    private func dois(_ issue: JournalIssue) throws -> [String] { try folder.progress().first { $0.issue.key == issue.key }?.articles.compactMap(\.doi) ?? [] }

    private func accept(_ issue: JournalIssue) throws { _ = try folder.mark(.wrongHeading, year: issue.year, volume: issue.volume, label: issue.label, url: issue.url, note: "looked", at: "t") }

    private func supplements(_ names: [String]) -> [JournalIssue] { names.map { JournalIssue(year: "1968", volume: "33", label: "Supplement", url: url($0)) } }

    // spectra-scenario: journal-catalog / The tab still shows the previous issue / The heading of the page before was printed wrong
    func testTheHeadingOfThePageBeforeWasPrintedWrong() throws {
        let fourth = four[3], third = four[2], printed = "Volume 90 - Issue 3 - June 2025"
        for accepted in [false, true] {
            try keep([fourth, third])
            startOver()
            // 第 4 期的頁面忘了改標題，印成第 3 期
            let safari = FakeSafari([fourth.url: .init(bodies: [body(printed, of: "fourth")]), third.url: .init(bodies: [body(printed, of: "third")])])
            safari.stillDraws[third.url] = 1
            XCTAssertEqual(run(safari), Code.look)
            XCTAssertEqual(try state(fourth), .mismatch)
            if accepted { try accept(fourth) }
            XCTAssertEqual(run(safari), accepted ? Code.done : Code.look, said.joined(separator: "\n"))
            XCTAssertEqual(try dois(third), ["10.9999/third.1", "10.9999/third.2"])
            XCTAssertEqual(try dois(fourth), accepted ? ["10.9999/fourth.1", "10.9999/fourth.2"] : [])
            XCTAssertEqual(safari.requests.filter { $0 == third.url }.count, 1)   // 再讀一次不再發請求
        }
    }

    // spectra-scenario: journal-catalog / The tab still shows the previous issue / An entry that the website does not show any more is in the tab
    func testAnEntryThatIsNotShownAnyMoreIsInTheTab() throws {
        func part(_ label: String, _ name: String) -> JournalIssue { JournalIssue(year: "1968", volume: "33", label: label, url: url(name)) }
        var old = part("Issue 4 (Part 1)", "old")
        old.notShown = true
        let new = part("Issue 4 (Part One)", "new"), heading = "Volume 33 - Issue 4"
        try keep([new, old], done: [JournalProgressLine(issue: old, retrieved: "t", status: .read, articles: (1...3).map { article("old-\($0)") })])
        let safari = FakeSafari([old.url: .init(bodies: [body(heading, of: "old")]), new.url: .init(bodies: [body(heading, of: "new")])])
        safari.stillDraws[new.url] = 1
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil, only: (year: nil, volume: "33", label: old.label)), Code.look)   // 比原來少一篇
        XCTAssertEqual(run(safari), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try dois(new), ["10.9999/new.1", "10.9999/new.2"])
    }

    // spectra-scenario: journal-catalog / The tab still shows the previous issue / The page before is there at both readings
    func testThePageBeforeIsThereAtBothReadings() throws {
        let two = supplements(["one", "two"]), heading = "Volume 33 - Supplement"
        try keep(two, done: two.map { JournalProgressLine(issue: $0, retrieved: "t", status: .mismatch, heading: heading, note: "looked", headingAccepted: true) })
        let safari = FakeSafari([two[0].url: .init(bodies: [body(heading, of: "one")]), two[1].url: .init(bodies: [body(heading, of: "two")])])
        safari.stillDraws[two[1].url] = 9
        XCTAssertEqual(run(safari), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try two.map(dois), [["10.9999/one.1", "10.9999/one.2"], ["10.9999/two.1", "10.9999/two.2"]])
        XCTAssertEqual(safari.requests, [two[0].url, two[1].url, two[1].url])   // 重新載入一次，之後不再問
    }

    // spectra-scenario: journal-catalog / The tab still shows the previous issue / The tab goes back before the page is loaded again
    /// 重新載入之前的停頓，分頁被換回上一期：那一次請求是換頁，不是重新載入，換頁之前的文章仍然要比。每一次都被換走就停下，不記錄。
    func testTheTabGoesBackBeforeThePageIsLoadedAgain() throws {
        let two = supplements(["one", "two"]), heading = "Volume 33 - Supplement"
        for (moved, code) in [([4], Code.done), ([4, 6], Code.look)] {   // 第 4 與第 6 次停頓是兩次重新載入之前的
            try keep(two, done: two.map { JournalProgressLine(issue: $0, retrieved: "t", status: .mismatch, heading: heading, note: "looked", headingAccepted: true) })
            startOver()
            let safari = FakeSafari([two[0].url: .init(bodies: [body(heading, of: "one")]), two[1].url: .init(bodies: [body(heading, of: "two")])])
            safari.stillDraws[two[1].url] = 9
            safari.duringPause = { if moved.contains($0.pauses) { $0.ownTabGoes(to: two[0].url) } }
            XCTAssertEqual(run(safari), code, said.joined(separator: "\n"))
            XCTAssertEqual(safari.requests, [two[0].url] + Array(repeating: two[1].url, count: 3))
            XCTAssertEqual(try state(two[1]), code == Code.done ? .read : .mismatch)
            XCTAssertEqual(said.joined().contains("leave the tab alone"), code == Code.look, said.joined(separator: "\n"))
            safari.duringPause = nil
            XCTAssertEqual(run(safari), Code.done, said.joined(separator: "\n"))
            XCTAssertEqual(try two.map(dois), [["10.9999/one.1", "10.9999/one.2"], ["10.9999/two.1", "10.9999/two.2"]])
        }
    }

    // spectra-scenario: journal-catalog / The tab still shows the previous issue / The tab goes to another issue between the two readings
    func testTheTabGoesToAnotherIssueBetweenTheTwoReadings() throws {
        let three = supplements(["one", "two", "three"]), heading = "Volume 33 - Supplement"
        try keep(three, done: three.map { JournalProgressLine(issue: $0, retrieved: "t", status: .mismatch, heading: heading, note: "looked", headingAccepted: true) })
        let safari = FakeSafari(Dictionary(uniqueKeysWithValues: zip(three, ["one", "two", "three"]).map { ($0.url, .init(bodies: [body(heading, of: $1)])) }))
        // 第二期第一次讀對了；第二次讀取之前的停頓，分頁到了第三期。不是上一期，所以換頁之前的文章擋不住
        safari.duringPause = { if $0.pauses == 3 { $0.ownTabGoes(to: three[2].url) } }
        XCTAssertEqual(run(safari), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try three.map(dois), ["one", "two", "three"].map { ["10.9999/\($0).1", "10.9999/\($0).2"] })
        XCTAssertEqual(safari.requests, [three[0].url, three[1].url, three[1].url, three[2].url])
    }

    /// 只重新載入那一次：之後同一個網址的另一項，分頁已經在那一頁上，不再發請求。
    func testThePageIsLoadedAgainOnlyOnce() throws {
        let heading = "Volume 33 - Supplement", three = supplements(["one", "two"]) + [JournalIssue(year: "1969", volume: "33", label: "Supplement", url: url("two"))]
        try keep(three, done: three.map { JournalProgressLine(issue: $0, retrieved: "t", status: .mismatch, heading: heading, note: "looked", headingAccepted: true) })
        let safari = FakeSafari([three[0].url: .init(bodies: [body(heading, of: "one")]), three[1].url: .init(bodies: [body(heading, of: "two")])])
        safari.stillDraws[three[1].url] = 9
        XCTAssertEqual(run(safari), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(safari.requests, [three[0].url, three[1].url, three[1].url])
    }

    // spectra-scenario: journal-catalog / The tab still shows the previous issue / A link that leads to another issue
    func testALinkThatLeadsToAnotherIssue() throws {
        for order in [[1, 0], [0, 1], [1, 0, 2, 3], [3, 2, 1, 0]] {
            let list = order.map { four[$0] }
            try keep(list)
            startOver()
            let safari = site(four)
            safari.pages[four[1].url] = page(four[0])   // 90(2) 的連結通往 90(1)
            for _ in 1...3 { XCTAssertEqual(run(safari), Code.look) }
            for i in list where i != four[1] { XCTAssertEqual(try state(i), .read, "\(order)") }
            XCTAssertEqual(try state(four[1]), .mismatch)
            XCTAssertEqual(try dois(four[0]), ["10.9999/90-1.1", "10.9999/90-1.2"])
        }
    }

    // spectra-scenario: journal-catalog / The tab still shows the previous issue / The run stops between the two readings
    func testTheRunStopsBetweenTheTwoReadings() throws {
        let fourth = four[3], third = four[2], printed = "Volume 90 - Issue 3 - June 2025"
        for last in [1, 2] {   // 換頁之前的停頓做完，兩次讀取之間的做不了；或那一次也做完，重新載入之前的做不了
            try keep([fourth, third])
            startOver()
            let safari = FakeSafari([fourth.url: .init(bodies: [body(printed, of: "fourth")]), third.url: .init(bodies: [body(printed, of: "third")])])
            safari.stillDraws[third.url] = 9
            XCTAssertEqual(run(safari), Code.look)
            var pauses = 0
            safari.duringPause = { pauses += 1; if pauses == last { $0.pauseFails = true } }
            XCTAssertEqual(run(safari), Code.computer)
            XCTAssertNil(try state(third))
            safari.pauseFails = false
            XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil, only: (year: nil, volume: "90", label: third.label)), Code.done, said.joined(separator: "\n"))
            XCTAssertEqual(try dois(third), ["10.9999/third.1", "10.9999/third.2"])
            XCTAssertFalse(FileManager.default.fileExists(atPath: folder.beforeFile))   // 分頁關掉就忘掉
        }
    }

    // spectra-scenario: journal-catalog / The website printed a wrong heading / Two entries lead to the same contents
    func testTwoEntriesLeadToTheSameContents() throws {
        let two = supplements(["same", "same-again"]), heading = "Volume 33 - Supplement"
        try keep(two, done: two.map { JournalProgressLine(issue: $0, retrieved: "t", status: .mismatch, heading: heading, note: "looked", headingAccepted: true) })
        let safari = FakeSafari(Dictionary(uniqueKeysWithValues: two.map { ($0.url, .init(bodies: [body(heading, of: "same")])) }))
        XCTAssertEqual(run(safari), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try two.map(state), [.read, .read])
        XCTAssertEqual(safari.requests, [two[0].url, two[1].url, two[1].url])
        XCTAssertEqual(said.filter { $0.contains("loading it again") && $0.contains("issue.article") }.count, 1)
        let check = try JournalCatalogCheck(folders: [folder])
        XCTAssertEqual(check.contradictions.map(\.doi), ["10.9999/same.1", "10.9999/same.2"])
    }

    // spectra-scenario: journal-catalog / The tab still shows the previous issue / A human check on the page that is loaded again
    func testAHumanCheckOnThePageThatIsLoadedAgain() throws {
        let heading = "Volume 33 - Supplement", two = supplements(["same", "same-again"])
        try keep(two, done: two.map { JournalProgressLine(issue: $0, retrieved: "t", status: .mismatch, heading: heading, note: "looked", headingAccepted: true) })
        let own = body(heading, of: "same")
        var asks = own
        asks["text"] = "Verify you are human. " + Self.long
        let safari = FakeSafari([two[0].url: .init(bodies: [own]), two[1].url: .init(bodies: [own, own, own, asks, own])])   // 第三次是重新載入之前看的那一眼
        XCTAssertEqual(run(safari), Code.humanCheck, said.joined(separator: "\n"))
        XCTAssertEqual(safari.requests, [two[0].url, two[1].url, two[1].url])
        XCTAssertEqual(run(safari), Code.done, said.joined(separator: "\n"))   // 人驗證完：直接讀分頁上的，不再載入
        XCTAssertEqual(safari.requests.count, 3)
        XCTAssertEqual(try two.map(state), [.read, .read])
    }

    /// 只畫到一半：標題已經是新的，文章還有換頁之前的。一篇都沒有的頁照舊記 `empty`，不重新載入。
    func testAPageThatIsDrawnInPart() throws {
        try keep(Array(four.prefix(3)))
        let safari = site(four), whole = page(four[1]).bodies[0]
        var part = whole
        part["entries"] = (page(four[0]).bodies[0]["entries"] as! [[String: Any]]) + [(whole["entries"] as! [[String: Any]])[0]]
        safari.pages[four[1].url]?.bodies = [part, whole]
        safari.pages[four[2].url]?.bodies = [body("Volume 90 - Issue 3 - June 2025", articles: nil)]
        XCTAssertEqual(run(safari), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.progress().map(\.status), [.read, .read, .empty])
        XCTAssertEqual(try dois(four[1]), ["10.9999/90-2.1", "10.9999/90-2.2"])
        XCTAssertEqual(safari.requests, four.prefix(3).map(\.url))
    }

    /// 重新載入同一頁、或第一次換頁其實到了：分頁上的是這一頁自己，不算換頁之前。
    func testTheSamePageLoadedAgainIsNotThePageBefore() throws {
        try keep([four[0]])
        let safari = site(four)
        safari.pages[four[0].url]?.bodies = [body("Volume 90 - Issue 3 - June 2025", of: "90-1")]
        XCTAssertEqual(run(safari), Code.look)
        safari.pages[four[0].url] = page(four[0])
        safari.pages[four[0].url]?.age = 7200
        XCTAssertEqual(run(safari), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(safari.requests, [four[0].url, four[0].url])
        XCTAssertEqual(try dois(four[0]), ["10.9999/90-1.1", "10.9999/90-1.2"])
    }

    /// 選擇器瀏覽器不認得時，換頁之前就停下：不重試，也不再發請求。
    func testARefusedSelectorStopsBeforeTheNextRequest() throws {
        try keep(Array(four.prefix(2)))
        let safari = site(four)
        safari.pages[four[0].url]?.bodies = [page(four[0]).bodies[0], ["error": "'a[' is not a valid selector"]]
        XCTAssertEqual(run(safari), Code.usage, said.joined(separator: "\n"))
        XCTAssertEqual(safari.requests, [four[0].url])
        XCTAssertEqual(sleeps, [])
    }

    /// 網站隨意印錯標題、有的連結通往別期、有的期別有兩頁；換頁之後前幾次讀到的可能仍是分頁上原本那一頁，執行可能在任何一次停頓中斷，
    /// 分頁也可能在任何一次停頓被換到別期。
    /// 算讀完的每一期，文章都是它自己的；連結沒有錯的每一期，最後都讀得完。人只在頁面上印的就是程式問的那個標題時回答「是這一期」，其餘時候重跑。
    func testThePageBeforeIsNeverTaken() throws {
        var asked = 0, misprinted = 0, astray = 0, interrupted = 0, moved = 0
        for seed in 1...60 as ClosedRange<UInt64> {
            var random = SeededNumbers(seed)
            let labels = ["Issue 1", "Issue 2", "Issue 3 (Part 1)", "Issue 3 (Part 2)", "Supplement", "Supplement", "Issue 4"].shuffled(using: &random).prefix(Int.random(in: 2...6, using: &random))
            let issues = labels.enumerated().map { JournalIssue(year: "1968", volume: "33", label: $1, url: url("u\($0)")) }
            func name(_ i: JournalIssue) -> String { String(i.url.suffix(2)) }
            func right(_ i: JournalIssue) -> String { "Volume 33 - \(JournalText.splitName(i.label).plain)" }
            var prints: [String: String] = [:], pages: [String: FakeSafari.Page] = [:], own: [String: [String]] = [:]
            for i in issues {
                prints[i.key] = Int.random(in: 0...2, using: &random) == 0 ? right(issues.randomElement(using: &random)!) : right(i)
                misprinted += prints[i.key] == right(i) ? 0 : 1
                let two = Int.random(in: 0...3, using: &random) == 0
                own[i.key] = (1...(two ? 4 : 2)).map { "10.9999/\(name(i)).\($0)" }
                pages[i.url] = .init(bodies: [body(prints[i.key]!, of: name(i), page: two ? (1, 2) : nil)])
                if two { pages[i.url + "?pageNum=2"] = .init(bodies: [body(prints[i.key]!, articles: 3...4, of: name(i), page: (2, 2))]) }
            }
            var wrongLink: JournalIssue?
            if Int.random(in: 0...1, using: &random) == 0, let i = issues.randomElement(using: &random), let j = issues.first(where: { prints[$0.key] == right($0) && right($0) != right(i) }) {
                wrongLink = i
                astray += 1
                pages[i.url] = pages[j.url]
            }
            try keep(issues)
            startOver()
            let safari = FakeSafari(pages)
            func runAgain() -> Int32 {
                for u in pages.keys.sorted() { safari.stillDraws[u] = Int.random(in: 0...4, using: &random) }
                var left = Int.random(in: 1...12, using: &random)
                safari.pauseFails = false
                let goes = Int.random(in: 0...2, using: &random) == 0 ? (at: left - Int.random(in: 1...12, using: &random), to: issues.randomElement(using: &random)!.url) : nil
                safari.duringPause = {
                    left -= 1
                    if let goes, left == goes.at { $0.ownTabGoes(to: goes.to); moved += 1 }
                    if left == 0 { $0.pauseFails = true; interrupted += 1 }
                }
                return run(safari)
            }
            func finished() throws -> Bool { try issues.allSatisfy { i in try i == wrongLink || state(i) == .read } }
            let why = "seed \(seed): \(issues.map { "\(name($0)) \($0.label) prints \(prints[$0.key]!)" }) wrong link \(wrongLink.map(name) ?? "none")"
            var left = 40 * issues.count
            while left > 0, try !finished() {
                left -= 1
                _ = runAgain()
                for line in try folder.progress() where line.status == .mismatch && line.headingAccepted != true && line.heading == prints[line.issue.key] && line.issue != wrongLink {
                    asked += 1
                    try accept(line.issue)
                }
                let wrong = try folder.progress().filter { $0.status.done && $0.articles.compactMap(\.doi) != own[$0.issue.key] }
                guard wrong.isEmpty else { return XCTFail("\(wrong.map { "\(name($0.issue)) has \($0.articles.map(\.url))" }) \(why)") }
            }
            guard try finished() else { return XCTFail("never done: " + why + "\n" + said.suffix(6).joined(separator: "\n")) }
        }
        for (what, count) in [("asked", asked), ("misprinted", misprinted), ("wrong links", astray), ("interrupted", interrupted), ("moved", moved)] { XCTAssertGreaterThan(count, 12, what) }
    }

    // MARK: 其他頁的連結（#999）

    private func without(_ line: String) -> Data { Data(JournalLayout.cambridgeCore.replacingOccurrences(of: line, with: "").utf8) }

    // spectra-scenario: journal-catalog / The layout does not find the further pages / A page that says it is one of two
    func testAPageThatSaysItIsOneOfTwo() throws {
        let layout = without("\"more\": \".pagination a\",")
        XCTAssertNil(try JournalLayout.parse(layout).issue.more)
        for (pages, code) in [(2, Code.look), (1, Code.done)] {
            try keep([four[0]])
            startOver()
            var first = body("Volume 90 - Issue 1 - March 2025", articles: 1...20, page: (1, pages))
            first["more"] = nil
            XCTAssertEqual(reader(FakeSafari([four[0].url: .init(bodies: [first])])).read(max: nil, layoutText: layout), code, said.joined(separator: "\n"))
            XCTAssertEqual(try state(four[0]), pages == 1 ? .read : nil)
            XCTAssertEqual(said.joined().contains("issue.more"), pages == 2, said.joined(separator: "\n"))
        }
    }

    // spectra-scenario: journal-catalog / The layout does not find the further pages / A position that cannot give the number of pages
    func testAPositionThatCannotGiveTheNumberOfPages() throws {
        for position in [#"{"selector": ".page"}"#, #"{"selector": ".page", "pattern": "Page ([0-9]+)"}"#, #"{"pattern": "Page ([0-9]+) of ([0-9]+)"}"#] {
            let text = String(decoding: without("\"more\": \".pagination a\","), as: UTF8.self)
                .replacingOccurrences(of: #"{"selector": ".pagination-centered p", "pattern": "Page ([0-9]+) of ([0-9]+)"}"#, with: position)
            XCTAssertTrue(text.contains(position))
            XCTAssertThrowsError(try JournalLayout.parse(Data(text.utf8)), position) { XCTAssertTrue("\($0)".contains("issue.position"), "\($0)") }
        }
    }
}
