import XCTest
@testable import AkashicSkillTools

/// 固定種子的亂數（SplitMix64）：失敗時印出種子與那一筆輸入，重跑得到同一筆。
struct SeededNumbers: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// 重取期別清單時，讀過的那一行屬於哪一期（#958 第 2 輪驗證）：都從 `list` 與 `read` 進去。
final class JournalCatalogListTests: JournalReaderTestCase {
    private func take(_ issues: [JournalIssue]) -> Int32 { list(FakeSafari([Self.index: .init(bodies: [indexBody(issues)])])) }
    private func read(_ issue: JournalIssue, _ name: String = "x") -> JournalProgressLine { JournalProgressLine(issue: issue, retrieved: "t", status: .read, articles: [article(name)]) }
    private func supplement(_ name: String) -> JournalIssue { JournalIssue(year: "1968", volume: "33", label: "Supplement", url: url(name)) }
    private func unfinished() throws -> [String] { try JournalCatalogCheck(folders: [folder]).unfinished.map(\.url) }

    // MARK: 誰是誰

    // spectra-scenario: journal-catalog / An address or a name is used again / The address of one part is given to another
    func testTheAddressOfOnePartIsGivenToAnother() throws {
        for (a, b) in [("Part One", "Part Two"), ("Part 1: Theory", "Part 2: Applications"), ("Supp. 1", "Supp. 2"), ("Part 1 of 2", "Part 2 of 2"), ("Part 1", "Part 2")] {
            let first = JournalIssue(year: "2025", volume: "90", label: "Issue 3 (\(a)) June 2025", url: url("current")), second = JournalIssue(year: "2025", volume: "90", label: "Issue 3 (\(b)) August 2025", url: url("current"))
            var moved = first
            moved.url = url("90-3a")
            for found in [[second, moved], [second]] {
                try keep([first], done: [read(first, "of one")])
                XCTAssertEqual(take(found), Code.done)
                XCTAssertEqual(try unfinished(), [second.url], "\(a)：\(found.count)")
                XCTAssertEqual(try folder.list()?.issues.map(\.label), [second.label, first.label], a)
            }
            // 網址不同，新的那一頁只列出另一個 Part
            var apart = second
            apart.url = url("90-3b")
            try keep([first], done: [read(first, "of one")])
            XCTAssertEqual(take([apart]), Code.done)
            XCTAssertEqual(try unfinished(), [apart.url], a)
        }
    }

    /// 進度檔裡已經有新網址的那一行（清單上沒有）：兩行各留各的，寫出來的檔讀得回來。
    func testALineForTheNewAddressIsAlreadyThere() throws {
        var old = four[0]
        old.url = url("old")
        try keep([old], done: [read(old, "a"), read(four[0], "b")])
        XCTAssertEqual(take([four[0]]), Code.done)
        XCTAssertEqual(try folder.progress().map { $0.articles[0].title }, ["a", "b"])
        XCTAssertEqual(try unfinished(), [])
    }

    // spectra-scenario: journal-catalog / An address or a name is used again / The address of one issue is given to the next
    func testTheAddressOfOneIssueIsGivenToTheNext() throws {
        var third = four[2], fourth = four[3]
        third.url = url("current")
        fourth.url = url("current")
        try keep([third], done: [read(third)])
        XCTAssertEqual(take([fourth, four[2]]), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.list()?.issues, [fourth, four[2]])
        XCTAssertEqual(try folder.progress().map(\.issue), [four[2]], "讀過的那一行跟著第 3 期搬到新網址")
        XCTAssertEqual(try unfinished(), [fourth.url])
        XCTAssertTrue(said.contains("2 issues on the list, 1 new"), said.joined(separator: "\n"))
        // 清單上沒有第 3 期了：它留著，第 4 期仍是沒讀過
        try keep([third], done: [read(third)])
        XCTAssertEqual(take([fourth]), Code.done)
        XCTAssertEqual(try folder.list()?.issues.map(\.label), [fourth.label, third.label])
        XCTAssertEqual(try JournalCatalogCheck(folders: [folder]).unfinished.map(\.issue), ["2025 v90 Issue 4 September 2025"])
    }

    // spectra-scenario: journal-catalog / An address or a name is used again / Two entries with the same name
    func testTwoEntriesWithTheSameName() throws {
        let a = supplement("s1"), b = supplement("s2"), c = supplement("s3")
        // 這次只列出第一項：第二項留著
        try keep([a, b], done: [read(a)])
        XCTAssertEqual(take([a]), Code.done)
        XCTAssertEqual(try folder.list()?.issues.map(\.url), [a.url, b.url])
        XCTAssertTrue(said.contains("  1968 v33 Supplement"), said.joined(separator: "\n"))
        XCTAssertEqual(try unfinished(), [b.url])
        // 讀過的是第二項：不會算到第一項
        try keep([a, b], done: [read(b)])
        XCTAssertEqual(take([a]), Code.done)
        XCTAssertEqual(try unfinished(), [a.url])
        // 兩項都讀過，這次是一個新網址：不知道是哪一項搬的，兩行都留著，新的那一項要讀
        try keep([a, b], done: [read(a), read(b)])
        XCTAssertEqual(take([c]), Code.done)
        XCTAssertEqual(try folder.progress().map(\.url), [a.url, b.url])
        XCTAssertEqual(try unfinished(), [c.url])
        XCTAssertEqual(take([c]), Code.done, "寫出來的檔讀得回來")
    }

    /// 有期號的也一樣：舊的或新的清單裡這一期不只一項時，換了網址的是哪一項分不出來。
    func testTwoEntriesWithTheSameNumber() throws {
        let entries = ["d1", "d2", "d3"].map { JournalIssue(year: "1968", volume: "33", label: "Issue 4 December 1968", url: url($0)) }
        try keep([entries[0], entries[1]], done: [read(entries[0]), read(entries[1])])
        XCTAssertEqual(take([entries[2]]), Code.done)
        XCTAssertEqual(try folder.progress().map(\.issue), [entries[0], entries[1]])
        XCTAssertEqual(try unfinished(), [entries[2].url])
        try keep([entries[0]], done: [read(entries[0])])
        XCTAssertEqual(take([entries[1], entries[2]]), Code.done)
        XCTAssertEqual(try folder.progress().map(\.issue), [entries[0]])
        XCTAssertEqual(try unfinished(), [entries[1].url, entries[2].url])
    }

    /// 後續頁的新一期連到前面出現過的網址：仍是新的一期。
    func testAnIssueOfAFurtherPageLinksToAKnownAddress() throws {
        let second = Self.index + "?page=2"
        var first = indexBody([four[0]]), again = four[1]
        first["more"] = [["url": second, "text": "2"]]
        again.url = four[0].url
        let layout = JournalLayout.cambridgeCore.replacingOccurrences(of: #""year": "^([0-9]{4}) - Volume""#, with: #""year": "^([0-9]{4}) - Volume", "more": "a.next""#)
        XCTAssertEqual(reader(FakeSafari([Self.index: .init(bodies: [first]), second: .init(bodies: [indexBody([again])])])).list(index: Self.index, layoutText: Data(layout.utf8)), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.list()?.issues, [four[0], again])
    }

    // spectra-scenario: journal-catalog / An address or a name is used again / Two issues link to the same address
    func testTwoIssuesLinkToTheSameAddress() throws {
        var second = four[1]
        second.url = four[0].url
        XCTAssertEqual(take([four[0], second, four[2]]), Code.done)
        XCTAssertEqual(try folder.list()?.issues, [four[0], second, four[2]])
        XCTAssertTrue(said.contains("3 issues on the list, 3 new"), said.joined(separator: "\n"))
        let safari = site([four[0], four[2]])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.look, "第二期的標題不是它自己的")
        XCTAssertEqual(try folder.progress().map(\.status), [.read, .mismatch])
    }

    // spectra-scenario: journal-catalog / The journal published another issue / The website writes a label in another way
    func testTheWordingOfALabelChanged() throws {
        try keep([four[0]], done: [read(four[0])])
        let other = JournalIssue(year: "2025", volume: "90", label: "March 2025, issue 1", url: four[0].url)
        XCTAssertEqual(take([other]), Code.done)
        XCTAssertEqual(try folder.list()?.issues, [other])
        XCTAssertEqual(try folder.progress().map(\.issue), [other])
        XCTAssertEqual(try unfinished(), [])
        // 沒有期號的名稱，網址沒變也是
        let old = supplement("s"), new = JournalIssue(year: "1968", volume: "33", label: "SUPPLEMENT", url: old.url)
        try keep([old], done: [read(old)])
        XCTAssertEqual(take([new]), Code.done)
        XCTAssertEqual(try folder.progress().map(\.issue), [new])
        // 多了月份：有字不同，新的那一項要讀；讀完之後文章相同，只算一期
        let bare = JournalIssue(year: "2025", volume: "90", label: "Issue 1", url: four[0].url)
        try keep([bare], done: [read(bare, "90-1-1")])
        XCTAssertEqual(take([four[0]]), Code.done)
        XCTAssertEqual(try folder.progress().map(\.issue), [bare])
        XCTAssertEqual(try JournalCatalogCheck(folders: [folder]).unfinished.map(\.issue), ["2025 v90 Issue 1 March 2025"])
        startOver()
        XCTAssertEqual(reader(site(four)).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        let check = try JournalCatalogCheck(folders: [folder])
        XCTAssertEqual([check.issues, check.articles, check.listedTwice.count, check.unfinished.count], [1, 2, 1, 0])
        // 原來的寫法也還在清單上：那一行留給它，另一種寫法要讀
        try keep([four[0]], done: [read(four[0])])
        XCTAssertEqual(take([other, four[0]]), Code.done)
        XCTAssertEqual(try folder.progress().map(\.issue), [four[0]])
    }

    /// 人標過 `absent`，網站之後有了連結，期別原文比人寫的長：那一行拿掉，要讀。
    func testAnAbsentIssueHasALinkUnderALongerLabel() throws {
        try keep([four[0]])
        _ = try folder.mark(.absent, year: "2025", volume: "90", label: "Issue 3", note: "n", at: "t")
        XCTAssertEqual(take([four[0], four[2]]), Code.done)
        XCTAssertEqual(try folder.list()?.issues, [four[0], four[2]])
        XCTAssertEqual(try folder.progress(), [])
        // 沒有期號的也是：那一行沒有文章，配給誰都不會算錯
        try keep([four[0]])
        _ = try folder.mark(.absent, year: "1968", volume: "33", label: "Supplement", note: "n", at: "t")
        XCTAssertEqual(take([four[0], supplement("s1"), supplement("s2")]), Code.done)
        XCTAssertEqual(try folder.list()?.issues, [four[0], supplement("s1"), supplement("s2")])
        XCTAssertEqual(try folder.progress(), [])
    }

    // spectra-scenario: journal-catalog / The index has several pages / A further page brings no new issue
    func testAFurtherPageBringsNoNewIssue() throws {
        let second = Self.index + "?page=2"
        var first = indexBody([four[0]])
        first["more"] = [["url": second, "text": "2"]]
        var layout = JournalLayout.cambridgeCore
        layout = layout.replacingOccurrences(of: #""year": "^([0-9]{4}) - Volume""#, with: #""year": "^([0-9]{4}) - Volume", "more": "a.next""#)
        let safari = FakeSafari([Self.index: .init(bodies: [first]), second: .init(bodies: [first])])
        XCTAssertEqual(reader(safari).list(index: Self.index, layoutText: Data(layout.utf8)), Code.look)
        XCTAssertEqual(safari.requests, [Self.index, second])
        XCTAssertNil(try folder.list())
        XCTAssertTrue(said.joined().contains("page=2") && said.joined().contains("leave out a link back"), said.joined(separator: "\n"))
    }

    // MARK: 重讀

    // spectra-scenario: journal-catalog / One issue is read again / The second reading finds fewer articles
    func testTheSecondReadingFindsFewerArticles() throws {
        let long = JournalProgressLine(issue: four[0], retrieved: "t", status: .read, articles: (1...26).map { article("\($0)") })
        try keep([four[0]], done: [long])
        XCTAssertEqual(reader(site(four)).read(max: nil, layoutText: nil, only: (nil, "90", four[0].label)), Code.look)
        XCTAssertEqual(try folder.progress(), [long])
        XCTAssertTrue(said.joined().contains("2 articles this time") && said.joined().contains("26 articles"), said.joined(separator: "\n"))
    }

    // spectra-scenario: journal-catalog / One issue is read again / An issue that a person judged to have no articles
    func testAnIssueThatAPersonJudgedToHaveNoArticles() throws {
        try keep([four[0]])
        let line = try folder.mark(.noArticles, year: nil, volume: "90", label: four[0].label, note: "looked", at: "t")
        for page in [page(four[2]), FakeSafari.Page(bodies: [body("Volume 90 - Issue 1 - March 2025", articles: nil)])] {
            let safari = site(four)
            safari.pages[four[0].url] = page
            XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil, only: (nil, "90", four[0].label)), Code.look)
            XCTAssertEqual(try folder.progress(), [line])
            folder.forgetMarks()
        }
        XCTAssertEqual(reader(site(four)).read(max: nil, layoutText: nil, only: (nil, "90", four[0].label)), Code.done, "這次有文章就換掉")
        XCTAssertEqual(try folder.progress().map(\.count), [2])
    }

    /// 一篇都沒有的那一期再讀一次，還是沒有：照記，不說「留著原來的」。
    func testAnEmptyIssueIsReadAgainAndStaysEmpty() throws {
        try keep([four[0]], done: [JournalProgressLine(issue: four[0], retrieved: "t", status: .empty)])
        XCTAssertEqual(reader(FakeSafari([four[0].url: .init(bodies: [body("Volume 90 - Issue 1 - March 2025", articles: nil)])])).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertNotEqual(try folder.progress().first?.retrieved, "t")
    }

    /// 人說過標題是網站印錯的，而第一次讀到的正好還是上一期（同一個標題）：再讀一次才用。
    func testAnAcceptedHeadingIsReadTwice() throws {
        try keep([four[2], four[0]], done: [JournalProgressLine(issue: four[0], retrieved: "t", status: .mismatch, heading: "Volume 90 - Issue 3 - June 2025", note: "n", headingAccepted: true)])
        let safari = site(four)
        let wrong = "Volume 90 - Issue 3 - June 2025"
        safari.pages[four[0].url] = .init(bodies: [body(wrong, of: "90-3"), body(wrong, of: "90-1")])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.progress().first { $0.url == four[0].url }?.articles.map(\.doi), ["10.9999/90-1.1", "10.9999/90-1.2"])
    }

    /// 第一頁第一次顯示的是同一期的第二頁：等一下再讀一次。
    func testTheFirstPageShowsTheSecondAtFirst() throws {
        try keep([four[0]])
        let heading = "Volume 90 - Issue 1 - March 2025"
        let first = body(heading, articles: 1...20, of: "90-1", page: (1, 2)), second = body(heading, articles: 21...26, of: "90-1", page: (2, 2))
        let safari = FakeSafari([four[0].url: .init(bodies: [second, first]), four[0].url + "?pageNum=2": .init(bodies: [second])])
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: nil), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.progress().map(\.count), [26])
    }

    // MARK: 隨機

    /// 一個會變的網站：期別增加、換網址、改寫法、暫時不列、把網址給別的期別、同名的兩項。每次重取清單之後：檔案讀得回來；沒有一期不見；
    /// 算完成的每一期，它的文章真的是那一期的。
    func testALineNeverMovesToAnotherIssue() throws {
        struct Real { var id: Int; var issue: JournalIssue }
        for seed in 1...150 as ClosedRange<UInt64> {
            var random = SeededNumbers(seed), serial = 0, history: [String] = []
            try? FileManager.default.removeItem(atPath: folder.path)
            try folder.create()
            let forms = ["", " (Part One)", " (Part Two)", " (Part 1: Theory)", " (Part 2: Practice)", " (Supp. 1)", " (Supp. 2)", " Part 1", " Part 2", " Spring", " Fall"].shuffled(using: &random)
            // 同一個期號的每一期用不同的寫法，所以誰是誰有答案
            func new(_ k: Int) -> Real {
                serial += 1
                let named = Int.random(in: 0..<5, using: &random) == 0, number = k % 3 + 1, year = "19\(60 + k / 12)"
                return Real(id: serial, issue: JournalIssue(year: year, volume: "\(k / 12 + 1)", label: named ? "Supplement" : "Issue \(number)\(forms[k % 12 / 3]) June \(year)", url: url("u\(serial)")))
            }
            var real: [Real] = [], count = Int.random(in: 2...6, using: &random)
            for k in 0..<count { real.append(new(k)) }
            for step in 0..<4 {
                let hidden = Set(real.filter { _ in Int.random(in: 0..<3, using: &random) == 0 }.map(\.id))
                let shown = real.filter { !hidden.contains($0.id) }
                guard !shown.isEmpty else { continue }
                history.append("shown \(shown.map { "\($0.id)=\($0.issue.year)/\($0.issue.label)/\($0.issue.url.suffix(4))" })")
                let why = "seed \(seed), step \(step): \(history)"
                XCTAssertEqual(take(shown.map(\.issue)), Code.done, why)
                let lines = try folder.progress(), listed = try XCTUnwrap(folder.list()).issues
                XCTAssertEqual(Set(listed.map(\.key)).count, listed.count, why)
                for r in shown {
                    XCTAssertEqual(listed.filter { $0 == r.issue }.count, 1, why)
                    if let line = lines.first(where: { $0.issue.key == r.issue.key }) { XCTAssertEqual(line.articles.first?.title, "of \(r.id)", why) }
                }
                let before = lines.count, check = try JournalCatalogCheck(folders: [folder])
                XCTAssertEqual(check.contradictions, [], why)
                // 讀過的每一篇都還在，重讀過的期別只算一次
                XCTAssertEqual(check.articles, Set(lines.map { $0.articles.first?.title }).count, why)
                // 讀其中幾期
                for r in shown where !lines.contains(where: { $0.issue.key == r.issue.key }) && Bool.random(using: &random) {
                    try folder.record(JournalProgressLine(issue: r.issue, retrieved: "t", status: .read, articles: [JournalArticle(title: "of \(r.id)", doi: "10.9999/\(r.id)", url: "https://journal.example.org/a/\(r.id)")]))
                }
                XCTAssertGreaterThanOrEqual(try folder.progress().count, before, why)
                // 網站變了。同名的那一種不換網址：那樣誰都分不出來
                for i in real.indices where real[i].issue.label != "Supplement" {
                    switch Int.random(in: 0..<8, using: &random) {
                    case 0: serial += 1; real[i].issue.url = url("u\(serial)")
                    case 1:   // 改寫法：期號搬到後面、拿掉月份，或多一個名稱
                        let words = real[i].issue.label.split(separator: " ").map(String.init)
                        if words[0] == "Issue" {
                            real[i].issue.label = [(words.dropFirst(2) + words.prefix(2)).joined(separator: " "), words.filter { $0 != "June" }.joined(separator: " "), real[i].issue.label + " (A (B) C)"].randomElement(using: &random)!
                        }
                    case 2 where i > 0 && real[i - 1].issue.label != "Supplement": serial += 1; real[i].issue.url = real[i - 1].issue.url; real[i - 1].issue.url = url("u\(serial)")
                    default: break
                    }
                }
                if Bool.random(using: &random) { real.append(new(count)); count += 1 }
            }
        }
    }
}
