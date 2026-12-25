// `output-escape-mutations`：守衛印出取自樹的字時，終端機控制字元真的被逸出了嗎？（#767 A）
//
// **為什麼有這支**：#613 b47 把六支守衛接到 `shownFromTree`，b48 verify 用真 binary 重現了沒涵蓋的路徑：`workflow-run-scripts` 的 workflow 檔名與
// `run:` 裡的腳本路徑、`measured-numbers-audit` 的規則檔路徑與它引的那一行、`network-confinement` 讀不到檔的那條分支、`decision-matrix-drift` 的表列、
// `parity-table-drift` 的表外名字、`backlink-field-ratchet` 的宣告型別，都把 ESC／BEL 原樣印到終端機與 agent 讀到的輸出裡。#767 起 `main.swift` 的 `print` 與
// `writeStderrShown` 是預設的兩個出口（都經逸出），另外五處直接寫 `FileHandle` 的各自先逸出（清單在 `main.swift` 那兩個函式的說明裡）。
// 這支在副本裡對上面六支各種一個敵意的名字或內容，證明它們印出來的是逸出過的字。
//
// **每一格三個條件**：rc≠0（種下的東西讓守衛紅，紅才會印出它）、輸出含逸出過的標記（`\u{001B}`：守衛確實印了那一段，而且經過逸出）、
// 輸出不含原樣的 ESC 與 BEL。第二個條件擋的是「沒印出那一段，所以也沒有 ESC」這種空的綠。
//
// **路徑一律用拼接產生**：種下的檔只存在於副本（`trigger-coverage` 會把守衛原始碼裡帶副檔名、指向不存在的檔的字面路徑判為缺口）。
// 改的既有檔都是受保護檔（`CLAUDE.md`、`Sources/AkashicCore/Models.swift`、`Sources/akashic/CreateEntryCommand.swift`）：被改名或內容變了時
// 這一格套不上、記為無效而紅，不會安靜地少一格。
//
// **本 harness 不是這六支的負控**（#767 verify 第 1 項）：每支只有一格，驗的是印出的字有沒有逸出，不是守衛抓不抓得到問題。它在執行時以
// `declareOutputCheck` 宣告（紀錄裡 `kind: output-only`），`migrated-guard-control` 不把它算成它們的負控。它們的負控是各自原有的 harness：
// `workflow-run-scripts`、`measured-numbers-audit`、`parity-table-drift`、`backlink-field-ratchet` 在 `audit-guards-mutations`，
// `network-confinement` 在 `network-confinement-mutations`，`decision-matrix-drift` 在 `decision-matrix-mutations`。那些被拿掉時照樣報缺負控。

import Foundation

private struct EscapeCell {
    let guardName: String
    let desc: String
    /// 在副本裡種下敵意的名字或內容；套不上時回 false（該格無效）
    let plant: (String) -> Bool
}

func outputEscapeMutations() -> Int32 {
    let guards = ["workflow-run-scripts", "measured-numbers-audit", "network-confinement", "decision-matrix-drift",
                  "parity-table-drift", "backlink-field-ratchet"]
    declareOutputCheck(for: guards)
    let fm = FileManager.default
    let BIN = "\(repoRoot)/.build/debug/akashic-guards"
    guard fm.isExecutableFile(atPath: BIN) else {
        print("✗ \(BIN) 不存在，先 swift build --product akashic-guards"); return 2
    }
    let esc = "\u{1B}", bel = "\u{07}"
    let hostile = "esc" + esc + "]0;PWNED" + bel + esc + "[31m"

    func write(_ root: String, _ rel: String, _ data: Data) -> Bool {
        let path = root + "/" + rel
        guard (try? fm.createDirectory(atPath: dirOf(path), withIntermediateDirectories: true)) != nil else { return false }
        return fm.createFile(atPath: path, contents: data)
    }
    func replace(_ root: String, _ rel: String, _ old: String, _ new: String) -> Bool {
        let path = root + "/" + rel
        guard let t = try? String(contentsOfFile: path, encoding: .utf8), let r = t.range(of: old) else { return false }
        return (try? t.replacingCharacters(in: r, with: new).write(toFile: path, atomically: true, encoding: .utf8)) != nil
    }

    let cells: [EscapeCell] = [
        .init(guardName: "workflow-run-scripts", desc: "workflow 檔名與 `run:` 裡的腳本路徑", plant: {
            write($0, ".github/workflows/" + hostile + ".yml",
                  Data("on: push\njobs:\n  x:\n    runs-on: macos-15\n    steps:\n      - run: bash scripts/missing-\(hostile).sh\n".utf8))
        }),
        .init(guardName: "measured-numbers-audit", desc: "規則檔路徑與它引的那一行", plant: {
            write($0, ".claude/rules/" + hostile + ".md", Data("# x\n\n這裡實測 777 筆\(hostile)。\n".utf8))
        }),
        .init(guardName: "network-confinement", desc: "讀不到檔的那條分支（檔名）", plant: {
            write($0, "Sources/AkashicCore/" + hostile + ".swift", Data([0xFF, 0xFE, 0x0A]))
        }),
        .init(guardName: "decision-matrix-drift", desc: "決策矩陣的表列", plant: {
            replace($0, "CLAUDE.md", "| 正常 `git push` | 不跑 | 未設定 |", "| 正常 `git push`\(hostile) | 不跑 | 未設定 |")
        }),
        .init(guardName: "parity-table-drift", desc: "CLI 子命令的名字（規則檔裡沒有它）", plant: {
            replace($0, "Sources/akashic/CreateEntryCommand" + ".swift", "commandName: \"create-entry\"", "commandName: \"create-entry\(hostile)\"")
        }),
        .init(guardName: "backlink-field-ratchet", desc: "邊欄位的宣告型別", plant: {
            replace($0, "Sources/AkashicCore/Models" + ".swift", "    public var authors: [Author]\n", "    public var authors: [Author]\(hostile)\n")
        }),
    ]

    /// 副本：六支守衛會讀到的子樹。複製不起來回 nil。
    func withCopy(_ body: (String) -> (Int32, String)?) -> (Int32, String)? {
        let tmp = NSTemporaryDirectory() + "output-escape-mut-" + UUID().uuidString
        defer { try? fm.removeItem(atPath: tmp) }
        for rel in ["Sources", ".github", ".githooks", ".claude/rules", "plugin/rules", "docs/rulings", "CLAUDE.md", zeroInstanceMeasurementsPath]
        where fm.fileExists(atPath: "\(repoRoot)/\(rel)") {
            guard (try? fm.createDirectory(atPath: dirOf(tmp + "/" + rel), withIntermediateDirectories: true)) != nil,
                  (try? fm.copyItem(atPath: "\(repoRoot)/\(rel)", toPath: tmp + "/" + rel)) != nil else { return nil }
        }
        return body(tmp)
    }

    var passed = 0
    for c in cells {
        let label = "\(c.guardName)：\(c.desc)"
        var planted = false
        guard let (rc, out) = withCopy({ root -> (Int32, String)? in
            planted = c.plant(root)
            guard planted else { return nil }
            let r = runGuardProcess([BIN, c.guardName], cwd: root, mergeOutput: true, label: label, expect: .red)
            return (r.status, r.combined)
        }) else {
            print("✗ \(label) → " + (planted ? "副本建不起來" : "種不下去（目標檔或那一行不在）") + "，這一格無效"); continue
        }
        let raw = out.contains(esc) || out.contains(bel)
        let shown = out.contains("\\u{001B}")
        if rc != 0, shown, !raw {
            print("✓ \(label) → rc=\(rc)，印出的是逸出過的字（含 \\u{001B}、沒有原樣的 ESC／BEL）"); passed += 1
        } else if rc == 0 {
            print("✗ \(label) → 守衛是綠的 ← 種下的東西沒讓它紅，這一格證明不了逸出")
        } else if raw {
            print("✗ \(label) → rc=\(rc)，輸出裡有原樣的 ESC 或 BEL ← 這條路徑沒經過逸出")
        } else {
            print("✗ \(label) → rc=\(rc)，輸出裡沒有逸出過的標記 ← 它沒印出種下的那一段，這一格證明不了逸出")
        }
    }
    print("\n══ \(passed)/\(cells.count) 支守衛印出取自樹的字時經過逸出 ══")
    return passed == cells.count ? 0 : 1
}
