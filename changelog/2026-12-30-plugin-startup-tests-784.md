# 改到 plugin 啟動程式時，CI 跑它的測試（#784）

- **問題**：`ci.yml` 跑全套測試，但只在 push 到 main 時觸發，而且 `paths-ignore` 排除 `plugin/**`；`census-parity.yml` 會被 `plugin/**` 觸發，
  但只跑守衛。只改 `plugin/hooks/check-cli.sh` 或 `plugin/bin/akashic-mcp-wrapper.sh` 的 PR 沒有測試證據。
- **裁決**（使用者 2026-12-25）：改到外掛啟動檢查程式時，CI 跑它的測試。
- **做法**：新增 `.github/workflows/plugin-startup-tests.yml`，PR 與 push 到 main 時，改到下列檔案才觸發：
  `plugin/hooks/**`、`plugin/bin/**`、`plugin/skills/akashic-fetch-fulltext/SKILL.md`（`CheckCLIHookTests` 讀它的第 0 步）、`scripts/stamp-version.sh`、
  `Sources/akashic/BuildVersion.swift`、三個測試檔與它們用的 `CLITestHarness.swift`、workflow 自己。
  它跑 `CheckCLIHookTests`、`StampVersionTests`（其中一支比對 hook 與建置戳記腳本的路徑清單）、`WrapperDownloadTests`，
  再逐個確認三組真的執行過（篩選式對不到測試時 `swift test` 仍以 0 結束）。
- **沒選的做法**：在 `census-parity.yml` 加一個步驟。那一份的 `paths` 含 `Sources/**`，每次都要多建測試；要避免就得在步驟裡自己比對改動的檔案。
- **代價**：改到上列檔案的 PR 與 push 多一個 macOS job（10× 計費；2026-12-29 `ci.yml` 的紀錄裡三組測試約 5 分鐘、26 秒、2 秒，另加建置）。改 `plugin/` 其他檔案不會觸發。
- **沒有涵蓋**：觸發清單與測試實際讀的檔案之間沒有守衛比對；測試新讀了別的檔時要手動加進 `paths`。
  `CheckCLIHookTests` 另比對 CLI 的契約常數（`Sources/AkashicSkillTools/FulltextFetch.swift`），只改那個檔不會觸發這一份，由 pre-push 與 `ci.yml` 擋：
  那個檔常改，列進去每次都多一個 job。
- **驗證**：寫這一筆時在沒有 Swift toolchain 的環境，workflow 沒有跑過；第一次執行是它自己的 PR。
