import XCTest

/// `plugin/bin/akashic-mcp-wrapper.sh` 的下載行為（#630）。
///
/// 2026-09-24 13:51 實際發生：`binary_version` 推成 0.12.1 時 release 的 asset 還在上傳，
/// 按 tag 下載失敗，wrapper 退回下載「latest」（仍是 0.12.0），**卻把 0.12.1 寫進版本檔**。
/// 從此它以為自己是新版、永遠不再下載，而 binary 是舊的——使用者的 store 全被拒。
///
/// 以假的 `gh`／`curl` 與暫存 HOME 重現，不碰網路也不碰真的 `~/bin`。
final class WrapperDownloadTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("wrapper-\(UUID().uuidString)")
        let fm = FileManager.default
        for d in ["home/bin", "plugin/bin", "plugin/.claude-plugin", "stubs"] {
            try fm.createDirectory(at: root.appendingPathComponent(d), withIntermediateDirectories: true)
        }
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        try fm.copyItem(at: repo.appendingPathComponent("plugin/bin/akashic-mcp-wrapper.sh"),
                        to: root.appendingPathComponent("plugin/bin/akashic-mcp-wrapper.sh"))
        try #"{"name": "akashic-mcp", "version": "0.13.1", "binary_version": "0.12.1"}"#
            .write(to: root.appendingPathComponent("plugin/.claude-plugin/plugin.json"), atomically: true, encoding: .utf8)
        try writeExecutable("home/bin/akashic-mcp", "#!/bin/bash\necho OLD\n")
        try "0.12.0\n".write(to: root.appendingPathComponent("home/bin/.akashic-mcp.version"),
                             atomically: true, encoding: .utf8)
        // 假 gh：`release download <TAG> …` 依 STUB_TAG_OK 成敗；不帶 tag（latest）預設成功並給 LATEST，STUB_LATEST_OK=0 時失敗。
        // `--pattern akashic-mcp.sha256`（#714）給 NEW 的真 SHA-256；STUB_DIGEST 設了就給它的值，設成 none 時失敗，設成 upper 時給
        // 大寫的真 SHA-256。
        try writeExecutable("stubs/gh", """
            #!/bin/bash
            [ -n "${CALL_LOG:-}" ] && echo "gh $*" >> "$CALL_LOG"
            [ "$1 $2" = "release download" ] || exit 1
            shift 2
            tagged=true; case "$1" in --*) tagged=false ;; *) shift ;; esac
            dir=""; pat=""; while [ $# -gt 0 ]; do [ "$1" = "--dir" ] && dir="$2"; [ "$1" = "--pattern" ] && pat="$2"; shift; done
            if $tagged && [ "$pat" = akashic-mcp.sha256 ]; then
              [ "${STUB_DIGEST:-}" = none ] && exit 1
              if [ "${STUB_DIGEST:-}" = upper ]; then printf '#!/bin/bash\\necho NEW\\n' | shasum -a 256 | cut -d' ' -f1 | tr a-f A-F > "$dir/akashic-mcp.sha256"
              elif [ -n "${STUB_DIGEST:-}" ]; then echo "$STUB_DIGEST" > "$dir/akashic-mcp.sha256"
              else printf '#!/bin/bash\\necho NEW\\n' | shasum -a 256 | cut -d' ' -f1 > "$dir/akashic-mcp.sha256"; fi
            elif $tagged; then
              [ "${STUB_TAG_OK:-0}" = 1 ] || exit 1
              printf '#!/bin/bash\\necho NEW\\n' > "$dir/akashic-mcp"
            else
              [ "${STUB_LATEST_OK:-1}" = 1 ] || exit 1
              printf '#!/bin/bash\\necho LATEST\\n' > "$dir/akashic-mcp"
            fi
            """)
        try writeExecutable("stubs/curl", "#!/bin/bash\n[ -n \"${CALL_LOG:-}\" ] && echo \"curl $*\" >> \"$CALL_LOG\"\nexit 1\n")
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    private func writeExecutable(_ rel: String, _ text: String) throws {
        let u = root.appendingPathComponent(rel)
        try text.write(to: u, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: u.path)
    }

    private func runWrapper(tagOK: Bool, digest: String? = nil) throws -> (out: String, version: String) {
        try runWrapperWithStderr(tagOK: tagOK, digest: digest).result
    }

    private func runWrapperWithStderr(tagOK: Bool, digest: String? = nil,
                                      extraEnv: [String: String] = [:]) throws -> (result: (out: String, version: String), err: String, status: Int32) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [root.appendingPathComponent("plugin/bin/akashic-mcp-wrapper.sh").path]
        var env = ["HOME": root.appendingPathComponent("home").path,
                   "PATH": root.appendingPathComponent("stubs").path + ":/usr/bin:/bin",
                   "STUB_TAG_OK": tagOK ? "1" : "0", "LANG": "en_US.UTF-8", "LC_ALL": "en_US.UTF-8"]
        if let digest { env["STUB_DIGEST"] = digest }
        for (k, v) in extraEnv { env[k] = v }
        p.environment = env
        let o = Pipe(), e = Pipe(); p.standardOutput = o; p.standardError = e
        p.standardInput = FileHandle.nullDevice
        try p.run(); p.waitUntilExit()
        let out = String(data: o.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let err = String(data: e.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let version = (try? String(contentsOf: root.appendingPathComponent("home/bin/.akashic-mcp.version"),
                                   encoding: .utf8)) ?? ""
        return ((out.trimmingCharacters(in: .whitespacesAndNewlines),
                 version.trimmingCharacters(in: .whitespacesAndNewlines)), err, p.terminationStatus)
    }

    /// 沒有現成的 binary、兩條下載路徑都失敗：訊息要說出兩次嘗試（gh release download、再 curl 公開網址）、網址、真正可能的原因
    /// （沒有網路、asset 還沒上傳），而且**不**把原因說成 gh 沒登入——repo 是公開的，兩條都不需要登入（#693 R1 verify 第 15／16／26／27 列：
    /// 先前寫「下載走 gh，需先 gh auth login」，指錯方向）。
    ///
    /// **環境一定要帶 UTF-8 locale**（#693 R2 verify 第 2／6 列）：先前這裡的 `p.environment` 只有 HOME／PATH，等於強制 C locale，而 bash 3.2 在 UTF-8
    /// locale 下會把緊接在 `$VAR` 後面的全形標點讀成變數名的一部分、`set -u` 之下整支腳本以 unbound variable 中止——新訊息在使用者實際的 locale 下
    /// 一行也印不出來，兩支測試卻全綠。`locale` 預設 `en_US.UTF-8`；要換 locale 的測試自己傳。
    private func runWrapperWithoutABinary(withGh: Bool, locale: String = "en_US.UTF-8",
                                          pluginJSON: String? = nil, latestOK: Bool = false) throws -> (status: Int32, err: String) {
        // 同一個測試可以連跑幾次（不同 locale、有無 gh），所以移除與建立都要可重複
        try? FileManager.default.removeItem(at: root.appendingPathComponent("home/bin/akashic-mcp"))
        try? FileManager.default.removeItem(at: root.appendingPathComponent("home/bin/.akashic-mcp.version"))
        if let pluginJSON {
            try pluginJSON.write(to: root.appendingPathComponent("plugin/.claude-plugin/plugin.json"), atomically: true, encoding: .utf8)
        }
        let stubs = root.appendingPathComponent(withGh ? "stubs" : "stubs-nogh")
        if !withGh {
            try FileManager.default.createDirectory(at: stubs, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: stubs.appendingPathComponent("curl"))
            try FileManager.default.copyItem(at: root.appendingPathComponent("stubs/curl"), to: stubs.appendingPathComponent("curl"))
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [root.appendingPathComponent("plugin/bin/akashic-mcp-wrapper.sh").path]
        p.environment = ["HOME": root.appendingPathComponent("home").path, "PATH": stubs.path + ":/usr/bin:/bin", "STUB_TAG_OK": "0",
                         "STUB_LATEST_OK": latestOK ? "1" : "0", "CALL_LOG": root.appendingPathComponent("calls.log").path,
                         "LANG": locale, "LC_ALL": locale]
        let e = Pipe(); p.standardOutput = Pipe(); p.standardError = e
        p.standardInput = FileHandle.nullDevice
        try p.run(); p.waitUntilExit()
        return (p.terminationStatus, String(data: e.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "")
    }

    func testTheFailureMessageNamesBothAttemptsTheUrlAndTheRealCauses() throws {
        let r = try runWrapperWithoutABinary(withGh: true)
        XCTAssertFalse(r.err.contains("unbound variable"), "UTF-8 locale 下變數名吃掉全形標點（#693 R2）：\(r.err)")
        let url = "https://github.com/PsychQuant/Akashic-Library/releases/download/akashic-mcp-v0.12.1/akashic-mcp"
        XCTAssertEqual(r.status, 1, r.err)
        XCTAssertTrue(r.err.contains("gh release download akashic-mcp-v0.12.1"), "第一次嘗試：\(r.err)")
        XCTAssertTrue(r.err.contains("curl \(url)"), "第二次嘗試與網址：\(r.err)")
        XCTAssertTrue(r.err.contains("沒有網路") && r.err.contains("asset 還沒上傳"), "真正可能的原因：\(r.err)")
        XCTAssertTrue(r.err.contains("不需要 gh auth login"), "repo 是公開的：\(r.err)")
        XCTAssertFalse(r.err.contains("需先 gh auth login"), "不得再把原因說成 gh 沒登入：\(r.err)")
    }

    func testTheFailureMessageSaysWhenGhIsNotInstalled() throws {
        let r = try runWrapperWithoutABinary(withGh: false)
        XCTAssertFalse(r.err.contains("unbound variable"), "UTF-8 locale 下變數名吃掉全形標點（#693 R2）：\(r.err)")
        XCTAssertEqual(r.status, 1, r.err)
        XCTAssertTrue(r.err.contains("gh（沒有安裝，略過）"), r.err)
        XCTAssertTrue(r.err.contains("curl https://github.com/PsychQuant/Akashic-Library/releases/download/akashic-mcp-v0.12.1/akashic-mcp"), r.err)
    }

    /// 兩個 UTF-8 locale、兩條路徑都要印得出訊息；C locale 本來就正常，不是這個缺陷的證據，所以不列。
    func testTheFailureMessageSurvivesEveryUtf8LocaleOnBothPaths() throws {
        for locale in ["en_US.UTF-8", "C.UTF-8"] {
            for withGh in [true, false] {
                let r = try runWrapperWithoutABinary(withGh: withGh, locale: locale)
                XCTAssertFalse(r.err.contains("unbound variable"), "\(locale) withGh=\(withGh)：\(r.err)")
                XCTAssertTrue(r.err.contains("download failed"), "\(locale) withGh=\(withGh) 要印得出 ERROR 行：\(r.err)")
                XCTAssertTrue(r.err.contains("可能原因"), "\(locale) withGh=\(withGh) 要印得出原因行：\(r.err)")
            }
        }
    }

    /// plugin.json 讀不到版本、~/bin 又沒有現成的 binary：**拒絕，什麼都不下載、不執行**（#693 R3 verify 第 12／19／23 列）。
    /// R2 把這一格改成「curl 走 `releases/latest/download/…`」——先前那條網址是不存在的 tag、必定 404，等於關著；改了之後它成了一條活的
    /// 下載後執行的路，而下載的檔只看 `file` 說是不是 Mach-O（完整性檢查是 #714）。gh 那條也一樣下載未釘版本的 latest。
    /// 這裡讓 gh 的 latest 下載**會成功**（`latestOK`）：修正之前 wrapper 會把它裝進 ~/bin 並執行（結束碼 0、印 `vlatest`）。
    func testWithoutAConfiguredVersionNothingIsDownloadedOrRun() throws {
        for json in [#"{"name": "akashic-mcp"}"#, #"{"name": "akashic-mcp", "binary_version": ""}"#, ""] {
            for withGh in [true, false] {
                try? FileManager.default.removeItem(at: root.appendingPathComponent("calls.log"))
                let r = try runWrapperWithoutABinary(withGh: withGh, pluginJSON: json, latestOK: true)
                let what = "plugin.json=\(json.isEmpty ? "（空檔）" : json) withGh=\(withGh)"
                XCTAssertEqual(r.status, 1, "\(what)：\(r.err)")
                XCTAssertTrue(r.err.contains("讀不到 binary_version 或 version") && r.err.contains("不下載未釘版本的 latest"), "\(what)：\(r.err)")
                XCTAssertFalse(r.err.contains("vlatest") || r.err.contains("akashic-mcp-v") || r.err.contains("downloading"),
                               "沒有版本就不印出不存在的版本標籤或 tag：\(r.err)")
                XCTAssertFalse(r.err.contains("unbound variable"), "\(what)：\(r.err)")
                let calls = (try? String(contentsOf: root.appendingPathComponent("calls.log"), encoding: .utf8)) ?? ""
                XCTAssertEqual(calls, "", "\(what)：gh／curl 一次都不得呼叫")
                XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("home/bin/akashic-mcp").path),
                               "\(what)：沒有東西被裝進 ~/bin")
            }
        }
    }

    /// 讀不到版本、但已有 binary：照舊執行它、不下載、版本檔不動（這一格修正前後相同，釘住「拒絕」只在沒有 binary 時）。
    func testWithoutAConfiguredVersionAnExistingBinaryStillRuns() throws {
        try #"{"name": "akashic-mcp"}"#.write(to: root.appendingPathComponent("plugin/.claude-plugin/plugin.json"), atomically: true, encoding: .utf8)
        let r = try runWrapper(tagOK: true)
        XCTAssertEqual(r.out, "OLD")
        XCTAssertEqual(r.version, "0.12.0")
    }

    /// 13:51 的情形：指定版本的 tag 下載失敗時，不得退回 latest、不得改版本檔，沿用現有 binary
    func testTaggedDownloadFailureKeepsExistingBinaryAndVersionFile() throws {
        let r = try runWrapper(tagOK: false)
        XCTAssertEqual(r.version, "0.12.0", "版本檔必須維持實際擁有的版本，下次啟動才會重試")
        XCTAssertEqual(r.out, "OLD", "必須沿用現有 binary，不得換成 latest")
    }

    func testTaggedDownloadSuccessInstallsThatVersion() throws {
        let r = try runWrapper(tagOK: true)
        XCTAssertEqual(r.version, "0.12.1")
        XCTAssertEqual(r.out, "NEW")
    }

    // MARK: - 完整性檢查（#714，只有 SHA-256；codesign 是第 2 項，沒有做）

    /// 下載的檔與 tag 公布的 `akashic-mcp.sha256` 不符：不裝、版本檔不動、沿用現有的 binary（#630 的語意），stderr 說出不符。
    func testAMismatchedDigestKeepsTheExistingBinaryAndVersionFile() throws {
        let r = try runWrapperWithStderr(tagOK: true, digest: String(repeating: "0", count: 64))
        XCTAssertEqual(r.result.out, "OLD", "不符的下載不得被執行：\(r.err)")
        XCTAssertEqual(r.result.version, "0.12.0", "版本檔要留在實際擁有的版本，下次啟動才會重試")
        XCTAssertTrue(r.err.contains("SHA-256 不符"), r.err)
        XCTAssertFalse(r.err.contains("unbound variable"), r.err)
    }

    /// 讀不到 digest（gh 與 curl 都拿不到 `.sha256`）：同樣不裝。
    func testAMissingDigestKeepsTheExistingBinary() throws {
        let r = try runWrapperWithStderr(tagOK: true, digest: "none")
        XCTAssertEqual(r.result.out, "OLD", r.err)
        XCTAssertEqual(r.result.version, "0.12.0")
        XCTAssertTrue(r.err.contains("讀不到 akashic-mcp-v0.12.1 公布的 akashic-mcp.sha256"), r.err)
    }

    /// digest 不是 64 位十六進位：同樣不裝。
    func testAMalformedDigestKeepsTheExistingBinary() throws {
        let r = try runWrapperWithStderr(tagOK: true, digest: "not-a-digest")
        XCTAssertEqual(r.result.out, "OLD", r.err)
        XCTAssertEqual(r.result.version, "0.12.0")
        XCTAssertTrue(r.err.contains("不是 64 位十六進位"), r.err)
    }

    /// 沒有現成的 binary 而 digest 不符：結束碼 1，什麼都沒裝、下載的檔沒有被執行。
    func testAMismatchedDigestWithoutABinaryInstallsAndRunsNothing() throws {
        try FileManager.default.removeItem(at: root.appendingPathComponent("home/bin/akashic-mcp"))
        try FileManager.default.removeItem(at: root.appendingPathComponent("home/bin/.akashic-mcp.version"))
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [root.appendingPathComponent("plugin/bin/akashic-mcp-wrapper.sh").path]
        p.environment = ["HOME": root.appendingPathComponent("home").path,
                         "PATH": root.appendingPathComponent("stubs").path + ":/usr/bin:/bin",
                         "STUB_TAG_OK": "1", "STUB_DIGEST": String(repeating: "0", count: 64),
                         "LANG": "en_US.UTF-8", "LC_ALL": "en_US.UTF-8"]
        let o = Pipe(), e = Pipe(); p.standardOutput = o; p.standardError = e
        p.standardInput = FileHandle.nullDevice
        try p.run(); p.waitUntilExit()
        let out = String(data: o.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let err = String(data: e.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        XCTAssertEqual(p.terminationStatus, 1, err)
        XCTAssertFalse(out.contains("NEW"), "不符的下載被執行了：\(err)")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("home/bin/akashic-mcp").path), err)
        XCTAssertTrue(err.contains("完整性檢查") && err.contains("SHA-256 不符"), err)
    }

    /// 換掉預設的假 curl（一律失敗）：`-o OUT URL`，網址以 `.sha256` 結尾時寫 NEW 的真 SHA-256（`CURL_DIGEST` 設了就寫它的值），
    /// 其餘寫 NEW 這支 binary。另放一支假 `file`，說它是 Mach-O：curl 那條路要 `file` 認得 Mach-O 才算下載成功，Linux 與 macOS
    /// 上都沒有哪個測試檔真的是 Mach-O。
    private func installServingCurlAndFile() throws {
        try writeExecutable("stubs/curl", """
            #!/bin/bash
            [ -n "${CALL_LOG:-}" ] && echo "curl $*" >> "$CALL_LOG"
            out=""; url=""; while [ $# -gt 0 ]; do case "$1" in -o) out="$2"; shift ;; --max-time) shift ;; -*) ;; *) url="$1" ;; esac; shift; done
            case "$url" in
              *.sha256) if [ -n "${CURL_DIGEST:-}" ]; then echo "$CURL_DIGEST" > "$out"
                        else printf '#!/bin/bash\\necho NEW\\n' | shasum -a 256 | cut -d' ' -f1 > "$out"; fi ;;
              *) printf '#!/bin/bash\\necho NEW\\n' > "$out" ;;
            esac
            """)
        try writeExecutable("stubs/file", "#!/bin/bash\necho \"$1: Mach-O 64-bit executable arm64\"\n")
    }

    /// gh 下載到了 binary、卻拿不到 `.sha256`：digest 改用 curl 從同一個 release 的公開網址取，核對通過就裝（#714）。
    func testADigestThatGhCannotGetIsFetchedWithCurl() throws {
        try installServingCurlAndFile()
        let log = root.appendingPathComponent("calls.log")
        let r = try runWrapperWithStderr(tagOK: true, digest: "none", extraEnv: ["CALL_LOG": log.path])
        XCTAssertEqual(r.result.out, "NEW", r.err)
        XCTAssertEqual(r.result.version, "0.12.1", r.err)
        let calls = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        XCTAssertTrue(calls.contains("--pattern akashic-mcp.sha256"), "要先試 gh：\(calls)")
        XCTAssertTrue(calls.contains("curl ") && calls.contains("/releases/download/akashic-mcp-v0.12.1/akashic-mcp.sha256"),
                      "gh 拿不到時要改用 curl 取 digest：\(calls)")
    }

    /// gh 兩樣都拿不到：binary 與 digest 都從 curl 取，下載的檔照樣與 digest 核對；digest 不符時同樣不裝（#714）。
    func testACurlDownloadIsCheckedAgainstTheDigestCurlFetched() throws {
        try installServingCurlAndFile()
        let ok = try runWrapperWithStderr(tagOK: false, digest: "none")
        XCTAssertEqual(ok.result.out, "NEW", ok.err)
        XCTAssertEqual(ok.result.version, "0.12.1", ok.err)
        try writeExecutable("home/bin/akashic-mcp", "#!/bin/bash\necho OLD\n")
        try "0.12.0\n".write(to: root.appendingPathComponent("home/bin/.akashic-mcp.version"), atomically: true, encoding: .utf8)
        let bad = try runWrapperWithStderr(tagOK: false, digest: "none", extraEnv: ["CURL_DIGEST": String(repeating: "a", count: 64)])
        XCTAssertEqual(bad.result.out, "OLD", bad.err)
        XCTAssertEqual(bad.result.version, "0.12.0", bad.err)
        XCTAssertTrue(bad.err.contains("SHA-256 不符"), bad.err)
    }

    /// 假 stub 的 `printf '#!/bin/bash\necho NEW\n'` 那個檔的 SHA-256（`sha256sum` 實算）。下面兩支把 PATH 上的 `shasum` 換成會失敗的
    /// 假程式，假 gh 自己用 shasum 算的 digest 也會跟著失敗，所以 digest 直接給這個值。
    private static let newDigest = "5f377859189c91ffbee4779b2a9d1d8b1ee1d27d33b44dcd1d9e3d889ddb6423"

    /// PATH 上的 `shasum` 在但執行失敗（PR #919 verify 第 1 列）：改試 `sha256sum`，算得出來就照常核對、安裝。這裡的 `sha256sum`
    /// 是轉給真的 `sha256sum`（Linux）或 `shasum -a 256`（macOS 沒有 sha256sum）的假程式，所以兩個平台走的都是「shasum 失敗、
    /// 改試 sha256sum」那一條。
    func testAShasumThatFailsFallsBackToSha256sum() throws {
        try writeExecutable("stubs/shasum", "#!/bin/bash\nexit 1\n")
        try writeExecutable("stubs/sha256sum", """
            #!/bin/bash
            if [ -x /usr/bin/sha256sum ]; then exec /usr/bin/sha256sum "$@"; else exec /usr/bin/shasum -a 256 "$@"; fi
            """)
        let r = try runWrapperWithStderr(tagOK: true, digest: Self.newDigest)
        XCTAssertEqual(r.result.out, "NEW", r.err)
        XCTAssertEqual(r.result.version, "0.12.1", r.err)
        XCTAssertFalse(r.err.contains("算不出"), r.err)
    }

    /// `shasum` 與 `sha256sum` 都在 PATH 上、都執行失敗：照樣不裝，但訊息說的是執行失敗，不是「PATH 上沒有」。
    func testWhenBothDigestToolsFailTheMessageSaysTheyFailedNotThatTheyAreMissing() throws {
        try writeExecutable("stubs/shasum", "#!/bin/bash\nexit 1\n")
        try writeExecutable("stubs/sha256sum", "#!/bin/bash\nexit 1\n")
        let r = try runWrapperWithStderr(tagOK: true, digest: Self.newDigest)
        XCTAssertEqual(r.result.out, "OLD", r.err)
        XCTAssertEqual(r.result.version, "0.12.0", r.err)
        XCTAssertTrue(r.err.contains("算不出下載檔的 SHA-256") && r.err.contains("執行失敗"), r.err)
        XCTAssertTrue(r.err.contains("shasum、sha256sum"), "要說出試過的兩支：\(r.err)")
        XCTAssertFalse(r.err.contains("PATH 上沒有"), r.err)
        XCTAssertFalse(r.err.contains("unbound variable"), r.err)
    }

    /// tag 公布的 digest 是大寫十六進位：`shasum`／`sha256sum` 印小寫，比之前先轉成小寫，照樣算相符（#714）。
    func testAnUpperCaseDigestIsAccepted() throws {
        let r = try runWrapperWithStderr(tagOK: true, digest: "upper")
        XCTAssertEqual(r.result.out, "NEW", r.err)
        XCTAssertEqual(r.result.version, "0.12.1", r.err)
        XCTAssertFalse(r.err.contains("不是 64 位十六進位") || r.err.contains("SHA-256 不符"), r.err)
    }

    /// 下載與核對都過了、搬進 `~/bin` 卻失敗（#924）：版本檔不動、不說 installed、照舊跑現有的 binary。先前不看 `mv` 的結果，版本檔記成
    /// 新版而 binary 還是舊的，之後每次啟動都不再重試。第二段讓搬移恢復：同一個 HOME 再跑一次就裝上，證明「下次啟動重試」成立。
    func testAFailedMoveKeepsTheVersionFileAndIsRetriedNextTime() throws {
        try writeExecutable("stubs/mv", "#!/bin/bash\nexit 1\n")
        let failed = try runWrapperWithStderr(tagOK: true, digest: Self.newDigest)
        XCTAssertEqual(failed.result.out, "OLD", failed.err)
        XCTAssertEqual(failed.result.version, "0.12.0", "版本檔不得記成沒裝上的版本：\(failed.err)")
        XCTAssertFalse(failed.err.contains("installed v"), failed.err)
        XCTAssertTrue(failed.err.contains("搬進") && failed.err.contains("失敗") && failed.err.contains("版本檔不動"), failed.err)
        XCTAssertFalse(failed.err.contains("unbound variable"), failed.err)

        try FileManager.default.removeItem(at: root.appendingPathComponent("stubs/mv"))
        let retried = try runWrapperWithStderr(tagOK: true, digest: Self.newDigest)
        XCTAssertEqual(retried.result.out, "NEW", retried.err)
        XCTAssertEqual(retried.result.version, "0.12.1", retried.err)
    }

    /// 搬移失敗而 `~/bin` 沒有現成的 binary（#924）：以結束碼 1 停下、說出原因，不寫版本檔。先前會寫下版本檔、說 installed，再 exec 一個
    /// 不存在的檔。
    func testAFailedMoveWithoutABinaryStopsAndWritesNoVersionFile() throws {
        try FileManager.default.removeItem(at: root.appendingPathComponent("home/bin/akashic-mcp"))
        try FileManager.default.removeItem(at: root.appendingPathComponent("home/bin/.akashic-mcp.version"))
        try writeExecutable("stubs/mv", "#!/bin/bash\nexit 1\n")
        let r = try runWrapperWithStderr(tagOK: true, digest: Self.newDigest)
        XCTAssertEqual(r.status, 1, r.err)
        XCTAssertEqual(r.result.out, "", r.err)
        XCTAssertEqual(r.result.version, "", "沒有裝上就不得有版本檔：\(r.err)")
        XCTAssertFalse(r.err.contains("installed v"), r.err)
        XCTAssertTrue(r.err.contains("搬進") && r.err.contains("沒有現成可執行的"), r.err)
        XCTAssertFalse(r.err.contains("No such file"), "不得 exec 一個不存在的檔：\(r.err)")
    }

    /// `~/bin/akashic-mcp` 是目錄時，`mv` 會把檔搬進那個目錄而回成功（#924）：不得當成裝上了，以結束碼 1 停下、不寫版本檔。
    func testADirectoryInTheBinarysPlaceIsNotTakenAsInstalled() throws {
        let place = root.appendingPathComponent("home/bin/akashic-mcp")
        try FileManager.default.removeItem(at: place)
        try FileManager.default.removeItem(at: root.appendingPathComponent("home/bin/.akashic-mcp.version"))
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        let r = try runWrapperWithStderr(tagOK: true, digest: Self.newDigest)
        XCTAssertEqual(r.status, 1, r.err)
        XCTAssertEqual(r.result.version, "", r.err)
        XCTAssertFalse(r.err.contains("installed v"), r.err)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: place.path), [], "檔被搬進那個目錄了")
    }

    /// 同一個目錄，另外三條路（合併前的獨立審查）：版本檔已經是要裝的那一版、digest 不符、下載失敗。`-x` 對目錄也成立，先前這三條都把
    /// 它當成現成的 binary：不下載、或說「沿用現有的 binary」，再 `exec` 一個目錄、以 126 結束。
    func testADirectoryInTheBinarysPlaceIsNeverTakenAsTheExistingBinary() throws {
        let place = root.appendingPathComponent("home/bin/akashic-mcp")
        try FileManager.default.removeItem(at: place)
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        let cases: [(what: String, version: String, tagOK: Bool, digest: String?)] = [
            ("版本檔已經是要裝的那一版", "0.12.1", true, Self.newDigest),
            ("digest 不符", "0.12.0", true, String(repeating: "0", count: 64)),
            ("下載失敗", "0.12.0", false, nil),
        ]
        for c in cases {
            try (c.version + "\n").write(to: root.appendingPathComponent("home/bin/.akashic-mcp.version"), atomically: true, encoding: .utf8)
            let r = try runWrapperWithStderr(tagOK: c.tagOK, digest: c.digest,
                                             extraEnv: c.tagOK ? [:] : ["STUB_LATEST_OK": "0"])
            XCTAssertEqual(r.status, 1, "\(c.what)：\(r.err)")
            XCTAssertEqual(r.result.out, "", "\(c.what)：\(r.err)")
            XCTAssertEqual(r.result.version, c.version, "\(c.what)：版本檔不動")
            XCTAssertTrue(r.err.contains("ERROR"), "\(c.what)：\(r.err)")
            XCTAssertFalse(r.err.contains("沿用現有的 binary") || r.err.contains("keeping existing binary"), "\(c.what)：\(r.err)")
        }
    }
}
