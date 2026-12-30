import XCTest
@testable import AkashicCore
@testable import AkashicStoreIO
@testable import AkashicAppKit

final class AdjudicationTests: XCTestCase {
    var root: URL!
    var state: AppState!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("akashic-adj-\(UUID().uuidString)")
        let store = LibraryStore(root: root)
        try store.ensureLayout()
        // fixture 手寫壞掉的原始檔進 entries/，需自己宣告 legacy 目錄（#101）
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("entries"), withIntermediateDirectories: true)
        try store.writeEntry(Entry(id: UUID(), citekey: "a2020paper", type: .periodicalArticle,
                                   title: "T", authors: [.literal("Che Cheng")]))
        var orphan = Entry(id: UUID(), citekey: "b2019gone", type: .periodicalArticle, title: "Gone")
        orphan.provenance = Provenance(zoteroKey: "K", zoteroVersion: 1,
                                       orphanedAt: Date(timeIntervalSince1970: 1))
        try store.writeEntry(orphan)
        try store.writePerson(Person(key: "cheng-che", names: ["Che Cheng"]))
        state = AppState(root: root)
        try state.load()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// change `resolution-verdict-states` R1 verify：裁決台（第三面）也要看得出查過未決——CLI 與 MCP 都標了、這裡不標的話，
    /// 有人查過而判不出來的配對在人眼前與從沒查過的長得一樣。Accept 是逐筆顯式，照常可用、未決記錄保留。
    func testUndecidedChecksAreDisclosedAndAcceptStillWrites() throws {
        try StoreVersion.write(root: root, format: StoreVersion.supported)
        var p = try XCTUnwrap(state.people.first { $0.key == "cheng-che" })
        // AkashicAppKitTests 不依賴 AkashicEntity——直接以 Core 的形狀建一筆未決記錄（與 `ResolutionLedger.record(undecided:)` 同形）
        p.references = [ProvenanceReference(field: "resolution-undecided", value: "work:a2020paper :: Che Cheng",
                                            kind: .judgement(statement: "查了機構 [rule: checked-undecided]", restsOn: []))]
        try state.store.writePerson(p)
        try state.load()
        let model = PeopleResolveModel(state: state)
        XCTAssertEqual(model.undecidedChecks(for: model.candidates[0]), 1)
        try model.accept(model.candidates[0])
        let after = try XCTUnwrap(state.people.first { $0.key == "cheng-che" })
        XCTAssertEqual(Set(after.references.map(\.field)), ["resolution-undecided", "resolution-confirmed"])
    }

    func testPeopleResolveAcceptAppliesSingleCandidate() throws {
        let model = PeopleResolveModel(state: state)
        XCTAssertEqual(model.candidates.count, 1)
        try model.accept(model.candidates[0])
        let entry = state.entries.first { $0.citekey == "a2020paper" }!
        XCTAssertEqual(entry.authors, [.key("cheng-che")])
        XCTAssertTrue(model.candidates.isEmpty)
    }

    /// #627 R1：半遷移留下同 UUID、同 citekey 的 legacy 拷貝時，accept 具名拒絕——
    /// 不回退 entities 那份、不寫「確認歸戶」verdict（先前兩件事都會發生）。
    func testAcceptOnDuplicatedCitekeyIsRefusedWithoutWriting() throws {
        let original = try XCTUnwrap(state.entries.first { $0.citekey == "a2020paper" })
        var stale = original; stale.title = "Stale"
        try EntryYAML.encode(stale).write(
            to: root.appendingPathComponent("entries/a2020paper.yaml"), atomically: true, encoding: .utf8)
        try? state.load()
        // #709（使用者 2026-10-01）：App 以 entities/ 那份為準，清單只列一份；寫入封鎖照舊（留下的那一份自己寫不進去，#641）
        XCTAssertEqual(state.entries.filter { $0.citekey == "a2020paper" }.map(\.title), ["T"], "只列 entities/ 那一份")
        XCTAssertEqual(try LibraryStore(root: root).load().entries.filter { $0.citekey == "a2020paper" }.count, 2,
                       "前提：磁碟上兩份都在")
        let entitiesFile = root.appendingPathComponent("entities/\(original.id.uuidString).yaml")
        let before = try Data(contentsOf: entitiesFile)
        let model = PeopleResolveModel(state: state)
        let cand = try XCTUnwrap(model.candidates.first { $0.citekey == "a2020paper" })
        XCTAssertThrowsError(try model.accept(cand)) { err in
            XCTAssertEqual(err as? AdjudicationError, .unlocatableCitekey("a2020paper"))
        }
        XCTAssertEqual(try Data(contentsOf: entitiesFile), before, "entities 那份一個位元都不動")
        let people = try LibraryStore(root: root).load().people
        XCTAssertFalse(people.contains { p in
            p.references.contains { ($0.value ?? "").contains("work:a2020paper ") } })
    }

    /// #709：改名留下的一對（legacy 那份是舊 citekey、同一個 id）。App 只列 entities/ 那一份（新 citekey），但它在完整的 load 上
    /// 無法唯一定位（與舊 citekey 共用 id）——過濾不讓它變得可寫：accept 具名拒絕、零寫入，與 CLI／MCP 同一個結論。
    func testARenameLeftoverIsListedOnceAndStaysWriteBlocked() throws {
        let original = try XCTUnwrap(state.entries.first { $0.citekey == "a2020paper" })
        var old = original; old.citekey = "a2019oldname"; old.title = "Stale"
        try EntryYAML.encode(old).write(
            to: root.appendingPathComponent("entries/a2019oldname.yaml"), atomically: true, encoding: .utf8)
        try state.load()
        XCTAssertEqual(state.entries.filter { $0.id == original.id }.map(\.citekey), ["a2020paper"], "只列 entities/ 那一份")
        let entitiesFile = root.appendingPathComponent("entities/\(original.id.uuidString).yaml")
        let before = try Data(contentsOf: entitiesFile)
        let model = PeopleResolveModel(state: state)
        let cand = try XCTUnwrap(model.candidates.first { $0.citekey == "a2020paper" })
        XCTAssertThrowsError(try model.accept(cand)) { err in
            XCTAssertEqual(err as? AdjudicationError, .unlocatableCitekey("a2020paper"))
        }
        XCTAssertEqual(try Data(contentsOf: entitiesFile), before, "一個位元都不動")
    }

    /// #641：accept 寫完 work 才寫 person 的 verdict。person 只住在 legacy、刪了回不來（這個 store 不在 git 裡）——
    /// load 把它標成無法唯一定位，accept 在任何寫入之前具名拒絕；先前是作者位已升格、verdict 在寫入當下被拒。
    func testAcceptRefusesAnUnwritablePersonBeforeAnyWrite() throws {
        let person = try XCTUnwrap(state.people.first { $0.key == "cheng-che" })
        let entitiesFile = root.appendingPathComponent("entities/\(person.id.uuidString).yaml")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("people"), withIntermediateDirectories: true)
        let legacy = root.appendingPathComponent("people/cheng-che.yaml")
        try FileManager.default.moveItem(at: entitiesFile, to: legacy)
        try state.load()
        let entry = try XCTUnwrap(state.entries.first { $0.citekey == "a2020paper" })
        let entryFile = root.appendingPathComponent("entities/\(entry.id.uuidString).yaml")
        let (entryBefore, personBefore) = (try Data(contentsOf: entryFile), try Data(contentsOf: legacy))
        let model = PeopleResolveModel(state: state)
        let cand = try XCTUnwrap(model.candidates.first { $0.citekey == "a2020paper" })
        XCTAssertThrowsError(try model.accept(cand)) { err in
            XCTAssertEqual(err as? AdjudicationError, .unlocatablePerson("cheng-che"))
        }
        XCTAssertEqual(try Data(contentsOf: entryFile), entryBefore, "作者位不得先升格")
        XCTAssertEqual(try Data(contentsOf: legacy), personBefore)
    }

    /// #303 task 3.3：resolver 的 tier 原樣進到裁決台的候選列（顯示面消費新欄）。
    func testPeopleResolveCandidatesCarryTier() throws {
        // 追加一筆 token 重排形：「Cheng Che」↔ alias「Che Cheng」
        try LibraryStore(root: root).writeEntry(
            Entry(id: UUID(), citekey: "c2022re", type: .periodicalArticle,
                  title: "R", authors: [.literal("Cheng Che")]))
        try state.load()
        let model = PeopleResolveModel(state: state)
        let tierByCitekey = Dictionary(uniqueKeysWithValues:
            model.candidates.map { ($0.citekey, $0.tier) })
        XCTAssertEqual(tierByCitekey["a2020paper"], .exact)
        XCTAssertEqual(tierByCitekey["c2022re"], .reorder)
    }

    func testPeopleResolveSkipIsSessionOnly() throws {
        let model = PeopleResolveModel(state: state)
        model.skip(model.candidates[0])
        XCTAssertTrue(model.candidates.isEmpty)
        let entry = state.entries.first { $0.citekey == "a2020paper" }!
        XCTAssertEqual(entry.authors, [.literal("Che Cheng")])   // 檔案未動
    }

    func testPeopleResolveSkipSurvivesModelRecreation() throws {
        // R2 抓到的回歸：view 以 .task(id: reloadCount) 重建 model，
        // skip 集合若存在 model 內，每次 accept 觸發 reload 後就歸零
        let model = PeopleResolveModel(state: state)
        model.skip(model.candidates[0])
        try state.load()                                   // 模擬 reload
        let recreated = PeopleResolveModel(state: state)   // 模擬 view 重建
        XCTAssertTrue(recreated.candidates.isEmpty,
                      "session 內 skip 過的候選在 model 重建後不得重新出現")
    }

    func testOrphanResolveRefusesNonOrphanAndMissing() throws {
        let model = OrphanModel(state: state)
        // a2020paper 不是 orphan——兩種動作都必須拒絕（確認對話框開啟期間
        // entry 可能已被 Zotero pull 恢復正常，動作當下要重新驗證）
        XCTAssertThrowsError(try model.resolve(citekey: "a2020paper", action: .detachFromZotero))
        XCTAssertThrowsError(try model.resolve(citekey: "a2020paper", action: .moveToTrash))
        // 找不到的 citekey 也要擲錯，不得靜默成功
        XCTAssertThrowsError(try model.resolve(citekey: "ghost2000x", action: .moveToTrash))
        // 檔案毫髮無傷。**用 load() 而非固定路徑判斷**——#35 之後檔案位置由 store
        // format 決定（`entities/<uuid>.yaml` vs `entries/<citekey>.yaml`），
        // 而這個測試要驗的是「記錄還在」，不是「記錄在哪個路徑」。
        let store = LibraryStore(root: root)
        XCTAssertNotNil(try store.load().entries.first { $0.citekey == "a2020paper" })
    }

    func testOrphanResolveRevalidatesFromDiskAtActionTime() throws {
        let model = OrphanModel(state: state)
        // 確認對話框開啟期間：外部把 b2019gone 恢復為正常（清掉 orphanedAt）
        let store = LibraryStore(root: root)
        var restored = try store.load().entries.first { $0.citekey == "b2019gone" }!
        restored.provenance?.orphanedAt = nil
        try store.writeEntry(restored)
        // App 記憶體仍認為它是 orphan；動作當下必須以磁碟真相拒絕
        XCTAssertThrowsError(try model.resolve(citekey: "b2019gone", action: .moveToTrash))
        // 同上：驗「記錄還在」而非「路徑是哪個」（#35 之後位置由 store format 決定）
        XCTAssertNotNil(try store.load().entries.first { $0.citekey == "b2019gone" })
    }

    func testOrphanDetachClearsProvenance() throws {
        let model = OrphanModel(state: state)
        XCTAssertEqual(model.orphans.map(\.citekey), ["b2019gone"])
        try model.resolve(citekey: "b2019gone", action: .detachFromZotero)
        let entry = try LibraryStore(root: root).load().entries.first { $0.citekey == "b2019gone" }!
        XCTAssertNil(entry.provenance)          // 轉純 Akashic entry
        XCTAssertTrue(model.orphans.isEmpty)
    }

    /// 裁決之後的重載順帶顯示別的程式的修改；之後的監看事件不再重載，同步提示要在這裡留下（#893）。只有自己的寫入時不提示。
    func testAdjudicationShowsTheSyncNoticeForAnExternalEdit() throws {
        let people = PeopleResolveModel(state: state)
        try people.accept(try XCTUnwrap(people.candidates.first))
        XCTAssertNil(state.lastExternalSyncAt, "只有自己的寫入")
        var external = try XCTUnwrap(state.entries.first { $0.citekey == "a2020paper" })
        external.title = "Updated externally"
        try LibraryStore(root: root).writeEntry(external)
        try OrphanModel(state: state).resolve(citekey: "b2019gone", action: .detachFromZotero)
        XCTAssertEqual(state.entries.first { $0.citekey == "a2020paper" }?.title, "Updated externally")
        XCTAssertNotNil(state.lastExternalSyncAt)
    }

    func testOrphanDeleteMovesToTrash() throws {
        let model = OrphanModel(state: state)
        try model.resolve(citekey: "b2019gone", action: .moveToTrash)
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: LibraryStore(root: root).entryURL(citekey: "b2019gone").path))
        XCTAssertNil(state.entries.first { $0.citekey == "b2019gone" })
    }

    func testQuarantineListAndRevalidate() throws {
        let bad = LibraryStore(root: root).entriesDir.appendingPathComponent("broken.yaml")
        try "not: [valid\n".write(to: bad, atomically: true, encoding: .utf8)
        let model = QuarantineModel(state: state)
        try model.refresh()
        XCTAssertEqual(model.items.count, 1)
        // 修好檔案 → revalidate 消失
        try FileManager.default.removeItem(at: bad)
        try model.refresh()
        XCTAssertTrue(model.items.isEmpty)
    }

    /// #236 R2：**裁決台是唯一還在靜默丟棄歧義的面**——而人就坐在這裡。
    ///
    /// CLI 與 MCP 都被接上了，唯獨這裡沒有：使用者看得到唯一命中，卻不知道系統
    /// 另外找到 N 個**它知道需要人判斷**的位置。這與 #231 要修的是同一件事，
    /// 只是發生在最不該發生的面。
    func testAdjudicationSurfacesAmbiguities() throws {
        let store = LibraryStore(root: root)
        try store.writePerson(Person(key: "amb-one", names: ["Ambi Guous"]))
        var two = Person(key: "amb-two", names: ["Ambi Guous"])
        // 換成 checksum 合法的 ORCID——原字串「0000-0002-0000-0000」的 check
        // digit 不合法，型別化前是自由字串所以沒被發現（探針實測：ORCID(…) == nil）。
        two.orcid = try XCTUnwrap(ORCID("0000-0002-1825-0097"))
        try store.writePerson(two)
        try store.writeEntry(Entry(id: UUID(), citekey: "amb2020x", type: .periodicalArticle,
                                   title: "X", authors: [.literal("Ambi Guous")]))
        try state.load()

        let model = PeopleResolveModel(state: state)
        XCTAssertEqual(model.ambiguities.count, 1,
                       "裁決台必須看得到歧義——它是唯一有人能解決它的地方")
        XCTAssertEqual(model.ambiguities.first?.personKeys, ["amb-one", "amb-two"])

        // 區辨欄位要拿得到，否則人也判不了
        let d = model.discriminators(for: "amb-two")
        XCTAssertEqual(d.orcid, "0000-0002-1825-0097")
        XCTAssertEqual(d.names, ["Ambi Guous"])

        // 歧義**不得**混進可 accept 的候選
        XCTAssertFalse(model.candidates.contains { $0.citekey == "amb2020x" },
                       "歧義套用不了——型別層就吃不進 apply")
    }

    /// #236 R4：**觀測點不是終止日期**。裁決台先前對三種時間狀態一律套 `（–X）`，
    /// 於是「2020 年被看到在這裡」被印成「2020 年結束」——那是捏造，而且捏造的正是
    /// 使用者要拿來判斷「這兩個同名的人是不是同一個」的那個欄位。
    ///
    /// CLI（`rangeLabel`）與 MCP（`formerAffiliationAttested`）都分得開，只有這一面沒有。
    func testAdjudicationDistinguishesThreePastTimeStates() throws {
        var seq = 0
        func aff(_ range: DateRange) throws -> String {
            seq += 1
            let key = "past-person-\(seq)"
            var p = Person(key: key, names: ["Past Person \(seq)"])
            p.profile.affiliations = TimelineOf([
                TemporalValue(value: OrgRef.literal("Some Lab"), range: range)
            ])
            try LibraryStore(root: root).writePerson(p)
            try state.load()
            return PeopleResolveModel(state: state).discriminators(for: key).affiliation ?? ""
        }

        let ended = try aff(DateRange(start: "2005", end: "2015"))
        XCTAssertTrue(ended.contains("–2015"), "確實結束 → 印終止日期：\(ended)")

        var unknown = DateRange(start: "2005")
        unknown.endedUnknown = true
        let u = try aff(unknown)
        XCTAssertTrue(u.contains("時點未知"), "#63 已結束但不知何時 → 明說未知：\(u)")
        XCTAssertFalse(u.contains("–2005"), "start 不是 end，不得印成終止：\(u)")

        let observed = try aff(DateRange(attested: ["2020"]))
        XCTAssertTrue(observed.contains("觀測"), "#70 只有觀測點 → 標成觀測：\(observed)")
        XCTAssertFalse(observed.contains("–2020"),
                       "**不得**印成終止——沒有任何資料主張他 2020 年離開：\(observed)")
        // #663：措辭也不能是「曾隸屬」——那是一個離開的斷言，而匯出端對這種人說 undetermined
        XCTAssertTrue(observed.contains("觀測到隸屬:Some Lab"), observed)
        XCTAssertFalse(observed.contains("曾隸屬"), "只被觀測到的隸屬不是「曾」：\(observed)")
    }

    /// #663：四種形狀在裁決台的措辭（與 CLI、MCP 同一個 `TimelineOf.standing`）。
    /// 混合情形兩者都要看得到——先前只剩「曾隸屬:NTU（–2010）」，2015 年在 ISS 的觀測整個不見。
    func testAdjudicationAffiliationWordingForTheFourShapes() throws {
        var seq = 0
        func aff(_ segs: [(String, DateRange)]) throws -> String {
            seq += 1
            let key = "shape-person-\(seq)"
            var p = Person(key: key, names: ["Shape Person \(seq)"])
            p.profile.affiliations = TimelineOf(segs.map {
                TemporalValue(value: OrgRef.literal($0.0), range: $0.1)
            })
            try LibraryStore(root: root).writePerson(p)
            try state.load()
            let model = PeopleResolveModel(state: state)
            XCTAssertTrue(model.discriminatorLine(for: key).contains(model.discriminators(for: key).affiliation ?? "\u{0}"),
                          "一行區辨欄位要帶得出隸屬那一段（未被截斷）")
            return model.discriminators(for: key).affiliation ?? ""
        }
        let current = try aff([("ISS", DateRange(start: "2020")), ("NTU", DateRange(attested: ["2012"]))])
        XCTAssertEqual(current, "隸屬:ISS")

        let ended = try aff([("Old Lab", DateRange(start: "1990", end: "1995"))])
        XCTAssertEqual(ended, "曾隸屬:Old Lab（–1995）")

        let attestedOnly = try aff([("ISS", DateRange(attested: ["2019-05", "2021"]))])
        XCTAssertEqual(attestedOnly, "觀測到隸屬:ISS（2021）")

        let mixed = try aff([("NTU", DateRange(start: "2000", end: "2010")), ("ISS", DateRange(attested: ["2015"]))])
        XCTAssertTrue(mixed.contains("曾隸屬:NTU（–2010）"), mixed)
        XCTAssertTrue(mixed.contains("觀測到隸屬:ISS（2015）"), "觀測段不得消失：\(mixed)")
    }

    /// #663 R1 verify 第 2／23 列：混合情形兩個機構名稱都很長時，整行截在一個上限會把後面的「觀測到隸屬」整段截掉——
    /// 那正是 #663 要修的誤讀。兩段各自消毒、各自截，標籤與內容都要留下。
    func testLongOrganizationNamesDoNotPushTheObservedAffiliationOffTheLine() throws {
        // 機構 literal 是論文登記的原文，長的會有兩三百字元（系所＋學院＋大學＋地址）
        let former = "National Taiwan University Graduate Institute of Epidemiology and Preventive Medicine, College of Public Health, "
            + "No. 17 Xuzhou Road, Zhongzheng District, Taipei 100, Taiwan"
        let observed = "Institute of Statistical Science Academia Sinica Research Center for Humanities and Social Sciences"
        var p = Person(key: "long-names", names: ["Long Names"])
        p.profile.affiliations = TimelineOf([
            TemporalValue(value: OrgRef.literal(former), range: DateRange(start: "2000", end: "2010")),
            TemporalValue(value: OrgRef.literal(observed), range: DateRange(attested: ["2015"])),
        ])
        try LibraryStore(root: root).writePerson(p)
        try state.load()
        let line = PeopleResolveModel(state: state).discriminatorLine(for: "long-names")
        XCTAssertTrue(line.contains("曾隸屬:National Taiwan"), line)
        XCTAssertTrue(line.contains("觀測到隸屬:Institute of Statistical"), "觀測段的標籤與內容都要在：\(line)")
    }

    /// #236 R4：**一篇文獻可以有多個歧義作者／多個候選作者**，所以 `entryID` 與
    /// `citekey` 單獨都不是唯一識別。
    ///
    /// 裁決台的 `ForEach(id:)` 先前分別綁 `\.entryID` 與 `\.citekey`——SwiftUI 對重複
    /// 識別的行為是掉列或錯配，而錯配的那半是**帶 Accept 按鈕的**：按鈕可能套用到
    /// 不是畫面上那一列的候選。
    func testRowIDsAreUniqueWhenOneEntryHasSeveralAmbiguousAuthors() throws {
        let store = LibraryStore(root: root)
        for k in ["dup-a1", "dup-a2"] { try store.writePerson(Person(key: k, names: ["Dup One"])) }
        for k in ["dup-b1", "dup-b2"] { try store.writePerson(Person(key: k, names: ["Dup Two"])) }
        try store.writePerson(Person(key: "solo-x", names: ["Solo X"]))
        try store.writePerson(Person(key: "solo-y", names: ["Solo Y"]))
        // 一筆 entry：兩個歧義作者 + 兩個唯一命中的候選作者
        try store.writeEntry(Entry(id: UUID(), citekey: "multi2020", type: .periodicalArticle, title: "T",
                                   authors: [.literal("Dup One"), .literal("Dup Two"),
                                             .literal("Solo X"), .literal("Solo Y")]))
        try state.load()
        let model = PeopleResolveModel(state: state)

        let ambIDs = model.ambiguities.map(\.rowID)
        XCTAssertEqual(ambIDs.count, 2, "前提：同一筆 entry 要有兩個歧義作者")
        XCTAssertEqual(Set(ambIDs).count, 2, "兩列同 ID → SwiftUI 掉列：\(ambIDs)")

        let candIDs = model.candidates.filter { $0.citekey == "multi2020" }.map(\.rowID)
        XCTAssertEqual(candIDs.count, 2, "前提：同一筆 entry 要有兩個候選作者")
        XCTAssertEqual(Set(candIDs).count, 2,
                       "候選那半更危險——錯配的列帶著 Accept 按鈕：\(candIDs)")
    }
}

// MARK: - #605 主來源 orphaned、附加來源仍活著

extension AdjudicationTests {
    private func seedOrphanWithLiveAdditional() throws {
        var e = Entry(id: UUID(), citekey: "c2020both", type: .periodicalArticle, title: "Both")
        e.provenance = Provenance(zoteroKey: "K1", zoteroVersion: 1, libraryID: 1,
                                  orphanedAt: Date(timeIntervalSince1970: 1))
        e.additionalProvenance = [Provenance(zoteroKey: "K2", zoteroVersion: 3, libraryID: 2)]
        try LibraryStore(root: root).writeEntry(e)
        try state.load()
    }

    /// 真的脫鉤（R1 verify #2，使用者裁決）：拿掉已刪除的主來源，**不**把群組那份升為
    /// 主來源——否則欄位改寫權會轉到共享群組那份。活著的附加來源原樣留著，只記錄、不改欄位。
    func testOrphanDetachDoesNotPromoteLiveAdditionalSource() throws {
        try seedOrphanWithLiveAdditional()
        try OrphanModel(state: state).resolve(citekey: "c2020both", action: .detachFromZotero)
        let entry = try LibraryStore(root: root).load().entries.first { $0.citekey == "c2020both" }!
        XCTAssertNil(entry.provenance, "不升格")
        XCTAssertEqual(entry.additionalProvenance.map(\.zoteroKey), ["K2"], "活著的附加來源保留")
    }

    /// 脫鉤也拿掉已 orphan 的附加來源（R1 verify #4）——留下它們沒有任何地方能再裁決。
    func testOrphanDetachAlsoDropsOrphanedAdditionalSources() throws {
        var e = Entry(id: UUID(), citekey: "d2020all", type: .periodicalArticle, title: "All")
        e.provenance = Provenance(zoteroKey: "K1", zoteroVersion: 1, libraryID: 1,
                                  orphanedAt: Date(timeIntervalSince1970: 1))
        e.additionalProvenance = [
            Provenance(zoteroKey: "K2", zoteroVersion: 1, libraryID: 2, orphanedAt: Date(timeIntervalSince1970: 1)),
            Provenance(zoteroKey: "K3", zoteroVersion: 1, libraryID: 5),
        ]
        try LibraryStore(root: root).writeEntry(e)
        try state.load()
        try OrphanModel(state: state).resolve(citekey: "d2020all", action: .detachFromZotero)
        let entry = try LibraryStore(root: root).load().entries.first { $0.citekey == "d2020all" }!
        XCTAssertNil(entry.provenance)
        XCTAssertEqual(entry.additionalProvenance.map(\.zoteroKey), ["K3"])
    }

    /// 丟垃圾桶會連同仍活著的附加來源一起丟掉——作品在另一個 library 還在，拒絕。
    func testOrphanTrashRefusedWhileAdditionalSourceIsLive() throws {
        try seedOrphanWithLiveAdditional()
        XCTAssertThrowsError(try OrphanModel(state: state).resolve(citekey: "c2020both", action: .moveToTrash))
        XCTAssertNotNil(try LibraryStore(root: root).load().entries.first { $0.citekey == "c2020both" })
    }
}
