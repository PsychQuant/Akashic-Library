import XCTest
import Foundation

/// #720：author 篩選比對三種作者位置（person key 完全命中、已歸戶作者的 person 名字、未歸戶 literal）。
/// 行為由 `IndexQueryTests` 的 author-search-filter 測試釘住；這裡釘住對外的說明文字與行為一致。
final class AuthorSearchFilterProseTests: XCTestCase {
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

    /// 三種條件的固定說法；三處說明都要逐字含有。「姓名子字串」釘住比對方式是子字串（#720 verify 第 1 輪第 5 列）。
    private let needles = ["person key 完全命中", "姓名子字串", "已歸戶作者比對 person 的所有名字", "未歸戶作者比對 literal"]
    private let asciiNeedle = "僅 ASCII 字母不分大小寫"

    private func assertContains(_ text: String, _ wanted: [String], _ place: String,
                                file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(text.isEmpty, "\(place) 找不到", file: file, line: line)
        for needle in wanted {
            XCTAssertTrue(text.contains(needle), "\(place) 缺：\(needle)", file: file, line: line)
        }
    }

    /// `akashic_search` 那個 Tool 宣告裡的 author 說明行，不讓別的工具的同名參數替它過關。
    private func mcpAuthorLine() throws -> String {
        let server = try file("Sources/akashic-mcp/Server.swift")
        let tool = server.components(separatedBy: "Tool(name: \"akashic_search\"").dropFirst().first ?? ""
        let toolBlock = tool.components(separatedBy: "Tool(name:").first ?? ""
        return toolBlock.split(separator: "\n").first { $0.contains("\"author\": str(") }.map(String.init) ?? ""
    }

    /// bootstrap 第 1 步的正文（排除 fenced code，範例程式碼裡的字不算說明）。
    private func bootstrapStepOneProse() throws -> String {
        let skill = try file("plugin/skills/akashic-bootstrap/SKILL.md")
        var fenced = false
        var kept: [Substring] = []
        for line in SkillText.section(skill, "### 1. 先看 store 已經有什麼").split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix("```") { fenced.toggle(); continue }
            if !fenced { kept.append(line) }
        }
        return kept.joined(separator: "\n")
    }

    // spec-example: author-search-filter / The MCP description and the CLI help name person names and literals
    func testMCPDescriptionAndCLIHelpNamePersonNamesAndLiterals() throws {
        assertContains(try mcpAuthorLine(), needles, "akashic_search 的 author 說明")
        let query = try file("Sources/akashic/QueryCommands.swift")
        // 只認去掉前導空白後以 Option 屬性開頭的宣告行：註解掉的舊宣告不能替它過關（#720 verify 第 2 輪第 3 列）
        let cliAuthor = query.split(separator: "\n")
            .map { $0.drop { $0 == " " || $0 == "\t" } }
            .first { $0.hasPrefix("@Option(") && $0.contains("var author: String?") }.map(String.init) ?? ""
        assertContains(cliAuthor, needles, "akashic query --author 的 help")
    }

    // spec-example: author-search-filter / The bootstrap skill's step 1 says name search covers resolved authors
    func testBootstrapStepOneSaysNameSearchCoversResolvedAuthors() throws {
        assertContains(try bootstrapStepOneProse(), needles, "akashic-bootstrap 第 1 步")
    }

    // spec-example: author-search-filter / The descriptions limit case-insensitivity to ASCII letters
    func testDescriptionsLimitCaseInsensitivityToASCII() throws {
        assertContains(try mcpAuthorLine(), [asciiNeedle], "akashic_search 的 author 說明")
        assertContains(try bootstrapStepOneProse(), [asciiNeedle], "akashic-bootstrap 第 1 步")
    }

    // spec-example: author-search-filter / Step 1 says which MCP binary has name search for resolved authors
    func testBootstrapStepOneSaysWhichMCPBinaryHasNameSearch() throws {
        assertContains(try bootstrapStepOneProse(),
                       ["含 #720 的 binary", "舊版的 person key 仍是完全命中", "姓名子字串只比對未歸戶的 literal",
                        "只要結果沒有確認到要找的那一篇", "即使回了別的條目", "不能當成 store 沒有", "再用 person key 查一次"],
                       "akashic-bootstrap 第 1 步")
    }

    // spec-example: author-search-filter / The CV skill counts a person's works by person key
    func testCVSkillCountsWorksByPersonKey() throws {
        let cv = try file(".claude/skills/akashic-cv/SKILL.md")
        let countLines = cv.split(separator: "\n").filter { $0.contains("這個人現在庫內有幾篇") }
        XCTAssertFalse(countLines.isEmpty, "akashic-cv 找不到算著作數那一行")
        for line in countLines {
            XCTAssertTrue(line.contains("akashic person <person-key>"), "算著作數那一行沒有用 akashic person 帶 person key：\(line)")
            XCTAssertFalse(line.contains("--author"), "算著作數那一行仍用 --author：\(line)")
        }
    }
}
