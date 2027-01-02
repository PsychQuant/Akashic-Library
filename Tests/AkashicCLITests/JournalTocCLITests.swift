import XCTest
import Foundation

/// `akashic journal-toc` 的命令列（#958，真 binary）：版面、人的判斷、檢查，與呼叫不對時的結束碼。讀網站的路徑在 `JournalContentsReaderTests`。
final class JournalTocCLITests: XCTestCase {
    private var base: URL!

    override func setUpWithError() throws {
        base = FileManager.default.temporaryDirectory.appendingPathComponent("journal-cli-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: base) }

    private func cli(_ args: [String]) throws -> (status: Int32, output: String) {
        try CLITestHarness.run(["journal-toc"] + args, env: ["AKASHIC_HOME": base.appendingPathComponent("home").path])
    }

    private func write(_ name: String, _ text: String) throws -> String {
        let url = base.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    /// 一期已經讀過、狀態是 `empty` 的資料夾。
    private func folder() throws -> String {
        _ = try write("j/issues.json", #"{"source":"https://journal.example.org/all","retrieved":"t","issues":[{"year":"1947","volume":"12","label":"Issue 4 December 1947","url":"https://journal.example.org/12/4"}]}"#)
        _ = try write("j/progress.ndjson", #"{"url":"https://journal.example.org/12/4","year":"1947","volume":"12","label":"Issue 4 December 1947","retrieved":"t","status":"empty","count":0,"articles":[]}"# + "\n")
        return base.appendingPathComponent("j").path
    }

    // spectra-scenario: journal-catalog / A journal on a website that was read before / The built-in layouts are those of websites that were read
    func testTheBuiltInLayoutsAreThoseOfWebsitesThatWereRead() throws {
        let r = try cli(["layout"])
        XCTAssertEqual(r.status, 0, r.output)
        XCTAssertEqual(r.output, "cambridge-core\n")
    }

    // spectra-scenario: journal-catalog / A journal on another website / A mistyped field is refused by name
    func testAMistypedFieldIsRefusedByName() throws {
        let template = try cli(["layout", "cambridge-core"]).output
        let good = try cli(["layout", "--check", write("good.json", template)])
        XCTAssertEqual(good.status, 0, good.output)
        let bad = try cli(["layout", "--check", write("bad.json", template.replacingOccurrences(of: "\"article\":", with: "\"articles\":"))])
        XCTAssertEqual(bad.status, 64, bad.output)
        XCTAssertTrue(bad.output.contains("articles"), bad.output)
    }

    // spectra-scenario: journal-catalog / The website says that an issue does not exist / An absent issue with its note
    func testAnAbsentIssueWithItsNote() throws {
        let dir = try folder()
        let args = ["mark", "--dir", dir, "--as", "absent", "--volume", "12", "--label", "Issue 3 September 1947", "--note", "The page of volume 12 says that issue 3 was not published."]
        XCTAssertEqual(try cli(args).status, 64, "清單上沒有的期別要給年")
        let r = try cli(args + ["--year", "1947"])
        XCTAssertEqual(r.status, 0, r.output)
        let check = try cli(["check", "--dir", dir])
        XCTAssertEqual(check.status, 1, "12(4) 還是 empty")
        XCTAssertFalse(check.output.contains("Issue 3"), check.output)
        XCTAssertTrue(try String(contentsOfFile: dir + "/progress.ndjson", encoding: .utf8).contains("was not published"))
        XCTAssertTrue(try String(contentsOfFile: dir + "/issues.json", encoding: .utf8).contains("Issue 3 September 1947"))
        // 網站連得到的期別不能記成不存在
        XCTAssertEqual(try cli(["mark", "--dir", dir, "--as", "absent", "--volume", "12", "--label", "Issue 4 December 1947", "--note", "x"]).status, 64)
    }

    // spectra-scenario: journal-catalog / The website says that an issue does not exist / A judgement without a note is refused
    func testAJudgementWithoutANoteIsRefused() throws {
        let dir = try folder()
        let args = ["mark", "--dir", dir, "--as", "no-articles", "--volume", "12", "--label", "Issue 4 December 1947", "--note"]
        XCTAssertEqual(try cli(args + [" "]).status, 64)
        XCTAssertTrue(try String(contentsOfFile: dir + "/progress.ndjson", encoding: .utf8).contains(#""status":"empty""#))
        XCTAssertEqual(try cli(args + ["The page holds only the cover."]).status, 0)
        XCTAssertEqual(try cli(["check", "--dir", dir]).status, 0)
    }

    /// 標題印錯的判斷只對 mismatch 的期別；這一期是 empty。
    func testAWrongHeadingNeedsAMismatch() throws {
        let r = try cli(["mark", "--dir", folder(), "--as", "wrong-heading", "--volume", "12", "--label", "Issue 4 December 1947", "--note", "x"])
        XCTAssertEqual(r.status, 64, r.output)
        XCTAssertTrue(r.output.contains("mismatch"), r.output)
        XCTAssertEqual(try cli(["mark", "--dir", folder(), "--as", "read", "--volume", "12", "--label", "Issue 4 December 1947", "--note", "x"]).status, 64)
    }

    /// 年、卷、期別都相同的兩項：不指定就拒絕並印出兩個網址，`--url-file` 指定其中一項。
    func testOneOfTwoEntriesIsNamedByItsAddress() throws {
        let entries = ["s3", "s1"].map { #"{"year":"1968","volume":"33","label":"Supplement","url":"https://journal.example.org/33/\#($0)"\#($0 == "s1" ? #","notShown":true"# : "")}"# }
        _ = try write("j/issues.json", #"{"source":"https://journal.example.org/all","retrieved":"t","issues":[\#(entries.joined(separator: ","))]}"#)
        _ = try write("j/progress.ndjson", "")
        let dir = base.appendingPathComponent("j").path
        let args = ["mark", "--dir", dir, "--as", "absent", "--year", "1968", "--volume", "33", "--label", "Supplement", "--note", "This is the entry at s3."]
        let refused = try cli(args)
        XCTAssertEqual(refused.status, 64, refused.output)
        for needle in ["--url-file", "https://journal.example.org/33/s3", "https://journal.example.org/33/s1"] { XCTAssertTrue(refused.output.contains(needle), refused.output) }
        let r = try cli(args + ["--url-file", write("entry.txt", "https://journal.example.org/33/s1\n")])
        XCTAssertEqual(r.status, 0, r.output)
        XCTAssertTrue(try String(contentsOfFile: dir + "/progress.ndjson", encoding: .utf8).contains(#""url":"https://journal.example.org/33/s1""#))
        XCTAssertEqual(try cli(args + ["--url-file", base.appendingPathComponent("none.txt").path]).status, 64)
    }

    // spectra-scenario: journal-catalog / A program reads the check / The check in JSON
    func testCheckPrintsJSON() throws {
        let r = try cli(["check", "--dir", folder(), "--json"])
        XCTAssertEqual(r.status, 1, r.output)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(r.output.utf8)) as? [String: Any])
        XCTAssertEqual((object["unfinished"] as? [[String: Any]])?.first?["state"] as? String, "empty")
    }

    /// 呼叫不對是 64，而且一次都沒有呼叫瀏覽器：`--bin` 是一支會留下檔案的程式。
    func testAWrongCallDoesNotUseTheBrowser() throws {
        let trace = base.appendingPathComponent("called")
        let bin = try write("safari", "#!/bin/sh\ntouch '\(trace.path)'\nexit 1\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bin)
        let common = ["--dir", base.appendingPathComponent("new").path, "--profile", "p", "--bin", bin]
        let good = try write("url.txt", "https://journal.example.org/all\n")
        for args in [["read"] + common,                                                                                  // 還沒有清單
                     ["list", "--url-file", good] + common,                                                              // 第一次沒有給版面
                     ["list", "--url-file", good, "--layout", "no-such-layout"] + common,
                     ["list", "--url-file", try write("bad.txt", "http://journal.example.org/all\n"), "--layout", "cambridge-core"] + common,
                     ["list", "--url-file", try write("local.txt", "https://printer.local/all\n"), "--layout", "cambridge-core"] + common,
                     ["read", "--max", "0"] + common,
                     ["read", "--volume", "12"] + common,                                                                // 卷與期別要一起給
                     ["read", "--year", "1947"] + common,
                     ["read", "--url-file", good] + common,
                     ["read", "--max", "1", "--volume", "12", "--label", "Issue 4"] + common] {
            let r = try cli(args)
            XCTAssertEqual(r.status, 64, "\(args)\n\(r.output)")
            XCTAssertFalse(FileManager.default.fileExists(atPath: trace.path), "\(args)")
        }
    }
}
