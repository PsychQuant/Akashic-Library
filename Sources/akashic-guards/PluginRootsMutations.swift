// `plugin-roots-mutations`：`plugin/` 以外的 plugin 根，守衛真的看得見嗎？（#625）
//
// **為什麼需要它**：守衛有兩種失效。一種是紅了、你知道；另一種是**根本沒看到那個目錄**
// ——永遠綠，而綠看起來和「沒問題」一模一樣。#625 之前，受保護清單的 glob 全以
// `plugin/` 為根，放進 `plugins/<name>/` 的測試被刪、沒接線、skill 漏引規則，沒有一道
// 守衛會出聲。能排除後者的方法只有一個：故意弄壞，看它紅不紅。
//
// **它宣告的只有 `plugin-roots`（命名慣例）與 `marketplace-consistency`**（函式開頭的 `declareNegativeControl`，#707）。
// 它另外跑 `trigger-coverage`、`protected-ratchet`、`rule-coverage`，驗的是「plugins/ 底下的根它們看得見」——那是
// `plugin-roots` 這份根目錄清單的後果，不是那三支守衛的負控；它們各有自己的 harness，刪掉那支時要紅（#689 R1 verify）。
// `migrated-guard-control` 只採用宣告過的守衛的執行紀錄，所以這三支在這裡變紅不替它們作證。
//
// **`plugin-roots` 的負控主要是輸出比對**（#707）：它是列舉命令，平常只回 0。它的格子是「在一棵放了沒有
// manifest 的雜目錄的副本上，輸出剛好是該有的那份」——預期寫成 `.exactOutput`，由 `runGuardProcess` 比對。b47（#613，b46 LOW 12）起它對名字含
// 空白或控制字元的根 rc=1，#767 起名字含 `*`、`?`、`[` 的根也是，那幾格是變紅（下面的 `unreadable` 與控制序列那一格）。
//
// **每一格都有對照組**：同一棵 copy、只做前置（`setup`）不做突變時，守衛必須是綠的——
// 否則紅的原因分不出是突變還是前置本身（`oracle-precondition-control` 的同一個紀律）。
// 對照組不綠，那一格記為無效，不算被抓到。
//
// **探針路徑一律用拼接產生**：trigger-coverage 會掃守衛原始碼裡帶副檔名的路徑字面值，
// 指向不存在的檔即判為缺口。探針只存在於 copy 裡，寫成字面值會讓這支 harness 自己變成缺口。
//
// **複製清單比 `trigger-coverage-mutations` 多 `plugins` 與 `.claude-plugin`**：本 harness
// 的每一格都發生在那兩處。

import Foundation

private struct PluginRootMutation {
    let desc: String
    /// 要跑的守衛。第一個元素是 `akashic-guards` 子命令名，或 `bash` 加腳本路徑
    let guardArgv: [String]
    /// 對照組與突變組共同的前置；回傳 false 表示前置做不出來（該格無效）
    let setup: (String) -> Bool
    /// 突變本身；回傳 false 表示突變套不上（例如目標行不存在）——該格記為未被抓到
    let mutate: (String) -> Bool
    /// 失敗輸出必須包含的字串（肇事者的名字或路徑）
    let expect: String
    /// 輸出不得包含的字串（b47：名字裡的控制字元原樣印出）
    var forbid: [String] = []
    /// stdout 必須是空的：`plugin-roots` 拒絕時一個根都不印，名字在 stderr（印到 stdout 的話，`run-guards.sh` 的 `$(…)` 會把它收走，看不到）
    var stdoutEmpty = false
}

func pluginRootsMutations() -> Int32 {
    declareNegativeControl(for: ["marketplace-consistency"])
    let fm = FileManager.default
    let BIN = "\(repoRoot)/.build/debug/akashic-guards"
    let disc = "plugins/akashic-discovery"
    let probeDir = disc + "/skills/probe/scripts/tests"
    let probe = probeDir + "/probe" + ".sh"
    let guardWorkflow = ".github/workflows/census-parity.yml"
    let entry = ".githooks/run-guards.sh"
    let market = ".claude-plugin/marketplace.json"
    let discManifest = disc + "/.claude-plugin/plugin" + ".json"

    // 執行一律經 `runGuardProcess`（#707）：它留下執行紀錄。
    func exec(_ argv: [String], cwd: String, _ label: String, _ expect: GuardExpectation) -> GuardSpawn {
        runGuardProcess(argv, cwd: cwd, label: label, expect: expect)
    }

    func runGuard(_ argv: [String], in root: String, _ label: String, _ expect: GuardExpectation) -> GuardSpawn {
        argv[0] == "bash" ? exec(["/bin/bash"] + argv.dropFirst(), cwd: root, label, expect)
                          : exec([BIN] + argv, cwd: root, label, expect)
    }

    // 檔案操作（全部相對於 copy 的根）
    func write(_ root: String, _ rel: String, _ text: String) -> Bool {
        let path = root + "/" + rel
        try? fm.createDirectory(atPath: (path as NSString).deletingLastPathComponent,
                                withIntermediateDirectories: true)
        return (try? text.write(toFile: path, atomically: true, encoding: .utf8)) != nil
    }
    func replace(_ root: String, _ rel: String, _ old: String, _ new: String) -> Bool {
        let path = root + "/" + rel
        guard let t = try? String(contentsOfFile: path, encoding: .utf8),
              let r = t.range(of: old) else { return false }
        return (try? t.replacingCharacters(in: r, with: new)
                    .write(toFile: path, atomically: true, encoding: .utf8)) != nil
    }
    func remove(_ root: String, _ rel: String) -> Bool {
        (try? fm.removeItem(atPath: root + "/" + rel)) != nil
    }
    func writeProbe(_ root: String) -> Bool { write(root, probe, "#!/bin/bash\nexit 0\n") }
    func wireProbe(_ root: String) -> Bool {
        let path = root + "/" + entry
        guard let t = try? String(contentsOfFile: path, encoding: .utf8) else { return false }
        return (try? (t + "\nbash \(probe)\n").write(toFile: path, atomically: true, encoding: .utf8)) != nil
    }
    func acceptRatchet(_ root: String) -> Bool {
        exec([BIN, "protected-ratchet", "--accept"], cwd: root, "前置：接受棘輪", .green).status == 0
    }

    /// 複製守衛會讀到的子樹。symlink 以 symlink 複製（`copyItem` 不跟隨），所以 discovery
    /// 的 `rules` 在 copy 裡仍指向 copy 自己的 `plugin/rules`。
    func withCopy(_ body: (String) -> GuardSpawn?) -> GuardSpawn? {
        let tmp = NSTemporaryDirectory() + "plugin-roots-mut-" + UUID().uuidString
        try? fm.createDirectory(atPath: tmp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(atPath: tmp) }
        for sub in ["plugin", "plugins", ".claude-plugin", ".github", ".githooks", "Sources"] {
            let s = "\(repoRoot)/\(sub)"
            if fm.fileExists(atPath: s) { try? fm.copyItem(atPath: s, toPath: tmp + "/" + sub) }
        }
        if fm.fileExists(atPath: "\(repoRoot)/.claude/rules") {
            try? fm.createDirectory(atPath: tmp + "/.claude", withIntermediateDirectories: true)
            try? fm.copyItem(atPath: "\(repoRoot)/.claude/rules", toPath: tmp + "/.claude/rules")
        }
        // #711：量測文件是受保護檔（`docs/` 其餘的檔沒有守衛讀，只複製這一份）
        for f in ["CLAUDE.md", "mcpb/manifest" + ".json", zeroInstanceMeasurementsPath] where fm.fileExists(atPath: "\(repoRoot)/\(f)") {
            try? fm.createDirectory(atPath: tmp + "/" + (f as NSString).deletingLastPathComponent,
                                    withIntermediateDirectories: true)
            try? fm.copyItem(atPath: "\(repoRoot)/\(f)", toPath: tmp + "/" + f)
        }
        // 2026-10-15：三份規則的裁決表搬到 `docs/rulings/`（受保護檔）
        if fm.fileExists(atPath: "\(repoRoot)/docs/rulings") {
            try? fm.createDirectory(atPath: tmp + "/docs", withIntermediateDirectories: true)
            try? fm.copyItem(atPath: "\(repoRoot)/docs/rulings", toPath: tmp + "/docs/rulings")
        }
        return body(tmp)
    }

    let consistency = ["marketplace-consistency"]
    // b47（#613，b46 LOW 12）：根名取自被推送的樹。名字裡的終端機控制序列不得原樣印出（`shownFromTree`）；`plugin-roots` 對這種名字不印清單、rc=1
    // （`run-guards.sh` 以空白分開它的輸出，逸出之後也不是原來的目錄）
    let hostileRoot = "plugins/" + "\u{1B}]0;PWNED\u{07}\u{1B}[31mx"
    let plantHostileRoot: (String) -> Bool = { write($0, hostileRoot + "/.claude-plugin/plugin" + ".json", "{\"name\": \"x\", \"version\": \"0.1.0\"}\n") }
    // #767 B：名字含空白、控制字元或 `*`、`?`、`[` 的根，`run-guards.sh` 的 `for root in $plugin_roots` 讀不回來。拒絕條件的每一部分各有一格只靠它自己：
    // 空白三種（半形空格、TAB、全形空格——TAB 不是 `shownFromTree` 逸出的字元，全形空格不是 ASCII），路徑樣式三種，控制字元三種（換行、ESC、
    // DEL 與 C1；`hostileRoot` 裡有 `[`，單靠它證明不了控制字元那一半，#930 第 1 輪 verify 第 2 項）。`shown` 逐字寫出，不由 `shownFromTree` 算
    func plantRoot(_ name: String) -> (String) -> Bool {
        { write($0, "plugins/" + name + "/.claude-plugin/plugin" + ".json", "{\"name\": \"x\", \"version\": \"0.1.0\"}\n") }
    }
    let unreadable: [(what: String, name: String, shown: String)] = [
        ("半形空格", "a b", "a b"), (" TAB", "a\tb", "a\tb"), ("全形空格（U+3000）", "a\u{3000}b", "a\u{3000}b"),
        (" `[`", "a[bc]", "a[bc]"), (" `*`", "a*", "a*"), (" `?`", "a?c", "a?c"),
        ("換行（逸出之後名字不會自己佔一行）", "a\nb", "a\\u{000A}b"), (" ESC（沒有別的特殊字元）", "a\u{1B}b", "a\\u{001B}b"),
        (" DEL 與 U+009B", "a\u{7F}b\u{9B}c", "a\\u{007F}b\\u{009B}c"),
    ]
    let refused: [PluginRootMutation] = unreadable.map { u in
        .init(desc: "plugin 根的名字含\(u.what)（plugin-roots 不印清單、在 stderr 具名拒絕）",
              guardArgv: ["plugin-roots"],
              setup: { _ in true },
              mutate: plantRoot(u.name),
              expect: "plugins/" + u.shown, forbid: ["\u{1B}", "\u{7F}", "\u{9B}"], stdoutEmpty: true)
    }
    let cases: [PluginRootMutation] = refused + [
        .init(desc: "plugin 根的名字含終端機控制序列（plugin-roots 不印清單、具名拒絕）",
              guardArgv: ["plugin-roots"],
              setup: { _ in true },
              mutate: plantHostileRoot,
              expect: "\\u{001B}]0;PWNED", forbid: ["\u{1B}", "\u{07}"], stdoutEmpty: true),
        .init(desc: "plugin 根的名字含終端機控制序列（marketplace-consistency 逸出之後指名）",
              guardArgv: consistency,
              setup: { _ in true },
              mutate: plantHostileRoot,
              expect: "\\u{001B}]0;PWNED", forbid: ["\u{1B}", "\u{07}"]),
        .init(desc: "plugins 根下新增未接線的測試",
              guardArgv: ["trigger-coverage"],
              setup: { _ in true },
              mutate: { writeProbe($0) },
              expect: "probe.sh"),
        .init(desc: "刪除 plugins 根下的受保護測試",
              guardArgv: ["protected-ratchet"],
              setup: { writeProbe($0) && wireProbe($0) && acceptRatchet($0) },
              mutate: { remove($0, probe) },
              expect: probe),
        .init(desc: "守衛 workflow 的觸發路徑拿掉 plugins/**",
              guardArgv: ["trigger-coverage"],
              setup: { writeProbe($0) && wireProbe($0) && acceptRatchet($0) },
              mutate: { replace($0, guardWorkflow, "      - \"plugins/**\"\n", "") },
              expect: "probe.sh"),
        .init(desc: "plugins/foo 有 manifest 但沒列入 marketplace",
              guardArgv: consistency,
              setup: { _ in true },
              mutate: { write($0, "plugins/foo" + "/.claude-plugin/plugin" + ".json",
                              "{\"name\": \"foo\", \"version\": \"0.0.1\"}\n") },
              expect: "plugins/foo"),
        .init(desc: "akashic-discovery 條目的 source 指向不存在的目錄",
              guardArgv: consistency,
              setup: { _ in true },
              mutate: { replace($0, market, "\"./plugins/akashic-discovery\"",
                                "\"./plugins/akashic-discovery-missing\"") },
              expect: "akashic-discovery"),
        .init(desc: "discovery 新增一個沒引用任何規則的 skill",
              guardArgv: ["rule-coverage", disc],
              setup: { _ in true },
              mutate: { write($0, disc + "/skills/probe-skill/SKILL" + ".md",
                              "---\nname: probe-skill\ndescription: probe\n---\n\n沒有引用任何規則。\n") },
              expect: "probe-skill"),
        .init(desc: "條目名稱與 manifest 名稱不一致",
              guardArgv: consistency,
              setup: { _ in true },
              mutate: { replace($0, discManifest, "\"name\": \"akashic-discovery\"",
                                "\"name\": \"akashic-discover\"") },
              expect: "`akashic-discover`"),
        .init(desc: "plugins 下有沒有 manifest 的雜目錄",
              guardArgv: consistency,
              setup: { _ in true },
              mutate: { write($0, "plugins/scratch" + "/notes" + ".txt", "scratch\n") },
              expect: "plugins/scratch"),
        // 失敗模式（design）：讀不到或解析不了 manifest 必須紅，不得當成「沒有 plugin」而綠
        .init(desc: "marketplace manifest 不存在",
              guardArgv: consistency,
              setup: { _ in true },
              mutate: { remove($0, market) },
              expect: "讀不到"),
        .init(desc: "marketplace manifest 不是 JSON",
              guardArgv: consistency,
              setup: { _ in true },
              mutate: { write($0, market, "not json\n") },
              expect: "不是含 `plugins` 陣列的 JSON 物件"),
        .init(desc: "依賴一個 marketplace 裡不存在的 plugin",
              guardArgv: consistency,
              setup: { _ in true },
              mutate: { replace($0, discManifest, "\"dependencies\": [\"akashic-mcp\"]",
                                "\"dependencies\": [\"akashic-mcp\", \"akashic-core\"]") },
              expect: "akashic-core"),
    ]

    guard fm.isExecutableFile(atPath: BIN) else {
        print("✗ \(BIN) 不存在——先 swift build --product akashic-guards"); return 2
    }
    var caught = 0
    // **plugin-roots 的契約本身**（spec 範例）：沒有 manifest 的子目錄不是根。這是 shell 端
    // 與受保護清單共用的輸出，壞掉時紅在別處——所以在這裡釘住，而不是只在實作時跑一次。
    let rootsWant = "plugin\n\(disc)\n"
    let rootsOK = withCopy { root -> GuardSpawn? in
        _ = write(root, "plugins/scratch" + "/notes" + ".txt", "scratch\n")
        return exec([BIN, "plugin-roots"], cwd: root, "沒有 manifest 的雜目錄不是根", .exactOutput(rootsWant))
    }
    if let r = rootsOK, r.status == 0, r.combined == rootsWant {
        print("✓ plugin-roots 只列有 manifest 的根（雜目錄 plugins/scratch 不算）")
    } else {
        print("✗ plugin-roots 的輸出不符 spec 範例：\(pyRepr([rootsOK?.combined ?? "（copy 建不起來）"]))")
        return 1
    }
    // **symlink 規則不重複計數**（spec 情境）：discovery 的 `rules` 指向 `plugin/rules`，
    // 受保護清單裡不得出現經由它的路徑——否則同一條規則是兩個成員，刪一個看不到。
    let viaLink = protectedInventory().data.filter { p in
        pluginRoots().contains { $0 != "plugin" && p.hasPrefix("\($0)/rules/") }
    }
    if viaLink.isEmpty {
        print("✓ 受保護清單沒有經 rules symlink 的路徑（規則以真實路徑計一次）")
    } else {
        print("✗ 受保護清單有經 rules symlink 的路徑：\(pyRepr(viaLink))"); return 1
    }
    for c in cases {
        let label = "\(c.desc)〔\(c.guardArgv.joined(separator: " "))〕"
        // 對照組：只做前置
        guard let ctl = withCopy({ root in
            c.setup(root) ? runGuard(c.guardArgv, in: root, "對照組：" + label, .green) : nil
        }) else {
            print("✗ \(label) → 前置做不出來，這一格無效"); continue
        }
        guard ctl.status == 0 else {
            // 挑缺口行（`·`／`✗` 開頭）而不是前兩行——守衛常先印 `ℹ` 資訊行，那不是紅的原因
            let lines = ctl.combined.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            let gapLines = lines.filter { $0.hasPrefix("·") || $0.hasPrefix("✗") }
            let head = (gapLines.isEmpty ? lines : gapLines).prefix(2).joined(separator: " / ")
            print("✗ \(label) → 對照組不是綠的（rc=\(ctl.status)），這一格證明不了任何事：\(head)")
            continue
        }
        // 突變組：前置＋突變
        var applied = true
        guard let r = withCopy({ root in
            guard c.setup(root) else { return nil }
            applied = c.mutate(root)
            return applied ? runGuard(c.guardArgv, in: root, label, .red) : GuardSpawn(status: 0, stdout: "", stderr: "")
        }) else {
            print("✗ \(label) → 前置做不出來，這一格無效"); continue
        }
        let (rc, out) = (r.status, r.combined)
        if !applied {
            print("✗ \(label) → 突變套不上（目標不存在），未被抓到"); continue
        }
        if let bad = c.forbid.first(where: { out.contains($0) }) {
            print("✗ \(label) → rc=\(rc)，但輸出含不得出現的 \(shownFromTree(bad))")
        } else if c.stdoutEmpty && !r.stdout.isEmpty {
            print("✗ \(label) → rc=\(rc)，但 stdout 不是空的：\(pyRepr([r.stdout]))")
        } else if rc != 0 && out.contains(c.expect) {
            print("✓ \(label) → rc=\(rc)，指名了 \(c.expect)"); caught += 1
        } else if rc != 0 {
            print("✗ \(label) → rc=\(rc)，但沒指名 \(c.expect) ← 紅的原因不是這個突變")
        } else {
            print("✗ \(label) → 守衛是綠的 ← 它看不見這個突變")
        }
    }
    print("\n══ \(caught)/\(cases.count) 個突變被抓到 ══")
    return caught == cases.count ? 0 : 1
}
