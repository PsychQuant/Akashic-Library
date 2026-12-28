import XCTest
import Foundation
@testable import AkashicCore
@testable import AkashicEntity

/// 四 tier 提名（#303；spec person-resolution 逐 scenario）。
/// 既有 exact 行為的守衛住 `EntityTests`——本檔只管寬鬆 tier 與抑制序。
final class PersonResolverTests: XCTestCase {

    private func entry(_ citekey: String, literal: String) -> Entry {
        var e = Entry(id: UUID(), citekey: citekey, type: .periodicalArticle, title: "T")
        e.authors = [.literal(literal)]
        return e
    }

    private func person(_ key: String, names: [String]) -> Person {
        Person(key: key, names: PersonNames(variant: names))
    }

    // MARK: - 提名 tier

    func testTokenReorderNominatesAtReorderTier() {
        // spec: Token reorder nominates at reorder tier
        let r = PersonResolver.resolve(
            entries: [entry("x2025", literal: "Yung-Fong Hsu")],
            people: [person("hsu-yung-fong", names: ["Hsu, Yung-Fong"])],
            rejected: [], confirmed: [:])
        XCTAssertEqual(r.candidates.count, 1)
        XCTAssertEqual(r.candidates.first?.personKey, "hsu-yung-fong")
        XCTAssertEqual(r.candidates.first?.tier, .reorder)
        XCTAssertTrue(r.ambiguities.isEmpty)
    }

    func testInitialsFormNominatesAtInitialsTier() {
        // spec: Initials form nominates at initials tier
        let r = PersonResolver.resolve(
            entries: [entry("x2025", literal: "Chen, Y.-H.")],
            people: [person("chen-yi-hau", names: ["Chen, Yi-Hau"])],
            rejected: [], confirmed: [:])
        XCTAssertEqual(r.candidates.map(\.personKey), ["chen-yi-hau"])
        XCTAssertEqual(r.candidates.first?.tier, .initials)
    }

    func testExactHitSuppressesLooserTiers() {
        // spec: Exact hit suppresses looser tiers——同一人同時 exact＋reorder 可達，
        // 只出一筆、tier=exact
        let r = PersonResolver.resolve(
            entries: [entry("x2025", literal: "Hsu, Yung-Fong")],
            people: [person("hsu-yung-fong", names: ["Hsu, Yung-Fong", "Yung-Fong Hsu"])],
            rejected: [], confirmed: [:])
        XCTAssertEqual(r.candidates.count, 1)
        XCTAssertEqual(r.candidates.first?.tier, .exact)
    }

    func testRomanizationVariantDoesNotNominate() {
        // spec: Romanization variant does not nominate
        let r = PersonResolver.resolve(
            entries: [entry("x2025", literal: "Xu, Yung-Fong")],
            people: [person("hsu-yung-fong", names: ["Hsu, Yung-Fong"])],
            rejected: [], confirmed: [:])
        XCTAssertTrue(r.candidates.isEmpty)
        XCTAssertTrue(r.ambiguities.isEmpty)
    }

    // MARK: - 歧義

    func testInitialsCollisionBecomesAmbiguityWithTier() {
        // spec: Initials collision becomes ambiguity——兩人 initials 鍵同為 chen ch
        let r = PersonResolver.resolve(
            entries: [entry("x2025", literal: "C-H Chen")],
            people: [person("chen-chun-houh", names: ["Chen, Chun-Houh"]),
                     person("chen-chi-hsin", names: ["Chen, Chi-Hsin"])],
            rejected: [], confirmed: [:])
        XCTAssertTrue(r.candidates.isEmpty)
        XCTAssertEqual(r.ambiguities.count, 1)
        XCTAssertEqual(r.ambiguities.first?.tier, .initials)
        XCTAssertEqual(r.ambiguities.first?.personKeys,
                       ["chen-chi-hsin", "chen-chun-houh"])
    }

    // MARK: - 只靠「首字母當姓」的鍵命中（#760）

    /// 一個 literal 對一個人（一個別名），回唯一的候選。
    private func onlyCandidate(_ literal: String, _ alias: String,
                               file: StaticString = #filePath, line: UInt = #line) throws -> ResolutionCandidate {
        let r = PersonResolver.resolve(entries: [entry("x2025", literal: literal)],
                                       people: [person("p", names: [alias])], rejected: [], confirmed: [:])
        XCTAssertTrue(r.ambiguities.isEmpty, "\(literal) → \(alias)", file: file, line: line)
        return try XCTUnwrap(r.candidates.count == 1 ? r.candidates.first : nil,
                             "\(literal) → \(alias)：\(r.candidates)", file: file, line: line)
    }

    // spectra-scenario: person-resolution / A different family name reached through an initial is marked
    // spectra-scenario: person-resolution / A different family name reached through an initial is marked / Which shared keys mark a candidate
    func testWhichSharedKeysMarkACandidate() throws {
        let rows: [(literal: String, alias: String, shared: Set<String>, marked: Bool)] = [
            ("J. Stone", "J. Smith", ["j s"], true),
            ("H-H Liu", "H-H Lu", ["h-h l"], true),
            ("Liu, H.-H.", "Liu, Hsin-Hui", ["liu hh"], false),
            ("J. Smith", "John Smith", ["smith j"], false),
            ("O, J.", "O, Jin", ["o j"], true),        // 真的只有一個字母的姓：鍵分不出來，仍提名
            ("J-2 Stone", "J-2 Smith", ["j-2 s"], false),   // 數字不是字母
            ("HH Liu", "HH Lu", ["hh l"], false),      // 沒有分隔的首字母：不在 #760 範圍（#953）
        ]
        for row in rows {
            let label = "\(row.literal) → \(row.alias)"
            XCTAssertEqual(LooseNameKey.initialsKeys(row.literal).intersection(LooseNameKey.initialsKeys(row.alias)),
                           row.shared, label)
            let c = try onlyCandidate(row.literal, row.alias)
            XCTAssertEqual(c.tier, .initials, label)
            XCTAssertEqual(c.initialAsFamilyOnly, row.marked, label)
            XCTAssertEqual(c.reason.contains("首字母當姓"), row.marked, "reason 揭露這一類：\(c.reason)")
        }
    }

    // 有一把鍵的姓是真的姓，就不是這一類——標記要的是「全部」命中的鍵都屬於它，不是「有一把」
    func testOneRealFamilyKeyIsEnoughToLeaveACandidateUnmarked() throws {
        // 兩個別名各給一把共用鍵：`j s`（首字母當姓）與 `smith j`（真的姓）
        let r = PersonResolver.resolve(entries: [entry("x2025", literal: "J. Smith")],
                                       people: [person("p", names: ["J. Stone", "John Smith"])],
                                       rejected: [], confirmed: [:])
        XCTAssertEqual(r.candidates.map(\.tier), [.initials])
        XCTAssertEqual(r.candidates.map(\.initialAsFamilyOnly), [false], "\(r.candidates)")
    }

    // spectra-scenario: person-resolution / A marked candidate is still nominated
    // spectra-scenario: person-resolution / A marked candidate is still nominated / J. Stone still nominates J. Smith
    func testMarkedCandidateIsStillNominated() throws {
        let c = try onlyCandidate("J. Stone", "J. Smith")
        XCTAssertEqual(c.personKey, "p")
        XCTAssertEqual(c.tier, .initials)
        XCTAssertTrue(c.initialAsFamilyOnly)
    }

    // spectra-scenario: person-resolution / An ambiguity names the persons in the class
    // spectra-scenario: person-resolution / An ambiguity names the persons in the class / J. Smith hits two people
    func testAmbiguityNamesOnlyThePersonsHitThroughAnInitialAsFamily() {
        let r = PersonResolver.resolve(
            entries: [entry("x2025", literal: "J. Smith")],
            people: [person("a", names: ["John Smith"]), person("b", names: ["J. Stone"])],
            rejected: [], confirmed: [:])
        XCTAssertTrue(r.candidates.isEmpty, "\(r.candidates)")
        XCTAssertEqual(r.ambiguities.map(\.personKeys), [["a", "b"]])
        XCTAssertEqual(r.ambiguities.first?.tier, .initials)
        XCTAssertEqual(r.ambiguities.first?.initialAsFamilyOnlyKeys, ["b"])
    }

    // 其他層不做這個判斷：exact 命中的名字即使也有首字母當姓的鍵，也不標
    func testOnlyTheInitialsTierCarriesTheMark() throws {
        // `J. S.` 的兩把鍵都屬於首字母當姓，所以少了層的條件就會被標
        let c = try onlyCandidate("J. S.", "J. S.")
        XCTAssertEqual(c.tier, .exact)
        XCTAssertFalse(c.initialAsFamilyOnly)
    }

    // MARK: - confirmed-elsewhere

    func testConfirmationElsewhereNominatesSameLiteral() {
        // spec: Confirmation in one entry nominates the same literal elsewhere
        let confirmed: [ResolutionPairing: String] = [
            ResolutionPairing(holderKind: .work, holder: "x2020",
                              literal: "Yung-Fong Hsu",
                              judgedKey: "hsu-yung-fong"): ResolutionLedger.personRule]
        // person 的 alias **不含**這個寫法（正是 alias 未收斂的情境）——
        // 但因他處 confirmed，照樣提名
        let people = [person("hsu-yung-fong", names: ["徐永豐"])]
        let r = PersonResolver.resolve(
            entries: [entry("y2024", literal: "Yung-Fong Hsu")],
            people: people, rejected: [], confirmed: confirmed)
        XCTAssertEqual(r.candidates.count, 1)
        XCTAssertEqual(r.candidates.first?.tier, .confirmedElsewhere)
        XCTAssertEqual(r.candidates.first?.personKey, "hsu-yung-fong")
        // apply 不改寫 person 的 names（spec 同 requirement 尾句）——
        // apply 只動 entries，people 陣列根本不進 apply
        let applied = PersonResolver.apply(r.candidates,
                                           to: [entry("y2024", literal: "Yung-Fong Hsu")])
        XCTAssertEqual(applied.first?.authors, [.key("hsu-yung-fong")])
        XCTAssertEqual(people.first?.names.all, ["徐永豐"], "names 原樣")
    }

    func testConfirmedElsewhereRanksAboveReorder() {
        // 同 literal 同人同時可由 confirmed 與 reorder 到達 → 只出一筆、tier=confirmed-elsewhere
        let confirmed: [ResolutionPairing: String] = [
            ResolutionPairing(holderKind: .work, holder: "x2020",
                              literal: "Yung-Fong Hsu",
                              judgedKey: "hsu-yung-fong"): ResolutionLedger.personRule]
        let r = PersonResolver.resolve(
            entries: [entry("y2024", literal: "Yung-Fong Hsu")],
            people: [person("hsu-yung-fong", names: ["Hsu, Yung-Fong"])],
            rejected: [], confirmed: confirmed)
        XCTAssertEqual(r.candidates.count, 1)
        XCTAssertEqual(r.candidates.first?.tier, .confirmedElsewhere)
    }

    // MARK: - rejected 全 tier 抑制

    func testRejectionSuppressesLooseRenominationButOtherEntryStillNominates() {
        // spec: Rejection suppresses loose re-nomination
        let rejected: Set<ResolutionPairing> = [
            ResolutionPairing(holderKind: .work, holder: "x2025",
                              literal: "Yung-Fong Hsu", judgedKey: "hsu-yung-fong")]
        let r = PersonResolver.resolve(
            entries: [entry("x2025", literal: "Yung-Fong Hsu"),
                      entry("y2024", literal: "Yung-Fong Hsu")],
            people: [person("hsu-yung-fong", names: ["Hsu, Yung-Fong"])],
            rejected: rejected, confirmed: [:])
        // x2025 被抑制（reorder 也不再提）；y2024 是另一次觀察，照提
        XCTAssertEqual(r.candidates.map(\.citekey), ["y2024"])
        XCTAssertEqual(r.candidates.first?.tier, .reorder)
    }

    // MARK: - R1-fix B7：reject-then-count 的兩個後果顯式 spec 化＋揭露

    func testRejectionCollapsesTwoHitTierToDisclosedSurvivor() {
        // exact 2-hit 其一被否決 → 另一人成為可 apply 候選，但 reason 揭露淘汰史
        let rejected: Set<ResolutionPairing> = [
            ResolutionPairing(holderKind: .work, holder: "x2025",
                              literal: "Che Cheng", judgedKey: "cheng-che")]
        let r = PersonResolver.resolve(
            entries: [entry("x2025", literal: "Che Cheng")],
            people: [person("cheng-che", names: ["Che Cheng"]),
                     person("cheng-che-2", names: ["Che Cheng"])],
            rejected: rejected, confirmed: [:])
        XCTAssertEqual(r.candidates.map(\.personKey), ["cheng-che-2"])
        XCTAssertEqual(r.candidates.first?.tier, .exact)
        XCTAssertTrue(r.candidates.first?.reason.contains("已被否決") == true,
                      "淘汰而得的唯一命中必須留痕：\(r.candidates.first?.reason ?? "")")
        XCTAssertTrue(r.ambiguities.isEmpty)
    }

    func testRejectionFallThroughNominationIsDisclosed() {
        // 否決 exact 唯一命中 → 低 tier 為**另一個人**造出的新提名也要留痕
        let rejected: Set<ResolutionPairing> = [
            ResolutionPairing(holderKind: .work, holder: "e1",
                              literal: "Chen, Yi-Hau", judgedKey: "chen-yi-hau")]
        let r = PersonResolver.resolve(
            entries: [entry("e1", literal: "Chen, Yi-Hau")],
            people: [person("chen-yi-hau", names: ["Chen, Yi-Hau"]),
                     person("chen-yu-hsuan", names: ["Chen, Yu-Hsuan"])],
            rejected: rejected, confirmed: [:])
        XCTAssertEqual(r.candidates.map(\.personKey), ["chen-yu-hsuan"])
        XCTAssertEqual(r.candidates.first?.tier, .initials)
        XCTAssertTrue(r.candidates.first?.reason.contains("已被否決") == true,
                      "\(r.candidates.first?.reason ?? "")")
    }

    // MARK: - #627：citekey 重複時 apply 不猜、也不把兩筆寫成同一份

    func testDuplicatedCitekeysDetectsOnlyRepeats() {
        let es = [entry("a", literal: "X"), entry("b", literal: "Y"), entry("a", literal: "Z")]
        XCTAssertEqual(es.duplicatedCitekeys, ["a"])
        XCTAssertEqual([entry("a", literal: "X")].duplicatedCitekeys, [])
    }

    func testApplyRefusesDuplicatedCitekeyAndKeepsEntriesDistinct() {
        // 最後一筆的 literal 正好符合候選——舊實作（後者勝）會套到它，再把兩筆都換成它
        let a = entry("c2020", literal: "Ulf Olsson")
        let b = entry("c2020", literal: "Che Cheng")
        let other = entry("d2021", literal: "Che Cheng")
        let cand = { (ck: String) in ResolutionCandidate(
            citekey: ck, authorIndex: 0, literal: "Che Cheng", personKey: "cheng-che",
            reason: "alias 完全命中", tier: .exact, eliminatedPairings: 0, initialAsFamilyOnly: false) }
        let out = PersonResolver.apply([cand("c2020"), cand("d2021")], to: [a, b, other])
        XCTAssertEqual(out.map(\.id), [a.id, b.id, other.id], "順序與身分不變")
        XCTAssertEqual(out[0].authors, [.literal("Ulf Olsson")], "另一筆不得被換成同一份")
        XCTAssertEqual(out[1].authors, [.literal("Che Cheng")], "重複 citekey 的位置不套用")
        XCTAssertEqual(out[2].authors, [.key("cheng-che")], "不重複的照常套用")
    }

    /// #627 R2：changedSlots 以作者位為單位——同一筆 work 兩個作者位、只改到一個時，另一個不算。
    func testChangedSlotsCountsOnlyTheRewrittenPosition() {
        var e = entry("c2020", literal: "Che Cheng"); e.authors.append(.literal("Ulf Olsson"))
        var after = e; after.authors[0] = .key("cheng-che")
        XCTAssertEqual(PersonResolver.changedSlots(before: [e], after: [after]), ["c2020:0"])
        XCTAssertEqual(PersonResolver.changedSlots(before: [e], after: [e]), [])
    }

    /// #627 R2：無法唯一定位＝citekey 重複，或 id 與另一筆共用。
    func testUnlocatableCitekeysCoverDuplicatesAndSharedIDs() {
        let x = entry("x2019", literal: "A")
        var y = x; y.citekey = "y2019"
        let a1 = entry("a", literal: "X"), a2 = entry("a", literal: "Y"), ok = entry("ok", literal: "Z")
        XCTAssertEqual([x, y, a1, a2, ok].unlocatableCitekeys, ["x2019", "y2019", "a"])
        XCTAssertEqual([ok].unlocatableCitekeys, [])
    }

    /// #627 R1：半遷移——同 UUID、同 citekey 的兩份拷貝，內容已分岔（entities 那份被編輯過）。
    /// 字典對應回輸出時，兩格都會變成同一份，被編輯的那份安靜回退成舊內容。
    func testHalfMigratedCopiesAreNeitherAppliedNorOverwritten() {
        var edited = entry("c2020", literal: "Che Cheng"); edited.title = "Edited"
        var stale = edited; stale.title = "Stale"
        let other = entry("d2021", literal: "Che Cheng")
        let cand = { (ck: String) in ResolutionCandidate(
            citekey: ck, authorIndex: 0, literal: "Che Cheng", personKey: "cheng-che",
            reason: "alias 完全命中", tier: .exact, eliminatedPairings: 0, initialAsFamilyOnly: false) }
        let out = PersonResolver.apply([cand("c2020"), cand("d2021")], to: [edited, stale, other])
        XCTAssertEqual(out[0], edited, "被編輯的那份一個位元都不動")
        XCTAssertEqual(out[1], stale)
        XCTAssertEqual(out[2].authors, [.key("cheng-che")])
    }

    /// #627 R1：兩筆不同 citekey 共用一個 UUID，而且都不是候選——無關的 apply 不得改到它們。
    func testEntriesSharingAUUIDAreUntouchedByAnUnrelatedApply() {
        let x = entry("x2019", literal: "Ulf Olsson")
        var y = x; y.citekey = "y2019"; y.title = "Other paper"
        let other = entry("d2021", literal: "Che Cheng")
        let cand = ResolutionCandidate(
            citekey: "d2021", authorIndex: 0, literal: "Che Cheng", personKey: "cheng-che",
            reason: "alias 完全命中", tier: .exact, eliminatedPairings: 0, initialAsFamilyOnly: false)
        for _ in 0..<5 {   // 舊的 byID 對應順序取決於 hash seed——多跑幾次
            let out = PersonResolver.apply([cand], to: [x, y, other])
            XCTAssertEqual(out[0], x); XCTAssertEqual(out[1], y)
            XCTAssertEqual(out[2].authors, [.key("cheng-che")])
        }
    }

    /// #627 R1：共用 UUID 的那一筆就算是候選也不套用——寫入以 UUID 定檔，改它等於改另一筆的檔。
    func testCandidateOnAnEntrySharingItsUUIDIsNotApplied() {
        let x = entry("x2019", literal: "Che Cheng")
        var y = x; y.citekey = "y2019"; y.authors = [.literal("Ulf Olsson")]
        let cand = ResolutionCandidate(
            citekey: "x2019", authorIndex: 0, literal: "Che Cheng", personKey: "cheng-che",
            reason: "alias 完全命中", tier: .exact, eliminatedPairings: 0, initialAsFamilyOnly: false)
        XCTAssertEqual(PersonResolver.apply([cand], to: [x, y]), [x, y])
    }

    // MARK: - #624：淘汰所得是結構化欄位，不只是 reason 裡的一句話

    func testEliminatedPairingsIsStructuredForEliminatedSurvivor() {
        // exact 2-hit 其一被否決 → 剩下的那一個帶 eliminatedPairings == 1；
        // CLI 的篩選式批次靠這個欄位排除它（reason 是給人讀的，程式讀不到）
        let rejected: Set<ResolutionPairing> = [
            ResolutionPairing(holderKind: .work, holder: "x2025",
                              literal: "Che Cheng", judgedKey: "cheng-che")]
        let r = PersonResolver.resolve(
            entries: [entry("x2025", literal: "Che Cheng")],
            people: [person("cheng-che", names: ["Che Cheng"]),
                     person("cheng-che-2", names: ["Che Cheng"])],
            rejected: rejected, confirmed: [:])
        XCTAssertEqual(r.candidates.map(\.eliminatedPairings), [1])
    }

    func testEliminatedPairingsIsZeroWithoutRejection() {
        let r = PersonResolver.resolve(
            entries: [entry("x2025", literal: "Che Cheng")],
            people: [person("cheng-che", names: ["Che Cheng"])],
            rejected: [], confirmed: [:])
        XCTAssertEqual(r.candidates.map(\.eliminatedPairings), [0])
    }

    func testEliminatedPairingsCountsFallThroughAcrossTiers() {
        // 否決 exact 唯一命中 → fall-through 到 initials 提名另一人，也是淘汰所得
        let rejected: Set<ResolutionPairing> = [
            ResolutionPairing(holderKind: .work, holder: "x2025",
                              literal: "Che Cheng", judgedKey: "cheng-che")]
        let r = PersonResolver.resolve(
            entries: [entry("x2025", literal: "Che Cheng")],
            people: [person("cheng-che", names: ["Che Cheng"]),
                     person("cheng-chun-erh", names: ["Cheng, C."])],
            rejected: rejected, confirmed: [:])
        XCTAssertEqual(r.candidates.map(\.personKey), ["cheng-chun-erh"])
        XCTAssertEqual(r.candidates.map(\.eliminatedPairings), [1],
                       "跨 tier 淘汰以人計、不以 tier 計")
    }

    // MARK: - R3-fix R4-2：淘汰計數去重（1 筆否決不得報成 3）

    func testEliminationCountIsDeduplicatedAcrossTiers() {
        // R5 換上可鑑別 fixture（R4 抓到原 fixture 走 exact 內淘汰、eliminatedAbove
        // 路徑沒被踩到——舊的逐 tier 累加實作同過）：被否決者 pp 同時住 exact／
        // reorder／initials 三空間；qq 只在 initials 可達——否決 pp 後 fall-through
        // 提名 qq，揭露必須計 1（人）而非 3（tier）。
        let rejected: Set<ResolutionPairing> = [
            ResolutionPairing(holderKind: .work, holder: "x2025",
                              literal: "Che Cheng", judgedKey: "cheng-che")]
        let r = PersonResolver.resolve(
            entries: [entry("x2025", literal: "Che Cheng")],
            people: [person("cheng-che", names: ["Che Cheng"]),
                     person("cheng-chun-erh", names: ["Cheng, C."])],
            rejected: rejected, confirmed: [:])
        XCTAssertEqual(r.candidates.map(\.personKey), ["cheng-chun-erh"])
        XCTAssertEqual(r.candidates.first?.tier, .initials)
        let reason = r.candidates.first?.reason ?? ""
        XCTAssertTrue(reason.contains("1 個候選配對已被否決"),
                      "同一否決跨多鍵空間只計一次（人不計 tier）：\(reason)")
        XCTAssertFalse(reason.contains("2 個") || reason.contains("3 個"), reason)
    }

    // MARK: - R1-fix I1：否決比對與提名同一套正規化

    func testRejectionSuppressionMatchesNormalizedLiteral() {
        // verdict 記的是 EN DASH（U+2013）、entry 是 ASCII 連字號——同一寫法，
        // 否決必須壓得住（正規化不對稱曾讓否決失效而確認生效）
        let rejected: Set<ResolutionPairing> = [
            ResolutionPairing(holderKind: .work, holder: "f1",
                              literal: "Cheng\u{2013}Der Fuh", judgedKey: "fuh-cheng-der")]
        let r = PersonResolver.resolve(
            entries: [entry("f1", literal: "Cheng-Der Fuh")],
            people: [person("fuh-cheng-der", names: ["Cheng-Der Fuh"])],
            rejected: rejected, confirmed: [:])
        XCTAssertTrue(r.candidates.isEmpty, "\(r.candidates)")
    }

    // MARK: - R1-fix I2：confirmed 提名只吃 work-holder 的 verdict

    func testConfirmedElsewhereIgnoresNonWorkHolders() {
        let confirmed: [ResolutionPairing: String] = [
            ResolutionPairing(holderKind: .person, holder: "some-one",
                              literal: "Yung-Fong Hsu",
                              judgedKey: "hsu-yung-fong"): ResolutionLedger.personRule]
        let r = PersonResolver.resolve(
            entries: [entry("y2024", literal: "Yung-Fong Hsu")],
            people: [person("hsu-yung-fong", names: ["徐永豐"])],
            rejected: [], confirmed: confirmed)
        XCTAssertTrue(r.candidates.isEmpty,
                      "org/person-holder 的 verdict 不得餵 person 提名：\(r.candidates)")
    }

    // MARK: - R2-fix R3-6：跨 tier fall-through 揭露（spec R7 後果 b）

    func testFallThroughAfterConfirmedElsewhereEliminationIsDisclosed() {
        // confirmed-elsewhere 命中被否決清空 → reorder 對另一人提名也要留痕
        let confirmed: [ResolutionPairing: String] = [
            ResolutionPairing(holderKind: .work, holder: "x2020",
                              literal: "Yung-Fong Hsu",
                              judgedKey: "alpha"): "author-name-exact"]
        let rejected: Set<ResolutionPairing> = [
            ResolutionPairing(holderKind: .work, holder: "y2024",
                              literal: "Yung-Fong Hsu", judgedKey: "alpha")]
        let r = PersonResolver.resolve(
            entries: [entry("y2024", literal: "Yung-Fong Hsu")],
            people: [person("alpha", names: ["名不相干"]),
                     person("bravo", names: ["Hsu, Yung-Fong"])],
            rejected: rejected, confirmed: confirmed)
        XCTAssertEqual(r.candidates.map(\.personKey), ["bravo"])
        XCTAssertEqual(r.candidates.first?.tier, .reorder)
        XCTAssertTrue(r.candidates.first?.reason.contains("已被否決") == true,
                      "高 tier 全滅後的 fall-through 提名必須留痕：\(r.candidates.first?.reason ?? "")")
    }

    // MARK: - R2-fix R3-7：confirmed-elsewhere 的 ancestry 揭露

    func testConfirmedElsewhereDisclosesWeakSourceRule() {
        let confirmed: [ResolutionPairing: String] = [
            ResolutionPairing(holderKind: .work, holder: "x2020",
                              literal: "Chen, Y.-H.",
                              judgedKey: "chen-yi-hau"): "author-name-initials"]
        let r = PersonResolver.resolve(
            entries: [entry("y2024", literal: "Chen, Y.-H.")],
            people: [person("chen-yi-hau", names: ["名不相干"])],
            rejected: [], confirmed: confirmed)
        XCTAssertEqual(r.candidates.first?.tier, .confirmedElsewhere)
        XCTAssertTrue(r.candidates.first?.reason.contains("author-name-initials") == true,
                      "弱血統要可見：\(r.candidates.first?.reason ?? "")")
    }

    func testConfirmedElsewhereFromExactRuleHasNoAncestryNoise() {
        let confirmed: [ResolutionPairing: String] = [
            ResolutionPairing(holderKind: .work, holder: "x2020",
                              literal: "Yung-Fong Hsu",
                              judgedKey: "hsu-yung-fong"): "author-name-exact"]
        let r = PersonResolver.resolve(
            entries: [entry("y2024", literal: "Yung-Fong Hsu")],
            people: [person("hsu-yung-fong", names: ["徐永豐"])],
            rejected: [], confirmed: confirmed)
        XCTAssertEqual(r.candidates.first?.tier, .confirmedElsewhere)
        XCTAssertFalse(r.candidates.first?.reason.contains("author-name") == true,
                       "exact 血統不加噪音：\(r.candidates.first?.reason ?? "")")
    }

    // MARK: - 絕不自動合併

    func testNominationLeavesEntriesUnchanged() {
        // spec: High-confidence match still requires apply
        let entries = [entry("x2025", literal: "Hsu, Yung-Fong")]
        _ = PersonResolver.resolve(
            entries: entries,
            people: [person("hsu-yung-fong", names: ["Hsu, Yung-Fong"])],
            rejected: [], confirmed: [:])
        XCTAssertEqual(entries.first?.authors, [.literal("Hsu, Yung-Fong")],
                       "resolve 是純函式——提名不改寫")
    }

    // MARK: - 排序（design D4：tier 信心降冪 → citekey → index）

    func testCandidatesSortByTierThenCitekey() {
        let r = PersonResolver.resolve(
            entries: [entry("b2020", literal: "Yung-Fong Hsu"),     // reorder
                      entry("a2021", literal: "Lay, Keng-Ling")],   // exact
            people: [person("hsu-yung-fong", names: ["Hsu, Yung-Fong"]),
                     person("lay-keng-ling", names: ["Lay, Keng-Ling"])],
            rejected: [], confirmed: [:])
        XCTAssertEqual(r.candidates.map(\.tier), [.exact, .reorder],
                       "exact 排最前，不受 citekey 字典序影響")
    }
}
