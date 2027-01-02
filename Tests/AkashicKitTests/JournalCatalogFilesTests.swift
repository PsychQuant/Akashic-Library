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

    /// 版面檔的樣式跑不完時，過了時限就當成不符合，不會一直卡著。
    func testAPatternThatDoesNotEndIsGivenUp() {
        let start = Date()
        XCTAssertNil(JournalText.groups(String(repeating: "a", count: 60) + "!", #"^(\w+\s?)*$"#))
        XCTAssertLessThan(Date().timeIntervalSince(start), 30)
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
        try line.replacingOccurrences(of: #""count":0"#, with: #""count":20"#).write(toFile: f.progressFile, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try f.progress()) { XCTAssertTrue("\($0)".contains("says 20 articles"), "\($0)") }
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
        // 第一期在兩個網站上、寫法相同：它的名稱只寫一次
        let again = try folder("again", source: "https://new.example.org/all", [JournalIssue(year: "2024", volume: "89", label: old.label, url: "https://new.example.org/89/4")], [])
        try again.write([read(try XCTUnwrap(again.list()).issues[0], [article("Same", doi: "10.9999/x")])])
        XCTAssertEqual(try JournalCatalogCheck(folders: [f, again]).contradictions, check.contradictions)
    }

    // spectra-scenario: journal-catalog / The journal changed its publisher / One address under two issues
    func testOneAddressUnderTwoIssues() throws {
        let two = [issue90(3), issue90(4)], names = ["2025 v90 Issue 3 June 2025", "2025 v90 Issue 4 September 2025"]
        let same = article("The same", doi: nil), own = article("Its own article", doi: nil)
        let f = try folder("address", two, [read(two[0], [same, own]), read(two[1], [same])])
        let check = try JournalCatalogCheck(folders: [f])
        XCTAssertEqual(check.sameAddress, [.init(url: same.url, issues: names)])
        XCTAssertEqual(check.contradictions, [])
        XCTAssertTrue(check.lines().contains("the same address of an article under two issues: 1"))
        // 因為 DOI 列過的不再列一次；只有一期印了 DOI 的，DOI 看不出來，要列
        let printed = article("The same", doi: "10.9999/x")
        try f.write([read(two[0], [printed]), read(two[1], [printed])])
        XCTAssertEqual(try JournalCatalogCheck(folders: [f]).sameAddress, [])
        XCTAssertEqual(try JournalCatalogCheck(folders: [f]).contradictions.count, 1)
        var once = printed
        once.doi = nil
        try f.write([read(two[0], [printed]), read(two[1], [once])])
        XCTAssertEqual(try JournalCatalogCheck(folders: [f]).sameAddress, [.init(url: printed.url, issues: names)])
        // 第三期印了同一個 DOI、網址不同：DOI 說的是第 1、3 期，沒有說到第 4 期
        let elsewhere = JournalArticle(title: "The same", doi: "10.9999/x", url: "https://journal.example.org/a/elsewhere")
        let three = try folder("three", [issue90(1)] + two, [read(issue90(1), [elsewhere]), read(two[0], [printed]), read(two[1], [once])])
        XCTAssertEqual(try JournalCatalogCheck(folders: [three]).contradictions.map(\.issues), [["2025 v90 Issue 1 March 2025", names[0]]])
        XCTAssertEqual(try JournalCatalogCheck(folders: [three]).sameAddress, [.init(url: printed.url, issues: names)])
        // 另一個網站上的同一個網址，與同一期裡的兩次，都不算
        let g = try folder("other", source: "https://new.example.org/all", [two[1]], [read(two[1], [same])])
        try f.write([read(two[0], [same, same])])
        XCTAssertEqual(try JournalCatalogCheck(folders: [f, g]).sameAddress, [])
        // 換了名稱而網站不再列的舊項目，和新的算同一期：不列
        var old = JournalIssue(year: "2025", volume: "90", label: "Issue 3 Summer 2025", url: "https://journal.example.org/90/old")
        old.notShown = true
        let h = try folder("renamed", [two[0], old], [read(two[0], [same]), read(old, [same])])
        XCTAssertEqual(try JournalCatalogCheck(folders: [h]).sameAddress, [])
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
        XCTAssertEqual(try gaps("1-12", "S1-S8"), 0, "字首不同的兩種頁碼不比")
        XCTAssertEqual(try gaps("S1-S8", "s12-20"), 1)
    }

    // spectra-scenario: journal-catalog / Two entries have the same number / Two parts of one number
    func testTwoPartsOfOneNumber() throws {
        for (a, b) in [("Issue 4 Part 1 December 1968", "Issue 4 Part 2 December 1968"), ("Issue 1A", "Issue 1B"), ("Issue 4 December 1968", "Issue 4 December 1968 Supplement"), ("Issue 4", "Issue 4 December 1968")] {
            let parts = [a, b].enumerated().map { JournalIssue(year: "1968", volume: "33", label: $1, url: "https://journal.example.org/33/4-\($0)") }
            let half = try JournalCatalogCheck(folders: [folder("half \(a) \(b)", parts, [read(parts[0], [article("x", doi: "10.9999/1")])])])
            XCTAssertEqual(half.unfinished.map(\.url), [parts[1].url], b)
            XCTAssertEqual(half.issues, 2)
            let both = try JournalCatalogCheck(folders: [folder("both \(a) \(b)", parts, parts.map { read($0, [article("x", doi: "10.9999/1")]) })])
            XCTAssertEqual(both.contradictions.map(\.issues.count), [2], b)
            XCTAssertEqual(both.onTwoWebsites, [])
        }
    }

    // spectra-scenario: journal-catalog / The journal changed its publisher / Absent on one website and not read on the other
    func testAbsentOnOneWebsiteAndNotReadOnTheOther() throws {
        let gone = JournalIssue(year: "1968", volume: "33", label: "Issue 4 December 1968", url: ""), there = JournalIssue(year: "1968", volume: "33", label: "December 1968, issue 4", url: "https://new.example.org/33/4")
        let a = try folder("old", source: "https://old.example.com/all", [gone], [JournalProgressLine(issue: gone, retrieved: "t", status: .absent, note: "n")])
        let b = try folder("new", source: "https://new.example.org/all", [there])
        XCTAssertEqual(try JournalCatalogCheck(folders: [a, b]).unfinished.map(\.url), [there.url])
        try b.write([read(there, [article("x", doi: "10.9999/1")])])
        XCTAssertTrue(try JournalCatalogCheck(folders: [a, b]).complete)
    }

    // spectra-scenario: journal-catalog / Two entries have the same number / The volumes were numbered anew
    func testTheVolumesWereNumberedAnew() throws {
        let series = ["1936", "2001"].map { JournalIssue(year: $0, volume: "1", label: "Issue 1 March", url: "https://journal.example.org/\($0)/1/1") }
        let f = try folder("series", series, [read(series[0], [article("x", doi: "10.9999/1")])])
        XCTAssertEqual(try JournalCatalogCheck(folders: [f]).unfinished.map(\.url), [series[1].url])
        XCTAssertThrowsError(try f.mark(.noArticles, year: nil, volume: "1", label: "Issue 1 March", note: "n", at: "t"), "兩項都符合時要給年")
        XCTAssertEqual(try f.mark(.noArticles, year: "2001", volume: "1", label: "Issue 1 March", note: "n", at: "t").url, series[1].url)
        for year in ["1936", "2001"] { XCTAssertEqual(try f.mark(.absent, year: year, volume: "1", label: "Issue 2 June", note: "n", at: "t").year, year) }
        XCTAssertEqual(try f.list()?.issues.count, 4)
        XCTAssertEqual(try f.progress().count, 4)
    }

    // spectra-scenario: journal-catalog / A page prints what it should not / One DOI twice in one issue
    func testOneDOITwiceInOneIssue() throws {
        let check = try JournalCatalogCheck(folders: [folder("twice", [issue90(1)], [read(issue90(1), [article("one", pages: "1-2", doi: "10.9999/1"), article("other", pages: "3-4", doi: "10.9999/1")])])])
        XCTAssertEqual(check.sameDOITwice.map(\.title), ["other"])
        XCTAssertEqual(check.articles, 2)
        XCTAssertEqual(check.contradictions, [])
    }

    // spectra-scenario: journal-catalog / A page prints what it should not / A page number with nineteen digits
    func testAPageNumberWithNineteenDigits() throws {
        let check = try JournalCatalogCheck(folders: [folder("digits", [issue90(1)], [read(issue90(1), [article("one", pages: "9223372036854775807", doi: "10.9999/1"), article("two", pages: "5-6", doi: "10.9999/2")])])])
        XCTAssertTrue(check.complete)
        XCTAssertEqual(check.pagesDoNotJoin, [])
    }

    func testWhichTitlesHoldTheSourceOfAFormula() {
        for title in [#"The \alpha case"#, #"Estimating \Sigma"#, "The $x_{ij}$ model", "On l_{z}"] { XCTAssertTrue(JournalCatalogCheck.holdsFormulaSource(title), title) }
        for title in [#"Chapman & Hall\CRC"#, "A book. $39.95. Another. $12.00", "Plain", "snake_case"] { XCTAssertFalse(JournalCatalogCheck.holdsFormulaSource(title), title) }
    }

    /// 鎖不住和別人正在用是兩回事。
    func testALockThatCannotBeMadeIsNotAnotherRun() throws {
        let f = try folder("lock", [issue90(1)])
        XCTAssertEqual(mkfifo(f.path + "/.lock", 0o600), 0)
        XCTAssertThrowsError(try f.lock()) { XCTAssertTrue("\($0)".contains("cannot lock the folder"), "\($0)") }
    }

    // spectra-scenario: journal-catalog / A person judges an issue / Articles that were read are not erased
    func testArticlesThatWereReadAreNotErased() throws {
        let f = try folder("mark", [issue90(1), issue90(2)], [read(issue90(1), [article("x", doi: "10.9999/1")])])
        let before = try f.progress()
        for judgement in JournalFolder.Judgement.allCases { XCTAssertThrowsError(try f.mark(judgement, year: "2025", volume: "90", label: issue90(1).label, note: "n", at: "t"), judgement.rawValue) }
        XCTAssertThrowsError(try f.mark(.wrongHeading, year: nil, volume: "90", label: issue90(2).label, note: "n", at: "t"), "沒有讀過的期別沒有標題可以說是錯的")
        XCTAssertEqual(try f.progress(), before)
    }

    // spectra-scenario: journal-catalog / A person judges an issue / The label is shorter than on the list
    func testTheLabelIsShorterThanOnTheList() throws {
        let f = try folder("short", [issue90(1)])
        XCTAssertThrowsError(try f.mark(.absent, year: "2025", volume: "90", label: "Issue 1", note: "n", at: "t")) { XCTAssertTrue("\($0)".contains("Issue 1 March 2025"), "\($0)") }
        XCTAssertEqual(try f.list()?.issues, [issue90(1)])
    }

    /// 進度檔壞了：什麼都不改。
    func testABrokenProgressFileStopsAMarkBeforeItWrites() throws {
        let f = try folder("broken", [issue90(1)])
        try "{\"url\":".write(toFile: f.progressFile, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try f.mark(.absent, year: "1942", volume: "7", label: "Issue 9", note: "n", at: "t"))
        XCTAssertEqual(try f.list()?.issues, [issue90(1)])
    }

    /// 網站那一頁不再列、也確實連不到的期別，可以記成不存在。
    func testAnIssueThatIsNotShownAnyMoreCanBeMarkedAbsent() throws {
        var gone = issue90(1)
        gone.notShown = true
        let f = try folder("notshown", [gone])
        XCTAssertEqual(try f.mark(.absent, year: nil, volume: "90", label: gone.label, note: "n", at: "t").status, .absent)
        XCTAssertTrue(try JournalCatalogCheck(folders: [f]).complete)
        XCTAssertEqual(JournalFolder.merge(found: [issue90(1)], into: try f.list(), progress: try f.progress()).progress, [], "網站又列出來，就要重讀")
    }

    func testAnIssueThatTheListNoLongerHasIsNamed() throws {
        let f = try folder("gone", [issue90(1)], [read(issue90(1), []), read(issue90(2), [])])
        XCTAssertEqual(try JournalCatalogCheck(folders: [f]).notOnTheList, ["2025 v90 Issue 2 April 2025"])
    }

    /// 每一個字都要相同，只有期號在前在後、標點、大小寫與連字號的種類不算。
    func testWhichEntriesAreTheSameIssue() {
        func id(_ label: String) -> String { JournalCatalogCheck.identity(JournalIssue(year: "", volume: "12", label: label, url: "")) }
        XCTAssertEqual(id("Issue 4 December 2024"), id("December 2024, issue 4"))
        XCTAssertEqual(id("Issue 4 (Part 1)"), id("issue 4, Part 1"))
        for (a, b) in [("No. 2", "No. 2 June"), ("No. 2", "Issue 2"), ("Issue 1 Spring", "Issue 1 Fall"), ("Issue 1 Part 2", "Issue 2 Part 1"), ("Issue 4 Part 1 Section 2", "Issue 4 Part 2 Section 1"), ("Issue 4 (Part One)", "Issue 4 (Part Two)"), ("Issue 4 (Supp. 1)", "Issue 4 (Supp. 2)"),
                       ("Issue 4 (Part 1 of 2)", "Issue 4 (Part 2 of 2)"), ("Issue 3 (Part 1: Theory)", "Issue 3 (Part 2: Applications)"), ("Issue 2 (Special Issue on Forecasting) June 2022", "June 2022, issue 2")] {
            XCTAssertNotEqual(id(a), id(b), "\(a)／\(b)")
        }
        XCTAssertNotEqual(id("Issue 1-2"), id("Issue 1"))
        XCTAssertNotEqual(id("Issue S1"), id("Issue 1"))
        XCTAssertNotEqual(id("Spring"), id("Autumn"))
        XCTAssertNotEqual(id("Issue 4 Part 1 December 1968"), id("December 1968, issue 4 Part 2"))
        XCTAssertNotEqual(id("Issue 1A"), id("Issue 1B"))
        XCTAssertNotEqual(id("Issue 4 Supplement"), id("Issue 4"))
        for hyphen in ["\u{2010}", "\u{2011}", "\u{2013}", "\u{2014}", "\u{2212}"] { XCTAssertEqual(id("Issue 1\(hyphen)2 March 2022"), id("March 2022, issue 1-2")) }
        func number(_ label: String) -> String? { JournalCatalogCheck.parts(JournalIssue(year: "", volume: "12", label: label, url: "")).number?.value }
        XCTAssertEqual([number("(The No. 5 (B) Effect) Issue 4"), number("Issue 4 (No. 5)"), number("No. 5"), number("Supplement")], ["4", "4", "5", nil], "期號先在括號外面找")
        XCTAssertEqual(["Issues 3-4", "Numbers 3-4", "Nos. 3-4", "Number 3", "Nr. 3", "(The (No. 5) Effect) (No. 6) Issue 4"].map(number), ["3-4", "3-4", "3-4", "3", "3", "4"])
    }

    /// 人少寫的字：月份、季節、括號裡的名稱可以省；兩邊都寫了而不同，就是兩期。
    func testWhatAPersonMayHaveLeftOut() {
        func may(_ written: String, _ listed: String) -> Bool { JournalCatalogCheck.mayBe(JournalIssue(year: "1968", volume: "33", label: written, url: ""), JournalIssue(year: "1968", volume: "33", label: listed, url: "")) }
        for (a, b) in [("Issue 4", "Issue 4 December 1968"), ("No. 4", "Issue 4 Dec 1968"), ("Issue 4", "Issue 4 (Part One)"), ("Issue 4 (A Name)", "Issue 4"), ("Supplement", "Supplement"), ("Summer Supplement", "Supplement"),
                       ("Spring", "Spring 1968"), ("Issue 4 Sept", "Issue 4 September")] { XCTAssertTrue(may(a, b), "\(a)／\(b)") }
        for (a, b) in [("Issue 4", "Issue 3"), ("Issue 4 (Pt. 2)", "Issue 4 (Pt. 1)"), ("Issue 4 (Supp. 2)", "Issue 4 (Supp. 1)"), ("Summer Supplement", "Winter Supplement"), ("Spring", "Supplement"), ("Spring", "Fall"), ("Issue 1 Spring", "Issue 1 Fall"),
                       ("Supplement", "Issue 4 Supplement"), ("Marginal Notes", "March Notes")] { XCTAssertFalse(may(a, b), "\(a)／\(b)") }
    }

    // spectra-scenario: journal-catalog / The journal changed its publisher / A special issue has parentheses inside its name
    func testASpecialIssueHasParenthesesInsideItsName() throws {
        let long = JournalIssue(year: "2022", volume: "87", label: "Issue 4 (Measures in the (PROMIS®) Initiative) December 2022", url: "https://old.example.com/87/4")
        let short = JournalIssue(year: "2022", volume: "87", label: "Issue 4 December 2022", url: "https://new.example.org/87/4")
        let a = try folder("long", source: "https://old.example.com/all", [long], [read(long, [article("x", doi: "10.9999/1")])])
        let b = try folder("short", source: "https://new.example.org/all", [short])
        XCTAssertEqual(try JournalCatalogCheck(folders: [a, b]).unfinished.map(\.url), [short.url], "寫法不同：要讀")
        // 兩個網站的文章網址不同，DOI 相同
        try a.write([read(long, [article("x", doi: "10.9999/Ab")])])
        try b.write([read(short, [article("on the new website", doi: "10.9999/aB"), article("new", doi: "10.9999/2")])])
        let check = try JournalCatalogCheck(folders: [a, b])
        try a.write([read(long, [article("x", doi: "10.9999/1")])])
        XCTAssertEqual(check.contradictions, [])
        XCTAssertEqual([check.issues, check.articles], [1, 2])
        XCTAssertEqual(check.onTwoWebsites, ["2022 v87 \(long.label) | 2022 v87 \(short.label)"])
        XCTAssertEqual(check.listedTwice, [])
        // 文章不是一邊全在另一邊裡：不併，同一個 DOI 照樣列成矛盾
        try b.write([read(short, [article("other", doi: "10.9999/3")])])
        XCTAssertEqual(try JournalCatalogCheck(folders: [a, b]).issues, 2)
        try a.write([read(long, [article("x", doi: "10.9999/1"), article("own", doi: "10.9999/4")])])
        try b.write([read(short, [article("on the new website", doi: "10.9999/1"), article("new", doi: "10.9999/2")])])
        let apart = try JournalCatalogCheck(folders: [a, b])
        XCTAssertEqual([apart.issues, apart.onTwoWebsites.count], [2, 0])
        XCTAssertEqual(apart.contradictions.map(\.doi), ["10.9999/1"])
        // 沒有讀完的那一行（人手改過的檔）不因為文章相同就算讀完
        try b.write([JournalProgressLine(issue: short, retrieved: "t", status: .mismatch, articles: [article("x", doi: "10.9999/1")])])
        XCTAssertEqual(try JournalCatalogCheck(folders: [a, b]).unfinished.map(\.url), [short.url])
        try a.write([read(long, [article("x", doi: "10.9999/1")])])
        // 期號不同，文章卻相同：有一期讀到別期的頁面
        let third = JournalIssue(year: "2022", volume: "87", label: "Issue 3 September 2022", url: "https://new.example.org/87/3")
        let c = try folder("third", source: "https://new.example.org/all", [third], [read(third, [article("x", doi: "10.9999/1")])])
        XCTAssertEqual(try JournalCatalogCheck(folders: [a, c]).contradictions.map(\.doi), ["10.9999/1"])
    }

    // spectra-scenario: journal-catalog / The journal changed its publisher / An article that only one of two parts has
    func testAnArticleThatOnlyOneOfTwoPartsHas() throws {
        let one = JournalIssue(year: "1968", volume: "33", label: "Issue 4 (Part 1)", url: "https://old.example.com/33/4-1"), two = JournalIssue(year: "1968", volume: "33", label: "Issue 4 (Part 2)", url: "https://new.example.org/33/4-2")
        // 兩個 Part 都印同一篇編者的話；第一個 Part 另外有一篇沒有 DOI
        let a = try folder("one", source: "https://old.example.com/all", [one], [read(one, [article("Editorial", doi: "10.9999/e"), article("without a DOI", doi: nil)])])
        let b = try folder("two", source: "https://new.example.org/all", [two], [read(two, [article("Editorial", doi: "10.9999/E"), article("another", doi: "10.9999/2")])])
        let check = try JournalCatalogCheck(folders: [a, b])
        XCTAssertEqual([check.issues, check.onTwoWebsites.count, check.articles], [2, 0, 4])
        XCTAssertEqual(check.contradictions.map(\.issues), [["1968 v33 Issue 4 (Part 1)", "1968 v33 Issue 4 (Part 2)"]])
    }

    // spectra-scenario: journal-catalog / The journal changed its publisher / One website has two parts and the other has one issue
    func testOneWebsiteHasTwoPartsAndTheOtherHasOneIssue() throws {
        let parts = [1, 2].map { JournalIssue(year: "1968", volume: "33", label: "Issue 4 (Part \($0))", url: "https://old.example.com/33/4-\($0)") }
        let whole = JournalIssue(year: "1968", volume: "33", label: "Issue 4", url: "https://new.example.org/33/4")
        func lines(_ second: String) -> [JournalProgressLine] { [read(parts[0], [article("x", doi: "10.9999/1")]), read(parts[1], [article("y", doi: second)])] }
        let a = try folder("parts", source: "https://old.example.com/all", parts, lines("10.9999/2"))
        let b = try folder("whole", source: "https://new.example.org/all", [whole], [read(whole, [article("x on the new website", doi: "10.9999/1"), article("y on the new website", doi: "10.9999/2")])])
        for folders in [[a, b], [b, a]] { XCTAssertEqual(try JournalCatalogCheck(folders: folders).contradictions, []) }
        // 第二個 Part 其實讀到第一個 Part 的頁面：矛盾照列，而且寫出那兩項
        try a.write(lines("10.9999/1"))
        for folders in [[a, b], [b, a]] { XCTAssertEqual(try JournalCatalogCheck(folders: folders).contradictions.map { Set($0.issues) }, [Set(parts.map(JournalCatalogCheck.name))]) }
    }

    // spectra-scenario: journal-catalog / The journal changed its publisher / No articles on one website and not read on the other
    func testNoArticlesOnOneWebsiteAndNotReadOnTheOther() throws {
        let old = JournalIssue(year: "1968", volume: "33", label: "Issue 4 December 1968", url: "https://old.example.com/33/4"), new = JournalIssue(year: "1968", volume: "33", label: "Issue 4 December 1968", url: "https://new.example.org/33/4")
        let a = try folder("old", source: "https://old.example.com/all", [old], [JournalProgressLine(issue: old, retrieved: "t", status: .read, note: "the page of this website has only the cover")])
        let b = try folder("new", source: "https://new.example.org/all", [new])
        let check = try JournalCatalogCheck(folders: [a, b])
        XCTAssertEqual(check.unfinished.map(\.url), [new.url])
        XCTAssertTrue(check.lines().contains { $0.contains("2 issues") || $0.contains("the page of this website has only the cover") }, check.lines().joined(separator: "\n"))
        XCTAssertTrue(check.lines().contains("no article, on a person's word: look at the note: 1"), check.lines().joined(separator: "\n"))
    }

    // spectra-scenario: journal-catalog / The journal changed its publisher / A supplement on two websites
    func testASupplementOnTwoWebsites() throws {
        let old = JournalIssue(year: "1968", volume: "33", label: "Supplement", url: "https://old.example.com/33/s"), new = JournalIssue(year: "1968", volume: "33", label: "Supplement", url: "https://new.example.org/33/s")
        let a = try folder("old", source: "https://old.example.com/all", [old], [read(old, [article("x", doi: "10.9999/1")])]), b = try folder("new", source: "https://new.example.org/all", [new])
        XCTAssertEqual(try JournalCatalogCheck(folders: [a, b]).unfinished.map(\.url), [new.url], "一卷可以有好幾個 Supplement")
        try b.write([read(new, [article("x on the new website", doi: "10.9999/1")])])
        XCTAssertEqual(try JournalCatalogCheck(folders: [a, b]).onTwoWebsites, ["1968 v33 Supplement"])
        XCTAssertEqual(try JournalCatalogCheck(folders: [a, b]).issues, 1)
    }

    /// 沒有 DOI 的期別，以文章的網址認。
    func testAnIssueWithoutDOIsIsKnownByItsAddresses() throws {
        let old = JournalIssue(year: "1968", volume: "33", label: "Supplement", url: "https://journal.example.org/33/s1", notShown: true), new = JournalIssue(year: "1968", volume: "33", label: "Supplement", url: "https://journal.example.org/33/s3")
        let f = try folder("moved", [new, old], [read(old, [article("x", doi: nil)]), read(new, [article("x", doi: nil)])])
        let check = try JournalCatalogCheck(folders: [f])
        XCTAssertEqual([check.issues, check.articles], [1, 1])
        XCTAssertEqual(check.listedTwice, ["1968 v33 Supplement \(new.url) | 1968 v33 Supplement \(old.url)"])
        XCTAssertEqual(check.onTwoWebsites, [])
        // 兩項網站現在都列著：不併
        var both = old
        both.notShown = nil
        try f.write(JournalIssueList(source: "https://journal.example.org/all", retrieved: "t", issues: [new, both]))
        XCTAssertEqual(try JournalCatalogCheck(folders: [f]).issues, 2)
    }

    // spectra-scenario: journal-catalog / The journal changed its publisher / Two parts in parentheses on two websites
    func testTwoPartsInParenthesesOnTwoWebsites() throws {
        for (k, names) in [["Part 1", "Part 2"], ["Part One", "Part Two"], ["Pt. 1", "Pt. 2"], ["Supp. 1", "Supp. 2"], ["Part 1 of 2", "Part 2 of 2"], ["Part 1: Theory", "Part 2: Applications"]].enumerated() {
            let parts = names.enumerated().map { JournalIssue(year: "1968", volume: "33", label: "Issue 4 (\($1))", url: "https://journal.example.org/33/4-\($0)") }
            let a = try folder("part1-\(k)", [parts[0]], [read(parts[0], [article("x", doi: "10.9999/1")])]), b = try folder("part2-\(k)", [parts[1]])
            XCTAssertEqual(try JournalCatalogCheck(folders: [a, b]).unfinished.map(\.url), [parts[1].url], names[0])
        }
    }

    /// 兩個網站、同一批期別、各自的寫法（月份、次序、巢狀的專刊名稱、`Part` 的各種寫法、連字號），有的期別只在一個網站上。只讀了第一個網站時，
    /// 第二個網站上算完成的，每一個字都和第一個網站的同一期相同；兩邊都讀完之後，兩邊都有的恰好配成一對，沒有假的矛盾。從 `check` 進去。
    func testTwoWritingsOfTheSameIssuesArePaired() throws {
        let months = ["March", "June", "September", "December"], words = ["Measures", "of", "the", "PROMIS®", "Initiative", "Item 2", "Part of a Series", "No. 5", "May"]
        for seed in 1...200 as ClosedRange<UInt64> {
            var random = SeededNumbers(seed)
            func name(_ depth: Int) -> String {
                "(" + (0..<Int.random(in: 1...3, using: &random)).map { _ in depth > 0 && Int.random(in: 0..<3, using: &random) == 0 ? name(depth - 1) : words.randomElement(using: &random)! }.joined(separator: " ") + ")"
            }
            func label(_ k: Int, _ part: String) -> String {
                let hyphen = ["-", "\u{2010}", "\u{2011}", "\u{2013}", "\u{2212}"].randomElement(using: &random)!
                let number = k == 3 ? "3\(hyphen)4" : "\(k)", when = months[k - 1] + " 2022", special = Bool.random(using: &random) ? " " + name(2) : ""
                let plain = "\(["Issue", "Issue", "Issue", "No."].randomElement(using: &random)!) \(number)"
                let more = part.isEmpty ? "" : Bool.random(using: &random) ? " \(part)" : " (\(part))"
                return Bool.random(using: &random) ? "\(plain)\(more)\(special) \(when)" : "\(when), \(plain)\(special)\(more)"
            }
            let forms = [["Part 1", "Part 2"], ["Part One", "Part Two"], ["Supp. 1", "Supp. 2"], ["Part 1 of 2", "Part 2 of 2"], ["Part 1: Theory", "Part 2: Practice"]]
            let all = (1...3).flatMap { k in Int.random(in: 0..<2, using: &random) == 0 ? forms.randomElement(using: &random)!.map { (k, $0) } : [(k, "")] }
            let on = all.map { _ in [[0, 1], [0], [1]].randomElement(using: &random)! }
            // 每個網站上的期別：第幾個（誰是誰由這裡記，不用程式的判法）與它的寫法
            let sites = [0, 1].map { s in all.indices.filter { on[$0].contains(s) }.map { (id: $0, issue: JournalIssue(year: "2022", volume: "87", label: label(all[$0].0, all[$0].1), url: "https://s\(s).example.org/\($0)")) } }
            let why = "seed \(seed): \(sites.map { $0.map { "\($0.id) \($0.issue.label)" } })"
            let lines = sites.map { $0.map { read($0.issue, [article("t", doi: "10.9999/\($0.id)")]) } }
            let a = try folder("a\(seed)", sites[0].map(\.issue), lines[0]), b = try folder("b\(seed)", sites[1].map(\.issue))
            let open = Set(try JournalCatalogCheck(folders: [a, b]).unfinished.map(\.url))
            XCTAssertTrue(open.isSubset(of: sites[1].map(\.issue.url)), why)
            // 同一期的兩個寫法，字（不看次序與標點）有沒有差
            func letters(_ i: JournalIssue) -> [String] { i.label.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).sorted() }
            for other in sites[1] where !open.contains(other.issue.url) { XCTAssertEqual(sites[0].first { $0.id == other.id }.map { letters($0.issue) }, letters(other.issue), why) }
            try b.write(lines[1])
            let both = try JournalCatalogCheck(folders: [a, b])
            XCTAssertEqual([both.contradictions.count, both.articles, both.issues, both.onTwoWebsites.count, both.unfinished.count], [0, all.count, all.count, on.filter { $0.count == 2 }.count, 0], why)
        }
    }

    /// 頁碼的連字號有好幾種字元，都比得起來。
    func testPagesWithOtherHyphensAreCompared() throws {
        for hyphen in ["\u{2010}", "\u{2011}", "\u{2012}", "\u{2212}"] {
            let f = try folder("hyphen\(hyphen.unicodeScalars.first!.value)", [issue90(1)], [read(issue90(1), [article("one", pages: "1\(hyphen)10", doi: "10.9999/1"), article("two", pages: "40\(hyphen)50", doi: "10.9999/2")])])
            XCTAssertEqual(try JournalCatalogCheck(folders: [f]).pagesDoNotJoin.count, 1, hyphen)
        }
    }

    // spectra-scenario: journal-catalog / A person judges an issue / The label leaves out the part
    func testTheLabelLeavesOutThePart() throws {
        let part = JournalIssue(year: "1968", volume: "33", label: "Issue 4 Part 1 December 1968", url: "https://journal.example.org/33/4-1")
        let f = try folder("part", [part])
        XCTAssertThrowsError(try f.mark(.absent, year: "1968", volume: "33", label: "Issue 4", note: "n", at: "t")) { XCTAssertTrue("\($0)".contains(part.label), "\($0)") }
        XCTAssertEqual(try f.list()?.issues, [part])
        XCTAssertEqual(try f.mark(.absent, year: "1968", volume: "33", label: "Issue 4 Part 2", note: "n", at: "t").status, .absent, "另一部分可以記")
    }

    // spectra-scenario: journal-catalog / A person judges an issue / A season is added to a label without a number
    func testASeasonIsAddedToALabelWithoutANumber() throws {
        let there = JournalIssue(year: "1968", volume: "33", label: "Supplement", url: "https://journal.example.org/33/s")
        let f = try folder("season", [there])
        XCTAssertThrowsError(try f.mark(.absent, year: "1968", volume: "33", label: "Summer Supplement", note: "n", at: "t"))
        XCTAssertEqual(try f.list()?.issues, [there])
    }

    // spectra-scenario: journal-catalog / A person judges an issue / The label is only a month
    func testTheLabelIsOnlyAMonth() throws {
        let there = ["Supplement", "June 1968 Supplement"].enumerated().map { JournalIssue(year: "1968", volume: "33", label: $1, url: "https://journal.example.org/33/s\($0)") }
        let f = try folder("month", there)
        XCTAssertThrowsError(try f.mark(.absent, year: "1968", volume: "33", label: "June", note: "n", at: "t")) { XCTAssertTrue("\($0)".contains(there[1].label), "\($0)") }
        XCTAssertEqual(try f.list()?.issues, there)
        _ = try f.mark(.absent, year: "1968", volume: "33", label: "March", note: "n", at: "t")
        XCTAssertEqual(try f.list()?.issues.map(\.label), there.map(\.label) + ["March"])
    }

    // spectra-scenario: journal-catalog / A person judges an issue / Two entries with the same year, volume and label
    func testTwoEntriesAreToldApartByTheirAddress() throws {
        let new = JournalIssue(year: "1968", volume: "33", label: "Supplement", url: "https://journal.example.org/33/s3"), old = JournalIssue(year: "1968", volume: "33", label: "Supplement", url: "https://journal.example.org/33/s1", notShown: true)
        let f = try folder("same", [new, old], [read(new, [article("x", doi: "10.9999/1")])])
        XCTAssertThrowsError(try f.mark(.absent, year: "1968", volume: "33", label: "Supplement", note: "n", at: "t")) {
            XCTAssertTrue("\($0)".contains("--url-file") && "\($0)".contains(new.url) && "\($0)".contains(old.url) && !"\($0)".contains("--year"), "\($0)")
        }
        XCTAssertThrowsError(try f.mark(.absent, year: "1968", volume: "33", label: "Supplement", url: "https://journal.example.org/33/s9", note: "n", at: "t"), "沒有這個網址的不會加進去")
        XCTAssertThrowsError(try f.mark(.absent, year: "1968", volume: "33", label: "Issue 4", url: "https://journal.example.org/33/4", note: "n", at: "t"), "給了網址就是指清單上的一項")
        XCTAssertEqual(try f.list()?.issues.count, 2)
        XCTAssertEqual(try f.mark(.absent, year: "1968", volume: "33", label: "Supplement", url: old.url, note: "now at s3", at: "t").url, old.url)
        XCTAssertTrue(try JournalCatalogCheck(folders: [f]).complete)
    }

    // spectra-scenario: journal-catalog / A person judges an issue / A file cannot be written
    func testAFileCannotBeWritten() throws {
        for name in ["progress.ndjson", "issues.json"] {
            let f = try folder("link \(name)", [issue90(1)]), elsewhere = base.appendingPathComponent("elsewhere \(name)").path
            try FileManager.default.moveItem(atPath: f.path + "/" + name, toPath: elsewhere)
            try FileManager.default.createSymbolicLink(atPath: f.path + "/" + name, withDestinationPath: elsewhere)
            XCTAssertThrowsError(try f.mark(.absent, year: "1947", volume: "12", label: "Issue 3", note: "n", at: "t"), name)
            XCTAssertEqual(try f.list()?.issues, [issue90(1)], name)
            XCTAssertEqual(try f.progress(), [], name)
        }
    }

    /// 頁碼前的字母不同就不比。
    func testPagesWithAnotherLetterAreNotCompared() throws {
        let f = try folder("letters", [issue90(1)], [read(issue90(1), [article("one", pages: "1-11", doi: "10.9999/1"), article("two", pages: "S12-S20", doi: "10.9999/2"), article("three", pages: "S30-S40", doi: "10.9999/3")])])
        XCTAssertEqual(try JournalCatalogCheck(folders: [f]).pagesDoNotJoin.map(\.before), ["three"])
    }

    // spectra-scenario: journal-catalog / A person judges an issue / An issue without an address has no page to look at
    func testAnIssueWithoutAnAddressHasNoPageToLookAt() throws {
        let f = try folder("noaddress", [issue90(1)])
        let line = try f.mark(.absent, year: "2025", volume: "90", label: "Issue 2", note: "n", at: "t")
        XCTAssertThrowsError(try f.mark(.noArticles, year: "2025", volume: "90", label: "Issue 2", note: "n", at: "t"))
        XCTAssertEqual(try f.progress(), [line])
    }

    /// 一期只有一篇：欄位可能是頁面別處的，列出來給人看。
    func testTheOnlyArticleOfAnIssueIsListed() throws {
        let f = try folder("only", [issue90(1), issue90(2)], [read(issue90(1), [article("alone", doi: "10.9999/1")]), read(issue90(2), [article("one", pages: "1-2", doi: "10.9999/2"), article("two", pages: "3-4", doi: "10.9999/3")])])
        let check = try JournalCatalogCheck(folders: [f])
        XCTAssertEqual(check.onlyArticle.map(\.title), ["alone"])
        XCTAssertTrue(check.complete)
    }
}
