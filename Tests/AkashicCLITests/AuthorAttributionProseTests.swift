import XCTest
import Foundation

/// #925：作者歸屬以作品全文為依據，其他來源都是線索；有線索而沒看過全文的歸屬標成「未核對」。
/// 規則與 skill 是模型照著執行的文字，這裡釘住能機械檢查的部分：依據寫在哪一列、兩種狀態各用哪個指令、線索清單只有一份。
final class AuthorAttributionProseTests: XCTestCase {
    private let rulePath = "plugin/rules/source-of-truth-over-consent.md"
    private let verifyPersonPath = "plugin/skills/akashic-verify-person/SKILL.md"
    private let clueKinds = ["orcid-self", "cv", "department", "crossref", "openalex", "semantic-scholar", "google-scholar"]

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

    private func rows(_ text: String, startingWith prefix: String) -> [String] {
        text.split(separator: "\n").map(String.init).filter { $0.hasPrefix(prefix) }
    }

    // spectra-scenario: author-attribution / A skill looks up what an author attribution rests on / The table has one author attribution row that names the full text
    func testTheTableHasOneAuthorAttributionRowThatNamesTheFullText() throws {
        let table = SkillText.section(try file(rulePath), "## 各類寫入的 source of truth")
        let attribution = rows(table, startingWith: "| 作者歸屬")
        XCTAssertEqual(attribution.count, 1, "「作者歸屬」要剛好一列")
        XCTAssertTrue(attribution.first?.contains("全文") ?? false, "「作者歸屬」的依據沒有寫全文")
        let identity = rows(table, startingWith: "| 身分判定")
        XCTAssertEqual(identity.count, 1, "「身分判定」要剛好一列")
        XCTAssertFalse(identity.first?.contains("person") ?? true, "作者歸屬已另立一列，「身分判定」不該再含 person")
    }

    // spectra-scenario: author-attribution / A work is attributed before its full text is available / The section gives one command for each state
    func testTheSectionGivesOneCommandForEachState() throws {
        let section = SkillText.section(try file(rulePath), "## 作者歸屬的兩種狀態")
        let unverified = try XCTUnwrap(rows(section, startingWith: "| 未核對").first, "沒有「未核對」一列")
        XCTAssertTrue(unverified.contains("--apply"), unverified)
        XCTAssertFalse(unverified.contains("--judge"), unverified)
        let verified = try XCTUnwrap(rows(section, startingWith: "| 已由全文核對").first, "沒有「已由全文核對」一列")
        for needle in ["--judge", "全文核對：", "sha256:"] {
            XCTAssertTrue(verified.contains(needle), "「已由全文核對」缺 \(needle)")
        }
    }

    // spectra-scenario: author-attribution / A skill meets an ORCID work list / The clue list has seven kinds in order
    func testTheClueListHasSevenKindsInOrder() throws {
        let section = SkillText.section(try file(rulePath), "### 線索的種類")
        XCTAssertEqual(SkillText.firstColumn(section), clueKinds.map { "`\($0)`" }, "表格的每一列都要是這七種，次序也要對")
        for needle in ["只有這七種", "不得依性質相似類推"] {
            XCTAssertTrue(section.contains(needle), "〈線索的種類〉缺 \(needle)")
        }
    }

    // spectra-scenario: author-attribution / A skill meets an ORCID work list / The verification skill has one kind of decisive evidence
    func testTheVerificationSkillHasOneKindOfDecisiveEvidence() throws {
        let section = SkillText.section(try file(verifyPersonPath), "### 什麼算「決定性」")
        for needle in ["只有 1 類", "全文", "source-of-truth-over-consent"] {
            XCTAssertTrue(section.contains(needle), "〈什麼算「決定性」〉缺 \(needle)")
        }
        XCTAssertFalse(section.contains("現有 3 類"), "舊的三類還在")
    }

    // spectra-scenario: author-attribution / A skill meets an ORCID work list / Retired statements about ORCID are gone
    func testRetiredStatementsAboutORCIDAreGone() throws {
        let retired = [
            ("plugin/skills/akashic-bootstrap/references/person-sources.md", "**最高**——本人維護、零消歧錯誤"),
            (".claude/skills/akashic-cv/SKILL.md", "清單的權威來源是 ORCID"),
            (".claude/skills/akashic-cv/SKILL.md", "可直接寫入？"),
            ("plugin/skills/akashic-verify-person/references/verification-traps.md", "要當**決定性**證據，只採本人那一批"),
        ]
        for (path, text) in retired {
            XCTAssertFalse(try file(path).contains(text), "\(path) 還有被取代的說法：\(text)")
        }
    }

    // spectra-scenario: author-attribution / The full text shows that a recorded attribution is wrong / The table covers six cases and says how to take an attribution back
    func testTheTableCoversSixCasesAndSaysHowToTakeAnAttributionBack() throws {
        let section = SkillText.section(try file(rulePath), "### 每一種情況怎麼寫")
        XCTAssertEqual(SkillText.firstColumn(section),
                       ["全文證實是他", "全文證實不是他", "有線索指名他，全文還沒證實也沒推翻",
                        "沒有線索指名他，年代或領域明顯不合", "沒有線索指名他，查過仍判不出來", "沒有線索指名他，也還沒查"])
        let wrong = try XCTUnwrap(SkillText.line(in: section, startingWith: "| 全文證實不是他"))
        XCTAssertTrue(wrong.contains("先退回姓名文字，再 `--refute`"), wrong)
        for needle in ["--replace-authors", "release", "只有這六種情況", "不得依性質相似類推", "用第一個符合的", "作者位已經歸給別人時", "升不上去"] {
            XCTAssertTrue(section.contains(needle), "〈每一種情況怎麼寫〉缺 \(needle)")
        }
    }

    // spectra-scenario: author-attribution / A clue names a person on an ambiguous row / The first case keeps the literal and still records the clue
    func testAnAmbiguousRowKeepsTheLiteralAndStillRecordsTheClue() throws {
        let section = SkillText.section(try file(rulePath), "### 每一種情況怎麼寫")
        let row = try XCTUnwrap(SkillText.line(in: section, startingWith: "| 有線索指名他，全文還沒證實也沒推翻"))
        for needle in ["歧義列", "留姓名文字"] { XCTAssertTrue(row.contains(needle), row) }
        XCTAssertTrue(section.contains("不論落在哪一列"), "線索標籤要在每一列都加")
    }

    // spectra-scenario: author-attribution / A skill is about to write the result of a check / The skills no longer give their own way out
    func testTheSkillsNoLongerGiveTheirOwnWayOut() throws {
        let promote = "plugin/skills/akashic-promote-literals/SKILL.md"
        for (path, text) in [(verifyPersonPath, "→ 顯式 apply"), (verifyPersonPath, "**只記錄結論、不寫入**"), (verifyPersonPath, "這類線索內容以 `store-source` 存檔"),
                             (promote, "再顯式 apply。這條升格"), (promote, "升 exact 再 apply"), (promote, "把未核對的核對完"),
                             (promote, "只是這個提名明顯不合"), (".claude/skills/akashic-cv/SKILL.md", "補進 person 的 `names` 再跑一次")] {
            XCTAssertFalse(try file(path).contains(text), "\(path) 還有自己的出口：\(text)")
        }
        for path in [verifyPersonPath, promote, ".claude/skills/akashic-cv/SKILL.md"] {
            XCTAssertTrue(try file(path).contains("每一種情況怎麼寫"), "\(path) 沒有指到規則的〈每一種情況怎麼寫〉")
        }
    }

    // spectra-scenario: author-attribution / A CV brings in a batch of works / The batch command names the works
    func testTheBatchCommandNamesTheWorks() throws {
        let text = try file(".claude/skills/akashic-cv/SKILL.md")
        let commands = text.split(separator: "\n").filter { $0.hasPrefix("akashic resolve-people") && $0.contains("--apply") }
        XCTAssertEqual(commands.count, 1, "寫入的命令要剛好一行")
        for needle in ["--citekey", "--tier exact"] { XCTAssertTrue(commands.first?.contains(needle) ?? false, "命令缺 \(needle)") }
        XCTAssertFalse(text.contains("OpenAlex、Scopus 等聚合來源"), "第三層還有清單以外的來源")
        // 先記線索、再歸戶：中途停下時不會留下不知道憑什麼歸戶的
        let lines = text.split(separator: "\n")
        let tag = try XCTUnwrap(lines.firstIndex { $0.hasPrefix("akashic tag <citekey> --add clue:<種類>:") })
        let apply = try XCTUnwrap(lines.firstIndex { $0.hasPrefix("akashic resolve-people") && $0.contains("--apply") })
        XCTAssertLessThan(tag, apply)
    }

    // spectra-scenario: author-attribution / Two people have the same name on ORCID / The clue and the skill compare the iD
    func testTheClueAndTheSkillCompareTheID() throws {
        let clue = try XCTUnwrap(SkillText.line(in: SkillText.section(try file(rulePath), "### 線索的種類"), startingWith: "| `orcid-self`"))
        XCTAssertTrue(clue.contains("source-orcid.path"), clue)
        let facts = SkillText.section(try file(verifyPersonPath), "### 兩則來源可靠性事實")
        XCTAssertTrue(facts.contains("只有 `source-orcid.path` 等於本人 iD 的條目算自報"))
        XCTAssertFalse(facts.contains(".institutions"), "OpenAlex 自己整理的機構不是論文印的單位")
        for path in ["plugin/skills/akashic-verify-person/references/verification-traps.md", "plugin/skills/akashic-bootstrap/references/person-sources.md"] {
            // 每一行提到本人登錄的，都要寫出判準是 iD。只認得「本人登錄」這個詞，換個說法的看不到
            let lines = try file(path).split(separator: "\n").filter { $0.contains("本人登錄") }
            XCTAssertFalse(lines.isEmpty, "\(path) 沒有寫本人登錄怎麼認")
            for line in lines { XCTAssertTrue(line.contains("iD"), "\(path)：\(line)") }
        }
    }

    // spectra-scenario: author-attribution / Two authors of one work share a family name and initials / The clue needs exactly one matching author
    func testTheClueNeedsExactlyOneMatchingAuthor() throws {
        XCTAssertTrue(SkillText.section(try file(rulePath), "### 線索的種類").contains("這一篇有兩個作者位都可能是他時，不算指名"))
        XCTAssertTrue(SkillText.section(try file(verifyPersonPath), "### 兩則來源可靠性事實").contains("相同的要剛好一位"))
    }

    /// 表格的每一列都要讀得到，連省略開頭直線、前面有空格的寫法也算；三張 issue 的表格測試都靠這個函式。
    func testFirstColumnReadsEveryRowOfATable() {
        let table = "前文\n\n名稱 | 說明\n---|---\n| `a` | 1 |\n  | `b` | 2 |\n`c` | 3\n\n| 另一張表 | x |"
        XCTAssertEqual(SkillText.firstColumn(table), ["`a`", "`b`", "`c`"])
    }

    /// 線索的高低只寫在規則檔：其他檔指過去，不另抄一份。
    func testOtherFilesPointToTheRuleInsteadOfCopyingTheList() throws {
        for path in ["plugin/skills/akashic-bootstrap/references/person-sources.md", ".claude/skills/akashic-cv/SKILL.md",
                     verifyPersonPath, "plugin/skills/akashic-promote-literals/SKILL.md", ".claude/rules/literal-first-then-key.md"] {
            let text = try file(path)
            XCTAssertTrue(text.contains("作者歸屬的兩種狀態"), "\(path) 沒有指到規則的〈作者歸屬的兩種狀態〉")
            let copied = rows(text, startingWith: "| `").filter { row in clueKinds.contains { row.hasPrefix("| `\($0)`") } }
            XCTAssertLessThan(copied.count, 2, "\(path) 另抄了一份線索清單")
        }
    }
}

extension SkillText {
    /// 這一節第一張表每一個資料列的第一欄。以分隔列找到表格，從它的下一行到空行為止，每一行都是一列：
    /// Markdown 的每一列都可以省略開頭的直線，前面也可以有空格。
    static func firstColumn(_ section: String) -> [String] {
        let lines = section.split(separator: "\n", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let rule = lines.firstIndex(where: { $0.contains("|") && $0.contains("-") && $0.allSatisfy { "|:- ".contains($0) } }) else { return [] }
        return lines[(rule + 1)...].prefix { !$0.isEmpty }.map { row in
            let cells = (row.hasPrefix("|") ? String(row.dropFirst()) : row).split(separator: "|", omittingEmptySubsequences: false)
            return cells.first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        }
    }

    /// 以 `prefix` 開頭的那一個清單項目，連同它折到下一行的部分：到下一個同級項目、空行或標題為止。
    static func item(in text: String, startingWith prefix: String) -> String? {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let start = lines.firstIndex(where: { $0.hasPrefix(prefix) }) else { return nil }
        let rest = lines[(start + 1)...].prefix { !$0.hasPrefix("- ") && !$0.hasPrefix("#") && !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return ([lines[start]] + rest).joined(separator: "\n")
    }
}
