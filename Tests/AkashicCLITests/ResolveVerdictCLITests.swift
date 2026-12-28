import XCTest
import Foundation
@testable import AkashicCore
@testable import AkashicStoreIO

/// #232 task 4.3：CLI 面的 verdict 動作與三態計數渲染。
///
/// 用真 binary：verdict 要「落 YAML」這件事只有走完整條 CLI → service → store
/// 路徑才驗得到（`ResolveAmbiguityCLITests` 檔頭的教訓——kit 層全綠擋不住
/// 輸出面整段被關掉）。沙箱紀律同 harness：`AKASHIC_*` 一律剝除。
final class ResolveVerdictCLITests: XCTestCase {
    private var root: URL!
    private var store: LibraryStore!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("akashic-verdict-cli-\(UUID().uuidString)")
        store = LibraryStore(root: root, key: nil, environment: [:])
        try store.ensureLayout()
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    private func runCLI(_ args: [String]) throws -> (status: Int32, output: String) {
        try CLITestHarness.run(args + ["--library", root.path], env: [:])
    }

    /// 從磁碟重載（新 store 是 entities layout，檔名是 UUID——驗內容不驗路徑）。
    private func reload() throws -> LibraryLoad {
        try LibraryStore(root: root, key: nil, environment: [:]).load()
    }

    private func seedPersonCandidate() throws {
        try store.writePerson(Person(key: "cheng-che", names: ["Che Cheng"]))
        try store.writeEntry(Entry(id: UUID(), citekey: "a2020x", type: .periodicalArticle,
                                   title: "T", authors: [.literal("Che Cheng")], date: "2020"))
        try store.writeEntry(Entry(id: UUID(), citekey: "b2021y", type: .periodicalArticle,
                                   title: "U", authors: [.literal("Che Cheng")], date: "2021"))
    }

    // MARK: - resolve-people --reject

    func testRejectLandsInPersonYAMLAndSinksInListing() throws {
        try seedPersonCandidate()
        let r = try runCLI(["resolve-people", "--reject", "a2020x:0"])
        XCTAssertEqual(r.status, 0, r.output)
        let load = try reload()
        let p = load.people.first { $0.key == "cheng-che" }!
        XCTAssertTrue(p.references.contains {
            $0.field == "resolution-rejected" && $0.value == "work:a2020x :: Che Cheng"
        }, "verdict 要落 YAML：\(p.references)")
        // entry 不動
        let e = load.entries.first { $0.citekey == "a2020x" }!
        XCTAssertEqual(e.authors, [.literal("Che Cheng")], "reject 不得改寫 entry")
        // 重列：已否決沉底不隱藏、active 只剩 b2021y
        let list = try runCLI(["resolve-people"])
        XCTAssertEqual(list.status, 0, list.output)
        XCTAssertTrue(list.output.contains("已否決"), "沉底列要有標記：\n\(list.output)")
        let activeLine = list.output.split(separator: "\n").first { $0.contains("a2020x") }
        XCTAssertNotNil(activeLine, "已否決配對仍要看得到（沉底非隱藏）：\n\(list.output)")
    }

    func testListingShowsThreeStateCounts() throws {
        try seedPersonCandidate()
        _ = try runCLI(["resolve-people", "--reject", "a2020x:0"])
        let list = try runCLI(["resolve-people"])
        XCTAssertEqual(list.status, 0, list.output)
        for token in ["已確認 0", "已否決 1", "未處理 1"] {
            XCTAssertTrue(list.output.contains(token),
                          "三態計數要渲染出「\(token)」：\n\(list.output)")
        }
    }

    func testApplyWritesConfirmedReferenceViaCLI() throws {
        try seedPersonCandidate()
        let r = try runCLI(["resolve-people", "--apply", "--citekey", "a2020x"])
        XCTAssertEqual(r.status, 0, r.output)
        let load = try reload()
        let p = load.people.first { $0.key == "cheng-che" }!
        XCTAssertTrue(p.references.contains {
            $0.field == "resolution-confirmed" && $0.value == "work:a2020x :: Che Cheng"
        }, "CLI apply 也要寫 confirmed（parity）：\(p.references)")
        let e = load.entries.first { $0.citekey == "a2020x" }!
        XCTAssertEqual(e.authors, [.key("cheng-che")], "apply 的既有行為不變")
    }

    // MARK: - #624：篩選式批次不帶走淘汰而得的唯一候選

    /// a2020x 是同名兩人（cheng-che／cheng-che-2）的歧義列；否決 cheng-che 之後
    /// 只剩 cheng-che-2——沒有人判定過它是對的。b2021y 是一般候選（只有一人）。
    private func seedEliminatedSurvivor() throws {
        try store.writePerson(Person(key: "cheng-che", names: ["Che Cheng"]))
        try store.writePerson(Person(key: "cheng-che-2", names: ["Che Cheng"]))
        try store.writePerson(Person(key: "olsson-ulf", names: ["Ulf Olsson"]))
        try store.writeEntry(Entry(id: UUID(), citekey: "a2020x", type: .periodicalArticle,
                                   title: "T", authors: [.literal("Che Cheng")], date: "2020"))
        try store.writeEntry(Entry(id: UUID(), citekey: "b2021y", type: .periodicalArticle,
                                   title: "U", authors: [.literal("Ulf Olsson")], date: "2021"))
        let r = try runCLI(["resolve-people", "--refute", "a2020x:0:cheng-che=機構不符"])
        XCTAssertEqual(r.status, 0, r.output)
    }

    func testFilteredApplySkipsEliminatedSurvivorAndSaysSo() throws {
        try seedEliminatedSurvivor()
        let r = try runCLI(["resolve-people", "--apply", "--tier", "exact"])
        XCTAssertEqual(r.status, 0, r.output)
        let load = try reload()
        let a = load.entries.first { $0.citekey == "a2020x" }!
        XCTAssertEqual(a.authors, [.literal("Che Cheng")],
                       "淘汰而得的唯一候選不得被篩選式批次升格：\n\(r.output)")
        let b = load.entries.first { $0.citekey == "b2021y" }!
        XCTAssertEqual(b.authors, [.key("olsson-ulf")], "一般候選照常寫入")
        XCTAssertTrue(r.output.contains("淘汰而得") && r.output.contains("a2020x"),
                      "被排除的要逐筆列出：\n\(r.output)")
        XCTAssertTrue(r.output.contains("--judge"), "要指路逐筆判定：\n\(r.output)")
    }

    func testFilteredApplyWithOnlyEliminatedSurvivorWritesNothing() throws {
        try seedEliminatedSurvivor()
        let r = try runCLI(["resolve-people", "--apply", "--citekey", "a2020x"])
        XCTAssertNotEqual(r.status, 0, "套用集全被排除時要非零結束：\n\(r.output)")
        let a = try reload().entries.first { $0.citekey == "a2020x" }!
        XCTAssertEqual(a.authors, [.literal("Che Cheng")], "零寫入")
        XCTAssertTrue(r.output.contains("淘汰而得"), r.output)
        let survivor = try reload().people.first { $0.key == "cheng-che-2" }!
        XCTAssertFalse(survivor.references.contains { $0.field == "resolution-confirmed" },
                       "零寫入也包括 verdict：\(survivor.references)")
    }

    func testListingTagsEliminatedSurvivorWithoutApply() throws {
        try seedEliminatedSurvivor()
        let r = try runCLI(["resolve-people"])
        XCTAssertEqual(r.status, 0, r.output)
        let line = r.output.split(separator: "\n").first { $0.contains("a2020x") && $0.contains("cheng-che-2") }
        XCTAssertTrue(line?.contains("淘汰而得") == true, "列表模式就要標出來：\n\(r.output)")
    }

    /// #627：citekey 重複的候選不進篩選式批次——排除並另列，其餘照寫（不讓整批卡死）
    // MARK: - #760：篩選式批次不帶走只靠首字母當姓命中的候選

    private static let initialTag = "⟨首字母當姓：--apply 不套用，要逐筆 --judge⟩"

    /// s2023 的 J. Stone 只靠 `j s` 命中 J. Smith；h2024 的 Chen, Y.-H. 是一般 initials 候選。
    private func seedInitialAsFamily(withChen: Bool = true) throws {
        try store.writePerson(Person(key: "j-smith", names: ["J. Smith"]))
        try store.writeEntry(Entry(id: UUID(), citekey: "s2023", type: .periodicalArticle,
                                   title: "S", authors: [.literal("J. Stone")], date: "2023"))
        guard withChen else { return }
        try store.writePerson(Person(key: "chen-yi-hau", names: ["Chen, Yi-Hau"]))
        try store.writeEntry(Entry(id: UUID(), citekey: "h2024", type: .periodicalArticle,
                                   title: "H", authors: [.literal("Chen, Y.-H.")], date: "2024"))
    }

    private func authors(_ citekey: String) throws -> [Author] {
        try XCTUnwrap(try reload().entries.first { $0.citekey == citekey }).authors
    }

    // spectra-scenario: person-resolution / Both faces surface the mark
    func testListingTagsOnlyTheInitialAsFamilyRow() throws {
        try seedInitialAsFamily()
        try store.writePerson(Person(key: "a-kay-brown", names: ["Kay Brown"]))
        try store.writePerson(Person(key: "z-k-bond", names: ["K. Bond"]))
        try store.writeEntry(Entry(id: UUID(), citekey: "k2025", type: .periodicalArticle,
                                   title: "K", authors: [.literal("K. Brown")], date: "2025"))
        let r = try runCLI(["resolve-people"])
        XCTAssertEqual(r.status, 0, r.output)
        let lines = r.output.split(separator: "\n").map(String.init)
        XCTAssertTrue(lines.contains { $0.contains("s2023[0]") && $0.contains(Self.initialTag) }, r.output)
        // 沒有標記的列要在場，否則「沒有標記」由整列消失也能成立
        XCTAssertTrue(lines.contains { $0.contains("h2024[0]") && !$0.contains("首字母當姓") }, r.output)
        // 歧義列的名單只標靠首字母命中的那一位（排在第二，免得「標第一位」也能過）
        XCTAssertTrue(lines.contains { $0.contains("2. z-k-bond") && $0.contains("⟨首字母當姓⟩") }, r.output)
        XCTAssertTrue(lines.contains { $0.contains("1. a-kay-brown") && !$0.contains("首字母當姓") }, r.output)
        // 頁尾的「補 alias」對被標的人不適用：那會讓別篇的同一個寫法直接升成 exact
        let foot = lines.first { $0.contains("〔首字母當姓〕") } ?? ""
        XCTAssertTrue(foot.contains("--judge") && foot.contains("不要補 alias"), r.output)
    }

    func testAmbiguityWithoutTheClassHasNoInitialAsFamilyFootnote() throws {
        try store.writePerson(Person(key: "wade-hill", names: ["Wade Hill"]))
        try store.writePerson(Person(key: "walt-hill", names: ["Walt Hill"]))
        try store.writeEntry(Entry(id: UUID(), citekey: "w2025", type: .periodicalArticle,
                                   title: "W", authors: [.literal("W. Hill")], date: "2025"))
        let r = try runCLI(["resolve-people"])
        XCTAssertEqual(r.status, 0, r.output)
        XCTAssertTrue(r.output.contains("〔寬鬆層〕"), r.output)
        XCTAssertFalse(r.output.contains("首字母當姓"), r.output)
    }

    // 只進一個排除清單，不代表另一項證據可以從列表消失
    func testInitialAsFamilyRowStillShowsItsUndecidedChecks() throws {
        try seedInitialAsFamily()
        let u = try runCLI(["resolve-people", "--undecided", "s2023:0:j-smith=查過，沒有機構資料"])
        XCTAssertEqual(u.status, 0, u.output)
        let r = try runCLI(["resolve-people", "--apply", "--tier", "initials"])
        XCTAssertEqual(r.status, 0, r.output)
        let row = r.output.split(separator: "\n").first { $0.contains("s2023[0]") }.map(String.init) ?? ""
        XCTAssertTrue(row.contains("首字母當姓") && row.contains("查過未決 1 次"), row)
        XCTAssertTrue(r.output.contains("只靠首字母當姓命中的候選 1 筆不套用"), r.output)
        XCTAssertFalse(r.output.contains("查過未決的候選"), "只進一個排除清單：\n\(r.output)")
        XCTAssertEqual(try authors("s2023"), [.literal("J. Stone")])
    }

    // spectra-scenario: person-resolution / Bulk apply at the initials tier leaves the marked candidate unapplied
    // spectra-scenario: person-resolution / Bulk apply at the initials tier leaves the marked candidate unapplied / Only the Chen row is applied
    func testBulkApplyLeavesTheInitialAsFamilyRowUnapplied() throws {
        try seedInitialAsFamily()
        let r = try runCLI(["resolve-people", "--apply", "--tier", "initials"])
        XCTAssertEqual(r.status, 0, r.output)
        XCTAssertEqual(try authors("h2024"), [.key("chen-yi-hau")])
        XCTAssertEqual(try authors("s2023"), [.literal("J. Stone")], r.output)
        // 只看排除清單那一段：上方候選列的標記也有 --judge，看整份輸出分不出來
        let section = r.output.components(separatedBy: "只靠首字母當姓命中的候選 1 筆不套用").dropFirst().joined()
        XCTAssertTrue(section.contains("s2023[0]") && section.contains("--judge"), r.output)
        XCTAssertFalse(section.contains("h2024[0]"), r.output)
        let load = try reload()
        XCTAssertTrue(load.people.first { $0.key == "j-smith" }!.references.isEmpty, "被排除的列不寫 verdict")
        XCTAssertFalse(load.people.first { $0.key == "chen-yi-hau" }!.references.isEmpty)
    }

    // 裸 --apply 的 tier 閘看的是排除後的套用集：只剩被排除的寬鬆列時不叫人去具名一個不會套用的 tier
    func testTierGateMessageCountsTheInitialAsFamilyRows() throws {
        try seedInitialAsFamily()
        let r = try runCLI(["resolve-people", "--apply"])
        XCTAssertNotEqual(r.status, 0, r.output)
        XCTAssertTrue(r.output.contains("initials 1"), "閘只數會套用的那一筆：\n\(r.output)")
        XCTAssertTrue(r.output.contains("另有 1 筆只靠首字母當姓命中的候選"), r.output)
    }

    // 閘看的是排除後的套用集：剩下的全是 exact 就放行，不因被排除的寬鬆列而要求具名 tier
    func testBareApplyPassesWhenOnlyTheInitialAsFamilyRowIsLoose() throws {
        try seedInitialAsFamily(withChen: false)
        try store.writePerson(Person(key: "olsson-ulf", names: ["Ulf Olsson"]))
        try store.writeEntry(Entry(id: UUID(), citekey: "o2021", type: .periodicalArticle,
                                   title: "O", authors: [.literal("Ulf Olsson")], date: "2021"))
        let r = try runCLI(["resolve-people", "--apply"])
        XCTAssertEqual(r.status, 0, r.output)
        XCTAssertEqual(try authors("o2021"), [.key("olsson-ulf")])
        XCTAssertEqual(try authors("s2023"), [.literal("J. Stone")])
        XCTAssertTrue(r.output.contains("只靠首字母當姓命中的候選 1 筆不套用"), r.output)
    }

    // spectra-scenario: person-resolution / Bulk apply at the initials tier leaves the marked candidate unapplied / Nothing left to apply
    func testBulkApplyWithOnlyAnInitialAsFamilyRowWritesNothing() throws {
        try seedInitialAsFamily(withChen: false)
        let r = try runCLI(["resolve-people", "--apply", "--tier", "initials"])
        XCTAssertNotEqual(r.status, 0, r.output)
        XCTAssertEqual(try authors("s2023"), [.literal("J. Stone")])
        XCTAssertTrue(try reload().people.allSatisfy { $0.references.isEmpty }, "零寫入也包括 verdict")
        XCTAssertTrue(r.output.contains("首字母當姓 1 筆"), "空套用集的訊息要報這一類的筆數：\n\(r.output)")
    }

    // spectra-scenario: person-resolution / Per-row judgement still writes a marked candidate
    // spectra-scenario: person-resolution / Per-row judgement still writes a marked candidate / Judge J. Stone for J. Smith
    func testJudgeStillWritesAnInitialAsFamilyRow() throws {
        try seedInitialAsFamily(withChen: false)
        let r = try runCLI(["resolve-people", "--judge", "s2023:0:j-smith=婚後改姓，ORCID 相同"])
        XCTAssertEqual(r.status, 0, r.output)
        XCTAssertEqual(try authors("s2023"), [.key("j-smith")])
        let p = try XCTUnwrap(try reload().people.first { $0.key == "j-smith" })
        XCTAssertTrue(p.references.contains { $0.field == "resolution-confirmed" && $0.value == "work:s2023 :: J. Stone" },
                      "\(p.references)")
    }

    func testCLIRejectByPositionIsRefusedForAnInitialAsFamilyRow() throws {
        try seedInitialAsFamily(withChen: false)
        let r = try runCLI(["resolve-people", "--reject", "s2023:0"])
        XCTAssertNotEqual(r.status, 0, r.output)
        XCTAssertTrue(r.output.contains("三段"), r.output)
        XCTAssertTrue(try reload().people.allSatisfy { $0.references.isEmpty }, r.output)
    }

    // spectra-scenario: person-resolution / A row in two exclusion classes is listed once
    // spectra-scenario: person-resolution / A row in two exclusion classes is listed once / Eliminated and marked
    func testRowInTwoExclusionClassesIsListedOnce() throws {
        try seedInitialAsFamily()
        try store.writePerson(Person(key: "j-sand", names: ["J. Sand"]))
        let refuted = try runCLI(["resolve-people", "--refute", "s2023:0:j-sand=機構不符"])
        XCTAssertEqual(refuted.status, 0, refuted.output)
        let r = try runCLI(["resolve-people", "--apply", "--tier", "initials"])
        XCTAssertEqual(r.status, 0, r.output)
        XCTAssertEqual(try authors("s2023"), [.literal("J. Stone")])
        // 列表一列＋排除清單一列＝2；排除清單只出現在淘汰而得那一類
        XCTAssertEqual(r.output.components(separatedBy: "s2023[0] 「J. Stone」 → j-smith").count - 1, 2, r.output)
        XCTAssertTrue(r.output.contains("淘汰而得的唯一候選 1 筆不套用"), r.output)
        XCTAssertFalse(r.output.contains("只靠首字母當姓命中的候選"), r.output)
        // 行尾只標優先序最高的一類；首字母當姓仍在 reason 裡說出來
        let row = r.output.split(separator: "\n").first { $0.contains("s2023[0]") }.map(String.init) ?? ""
        XCTAssertTrue(row.contains("⟨淘汰而得") && row.contains("首字母當姓"), row)
    }

    func testFilteredApplyExcludesDuplicateCitekeyAndWritesTheRest() throws {
        try store.writePerson(Person(key: "cheng-che", names: ["Che Cheng"]))
        try store.writePerson(Person(key: "olsson-ulf", names: ["Ulf Olsson"]))
        for title in ["A", "B"] {
            try store.writeEntry(Entry(id: UUID(), citekey: "c2020", type: .periodicalArticle,
                                       title: title, authors: [.literal("Che Cheng")], date: "2020"))
        }
        try store.writeEntry(Entry(id: UUID(), citekey: "b2021y", type: .periodicalArticle,
                                   title: "U", authors: [.literal("Ulf Olsson")], date: "2021"))
        let r = try runCLI(["resolve-people", "--apply", "--tier", "exact"])
        // 不斷言結束碼：重複 citekey 的 store 本來就重建不了 index（UNIQUE），寫入之後
        // 的 rebuild 必然失敗——那是既有行為（validate 另行報告），不是本測試要驗的
        let load = try reload()
        XCTAssertEqual(load.entries.filter { $0.citekey == "c2020" }.map(\.authors),
                       [[.literal("Che Cheng")], [.literal("Che Cheng")]], "重複 citekey 的兩筆都不動：\n\(r.output)")
        XCTAssertEqual(load.entries.first { $0.citekey == "b2021y" }!.authors, [.key("olsson-ulf")])
        XCTAssertTrue(r.output.contains("citekey 重複"), "要另列：\n\(r.output)")
    }

    /// #641：person 那一格同理——只住在 legacy、刪了回不來的 person（這個 store 不在 git 裡）不進篩選式批次，另列，
    /// 其餘照寫。沙箱：`AKASHIC_HOME` 指到一次性的暫存目錄。
    func testFilteredApplyExcludesAnUnwritablePersonAndWritesTheRest() throws {
        try store.writePerson(Person(key: "cheng-che", names: ["Che Cheng"]))
        try FileManager.default.createDirectory(at: store.peopleDir, withIntermediateDirectories: true)
        let legacy = store.personURL(key: "olsson-ulf")
        try PersonYAML.encode(Person(key: "olsson-ulf", names: ["Ulf Olsson"]))
            .write(to: legacy, atomically: true, encoding: .utf8)
        try store.writeEntry(Entry(id: UUID(), citekey: "a2020x", type: .periodicalArticle,
                                   title: "T", authors: [.literal("Che Cheng")], date: "2020"))
        try store.writeEntry(Entry(id: UUID(), citekey: "b2021y", type: .periodicalArticle,
                                   title: "U", authors: [.literal("Ulf Olsson")], date: "2021"))
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("akashic-641-home-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let personBefore = try Data(contentsOf: legacy)
        let r = try CLITestHarness.run(["resolve-people", "--apply", "--tier", "exact", "--library", root.path],
                                       env: ["AKASHIC_HOME": home.path])
        XCTAssertEqual(r.status, 0, r.output)
        let load = try reload()
        XCTAssertEqual(load.entries.first { $0.citekey == "a2020x" }?.authors, [.key("cheng-che")], "其餘照寫：\n\(r.output)")
        XCTAssertEqual(load.entries.first { $0.citekey == "b2021y" }?.authors, [.literal("Ulf Olsson")], r.output)
        XCTAssertEqual(try Data(contentsOf: legacy), personBefore)
        XCTAssertTrue(r.output.contains("person key 重複") && r.output.contains("olsson-ulf"), "要另列：\n\(r.output)")
    }

    /// #627 R3：judge 全部略過時沒有寫入——不印 ✓、不說「其餘已落地」、非零結束。
    func testJudgeAllSkippedExitsNonZeroWithoutClaimingWrites() throws {
        try store.writePerson(Person(key: "cheng-che", names: ["Che Cheng"]))
        for title in ["A", "B"] {
            try store.writeEntry(Entry(id: UUID(), citekey: "c2020", type: .periodicalArticle,
                                       title: title, authors: [.literal("Che Cheng")], date: "2020"))
        }
        let r = try runCLI(["resolve-people", "--judge", "c2020:0:cheng-che=論文機構相符"])
        XCTAssertNotEqual(r.status, 0, r.output)
        XCTAssertTrue(r.output.contains("本次沒有任何一筆寫入") && r.output.contains("index 未重建"), r.output)
        XCTAssertFalse(r.output.contains("✓"), r.output)
    }

    /// #627 R4：重跑一個已落地的判定是 no-op 成功，不是失敗。
    func testRerunningALandedJudgementIsANoOpSuccess() throws {
        try store.writePerson(Person(key: "cheng-che", names: ["Che Cheng"]))
        try store.writeEntry(Entry(id: UUID(), citekey: "cheng2020t", type: .periodicalArticle,
                                   title: "T", authors: [.literal("Che Cheng")], date: "2020"))
        XCTAssertEqual(try runCLI(["resolve-people", "--judge", "cheng2020t:0:cheng-che=機構相符"]).status, 0)
        let r = try runCLI(["resolve-people", "--judge", "cheng2020t:0:cheng-che=機構相符"])
        XCTAssertEqual(r.status, 0, r.output)
        XCTAssertTrue(r.output.contains("已是這個判定 1 筆"), r.output)
        XCTAssertFalse(r.output.contains("略過"), r.output)
    }

    /// #635：--judge 與 --refute 同用時整批拒絕，不只執行其中一條。
    func testJudgeWithRefuteIsRefused() throws {
        try store.writePerson(Person(key: "cheng-che", names: ["Che Cheng"]))
        try store.writeEntry(Entry(id: UUID(), citekey: "cheng2021u", type: .periodicalArticle,
                                   title: "U", authors: [.literal("Che Cheng"), .literal("Ulf Olsson")], date: "2021"))
        let r = try runCLI(["resolve-people", "--judge", "cheng2021u:0:cheng-che=x",
                            "--refute", "cheng2021u:1:cheng-che=y"])
        XCTAssertNotEqual(r.status, 0, r.output)
        XCTAssertTrue(r.output.contains("#635"), r.output)
        XCTAssertEqual(try reload().entries.first!.authors[0], .literal("Che Cheng"), "judge 也不得執行")
    }

    /// #635：--refute 與 --reject 同用也整批拒絕（CLI 的另一條參數路徑）。
    func testRefuteWithRejectIsRefused() throws {
        try store.writePerson(Person(key: "cheng-che", names: ["Che Cheng"]))
        try store.writeEntry(Entry(id: UUID(), citekey: "cheng2021u", type: .periodicalArticle,
                                   title: "U", authors: [.literal("Che Cheng")], date: "2021"))
        let r = try runCLI(["resolve-people", "--refute", "cheng2021u:0:cheng-che=y", "--reject", "cheng2021u:0:cheng-che"])
        XCTAssertNotEqual(r.status, 0, r.output)
        XCTAssertTrue(r.output.contains("#635"), r.output)
        XCTAssertFalse(try reload().people.first!.references.contains { $0.field == "resolution-rejected" })
    }

    /// #627：refute 全部略過時也非零結束（與 judge 同語意）；已是判定＋略過混在一批時以成功結束。
    func testRefuteAllSkippedExitsNonZeroAndMixedAlreadyJudgedSucceeds() throws {
        try store.writePerson(Person(key: "cheng-che", names: ["Che Cheng"]))
        try store.writeEntry(Entry(id: UUID(), citekey: "cheng2020t", type: .periodicalArticle,
                                   title: "T", authors: [.literal("Che Cheng")], date: "2020"))
        let skippedOnly = try runCLI(["resolve-people", "--refute", "nosuch2020:0:cheng-che=y"])
        XCTAssertNotEqual(skippedOnly.status, 0, skippedOnly.output)
        XCTAssertEqual(try runCLI(["resolve-people", "--judge", "cheng2020t:0:cheng-che=機構相符"]).status, 0)
        let mixed = try runCLI(["resolve-people", "--judge", "cheng2020t:0:cheng-che=機構相符",
                                "--judge", "nosuch2020:0:cheng-che=y"])
        XCTAssertEqual(mixed.status, 0, mixed.output)
        XCTAssertTrue(mixed.output.contains("已是這個判定 1 筆") && mixed.output.contains("略過 1 筆"), mixed.output)
    }

    /// fall-through：exact 唯一命中被否決 → initials 冒出另一個人（淘汰所得）。
    /// tier 閘看排除後的套用集，所以裸 --apply 不該為了一筆終究不套用的 initials 擋下整批。
    func testTierGateIgnoresEliminatedLooseSurvivor() throws {
        try store.writePerson(Person(key: "cheng-che", names: ["Che Cheng"]))
        try store.writePerson(Person(key: "cheng-chun-erh", names: ["Cheng, C."]))
        try store.writePerson(Person(key: "olsson-ulf", names: ["Ulf Olsson"]))
        try store.writeEntry(Entry(id: UUID(), citekey: "a2020x", type: .periodicalArticle,
                                   title: "T", authors: [.literal("Che Cheng")], date: "2020"))
        try store.writeEntry(Entry(id: UUID(), citekey: "b2021y", type: .periodicalArticle,
                                   title: "U", authors: [.literal("Ulf Olsson")], date: "2021"))
        XCTAssertEqual(try runCLI(["resolve-people", "--refute", "a2020x:0:cheng-che=機構不符"]).status, 0)
        let r = try runCLI(["resolve-people", "--apply"])
        XCTAssertEqual(r.status, 0, "寬鬆層只有淘汰所得時，tier 閘不該擋：\n\(r.output)")
        let load = try reload()
        XCTAssertEqual(load.entries.first { $0.citekey == "b2021y" }!.authors, [.key("olsson-ulf")])
        XCTAssertEqual(load.entries.first { $0.citekey == "a2020x" }!.authors, [.literal("Che Cheng")])
    }

    func testRejectAndApplyMutuallyExclusive() throws {
        try seedPersonCandidate()
        let r = try runCLI(["resolve-people", "--apply", "--reject", "a2020x:0"])
        XCTAssertNotEqual(r.status, 0, "同一次呼叫不可同時 apply 與 reject：\n\(r.output)")
    }

    // MARK: - resolve-organizations（同資訊形）

    private func seedOrgCandidate() throws {
        var p = Person(key: "che-cheng", names: ["Che Cheng"])
        p.profile.affiliations = TimelineOf([
            TemporalValue(value: .literal("統計科學研究所"), range: DateRange(start: "2022")),
        ])
        try store.writePerson(p)
        var org = Organization(key: "stat-sinica")
        org.names = TimelineOf([TemporalValue(value: "統計科學研究所",
                                              range: DateRange(start: "1987"))])
        try store.writeOrganization(org)
    }

    func testOrgRejectLandsInOrganizationYAML() throws {
        try seedOrgCandidate()
        let r = try runCLI(["resolve-organizations", "--reject", "--holder", "che-cheng"])
        XCTAssertEqual(r.status, 0, r.output)
        let load = try reload()
        let org = load.organizations.first { $0.key == "stat-sinica" }!
        XCTAssertTrue(org.references.contains {
            $0.field == "resolution-rejected" && $0.value == "person:che-cheng :: 統計科學研究所"
        }, "org verdict 要落 YAML：\(org.references)")
        // person 的 affiliation 不動（reject 不是套用）
        let p = load.people.first { $0.key == "che-cheng" }!
        if case .literal(let l)? = p.profile.affiliations.entries.first?.value {
            XCTAssertEqual(l, "統計科學研究所")
        } else {
            XCTFail("affiliation 不得被改寫成 .key：\(p.profile.affiliations)")
        }
        // 重列：三態計數 + 沉底標記
        let list = try runCLI(["resolve-organizations"])
        XCTAssertEqual(list.status, 0, list.output)
        XCTAssertTrue(list.output.contains("已否決 1"), list.output)
        XCTAssertTrue(list.output.contains("已否決"), "沉底列要有標記：\n\(list.output)")
    }

    /// #580：篩選式 --reject 與 --apply 同形——未指名目標 store 時拒絕、零寫入；--yes 知情放行。
    func testOrgFilteredRejectRequiresANamedTarget() throws {
        try seedOrgCandidate()
        let env = ["AKASHIC_LIBRARY": root.path, "HOME": root.path]
        let refused = try CLITestHarness.run(["resolve-organizations", "--reject", "--holder", "che-cheng"], env: env)
        XCTAssertNotEqual(refused.status, 0, refused.output)
        XCTAssertTrue(refused.output.contains("resolve-organizations --reject 拒絕執行：未指名目標 store"), refused.output)
        XCTAssertFalse(try reload().organizations.first { $0.key == "stat-sinica" }!.references
            .contains { $0.field == "resolution-rejected" }, "被閘擋下時零寫入")
        let ok = try CLITestHarness.run(["resolve-organizations", "--reject", "--holder", "che-cheng", "--yes"], env: env)
        XCTAssertEqual(ok.status, 0, ok.output)
        XCTAssertTrue(try reload().organizations.first { $0.key == "stat-sinica" }!.references
            .contains { $0.field == "resolution-rejected" })
    }

    /// #580：resolve-venues 的逐 id 寫入腿與 authorize-names 的全庫 --apply 同樣要指名目標 store——閘防的是寫錯
    /// store，從錯的 store 列出來的 id 在錯的 store 上全部對得上（比照 enrich）。
    func testResolveVenuesAndAuthorizeNamesRequireANamedTarget() throws {
        let env = ["AKASHIC_LIBRARY": root.path, "HOME": root.path]
        let venues = try CLITestHarness.run(["resolve-venues", "--demote", "x2020a:0"], env: env)
        XCTAssertNotEqual(venues.status, 0, venues.output)
        XCTAssertTrue(venues.output.contains("resolve-venues --demote 拒絕執行：未指名目標 store"), venues.output)
        let names = try CLITestHarness.run(["authorize-names", "--apply", "--judgement", "逐筆看過提名"], env: env)   // #564：--apply 必附理由
        XCTAssertNotEqual(names.status, 0, names.output)
        XCTAssertTrue(names.output.contains("authorize-names --apply 拒絕執行：未指名目標 store"), names.output)
        XCTAssertTrue(venues.output.contains("這個寫入沒有 dry-run"), "逐 id 腿沒有 dry-run，不得叫人去跑：\(venues.output)")
        let orgUndecided = try CLITestHarness.run(["resolve-organizations", "--undecided", "x@y=z"], env: env)
        XCTAssertTrue(orgUndecided.output.contains("resolve-organizations --undecided 拒絕執行"), orgUndecided.output)
        let listing = try CLITestHarness.run(["resolve-venues"], env: env)
        XCTAssertEqual(listing.status, 0, listing.output)
        XCTAssertFalse(listing.output.contains("拒絕執行"), "不帶寫入腿的列表不得被閘擋：\(listing.output)")
    }

    /// #653 裁決：不可逆的寫入（合併＋刪檔、改名、格式遷移）要指名目標 store。有乾跑的指向乾跑旗標，
    /// 沒有乾跑的（rename）不得叫人去跑一個不存在的 dry-run；乾跑本身不寫東西，不閘。
    func testIrreversibleCommandsRequireANamedTarget() throws {
        let env = ["AKASHIC_LIBRARY": root.path, "HOME": root.path, "AKASHIC_HOME": root.path]
        let cases: [(args: [String], command: String, hint: String)] = [
            (["resolve-divergence", "00000000-0000-0000-0000-000000000000", "--survivor", "x"], "resolve-divergence", "加 --dry-run"),
            (["migrate"], "migrate", "加 --dry-run"),
            (["migrate-provenance"], "migrate-provenance", "加 --dry-run"),
            (["rename", "a2020x", "b2020x"], "rename", "沒有只列候選的模式"),
            (["rename-person", "a-b", "c-d"], "rename-person", "沒有只列候選的模式"),
        ]
        for c in cases {
            let r = try CLITestHarness.run(c.args, env: env)
            XCTAssertNotEqual(r.status, 0, "\(c.args)：\(r.output)")
            XCTAssertTrue(r.output.contains("\(c.command) 拒絕執行：未指名目標 store"), "\(c.args)：\(r.output)")
            XCTAssertTrue(r.output.contains(c.hint), "\(c.args) 的出路要說對：\(r.output)")
        }
        for args in [["migrate", "--dry-run"], ["migrate-provenance", "--dry-run"]] {
            let r = try CLITestHarness.run(args, env: env)
            XCTAssertFalse(r.output.contains("拒絕執行"), "乾跑不寫東西，不得被閘擋——\(args)：\(r.output)")
        }
    }

    /// 全庫盲掃否決是把一次判斷放大成批次動作——reject 必須帶收窄條件。
    func testOrgRejectRequiresNarrowing() throws {
        try seedOrgCandidate()
        let r = try runCLI(["resolve-organizations", "--reject"])
        XCTAssertNotEqual(r.status, 0, r.output)
    }
}
