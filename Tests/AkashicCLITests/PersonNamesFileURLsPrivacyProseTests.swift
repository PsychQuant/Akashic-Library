import XCTest
import Foundation

/// #762、#849、#830：三處 plugin 文字。這些是模型照著執行的文字，這裡只釘住可以機械檢查的事：
/// - #762：`akashic-bootstrap` 第 5 步寫了建完 person 之後指定 `authorized` 的兩條路，寫的命令與旗標在 CLI 的原始碼裡真的存在；
/// - #849：`web-access.md`〈開哪個網址〉底下有「網址指向檔案」一節，寫了不交給區塊一、先問使用者與 2026-12-02 的量測；
/// - #830：`site-knowledge-goes-back-into-the-plugin` 第 5 條〈不寫的〉有非公開人士那一類，「已經寫進檔的」那張清單有它的處理，
///   而且那張清單的條數與句子說的「只有這 N 種」對得上（〈不寫的〉那一句寫「只有這幾類」、沒有數字，只核對它有條列；PR #911 verify 第 12 列）。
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
                           "「挑出來的」",
                           // PR #911 verify 第 3 列：authorized 是每個書寫系統各一個，引用形不指定
                           "**每個書寫系統各一個**", "「姓, 名」", "`export-bib`",
                           // 第 6 列：步驟 4 的報告範本有對外名字
                           "步驟 4 的乾跑報告",
                           // 第 8 列：store format ≥ 22
                           "store format ≥ 22", "`blockedByNameClassificationGate`"], "建完 person 那一段")
        let routes = bullets(after: "**建完 person 之後指定對外名字", in: step)
        XCTAssertEqual(routes.count, 2, "指定的路要是兩條：\(routes)")
        let update = routes.first ?? ""
        assertContains(update, ["`akashic_update_person`", "整份替換", "`--dry-run`",
                                // 第 1 列：自由文字不經 shell 引號，JSON 由 stdin、理由從檔案讀
                                "不經 shell 引號", "`akashic update-person --library <store> --key <key> --judgement \"$(cat \"<W>/why-<序號>.txt\")\"",
                                "< \"<W>/names-<序號>.json\"", "`^[a-z0-9][a-z0-9-]*$`",
                                // 第 2 列：寫之前讀出現有名字、寫完讀回
                                "`akashic person --library <store> <key> --json`", "不列哪些名字會被拿掉", "寫完讀回", "`judgementsRecorded`",
                                // 2026-12-25 審查第 3 列：讀到的是顯示用的字串，逃脫過或截斷過的不照抄寫回
                                "含 `\\u{`", "「…（已截斷）」", "停下", "不照抄寫回",
                                // 同一輪第 1 列：使用者另外給了名字時，讀回會多一個
                                "多出的恰好是那一個",
                                // 第 3 列
                                "\"authorized\":[\"<漢字對外名字>\",\"<拉丁字母對外名字>\"]"], "update-person 那一條")
        XCTAssertFalse(update.contains("--fields '"), "update-person 那一條不可把 JSON 放進 shell 單引號（PR #911 verify 第 1 列）")
        XCTAssertFalse(update.contains("--judgement '"), "update-person 那一條不可把理由放進 shell 單引號（PR #911 verify 第 1 列）")
        let authorize = routes.last ?? ""
        assertContains(authorize, ["`akashic authorize-names --library <store> --apply --judgement \"$(cat \"<W>/why-<序號>.txt\")\"`",
                                   "**整個 store**", "不只這次建的", "`person 總數`", "`已指定（不動）`", "`no authorized name: N person`",
                                   // 第 4 列：只在使用者同意由工具挑名字時用，寫完逐一讀回列給使用者
                                   "**只在使用者同意由工具替他挑名字時用**", "逐一讀回",
                                   // 第 5 列：`--yes` 不是指名
                                   "不是指名", "`akashic doctor --library <store>`",
                                   // 2026-12-25 審查第 2 列：唯一候選是引用形也採用，寫完從 doctor 的另一個人數看得出來
                                   "引用形也照樣採用", "`authorized only by citation form: N person`"], "authorize-names 那一條")
        XCTAssertFalse(authorize.contains("--judgement '"), "authorize-names 那一條不可把理由放進 shell 單引號")
    }

    /// 步驟 4 報告範本的「新建 person」那一段。範本在 code fence 裡，`SkillText.section` 不把 fence 裡的 `###` 當標題：
    /// 取「### 新建 person」到下一個「### 」之間。
    private func newPeopleTemplate() throws -> String {
        let step4 = SkillText.section(try file("plugin/skills/akashic-bootstrap/SKILL.md"), "### 4. 乾跑報告")
        let start = try XCTUnwrap(step4.range(of: "### 新建 person"), "步驟 4 範本沒有「新建 person」")
        let rest = step4[start.upperBound...]
        return String(rest[..<(rest.range(of: "\n### ")?.lowerBound ?? rest.endIndex)])
    }

    /// PR #911 verify 第 6 列：「列進乾跑報告」寫在步驟 5，步驟 4 的報告範本也要有那一欄，照順序做的人做報告時才知道要列。
    func testStep4ReportTemplateListsTheAuthorizedName() throws {
        let newPeople = try newPeopleTemplate()
        XCTAssertTrue(newPeople.contains("對外名字"), "步驟 4 範本的「新建 person」沒有對外名字那一欄：\(newPeople)")
    }

    /// 2026-12-25 審查第 1 列：步驟 5 寫「只有引用形時先不指定，列給使用者問」，範本卻替來源只有引用形的人列了一個來源裡沒有的倒轉名字。
    /// 範本指定的名字要是那個人的來源裡就有的寫法、不是「姓, 名」；另外要示範一個只有引用形、先不指定的人。
    func testStep4TemplateDesignatesOnlyNamesFoundInTheSource() throws {
        var sources: [String] = []   // 目前這個人 `←` 後面引號裡的寫法
        var designated = 0, leftOpen = 0
        for line in try newPeopleTemplate().components(separatedBy: "\n") {
            if let arrow = line.range(of: "←") {
                sources = line[arrow.upperBound...].components(separatedBy: "\"").enumerated()
                    .filter { $0.offset % 2 == 1 }.map { $0.element }
                continue
            }
            guard line.trimmingCharacters(in: .whitespaces).hasPrefix("對外名字") else { continue }
            if line.contains("先不指定") {
                leftOpen += 1
                XCTAssertFalse(sources.isEmpty, "先不指定的那一列上面沒有來源的寫法")
                XCTAssertTrue(sources.allSatisfy { $0.contains(", ") }, "先不指定的是只有引用形的人，來源卻有別的寫法：\(sources)")
                continue
            }
            let opening = try XCTUnwrap(line.range(of: "「"), "對外名字那一列沒有寫是哪一個名字：\(line)")
            let closing = try XCTUnwrap(line.range(of: "」"), "對外名字那一列沒有寫是哪一個名字：\(line)")
            let name = String(line[opening.upperBound..<closing.lowerBound])
            designated += 1
            XCTAssertTrue(sources.contains(name), "範本指定的對外名字「\(name)」不在來源的寫法裡：\(sources)")
            XCTAssertFalse(name.contains(","), "範本指定了引用形：「\(name)」")
        }
        XCTAssertGreaterThan(designated, 0, "範本沒有示範指定對外名字")
        XCTAssertGreaterThan(leftOpen, 0, "範本沒有示範只有引用形、先不指定的人")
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
        assertContains(commands, ["print(\"no authorized name: ", "nameGaps.people.count) person",
                                  "print(\"authorized only by citation form: \\(citationOnly.count) person\""], "doctor 的原始碼")
        // SKILL 寫「唯一候選是引用形也照樣採用」：只有一個候選的那一支先採用、不看寫法，消去引用形在它之後
        let propose = try file("Sources/AkashicStoreIO/AuthorizedNameMigration.swift")
        let sole = try XCTUnwrap(propose.range(of: "if candidates.count == 1 {"), "propose 沒有唯一候選那一支")
        let filter = try XCTUnwrap(propose.range(of: "candidates.filter { !NameForm.isCitationForm($0) }"), "propose 沒有消去引用形那一行")
        XCTAssertTrue(sole.lowerBound < filter.lowerBound, "propose 先消去引用形才看唯一候選：SKILL 的「引用形也照樣採用」要改")
        // SKILL 寫「讀到的名字含 `\\u{` 或以「…（已截斷）」結尾時停下」：讀取面回的是 displaySafe 過的名字
        assertContains(try file("Sources/AkashicMCPKit/AkashicService.swift"),
                       ["personDict[\"names\"] = record.names.all.map { displaySafe($0, max: 200) }"], "person 讀取面")
        assertContains(try file("Sources/AkashicCore/Models.swift"),
                       ["put(String(format: \"\\\\u{%04X}\", v))", "return truncated ? body + \"…（已截斷）\" : body"], "displaySafe")
        let update = try file("Sources/akashic/UpdatePersonCommand.swift")
        assertContains(update, ["commandName: \"update-person\"", "var key: String", "var fields: String?", "var dryRun: Bool",
                                "var judgement: String?"], "update-person 的原始碼")
        let add = try file("Sources/akashic/PersonDivergenceCommands.swift")
        assertContains(add, ["commandName: \"add-person\"", "var name: [String]", "#227 起全部進 variant"], "add-person 的原始碼")
        // SKILL 寫「`--fields` 不給時從 stdin 讀」、讀回用 `akashic person <key> --json`、format 不足時乾跑回 `blockedByNameClassificationGate`
        assertContains(update, ["FileHandle.standardInput.readDataToEndOfFile()"], "update-person 從 stdin 讀 fields")
        assertContains(try file("Sources/akashic/PersonCommand.swift"), ["commandName: \"person\"", "var json: Bool"], "person 的原始碼")
        let service = try file("Sources/AkashicMCPKit/UpdatePerson.swift")
        assertContains(service, ["out[\"blockedByNameClassificationGate\"]", "result[\"judgementsRecorded\"]"], "update-person 的服務")
    }

    // MARK: #849

    func testWebAccessSaysNotToOpenFileURLsInBlockOne() throws {
        let opening = SkillText.section(try file("plugin/skills/akashic-bootstrap/references/web-access.md"), "## 開哪個網址")
        let s = SkillText.section(opening, "### 網址指向檔案、不是頁面時")
        XCTAssertFalse(s.isEmpty, "web-access.md〈開哪個網址〉底下沒有〈網址指向檔案、不是頁面時〉")
        assertContains(s, ["**不交給區塊一**", "`akashic-fetch-fulltext`", "說明頁", "**先問使用者**", "下載資料夾", "2026-12-02",
                           "`tab lock: 0 tabs match`", "沒有量的"], "〈網址指向檔案、不是頁面時〉")
        // PR #911 verify 第 14 列：akashic-fetch-fulltext 只收 citekey、DOI 或 Internet Archive 的 item，`take` 只收 PDF，
        // 其他檔案不是「沒有量過」，是走不通；停下、把網址列給使用者
        let read = try XCTUnwrap(SkillText.line(in: s, startingWith: "- 要讀檔案的內容"), "沒有「要讀檔案的內容」那一條")
        assertContains(read, ["庫裡有 DOI 的作品的 PDF", "`take` 只收 PDF", "走不通", "停下", "列給使用者", "`--landing`"], "要讀檔案的內容那一條")
        XCTAssertFalse(read.contains("取不取得到，沒有量過"), "要讀檔案的內容那一條不可再說其他檔案只是沒有量過")
        XCTAssertNotNil(SkillText.line(in: s, startingWith: "| `.docx`"), "量測表沒有 .docx 那一列")
        XCTAssertNotNil(SkillText.line(in: s, startingWith: "| `.pdf`"), "量測表沒有 .pdf 那一列")
    }

    // MARK: #830

    func testRule5HasAClassForNonPublicPeople() throws {
        let rule = try file("plugin/rules/site-knowledge-goes-back-into-the-plugin.md")
        let classes = bullets(after: "**不寫的**", in: rule)
        let people = try XCTUnwrap(classes.first { $0.hasPrefix("- 非公開人士的姓名") }, "〈不寫的〉沒有非公開人士那一類")
        assertContains(people, ["電子郵件地址", "寫成角色", "查了幾筆", "#830",
                                // PR #911 verify 第 10 列：主機本身認得出是誰時只寫頁面種類；第 13 列：拿不準就當非公開
                                "主機本身認得出是誰時只寫頁面的種類", "拿不準就當非公開"], "非公開人士那一類")
        let handling = bullets(after: "已經寫進檔的，照下面處理", in: rule)
        let peopleHandling = try XCTUnwrap(handling.first { $0.hasPrefix("- 非公開人士的姓名、聯絡方式與其他 ID：2026-12-24 起寫成這一類的") },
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
        // PR #911 verify 第 11 列：新類別含「其他 ID」，例外的點名也要含它
        let named = ["2026-11-21 起寫成前四類的句子", "憑證與存取權杖", "非公開人士姓名、聯絡方式與其他 ID"].filter { p.contains($0) }
        XCTAssertEqual(stated, 3, "第 5 條「已經寫進檔的」有三種不照「加註、不刪」：第 3 條寫的是 \(stated) 種")
        XCTAssertEqual(named.count, stated, "第 3 條寫 \(stated) 種例外，點名了 \(named.count) 種：\(named)")
    }
}
