import XCTest
import Foundation

/// #731／#843／#887、#920、#678：三處 plugin 文字。這些是模型照著執行的文字，這裡只釘住可以機械檢查的事：
/// - `akashic-bootstrap` 第 1 步的查重不再叫人送只帶 `doi` 的 `enrich` 提案（工具整批拒絕），改指向 `create-entry --dry-run`；
///   標題比對是必做；第 5 步寫了 citekey 多出字母時停下來。寫的旗標與輸出字樣在 CLI 的原始碼裡真的存在；
/// - 另外三個教人建 person 的 skill 都指到 `akashic-bootstrap` 第 5 步〈建完 person 之後指定對外名字〉，那一段真的在；
/// - `akashic-work-references` 的 D5 讀 `kind`，四類與工具的四個值相同，不再讀描述分類。
final class DedupPointerLibraryKindProseTests: XCTestCase {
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

    private func assertContains(_ text: String, _ needles: [String], _ place: String,
                                file: StaticString = #filePath, line: UInt = #line) {
        for needle in needles {
            XCTAssertTrue(text.contains(needle), "\(place) 缺：\(needle)", file: file, line: line)
        }
    }

    private let bootstrap = "plugin/skills/akashic-bootstrap/SKILL.md"

    // MARK: #731／#843／#887

    func testStep1ChecksDOIsWithTheCreateEntryDryRun() throws {
        let step = SkillText.section(try file(bootstrap), "### 1. 先看 store 已經有什麼")
        let doi = try XCTUnwrap(step.components(separatedBy: "\n").first { $0.hasPrefix("- **DOI**：") }, "第 1 步沒有 DOI 那一條")
        assertContains(doi, ["`akashic create-entry --library <store> --dry-run --file <檔>`", "零寫入", "已在：", "兩種寫法都要查", "不代表那篇不在庫", "沒有 DOI 的那幾筆它查不了"], "DOI 那一條")
        XCTAssertFalse(step.contains("提案只帶 `doi`。"), "只帶 doi 的 enrich 提案會被整批拒絕，不得再當成查法")
        assertContains(step, ["**`enrich` 不能拿來只查 DOI**", "也不要塞假欄位繞過"], "第 1 步")
    }

    /// 文字說的行為要在原始碼裡找得到：旗標、印出的字樣，與「只帶 doi 就拒絕」。
    func testTheCommandsAndMessagesStep1NamesExist() throws {
        let create = try file("Sources/akashic/CreateEntryCommand.swift")
        assertContains(create, ["commandName: \"create-entry\"", "var dryRun = false", "var file: String?", "已在：", "printDOIHits(preview.doiHits)"], "CreateEntryCommand.swift")
        assertContains(try file("Sources/AkashicCore/AddOnlyEnrichment.swift"), ["沒有任何可補的東西（fields 空、無 date、無 authors）"], "AddOnlyEnrichment.swift")
        assertContains(try file("Sources/AkashicExport/RelationalExport.swift"), ["Table(name: \"publication\"", "Table(name: \"publication_doi\""], "RelationalExport.swift")
    }

    func testStep1RequiresTheTitleComparison() throws {
        let step = SkillText.section(try file(bootstrap), "### 1. 先看 store 已經有什麼")
        let title = try XCTUnwrap(step.components(separatedBy: "\n").first { $0.hasPrefix("- **標題（建檔前必做") }, "標題比對不是必做的一條")
        assertContains(title, ["不論 DOI 查到什麼", "`akashic export-tables --library <store> --output <暫存目錄>`", "`publication.csv`", "作者搜尋回空也不代表不在庫"], "標題那一條")
    }

    func testStep5StopsOnACitekeyWithACollisionLetter() throws {
        let step = SkillText.section(try file(bootstrap), "### 5. 寫入")
        let p = try XCTUnwrap(SkillText.paragraph(in: step, startingWith: "**建完 work 之後看回傳的 citekey**"), "第 5 步沒有看 citekey 的一段")
        assertContains(p, ["#843", "多出一個字母", "當下停下來", "前面每一個字母的那幾筆", "`akashic_get_entry`"], "看 citekey 那一段")
        assertContains(try file("Sources/AkashicCore/Citekey.swift"), ["fam + yr + String(letter) + word"], "Citekey.swift（字母插在年份之後）")
    }

    // MARK: #920

    func testEverySkillThatCreatesPeoplePointsToTheAuthorizedNameStep() throws {
        XCTAssertTrue(try file(bootstrap).contains("**建完 person 之後指定對外名字（`authorized`）**"), "指向的那一段不在 akashic-bootstrap")
        for skill in ["akashic-promote-literals", "akashic-disambiguate", "akashic-verify-person"] {
            let lines = try file("plugin/skills/\(skill)/SKILL.md").components(separatedBy: "\n")
            XCTAssertTrue(lines.contains { $0.contains("`add-person`")
                              && $0.contains("[akashic-bootstrap](../akashic-bootstrap/SKILL.md) 第 5 步〈建完 person 之後指定對外名字〉") },
                          "\(skill) 教人 add-person 的那一行沒有指到對外名字那一步")
        }
    }

    // MARK: #678

    func testTheLibraryStepReadsKindNotTheDescription() throws {
        let text = try file("plugins/akashic-discovery/skills/akashic-work-references/SKILL.md")
        let lines = text.components(separatedBy: "\n")
        let start = try XCTUnwrap(lines.firstIndex { $0.hasPrefix("- library（D5）：") }, "找不到 D5")
        let items = lines[(start + 1)...].prefix { $0.hasPrefix("  ") }.filter { $0.range(of: #"^  [0-9]+\. "#, options: .regularExpression) != nil }
        let kinds = items.compactMap { $0.components(separatedBy: "`").dropFirst().first }
        XCTAssertEqual(kinds, ["rule", "document", "topic", "unmarked"], "四類要與工具的四個值相同")
        assertContains(lines[start], ["不拿它猜性質", "`kind`"], "D5 開頭")
        assertContains(items.first ?? "", ["venue 只有未歸戶的字面值", "`resolve-venues`"], "rule 那一類")
        assertContains(try file("Sources/AkashicCore/LibraryMembershipCheck.swift"), ["venue 只有未歸戶的字面值"], "工具的原因字樣")
        assertContains(items.last ?? "", ["`akashic library set-kind`", "不代他分類", "不要標成 `topic` 來解鎖"], "unmarked 那一類")
        XCTAssertFalse(text.contains("描述明寫成員由"), "D5 不得再照描述分類")
        XCTAssertFalse(text.contains("機器可讀的欄位由 #642 實作"), "#642 已經實作")
        XCTAssertFalse(try file("plugin/rules/source-of-truth-over-consent.md").contains("尚未跟上"), "規則檔還說這個 skill 沒有跟上")
        assertContains(try file("Sources/AkashicMCPKit/AkashicService.swift"), ["m?.kind ?? \"unmarked\""], "工具回的 kind")
    }
}
