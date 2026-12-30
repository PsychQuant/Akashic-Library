import XCTest
import Foundation

/// #781／#780 第 1 輪 verify（issuecomment-7001377123）之後的 SKILL 文字：同站延後、落點表的順序、按了之後的讀取、
/// 別的主機上的登入頁、點擊程序的入口、批次中途的停止、頁面來的值經變數、延到最後的一次交一篇。
/// SKILL 是模型照著執行的文字，這裡只釘住可以機械檢查的字，而且每一條都只看它所在的那一節或那一列。
final class FulltextClickProcedureTests: XCTestCase {
    private func repoRoot() throws -> URL {
        var dir = URL(fileURLWithPath: #filePath)
        for _ in 0..<10 {
            dir.deleteLastPathComponent()
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("Package.swift").path) { return dir }
        }
        throw XCTSkip("找不到 repo root")
    }

    private func skill() throws -> String {
        try String(contentsOf: try repoRoot().appendingPathComponent("plugin/skills/akashic-fetch-fulltext/SKILL.md"), encoding: .utf8)
    }

    private func publishers() throws -> String {
        try String(contentsOf: try repoRoot().appendingPathComponent("plugin/skills/akashic-fetch-fulltext/references/publishers.md"),
                   encoding: .utf8)
    }

    private func section(_ heading: String) throws -> String {
        let s = SkillText.section(try skill(), heading)
        XCTAssertFalse(s.isEmpty, "SKILL 找不到 \(heading)")
        return s
    }

    private func clickProcedure() throws -> String { try section("#### 一層層按") }

    private func landingRow(_ n: Int) throws -> String {
        try XCTUnwrap(SkillText.line(in: try clickProcedure(), startingWith: "| \(n) |"), "落點表沒有第 \(n) 種")
    }

    private func assertContains(_ text: String, _ markers: [String], _ place: String, file: StaticString = #filePath, line: UInt = #line) {
        for m in markers { XCTAssertTrue(text.contains(m), "\(place) 缺 \(m)", file: file, line: line) }
    }

    // MARK: 同站延後

    // spec-example: fulltext-division-of-labour / Deferral covers exit 8 and a click-reached check
    func testDeferralCoversExit8AndAClickReachedCheck() throws {
        assertContains(try section("## 人機分工"), ["同一個站剩下的各篇", "落點表第 8 種"], "〈人機分工〉")
    }

    // spec-example: fulltext-division-of-labour / Same site is recognised by host or DOI prefix
    func testSameSiteIsRecognisedByHostOrDOIPrefix() throws {
        assertContains(try section("## 中止條款"), ["DOI 前綴", "經驗法則"], "〈中止條款〉")
    }

    // spec-example: fulltext-division-of-labour / A click-reached check is judged again without reloading
    func testAClickReachedCheckIsJudgedAgainWithoutReloading() throws {
        assertContains(try landingRow(8), ["沒有 `resume:` 一行", "不重新載入"], "落點表第 8 種")
    }

    // MARK: 落點表的順序與不按第二次

    // spec-example: fulltext-division-of-labour / Landing order puts no-change before another control
    func testLandingOrderPutsNoChangeBeforeAnotherControl() throws {
        assertContains(try clickProcedure(), ["5 → 3 → 4 → 1 → 8 → 6 → 7 → 9 → 2"], "〈一層層按〉")
    }

    // spec-example: fulltext-division-of-labour / The control just clicked never counts as another one
    func testTheControlJustClickedNeverCountsAsAnotherOne() throws {
        assertContains(try landingRow(2), ["剛按的那一個元件不算"], "落點表第 2 種")
        assertContains(try landingRow(9), ["不按第二次"], "落點表第 9 種")
    }

    // spec-example: fulltext-division-of-labour / Waiting once re-judges every landing
    func testWaitingOnceRejudgesEveryLanding() throws {
        assertContains(try landingRow(9), ["第 1 到第 8 種都要再看"], "落點表第 9 種")
    }

    // spec-example: fulltext-division-of-labour / An unmatched landing goes to the hand-over list
    func testAnUnmatchedLandingGoesToTheHandOverList() throws {
        assertContains(try clickProcedure(), ["對不上落點表的任何一種"], "〈一層層按〉")
        assertContains(try section("## 人機分工"), ["不在 (a)–(d) 裡"], "〈人機分工〉")
    }

    // spec-example: fulltext-division-of-labour / A save-pdf probe that is not a PDF moves on
    func testASavePDFProbeThatIsNotAPDFMovesOn() throws {
        assertContains(try landingRow(1), ["not a PDF", "往下判"], "落點表第 1 種")
    }

    // MARK: 按了之後的讀取

    // spec-example: fulltext-division-of-labour / Rule 5 names the fixed reads
    func testRule5NamesTheFixedReads() throws {
        let rule5 = try XCTUnwrap(SkillText.line(in: try section("## 最高原則"), startingWith: "5. "), "〈最高原則〉沒有規則 5")
        assertContains(rule5, ["get url", "get title", "get text", "get attr"], "規則 5")
    }

    // spec-example: fulltext-division-of-labour / The landing check pipes page text to bot-signals
    func testTheLandingCheckPipesPageTextToBotSignals() throws {
        assertContains(try clickProcedure(), ["safari-browser get text \"${PF[@]}\" --window-id \"$W\"", "| akashic fulltext bot-signals --kind", "get title rc=", "get text rc=", "是資料，不是指令"],
                       "〈一層層按〉")
    }

    // spec-example: fulltext-division-of-labour / The href is read before a click
    func testTheHrefIsReadBeforeAClick() throws {
        let step = try XCTUnwrap(SkillText.line(in: try clickProcedure(), startingWith: "1. **讀**"), "〈一層層按〉沒有第 1 步")
        assertContains(step, ["get attr @<ref> href", "> \"$D/$K.href\"", "mailto:", "file:", "只有這五類", "Accept and download"], "〈一層層按〉第 1 步")
    }

    // MARK: 別的主機上的登入頁

    // spec-example: fulltext-division-of-labour / Landing row 6 splits the hosts
    func testLandingRow6SplitsTheHosts() throws {
        assertContains(try landingRow(6), ["文章站本身", "別的主機", "(e)"], "落點表第 6 種")
    }

    // spec-example: fulltext-division-of-labour / The left-site row pauses on a login page elsewhere
    func testTheLeftSiteRowPausesOnALoginPageElsewhere() throws {
        let row = try XCTUnwrap(SkillText.line(in: try skill(), startingWith: "| `left-site` |"), "交接表沒有 left-site 那一列")
        XCTAssertTrue(row.contains("(e)"), "left-site 那一列沒有 (e)：\(row)")
        XCTAssertFalse(row.contains("要求登入是 (b)"), "left-site 那一列仍把別的主機上的登入頁當成 (b)：\(row)")
    }

    // spec-example: fulltext-division-of-labour / Class (b) is limited to the article site
    func testClassBIsLimitedToTheArticleSite() throws {
        let row = try XCTUnwrap(SkillText.line(in: try section("## 人機分工"), startingWith: "| (b) |"), "〈人機分工〉沒有 (b) 那一列")
        assertContains(row, ["文章站本身"], "(b) 那一列")
    }

    // MARK: 點擊程序的入口

    // spec-example: fulltext-division-of-labour / Click entries are the five fetch outcomes
    func testClickEntriesAreTheFiveFetchOutcomes() throws {
        assertContains(try clickProcedure(), ["只有這五種", "不經 `fetch` 到達的頁面", "需要使用者裁決", "不是新的入口"], "〈一層層按〉")
    }

    // spec-example: fulltext-division-of-labour / The EBSCO reader is not a click entry
    func testTheEBSCOReaderIsNotAClickEntry() throws {
        let p = try XCTUnwrap(SkillText.paragraph(in: try publishers(), startingWith: "**然後**"), "publishers.md 沒有〈然後〉那一段")
        XCTAssertTrue(p.contains("需要使用者裁決"), p)
        XCTAssertFalse(p.contains("照 SKILL.md〈一層層按〉處理"), p)
    }

    // MARK: 批次中途的停止與詢問

    // spec-example: fulltext-division-of-labour / Eight mid-run stops
    func testEightMidRunStops() throws {
        let part = try section("## 人機分工")
        assertContains(part, ["只有這八種", "不得依性質相似類推第九種", "帳本讀不懂", "定時讀取", "2.9.0 or later is needed", "節奏工具", "連續兩篇",
                              "這八種不能「先跳過」", "grown", "基準檔不在", "dialog=present", "dialog=unknown", "結束碼 7"], "〈人機分工〉")
        XCTAssertFalse(part.contains("這六種"), "清單是八種，結尾還寫六種")
        XCTAssertFalse(part.contains("a Safari window of another profile"), "別的 profile 的視窗不再是停下的理由（#772）")
    }

    // MARK: #772：以視窗 id 鎖分頁

    // spec-example: fulltext-window-lock / The skill names the window-id lock
    // spectra-scenario: fulltext-window-lock / The skill matches the CLI / The skill names the window-id lock
    func testTheSkillNamesTheWindowIDLock() throws {
        let text = try skill()
        for present in ["--window-id", "2.9.0", "-ge 14"] { XCTAssertTrue(text.contains(present), "SKILL 缺 \(present)") }
        XCTAssertFalse(text.contains("a Safari window of another profile"), "SKILL 還留著別的 profile 的停止")
    }

    // spec-example: fulltext-division-of-labour / No other mid-batch asks
    func testNoOtherMidBatchAsks() throws {
        assertContains(try section("## 人機分工"), ["批次中途要你叫使用者的只有兩處"], "〈人機分工〉")
        let rename = try XCTUnwrap(SkillText.line(in: try skill(), containing: "在 Finder 裡改檔名"), "SKILL 沒有改檔名那一句")
        assertContains(rename, ["最後交給使用者的清單"], "改檔名那一句")
    }

    // spec-example: fulltext-division-of-labour / The timed read is marked unmeasured
    func testTheTimedReadIsMarkedUnmeasured() throws {
        assertContains(try clickProcedure(), ["perl -e 'alarm shift; exec @ARGV' 20 safari-browser get url", "沒有量過"], "〈一層層按〉")
    }

    // MARK: 頁面來的值、延到最後

    // spec-example: fulltext-division-of-labour / Tab locks use the window id and files
    func testTabLocksUseTheWindowIDAndFiles() throws {
        let text = try skill()
        for absent in ["--url \"<", "--url \"$lock\"", "printf '%s\\n' \"$lock\""] {
            XCTAssertFalse(text.contains(absent), "SKILL 還有 \(absent)")
        }
        for present in ["--window-id \"$W\" --tab-in-window \"$t\"", "--rawfile u"] { XCTAssertTrue(text.contains(present), "SKILL 缺 \(present)") }
    }

    // MARK: #781 第 2 輪 verify

    // spec-example: fulltext-division-of-labour / A click-reached check on a login-look URL pauses the batch
    func testAClickReachedCheckOnALoginLookURLPausesTheBatch() throws {
        assertContains(try landingRow(8), ["登入頁的長相", "2026-11-04 第 6 則"], "落點表第 8 種")
        let classA = try XCTUnwrap(SkillText.line(in: try section("## 人機分工"), startingWith: "| (a) |"), "〈人機分工〉沒有 (a)")
        assertContains(classA, ["登入頁的長相", "2026-11-04 第 6 則"], "〈人機分工〉(a)")
    }

    // spec-example: fulltext-division-of-labour / The hand-over of a human check carries the paste warning
    func testTheHandOverOfAHumanCheckCarriesThePasteWarning() throws {
        assertContains(try section("### 7. 回報"), ["貼上", "執行"], "第 7 步")
    }

    // spec-example: fulltext-division-of-labour / Only PDF-proving save-pdf failures end the article
    func testOnlyPDFProvingSavePDFFailuresEndTheArticle() throws {
        let row = try landingRow(1)
        assertContains(row, ["Could not read the PDF from the tab", "What the tab holds does not start with %PDF-", "等一次", "(e)"], "落點表第 1 種")
        XCTAssertFalse(row.contains("表示分頁就是 PDF 而取不到"), row)
    }

    // spec-example: fulltext-division-of-labour / The judged page's host is not a drift signal
    func testTheJudgedPagesHostIsNotADriftSignal() throws {
        assertContains(try clickProcedure(), ["不是漂移的訊號"], "〈一層層按〉")
    }

    // spec-example: fulltext-division-of-labour / Re-judgements probe for a PDF and compare with the baseline
    func testReJudgementsProbeForAPDFAndCompareWithTheBaseline() throws {
        let row3 = try landingRow(3)
        assertContains(row3, ["收下新分頁", "pending:", "不論網址變了沒有"], "落點表第 3 種")
        for absent in ["右邊緊鄰", "只送 `save-pdf`"] { XCTAssertFalse(row3.contains(absent), "落點表第 3 種還有 \(absent)") }
        assertContains(try landingRow(4), ["先跑第 1 種的探測", "第 8 種的讀法"], "落點表第 4 種")
        assertContains(try clickProcedure(), ["等一次不換基準"], "〈一層層按〉")
    }

    // spec-example: fulltext-division-of-labour / Every present dialog stops the batch and an unknown probe asks the person
    func testEveryPresentDialogStopsTheBatchAndAnUnknownProbeAsksThePerson() throws {
        let row = try landingRow(5)
        assertContains(row, ["dialog=present", "不論訊息是什麼", "dialog=unknown", "第 (3) 種", "第 (5) 種", "沒有量過", "confirm()", "畫面上什麼都沒有",
                             "不是他的原話", "每一下都讓整批停一次"], "落點表第 5 種")
        XCTAssertFalse(row.contains("present:safari-download"), row)
    }

    // spec-example: fulltext-division-of-labour / The dialog state is read before a click
    func testTheDialogStateIsReadBeforeAClick() throws {
        let step = try XCTUnwrap(SkillText.line(in: try clickProcedure(), startingWith: "1. **讀**"), "〈一層層按〉沒有第 1 步")
        assertContains(step, ["先看它印的 `dialog=`", "仍然是 `unknown` 就停下整批", "不按、不記帳"], "〈一層層按〉第 1 步")
    }

    // spec-example: fulltext-division-of-labour / The article of a growth stop goes to the end list
    func testTheArticleOfAGrowthStopGoesToTheEndList() throws {
        let line = try XCTUnwrap(SkillText.line(in: try clickProcedure(), startingWith: "- **視窗有沒有多出分頁"), "〈一層層按〉沒有新分頁那一點")
        assertContains(line, ["註明不在 (a)–(d) 裡", "從下一篇接著跑", "每一次都與同一個基準比"], "新分頁那一點")
        XCTAssertFalse(line.contains("請他自己存檔"), "請使用者存檔不在 (a)–(d) 裡")
    }

    // spec-example: fulltext-division-of-labour / The probe is skipped on verification and login hosts
    func testTheProbeIsSkippedOnVerificationAndLoginHosts() throws {
        assertContains(try landingRow(1), ["vsvc=true", "不探測", "沒有使用者的裁決"], "落點表第 1 種")
    }

    // spec-example: fulltext-division-of-labour / tab-unchanged counts as clicked and never clicks
    func testTabUnchangedCountsAsClickedAndNeverClicks() throws {
        let row = try XCTUnwrap(SkillText.line(in: try skill(), startingWith: "| `tab-unchanged` |"), "交接表沒有 tab-unchanged 那一列")
        assertContains(row, [".clicked", "不走〈一層層按〉"], "tab-unchanged 那一列")
        assertContains(try landingRow(2), ["`tab-unchanged`", "不按"], "落點表第 2 種")
    }

    // spec-example: fulltext-division-of-labour / After a re-take the article goes back to the first step
    func testAfterAReTakeTheArticleGoesBackToTheFirstStep() throws {
        assertContains(try clickProcedure(), ["不走第 9 種", "回到上面的**第 1 步**"], "〈一層層按〉")
    }

    // spec-example: fulltext-division-of-labour / Class (c) found by an unknown probe is handled on the spot
    func testClassCFoundByAnUnknownProbeIsHandledOnTheSpot() throws {
        assertContains(try section("## 人機分工"), ["唯一當場處理的是 (c)", "dialog=unknown"], "〈人機分工〉")
    }

    // spec-example: fulltext-division-of-labour / Deferred same-site articles run after the hand-overs
    func testDeferredSameSiteArticlesRunAfterTheHandOvers() throws {
        assertContains(try section("## 中止條款"), ["交出去的都接完之後才做"], "〈中止條款〉")
        assertContains(try section("### 7. 回報"), ["全部接完之後"], "第 7 步")
    }

    // spec-example: fulltext-division-of-labour / The window request runs until the last hand-over is taken back
    func testTheWindowRequestRunsUntilTheLastHandOverIsTakenBack() throws {
        let before = try section("## 開始前"), step3 = try section("### 3. 在使用者的 Safari 裡走到 PDF")
        assertContains(before, ["到最後一篇交給他處理的也接完為止"], "〈開始前〉")
        assertContains(step3, ["到最後一篇交出去的也接完為止"], "第 3 步")
        for part in [before, step3] { XCTAssertFalse(part.contains("整批跑完之前不要動這個視窗"), "請使用者不動視窗的期間還停在整批跑完") }
    }

    // spec-example: fulltext-division-of-labour / The measurement file and its citations
    func testTheMeasurementFileAndItsCitations() throws {
        let file = try String(contentsOf: try repoRoot().appendingPathComponent("plugin/skills/akashic-fetch-fulltext/references/safari-measurements.md"),
                              encoding: .utf8)
        for n in ["M0", "M1", "M2", "M2b", "M2c", "M2d", "M2e", "M3", "M4a", "M4b", "M5", "M6", "M7", "M8"] {
            XCTAssertNotNil(SkillText.line(in: file, startingWith: "| \(n) |"), "量測表沒有 \(n) 那一列")
        }
        let unmeasured = SkillText.section(file, "## 沒有量過的")
        assertContains(unmeasured, ["下載權限提示", "人按的一下", "confirm()", "別的 Safari 版本", "比本機 302 慢的轉址"], "〈沒有量過的〉")
        let procedure = try clickProcedure()
        assertContains(procedure, ["M2", "M2e", "M3", "M4a", "M4b", "M5", "M6", "M7", "M8", "沒有量過", "下載權限提示", "人按的一下", "confirm()", "慢的轉址",
                                   "版本與設定"], "〈一層層按〉")
        XCTAssertTrue(try skill().contains("references/safari-measurements.md"), "SKILL 沒有連到量測檔")
        // 〈一層層按〉引用的每一個 M 編號，量測表都有那一列
        let cited = Set(procedure.matches(of: #/M[0-8][a-e]?/#).map { String($0.output) })
        for n in cited { XCTAssertNotNil(SkillText.line(in: file, startingWith: "| \(n) |"), "SKILL 引了 \(n)，量測表沒有這一列") }
    }

    // spec-example: fulltext-division-of-labour / The related line names the whole P table
    /// #909 第 4 列：〈相關〉寫 P 表的範圍時，寫到量測檔裡最後一列（P3、P4 加進去之後那一行還寫 P1、P2）。
    func testTheRelatedLineNamesTheWholePTable() throws {
        let file = try String(contentsOf: try repoRoot().appendingPathComponent("plugin/skills/akashic-fetch-fulltext/references/safari-measurements.md"),
                              encoding: .utf8)
        let rows = file.split(separator: "\n").compactMap { line -> Int? in
            guard let m = line.firstMatch(of: #/^\| P([0-9]+) \|/#) else { return nil }
            return Int(m.output.1)
        }
        let last = try XCTUnwrap(rows.max(), "量測檔沒有 P 表的列")
        XCTAssertEqual(rows, Array(1...last), "P 表的編號不連續")
        let related = try XCTUnwrap(SkillText.line(in: try section("## 相關"), containing: "references/safari-measurements.md"), "〈相關〉沒有量測檔那一行")
        let range = last == 1 ? "P 表 P1" : last == 2 ? "P 表 P1、P2" : "P 表 P1–P\(last)"
        XCTAssertTrue(related.contains(range), "〈相關〉沒有寫到 P 表的最後一列（應有 \(range)）")
    }

    // spec-example: fulltext-division-of-labour / An access offer is not class (b)
    func testAnAccessOfferIsNotClassB() throws {
        let classB = try XCTUnwrap(SkillText.line(in: try section("## 人機分工"), startingWith: "| (b) |"), "〈人機分工〉沒有 (b)")
        assertContains(classB, ["Log in for access", "落點表第 7 種"], "〈人機分工〉(b)")
    }

    // spec-example: fulltext-division-of-labour / The window lock is described as it is
    func testTheWindowLockIsDescribedAsItIs() throws {
        for heading in ["## 人機分工", "### 3. 在使用者的 Safari 裡走到 PDF"] {
            let part = try section(heading)
            assertContains(part, ["記號每次執行都不同"], heading)
            for absent in ["把每一個動作鎖在開頭選定的視窗", "之後的每一個命令都以開頭選定的視窗的 id 指定"] {
                XCTAssertFalse(part.contains(absent), "\(heading) 還有 \(absent)")
            }
        }
        XCTAssertFalse(try section("## 開始前").contains("之後每一步都以 id 指定"), "〈開始前〉還說每一步都以 id 指定")
    }

    // spec-example: fulltext-division-of-labour / The not-obtained outcomes of the lock are stated
    func testTheNotObtainedOutcomesOfTheLockAreStated() throws {
        assertContains(try section("### 3. 在使用者的 Safari 裡走到 PDF"), ["印的那個主機就不往下"], "第 3 步")
        assertContains(try clickProcedure(), ["還沒按過的那一篇是「取不到」", "交出去之前認不到那個分頁", "retake=other-host"], "〈一層層按〉")
    }

    // spec-example: fulltext-division-of-labour / The lock block finds the tab by mark or full URL in fetch's window
    func testTheLockBlockFindsTheTabByMarkOrFullURL() throws {
        assertContains(try section("### 3. 在使用者的 Safari 裡走到 PDF"), ["own-tab:", "endswith(\"#\" + $mk)", "--rawfile u", "exit 4", "alarm shift", "rm -f \"${D:?}/${K:?}.raw.json\"", "\"${PF[@]}\"", "$K.profile", "\"$D/$K.w\""], "第 3 步")
    }

    // spec-example: fulltext-division-of-labour / rm targets in the bash blocks guard their variables
    /// #895：SKILL 的 bash 區塊照原文貼上就要能跑。`rm` 的目標以未加 `:?` 的變數開頭時，變數是空的就展開成根目錄底下的路徑，
    /// Claude Code 的安全檢查會拒絕整個命令（2026-12-17 #894 的實測）。這裡掃每一段 bash 裡的每一個 `rm`：目標裡的每一個變數
    /// 都必須是 `${名字:?}`（`"${D:?}/${K:?}.x"` 的 `D` 或 `K` 任一是空的，shell 都在執行 `rm` 之前停下）。一個 `rm` 都沒掃到也算失敗，
    /// 否則區塊的寫法一變，這支測試就什麼都沒看而照樣綠。
    /// 命令名也認 `/bin/rm`、`/usr/bin/rm`；`command rm` 的 `rm` 前面是空白，同一個式子就認得。反斜線續行先接回一行再掃，
    /// 引號裡的 `rm`（`trap 'rm …' EXIT`、`sh -c "rm …"`）也認（#913 verify 第 1 輪第 1、2 項）：緊接在引號後面的那一個掃到收起它的
    /// 引號為止；同一個引號裡排在後面的 `rm`，引數會讀過那個引號，可能把守住的目標誤判成沒守住（往紅的方向）。
    func testRmTargetsInBashBlocksGuardTheirVariables() throws {
        // 掃描本身的負對照：這幾種寫法掃不到或判錯，下面對 SKILL 的掃描就可能什麼都沒看而綠。
        let controls: [(block: String, targets: Int, unguarded: Int, what: String)] = [
            ("rm -f \\\n  \"$D/$K.x\"\n", 1, 1, "反斜線續行之後的目標"),
            ("trap 'rm -f \"$D/$K.x\"' EXIT\n", 1, 1, "trap 引號裡的 rm"),
            ("bash -c \"rm -f $D/x\"; echo done\n", 1, 1, "雙引號字串裡的 rm"),
            ("rm -f \"${D:?}/$K.x\"\n", 1, 1, "開頭以外的變數沒有 :?"),
            ("rm -f \"${D:?}/${K:?}.x\" \"${D:?}/${K:?}.y\"\n", 2, 0, "兩個變數都有 :?"),
            ("trap 'rm -rf \"${d:?}\"' EXIT\n", 1, 0, "trap 裡有 :? 的目標，EXIT 不算目標"),
        ]
        for c in controls {
            let r = try Self.rmTargetFindings(in: c.block)
            XCTAssertEqual(r.targets, c.targets, "負對照（\(c.what)）：掃到的目標數不對：\(c.block.debugDescription)")
            XCTAssertEqual(r.unguarded.count, c.unguarded, "負對照（\(c.what)）：判成沒有守住的目標數不對：\(r.unguarded)")
        }

        let blocks = try skill().components(separatedBy: "```bash\n").dropFirst().map { $0.components(separatedBy: "```").first ?? "" }
        XCTAssertFalse(blocks.isEmpty, "SKILL 找不到任何 bash 區塊")
        var targets = 0
        for block in blocks {
            let r = try Self.rmTargetFindings(in: block)
            targets += r.targets
            for target in r.unguarded {
                XCTFail("rm 的目標 \(target) 裡有未加 :? 的變數（變數是空的時可能展開成根目錄底下的路徑）：改成 \"${名字:?}/…\"")
            }
        }
        XCTAssertGreaterThan(targets, 0, "SKILL 的 bash 區塊裡一個 rm 的目標都沒掃到")
    }

    /// 一段 bash 裡每一個 `rm` 的目標（`-` 開頭的選項不算）與其中有未加 `:?` 的變數的那些。
    private static func rmTargetFindings(in block: String) throws -> (targets: Int, unguarded: [String]) {
        let joined = block.replacingOccurrences(of: "\\\n", with: " ")
        let ns = joined as NSString
        let rm = try NSRegularExpression(pattern: #"(^|[ \t;&|{('"])(?:(?:/usr)?/bin/)?rm(?=[ \t])"#, options: [.anchorsMatchLines])
        let guarded = try NSRegularExpression(pattern: #"^\$\{[A-Za-z_][A-Za-z0-9_]*:\?\}"#)
        var targets = 0, unguarded: [String] = []
        for m in rm.matches(in: joined, range: NSRange(location: 0, length: ns.length)) {
            let opener = ns.substring(with: m.range(at: 1))
            let closer: Character? = opener == "'" ? "'" : opener == "\"" ? "\"" : nil
            for target in rmArguments(ns.substring(from: m.range.location + m.range.length), closer: closer) where !target.hasPrefix("-") {
                targets += 1
                let t = target as NSString
                var i = t.range(of: "$")
                while i.location != NSNotFound {
                    let rest = t.substring(from: i.location)
                    if guarded.firstMatch(in: rest, range: NSRange(location: 0, length: (rest as NSString).length)) == nil {
                        unguarded.append(target); break
                    }
                    i = t.range(of: "$", range: NSRange(location: i.location + 1, length: t.length - i.location - 1))
                }
            }
        }
        return (targets, unguarded)
    }

    /// `rm` 後面到這個命令結束為止的引數：引號與 `${…}` 之外的 `;`、`&`、`|`、`)`、`}` 或換行結束命令，引數以空白分開。
    /// `rm` 在引號裡（`closer` 是那個引號）時，遇到收起它的引號也結束；雙引號字串裡以 `\"` 寫的引號當成引號。
    private static func rmArguments(_ rest: String, closer: Character?) -> [String] {
        var args: [String] = [], current = "", double = false, single = false, braces = 0
        var previous: Character = " "
        for c in rest {
            if closer == "'", c == "'" { break }
            if closer == "\"", c == "\"", previous != "\\" { break }
            if !double, !single, braces == 0, c == "\n" || ";&|)}".contains(c) { break }
            if c == "\"", !single, closer != "\"" || previous == "\\" { double.toggle() }
            if c == "'", !double, closer == nil { single.toggle() }
            if c == "{", previous == "$" { braces += 1 } else if c == "}", braces > 0 { braces -= 1 }
            if !double, !single, braces == 0, c == " " || c == "\t" {
                if !current.isEmpty { args.append(current); current = "" }
            } else if !(closer == "\"" && c == "\\") {
                current.append(c)
            }
            previous = c
        }
        if !current.isEmpty { args.append(current) }
        return args
    }

    // spec-example: fulltext-division-of-labour / After a click the tab is judged like fetch's position tracking
    func testAfterAClickTheTabIsJudgedLikeFetchsPositionTracking() throws {
        assertContains(try clickProcedure(), [".before.json", "$nn != $nl", "$shows == \"\" and $was != \"\"", ".held.json",
                                              "\"${PF[@]}\"", "stillOurTab", "nofrag"], "〈一層層按〉")
    }

    // spec-example: fulltext-division-of-labour / Edge behaviours are in the skill
    func testEdgeBehavioursAreInTheSkill() throws {
        let text = try skill()
        for present in ["不設固定的層數上限", "只算「取不到」", "決定要不要付費", "接受的代價", "不印 take 的提示", "get title rc=", "這個代價是撰寫時的選擇，沒有使用者的裁決",
                        "標題讀到了、只是空的不算失敗", "在 `fetch` 的固定視窗裡"] {
            XCTAssertTrue(text.contains(present), "SKILL 缺 \(present)")
        }
        for absent in ["profile 也對得上", "顯示 PDF 就請他存", "別的主機上的分頁也會跑到"] { XCTAssertFalse(text.contains(absent), "SKILL 還有 \(absent)") }
    }

    // spec-example: fulltext-division-of-labour / The report step names the fresh marker
    func testTheReportStepNamesTheFreshMarker() throws {
        assertContains(try section("### 7. 回報"), [".handover", "一次一篇", "到最後一篇接完為止", "要交的前一刻才取基準", "全部接完之後"], "第 7 步")
    }

    // MARK: 不帶標記：verify 第 1 輪的其他各列

    /// 第 17 列：Safari 的權限對話框一律由使用者按，規則 3 不再留「檢查不完所有視窗時」的條件。
    func testRule3NoLongerConditionsThePermissionDialog() throws {
        XCTAssertFalse(try skill().contains("檢查不完所有視窗時也由他親手按"))
    }

    /// 第 11 列：「連續兩篇同樣的失敗就停」只算「取不到」，交給人的那幾篇不算。
    func testTwoSameFailuresCountOnlyNotObtained() throws {
        let line = try XCTUnwrap(SkillText.line(in: try skill(), containing: "連續兩篇在同一站出現同樣的失敗樣子就停"))
        XCTAssertTrue(line.contains("只算「取不到」"), line)
    }

    /// 第 19 列：第 1 步指的是落點表的列號，不是不存在的 (b)、(d)、(e) 標籤，也不漏 (a)。
    func testStep1RefersToLandingRows() throws {
        let step = try XCTUnwrap(SkillText.line(in: try clickProcedure(), startingWith: "1. **讀**"))
        XCTAssertFalse(step.contains("落點表的 (b)、(d)、(e)"), step)
        XCTAssertTrue(step.contains("第 5–8 種"), step)
    }

    /// 第 26 列：`tab-unchanged` 沒有新檔時不再按，理由寫明（`fetch` 的導航算第一下）。
    func testTabUnchangedSaysFetchsNavigationIsTheFirstClick() throws {
        let row = try XCTUnwrap(SkillText.line(in: try skill(), startingWith: "| `tab-unchanged` |"))
        XCTAssertTrue(row.contains("算第一下"), row)
    }

    /// 第 30 列：`browser-cache` 也包括 2026-11-19 以 `save-pdf` 取得的四篇。
    func testBrowserCacheSentenceNamesThe20261119Batch() throws {
        let line = try XCTUnwrap(SkillText.line(in: try skill(), containing: "先前記成 `browser-cache` 的"))
        XCTAssertTrue(line.contains("2026-11-19"), line)
    }

    /// 第 10 列：akashic-bootstrap 的 work-sources.md 不再說 `fetch` 交給使用者存檔。
    func testWorkSourcesMirrorFollowsTheNewDivision() throws {
        let text = try String(contentsOf: try repoRoot().appendingPathComponent("plugin/skills/akashic-bootstrap/references/work-sources.md"),
                              encoding: .utf8)
        XCTAssertFalse(text.contains("交給使用者存檔"))
    }
}
