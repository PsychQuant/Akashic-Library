import XCTest
import Foundation

/// #762、#849、#830：三處 plugin 文字。這些是模型照著執行的文字，這裡只釘住可以機械檢查的事：
/// - #762：`akashic-bootstrap` 第 5 步寫了建完 person 之後指定 `authorized` 的兩條路，寫的命令與旗標在 CLI 的原始碼裡真的存在；
/// - #849：`web-access.md`〈開哪個網址〉底下有「網址指向檔案」一節，寫了不交給區塊一、先問使用者與 2026-12-02 的量測；
/// - #830：`site-knowledge-goes-back-into-the-plugin` 第 5 條〈不寫的〉有非公開人士那一類，「已經寫進檔的」那張清單有它的處理，
///   兩張封閉清單的條數與句子說的「只有這幾類／這 N 種」對得上。
final class PersonNamesFileURLsPrivacyProseTests: XCTestCase {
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

    /// 從 `marker` 那一行之後，到下一個不是 `- ` 開頭的非空行為止的條列（跳過 marker 與條列之間的空行）。
    private func bullets(after marker: String, in text: String) -> [String] {
        let lines = text.components(separatedBy: "\n")
        guard let start = lines.firstIndex(where: { $0.hasPrefix(marker) }) else { return [] }
        var out: [String] = []
        for line in lines[(start + 1)...] {
            if line.hasPrefix("- ") { out.append(line); continue }
            if line.trimmingCharacters(in: .whitespaces).isEmpty && out.isEmpty { continue }
            break
        }
        return out
    }

    // MARK: #762

    func testBootstrapStep5SaysHowToDesignateTheAuthorizedName() throws {
        let step = SkillText.section(try file("plugin/skills/akashic-bootstrap/SKILL.md"), "### 5. 寫入")
        let p = try XCTUnwrap(SkillText.paragraph(in: step, startingWith: "**建完 person 之後指定對外名字（`authorized`）**"),
                              "akashic-bootstrap 第 5 步沒有建完 person 之後指定 authorized 的一段")
        assertContains(p, ["`akashic add-person <key> --name … --name …`", "`names.variant`", "#227", "#564", "`no authorized name`",
                           "「挑出來的」"], "建完 person 那一段")
        let routes = bullets(after: "**建完 person 之後指定對外名字", in: step)
        XCTAssertEqual(routes.count, 2, "指定的路要是兩條：\(routes)")
        assertContains(routes.first ?? "", ["`akashic update-person --key <key> --fields", "--judgement '<理由>'", "`--dry-run`",
                                            "`akashic_update_person`", "整份替換"], "update-person 那一條")
        assertContains(routes.last ?? "", ["`akashic authorize-names --library <store> --apply --judgement '<理由>'`", "**整個 store**",
                                           "不只這次建的", "`--library`（或 `--yes`）", "`person 總數`", "`已指定（不動）`",
                                           "`no authorized name: N person`"], "authorize-names 那一條")
    }

    /// SKILL 寫的命令名與旗標要在 CLI 的原始碼裡：ArgumentParser 把 `dryRun` 寫成 `--dry-run`，其餘照屬性名。
    func testTheCommandsInStep5ExistInTheCLISource() throws {
        let commands = try file("Sources/akashic/Commands.swift")
        let authorize = try XCTUnwrap(commands.components(separatedBy: "\nstruct ").first { $0.hasPrefix("AuthorizeNames:") },
                                      "Commands.swift 沒有 AuthorizeNames")
        assertContains(authorize, ["commandName: \"authorize-names\"", "@OptionGroup var options: LibraryOptions", "var apply: Bool",
                                   "var judgement: String?", "assertDestructiveTargetNamed(\"authorize-names\")",
                                   "print(\"person 總數: ", "print(\"  已指定（不動）: "], "authorize-names 的原始碼")
        // SKILL 寫「以 `--library`（或 `--yes`）指名」：閘的通過條件就是這兩個之一
        assertContains(try file("Sources/akashic/DestructiveTargetGate.swift"), ["if explicitLibrary != nil || yes { return }"], "寫入閘")
        assertContains(try file("Sources/akashic/CLI.swift"), ["var yes = false"], "LibraryOptions")
        assertContains(commands, ["print(\"no authorized name: ", "nameGaps.people.count) person"], "doctor 的原始碼")
        let update = try file("Sources/akashic/UpdatePersonCommand.swift")
        assertContains(update, ["commandName: \"update-person\"", "var key: String", "var fields: String?", "var dryRun: Bool",
                                "var judgement: String?"], "update-person 的原始碼")
        let add = try file("Sources/akashic/PersonDivergenceCommands.swift")
        assertContains(add, ["commandName: \"add-person\"", "var name: [String]", "#227 起全部進 variant"], "add-person 的原始碼")
    }

    // MARK: #849

    func testWebAccessSaysNotToOpenFileURLsInBlockOne() throws {
        let opening = SkillText.section(try file("plugin/skills/akashic-bootstrap/references/web-access.md"), "## 開哪個網址")
        let s = SkillText.section(opening, "### 網址指向檔案、不是頁面時")
        XCTAssertFalse(s.isEmpty, "web-access.md〈開哪個網址〉底下沒有〈網址指向檔案、不是頁面時〉")
        assertContains(s, ["**不交給區塊一**", "`akashic-fetch-fulltext`", "說明頁", "**先問使用者**", "下載資料夾", "2026-12-02",
                           "`tab lock: 0 tabs match`", "沒有量的"], "〈網址指向檔案、不是頁面時〉")
        XCTAssertNotNil(SkillText.line(in: s, startingWith: "| `.docx`"), "量測表沒有 .docx 那一列")
        XCTAssertNotNil(SkillText.line(in: s, startingWith: "| `.pdf`"), "量測表沒有 .pdf 那一列")
    }

    // MARK: #830

    func testRule5HasAClassForNonPublicPeople() throws {
        let rule = try file("plugin/rules/site-knowledge-goes-back-into-the-plugin.md")
        let classes = bullets(after: "**不寫的**", in: rule)
        let people = try XCTUnwrap(classes.first { $0.hasPrefix("- 非公開人士的姓名") }, "〈不寫的〉沒有非公開人士那一類")
        assertContains(people, ["電子郵件地址", "寫成角色", "查了幾筆", "#830"], "非公開人士那一類")
        let handling = bullets(after: "已經寫進檔的，照下面處理", in: rule)
        let peopleHandling = try XCTUnwrap(handling.first { $0.hasPrefix("- 非公開人士的姓名與聯絡方式：2026-12-24 起寫成這一類的") },
                                           "「已經寫進檔的」沒有非公開人士那一類的處理（只管 2026-12-24 起寫成的）")
        // 之前已在檔裡的怎麼處理 #830 沒有定：規則不替維護者決定，只說不改、回報、由維護者裁決
        assertContains(peopleHandling, ["之前已在檔裡的不改", "由維護者裁決", "#830 沒有定"], "非公開人士那一類的處理")
        XCTAssertFalse(peopleHandling.contains("不論哪一天"), "非公開人士那一類的處理不能蓋過第 3 條「舊列加註、不刪」：\(peopleHandling)")
    }

    /// 封閉清單的句子寫了幾種，條列就要恰好幾條：加了一類而句子沒跟著改（或反過來），讀的人會照錯的那一個做。
    func testRule5ClosedListsMatchTheirStatedCounts() throws {
        let rule = try file("plugin/rules/site-knowledge-goes-back-into-the-plugin.md")
        let handlingIntro = try XCTUnwrap(SkillText.line(in: rule, startingWith: "已經寫進檔的，照下面處理"), "沒有「已經寫進檔的」那一句")
        let words = ["一": 1, "兩": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8]
        let stated = try XCTUnwrap(words.first { handlingIntro.contains("只有這\($0.key)種") }?.value, "那一句沒有寫「只有這 N 種」")
        XCTAssertEqual(bullets(after: "已經寫進檔的，照下面處理", in: rule).count, stated, "「已經寫進檔的」的條數與句子寫的不同")
        XCTAssertGreaterThan(bullets(after: "**不寫的**", in: rule).count, 0, "〈不寫的〉沒有條列")
    }

    /// 第 3 條「舊的列與舊的句子加註、不刪」寫了幾種例外，就要恰好列出幾種，而且三種都點名：
    /// 第 5 條多了非公開人士那一種之後，第 3 條仍寫「兩種例外」，讀的人會照第 3 條把那一類留著。
    func testRule3NamesEveryExceptionToKeepingOldRows() throws {
        let rule = try file("plugin/rules/site-knowledge-goes-back-into-the-plugin.md")
        let p = try XCTUnwrap(SkillText.line(in: rule, startingWith: "**與 `SKILL.md` 的句子不同時，同一個變更裡改那一句**"), "沒有第 3 條那一段")
        XCTAssertTrue(p.contains("加註、不刪"), "第 3 條那一段沒有「加註、不刪」")
        let words = ["一": 1, "兩": 2, "三": 3, "四": 4, "五": 5]
        let stated = try XCTUnwrap(words.first { p.contains("\($0.key)種例外見第 5 條") }?.value, "第 3 條沒有寫「N 種例外見第 5 條」")
        let named = ["2026-11-21 起寫成前四類的句子", "憑證與存取權杖", "非公開人士姓名與聯絡方式"].filter { p.contains($0) }
        XCTAssertEqual(stated, 3, "第 5 條「已經寫進檔的」有三種不照「加註、不刪」：第 3 條寫的是 \(stated) 種")
        XCTAssertEqual(named.count, stated, "第 3 條寫 \(stated) 種例外，點名了 \(named.count) 種：\(named)")
    }
}
