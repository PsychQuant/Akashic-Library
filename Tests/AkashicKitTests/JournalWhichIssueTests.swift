import XCTest
@testable import AkashicSkillTools

/// 頁面上的標題分不出是哪一期時，不採用（#958 第 4 輪驗證）：內建版面的樣板去掉括號，同一個期號的兩個 `Part` 得到同一個標題；同名的 `Supplement` 也是。
final class JournalWhichIssueTests: JournalReaderTestCase {
    private func issue(_ label: String, _ name: String) -> JournalIssue { JournalIssue(year: "1968", volume: "33", label: label, url: url(name)) }

    private func heading(_ issue: JournalIssue) -> String { "Volume \(issue.volume) - \(JournalText.splitName(issue.label).plain)" }

    private func run(_ safari: FakeSafari) -> Int32 { reader(safari).read(max: nil, layoutText: nil) }

    private func accept(_ issue: JournalIssue) throws { _ = try folder.mark(.wrongHeading, year: issue.year, volume: issue.volume, label: issue.label, url: issue.url, note: "looked", at: "t") }

    // spectra-scenario: journal-catalog / The tab still shows the previous issue / The heading is right for two issues
    func testTheHeadingIsRightForTwoIssues() throws {
        for labels in [["Issue 4 (Part 1) December 1968", "Issue 4 (Part 2) December 1968"], ["Supplement", "Supplement"], ["Issue 4 (Supp. 1)", "Issue 4"]] {
            let two = [issue(labels[0], "one"), issue(labels[1], "two")]
            try keep(two)
            startOver()
            // 第二期的頁面第一次還畫著第一期，標題一字不差
            let safari = FakeSafari([two[0].url: .init(bodies: [body(heading(two[0]), of: "one")]), two[1].url: .init(bodies: [body(heading(two[0]), of: "one"), body(heading(two[1]), of: "two")])])
            XCTAssertEqual(run(safari), Code.look, "\(labels)")
            XCTAssertEqual(safari.requests, [two[0].url])
            XCTAssertEqual(try state(two[0]), .mismatch)
            XCTAssertTrue(said.joined().contains("would be right for") && said.joined().contains("wrong-heading"), said.joined(separator: "\n"))
            XCTAssertEqual(run(safari), Code.look)
            XCTAssertEqual(try state(two[1]), .mismatch)
            for i in two { try accept(i) }
            XCTAssertEqual(run(safari), Code.done, said.joined(separator: "\n"))
            XCTAssertEqual(try folder.progress().map { $0.articles.first?.doi }, ["10.9999/one.1", "10.9999/two.1"], "\(labels)")
        }
    }

    /// 兩期連到同一個網址，頁面是第一期：第二期不會算讀完。
    func testTwoPartsLinkToOnePage() throws {
        let two = ["Issue 3 (Part One)", "Issue 3 (Part Two)"].map { issue($0, "same") }
        try keep(two)
        let safari = FakeSafari([two[0].url: .init(bodies: [body(heading(two[0]), of: "one")])])
        for _ in 1...3 { XCTAssertEqual(run(safari), Code.look) }
        XCTAssertFalse(try JournalCatalogCheck(folders: [folder]).complete)
        XCTAssertEqual(try folder.progress().map(\.articles), [[], []])
    }

    /// 網站已經不列、而且讀過的那一項不會再打開，所以不算：期別換了網址或寫法時，不必先由人看過。
    func testAnEntryThatIsReadAndNotShownAnyMoreDoesNotCount() throws {
        var old = issue("Issue 4 (Part 1)", "old")
        old.notShown = true
        let new = issue("Issue 4 (Part One)", "new")
        try keep([new, old], done: [JournalProgressLine(issue: old, retrieved: "t", status: .read, articles: [article("x")])])
        XCTAssertEqual(run(FakeSafari([new.url: .init(bodies: [body(heading(new), of: "new")])])), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try state(new), .read)
        // 還沒讀過的舊項目這一次也會打開：它的頁面可能還畫在分頁上，所以要算
        try keep([new, old])
        startOver()
        XCTAssertEqual(run(FakeSafari([new.url: .init(bodies: [body(heading(new), of: "new")])])), Code.look)
        XCTAssertEqual(try state(new), .mismatch)
    }

    /// 卷或年不同、標題有寫出來的：分得出，不必由人看。
    func testTheVolumeAndTheYearTellTwoIssuesApart() throws {
        let issues = [("1990", "89"), ("1990", "90"), ("2025", "90")].map { JournalIssue(year: $0, volume: $1, label: "Issue 1", url: url($0 + "-" + $1)) }
        try keep(issues)
        let layout = Data(JournalLayout.cambridgeCore.replacingOccurrences(of: "Volume {volume} {plain}", with: "Volume {volume} {plain} {year}").utf8)
        let safari = FakeSafari(Dictionary(uniqueKeysWithValues: issues.map { ($0.url, .init(bodies: [body("Volume \($0.volume) - Issue 1 - \($0.year)", of: String($0.url.suffix(7)))])) }))
        XCTAssertEqual(reader(safari).read(max: nil, layoutText: layout), Code.done, said.joined(separator: "\n"))
        XCTAssertEqual(try folder.progress().map(\.status), [.read, .read, .read])
    }

    /// 樣板的名稱是空的、或卷號重新起算而樣板沒有寫年：不同期號的兩期得到同一個標題，一樣停下。
    func testALayoutThatComparesTooLittle() throws {
        func layout(_ expected: String) -> Data { Data(JournalLayout.cambridgeCore.replacingOccurrences(of: "Volume {volume} {plain}", with: expected).utf8) }
        for (expected, shown, issues) in [("Volume {volume} {name} {year}", "Volume 90 2025", [four[0], four[1]]),
                                          ("Volume {volume} {plain}", "Volume 90 Issue 1", ["1990", "2025"].map { JournalIssue(year: $0, volume: "90", label: "Issue 1", url: url($0)) })] {
            try keep(issues)
            startOver()
            let safari = FakeSafari(Dictionary(uniqueKeysWithValues: issues.map { ($0.url, .init(bodies: [body(shown, of: String($0.url.suffix(4)))])) }))
            XCTAssertEqual(reader(safari).read(max: nil, layoutText: layout(expected)), Code.look, expected)
            XCTAssertEqual(try folder.progress().map(\.status), [.mismatch], expected)
        }
    }

    /// 不論清單上有哪些寫法、頁面第一次還畫著哪一期：算讀完的每一期，文章都是它自己的。人只在程式停下來問的時候看頁面、回答「是這一期」。
    func testAPageOfAnotherIssueIsNeverTaken() throws {
        let labels = ["Issue 1", "Issue 1 (Part 1)", "Issue 1 (Part Two)", "Issue 1 (Supp. 1) June", "Issue 1 June", "Issue 2", "Issue 2 (A Name)", "Supplement", "Supplement", "Supplement (B)", "Issue 2 June"]
        for seed in 1...80 as ClosedRange<UInt64> {
            var random = SeededNumbers(seed)
            let issues = labels.shuffled(using: &random).prefix(Int.random(in: 2...7, using: &random)).enumerated().map { issue($1, "u\($0)") }
            try keep(issues)
            startOver()
            func own(_ i: JournalIssue) -> [String: Any] { body(heading(i), of: String(i.url.suffix(2))) }
            let safari = FakeSafari(Dictionary(uniqueKeysWithValues: issues.map { i in
                let first = Bool.random(using: &random) ? issues.randomElement(using: &random)! : i
                return (i.url, FakeSafari.Page(bodies: [own(first), own(i)]))
            }))
            for _ in 1...(3 * issues.count) where run(safari) != Code.done {
                for i in issues where try folder.progress().contains(where: { $0.issue.key == i.key && $0.status == .mismatch && $0.headingAccepted != true }) { try accept(i) }
            }
            let why = "seed \(seed): \(issues.map { "\($0.url.suffix(2)) \($0.label)" })"
            XCTAssertTrue(try JournalCatalogCheck(folders: [folder]).complete, why)
            for line in try folder.progress() { XCTAssertEqual(line.articles.map(\.doi), (1...2).map { "10.9999/\(line.url.suffix(2)).\($0)" }, why) }
        }
    }
}
