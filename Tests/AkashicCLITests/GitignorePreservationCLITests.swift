import XCTest
import Foundation
@testable import AkashicStoreIO

/// #700 b31 W5 MEDIUM 0、1，以真 binary 重現：`ensureLayout` 對讀不懂的 `.gitignore` 先前當成空檔、整份以「只含 sources 區塊」的內容替換——
/// 使用者原有的規則（擋 raw 逐字稿的 `*.srt` 之類）全部消失、沒有任何訊息；symlink 被換成一般檔。`file add`、`doctor` 都經過那裡。
///
/// 現在：讀不懂的不改寫——`file add` 在建立任何東西之前具名拒絕（不寫 registry、不建 store.yaml）；`doctor` 照常建佈局、`.gitignore` 不動、
/// 印一則 warning、結束碼 0。要加區塊時只在尾端附加位元組。每一格都逐位元組比對 `.gitignore`（symlink 則比對它指向的檔，並確認它還是 symlink）。
///
/// scratch：`--config`、`--library` 與 `AKASHIC_HOME` 都指暫存目錄。
final class GitignorePreservationCLITests: XCTestCase {
    private var base: URL!
    private var home: URL!
    private var config: String { home.appendingPathComponent("config.yaml").path }

    override func setUpWithError() throws {
        base = FileManager.default.temporaryDirectory.appendingPathComponent("akashic-gitignore-\(UUID().uuidString)")
        home = base.appendingPathComponent("home")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws {
        // mode 000 的檔留著也刪得掉（目錄可寫）；保險起見先放開
        if let e = FileManager.default.enumerator(atPath: base.path) {
            for case let p as String in e { chmod(base.appendingPathComponent(p).path, 0o755) }
        }
        try? FileManager.default.removeItem(at: base)
    }

    private func cli(_ args: [String]) throws -> (status: Int32, output: String) {
        try CLITestHarness.run(args, env: ["AKASHIC_HOME": home.path])
    }

    /// 一個裝著給定 `.gitignore` 位元組的 store 目錄。
    private func storeDir(_ name: String, gitignore: Data) throws -> URL {
        let dir = base.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try gitignore.write(to: dir.appendingPathComponent(".gitignore"))
        return dir
    }

    private func bytes(_ url: URL) throws -> Data { try Data(contentsOf: url) }

    private static let latin1 = Data([0x23, 0x20, 0x63, 0x61, 0x66, 0xE9, 0x0A]) + Data("*.srt\n*.mp3\n**/*_notes.md\n".utf8)
    /// Windows PowerShell 的 `>` 重導向寫出的形狀：UTF-16LE、帶 BOM。
    private static let utf16 = "*.srt\nnode_modules/\n".data(using: .utf16LittleEndian).map { Data([0xFF, 0xFE]) + $0 }!

    /// `file add` 拒絕的共同斷言：非零結束、訊息說出原因與要加的那段、`.gitignore` 位元組不變、registry 沒寫、佈局沒建。
    private func assertFileAddRefused(_ dir: URL, original: Data, file: StaticString = #filePath, line: UInt = #line) throws {
        let r = try cli(["file", "add", "k\(abs(dir.lastPathComponent.hashValue % 1000))", dir.path, "--config", config])
        XCTAssertNotEqual(r.status, 0, r.output, file: file, line: line)
        XCTAssertTrue(r.output.contains(".gitignore 沒有改寫") && r.output.contains("# BEGIN akashic sources"), r.output, file: file, line: line)
        XCTAssertEqual(try bytes(dir.appendingPathComponent(".gitignore")), original, "原有內容要逐位元組保留", file: file, line: line)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("store.yaml").path), "拒絕時什麼都不建", file: file, line: line)
        XCTAssertFalse(FileManager.default.fileExists(atPath: config), "拒絕時不寫 registry", file: file, line: line)
    }

    /// `doctor` 的共同斷言：結束碼 0、印 warning（首句是 `headline`）、`.gitignore` 位元組不變、佈局照建。
    private func assertDoctorWarns(_ dir: URL, original: Data, headline: String = ".gitignore 沒有生效的 sources 排除區塊",
                                   file: StaticString = #filePath, line: UInt = #line) throws {
        let r = try cli(["doctor", "--library", dir.path])
        XCTAssertEqual(r.status, 0, r.output, file: file, line: line)
        XCTAssertTrue(r.output.contains("⚠ \(headline)，doctor 沒有改寫它"), r.output, file: file, line: line)
        XCTAssertEqual(try bytes(dir.appendingPathComponent(".gitignore")), original, "原有內容要逐位元組保留", file: file, line: line)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("store.yaml").path), "doctor 照常建佈局", file: file, line: line)
    }

    func testLatin1GitignoreIsNeitherRewrittenByFileAddNorByDoctor() throws {
        let a = try storeDir("latin1-add", gitignore: Self.latin1)
        try assertFileAddRefused(a, original: Self.latin1)
        let d = try storeDir("latin1-doctor", gitignore: Self.latin1)
        try assertDoctorWarns(d, original: Self.latin1)
    }

    func testUTF16GitignoreIsNeitherRewrittenByFileAddNorByDoctor() throws {
        let a = try storeDir("utf16-add", gitignore: Self.utf16)
        try assertFileAddRefused(a, original: Self.utf16)
        let d = try storeDir("utf16-doctor", gitignore: Self.utf16)
        try assertDoctorWarns(d, original: Self.utf16)
    }

    func testUnreadableGitignoreIsNeitherRewrittenByFileAddNorByDoctor() throws {
        try XCTSkipIf(geteuid() == 0, "root 讀得到 mode 000 的檔")
        let original = Data("*.srt\n".utf8)
        let a = try storeDir("unreadable-add", gitignore: original)
        chmod(a.appendingPathComponent(".gitignore").path, 0o000)
        let ra = try cli(["file", "add", "unreadable", a.path, "--config", config])
        XCTAssertNotEqual(ra.status, 0, ra.output)
        XCTAssertTrue(ra.output.contains("讀不到"), ra.output)
        XCTAssertFalse(FileManager.default.fileExists(atPath: a.appendingPathComponent("store.yaml").path), "拒絕時什麼都不建")
        let d = try storeDir("unreadable-doctor", gitignore: original)
        chmod(d.appendingPathComponent(".gitignore").path, 0o000)
        let rd = try cli(["doctor", "--library", d.path])
        XCTAssertEqual(rd.status, 0, rd.output)
        XCTAssertTrue(rd.output.contains("讀不到"), rd.output)
        // 沒有讀內容：不斷言「沒有生效的」區塊（使用者 2026-10-15 裁決）
        for out in [ra.output, rd.output] {
            XCTAssertTrue(out.contains(".gitignore 沒有讀到") && !out.contains(".gitignore 沒有生效的"), out)
        }
        for dir in [a, d] {
            let gi = dir.appendingPathComponent(".gitignore")
            var st = stat()
            XCTAssertEqual(lstat(gi.path, &st), 0)
            XCTAssertEqual(st.st_mode & 0o777, 0, "模式不得被換掉（先前的原子替換建出 0644 的新檔）")
            chmod(gi.path, 0o644)
            XCTAssertEqual(try bytes(gi), original, "原有內容要逐位元組保留")
        }
    }

    func testSymlinkedGitignoreIsNotReplacedByFileAddNorByDoctor() throws {
        let dotfiles = base.appendingPathComponent("dotfiles")
        try FileManager.default.createDirectory(at: dotfiles, withIntermediateDirectories: true)
        let target = dotfiles.appendingPathComponent("gitignore")
        let original = Data("node_modules/\n*.srt\n".utf8)
        try original.write(to: target)
        for (name, run) in [("symlink-add", "add"), ("symlink-doctor", "doctor")] {
            let dir = base.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let link = dir.appendingPathComponent(".gitignore")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
            let r = run == "add"
                ? try cli(["file", "add", "symlinked", dir.path, "--config", config])
                : try cli(["doctor", "--library", dir.path])
            XCTAssertEqual(r.status == 0, run == "doctor", r.output)
            XCTAssertTrue(r.output.contains("是 symlink"), r.output)
            XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: link.path), target.path, "symlink 本身不得被換成一般檔")
            XCTAssertEqual(try bytes(target), original, "symlink 指向的檔不得被改")
        }
    }

    /// 已有區塊、尾端另有非 UTF-8 位元組（先前 doctor 把它變回只剩區塊）：標記以位元組比對，兩個命令都不動它、也不出聲。
    func testExistingBlockWithTrailingNonUTF8BytesIsLeftAlone() throws {
        let original = Data(LibraryStore.sourcesIgnoreBlock.utf8) + Data([0x23, 0x20, 0xE9, 0x0A]) + Data("build/\n".utf8)
        let a = try storeDir("block-add", gitignore: original)
        let ra = try cli(["file", "add", "blocked", a.path, "--config", config])
        XCTAssertEqual(ra.status, 0, ra.output)
        XCTAssertEqual(try bytes(a.appendingPathComponent(".gitignore")), original)
        let d = try storeDir("block-doctor", gitignore: original)
        let rd = try cli(["doctor", "--library", d.path])
        XCTAssertEqual(rd.status, 0, rd.output)
        XCTAssertFalse(rd.output.contains("⚠ .gitignore"), rd.output)
        XCTAssertEqual(try bytes(d.appendingPathComponent(".gitignore")), original)
    }

    /// 正例：UTF-8 檔、沒有區塊、檔尾沒有換行（CRLF 結尾的前一行）——原有位元組逐一保留、補一個 `\n` 後附加區塊。
    /// symlink 指向的檔已有區塊：先前什麼都不做、判成「已在」；b36 verify 起 `file add` 拒絕、`doctor` 報——git（2.32 起）不讀 symlink 的
    /// `.gitignore`，那個區塊不生效（`testThePresentJudgementAgreesWithGitCheckIgnore` 對真的 git 比過）。兩者都不動 symlink 與它指向的檔。
    func testUTF8GitignoreGetsTheBlockAppendedAfterItsOwnBytes() throws {
        let original = Data("a\r\nb".utf8)
        let dir = try storeDir("append", gitignore: original)
        let r = try cli(["file", "add", "append", dir.path, "--config", config])
        XCTAssertEqual(r.status, 0, r.output)
        XCTAssertEqual(try bytes(dir.appendingPathComponent(".gitignore")),
                       original + Data("\n".utf8) + Data(LibraryStore.sourcesIgnoreBlock.utf8))

        let dotfiles = base.appendingPathComponent("dotfiles-ok")
        try FileManager.default.createDirectory(at: dotfiles, withIntermediateDirectories: true)
        let target = dotfiles.appendingPathComponent("gitignore")
        let withBlock = Data("x/\n".utf8) + Data(LibraryStore.sourcesIgnoreBlock.utf8)
        try withBlock.write(to: target)
        let linked = base.appendingPathComponent("linked-ok")
        try FileManager.default.createDirectory(at: linked, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: linked.appendingPathComponent(".gitignore"), withDestinationURL: target)
        let r2 = try cli(["file", "add", "linked", linked.path, "--config", config])
        XCTAssertNotEqual(r2.status, 0, r2.output)
        XCTAssertTrue(r2.output.contains("git（2.32 起）不讀工作樹裡 symlink 的 .gitignore"), r2.output)
        XCTAssertFalse(r2.output.contains("在它指向的檔加上"), "加在指向的檔也不生效，不得這樣指路：\(r2.output)")
        let rd = try cli(["doctor", "--library", linked.path])
        XCTAssertEqual(rd.status, 0, rd.output)
        XCTAssertTrue(rd.output.contains("⚠ .gitignore 沒有生效的 sources 排除區塊，doctor 沒有改寫它") && rd.output.contains("是 symlink"), rd.output)
        XCTAssertEqual(try bytes(target), withBlock)
        XCTAssertNoThrow(try FileManager.default.destinationOfSymbolicLink(atPath: linked.appendingPathComponent(".gitignore").path))
    }

    // MARK: - b33 verify X5：沒有測試釘住的形狀（第 7／11 列）與新的分類（第 2／14／15／22 列）

    /// 唯讀（0444）而目錄可寫：在建立任何東西之前拒絕（`faccessat` 的預檢；拿掉它時 0444 會在寫入那一步才被 `open` 擋下、佈局已建好）。
    /// 舊版會整份替換它——changelog 記的行為改變。
    func testReadOnlyGitignoreIsRefusedBeforeAnythingIsBuilt() throws {
        try XCTSkipIf(geteuid() == 0, "root 寫得進 0444 的檔")
        let original = Data("*.srt\n".utf8)
        let a = try storeDir("readonly-add", gitignore: original)
        chmod(a.appendingPathComponent(".gitignore").path, 0o444)
        let r = try cli(["file", "add", "readonly", a.path, "--config", config])
        XCTAssertNotEqual(r.status, 0, r.output)
        XCTAssertTrue(r.output.contains("沒有寫入權限") && r.output.contains("這一次也沒有建立任何東西"), r.output)
        XCTAssertFalse(FileManager.default.fileExists(atPath: a.appendingPathComponent("store.yaml").path), "預檢在建立任何東西之前")
        XCTAssertEqual(try bytes(a.appendingPathComponent(".gitignore")), original)
        let d = try storeDir("readonly-doctor", gitignore: original)
        chmod(d.appendingPathComponent(".gitignore").path, 0o444)
        let rd = try cli(["doctor", "--library", d.path])
        XCTAssertEqual(rd.status, 0, rd.output)
        XCTAssertTrue(rd.output.contains("⚠ .gitignore 沒有生效的 sources 排除區塊，doctor 沒有改寫它") && rd.output.contains("沒有寫入權限"), rd.output)
        XCTAssertEqual(try bytes(d.appendingPathComponent(".gitignore")), original)
    }

    /// 目錄與 FIFO：不是一般檔，什麼都不建。
    func testADirectoryOrAFifoIsNotAGitignore() throws {
        let dirCase = base.appendingPathComponent("dir-case")
        try FileManager.default.createDirectory(at: dirCase.appendingPathComponent(".gitignore"), withIntermediateDirectories: true)
        let fifoCase = base.appendingPathComponent("fifo-case")
        try FileManager.default.createDirectory(at: fifoCase, withIntermediateDirectories: true)
        XCTAssertEqual(mkfifo(fifoCase.appendingPathComponent(".gitignore").path, 0o644), 0)
        for (i, dir) in [dirCase, fifoCase].enumerated() {
            let r = try cli(["file", "add", "odd\(i)", dir.path, "--config", config])
            XCTAssertNotEqual(r.status, 0, r.output)
            XCTAssertTrue(r.output.contains("不是一般檔"), r.output)
            XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("store.yaml").path))
        }
    }

    /// 懸空的 symlink 與迴圈：說「打不開」，不說「指向的內容沒有區塊」（第 22 列：那時沒有內容可言）；symlink 本身不動。
    func testBrokenSymlinksSayTheTargetCannotBeOpened() throws {
        let dangling = base.appendingPathComponent("dangling")
        try FileManager.default.createDirectory(at: dangling, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: dangling.appendingPathComponent(".gitignore").path,
                                                   withDestinationPath: base.appendingPathComponent("nowhere").path)
        let loop = base.appendingPathComponent("loop")
        try FileManager.default.createDirectory(at: loop, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: loop.appendingPathComponent(".gitignore").path, withDestinationPath: ".gitignore")
        for (i, dir) in [dangling, loop].enumerated() {
            let r = try cli(["file", "add", "broken\(i)", dir.path, "--config", config])
            XCTAssertNotEqual(r.status, 0, r.output)
            XCTAssertTrue(r.output.contains("指向的檔打不開"), r.output)
            XCTAssertFalse(r.output.contains("指向的內容沒有"), r.output)
            XCTAssertNotNil(try? FileManager.default.destinationOfSymbolicLink(atPath: dir.appendingPathComponent(".gitignore").path), "symlink 不動")
            let rd = try cli(["doctor", "--library", dir.path])
            XCTAssertEqual(rd.status, 0, rd.output)
            XCTAssertTrue(rd.output.contains("指向的檔打不開"), rd.output)
        }
    }

    /// 硬連結：附加會改到別處共用的同一個 inode（第 14 列：舊版的原子替換會拆掉連結、另一條路徑不動；c86ae785 起照樣附加）。
    func testAHardLinkedGitignoreIsRefusedLikeASymlink() throws {
        let shared = base.appendingPathComponent("shared-gitignore")
        let original = Data("*.srt\n".utf8)
        try original.write(to: shared)
        let dir = base.appendingPathComponent("hardlinked")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        XCTAssertEqual(link(shared.path, dir.appendingPathComponent(".gitignore").path), 0)
        let r = try cli(["file", "add", "hardlinked", dir.path, "--config", config])
        XCTAssertNotEqual(r.status, 0, r.output)
        XCTAssertTrue(r.output.contains("硬連結"), r.output)
        let rd = try cli(["doctor", "--library", dir.path])
        XCTAssertEqual(rd.status, 0, rd.output)
        XCTAssertTrue(rd.output.contains("硬連結"), rd.output)
        XCTAssertEqual(try bytes(shared), original, "別處共用的那個檔不得被改")
    }

    /// 標記在、排除規則不在（寫到一半中斷）：不算已在（第 2 列：先前永遠被當成已在而不補）；不改寫既有的區塊、拒絕／報。
    /// 手工寫的區塊用 `/sources/`、CRLF、行尾空格也算數；**行首帶空白或 tab、行尾帶 tab、CR 不在行尾**的不算——git 不認那幾種
    /// （b36 verify：先前前後的空白、tab 都剝掉，`  sources  ` 被判成已在，而 git 不排除）。
    func testAMarkerWithoutTheRuleIsNotTreatedAsPresent() throws {
        let half = Data("*.srt\n# BEGIN akashic sources — 存檔的來源內容\n".utf8)
        let a = try storeDir("half-add", gitignore: half)
        let r = try cli(["file", "add", "half", a.path, "--config", config])
        XCTAssertNotEqual(r.status, 0, r.output)
        XCTAssertTrue(r.output.contains("標記之後沒有一行 git 會當成排除"), r.output)
        XCTAssertEqual(try bytes(a.appendingPathComponent(".gitignore")), half)
        let d = try storeDir("half-doctor", gitignore: half)
        let rd = try cli(["doctor", "--library", d.path])
        XCTAssertEqual(rd.status, 0, rd.output)
        XCTAssertTrue(rd.output.contains("標記之後沒有一行 git 會當成排除"), rd.output)
        XCTAssertEqual(try bytes(d.appendingPathComponent(".gitignore")), half)

        for (i, rule) in ["/sources/\r\n", "sources  \n", "sources/ \r\n", "sources/**\n"].enumerated() {
            let hand = Data("# BEGIN akashic sources\n# 手寫的\n\(rule)# END akashic sources\n".utf8)
            let dir = try storeDir("hand-\(i)", gitignore: hand)
            let rr = try cli(["file", "add", "hand\(i)", dir.path, "--config", config])
            XCTAssertEqual(rr.status, 0, "\(rule)：\(rr.output)")
            XCTAssertEqual(try bytes(dir.appendingPathComponent(".gitignore")), hand, "手工區塊不改寫")
        }
        for (i, rule) in ["  sources  \n", "\tsources/\n", "sources/\t\n", "sources/\r \n"].enumerated() {
            let hand = Data("# BEGIN akashic sources\n\(rule)# END akashic sources\n".utf8)
            let dir = try storeDir("hand-off-\(i)", gitignore: hand)
            let rr = try cli(["file", "add", "handoff\(i)", dir.path, "--config", config])
            XCTAssertNotEqual(rr.status, 0, "git 不認 \(rule.debugDescription)，不得判成已在：\(rr.output)")
            XCTAssertTrue(rr.output.contains("行首帶空白或 tab、行尾帶 tab 的 sources/ git 不認"), rr.output)
            XCTAssertEqual(try bytes(dir.appendingPathComponent(".gitignore")), hand, "既有的區塊不改寫")
            let d2 = try storeDir("hand-off-doctor-\(i)", gitignore: hand)
            let rd2 = try cli(["doctor", "--library", d2.path])
            XCTAssertEqual(rd2.status, 0, rd2.output)
            XCTAssertTrue(rd2.output.contains("⚠ .gitignore 沒有生效的 sources 排除區塊，doctor 沒有改寫它"), "doctor 要出聲：\(rd2.output)")
        }
    }

    /// 大到 git 不讀（≥ 100 MiB；稀疏檔，不真的佔空間）：不讀、不寫（第 15 列：先前整檔讀進來、RSS 約 3.3 倍）。
    func testAGitignoreTooLargeForGitIsNeitherReadNorAppended() throws {
        let dir = base.appendingPathComponent("huge")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let gi = dir.appendingPathComponent(".gitignore")
        FileManager.default.createFile(atPath: gi.path, contents: Data("*.srt\n".utf8))
        XCTAssertEqual(truncate(gi.path, off_t(LibraryStore.gitignoreSizeLimit)), 0)
        let r = try cli(["file", "add", "huge", dir.path, "--config", config])
        XCTAssertNotEqual(r.status, 0, r.output)
        XCTAssertTrue(r.output.contains("git 不讀"), r.output)
        var st = stat()
        XCTAssertEqual(stat(gi.path, &st), 0)
        XCTAssertEqual(st.st_size, off_t(LibraryStore.gitignoreSizeLimit), "沒有附加")
    }

    // MARK: - 寫入失敗與回滾（注入；第 1／9 列）

    private func layoutStore(_ name: String, gitignore: Data?) throws -> (LibraryStore, URL) {
        let dir = base.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let gitignore { try gitignore.write(to: dir.appendingPathComponent(".gitignore")) }
        return (LibraryStore(root: dir), dir.appendingPathComponent(".gitignore"))
    }

    /// 寫到一半失敗：截回原長，原因是 `writeFailed`、`.gitignore` 逐位元組不變。
    func testAPartialWriteIsRolledBackToTheOriginalLength() throws {
        let original = Data("*.srt\n".utf8)
        let (store, gi) = try layoutStore("partial", gitignore: original)
        let problem = try SourcesIgnoreIO.$write.withValue({ fd, bytes in
            let n = bytes.prefix(10).withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
            return (n, EIO)
        }) { try store.ensureLayout(sourcesIgnore: .report) }
        XCTAssertEqual(problem, .writeFailed(errno: EIO))
        XCTAssertTrue(problem?.leavesGitignoreUntouched == true)
        XCTAssertEqual(try bytes(gi), original)
    }

    /// 截斷也失敗：不再說「已截回原長」——`rollbackFailed`、`leavesGitignoreUntouched == false`，訊息說尾端可能留著半段。
    func testAFailedTruncateIsReportedNotHidden() throws {
        let original = Data("*.srt\n".utf8)
        let (store, gi) = try layoutStore("truncfail", gitignore: original)
        let problem = try SourcesIgnoreIO.$write.withValue({ fd, bytes in
            let n = bytes.prefix(10).withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
            return (n, ENOSPC)
        }) {
            try SourcesIgnoreIO.$truncate.withValue({ _, _ in EIO }) { try store.ensureLayout(sourcesIgnore: .report) }
        }
        XCTAssertEqual(problem, .rollbackFailed(writeErrno: ENOSPC, truncateErrno: EIO))
        XCTAssertFalse(problem!.leavesGitignoreUntouched)
        XCTAssertTrue(problem!.reason.contains("可能留著半段區塊"), problem!.reason)
        XCTAssertEqual(try bytes(gi).count, original.count + 10, "截斷失敗：留著寫進去的 10 個位元組")
        let err = StoreIOError.sourcesIgnoreNotWritten(problem!, layoutWritten: true)
        XCTAssertFalse(err.localizedDescription.contains(".gitignore 沒有改寫"), err.localizedDescription)
    }

    /// 寫入期間別的寫入者附加了位元組：不截（截了會刪掉別人的），具名回報。
    func testAnotherWritersBytesAreNotTruncatedAway() throws {
        let original = Data("*.srt\n".utf8)
        let (store, gi) = try layoutStore("otherwriter", gitignore: original)
        let other = Data("other/\n".utf8)
        let path = gi.path
        let problem = try SourcesIgnoreIO.$write.withValue({ fd, bytes in
            let n = bytes.prefix(10).withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
            if let h = FileHandle(forWritingAtPath: path) { h.seekToEndOfFile(); h.write(other); h.closeFile() }
            return (n, EIO)
        }) { try store.ensureLayout(sourcesIgnore: .report) }
        XCTAssertEqual(problem, .rollbackFailed(writeErrno: EIO, truncateErrno: nil))
        XCTAssertTrue(try bytes(gi).suffix(other.count) == other, "別人的位元組要還在")
    }

    /// 新建的 `.gitignore` 一個位元組都沒寫進去就失敗：空檔**留著**、原因是 `writeFailedAfterCreating`（不是 `openFailed`）。b42 verify MEDIUM 2 之前
    /// 這裡以路徑刪掉它——寫入期間路徑被換成使用者的檔時刪的是使用者的檔（`GitignoreRemedyCLITests`）。
    func testACreatedFileThatGotNothingIsLeftEmpty() throws {
        let (store, gi) = try layoutStore("created", gitignore: nil)
        let problem = try SourcesIgnoreIO.$write.withValue({ _, _ in (0, ENOSPC) }) { try store.ensureLayout(sourcesIgnore: .report) }
        XCTAssertEqual(problem, .writeFailedAfterCreating(errno: ENOSPC))
        XCTAssertEqual(try bytes(gi), Data(), "空檔留著")
    }

    /// 判讀與 UTF-8 驗證：`isValidUTF8` 與先前的「解碼再編碼要逐位元組相同」對邊界序列給同一個答案。
    func testUTF8ValidationMatchesTheRoundTrip() {
        let cases: [[UInt8]] = [[0x61], [0xC3, 0xA9], [0xE2, 0x82, 0xAC], [0xF0, 0x9F, 0x98, 0x80], [0xC0, 0x80], [0xE0, 0x80, 0x80],
                                [0xED, 0xA0, 0x80], [0xF4, 0x90, 0x80, 0x80], [0xF8, 0x88, 0x80, 0x80, 0x80], [0x80], [0xC3], [0xEF, 0xBB, 0xBF, 0x61]]
        for c in cases {
            XCTAssertEqual(LibraryStore.isValidUTF8(c), Array(String(decoding: c, as: UTF8.self).utf8) == c, "\(c)")
        }
        XCTAssertEqual(LibraryStore.judgeSourcesIgnore(Array("a\nb".utf8)), .needsBlock(needsNewline: true))
        XCTAssertEqual(LibraryStore.judgeSourcesIgnore([]), .needsBlock(needsNewline: false))
        XCTAssertEqual(LibraryStore.judgeSourcesIgnore(Array(LibraryStore.sourcesIgnoreBlock.utf8)), .blockPresent)
        XCTAssertEqual(LibraryStore.judgeSourcesIgnore(Array("# BEGIN akashic sources\n!sources/\n".utf8)), .markerWithoutRule, "否定規則不算")
        XCTAssertEqual(LibraryStore.judgeSourcesIgnore(Array("sources/\n# BEGIN akashic sources\n".utf8)), .markerWithoutRule, "規則要在標記之後")
    }

    // MARK: - b36 verify：判成「已在」要與 git 的判讀一致（#700 MEDIUM 0、LOW 15／22）

    /// 規則行的切法與 git 相同：行尾一個 CR 先去、再去行尾空格；行首的空白與 tab、行尾的 tab、不在行尾的 CR 都是規則的一部分。
    func testRuleLinesAreCutTheWayGitCutsThem() {
        func judge(_ rule: String) -> LibraryStore.SourcesIgnoreContent {
            LibraryStore.judgeSourcesIgnore(Array("# BEGIN akashic sources\n\(rule)\n# END akashic sources\n".utf8))
        }
        for rule in ["sources/", "sources/ ", "sources/  ", "sources/\r", "sources/ \r", "/sources/**  "] {
            XCTAssertEqual(judge(rule), .blockPresent, rule.debugDescription)
        }
        for rule in ["  sources/", "\tsources/", " /sources/", "sources/\t", "sources/\r ", "sources/\r\r", "sources/\\ "] {
            XCTAssertEqual(judge(rule), .markerWithoutRule, "git 不認 \(rule.debugDescription)")
        }
        // 檔尾沒有換行時，最後一行同樣去掉行尾的 CR 與空格（git 讀檔時在尾端補一個換行）
        XCTAssertEqual(LibraryStore.judgeSourcesIgnore(Array("# BEGIN akashic sources\nsources/ \r".utf8)), .blockPresent)
        // git 把一行當 C 字串讀：第一個 NUL 之後不算（b40 verify）。NUL 之前是規則就是規則；NUL 在行首就是空行
        for rule in ["sources/\u{0}x", "sources/ \u{0}junk", "/sources\u{0}\r"] {
            XCTAssertEqual(judge(rule), .blockPresent, rule.debugDescription)
        }
        for rule in ["\u{0}sources/", " \u{0}sources/"] {
            XCTAssertEqual(judge(rule), .markerWithoutRule, rule.debugDescription)
        }
    }

    /// 判成「區塊已在」（`.present`）要與真的 git 一致：每一種形狀都在暫存的 git repo 裡以 `git check-ignore` 對照 **akashic 寫進 `sources/`
    /// 的路徑**——`sources/index.jsonl`、四個存檔子目錄（`00`、`ab`、`c3`、`f9`）與每個子目錄裡的一個存檔與一個 `.…incoming-…` 暫存檔，全部被排除才算
    /// git 排除（b40 verify：先前只對照 `sources/x`，而 `sources/x` 不是 akashic 寫的路徑——`sources/*` 加 `!sources/.gitkeep` 被拒，git 卻排除
    /// akashic 寫的每一個路徑）。
    /// **`shapes` 的每一種是若且唯若**（判成已在 ⇔ git 排除那些路徑）；**`conservative` 的每一種是單向的**——判成不在，而 git 可能排除
    /// （規則寫在標記之前、`[…]` 字元類、大小寫取決於 `core.ignorecase`、不在開頭也不在 `/` 之後的 `**`、否定之後以別種寫法重新排除、
    /// 只排除內容的規則而 `sources/` 裡有一份只有註解的 `.gitignore`）：方向是多報、不是漏報，`store-source` 寫入前另以 `git check-ignore` 驗。
    /// 所以整體的命題是「判成已在 ⇒ git 排除 akashic 寫的那些路徑」對列出的每一種成立，「⇐」只對 `shapes` 成立。命題只說 store 根目錄的
    /// `.gitignore` 與 `sources/.gitignore`，不說 akashic 沒寫的路徑（`sources/.gitkeep` 之類）與已經被追蹤的檔（`.gitignore` 管不到它們）。
    /// 包括 symlink 指向有區塊的檔（git 2.32 起不讀 symlink 的 `.gitignore`）與硬連結（git 照讀）。
    /// git 的環境剝掉 `GIT_*`、不讀使用者與系統設定（全域的 excludes 會讓 `sources/` 被別的規則排除）。
    func testThePresentJudgementAgreesWithGitCheckIgnore() throws {
        let git = URL(fileURLWithPath: "/usr/bin/git")
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: git.path), "沒有 git")
        let gitHome = base.appendingPathComponent("git-home")
        try FileManager.default.createDirectory(at: gitHome, withIntermediateDirectories: true)
        // 共用名稱 scrubbedGitEnvironment 讓 GitSpawnHygieneTests 認得這一處已剝除 GIT_*（#234／#239）
        let scrubbedGitEnvironment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("GIT_") && $0.key != "XDG_CONFIG_HOME" }
        var env = scrubbedGitEnvironment
        env["HOME"] = gitHome.path
        env["GIT_CONFIG_NOSYSTEM"] = "1"
        env["GIT_CONFIG_GLOBAL"] = "/dev/null"
        func run(_ args: [String], in dir: URL) -> (status: Int32, out: String) {
            let p = Process()
            p.executableURL = git
            p.arguments = ["-C", dir.path] + args
            p.environment = env
            let out = Pipe()
            p.standardOutput = out; p.standardError = Pipe()
            do { try p.run() } catch { return (-1, "") }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            return (p.terminationStatus, String(decoding: data, as: UTF8.self))
        }
        let blob = String(repeating: "c", count: 62)
        let temporary = "." + String(repeating: "d", count: 62) + ".incoming-0123ABCD-0000-0000-0000-000000000000"
        let shards = ["00", "ab", "c3", "f9"]
        let akashicPaths = ["sources/index.jsonl"] + shards.flatMap { ["sources/\($0)", "sources/\($0)/\(blob)", "sources/\($0)/\(temporary)"] }
        /// 一個 git repo，裡面有 akashic 寫的每一種路徑；回「git 排除了全部」。
        func gitExcludesEverything(_ name: String, _ setUp: (URL) throws -> Void) throws -> Bool {
            let dir = base.appendingPathComponent(name)
            for s in shards {
                try FileManager.default.createDirectory(at: dir.appendingPathComponent("sources/\(s)"), withIntermediateDirectories: true)
            }
            for p in akashicPaths where p.split(separator: "/").count == 3 || p.hasSuffix(".jsonl") {
                FileManager.default.createFile(atPath: dir.appendingPathComponent(p).path, contents: Data("x".utf8))
            }
            XCTAssertEqual(run(["init", "-q"], in: dir).status, 0)
            try setUp(dir)
            let r = run(["check-ignore", "--"] + akashicPaths, in: dir)
            XCTAssertTrue(r.status == 0 || r.status == 1, "\(name)：git check-ignore 結束碼 \(r.status)")
            let ignored = Set(r.out.split(separator: "\n").map(String.init))
            return ignored == Set(akashicPaths)
        }
        let shared = base.appendingPathComponent("shared-with-block")
        try Data(LibraryStore.sourcesIgnoreBlock.utf8).write(to: shared)
        let rules = ["sources/", "/sources/", "sources", "sources/**", "sources/  ", "sources/\r", "sources/ \r",
                     "  sources/", "\tsources/", "sources/\t", "sources/\r ", "sources/\r\r", "!sources/",
                     "sources/\u{0}x", "\u{0}sources/", "sources/*"]
        var shapes: [(name: String, setUp: (URL) throws -> Void)] = rules.enumerated().map { i, rule in
            ("rule-\(i) \(rule.debugDescription)", { dir in
                try Data("# BEGIN akashic sources\n\(rule)\n# END akashic sources\n".utf8).write(to: dir.appendingPathComponent(".gitignore"))
            })
        }
        shapes.append(("symlink-to-block", { dir in
            try FileManager.default.createSymbolicLink(at: dir.appendingPathComponent(".gitignore"), withDestinationURL: shared)
        }))
        shapes.append(("hardlink-to-block", { dir in
            let own = dir.deletingLastPathComponent().appendingPathComponent("\(dir.lastPathComponent)-own")
            try Data(LibraryStore.sourcesIgnoreBlock.utf8).write(to: own)
            XCTAssertEqual(link(own.path, dir.appendingPathComponent(".gitignore").path), 0)
        }))
        // b38 verify：區塊之後（或區塊裡、規則之後）的否定規則——git 以最後一條符合的規則為準；b40 verify：`sources/.gitignore`
        func whole(_ text: String, nested: String? = nil) -> (URL) throws -> Void {
            { dir in
                try Data(text.utf8).write(to: dir.appendingPathComponent(".gitignore"))
                if let nested { try Data(nested.utf8).write(to: dir.appendingPathComponent("sources/.gitignore")) }
            }
        }
        for shape in Self.negationShapes { shapes.append(("negation \(shape.name)", whole(shape.text))) }
        for shape in Self.nestedShapes { shapes.append(("nested \(shape.name)", whole(shape.text, nested: shape.nested))) }
        var checked = 0
        for (i, shape) in Self.conservativeNegationShapes.enumerated() {
            let excluded = try gitExcludesEverything("git-c\(i)", whole(shape.text, nested: shape.nested))
            let judged = LibraryStore(root: base.appendingPathComponent("git-c\(i)")).inspectSourcesIgnore()
            XCTAssertNotEqual(judged, .present, "\(shape.name)：保守的一邊判成不在（git 排除＝\(excluded)）")
            checked += 1
        }
        for (i, shape) in shapes.enumerated() {
            let excluded = try gitExcludesEverything("git-\(i)", shape.setUp)
            let judgedPresent = LibraryStore(root: base.appendingPathComponent("git-\(i)")).inspectSourcesIgnore() == .present
            XCTAssertEqual(judgedPresent, excluded, "\(shape.name)：判成「已在」＝\(judgedPresent)，git 排除 akashic 寫的路徑＝\(excluded)")
            checked += 1
        }
        XCTAssertEqual(checked, rules.count + 2 + Self.negationShapes.count + Self.nestedShapes.count + Self.conservativeNegationShapes.count)
    }

    private static let block = "# BEGIN akashic sources\nsources/\n# END akashic sources\n"
    private static let contentBlock = "# BEGIN akashic sources\nsources/*\n# END akashic sources\n"
    private static let deepBlock = "# BEGIN akashic sources\nsources/**\n# END akashic sources\n"

    /// 否定規則的形狀與 git 的答案（2026-10-15、2026-10-19 以 git 2.55 實測；`present` 是 git 排除 akashic 寫的每一個路徑）。若且唯若。
    static let negationShapes: [(name: String, text: String, present: Bool)] = [
        ("!sources/", block + "!sources/\n", false),
        ("!sou*/", block + "!sou*/\n", false),
        ("!*", block + "!*\n", false),
        ("!*/", block + "!*/\n", false),
        ("!/sources", block + "!/sources\n", false),
        ("!sources", block + "!sources\n", false),
        ("!/*", block + "!/*\n", false),
        ("!**", block + "!**\n", false),
        ("!**/", block + "!**/\n", false),
        ("!**/sources", block + "!**/sources\n", false),
        ("!s?urces", block + "!s?urces\n", false),
        ("!sources/ (trailing space)", block + "!sources/ \n", false),
        ("!sources/ CRLF", block + "!sources/\r\n", false),
        ("negation inside the block", "# BEGIN akashic sources\nsources/\n!sources/\n# END akashic sources\n", false),
        ("bare sources then !sources/", "# BEGIN akashic sources\nsources\n# END akashic sources\n!sources/\n", false),
        ("/sources then !sources", "# BEGIN akashic sources\n/sources\n# END akashic sources\n!sources\n", false),
        // b40 verify：git 把一行當 C 字串讀，NUL 之後不算——NUL 之前就是 !sources/
        ("!sources/ NUL junk", block + "!sources/\u{0}junk\n", false),
        ("!sources NUL", block + "!sources\u{0}\n", false),
        ("!sources/ space NUL", block + "!sources/ \u{0}\n", false),
        // b40 verify：三個以上的 * 與兩個相同（`***/` 可以是零層）
        ("!***/sources", block + "!***/sources\n", false),
        ("!/***/sources/", block + "!/***/sources/\n", false),
        ("!****/*", block + "!****/*\n", false),
        ("!***/**", block + "!***/**\n", false),
        ("!**sources", block + "!**sources\n", false),
        // b40 verify：只排除內容的規則之後，只算碰得到 index.jsonl 或存檔子目錄的否定規則
        ("sources/* then !*.jsonl", contentBlock + "!*.jsonl\n", false),
        ("sources/* then !index.jsonl NUL", contentBlock + "!index.jsonl\u{0}x\n", false),
        ("sources/* then !Index.JSONL", contentBlock + "!Index.JSONL\n", false),
        ("sources/* then !sources/index.jsonl", contentBlock + "!sources/index.jsonl\n", false),
        ("sources/* then !**/index.jsonl", contentBlock + "!**/index.jsonl\n", false),
        ("sources/* then !ab", contentBlock + "!ab\n", false),
        ("sources/* then !c*", contentBlock + "!c*\n", false),
        ("sources/* then !sources/?b", contentBlock + "!sources/?b\n", false),
        ("sources/* then !*/", contentBlock + "!*/\n", false),
        ("sources/* then !*", contentBlock + "!*\n", false),
        ("sources/* then !*/**", contentBlock + "!*/**\n", false),
        ("sources/** then !ab/", deepBlock + "!ab/\n", false),
        ("sources/** then !sources/*/", deepBlock + "!sources/*/\n", false),
        ("sources/** then !c*", deepBlock + "!c*\n", false),
        ("sources/* then !sources/.gitkeep", contentBlock + "!sources/.gitkeep\n", true),
        ("sources/* then !.gitkeep", contentBlock + "!.gitkeep\n", true),
        ("sources/* then !sources/x", contentBlock + "!sources/x\n", true),
        ("sources/* then !sources/", contentBlock + "!sources/\n", true),
        ("sources/* then !sources", contentBlock + "!sources\n", true),
        ("sources/* then !/*", contentBlock + "!/*\n", true),
        ("sources/* then !sources/index.jsonl/ (directory only)", contentBlock + "!sources/index.jsonl/\n", true),
        ("sources/* then !sources/ NUL junk", contentBlock + "!sources/\u{0}junk\n", true),
        ("sources/* then !*.md", contentBlock + "!*.md\n", true),
        ("sources/ then !sources/ then sources/* again", "# BEGIN akashic sources\nsources/\n!sources/\nsources/*\n# END akashic sources\n", true),
        ("!sources/ then sources/ again", block + "!sources/\nsources/\n", true),
        ("!sources/x", block + "!sources/x\n", true),
        ("!sources/*", block + "!sources/*\n", true),
        ("!sources/**", block + "!sources/**\n", true),
        ("!/sources/**/", block + "!/sources/**/\n", true),
        ("!*/**", block + "!*/**\n", true),
        ("!.gitkeep", block + "!.gitkeep\n", true),
        ("!foo/", block + "!foo/\n", true),
        ("!a**/sources", block + "!a**/sources\n", true),
        ("indented !sources/", block + "  !sources/\n", true),
        ("escaped \\!sources/", block + "\\!sources/\n", true),
        ("lone !", block + "!\n", true),
        ("!sources with an escaped trailing space", block + "!sources\\ \n", true),
    ]

    /// `sources/.gitignore` 的形狀（b40 verify）：只排除內容的規則下 git 讀它（它比根目錄的優先），排除目錄本身時 git 不讀。若且唯若。
    static let nestedShapes: [(name: String, text: String, nested: String, present: Bool)] = [
        ("sources/* with sources/.gitignore !*", contentBlock, "!*\n", false),
        ("sources/** with sources/.gitignore !index.jsonl", deepBlock, "!index.jsonl\n", false),
        ("sources/ with sources/.gitignore !*", block, "!*\n", true),
    ]

    /// 判成不在、git 可能排除的形狀（多報的一邊）。`nested` 是 `sources/.gitignore` 的內容（`nil`＝沒有那個檔）。
    static let conservativeNegationShapes: [(name: String, text: String, nested: String?)] = [
        ("rule before the marker", "sources/\n# BEGIN akashic sources\n# END akashic sources\n", nil),
        ("![a]ources (bracket not modelled)", block + "![a]ources\n", nil),
        ("sources/* then ![s]ources (bracket not modelled)", contentBlock + "![s]ources\n", nil),
        ("!SOURCES/ (core.ignorecase)", block + "!SOURCES/\n", nil),
        ("!s**/ources (** not after a slash)", block + "!s**/ources\n", nil),
        ("re-excluded by another pattern", "# BEGIN akashic sources\n/sources\n!**/*/\n*\n# END akashic sources\n", nil),
        ("sources/* with a comment-only sources/.gitignore", contentBlock, "# nothing here\n"),
    ]

    /// 判讀本身（不經 git）：上面每一種形狀的答案，加上保守的那幾種（#700 b38 verify：先前只找規則行、不看它後面的否定）。
    func testANegationAfterTheRuleIsJudgedTheWayGitReadsIt() {
        for shape in Self.negationShapes {
            let judged = LibraryStore.judgeSourcesIgnore(Array(shape.text.utf8))
            XCTAssertEqual(judged, shape.present ? .blockPresent : .ruleNegatedLater, shape.name)
        }
        for shape in Self.nestedShapes {
            let judged = LibraryStore.judgeSourcesIgnore(Array(shape.text.utf8), sourcesHasOwnGitignore: true)
            XCTAssertEqual(judged, shape.present ? .blockPresent : .contentRuleWithNestedGitignore, shape.name)
            XCTAssertEqual(LibraryStore.judgeSourcesIgnore(Array(shape.text.utf8)), .blockPresent, "\(shape.name)：沒有 sources/.gitignore 時")
        }
        for shape in Self.conservativeNegationShapes {
            XCTAssertNotEqual(LibraryStore.judgeSourcesIgnore(Array(shape.text.utf8), sourcesHasOwnGitignore: shape.nested != nil),
                              .blockPresent, shape.name)
        }
        XCTAssertEqual(LibraryStore.judgeSourcesIgnore(Array(LibraryStore.sourcesIgnoreBlock.utf8)), .blockPresent)
        func glob(_ p: String, _ t: LibraryStore.GlobText) -> Bool? { LibraryStore.globCanMatch(Array(p.utf8), t) }
        XCTAssertEqual(glob("s*s", .sourcesDirectory), true)
        XCTAssertEqual(glob("so\\urces", .sourcesDirectory), true)
        XCTAssertEqual(glob("source", .sourcesDirectory), false)
        XCTAssertEqual(glob("*x", .sourcesDirectory), false)
        XCTAssertEqual(glob("so\\", .sourcesDirectory), false, "結尾的反斜線不符合任何東西")
        XCTAssertNil(glob("[s]ources", .sourcesDirectory))
        XCTAssertEqual(glob("*/index.jsonl", .indexPath), true)
        XCTAssertEqual(glob("*.jsonl", .indexPath), false, "* 不跨 /")
        XCTAssertEqual(glob("**/index.jsonl", .indexPath), true)
        XCTAssertEqual(glob("sources/**/index.jsonl", .indexPath), true, "**/ 可以是零層")
        XCTAssertEqual(glob("sources/?", .shardPath), false)
        XCTAssertEqual(glob("sources/F?", .shardPath), true, "不分大小寫")
        XCTAssertEqual(glob("g*", .shardName), false, "子目錄名只有十六進位字元")
    }

    /// 真 binary：區塊之後接 `!sources/` 時 `doctor` 出聲、說出是否定規則、不叫人再貼一份，`file add` 拒絕；兩者都不改 `.gitignore`。
    /// 首句不說「沒有生效的區塊」——處置說區塊已在（b40 verify INFO：同一則訊息兩句相反）。
    func testDoctorAndFileAddReportARuleThatALaterNegationUndoes() throws {
        let original = Data((Self.block + "!sources/\n").utf8)
        let d = try storeDir("negated-doctor", gitignore: original)
        try assertDoctorWarns(d, original: original, headline: SourcesIgnoreProblem.ruleNegatedLater.headline)
        let r = try cli(["doctor", "--library", d.path])
        XCTAssertTrue(r.output.contains("否定規則") && r.output.contains("不要再貼一份"), r.output)
        XCTAssertFalse(r.output.contains("沒有生效的 sources 排除區塊"), r.output)
        let a = try storeDir("negated-add", gitignore: original)
        try assertFileAddRefused(a, original: original)
    }

    /// 真 binary（b40 verify LOW 2／7／11）：只排除內容的 `sources/*` 加 `!sources/.gitkeep`（保留空目錄的慣用寫法）——git 排除 akashic 寫的
    /// 每一個路徑，只放回 `.gitkeep`。先前內容形之後任何一行否定規則都算撤銷：`file add` 拒絕、`doctor` 每次都報，處置叫人刪掉 `.gitkeep` 例外。
    func testAGitkeepExceptionAfterAContentRuleIsNotRefused() throws {
        let original = Data((Self.contentBlock + "!sources/.gitkeep\n").utf8)
        let a = try storeDir("gitkeep-add", gitignore: original)
        let r = try cli(["file", "add", "gitkeep", a.path, "--config", config])
        XCTAssertEqual(r.status, 0, r.output)
        XCTAssertEqual(try bytes(a.appendingPathComponent(".gitignore")), original, "已在：不附加")
        let d = try storeDir("gitkeep-doctor", gitignore: original)
        let rd = try cli(["doctor", "--library", d.path])
        XCTAssertEqual(rd.status, 0, rd.output)
        XCTAssertFalse(rd.output.contains("⚠ .gitignore"), rd.output)
        XCTAssertEqual(try bytes(d.appendingPathComponent(".gitignore")), original)
    }

    /// 真 binary（b40 verify LOW 10）：只排除內容的規則而 `sources/.gitignore` 在——git 讀那一份（比根目錄的優先），`!*` 就把 akashic 寫的檔
    /// 放回來。先前判成已在：`doctor` 不出聲、`file add` 照常成功。現在 `doctor` 報、`file add` 拒絕，兩者都不改兩份 `.gitignore`。
    func testANestedGitignoreUnderAContentRuleIsNotTrusted() throws {
        let original = Data(Self.contentBlock.utf8)
        let nested = Data("!*\n".utf8)
        let d = try storeDir("nested-doctor", gitignore: original)
        try FileManager.default.createDirectory(at: d.appendingPathComponent("sources"), withIntermediateDirectories: true)
        try nested.write(to: d.appendingPathComponent("sources/.gitignore"))
        try assertDoctorWarns(d, original: original, headline: SourcesIgnoreProblem.contentRuleWithNestedGitignore.headline)
        XCTAssertEqual(try bytes(d.appendingPathComponent("sources/.gitignore")), nested)
        let a = try storeDir("nested-add", gitignore: original)
        try FileManager.default.createDirectory(at: a.appendingPathComponent("sources"), withIntermediateDirectories: true)
        try nested.write(to: a.appendingPathComponent("sources/.gitignore"))
        let r = try cli(["file", "add", "nested", a.path, "--config", config])
        XCTAssertNotEqual(r.status, 0, r.output)
        XCTAssertTrue(r.output.contains("sources/.gitignore 在") && r.output.contains("不要再貼一份"), r.output)
        XCTAssertEqual(try bytes(a.appendingPathComponent(".gitignore")), original)
        XCTAssertFalse(FileManager.default.fileExists(atPath: config), "拒絕時不寫 registry")
        // 排除目錄本身時 git 不讀 sources/.gitignore：同一份巢狀的檔不擋
        let ok = try storeDir("nested-dir-rule", gitignore: Data(Self.block.utf8))
        try FileManager.default.createDirectory(at: ok.appendingPathComponent("sources"), withIntermediateDirectories: true)
        try nested.write(to: ok.appendingPathComponent("sources/.gitignore"))
        XCTAssertEqual(try cli(["file", "add", "nesteddir", ok.path, "--config", config]).status, 0)
    }

    /// 三個命令的說明分得出兩種條件：「沒有生效的區塊而…」才不改（非 UTF-8、硬連結、沒有寫入權限、有標記沒有規則、規則被否定），
    /// 「不論有沒有區塊」都不改（讀不到、symlink、不是一般檔、大到 git 不讀、等鎖逾時）。b37 拿掉了「沒有區塊而」的限定，硬連結或
    /// Latin-1 而已有區塊的檔讀起來像一律拒絕，而行為是照常成功（b38 verify）。只取沒有空白的片段（ArgumentParser 在空白處換行）。
    func testTheHelpSeparatesConditionsThatNeedNoBlockFromUnconditionalOnes() throws {
        for args in [["file", "add", "--help"], ["doctor", "--help"], ["import-zotero", "--help"]] {
            let out = try cli(args).output
            XCTAssertTrue(out.contains("沒有生效的區塊而它不是"), "\(args)：\(out)")
            XCTAssertTrue(out.contains("不論有沒有區塊都"), "\(args)：\(out)")
            XCTAssertTrue(out.contains("否定規則"), "\(args)：\(out)")
            XCTAssertTrue(out.contains("裡另有"), "\(args)：規則只排除內容而 sources/ 裡另有 .gitignore（b40 verify）：\(out)")
        }
        XCTAssertTrue(try cli(["import-zotero", "--help"]).output.contains("不補，問題還在就照報"), "區塊已在而被擋住時 doctor 不補（b40 verify INFO）")
        let r = try cli(["file", "add", "--help"])
        XCTAssertTrue(r.output.contains("有沒有其他硬連結"), r.output)
    }

    // MARK: - b38 verify：等鎖的期限與「沒有讀」的首句（#700，使用者 2026-10-15 裁決）

    /// 期限用單調時鐘：`lock(_:_:)` 的本文不讀牆上時鐘（先前 `Date()`，系統時間往回撥時上限跟著拉長）。
    func testTheLockDeadlineDoesNotUseTheWallClock() throws {
        let src = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/AkashicStoreIO/SourcesIgnoreBlock.swift"), encoding: .utf8)
        let start = try XCTUnwrap(src.range(of: "private static func lock(_ fd: Int32, _ operation: Int32) -> Bool {"))
        let end = try XCTUnwrap(src.range(of: "\n    }\n", range: start.upperBound..<src.endIndex))
        let body = String(src[start.upperBound..<end.lowerBound])
        XCTAssertFalse(body.contains("Date("), body)
        XCTAssertTrue(body.contains("ContinuousClock"), body)
    }

    /// `EINTR` 也看期限：試鎖一直回 `EINTR` 時照樣在上限之後報 `lockTimedOut`（先前直接重試、不看期限，永遠不返回）。
    func testAnInterruptedLockAttemptStillHonoursTheDeadline() throws {
        let (made, gi) = try layoutStore("eintr", gitignore: Data("*.srt\n".utf8))
        nonisolated(unsafe) let store = made   // 只有下面那條執行緒用它
        let done = expectation(description: "ensureLayout returns")
        let box = ProblemBox()
        Thread.detachNewThread {
            box.value = SourcesIgnoreIO.$tryLock.withValue({ _, _ in EINTR }) {
                SourcesIgnoreIO.$lockWait.withValue(0.2) { try? store.ensureLayout(sourcesIgnore: .report) }
            }
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        XCTAssertEqual(box.value, .lockTimedOut)
        XCTAssertEqual(try bytes(gi), Data("*.srt\n".utf8))
    }

    /// 新建的 `.gitignore` 拿不到鎖：空檔**留著**、原因是 `lockTimedOutAfterCreating`，訊息說出它留著（b40 verify MEDIUM 0：b39 在這裡、沒有持鎖
    /// 就刪掉空檔——見下一支）。空檔對 git 無害，下一次先看把它當既有的檔附加。
    func testACreatedGitignoreIsLeftInPlaceWhenItsLockTimesOut() throws {
        let (store, gi) = try layoutStore("created-wedged", gitignore: nil)
        let problem = try SourcesIgnoreIO.$tryLock.withValue({ _, _ in EWOULDBLOCK }) {
            try SourcesIgnoreIO.$lockWait.withValue(0.05) { try store.ensureLayout(sourcesIgnore: .report) }
        }
        XCTAssertEqual(problem, .lockTimedOutAfterCreating)
        XCTAssertEqual(try bytes(gi), Data(), "空檔留著")
        XCTAssertTrue(problem!.reason.contains("新建的檔留著"), problem!.reason)
        XCTAssertNil(try store.ensureLayout(sourcesIgnore: .report), "下一次照常附加")
        XCTAssertEqual(try bytes(gi), Data(LibraryStore.sourcesIgnoreBlock.utf8))
    }

    /// b40 verify MEDIUM 0（Codex）：另一個程序 B 在我們以 `O_EXCL` 建好檔之後打開同一個檔、先取到 `LOCK_EX`（真的 `flock`，另一個 open file
    /// description），我們等鎖逾時；B 在我們的檢查**之後**寫進區塊。b39 在逾時之後、沒有持鎖就以「仍是空的、路徑仍指著它」為據 `unlink`——
    /// 檢查與刪除不是原子的，B 寫進一個已經不在路徑上的 inode、照樣回報成功，磁碟上沒有 `.gitignore`。現在不刪：B 寫的區塊在路徑上。
    func testACreatedGitignoreIsNotDeletedWhileAnotherHolderHasItsLock() throws {
        let (store, gi) = try layoutStore("created-held", gitignore: nil)
        let holder = HolderBox()
        let path = gi.path
        let problem = try SourcesIgnoreIO.$tryLock.withValue({ fd, operation in
            if holder.fd < 0 {
                let other = open(path, O_RDWR | O_APPEND | O_CLOEXEC)
                holder.fd = other
                holder.locked = other >= 0 && flock(other, LOCK_EX | LOCK_NB) == 0
            }
            return flock(fd, operation | LOCK_NB) == 0 ? nil : errno
        }) {
            try SourcesIgnoreIO.$lockWait.withValue(0.2) { try store.ensureLayout(sourcesIgnore: .report) }
        }
        defer { if holder.fd >= 0 { flock(holder.fd, LOCK_UN); close(holder.fd) } }
        XCTAssertTrue(holder.locked, "前提：B 真的持有鎖")
        XCTAssertEqual(problem, .lockTimedOutAfterCreating)
        let block = Array(LibraryStore.sourcesIgnoreBlock.utf8)
        XCTAssertEqual(block.withUnsafeBytes { Darwin.write(holder.fd, $0.baseAddress, $0.count) }, block.count)
        XCTAssertTrue(FileManager.default.fileExists(atPath: path), "B 寫好區塊時路徑上要有 .gitignore")
        XCTAssertEqual(try? bytes(gi), Data(block), "B 寫的區塊在路徑上")
    }

    private final class HolderBox: @unchecked Sendable { var fd: Int32 = -1; var locked = false }

    /// 每一種原因的首句與處置都與「讀到了什麼」一致（b40 verify LOW 3：先前只釘住 15 種裡的 7 種，`changedWhileChecking` 沒讀到穩定的內容
    /// 卻說「沒有生效的區塊」、叫人無條件再貼一段）。四類：
    /// - 沒有讀內容、沒有讀到穩定的內容：首句說「不知道裡面有沒有」，處置只叫人「沒有區塊才加」；
    /// - 讀過、區塊在而不能確定生效：首句不說「沒有生效的」，處置說「區塊已在，不要再貼一份」；
    /// - 其餘：「沒有生效的 sources 排除區塊」。
    /// `kind` 的 switch 沒有 `default`：新增一格時這裡編不過，`all` 也要跟著列（集合比對 0..<18；b42 verify 加 `writeFailedAfterCreating`）。`file add` 的拒絕與 warning 同一個首句。
    func testEveryProblemsHeadlineAndRemedyAgreeWithWhatWasRead() {
        enum Read { case nothing, unstable, blockUnsure, content }
        func kind(_ p: SourcesIgnoreProblem) -> (index: Int, read: Read) {
            switch p {
            case .unreadable: return (0, .nothing)
            case .notUTF8Text: return (1, .content)
            case .symlink: return (2, .content)
            case .brokenSymlink: return (3, .content)
            case .notRegularFile: return (4, .content)
            case .hardLinked: return (5, .content)
            case .tooLarge: return (6, .content)
            case .markerWithoutRule: return (7, .content)
            case .ruleNegatedLater: return (8, .blockUnsure)
            case .contentRuleWithNestedGitignore: return (9, .blockUnsure)
            case .notWritable: return (10, .content)
            case .openFailed: return (11, .content)
            case .changedWhileChecking: return (12, .unstable)
            case .lockTimedOut: return (13, .nothing)
            case .lockTimedOutAfterCreating: return (14, .nothing)
            case .writeFailed: return (15, .content)
            case .rollbackFailed: return (16, .content)
            case .writeFailedAfterCreating: return (17, .content)
            }
        }
        let all: [SourcesIgnoreProblem] = [
            .unreadable(errno: EACCES), .notUTF8Text, .symlink, .brokenSymlink(errno: ENOENT), .notRegularFile, .hardLinked, .tooLarge,
            .markerWithoutRule, .ruleNegatedLater, .contentRuleWithNestedGitignore, .notWritable(errno: EACCES), .openFailed(errno: EMFILE),
            .changedWhileChecking, .lockTimedOut, .lockTimedOutAfterCreating, .writeFailed(errno: EIO), .rollbackFailed(writeErrno: EIO, truncateErrno: nil),
            .writeFailedAfterCreating(errno: EIO),
        ]
        XCTAssertEqual(Set(all.map { kind($0).index }), Set(0..<18), "每一格都要列在 all")
        for problem in all {
            let headline = problem.headline, remedy = problem.remedy
            let first = problem.warningLines(by: "doctor").first ?? ""
            XCTAssertTrue(first.hasPrefix("⚠ \(headline)，doctor "), first)
            let refusal = LibraryStore.sourcesIgnoreRefusal(problem, layoutWritten: false).errorDescription ?? ""
            XCTAssertTrue(refusal.hasPrefix("store 根目錄的 \(headline)，這次不能替你加："), refusal)
            switch kind(problem).read {
            case .nothing, .unstable:
                XCTAssertTrue(headline.contains("不知道裡面有沒有生效的 sources 排除區塊"), "\(problem)：\(headline)")
                XCTAssertFalse(headline.contains(".gitignore 沒有生效的"), "\(problem)：\(headline)")
                XCTAssertTrue(remedy.contains("沒有區塊才加上下面這段（區塊已在就不用加）"), "\(problem)：\(remedy)")
                XCTAssertFalse(remedy.contains("自己在 .gitignore 加上下面這段"), "\(problem)：不無條件叫人再貼：\(remedy)")
            case .blockUnsure:
                XCTAssertFalse(headline.contains("沒有生效的"), "\(problem)：\(headline)")
                XCTAssertTrue(headline.contains("不能確定它生效"), "\(problem)：\(headline)")
                XCTAssertTrue(remedy.contains("區塊已在，不要再貼一份"), "\(problem)：\(remedy)")
            case .content:
                XCTAssertEqual(headline, ".gitignore 沒有生效的 sources 排除區塊", "\(problem)")
            }
        }
    }

    /// 持鎖的程序卡住時，先看不無限期等（b36 verify LOW：先前 `flock(LOCK_SH)` 沒有上限，`doctor` 與兩個匯入卡在連佈局都還沒建的
    /// 第一步）。上限到了報 `lockTimedOut`，不讀不寫。測試把上限換成 0.3 秒；修前 `ensureLayout` 一直等到放鎖。
    func testAWedgedLockHolderDoesNotHangTheFirstLook() throws {
        let (made, gi) = try layoutStore("wedged", gitignore: Data("*.srt\n".utf8))
        nonisolated(unsafe) let store = made   // 只有下面那條執行緒用它
        let fd = open(gi.path, O_RDWR)
        XCTAssertGreaterThanOrEqual(fd, 0)
        XCTAssertEqual(flock(fd, LOCK_EX), 0)
        let done = expectation(description: "ensureLayout returns while the lock is still held")
        let box = ProblemBox()
        Thread.detachNewThread {
            box.value = SourcesIgnoreIO.$lockWait.withValue(0.3) { try? store.ensureLayout(sourcesIgnore: .report) }
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        flock(fd, LOCK_UN); close(fd)
        XCTAssertEqual(box.value, .lockTimedOut)
        XCTAssertEqual(try bytes(gi), Data("*.srt\n".utf8), "沒有寫")
        let lines = SourcesIgnoreProblem.lockTimedOut.warningLines(by: "doctor")
        XCTAssertTrue(lines[0].contains("持有它的鎖") && lines[1].contains("確認沒有卡住的 akashic 程序"), "\(lines)")
    }

    private final class ProblemBox: @unchecked Sendable { var value: SourcesIgnoreProblem? }

    /// 區塊在、但檔案大到 git 不讀（≥ 100 MiB；稀疏檔）：首句不說「沒有 sources 排除區塊」、處置不叫人再加一份
    /// （b36 verify LOW：先前固定首句與處置讓使用者在已經有區塊的檔裡再貼一份）。
    func testATooLargeGitignoreThatHasTheBlockIsNotToldToAddAnother() throws {
        let dir = base.appendingPathComponent("huge-with-block")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let gi = dir.appendingPathComponent(".gitignore")
        FileManager.default.createFile(atPath: gi.path, contents: Data(LibraryStore.sourcesIgnoreBlock.utf8))
        XCTAssertEqual(truncate(gi.path, off_t(LibraryStore.gitignoreSizeLimit)), 0)
        let r = try cli(["doctor", "--library", dir.path])
        XCTAssertEqual(r.status, 0, r.output)
        XCTAssertTrue(r.output.contains("⚠ .gitignore 沒有生效的 sources 排除區塊，doctor 沒有改寫它"), r.output)
        XCTAssertFalse(r.output.contains("沒有 sources 排除區塊"), "區塊在，只是 git 不讀：\(r.output)")
        XCTAssertTrue(r.output.contains("區塊已在就不會再加一份"), r.output)
        XCTAssertFalse(r.output.contains("並自己加上下面這段"), r.output)
    }
}
