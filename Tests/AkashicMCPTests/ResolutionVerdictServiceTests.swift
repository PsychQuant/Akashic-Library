import XCTest
@testable import AkashicCore
@testable import AkashicStoreIO
@testable import AkashicEntity
@testable import AkashicMCPKit

/// #232 task 4.1/4.2：resolve 面的 verdict 動作（design D6）與呈現形狀（design D7）。
/// reject 顯式、apply 同動作寫 confirmed、計數三態、已否決沉底不隱藏、無比率欄位。
final class ResolutionVerdictServiceTests: XCTestCase {
    var root: URL!
    var service: AkashicService!
    var fakeHome: URL!
    var env: [String: String] { ["AKASHIC_HOME": fakeHome.path] }

    override func setUpWithError() throws {
        fakeHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("akashic-home-\(UUID().uuidString)")
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("akashic-verdict-\(UUID().uuidString)")
        let store = LibraryStore(root: root)
        try store.ensureLayout()
        for sub in ["entries", "people"] {
            try FileManager.default.createDirectory(
                at: root.appendingPathComponent(sub), withIntermediateDirectories: true)
        }
        // 兩個候選：a2020x 與 b2021y 都有 literal "Che Cheng" → 各對到 cheng-che
        try store.writeEntry(Entry(id: UUID(), citekey: "a2020x", type: .periodicalArticle,
                                   title: "T", authors: [.literal("Che Cheng")], date: "2020"))
        try store.writeEntry(Entry(id: UUID(), citekey: "b2021y", type: .periodicalArticle,
                                   title: "U", authors: [.literal("Che Cheng")], date: "2021"))
        try store.writePerson(Person(key: "cheng-che", names: ["Che Cheng"]))
        service = AkashicService(root: root, environment: env)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.removeItem(at: fakeHome)
    }

    private func json(_ s: String) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: Data(s.utf8)) as! [String: Any]
    }

    private func person() throws -> Person {
        try LibraryStore(root: root).load().people.first { $0.key == "cheng-che" }!
    }

    // MARK: - #303 task 3.1：tier 欄（design D4，additive）

    func testCandidateRowsCarryTierAndSortByConfidence() throws {
        // 追加一筆 token 重排形：alias「Che Cheng」↔ literal「Cheng Che」
        try LibraryStore(root: root).writeEntry(
            Entry(id: UUID(), citekey: "c2022z", type: .periodicalArticle,
                  title: "V", authors: [.literal("Cheng Che")], date: "2022"))
        let out = try json(try service.resolvePeople(apply: nil))
        let rows = out["candidates"] as! [[String: Any]]
        let tierByCitekey = Dictionary(uniqueKeysWithValues:
            rows.map { ($0["citekey"] as! String, $0["tier"] as! String) })
        XCTAssertEqual(tierByCitekey["a2020x"], "exact")
        XCTAssertEqual(tierByCitekey["c2022z"], "reorder")
        // 信心降冪：exact 列全部排在 reorder 列之前（design D4）
        let tiers = rows.map { $0["tier"] as! String }
        XCTAssertEqual(tiers, ["exact", "exact", "reorder"])
    }

    // MARK: - R1-fix B8：id 釘 person（3-part），改指必須顯式失敗

    // #624：淘汰而得的唯一候選在 MCP 列表上是結構化欄位（兩面同一個事實）
    func testCandidateRowsCarryEliminatedPairings() throws {
        let plain = try json(try service.resolvePeople(apply: nil))
        let plainRows = plain["candidates"] as! [[String: Any]]
        XCTAssertFalse(plainRows.isEmpty)
        XCTAssertEqual(Set(plainRows.map { $0["eliminatedPairings"] as? Int }), [0],
                       "沒有否決史的候選帶 0：\(plainRows)")

        try LibraryStore(root: root).writePerson(Person(key: "cheng-che-2", names: ["Che Cheng"]))
        _ = try service.resolvePeople(apply: nil, refute: ["a2020x:0:cheng-che=機構不符"])
        let out = try json(try service.resolvePeople(apply: nil))
        let rows = out["candidates"] as! [[String: Any]]
        let a = rows.first { ($0["citekey"] as? String) == "a2020x" }
        XCTAssertEqual(a?["personKey"] as? String, "cheng-che-2", "\(rows)")
        XCTAssertEqual(a?["eliminatedPairings"] as? Int, 1, "\(rows)")
    }

    // #624 R2 verify：重複 citekey 下兩個位置共用同一個三段 id——拒絕，不取第一筆
    func testPinnedIDSharedByDuplicateCitekeyIsRefused() throws {
        // 否決直接寫進 cheng-che 的記錄——用 --refute 定位重複 citekey 的位置取決於
        // 兩筆 entry 的排序（UUID），會讓這支測試時綠時紅
        let store = LibraryStore(root: root)
        var chengChe = Person(key: "cheng-che", names: ["Che Cheng"])
        chengChe.references = [ResolutionLedger.record(
            .rejected, holderKind: .work, holder: "c2020", literal: "Che Cheng",
            rule: ResolutionLedger.judgedRule, statement: "機構不符")]
        try store.writePerson(chengChe)
        try store.writePerson(Person(key: "cheng-che-2", names: ["Che Cheng", "Chester Cheng"]))
        try store.writeEntry(Entry(id: UUID(), citekey: "c2020", type: .periodicalArticle,
                                   title: "V", authors: [.literal("Che Cheng")], date: "2020"))
        try store.writeEntry(Entry(id: UUID(), citekey: "c2020", type: .periodicalArticle,
                                   title: "W", authors: [.literal("Chester Cheng")], date: "2020"))
        XCTAssertThrowsError(try service.resolvePeople(apply: ["c2020:0:cheng-che-2"])) { err in
            XCTAssertTrue("\(err)".contains("citekey 重複"), "\(err)")
        }
        let p = try LibraryStore(root: root).load().people.first { $0.key == "cheng-che-2" }!
        XCTAssertFalse(p.references.contains { $0.field == "resolution-confirmed" },
                       "不得替任何一列寫 verdict：\(p.references)")
    }

    // #624 R1 verify：兩段 legacy id 只指到位置，沒點名人——對淘汰所得拒絕；三段形照寫
    func testTwoSegmentIDRefusesEliminatedSurvivorButPinnedIDWrites() throws {
        try LibraryStore(root: root).writePerson(Person(key: "cheng-che-2", names: ["Che Cheng"]))
        _ = try service.resolvePeople(apply: nil, refute: ["a2020x:0:cheng-che=機構不符"])
        XCTAssertThrowsError(try service.resolvePeople(apply: ["a2020x:0"])) { err in
            XCTAssertTrue("\(err)".contains("三段"), "\(err)")
        }
        let untouched = try LibraryStore(root: root).load().entries.first { $0.citekey == "a2020x" }!
        XCTAssertEqual(untouched.authors, [.literal("Che Cheng")])

        _ = try service.resolvePeople(apply: ["a2020x:0:cheng-che-2"])
        let load = try LibraryStore(root: root).load()
        XCTAssertEqual(load.entries.first { $0.citekey == "a2020x" }!.authors, [.key("cheng-che-2")],
                       "三段形是顯式點名，照寫")
        let p = load.people.first { $0.key == "cheng-che-2" }!
        XCTAssertTrue(p.references.contains {
            $0.field == "resolution-confirmed" && $0.value == "work:a2020x :: Che Cheng" })
    }

    // MARK: - #760：只靠首字母當姓命中的候選

    private func seedInitialAsFamily() throws {
        let store = LibraryStore(root: root)
        try store.writePerson(Person(key: "j-smith", names: ["J. Smith"]))
        try store.writePerson(Person(key: "chen-yi-hau", names: ["Chen, Yi-Hau"]))
        for (ck, literal) in [("s2023", "J. Stone"), ("h2024", "Chen, Y.-H.")] {
            try store.writeEntry(Entry(id: UUID(), citekey: ck, type: .periodicalArticle,
                                       title: ck, authors: [.literal(literal)], date: "2023"))
        }
    }

    // spectra-scenario: person-resolution / Both faces surface the mark
    // spectra-scenario: person-resolution / Both faces surface the mark / MCP rows carry the field
    func testRowsCarryInitialAsFamilyOnly() throws {
        try seedInitialAsFamily()
        // 歧義列：K. Brown 靠真的姓命中 a-kay-brown、靠首字母命中 z-k-bond（排在第二）；W. Hill 的兩個人都靠真的姓
        let store = LibraryStore(root: root)
        try store.writePerson(Person(key: "a-kay-brown", names: ["Kay Brown"]))
        try store.writePerson(Person(key: "z-k-bond", names: ["K. Bond"]))
        try store.writeEntry(Entry(id: UUID(), citekey: "k2025", type: .periodicalArticle,
                                   title: "K", authors: [.literal("K. Brown")], date: "2025"))
        try store.writePerson(Person(key: "walt-hill", names: ["Walt Hill"]))
        try store.writePerson(Person(key: "wade-hill", names: ["Wade Hill"]))
        try store.writeEntry(Entry(id: UUID(), citekey: "w2025", type: .periodicalArticle,
                                   title: "W", authors: [.literal("W. Hill")], date: "2025"))
        let out = try json(try service.resolvePeople(apply: nil))
        let rows = out["candidates"] as! [[String: Any]]
        let mark = Dictionary(uniqueKeysWithValues: rows.map { ($0["citekey"] as! String, $0["initialAsFamilyOnly"] as? Bool) })
        XCTAssertEqual(mark["s2023"], true, "\(rows)")
        XCTAssertEqual(mark["h2024"], false, "\(rows)")
        XCTAssertEqual(mark["a2020x"], false, "其他層的列也帶這個鍵：\(rows)")

        let amb = try XCTUnwrap((out["ambiguities"] as! [[String: Any]]).first { $0["citekey"] as? String == "k2025" })
        let people = out["people"] as! [String: [String: Any]]
        let marked = try XCTUnwrap(amb["initialAsFamilyOnlyRefs"] as? [String], "\(amb)")
        XCTAssertEqual(marked.map { people[$0]?["key"] as? String }, ["z-k-bond"], "\(amb)")
        XCTAssertEqual((amb["personRefs"] as? [String])?.count, 2)
        let plain = try XCTUnwrap((out["ambiguities"] as! [[String: Any]]).first { $0["citekey"] as? String == "w2025" })
        XCTAssertEqual(plain["initialAsFamilyOnlyRefs"] as? [String], [], "沒有人屬於這一類時送空陣列，不省略：\(plain)")
    }

    // spectra-scenario: person-resolution / A position-only identifier cannot reach a marked candidate
    // spectra-scenario: person-resolution / A position-only identifier cannot reach a marked candidate / MCP apply by position is refused
    func testTwoSegmentIDRefusesInitialAsFamilyButPinnedIDWrites() throws {
        try seedInitialAsFamily()
        let authors = { try LibraryStore(root: self.root).load().entries.first { $0.citekey == "s2023" }!.authors }
        for call in [{ try self.service.resolvePeople(apply: ["s2023:0"], confirmTiers: ["initials"]) },
                     { try self.service.resolvePeople(apply: nil, reject: ["s2023:0"]) }] {
            XCTAssertThrowsError(try call()) { err in
                XCTAssertTrue("\(err)".contains("三段") && "\(err)".contains("首字母"), "\(err)")
            }
        }
        // 同一腿裡先放一個合法的 id：整腿拒絕，合法的那一筆也不寫
        XCTAssertThrowsError(try service.resolvePeople(apply: ["h2024:0:chen-yi-hau", "s2023:0"], confirmTiers: ["initials"]))
        XCTAssertThrowsError(try service.resolvePeople(apply: nil, reject: ["h2024:0:chen-yi-hau", "s2023:0"]))
        XCTAssertEqual(try LibraryStore(root: root).load().entries.first { $0.citekey == "h2024" }!.authors, [.literal("Chen, Y.-H.")])
        XCTAssertEqual(try authors(), [.literal("J. Stone")])
        XCTAssertTrue(try LibraryStore(root: root).load().people.allSatisfy { $0.references.isEmpty }, "拒絕時不寫 verdict")

        // 一般 initials 候選的兩段 id 不受影響（只擋這一類）
        _ = try service.resolvePeople(apply: ["h2024:0"], confirmTiers: ["initials"])
        _ = try service.resolvePeople(apply: ["s2023:0:j-smith"], confirmTiers: ["initials"])
        XCTAssertEqual(try authors(), [.key("j-smith")], "三段形是顯式點名，照寫")
    }

    func testPinnedRejectStillWorksForAnInitialAsFamilyCandidate() throws {
        try seedInitialAsFamily()
        _ = try service.resolvePeople(apply: nil, reject: ["s2023:0:j-smith"])
        let load = try LibraryStore(root: root).load()
        XCTAssertEqual(load.entries.first { $0.citekey == "s2023" }!.authors, [.literal("J. Stone")])
        XCTAssertTrue(load.people.first { $0.key == "j-smith" }!.references.contains {
            $0.field == "resolution-rejected" && $0.value == "work:s2023 :: J. Stone" })
    }

    func testListedIDsArePinnedWithPersonKey() throws {
        let out = try json(try service.resolvePeople(apply: nil))
        let ids = (out["candidates"] as! [[String: Any]]).map { $0["id"] as! String }
        XCTAssertTrue(ids.contains("a2020x:0:cheng-che"), "\(ids)")
    }

    func testStalePinnedIDRefusesWhenNominationRetargeted() throws {
        // 釘住的 person 與現行提名不符 → 顯式拒絕、指名兩造（不安靜套到新對象）
        XCTAssertThrowsError(
            try service.resolvePeople(apply: ["a2020x:0:someone-else"])) { err in
            let msg = String(describing: err)
            XCTAssertTrue(msg.contains("已改指") && msg.contains("cheng-che"), msg)
        }
        // 沒有任何寫入發生
        let e = try LibraryStore(root: root).load().entries.first { $0.citekey == "a2020x" }!
        XCTAssertEqual(e.authors, [.literal("Che Cheng")])
    }

    // MARK: - #308：references 的 append-only 寫入面

    func testUpdatePersonAppendsRetrievalReference() throws {
        let refs: [[String: Any]] = [[
            "field": "orcid",
            "kind": "retrieval",
            "url": "https://orcid.org/0000-0001-2345-6789",
            "retrieved": "2026-08-17",
            "status": 200,
            "content": "sha256:" + String(repeating: "ab", count: 32),
        ]]
        _ = try service.updatePerson(
            key: "cheng-che",
            fields: ["orcid": "0000-0001-2345-6789", "references": refs], dryRun: false)
        let p = try person()
        XCTAssertEqual(p.references.count, 1)
        XCTAssertEqual(p.references.first?.field, "orcid")
        // 冪等：同一筆再 append 不重複
        _ = try service.updatePerson(key: "cheng-che",
                                     fields: ["references": refs], dryRun: false)   // orcid 已在
        XCTAssertEqual(try person().references.count, 1, "append 冪等")
    }

    func testUpdatePersonRefusesVerdictFieldReferences() throws {
        let refs: [[String: Any]] = [[
            "field": "resolution-confirmed",
            "value": "work:a2020x :: Che Cheng",
            "kind": "judgement",
            "statement": "偽造判定",
        ]]
        XCTAssertThrowsError(try service.updatePerson(
            key: "cheng-che", fields: ["references": refs], dryRun: false)) { err in
            XCTAssertTrue(String(describing: err).contains("resolve"),
                          "verdict 欄位對只能經 resolve 流程寫：\(err)")
        }
        XCTAssertTrue(try person().references.isEmpty)
    }

    // MARK: - #307：MCP apply 的 tier-acknowledgment

    func testLooseTierApplyRequiresTierAcknowledgment() throws {
        try LibraryStore(root: root).writeEntry(
            Entry(id: UUID(), citekey: "c2022z", type: .periodicalArticle,
                  title: "V", authors: [.literal("Cheng Che")], date: "2022"))
        // 寬鬆 tier（reorder）候選、未帶 confirmTiers → 拒絕並指名缺席 tier
        XCTAssertThrowsError(
            try service.resolvePeople(apply: ["c2022z:0:cheng-che"])) { err in
            let msg = String(describing: err)
            XCTAssertTrue(msg.contains("reorder") && msg.contains("confirm_tiers"), msg)
        }
        // 零寫入
        let e = try LibraryStore(root: root).load().entries.first { $0.citekey == "c2022z" }!
        XCTAssertEqual(e.authors, [.literal("Cheng Che")])
        // 帶承認 → 落地
        let out = try json(try service.resolvePeople(
            apply: ["c2022z:0:cheng-che"], confirmTiers: ["reorder"]))
        XCTAssertEqual(out["applied"] as? [String], ["c2022z:0:cheng-che"])
    }

    func testExactApplyNeedsNoAcknowledgment() throws {
        let out = try json(try service.resolvePeople(apply: ["a2020x:0:cheng-che"]))
        XCTAssertEqual((out["applied"] as? [String])?.count, 1, "\(out)")
    }

    // MARK: - R1-fix B2：loose-tier verdict 帶 tier 導出的 rule

    func testLooseTierApplyWritesTierDerivedRule() throws {
        try LibraryStore(root: root).writeEntry(
            Entry(id: UUID(), citekey: "c2022z", type: .periodicalArticle,
                  title: "V", authors: [.literal("Cheng Che")], date: "2022"))
        _ = try service.resolvePeople(apply: ["c2022z:0"], confirmTiers: ["reorder"])
        let p = try person()
        let ref = try XCTUnwrap(p.references.first {
            $0.field == "resolution-confirmed" && ($0.value ?? "").contains("c2022z") })
        guard case .judgement(let statement, _) = ref.kind else { return XCTFail() }
        XCTAssertTrue(statement.hasSuffix("[rule: author-name-reorder]"),
                      "reorder tier 的 apply 不得寫進 exact 的校準史：\(statement)")
    }

    // MARK: - task 4.1：reject 寫 verdict、entry 不動；apply 同動作寫 confirmed

    func testRejectWritesVerdictAndLeavesEntryUntouched() throws {
        _ = try service.resolvePeople(apply: nil, reject: ["a2020x:0"])
        let p = try person()
        let refs = p.references.filter { $0.field == "resolution-rejected" }
        XCTAssertEqual(refs.map(\.value), ["work:a2020x :: Che Cheng"])
        // entry 完全不動——reject 是 verdict，不是套用
        let e = try LibraryStore(root: root).load().entries.first { $0.citekey == "a2020x" }!
        XCTAssertEqual(e.authors, [.literal("Che Cheng")])
        // 重跑 resolve：該配對從 active candidates 消失（resolver 跳過），
        // 沉底進頂層 `rejected` 陣列（verify 修訂：獨立成段，candidates 形狀均勻）
        let out = try json(try service.resolvePeople(apply: nil))
        let active = out["candidates"] as! [[String: Any]]
        XCTAssertEqual(active.map { $0["id"] as? String }, ["b2021y:0:cheng-che"])   // B8：id 釘 person
        let sunk = out["rejected"] as! [[String: Any]]
        XCTAssertEqual(sunk.map { $0["citekey"] as? String }, ["a2020x"])
    }

    func testApplyWritesConfirmedReferenceInSameOperation() throws {
        _ = try service.resolvePeople(apply: ["a2020x:0"])
        let p = try person()
        let refs = p.references.filter { $0.field == "resolution-confirmed" }
        XCTAssertEqual(refs.map(\.value), ["work:a2020x :: Che Cheng"])
        let e = try LibraryStore(root: root).load().entries.first { $0.citekey == "a2020x" }!
        XCTAssertEqual(e.authors, [.key("cheng-che")], "apply 的既有行為不變")
    }

    func testNoRowIDMeansNoWrites() throws {
        _ = try service.resolvePeople(apply: nil, reject: nil)
        _ = try service.resolvePeople(apply: nil, reject: [])
        XCTAssertTrue(try person().references.isEmpty, "無 rowID 不發生任何寫入")
    }

    func testRejectUnknownRowIDFailsLoud() throws {
        XCTAssertThrowsError(try service.resolvePeople(apply: nil, reject: ["nope:9"]))
        XCTAssertTrue(try person().references.isEmpty)
    }

    // MARK: - task 4.2：呈現形狀（design D7）

    func testCountsSinkSectionPendingTotalAndNoRatioKeys() throws {
        _ = try service.resolvePeople(apply: nil, reject: ["a2020x:0"])
        let out = try json(try service.resolvePeople(apply: nil))
        // candidates 形狀均勻（每列都有 id/reason），已否決獨立成段帶標記與分母
        let rows = out["candidates"] as! [[String: Any]]
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0]["citekey"] as? String, "b2021y")
        XCTAssertNotNil(rows[0]["id"]); XCTAssertNotNil(rows[0]["reason"])
        XCTAssertEqual(out["candidateTotal"] as? Int, 1, "candidateTotal 與陣列一致")
        let sunk = out["rejected"] as! [[String: Any]]
        XCTAssertEqual(sunk.count, 1)
        XCTAssertEqual(sunk[0]["citekey"] as? String, "a2020x")
        XCTAssertEqual(sunk[0]["verdict"] as? String, "rejected")
        XCTAssertNil(sunk[0]["id"], "已否決列不可攜 apply 把手")
        XCTAssertEqual(out["rejectedTotal"] as? Int, 1)
        // 三態計數掛在候選列上（該列所屬 rule 的計數）
        let counts = rows[0]["counts"] as! [String: Any]
        XCTAssertEqual(counts["confirmed"] as? Int, 0)
        XCTAssertEqual(counts["rejected"] as? Int, 1)
        XCTAssertEqual(counts["pending"] as? Int, 1)
        // 未處理量頂層可見（censoring 不可隱藏）
        XCTAssertEqual(out["pendingTotal"] as? Int, 1)
        // 形狀上不存在比率欄位——遞迴掃全部鍵名
        var keys: [String] = []
        func collect(_ v: Any) {
            if let d = v as? [String: Any] { d.forEach { keys.append($0.key); collect($0.value) } }
            if let a = v as? [Any] { a.forEach(collect) }
        }
        collect(out)
        for k in keys {
            let lower = k.lowercased()
            XCTAssertFalse(lower.contains("ratio") || lower.contains("percent")
                           || lower.contains("probability") || lower.contains("confidence"),
                           "形狀上不得有比率／機率欄位：\(k)")
        }
    }

    /// #272 解禁（原 verify A 的禁令）：組合呼叫改兩段式——reject 腿完整提交後
    /// apply 腿重載重解析。**原事故形（stale 蓋寫）是本測試的核心斷言**：reject
    /// 剛寫的 verdict 必須在 apply 腿之後仍在（v1 的 bug 正是它被抹掉）。
    func testApplyAndRejectInOneCallReportsPerLeg() throws {
        let out = try json(try service.resolvePeople(apply: ["b2021y:0"],
                                                     reject: ["a2020x:0"]))
        let legs = out["legs"] as? [String: Any]
        XCTAssertNotNil(legs, "組合呼叫要按腿回報：\(out)")
        let rejectLeg = legs?["reject"] as? [String: Any]
        let applyLeg = legs?["apply"] as? [String: Any]
        XCTAssertEqual(rejectLeg?["rejected"] as? [String], ["a2020x:0:cheng-che"])   // R4-8 pinned 回音
        XCTAssertEqual(applyLeg?["applied"] as? [String], ["b2021y:0:cheng-che"])   // R3-1：applied 回音同列表用 pinned 形
        // 原事故形不再現：兩個 verdict 都在（reject 沒被 apply 的整檔改寫抹掉）
        let (vs, _) = ResolutionLedger.verdicts(references: try person().references)
        XCTAssertEqual(vs.count, 2, "reject 與 confirm 都要存活：\(vs)")
        XCTAssertTrue(vs.contains { $0.kind == .rejected && $0.holder == "a2020x" })
        XCTAssertTrue(vs.contains { $0.kind == .confirmed && $0.holder == "b2021y" })
    }

    /// 同一列兩邊都點到：reject 腿贏（先提交），apply 腿以 skippedBecauseRejected
    /// 回報——不是錯誤（LLM 一次 triage 常見）。
    /// R3-fix R4-1a：同列「reject A＋apply B（pinned 到不同 person）」——B 不得
    /// 被誤標 skipped；apply 腿在寫入後快照重解析，B 成立即落地。
    func testSameRowRejectAAndApplyBIsNotSkipped() throws {
        // A（cheng-che）exact 可達；B（cheng-che-2）僅 reorder 可達——
        // 初始提名是 A；reject A 後 fall-through 提名 B，同列 apply B 應落地
        try LibraryStore(root: root).writePerson(
            Person(key: "cheng-che-2", names: ["Cheng Che"]))
        let out = try json(try service.resolvePeople(
            apply: ["a2020x:0:cheng-che-2"],
            reject: ["a2020x:0:cheng-che"],
            confirmTiers: ["reorder"]))   // #307：B 是 reorder 提名，顯式承認
        let legs = out["legs"] as! [String: Any]
        let applyLeg = legs["apply"] as! [String: Any]
        XCTAssertNil(applyLeg["skippedBecauseRejected"],
                     "pinned 到不同 person 的同列 apply 不是同一配對：\(applyLeg)")
        XCTAssertEqual((applyLeg["applied"] as? [String])?.count, 1, "\(applyLeg)")
        let e = try LibraryStore(root: root).load().entries.first { $0.citekey == "a2020x" }!
        XCTAssertEqual(e.authors, [.key("cheng-che-2")])
    }

    /// R2-fix R3-1：三段 pinned id 下兩腿協調照常——跨腿比對以 rowID 前綴為準。
    func testCombinedLegsWorkWithPinnedIDs() throws {
        let out = try json(try service.resolvePeople(
            apply: ["a2020x:0:cheng-che", "b2021y:0:cheng-che"],
            reject: ["a2020x:0:cheng-che"]))
        let legs = out["legs"] as! [String: Any]
        let applyLeg = legs["apply"] as! [String: Any]
        XCTAssertEqual(applyLeg["skippedBecauseRejected"] as? [String],
                       ["a2020x:0:cheng-che"], "\(applyLeg)")
        XCTAssertEqual(applyLeg["applied"] as? [String], ["b2021y:0:cheng-che"],
                       "同批其他合法 apply 必須落地——R2 headline 的回歸守衛")
        let e = try LibraryStore(root: root).load().entries.first { $0.citekey == "b2021y" }!
        XCTAssertEqual(e.authors, [.key("cheng-che")])
    }

    func testSameRowInBothLegsIsSkippedNotError() throws {
        let out = try json(try service.resolvePeople(apply: ["a2020x:0"],
                                                     reject: ["a2020x:0"]))
        let legs = out["legs"] as! [String: Any]
        let applyLeg = legs["apply"] as! [String: Any]
        XCTAssertEqual(applyLeg["skippedBecauseRejected"] as? [String], ["a2020x:0"])
        XCTAssertEqual((applyLeg["applied"] as? [String]) ?? [], [])
        let (vs, _) = ResolutionLedger.verdicts(references: try person().references)
        XCTAssertEqual(vs.count, 1)
        XCTAssertEqual(vs.first?.kind, .rejected, "reject 腿先提交、apply 不得覆蓋")
    }

    /// apply 腿失敗不得掩蓋 reject 已提交的事實——錯誤收容進 legs.apply.error。
    func testApplyLegFailureDoesNotHideCommittedReject() throws {
        let out = try json(try service.resolvePeople(apply: ["stale-id:9"],
                                                     reject: ["a2020x:0"]))
        let legs = out["legs"] as! [String: Any]
        XCTAssertEqual((legs["reject"] as? [String: Any])?["rejected"] as? [String],
                       ["a2020x:0:cheng-che"], "reject 已提交（R4-8：回音三段 pinned 形）")
        let applyLeg = legs["apply"] as! [String: Any]
        XCTAssertNotNil(applyLeg["error"], "apply 腿的失敗要按腿收容：\(applyLeg)")
        let (vs, _) = ResolutionLedger.verdicts(references: try person().references)
        XCTAssertEqual(vs.first?.kind, .rejected, "reject 的寫入不受 apply 失敗影響")
    }

    /// verify F／S-6：重複 rowID 曾寫出 N 筆相同 verdict、計數灌水 N 倍。
    func testDuplicateRowIDsWriteExactlyOneVerdict() throws {
        _ = try service.resolvePeople(apply: nil,
                                      reject: ["a2020x:0", "a2020x:0", "a2020x:0"])
        let refs = try person().references.filter { $0.field == "resolution-rejected" }
        XCTAssertEqual(refs.count, 1, "同配對只落一筆：\(refs)")
        let out = try json(try service.resolvePeople(apply: nil))
        let counts = (out["candidates"] as! [[String: Any]])[0]["counts"] as! [String: Any]
        XCTAssertEqual(counts["rejected"] as? Int, 1, "計數不得灌水")
    }

    /// verify NEW-2：format < 8 的 store——reject 硬擋（指路訊息）、apply 照常
    /// 歸戶但 verdict 跳過並揭露。
    func testFormatGateRefusesRejectAndSkipsConfirm() throws {
        try StoreVersion.write(root: root, format: 7)
        XCTAssertThrowsError(try service.resolvePeople(apply: nil, reject: ["a2020x:0"])) { e in
            let msg = (e as? LocalizedError)?.errorDescription ?? "\(e)"
            XCTAssertTrue(msg.contains("format") && msg.contains("8"), msg)
        }
        let out = try json(try service.resolvePeople(apply: ["a2020x:0"]))
        XCTAssertNotNil(out["verdictsSkipped"], "verdict 跳過必須揭露：\(out)")
        let load = try LibraryStore(root: root).load()
        XCTAssertEqual(load.entries.first { $0.citekey == "a2020x" }?.authors,
                       [.key("cheng-che")], "apply 本身照常")
        XCTAssertTrue(load.people.first { $0.key == "cheng-che" }!.references.isEmpty,
                      "format < 8 不落 verdict（writePerson 閘的前置降級）")
    }

    /// verify G：malformed verdict（手改檔）**不得靜默**。store 閘對 verdict value
    /// 是 strict（decode 即驗）——手改壞的檔整筆 quarantine（doctor 可見、記錄從
    /// 查詢消失），比「載入後默默不計數不抑制」loud 得多。ledger 的 malformed
    /// 通道與 `verdictMalformed` payload 保留為縱深防禦（decode 閘之外的來源）。
    func testMalformedVerdictQuarantinesLoudly() throws {
        var p = try person()
        p.references.append(ProvenanceReference(
            field: "resolution-rejected", value: "work:a2020x :: Che Cheng",
            kind: .judgement(statement: "ok", restsOn: [])))
        try LibraryStore(root: root).writePerson(p)
        // 直接改磁碟成 malformed（繞過寫入閘——模擬手改／他庫匯入）
        let store = LibraryStore(root: root)
        let url = store.entityURL(id: p.id)
        let yaml = try String(contentsOf: url, encoding: .utf8)
            .replacingOccurrences(of: "work:a2020x :: Che Cheng", with: "no-separator-here")
        try yaml.write(to: url, atomically: true, encoding: .utf8)
        let load = try LibraryStore(root: root).load()
        XCTAssertEqual(load.quarantined.count, 1,
                       "解析不了的 verdict＝整筆 quarantine（loud），不是默默略過")
        XCTAssertTrue(load.people.isEmpty)
    }
}
