# 2026-12-30 #800 IDD 本機設定的建立方式寫進 README，並附範本

`.claude/.idd/local.json` 自 #797 起不進版控，每個 clone 要自己建，而內容與做法只寫在 #797 的留言裡。

## 改了什麼（位置由使用者 2026-12-25 裁決：README 的建置章節）

- 新增受追蹤的範本 `.claude/.idd/local.json.example`，內容與 #797 記錄的相同。
- `README.md` 的 `## Build & Test` 加一節〈IDD 的本機設定〉：用途、建立指令、各欄位的意思，以及權限、linked worktree、更新、切到舊 commit
  四件要知道的事。完整內容只放範本，README 不抄第二份。
- `.gitignore` 的註解改指向這兩處。

四件事都在暫存 repo 重測過（IDD 7.1.0 的 `idd-ci-gate.sh status`）。`ci.command` 這次沒有跑：撰寫的環境沒有 Swift toolchain；
它與 #797 在 2026-11-11 通過閘門的那一份逐字相同。

2026-11-16 曾有同一件事的兩個 commit（`a76a375b`、`ecf73485`）只留在一台機器上、沒有推送；這一份取代它們。
