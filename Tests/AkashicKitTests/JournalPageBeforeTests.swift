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
        safari.stillDraws[two[1].url] = 2
        XCTAssertEqual(run(safari), Code.look)
        XCTAssertTrue(said.joined().contains("only articles that the tab showed before"), said.joined(separator: "\n"))
        XCTAssertEqual(try state(two[1]), .mismatch)
        XCTAssertEqual(run(safari), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try two.map(dois), [["10.9999/one.1", "10.9999/one.2"], ["10.9999/two.1", "10.9999/two.2"]])
    }

    // spectra-scenario: journal-catalog / The website printed a wrong heading / Two entries lead to the same contents
    func testTwoEntriesLeadToTheSameContents() throws {
        let two = supplements(["same", "same-again"]), heading = "Volume 33 - Supplement"
        try keep(two, done: two.map { JournalProgressLine(issue: $0, retrieved: "t", status: .mismatch, heading: heading, note: "looked", headingAccepted: true) })
        let safari = FakeSafari(Dictionary(uniqueKeysWithValues: two.map { ($0.url, .init(bodies: [body(heading, of: "same")])) }))
        XCTAssertEqual(run(safari), Code.look)
        XCTAssertEqual(run(safari), Code.look)   // 這一次分頁已經在那一頁上，沒有換頁之前可以比：比另一期的那一行
        XCTAssertTrue(said.last { $0.hasPrefix("✗") }?.contains("was read for 1968 v33 Supplement") ?? false, said.joined(separator: "\n"))
        XCTAssertFalse(try JournalCatalogCheck(folders: [folder]).complete)
        _ = try folder.mark(.noArticles, year: nil, volume: "33", label: "Supplement", url: two[1].url, note: "the same contents as the other entry", at: "t")
        XCTAssertEqual(run(safari), Code.done)
        let check = try JournalCatalogCheck(folders: [folder])
        XCTAssertTrue(check.complete)
        XCTAssertEqual(check.articles, 2)
        XCTAssertEqual(check.noArticles.count, 1)
    }

    /// 認可過標題、這一次一篇都沒有的那一頁：說的是沒有文章，不是「文章都在另一期」。
    func testAnAcceptedPageWithoutArticles() throws {
        let two = supplements(["one", "two"]), heading = "Volume 33 - Supplement"
        try keep(two, done: [JournalProgressLine(issue: two[0], retrieved: "t", status: .read, heading: heading, articles: [article("x")]),
                             JournalProgressLine(issue: two[1], retrieved: "t", status: .mismatch, heading: heading, note: "looked", headingAccepted: true)])
        XCTAssertEqual(run(FakeSafari([two[1].url: .init(bodies: [body(heading, articles: nil)])])), Code.look)
        XCTAssertTrue(said.joined().contains("shows no article; the heading that a person accepted stays"), said.joined(separator: "\n"))
    }

    /// 換頁之前那一頁的文章，新的一頁有一篇不在裡面就是新的；新的一頁一篇都沒有時照舊記 `empty`。
    func testWhatIsNotThePageBefore() throws {
        try keep(Array(four.prefix(3)))
        var second = page(four[1]).bodies[0]
        second["entries"] = (page(four[0]).bodies[0]["entries"] as! [[String: Any]]) + (second["entries"] as! [[String: Any]])
        let third = body("Volume 90 - Issue 3 - June 2025", articles: nil)
        XCTAssertEqual(run(FakeSafari([four[0].url: page(four[0]), four[1].url: .init(bodies: [second]), four[2].url: .init(bodies: [third])])), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.progress().map(\.status), [.read, .read, .empty])
        XCTAssertEqual(try folder.progress().map(\.count), [2, 4, 0])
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

    /// 網站隨意印錯標題、換頁之後前兩次讀到的可能仍是分頁上原本那一頁：算讀完的每一期，文章都是它自己的，最後每一期都讀得完。
    /// 人只做兩件事：分頁上的標題就是程式問的那一個時回答「是這一期」，其餘時候重跑。
    func testThePageBeforeIsNeverTaken() throws {
        var asked = 0, misprinted = 0
        for seed in 1...150 as ClosedRange<UInt64> {
            var random = SeededNumbers(seed)
            let labels = ["Issue 1", "Issue 2", "Issue 3 (Part 1)", "Issue 3 (Part 2)", "Supplement", "Supplement", "Issue 4"].shuffled(using: &random).prefix(Int.random(in: 2...6, using: &random))
            let issues = labels.enumerated().map { JournalIssue(year: "1968", volume: "33", label: $1, url: url("u\($0)")) }
            func right(_ i: JournalIssue) -> String { "Volume 33 - \(JournalText.splitName(i.label).plain)" }
            let prints = Dictionary(uniqueKeysWithValues: issues.map { ($0.url, Int.random(in: 0...2, using: &random) == 0 ? right(issues.randomElement(using: &random)!) : right($0)) })
            misprinted += issues.filter { prints[$0.url] != right($0) }.count
            try keep(issues)
            startOver()
            let safari = FakeSafari(Dictionary(uniqueKeysWithValues: issues.map { ($0.url, .init(bodies: [body(prints[$0.url]!, of: String($0.url.suffix(2)))])) }))
            func runAgain() -> Int32 {
                for i in issues { safari.stillDraws[i.url] = Int.random(in: 0...2, using: &random) }
                return run(safari)
            }
            let why = "seed \(seed): \(issues.map { "\($0.url.suffix(2)) \($0.label) prints \(prints[$0.url]!)" })"
            var left = 20 * issues.count
            while left > 0, runAgain() != Code.done {
                left -= 1
                for line in try folder.progress() where line.status == .mismatch && line.headingAccepted != true && line.heading == prints[line.url] { asked += 1; try accept(line.issue) }
            }
            let wrong = try folder.progress().filter { line in line.status.done && line.articles.compactMap(\.doi) != (1...2).map { "10.9999/\(line.url.suffix(2)).\($0)" } }
            guard wrong.isEmpty else { return XCTFail("\(wrong.map { "\($0.url.suffix(2)) has \($0.articles.map(\.url))" }) \(why)") }
            guard try JournalCatalogCheck(folders: [folder]).complete else { return XCTFail("never done: " + why + "\n" + said.suffix(6).joined(separator: "\n")) }
        }
        XCTAssertGreaterThan(asked, 100)
        XCTAssertGreaterThan(misprinted, 100)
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
