# #752（一部分）：五支曾擋住推送的效能上限改量 CPU 時間

線性度測試原本拿牆上時鐘比寫死的秒數。pre-push 的全套測試與別的工作共用一台機器，負載高時牆鐘會把排隊等 CPU 的時間算進去：演算法沒有變慢，測試卻失敗，推送被擋。2026-12-25 推送 #910–#919 的整合分支時就被擋了兩次。使用者同日同意在整合分支先修曾經擋住推送的五支。

## 改了什麼

- `Sources/AkashicTestGuard/CPUTime.swift`（新檔）：`threadCPUSeconds` 量這條執行緒的 CPU 時間（從 `FulltextB43Tests` 搬來，原本那份刪掉），`childCPUSeconds` 量 `body` 期間結束的子行程的 CPU 時間。兩個不能互換。
- 改用 `threadCPUSeconds`：`NameClassificationB37Tests.testOrphanScanIsLinear`、`NameClassificationR2Tests.testRemovingANameWithAThousandsLongHistoryIsLinear`、`VenueMergeNameAbsorptionTests.testAbsorbingThousandsOfDistinctNamesStaysFast`、`SanitizationBoundaryTests.testErrorTextWorkIsLinearInTheInput`。
- 改用 `childCPUSeconds`：`ReferencesExtractTests.testLongDigitRunInTheLastEntryIsFast`。它的工作在 `akashic` 子行程裡，量這條執行緒會得到接近 0 的數字，測試恆綠；另加一條「量到的要大於 0」。
- `CPUTimeTests`（新檔）：子行程睡著不算、真的在算才算，而且子行程的運算不會出現在這條執行緒上。
- 秒數與縮放比的上限都沒有改。

## 驗證（2026-12-25，debug 建置）

正常版本在 load average 約 300–950 時五支全過。`testAbsorbingThousandsOfDistinctNamesStaysFast` 整支牆鐘 6.4 秒，量到的 CPU 時間 0.14 秒。

把受測的程式暫時改回寫慢的版本，五支都失敗，之後還原：

| 測試 | 寫慢的版本 | 量到 | 上限 |
|---|---|---:|---:|
| `testOrphanScanIsLinear` | 以陣列的 `contains` 去重 | 10.7 秒 | 2 秒 |
| `testRemovingANameWithAThousandsLongHistoryIsLinear` | 每一對重算 `byteExactKey` | 14.2 秒 | 5 秒 |
| `testAbsorbingThousandsOfDistinctNamesStaysFast` | 每個候選重掃倖存者的前 1,000 段 | 11.4 秒 | 2 秒 |
| `testErrorTextWorkIsLinearInTheInput` | 每 2,048 個 scalar 從頭數一次 | ×13.2 | ×8 |
| `testLongDigitRunInTheLastEntryIsFast` | 拿掉長度檢查、結尾看 40,000 字 | 90.1 秒 | 3 秒 |

最後一支有兩道保護：只放寬結尾那一道時 CLI 仍然只花 0.1 秒、測試照樣通過，兩道都拿掉才變慢。

## 沒有做的

- 同一類的其他測試（十幾支）與等子行程的期限（B 類）留在 #752。
- Linux 上的 `RUSAGE_CHILDREN` 那一支沒有建置過。
