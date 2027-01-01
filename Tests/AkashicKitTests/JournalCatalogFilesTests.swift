import XCTest
@testable import AkashicSkillTools

/// 期刊目錄的檔案：版面、期別清單、進度，與只看檔案的檢查（#958）。
final class JournalCatalogFilesTests: XCTestCase {
    private var base: URL!

    override func setUpWithError() throws {
        base = FileManager.default.temporaryDirectory.appendingPathComponent("journal-files-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: base) }

    /// 一個網站的資料夾；`lines` 沒給的期別就是沒讀過。
    private func folder(_ name: String, source: String = "https://journal.example.org/all", _ issues: [JournalIssue], _ lines: [JournalProgressLine] = []) throws -> JournalFolder {
        let f = JournalFolder(path: base.appendingPathComponent(name).path)
        try f.create()
        try f.write(JournalIssueList(source: source, retrieved: "t", issues: issues))
        try f.write(lines)
        return f
    }

    private func read(_ issue: JournalIssue, _ articles: [JournalArticle]) -> JournalProgressLine { JournalProgressLine(issue: issue, retrieved: "t", status: .read, articles: articles) }

    private func article(_ title: String, pages: String? = "1-2", doi: String?, published: String? = nil, authors: [String] = ["A. Author"]) -> JournalArticle {
        JournalArticle(title: title, authors: authors, pages: pages, doi: doi, published: published, url: "https://journal.example.org/a/\(title.count)-\(doi ?? title)")
    }

    private func issue90(_ n: Int) -> JournalIssue {
        JournalIssue(year: "2025", volume: "90", label: "Issue \(n) \(["March", "April", "June", "September", "December"][n - 1]) 2025", url: "https://journal.example.org/90/\(n)")
    }

    // MARK: 版面

    func testALayoutIsRefusedByTheNameOfWhatIsWrong() throws {
        let good = JournalLayout.cambridgeCore
        XCTAssertNoThrow(try JournalLayout.parse(Data(good.utf8)))
        for (old, new, needle) in [
            (#""group":"#, #""groups":"#, "groups"),
            (#""volume": "Volume ([0-9A-Za-z]+)""#, #""volume": "Volume (""#, "index.volume"),
            (#""expected": "Volume {volume} {plain}"},"#, #""expected": "Volume {volume}"},"#, "{label}, {plain}, {name}"),
            (#""expected": "Volume {volume} {plain}"},"#, #""expected": "Volume {volume} {month}"},"#, "{month}"),
            (#""pattern": "Page ([0-9]+) of ([0-9]+)""#, #""pattern": "Page ([0-9]+)""#, "issue.position"),
            (#""name": "cambridge-core""#, #""name": "../x""#, "name")] {
            let text = good.replacingOccurrences(of: old, with: new)
            XCTAssertNotEqual(text, good, old)
            XCTAssertThrowsError(try JournalLayout.parse(Data(text.utf8)), new) { XCTAssertTrue("\($0)".contains(needle), "\(new)：\($0)") }
        }
    }

    /// 卷、期、月、年都要相同；標點、空白、大小寫不算。一般期別的清單帶著專刊名稱時，標題可以在兩個位置。
    func testTheWholeIssueHeadingIsCompared() throws {
        let layout = try JournalLayout.parse(Data(JournalLayout.cambridgeCore.utf8))
        func same(_ headings: [[String]], _ volume: String, _ label: String) -> Bool { layout.judge(headings: headings, year: "", volume: volume, label: label).same }
        XCTAssertTrue(same([[], ["Volume 71 -  Issue 3 - September 2006"]], "71", "Issue 3 September 2006"))
        XCTAssertFalse(same([[], ["Volume 71 - Issue 3 - September 2006"]], "71", "Issue 4 December 2006"))
        XCTAssertFalse(same([[], ["Volume 71 - Issue 3 - September 2006"]], "7", "Issue 3 September 2006"))
        XCTAssertFalse(same([["Volume 80 - Issue 1 - March 2015"], ["Some Special Issue"]], "80", "Issue 2 (Some Special Issue) June 2015"))
        XCTAssertTrue(same([["Volume 86 - Issue 4 - December 2021"], ["A (B®) Initiative"]], "86", "Issue 4 (A (B®) Initiative) December 2021"))
        XCTAssertFalse(same([[], []], "71", "Issue 3 September 2006"))
    }

    func testAProgressFileThatCannotBeReadIsNamedNotSkipped() throws {
        let f = try folder("x", [issue90(1)], [read(issue90(1), [])])
        let line = try String(contentsOfFile: f.progressFile, encoding: .utf8)
        try (line + "{\"url\":\n").write(toFile: f.progressFile, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try f.progress()) { XCTAssertTrue("\($0)".contains("line 2"), "\($0)") }
        try (line + line).write(toFile: f.progressFile, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try f.progress()) { XCTAssertTrue("\($0)".contains("one line for each issue"), "\($0)") }
    }

    // MARK: 檢查（三組離線材料：#958 的驗收）

    // spectra-scenario: journal-catalog / A year has more issues than usual / The fifth issue of volume 90
    func testTheFifthIssueOfVolume90() throws {
        let f = try folder("90", (1...5).map(issue90), (1...4).map { read(issue90($0), [article("t", doi: "10.9999/\($0)")]) })
        let check = try JournalCatalogCheck(folders: [f])
        XCTAssertEqual(check.unfinished, [.init(issue: "2025 v90 Issue 5 December 2025", state: "not read", url: issue90(5).url)])
        XCTAssertFalse(check.complete)
        XCTAssertEqual([check.issues, check.articles], [5, 4])
    }

    // spectra-scenario: journal-catalog / A year has more issues than usual / A mismatch is not done
    func testAMismatchIsNotDone() throws {
        let lines = (1...4).map { read(issue90($0), [article("t", doi: "10.9999/\($0)")]) } + [JournalProgressLine(issue: issue90(5), retrieved: "t", status: .mismatch, heading: "Volume 90 - Issue 4")]
        let check = try JournalCatalogCheck(folders: [folder("90", (1...5).map(issue90), lines)])
        XCTAssertEqual(check.unfinished.map(\.state), ["mismatch"])
        XCTAssertFalse(check.complete)
    }

    // spectra-scenario: journal-catalog / The journal changed its publisher / One issue on two websites
    func testOneIssueOnTwoWebsites() throws {
        let doi = "10.1007/s11336-024-10005-6"
        let old = JournalIssue(year: "2024", volume: "89", label: "December 2024, issue 4", url: "https://old.example.com/volumes-and-issues/89-4")
        let new = JournalIssue(year: "2024", volume: "89", label: "Issue 4 December 2024", url: "https://new.example.org/issue/894")
        let a = try folder("old", source: "https://old.example.com/all", [old], [read(old, [article("Same", doi: doi, published: "20 November 2024")])])
        let b = try folder("new", source: "https://new.example.org/all", [new], [read(new, [article("Same", doi: doi.uppercased(), published: "1 January 2025")])])
        let check = try JournalCatalogCheck(folders: [a, b])
        XCTAssertEqual(check.onTwoWebsites, ["2024 v89 December 2024, issue 4"])
        XCTAssertEqual(check.contradictions, [])
        XCTAssertEqual([check.issues, check.articles], [1, 1])
        XCTAssertTrue(check.complete)
        // 只在一邊讀完也算讀完
        try b.write([])
        XCTAssertTrue(try JournalCatalogCheck(folders: [a, b]).complete)
    }

    // spectra-scenario: journal-catalog / The journal changed its publisher / One DOI under two issues
    func testOneDOIUnderTwoIssues() throws {
        let old = JournalIssue(year: "2024", volume: "89", label: "Issue 4 December 2024", url: "https://journal.example.org/89/4")
        let f = try folder("one", [old, issue90(1)], [read(old, [article("Same", doi: "10.9999/x")]), read(issue90(1), [article("Same", doi: "10.9999/X")])])
        let check = try JournalCatalogCheck(folders: [f])
        XCTAssertEqual(check.contradictions, [.init(doi: "10.9999/x", issues: ["2024 v89 Issue 4 December 2024", "2025 v90 Issue 1 March 2025"])])
        XCTAssertEqual(check.onTwoWebsites, [])
    }

    // spectra-scenario: journal-catalog / The dates differ / Online dates on both sides of the issue
    func testOnlineDatesOnBothSidesOfTheIssue() throws {
        let f = try folder("dates", [issue90(2)], [read(issue90(2), [article("Early", pages: "1-2", doi: "10.1017/psy.2024.25", published: "3 January 2025"),
                                                                    article("Late", pages: "3-4", doi: "10.1017/psy.2025.9", published: "13 June 2025")])])
        let check = try JournalCatalogCheck(folders: [f])
        XCTAssertEqual(check.articles, 2)
        XCTAssertTrue(check.complete)
        XCTAssertEqual(check.lines(), ["1 issues, 2 articles, 0 issues not done"])
        XCTAssertEqual(try f.progress().first?.articles.map(\.published), ["3 January 2025", "13 June 2025"])
    }

    /// 線索：缺的欄位與接不起來的頁碼。
    func testTheHints() throws {
        let f = try folder("hints", [issue90(1)], [read(issue90(1), [
            article("one", pages: "1-12", doi: "10.9999/1"), article("two", pages: "12-20", doi: "10.9999/2"), article("three", pages: "25-30", doi: nil),
            article(#"The Story of l_z{l}_z^{\ast }"#, pages: nil, doi: "10.9999/4", authors: []), article("five", pages: "iii-v", doi: "10.9999/5"), article("six", pages: "S31–S40", doi: "10.9999/6")])])
        let check = try JournalCatalogCheck(folders: [f])
        XCTAssertEqual(check.pagesDoNotJoin, [.init(issue: "2025 v90 Issue 1 March 2025", after: "two", before: "three")])
        XCTAssertEqual([check.withoutDOI.map(\.title), check.withoutPages.map(\.title), check.withoutAuthors.map(\.title)], [["three"], [#"The Story of l_z{l}_z^{\ast }"#], [#"The Story of l_z{l}_z^{\ast }"#]])
        XCTAssertEqual(check.titleWithMarkup.count, 1)
        let slash = try folder("slash", [issue90(1)], [read(issue90(1), [article(#"A book. New York: Chapman & Hall\CRC."#, doi: "10.9999/1")])])
        XCTAssertEqual(try JournalCatalogCheck(folders: [slash]).titleWithMarkup, [], "出版社名稱裡的反斜線不是數學式")
        XCTAssertTrue(check.complete)
    }

    // spectra-scenario: journal-catalog / The page numbers leave a gap / A blank page before an article on an odd page
    func testABlankPageBeforeAnArticleOnAnOddPage() throws {
        func gaps(_ first: String, _ second: String) throws -> Int {
            let f = try folder("gap \(first) \(second)", [issue90(1)], [read(issue90(1), [article("one", pages: first, doi: "10.9999/1"), article("two", pages: second, doi: "10.9999/2")])])
            return try JournalCatalogCheck(folders: [f]).pagesDoNotJoin.count
        }
        XCTAssertEqual(try gaps("1-11", "13-20"), 0)
        XCTAssertEqual(try gaps("1-12", "14-20"), 1, "偶數頁開始的不是空白頁的樣子")
        XCTAssertEqual(try gaps("1-12", "15-20"), 1)
        XCTAssertEqual(try gaps("1-12", "12-20"), 0, "同一頁結束又開始")
        XCTAssertEqual(try gaps("1-12", "9-20"), 1)
    }

    func testAnIssueThatTheListNoLongerHasIsNamed() throws {
        let f = try folder("gone", [issue90(1)], [read(issue90(1), []), read(issue90(2), [])])
        XCTAssertEqual(try JournalCatalogCheck(folders: [f]).notOnTheList, ["2025 v90 Issue 2 April 2025"])
    }

    /// 合刊與單刊、字母開頭的期號是不同的期別；沒有期號時看整個原文。
    func testWhichEntriesAreTheSameIssue() {
        func id(_ label: String) -> String { JournalCatalogCheck.identity(JournalIssue(year: "", volume: "12", label: label, url: "")) }
        XCTAssertEqual(id("Issue 4 December 2024"), id("December 2024, issue 4"))
        XCTAssertEqual(id("No. 2"), id("Number 2, June"))
        XCTAssertNotEqual(id("Issue 1-2"), id("Issue 1"))
        XCTAssertNotEqual(id("Issue S1"), id("Issue 1"))
        XCTAssertNotEqual(id("Spring"), id("Autumn"))
    }
}
