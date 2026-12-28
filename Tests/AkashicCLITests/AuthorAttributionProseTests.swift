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
        let kinds = rows(section, startingWith: "| `").compactMap { row -> String? in
            let cell = row.split(separator: "|").first?.trimmingCharacters(in: .whitespaces)
            return cell?.trimmingCharacters(in: CharacterSet(charactersIn: "`"))
        }
        XCTAssertEqual(kinds, clueKinds)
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
