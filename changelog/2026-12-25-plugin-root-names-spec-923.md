# #923：規格寫明 `plugin-roots` 會拒絕哪些根名

`openspec/specs/plugin-root-guard-coverage/spec.md` 原本只寫 `akashic-guards plugin-roots` 印出每一個根、以 0 結束。根名含空白、控制字元、`*`、`?`、`[` 時它會拒絕（#613 b47 起擋空白與控制字元，#767 補 `*`、`?`、`[`），規格沒有寫。這一份只改規格的敘述，守衛的行為是 #767 的 PR 改的。直接改主規格，沒有走 Spectra change。

## 改了什麼

- 〈Single source of plugin roots〉：寫明哪些根名會被拒絕（空白是 Unicode 的 `White_Space` 全部，控制字元是類別 Cc），以及拒絕時 stdout 是空的、名字經逸出寫到 stderr、以非零結束。理由有三個：`run-guards.sh` 未加引號的迴圈、受保護清單拿根名組樣式、控制字元不能送到終端機而逸出過的名字不再是目錄名。方向控制與零寬字元不拒絕，也寫明。
- 同一條原有的 Scenario 加上條件，另加一個拒絕的 Scenario 與 `plugins/a[bc]` 的 Example。
- 〈Rule coverage runs per plugin root〉：`plugin-roots` 以非零結束、或沒有印出任何根時，守衛入口要停下。`run-guards.sh` 本來就這樣做。
- 〈Mutation proof that new roots are seen〉：表格補上根名的四列，與 `plugin-roots-mutations` 的格子一一對應。

## 驗證

`plugin-roots-mutations` 的每一種根名各有一格，條件拿掉任何一種都會紅。PR 的第 1 輪驗證報告列了 14 項要修的地方，規格的部分改在這裡，守衛程式的部分改在 #767 的 PR。
