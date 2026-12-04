import XCTest
import Foundation

/// #854：arXiv 預印本查正式發表的版本。程序是模型照著執行的文字（`akashic-bootstrap` 的 `references/work-sources.md`，
/// 兩個 SKILL.md 寫入口與摘要），這裡只釘住可以機械檢查的事：三份文字對同一條規則說同一句話、被取代的說法不在、
/// arXiv 編號的形狀正則收與拒的樣本。照字面做會不會得到驗收條件寫的結果，要實跑（#856）。
final class ArxivPublishedVersionProseTests: XCTestCase {
    private func file(_ relative: String) throws -> String {
        var dir = URL(fileURLWithPath: #filePath)
        for _ in 0..<10 {
            dir.deleteLastPathComponent()
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("Package.swift").path) {
                return try String(contentsOf: dir.appendingPathComponent(relative), encoding: .utf8)
            }
        }
        throw XCTSkip("找不到 repo root")
    }

    private func procedure() throws -> String {
        let text = try file("plugin/skills/akashic-bootstrap/references/work-sources.md")
        let section = SkillText.section(text, "## arXiv 預印本：查正式發表的版本")
        XCTAssertFalse(section.isEmpty, "work-sources.md 沒有〈arXiv 預印本：查正式發表的版本〉一節")
        return section
    }

    private func bootstrap() throws -> String { try file("plugin/skills/akashic-bootstrap/SKILL.md") }
    private func fetch() throws -> String { try file("plugin/skills/akashic-fetch-fulltext/SKILL.md") }

    private func assertContains(_ text: String, _ needles: [String], _ place: String,
                                file: StaticString = #filePath, line: UInt = #line) {
        for needle in needles {
            XCTAssertTrue(text.contains(needle), "\(place) 缺：\(needle)", file: file, line: line)
        }
    }

    // spec-example: arxiv-published-version / Triggers are listed in the procedure and both skills
    /// #854 第 3 輪 verify 列 1：每個觸發條件在觸發條件表自己那一列比，封閉列舉句與正式版排除各在自己那一段比，
    /// 不讓表外的同一個詞替它過關。
    func testTriggersAreListedInTheProcedureAndBothSkills() throws {
        let procedure = try procedure()
        let rows: [(String, [String])] = [("| 1 |", ["`fields.eprinttype`", "`arxiv`"]), ("| 2 |", ["`10.48550/arXiv.`"]),
                                          ("| 3 |", ["`arxiv.org`"]), ("| 4 |", ["版本戳記"])]
        for (prefix, needles) in rows {
            let row = try XCTUnwrap(SkillText.line(in: procedure, startingWith: prefix), "觸發條件表沒有 \(prefix) 那一列")
            assertContains(row, needles, "觸發條件 \(prefix)")
        }
        let closed = try XCTUnwrap(SkillText.paragraph(in: procedure, startingWith: "這是封閉列舉，只有這四個"), "沒有觸發條件的封閉列舉句")
        assertContains(closed, ["不得依性質相似類推第五個"], "觸發條件的封閉列舉句")
        let exclusion = try XCTUnwrap(SkillText.paragraph(in: procedure, startingWith: "**條目本身已是正式版時不查**"), "沒有正式版排除那一段")
        assertContains(exclusion, ["`periodical-article`", "不以 `10.48550/` 開頭的 DOI"], "正式版排除那一段")
        assertContains(try bootstrap(), ["〈arXiv 預印本：查正式發表的版本〉"], "akashic-bootstrap/SKILL.md")
        assertContains(try fetch(), ["〈arXiv 預印本：查正式發表的版本〉"], "akashic-fetch-fulltext/SKILL.md")
    }

    // spec-example: arxiv-published-version / A stamp on an unconfirmed file does not drive the lookup
    /// #854 第 2 輪 verify 列 4：戳記只判斷是不是預印本；戳記上的編號只有在檔已確認是這一篇時才用，
    /// 觸發條件表、取號那一段與 fetch-fulltext 第 6 步三處說同一句。
    func testAStampOnAnUnconfirmedFileDoesNotDriveTheLookup() throws {
        let procedure = try procedure()
        let rule = "戳記上的編號只有在這份檔已確認是這一篇時才拿來查：讀過首頁、首頁標題與條目標題相符"
        let triggerRow = try XCTUnwrap(SkillText.line(in: procedure, startingWith: "| 4 |"), "觸發條件表沒有第 4 列")
        assertContains(triggerRow, [rule, "「沒有被判為別篇」不算確認", "被判為別篇的檔不查"], "觸發條件第 4 列")
        let idParagraph = try XCTUnwrap(SkillText.paragraph(in: procedure, startingWith: "**取 arXiv 編號**"), "沒有〈取 arXiv 編號〉那一段")
        assertContains(idParagraph, [rule, "否則屬於「沒有查完」"], "取 arXiv 編號那一段")
        XCTAssertFalse(procedure.contains("條件 4 只有在條目三者都沒有時才用首頁戳記上的編號"), "取號那一段還留著未經確認就用戳記編號的說法")
        XCTAssertFalse(procedure.contains("查詢用的標題與第一作者一律取自條目"), "程序還說查詢的書目取自條目（改由第 0 步取自 DataCite）")
        assertContains(SkillText.section(try fetch(), "### 6. 連結回記錄"),
                       [rule, "「沒有被判為別篇」不算確認，確認不了時結局是「沒有查完」", "不查——那份檔可能是別篇"], "fetch-fulltext 第 6 步")
    }

    // spec-example: arxiv-published-version / The stamp confirmation states its reason without a frequency
    /// #854 第 3 輪 verify 列 9：一篇的觀察不寫成「通常」。
    func testTheStampConfirmationStatesItsReasonWithoutAFrequency() throws {
        let step = SkillText.section(try fetch(), "### 6. 連結回記錄")
        XCTAssertFalse(step.contains("預印本通常沒有期刊的 DOI 與卷期"), "第 6 步還以一篇的觀察寫成頻率")
        assertContains(step, ["那三條是確認正式版用的，預印本首頁不一定有期刊的 DOI 與卷期（#852 那一篇沒有）"], "fetch-fulltext 第 6 步")
    }

    // spec-example: arxiv-published-version / A late arXiv signal is looked up before the file is stored
    /// #854 第 3 輪 verify 列 10：取得檔之後才知道的訊號在存檔前補查，一篇只有一個結局；四處都取不到編號時有出口。
    func testALateArxivSignalIsLookedUpBeforeTheFileIsStored() throws {
        let late = try XCTUnwrap(SkillText.paragraph(in: SkillText.section(try fetch(), "### 6. 連結回記錄"),
                                                     startingWith: "**取得檔之後才知道的 arXiv 訊號"), "fetch-fulltext 第 6 步沒有補查那一段")
        assertContains(late, ["第 5 步存檔前", "落點網址在 `arxiv.org`", "確認過的戳記編號", "不重查", "一篇只回報一個結局", "被判為別篇的檔不提供查詢用的任何東西"],
                       "fetch-fulltext 的補查")
        let idParagraph = try XCTUnwrap(SkillText.paragraph(in: try procedure(), startingWith: "**取 arXiv 編號**"), "沒有〈取 arXiv 編號〉那一段")
        assertContains(idParagraph, ["四處都取不到編號時也屬於「沒有查完」"], "取 arXiv 編號那一段")
        let notFinished = try XCTUnwrap(SkillText.line(in: try procedure(), startingWith: "| 沒有查完 |"), "〈結局〉沒有「沒有查完」那一列")
        assertContains(notFinished, ["四處都取不到 arXiv 編號"], "〈結局〉的「沒有查完」")
        let when = try XCTUnwrap(SkillText.line(in: try bootstrap(), startingWith: "- **何時查**"), "akashic-bootstrap/SKILL.md 沒有何時查那一項")
        assertContains(when, ["條目沒有 arXiv 編號時，戳記上的編號只有在"], "akashic-bootstrap 的何時查")
    }

    // spec-example: arxiv-published-version / Step zero reads the preprint record from DataCite
    func testStepZeroReadsThePreprintRecordFromDataCite() throws {
        let stepZero = SkillText.section(try procedure(), "### 第 0 步：先取預印本自己的書目")
        assertContains(stepZero, ["`titles[0].title`", "`creators[0]`", "`dates[]`", "之後 Crossref 的查詢、入門條件與反向驗證都用它", "取不到時屬於「沒有查完」",
                                  "同一個回應裡的 `relatedIdentifiers` 就是來源 2"],
                       "程序的第 0 步")
        assertContains(SkillText.section(try fetch(), "### 1. 從 store 取書目"),
                       ["work-sources.md〈第 0 步：先取預印本自己的書目〉從 DataCite 取預印本自己的標題、第一作者與首次投稿日"], "fetch-fulltext 第 1 步")
        let bootstrapLine = try XCTUnwrap(SkillText.line(in: try bootstrap(), startingWith: "- **先取預印本自己的書目**"), "akashic-bootstrap/SKILL.md 沒有預印本書目那一項")
        assertContains(bootstrapLine, ["之後 Crossref 的查詢、入門條件與反向驗證都用它", "沒有查完"], "akashic-bootstrap 的預印本書目")
    }

    // spec-example: arxiv-published-version / A DataCite creator without a family name ends step zero
    /// #854 第 3 輪 verify 列 4。
    func testADataCiteCreatorWithoutAFamilyNameEndsStepZero() throws {
        let stepZero = SkillText.section(try procedure(), "### 第 0 步：先取預印本自己的書目")
        let failure = try XCTUnwrap(SkillText.paragraph(in: stepZero, startingWith: "取不到時屬於「沒有查完」"), "第 0 步沒有取不到那一段")
        assertContains(failure, ["`creators[0]` 沒有非空的 `familyName`", "不自己拆", "讀回的 DOI 與請求的不同"], "第 0 步取不到的條件")
        let bootstrapLine = try XCTUnwrap(SkillText.line(in: try bootstrap(), startingWith: "- **先取預印本自己的書目**"), "akashic-bootstrap/SKILL.md 沒有預印本書目那一項")
        assertContains(bootstrapLine, ["第一作者沒有姓"], "akashic-bootstrap 的預印本書目")
    }

    // spec-example: arxiv-published-version / A title mismatch at step zero is held for review
    /// #854 第 3 輪 verify 列 3（協調者取的預設，待使用者確認）：條目標題與 DataCite 標題對不上時不停下。
    func testATitleMismatchAtStepZeroIsHeldForReview() throws {
        let stepZero = SkillText.section(try procedure(), "### 第 0 步：先取預印本自己的書目")
        XCTAssertFalse(stepZero.contains("或條目自己有標題而與 DataCite 的標題相似度不到 0.92（編號可能指到別篇）"), "第 0 步還把標題對不上當成取不到")
        let mismatch = try XCTUnwrap(SkillText.paragraph(in: stepZero, startingWith: "**條目自己的標題與 DataCite 的標題對不上時不停下**"), "第 0 步沒有標題對不上那一段")
        assertContains(mismatch, ["照〈判定門檻〉正規化", "照常查三個來源", "待人工判定：條目標題與 DataCite 標題不一致", "印出兩個標題", "不直接寫"], "第 0 步的標題比對")
        let bootstrapLine = try XCTUnwrap(SkillText.line(in: try bootstrap(), startingWith: "- **先取預印本自己的書目**"), "akashic-bootstrap/SKILL.md 沒有預印本書目那一項")
        assertContains(bootstrapLine, ["照常查", "待人工判定", "兩個標題", "不直接寫"], "akashic-bootstrap 的預印本書目")
        let picked = try XCTUnwrap(SkillText.line(in: try procedure(), startingWith: "- **查出來的**"), "〈乾跑的分類〉沒有「查出來的」那一條")
        assertContains(picked, ["第 0 步標了「待人工判定：條目標題與 DataCite 標題不一致」的條目不在此列"], "乾跑分類的「查出來的」")
        let step7 = try XCTUnwrap(SkillText.line(in: SkillText.section(try fetch(), "### 7. 回報"), containing: "正式版查詢結局"), "fetch-fulltext 第 7 步沒有列結局")
        assertContains(step7, ["印出兩個標題"], "fetch-fulltext 第 7 步")
    }

    // spec-example: arxiv-published-version / Both skills name the step by its section title
    /// #854 第 3 輪 verify 列 6：兩個 SKILL.md 自己也有第 0 步，不單寫「第 0 步」。
    func testBothSkillsNameTheStepByItsSectionTitle() throws {
        XCTAssertNil(SkillText.line(in: try bootstrap(), startingWith: "- **第 0 步**"), "akashic-bootstrap/SKILL.md 還單寫「第 0 步」")
        let fetch = try fetch()
        for retired in ["查詢的書目取自第 0 步（DataCite）", "（第 0 步從 DataCite 取"] {
            XCTAssertFalse(fetch.contains(retired), "fetch-fulltext 還單寫「第 0 步」：\(retired)")
        }
        assertContains(SkillText.section(fetch, "### 6. 連結回記錄"), ["work-sources.md〈第 0 步：先取預印本自己的書目〉"], "fetch-fulltext 第 6 步")
        let bootstrapLine = try XCTUnwrap(SkillText.line(in: try bootstrap(), startingWith: "- **先取預印本自己的書目**"), "akashic-bootstrap/SKILL.md 沒有預印本書目那一項")
        assertContains(bootstrapLine, ["（work-sources.md〈第 0 步：先取預印本自己的書目〉）"], "akashic-bootstrap 的預印本書目")
    }

    // spec-example: arxiv-published-version / Crossref results pass an entry condition before they count
    func testCrossrefResultsPassAnEntryConditionBeforeTheyCount() throws {
        let procedure = try procedure()
        let row = try XCTUnwrap(SkillText.line(in: procedure, startingWith: "| 3 | Crossref"), "來源表沒有 Crossref 那一列")
        assertContains(row, ["入門條件", "標題相似度 ≥ 0.92，或第一作者姓氏相同", "都不符的不算候選，只記筆數"], "來源表的 Crossref 列")
        let outcome = try XCTUnwrap(SkillText.line(in: procedure, startingWith: "| 查完沒有候選 |"), "〈結局〉沒有「查完沒有候選」那一列")
        assertContains(outcome, ["沒過入門條件"], "〈結局〉的「查完沒有候選」")
        XCTAssertFalse(row.contains("候選是回傳的前 5 筆"), "Crossref 列還把回傳的每一筆都當候選")
    }

    // spec-example: arxiv-published-version / The found report and the published full text are in the spec
    /// #854 第 2 輪 verify 列 3：修正輪改寫 spec 時拿掉了回報契約與全文那一句，文字還在而 spec 沒有。
    /// 第 3 輪 verify 列 1：needle 只在 Req 4 本文那一段找，Example 自己的 THEN 那一行滿足不了。
    func testTheFoundReportAndThePublishedFullTextAreInTheSpec() throws {
        let spec = try file("openspec/specs/arxiv-published-version/spec.md")
        let body = try XCTUnwrap(SkillText.paragraph(in: spec, startingWith: "When a candidate passes"), "spec 沒有 Req 4 的本文")
        for needle in ["page counts of both versions", "supplementary-material DOI", "SHALL be obtained through akashic-fetch-fulltext"] {
            XCTAssertTrue(body.contains(needle), "spec 的 Req 4 本文缺：\(needle)")
        }
        XCTAssertTrue(spec.contains("#### Scenario: A published version does not trigger the lookup again"), "spec 缺情境〈A published version does not trigger the lookup again〉")
        assertContains(SkillText.section(try procedure(), "### 找到時"), ["兩個版本的頁數", "補充資料的 DOI", "正式版的全文照 `akashic-fetch-fulltext` 取"], "程序〈找到時〉")
    }

    // spec-example: arxiv-published-version / Two-version page counts come from the published-version batch
    /// #854 第 3 輪 verify 列 2：兩版頁數要有一步走得到；補充資料 DOI 不等檔。
    func testTwoVersionPageCountsComeFromThePublishedVersionBatch() throws {
        let report = try XCTUnwrap(SkillText.line(in: SkillText.section(try procedure(), "### 找到時"), startingWith: "4. **回報**"), "〈找到時〉沒有第 4 點")
        assertContains(report, ["補充資料的 DOI 在找到時就從 Crossref 記錄的欄位取", "不等檔", "取正式版全文的那一批", "`related`",
                                "`akashic fulltext text --citekey", "`pageCount`", "差在哪裡沒有看"], "〈找到時〉第 4 點")
        let step7 = try XCTUnwrap(SkillText.line(in: SkillText.section(try fetch(), "### 7. 回報"), containing: "正式版查詢結局"), "fetch-fulltext 第 7 步沒有列結局")
        assertContains(step7, ["補充資料的 DOI（取自 Crossref 記錄，不等檔）", "兩份的頁數（work-sources.md〈找到時〉第 4 點）"], "fetch-fulltext 第 7 步")
        XCTAssertFalse(step7.contains("手上有兩份檔時寫兩個版本的頁數與補充資料的 DOI"), "第 7 步還把補充資料 DOI 綁在兩份檔都在手")
    }

    // spec-example: arxiv-published-version / The spec states step zero and the stamp rule as narrowly as the procedure
    /// #854 第 3 輪 verify 列 5。
    func testTheSpecStatesStepZeroAndTheStampRuleAsNarrowlyAsTheProcedure() throws {
        let spec = try file("openspec/specs/arxiv-published-version/spec.md")
        let req1 = try XCTUnwrap(SkillText.paragraph(in: spec, startingWith: "The akashic-bootstrap skill (when it creates a work"), "spec 沒有 Req 1 的本文")
        assertContains(req1, ["when the work has no arXiv identifier of its own"], "spec Req 1")
        let req2 = try XCTUnwrap(SkillText.paragraph(in: spec, startingWith: "The lookup SHALL take candidates"), "spec Req 2 沒有寫成候選的採用順序")
        assertContains(req2, ["(1) the arXiv abstract page"], "spec Req 2")
        let req6 = try XCTUnwrap(SkillText.paragraph(in: spec, startingWith: "Before reading the three sources"), "spec 沒有 Req 6 的本文")
        assertContains(req6, ["The Crossref search, the entry condition and the reverse verification SHALL use this record", "returned DOI"], "spec Req 6")
        XCTAssertFalse(req6.contains("Every comparison and the Crossref search SHALL use this record"), "spec Req 6 的比對範圍還比程序寬")
    }

    // spec-example: arxiv-published-version / Fetch-fulltext looks up at step one even without a DOI
    func testFetchFulltextLooksUpAtStepOneEvenWithoutADOI() throws {
        let step = try XCTUnwrap(SkillText.paragraph(in: SkillText.section(try fetch(), "### 1. 從 store 取書目"),
                                                     startingWith: "**arXiv 預印本要另外查正式版**"), "fetch-fulltext 第 1 步沒有 arXiv 那一段")
        assertContains(step, ["`fields.eprinttype`", "`10.48550/arXiv.`", "`arxiv.org`", "在第 1 步就查", "沒有 DOI 的條目也查"], "fetch-fulltext 第 1 步")
    }

    // spec-example: arxiv-published-version / Crossref only when neither earlier source gives a candidate
    func testCrossrefOnlyWhenNeitherEarlierSourceGivesACandidate() throws {
        let procedure = try procedure()
        assertContains(procedure, ["來源 1、2 都沒有給出任何候選時才查"], "程序")
        assertContains(try bootstrap(), ["來源 1、2 都沒有給出任何候選時"], "akashic-bootstrap/SKILL.md")
        for retired in ["前兩個都沒有候選時才查", "給的候選都沒有通過（含「待人工判定」），就往下一個", "沒有候選或都沒過才往下一個"] {
            XCTAssertFalse(procedure.contains(retired), "程序還留著被取代的停止規則：\(retired)")
            XCTAssertFalse(try bootstrap().contains(retired), "bootstrap 還留著被取代的停止規則：\(retired)")
        }
    }

    // spec-example: arxiv-published-version / Both DataCite relation types give candidates
    func testBothDataCiteRelationTypesGiveCandidates() throws {
        let procedure = try procedure()
        assertContains(procedure, ["`IsVersionOf` 或 `IsPreviousVersionOf`", "**`IsPreviousVersionOf` 這個關係沒有量過**"], "程序的 DataCite 那一列")
        XCTAssertFalse(procedure.contains("看到時不當候選"), "程序還把 IsPreviousVersionOf 排除在候選之外")
    }

    // spec-example: arxiv-published-version / arXiv identifier shapes
    func testArxivIdentifierShapes() throws {
        let row = try XCTUnwrap(SkillText.line(in: try file("plugin/skills/akashic-bootstrap/references/web-access.md"),
                                               containing: "| arXiv 編號 |"), "web-access.md 的形狀表沒有 arXiv 編號一列")
        let patterns = row.components(separatedBy: "`").filter { $0.hasPrefix("^") && $0.hasSuffix("$") }
        XCTAssertEqual(patterns.count, 2, "arXiv 編號一列應有新式與舊式兩條正則：\(row)")
        let regexes = try patterns.map { try NSRegularExpression(pattern: $0) }
        func accepted(_ id: String) -> Bool {
            regexes.contains { $0.firstMatch(in: id, range: NSRange(id.startIndex..., in: id)) != nil }
        }
        for good in ["2301.00001", "math/0601001", "math.GT/0309136"] {
            XCTAssertTrue(accepted(good), "應該收：\(good)")
        }
        for bad in ["arXiv:2301.00001", "2301.00001#x", "math/../0601001", "2301.00001 ", "2301.00001v2"] {
            XCTAssertFalse(accepted(bad), "應該拒：\(bad)")
        }
    }

    // spec-example: arxiv-published-version / The first author is compared on every candidate
    func testTheFirstAuthorIsComparedOnEveryCandidate() throws {
        let procedure = try procedure()
        let row = try XCTUnwrap(SkillText.line(in: procedure, startingWith: "| 第一作者 |"), "反向驗證表沒有第一作者一列")
        assertContains(row, ["每一個候選都要過這一列"], "反向驗證表的第一作者列")
        assertContains(procedure, ["五項全過才算驗證通過"], "反向驗證的通過條件")
    }

    // spec-example: arxiv-published-version / The year baseline comes from DataCite
    func testTheYearBaselineComesFromDataCite() throws {
        let row = try XCTUnwrap(SkillText.line(in: try procedure(), startingWith: "| 年份 |"), "反向驗證表沒有年份一列")
        assertContains(row, ["首次投稿", "第 0 步", "沒有這筆紀錄時年份不算通過"], "程序的年份那一列")
    }

    // spec-example: arxiv-published-version / New published-version works wait for the dry run
    func testNewPublishedVersionWorksWaitForTheDryRun() throws {
        let picked = try XCTUnwrap(SkillText.line(in: try procedure(), startingWith: "- **挑出來的**"), "〈乾跑的分類〉沒有「挑出來的」那一條")
        assertContains(picked, ["新建正式版條目", "以標題與年份對到的既有條目", "來源 3 的候選一律是挑出來的"], "乾跑分類的「挑出來的」")
        assertContains(SkillText.section(try procedure(), "### 找到時"), ["不寫進預印本條目"], "程序的乾跑分類")
        assertContains(SkillText.section(try fetch(), "### 1. 從 store 取書目"), ["批次中不建條目"], "fetch-fulltext 第 1 步")
        XCTAssertFalse(try fetch().contains("找到時正式版另建（或對到）一筆、取它的全文"), "fetch-fulltext 還在批次中途建條目")
    }

    // spec-example: arxiv-published-version / The arXiv file is stored only after confirmation
    func testTheArxivFileIsStoredOnlyAfterConfirmation() throws {
        let exclusion = try XCTUnwrap(SkillText.paragraph(in: try procedure(), startingWith: "**條目本身已是正式版時不查**"), "沒有正式版排除那一段")
        assertContains(exclusion, ["第 6 步確認通過才存"], "程序的正式版排除那一段")
    }

    // spec-example: arxiv-published-version / Five closed outcomes
    func testFiveClosedOutcomes() throws {
        let outcomes = SkillText.section(try procedure(), "### 結局")
        assertContains(outcomes, ["封閉列舉，只有這五種", "| 找到 |", "| 有候選但沒有通過 |", "| 查完沒有候選 |", "| 沒有查完 |", "| 依規則不查 |"], "程序的〈結局〉")
        let report = try XCTUnwrap(SkillText.line(in: SkillText.section(try fetch(), "### 7. 回報"), containing: "正式版查詢結局"), "fetch-fulltext 第 7 步沒有列結局")
        assertContains(report, ["依規則不查"], "fetch-fulltext 第 7 步")
        let note = SkillText.section(try fetch(), "### 5. 存進 store")
        assertContains(note, ["有候選但沒有通過", "查完沒有候選", "沒有查完", "依規則不查", "查詢日期"], "fetch-fulltext 第 5 步的 note")
    }

    // spec-example: arxiv-published-version / Searched and found nothing names the Crossref count
    /// #854 第 3 輪 verify 列 7：〈結局〉表要寫的 Crossref 筆數，三處入口也寫。
    func testSearchedAndFoundNothingNamesTheCrossrefCount() throws {
        let note = try XCTUnwrap(SkillText.line(in: SkillText.section(try fetch(), "### 5. 存進 store"), containing: "查完沒有候選的寫"), "第 5 步的 note 沒有「查完沒有候選」")
        assertContains(note, ["Crossref 回傳幾筆"], "fetch-fulltext 第 5 步的 note")
        let step7 = try XCTUnwrap(SkillText.line(in: SkillText.section(try fetch(), "### 7. 回報"), containing: "正式版查詢結局"), "fetch-fulltext 第 7 步沒有列結局")
        assertContains(step7, ["Crossref 回傳幾筆"], "fetch-fulltext 第 7 步")
        let outcomes = try XCTUnwrap(SkillText.line(in: try bootstrap(), startingWith: "- **結局**"), "akashic-bootstrap/SKILL.md 沒有結局那一項")
        assertContains(outcomes, ["Crossref 回傳幾筆"], "akashic-bootstrap 的結局")
    }

    // spec-example: arxiv-published-version / An identifier that fails the shape check is not a search
    func testAnIdentifierThatFailsTheShapeCheckIsNotASearch() throws {
        let shape = try XCTUnwrap(SkillText.paragraph(in: try procedure(), startingWith: "編號插進網址之前"), "沒有形狀檢查那一段")
        assertContains(shape, ["形狀不合的屬於「沒有查完」", "不寫成查過三個來源"], "程序的取號")
    }
}
