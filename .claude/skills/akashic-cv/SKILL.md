---
name: akashic-cv
description: "補完一個 person 的學術 CV——以 ORCID、個人網站找到作品，先建檔並歸戶成「未核對」，再以作品全文核對；聚合來源需顯式指定。"
compatibility: Requires the `akashic` CLI and (for Tier 1) che-zotero-mcp.
---

# /akashic-cv — 補完一個人的學術 CV

輸入一個 person key，依**線索的可信度**逐層找到他的著作、補進 store，再以作品全文核對歸屬。

現在 store 內一個 person 的作品集合是**被動**形成的：某篇 work 先被匯入，再經
`resolve-people` 把作者槽從 `.literal` 換成 `.key`，那個人才「擁有」它。本 skill 是
**主動**的那一半。

## 找作品的順序：三層都是線索

歸屬的依據是**作品自己的全文**（#925，使用者 2026-12-28）。下面三層用來找到作品，找到之後先建檔、先歸戶，狀態是「未核對」。
線索的種類與兩種狀態的寫法只有一份，在 [`source-of-truth-over-consent`](../../../plugin/rules/source-of-truth-over-consent.md) 的〈作者歸屬的兩種狀態〉。

| 層級 | 來源 | 線索標籤 | 找到之後 |
|---|---|---|---|
| 1 | **ORCID** 裡由本人登錄的條目（那一筆 `source` 的 `source-orcid.path` 等於他的 iD） | `orcid-self` | 指名得到作者位的歸戶，標「未核對」 |
| 2 | **個人網站**、CV、publication list | `cv` | 指名得到作者位的歸戶，標「未核對」 |
| 3 | OpenAlex 這類聚合來源 | `openalex` | 預設不採用；要用須 `--allow-tier3`，而且那一篇要符合線索種類表寫的指名條件 |

這三層是**取得的順序**，不是可信度的排序；線索的種類、先後與什麼時候算指名，只看規則的〈線索的種類〉。使用者給的系所著作表照 Tier 2 做，標籤用 `department`。
清單以外的來源（例如 Scopus）與廠商灌進 ORCID 的條目，只能用來找到作品。找到之後要另有清單裡的線索指名他，才歸戶。

寫入前仍有一次**批次確認**，**不逐筆問**：Tier 1／2 是本人給的清單，逐筆的疑問留給之後的全文核對，不在這裡問使用者。

## 四個設計決定（#64 列為待確認的那四項）

1. **skill 住在本 repo 的 `.claude/skills/`**，不做成跨 repo plugin。它吃 store 的
   citekey 慣例、`akashic` 的旗標語意、`.literal`/`.key` 的作者槽模型——這些全都
   住在這裡。跨 repo 重用目前沒有第二個消費者。
2. **個人網站以「貼文字」為主要路徑**，URL 為次。貼 publication list 純文字免掉
   爬蟲與版面適配，而反查 DOI 的那一步（`resolve_references`）本來就吃 reference
   metadata、不吃 HTML。給 URL 時先抓下來、把抽出的清單**顯示給人看過**再往下走。
3. **批次確認，不逐筆**（理由見上）。
4. **不必經 Zotero。** ORCID/CrossRef → Akashic 直達。把 Zotero 設成必經會讓
   store 的完整性取決於一個 GUI app 的 library 狀態，還多一次有損來回。要進
   Zotero 是另一個獨立動作。

## 流程

### 0. 確認人與現況

```bash
akashic person <person-key>                  # 這個人現在庫內有幾篇（著作由反向邊算出）
```

（不要用 `akashic query --author` 算篇數：它吃 person key 完全命中，或姓名子字串（已歸戶作者比對 person 的所有名字，未歸戶作者比對 literal），名字或 literal 含同一串字的別人也會算進來。
`resolve-people` 的旗標叫 `--person`，與 `query --author` 不同名。）

沒有 `orcid` 欄就先問使用者，或從 person 的 `profile.contacts` 找 homepage。
**不要用姓名去猜 ORCID iD**——那正是階序要避免的 disambiguation。

### 1. Tier 1：ORCID

用 che-zotero-mcp：

```
mcp__plugin_che-zotero-mcp_zotero__orcid_get_publications(orcid_id: "0000-0003-...")
```

逐筆核對那一筆是不是本人登錄的：比 `source-orcid.path` 與他的 iD，不比顯示名稱。這個工具不回報 `source` 時，
改讀 ORCID 公開 API 的 `/works`（取法見 [`akashic-verify-person`](../../../plugin/skills/akashic-verify-person/SKILL.md)）。第三方登錄的條目照上面第 3 層下面那一段處理。

拿到的每筆盡量帶 DOI。缺 DOI 的用 `resolve_references` 反查（CrossRef + OpenAlex +
PubMed）；**反查只用來補 DOI／metadata，不用來擴充清單**。ORCID 的清單也不完整（系統性缺近期），所以之後還有 Tier 2。

### 2. Tier 2：個人網站 / CV

請使用者貼 publication list（或給 URL，抓下來後把抽出的清單顯示給他看）。逐筆過
`resolve_references` 補 DOI。

### 3. 併集、去重、轉成 TSV

以 **DOI** 為主鍵去重；無 DOI 者用 `title + year` 正規化後比對。與 store 既有記錄
比對（`akashic query`），**已存在的不重建**。

把新的那些寫成 `import-wos` 吃的 tab-delimited 形狀（欄位對照見
`Sources/AkashicWoSImport/WoSImport.swift`）。

### 4. 匯入 + 歸戶

```bash
akashic import-wos /path/to/cv.tsv --dry-run    # 先看會做什麼
akashic import-wos /path/to/cv.tsv              # 作者一律先進 .literal
akashic tag <citekey> --add clue:<種類>:<person-key>    # 每一篇先記下找到它的線索
akashic resolve-people --person <person-key>    # 列出候選，不寫
akashic resolve-people --person <person-key> --citekey <citekey> --citekey <citekey> --tier exact --apply
```

**`--citekey` 把寫入限在這一批有線索的作品，一篇一個。** 只用 `--person` 會把同名、沒有線索的舊作品一起帶進來（2026-12-28 實測）。
先不加 `--apply` 跑一次，列出的作者槽要剛好是這一批線索指名的那些；`exact` 以外的提名層，以及工具另外列出、沒有帶走的，逐筆看過，以 MCP 的 `apply` 加三段 id 送（CLI 的 `--apply` 不收 id）。

**先加標籤、再歸戶**：中途停下時，留下的是有線索而還沒歸戶的，重跑接得上；反過來會留下不知道憑什麼歸戶的。這時的歸屬是「未核對」。

拿得到全文的，之後交給 [`akashic-verify-person`](../../../plugin/skills/akashic-verify-person/SKILL.md) 核對；那裡的判定另外乾跑、另外確認，不算在這一次的批次確認裡。拿不到的留在「未核對」，列進收尾報告。

某篇的作者槽一個都沒命中，或命中的是歧義列 → **報出來，不要猜**：線索標籤留著，作者位留姓名文字，照規則的〈每一種情況怎麼寫〉。
不為了這一篇去補 person 的 `names`：它是全庫共用的，會連別的作品一起改變。

### 5. 收尾

```bash
akashic doctor
akashic validate
```

`import-wos` 成功後會自己重建 index。

## 鐵律

- **Tier 3 不預設採用。** OpenAlex 的歸戶是演算法產物；把它當權威會把錯誤歸屬寫進
  一個宣稱「本人維護」的 CV 裡，而且事後分不出哪筆是哪一層來的。
- **寫入前一次批次確認。** 顯示「新增 N 篇、歸戶 M 個作者槽（未核對）、已存在 K 篇不動」再動手。
- **已存在的 work 不重建**，只換作者槽。重建會洗掉人工補過的欄位（`import-wos`
  的 conflict 邏輯已經是這個立場）。
- **來源要留痕。** 哪一層抓到的記在 work 的 source 欄位，事後可稽核。
- **不要用姓名猜 ORCID iD。**

## 已知限制

- Tier 2 目前**沒有自動爬蟲**：給 URL 時是「抓下來 + 人看過」，不是無人值守。個人
  網站的版面沒有共通結構，自動抽取的錯誤會安靜地變成 CV 內容。
- 去重靠 DOI 與 `title+year`。同一篇的 preprint 與 journal 版**會被當成兩筆**——
  那在書目上本來就是兩個記錄，但如果想合併，目前得手動。
- 沒有針對 77 人的批次模式。逐人跑；批次要先解決「一次確認 77 個人的寫入」該長
  什麼樣，那是另一個設計問題。
