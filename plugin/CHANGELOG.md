# Changelog

## #924 — `akashic-mcp` wrapper 搬移失敗時不寫新版本號（2026-12-25）：plugin 殼 0.13.29 → 0.13.30

0.13.30 是十張 PR 合在一起的一版：#910 到 #913、#916 到 #919、#931、#932。從這一節到〈2026-12-02、12-04、12-05 的實測〉那一節都屬於它，版號都是 0.13.29 → 0.13.30（`akashic-discovery` 是 0.2.21 → 0.2.22），版號表只有合併之後的一列。這十張原本各自取 0.13.27 或 0.13.28（`akashic-discovery` 0.2.21 或 0.2.22），那幾個號都沒有以這些內容發布過；0.13.27 到 0.13.29 發布的是下面 #944、#760、#925 三節。所以各節審查紀錄裡的「0.13.27 當時還沒發布」說的是這十張當時自己取的號。

binary 與契約版本不變，不需要重建 CLI。只改 `bin/akashic-mcp-wrapper.sh`（加上 repo 裡的測試）。

- 下載與核對都通過之後，設執行權限與搬進 `~/bin` 都成功，才寫版本檔、才印 `installed`。先前不看搬移的結果：搬移失敗而版本檔寫得進去時，版本檔記成新版、binary 還是舊的，之後每次啟動都不再重試。現在失敗時版本檔不動、下次啟動重試（#630 的語意）：有現成的 binary 就沿用，沒有就以結束碼 1 停下，stderr 說出是設定執行權限或搬移失敗。`~/bin/akashic-mcp` 是目錄時也算失敗（`mv` 會把檔搬進去而回成功）。

## #910 到 #913、#916 到 #919、#931、#932 — 合在一起之後的獨立審查（2026-12-30）：plugin 殼 0.13.29 → 0.13.30，契約版本不變（14）；`akashic-discovery` 0.2.21 → 0.2.22

十張合在一起、併入 `main` 之後，再由沒有參與實作的審查逐張讀過一次，每一條都由第二個審查試著反駁過。沒有找到擋合併的問題；下面是改掉的（多數是同一件事兩處寫得不一樣）。沒有改 `akashic` CLI。

- `bin/akashic-mcp-wrapper.sh`（#924）：`~/bin/akashic-mcp` 是目錄時，另外三處（要不要下載、核對不過、下載失敗）先前只看 `-x`，而 `-x` 對目錄也成立，於是說「沿用現有的 binary」、再執行一個目錄。現在四處都連 `-f` 一起看，以結束碼 1 停下、說出原因。
- `hooks/check-cli.sh`（#790）：「換了 git 就會比」那一句收窄，`--filter=tree:0` 的 clone 換了 git 仍可能比不出來；檔頭補上 git 卡住時會留下的程序。
- `akashic-bootstrap`：`create_entry` 不是「已在庫就拒寫」，它會另建一筆（`SKILL.md` 與 `references/writing-to-the-store.md` 兩處）；第 1 步補上只有 DOI 時怎麼查、只有 MCP 時怎麼比對標題（先前寫「做不到」）；第 4 步的範本照 #925 改成「未核對」並帶線索標籤；第 5 步補上 `authorize-names` 留下 `歧異記錄` 的人怎麼補完。
- `akashic-bootstrap` 的 `references/work-sources.md`：開頭不再說 `crossref-match` 自己直連（它不連網）；「書沒有 DOI」改成不一定有；正式版的查重改成 DOI 與標題都查，與第 1 步相同。
- `references/web-access.md`（#769、#849）：「上一頁的分頁留著」的四種情形分開寫，落地主機不合、不是對的那一頁時批次接著做，讀不到、讀回是空的先停下回報；等人驗證還沒完成的分頁請使用者先不要關；兩處還寫「兩種網址」的句子照現在的三種改寫。`akashic-venue-works` 的 `references/site-access.md` 與 `references/journal-toc.md`、`akashic-verify-venue` 跟著改。
- `akashic-venue-works` 的 `references/site-access.md`：一段不是規則第 5 條容許寫法的字刪去、留短註（#925 那一版寫進來的）。
- `akashic-fetch-fulltext` 的 `references/publishers.md`：記號不在時的鎖法改成 #772 之後的樣子（視窗 id），別的 profile 的視窗開著不影響；規則表的 Taylor & Francis、SAGE 兩列指到〈2026-12-02 的實測〉；SAGE 那一篇的看法還給 #845；反方向的例子換成量到過的（`10.1093` 與 `10.1111`）；#895 的紀錄註明 `SKILL.md` 已經改好。
- `akashic-promote-literals`：歧義的出口建了第三個人之後，也指到對外名字那一步。`akashic-work-references`：citekey 多出字母時先逐一核對，是同一篇才回報為重複。
- `rules/site-knowledge-goes-back-into-the-plugin.md`：「哪些寫法有測試擋」照實寫（`akashic-discovery` 0.2.22 的殼因此也變了）。
- 測試：`WrapperDownloadTests` 加一支（目錄的三條路）；`CheckCLIHookTests` 的 partial clone 那一支加上 `--filter=blob:none` 的 clone，確認真的比出落後，停住探測的那個輔助函式改成確認停成功、CLI 還活著；`WebAccessKeepsTabsOpenTests` 釘住上面分開寫的四種情形與兩個例外。

## #714 — `akashic-mcp` wrapper 下載後先核對 SHA-256（2026-12-24）：plugin 殼 0.13.29 → 0.13.30

binary 與契約版本不變，不需要重建 CLI。只改 `bin/akashic-mcp-wrapper.sh`（加上 repo 裡的測試）。

- 下載到的 `akashic-mcp` 在放進 `~/bin` 之前，先比它的 SHA-256 與同一個 tag 公布的 `akashic-mcp.sha256`（`scripts/release-signed.sh` 第 4 步產出、第 6 步上傳的那個檔；digest 先試 `gh release download`，不行再 curl 公開的 release 網址）。讀不到 digest、digest 不是 64 位十六進位、算不出 SHA-256（PATH 上沒有 `shasum` 也沒有 `sha256sum`，或有而執行失敗；`shasum` 算不出來時改試 `sha256sum`，訊息分得出是哪一種）或不符時都不裝：有現成的 binary 就沿用、版本檔不動、下次啟動重試（#630 的語意），沒有就以結束碼 1 停下；stderr 說出是哪一種。
- 它擋的是傳輸途中的損壞、下載不完整、拿錯 asset；digest 與 binary 來自同一個 release 頁，擋不住能改那個 release 的人。#714 的第 2 項（`codesign --verify` 與 Team ID）這一次沒有做，#714 留著。

## #790、#792、#818 — SessionStart 檢查：partial clone 遇到舊 git 不讀歷史、包裝腳本不當 install 的目的、契約探測逾時與標記（2026-12-24）：plugin 殼 0.13.29 → 0.13.30

binary 與契約版本不變（14），不需要重建 CLI。只改 `hooks/check-cli.sh`（加上 repo 裡的測試、規格與 README 的一句）。

- #790：原始碼目錄是 partial clone（`extensions.partialClone`，或某個 `remote.<名字>.promisor` 是 true，或設了某個 `remote.<名字>.partialclonefilter`）時，先在 hook 自己的私有暫存目錄裡實測 PATH 上的 git 理不理 `GIT_NO_LAZY_FETCH`：建一個 promisor 遠端是本機 bare repo、`uploadpack` 換成只留標記的命令的空 repo，帶著這個變數讀一個不存在的物件，看標記有沒有出現（不連網，約 4 秒上限）。不理、或測不出來時不讀歷史、說出原因，不比落後也不比檔案時間。不看版號：這個變數與 `--no-lazy-fetch` 都是 v2.45.0 才有，但修補 CVE-2024-32465 的安全更新版（v2.39.4、v2.39.5、v2.43.4、v2.44.1 等）認得這個變數而沒有那個選項，以選項判斷會把它們也擋掉。一般的 clone 不做這個測試，也不受影響。
- #792：CLI 以 `#!` 開頭（包裝腳本）而需要重建時，不印 `install` 的目的路徑，改說它是一支腳本、新的 binary 要裝到腳本呼叫的位置。
- #818 第 1 項：契約探測逾時（124）時說沒有回應 `fulltext contract`、沒有比對契約，不再說「讀不到契約」、不要求重建。
- #818 第 3 項：兩則「建不出暫存目錄」訊息裡的 `TMPDIR` 只印前 200 位元組，可印的 ASCII 以外（與反斜線）一律寫成 `\xHH`。`HOME` 與 `AKASHIC_SOURCE_DIR` 沒有改。
- #818 第 5 項：逾時標記改名 `tmo`（原名 `timeout`），不比輸出檔 `out` 長：`out` 建得出來，標記就建得出來。
- #818 第 6 項：判斷標記在不在時，dangling symlink 也算（與計時器的 `mkdir` 同一個定義），計時器收掉 CLI 的那一次報成逾時，不是結束碼 137。
- #818 的第 2、4、7 到第 12 項不在這一次。
- PR #918 第 1 輪 verify：實測的暫存目錄在 TMPDIR 是相對路徑時先轉成絕對路徑（否則不理變數的 git 會被讀成「理」）；只設 `partialclonefilter` 的 checkout 也算 partial clone；「怎樣就會比」那一句照原因分，只有實測不理時才叫人換 git；hook 檔頭的等待上限與留下的暫存目錄、`shown_tmpdir` 的用處（三處）照實寫；repo 的 `swift-is-the-implementation-language` 規則（在 repo 裡，安裝的 plugin 讀不到）例外 1 的清單補上這個判斷。測試：`testTheTMPDIRInTheMessagesIsCutAndShowsOnlyPrintableASCII` 真的建出的目錄改成一段（四段在 macOS 上超過 PATH_MAX 1,024，那一支在 macOS 必紅），並斷言不到 1,024 位元組；契約逾時那一支的反面清單補上每種重建提示都有的兩段；新加只設 filter 與相對 TMPDIR 兩支。契約逾時與第 5、6 項的三支要等 hook 的計時器，每次全套測試多約 20 秒（#818 第 10 項在說這件事，這一次沒有處理）。

## #769、#871 — web-access.md 的區塊不再關分頁；2026-12-06 書目建檔的站別紀錄（2026-12-24）：plugin 殼 0.13.29 → 0.13.30，契約版本不變（14）

兩張 issue 改到同一個檔（`akashic-bootstrap` 的 `references/web-access.md`），合成一個變更。**沒有改 `akashic` CLI**。#871 多半是紀錄，但 OpenLibrary 的兩個端點寫進 `work-sources.md` 之後，照 `web-access.md`〈開哪個網址〉第 1 種就是可以開的端點，只因〈插值前先驗形狀〉沒有 ISBN 的一列，現在仍會先停下來問；其餘各項的判法沒有改。

- **#769**：`web-access.md`〈其他〉的「用完的分頁」拿掉以 `close` 關分頁的區塊，改成不關、一批做完回報時把自己開的分頁（profile 與網址結尾的碼；鎖對不到時列開的原始網址）列給使用者，讀不到或落地主機不合的列在最前面。理由：`close` 先切到鎖對到的分頁、再關「第 N 個視窗目前的分頁」（safari-browser#348，讀原始碼得知、沒有實跑），使用者在兩步之間換了分頁或視窗，關掉的是使用者的分頁；做法照 `akashic fulltext fetch` 自 #768 起的。同一個檔裡 REJECT 與讀取以 4 結束時「關掉這個分頁」的四處一起改。`akashic-venue-works` 的 `references/site-access.md` 通用紀律第 4 條、`akashic-verify-venue` 的 `SKILL.md` 兩處（它照這個區塊關分頁）改成不關、列給使用者；`akashic-bootstrap` 與 `akashic-venue-works` 的 `SKILL.md` 各加一句說明。safari-browser#348 關了之後要不要改回來，到時另外決定。
- **#871**：`work-sources.md` 依來源或主題分節，各帶日期（2026-12-06）寫進 issue 的七列：〈Crossref — 書目的主力〉底下加〈`select` 與書的 `edition-number`〉（`select` 帶 `edition-number` 回 400、不帶回 200、書的 `edition-number` 是 null）；〈補回缺的 DOI〉底下加〈書：OpenLibrary 的端點與版次〉（兩個端點寫成範本；寫進本檔之後是〈開哪個網址〉第 1 種可以開的端點，擋住的只剩〈插值前先驗形狀〉沒有 ISBN 的一列，照那一節先停下來問；書的版次這一批只在出版商頁讀到）與〈Crossref 沒有記錄時讀頁面：JMLR、JSTOR〉（JMLR 論文頁的刊名只在 `citation_*` meta、JSTOR 的 `/stable/<id>`）；〈反向驗證（寫入前必做）〉加一段建檔依據存成 source、沒有用 `--add-source` 連（連了會讓 fetch-fulltext 以為已有副本，是 #871 的回報這樣推斷，沒有查）。決策表的 ISBN 那一列指到書那一小節。`web-access.md` 的〈中止條款〉與〈讀頁面文字用的運算式與檢查〉各記一句。
- 測試：`Tests/AkashicCLITests/WebAccessKeepsTabsOpenTests.swift`（原本五支，verify 第 1 輪之後八支、合併前的審查之後十支）、`Tests/AkashicCLITests/BootstrapSiteRecords871Tests.swift`（原本五支，verify 之後六支）。
- 沒有做的：#871 第 1 項（中止條款要不要分出 API 自己的驗證失敗）、第 4 項（要不要多一個讀 `citation_*` meta 的固定運算式）、第 5 項（建檔依據的 source 不要用 `--add-source` 連要不要寫進 SKILL）都由維護者決定，只記了事實；ISBN 的形狀檢查沒有加。repo 規則 `.claude/rules/web-access-via-safari-browser.md`（plugin 安裝處讀不到）裡講到 web-access.md 的區塊「包括關分頁」的那一句沒有動（PR #917 verify 之後改了，見下一點）。
- PR #917 verify 第 1 輪（2026-12-24）的第 1 到 6 列，同一個版號（0.13.27 當時還沒發布，版號表那一列的摘要重算）：repo 規則的「包括關分頁」、沒實測的第 (4) 項與兩份描述的分岔清單（加第 (11) 項）跟著 #769 改；`web-access.md`〈會轉址的頁面〉寫明要先關的那幾種分頁留著時，下一頁另開分頁、不在那個分頁導航，`akashic-verify-venue` 的第 2、3 個 DOI 照這樣；落地主機不合的分頁留著時當場用一句話告訴使用者、批次不停（`web-access.md` 兩處、`akashic-verify-venue` 兩處）；「用完的分頁」與 `site-access.md` 第 4 條列給使用者的分頁多列主機（`akashic web-read origin` 印的）；`work-sources.md` 三個小節的前言拿掉「照 web-access.md 量到的」，改成 #871 的說法（issue 寫的 profile 照 plugin 規則第 5 條不寫）。測試：`WebAccessKeepsTabsOpenTests` 加三支（repo 規則、當場告訴使用者、下一頁另開），既有兩支多釘「請使用者自己關」、主機、當場與 `site-access.md` 的主機；`BootstrapSiteRecords871Tests` 加一支（前言）。
- PR #917 合併前的審查（2026-12-25），同一個版號（0.13.27 當時還沒發布，版號表那一列的摘要重算）：同站轉址（`example.org` → `www.example.org`）也是 `REJECT`，使用者確認之後要在同一個分頁重跑，而上一點的寫法對每一個 `REJECT` 都當場請使用者關分頁，他照做再確認，重跑就鎖不到——`web-access.md` 改成等他回覆之前請他先不要關、拒絕確定了才請他關，`akashic-verify-venue` 的「讀」同樣寫；當場已經請使用者關過、回報時鎖對不到的分頁，列出時註明「可能已經關了」、不請他找。`akashic-venue-works` 的 `references/site-access.md` PsycNet 現行取法的「同一分頁重用」寫出例外：上一筆的分頁要留給使用者看時下一筆另開分頁，`none-verified` 不在例外裡。測試：`WebAccessKeepsTabsOpenTests` 加兩支。

## #731、#843、#887、#920、#678 — 建檔前的查重、建 person 的三個 skill 指到對外名字那一步、D5 讀 library 的 `kind`（2026-12-25）：plugin 殼 0.13.29 → 0.13.30，契約版本不變（14）；`akashic-discovery` 0.2.21 → 0.2.22

只改 Markdown（加上版號與一支新的測試檔）；沒有改 `akashic` CLI、MCP 與契約，不需要重建 binary。

- `akashic-bootstrap` 的 `SKILL.md` 第 1 步（#731、#843、#887）：DOI 查重改指向 `akashic create-entry --dry-run`（#637 起列出 DOI 已在庫的那幾筆）。先前寫的「`enrich` 提案只帶 `doi`」會被工具整批拒絕；寫明也不要塞假欄位繞過，以及只有 MCP 時怎麼查。標題比對改成建檔前必做、不論 DOI 查到什麼。第 5 步加一段：建完 work 之後 citekey 在年份後多出一個字母時停下來核對是不是重複。`enrich` 在乾跑時收只帶 `doi` 的查詢，是 #731 留給維護者的另一個選項，維護者 2026-12-25 決定要做，另開變更，這一次沒有做；MCP `akashic_create_entry` 的工具說明仍寫用 `akashic_enrich` 查 DOI，要改 Swift，也沒有動。
- `akashic-promote-literals`、`akashic-disambiguate`、`akashic-verify-person`（#920）：教人建 person 的那一行各加一句，指到 `akashic-bootstrap` 第 5 步〈建完 person 之後指定對外名字〉。
- `akashic-discovery` 的 `akashic-work-references`（#678）：D5 不再讀描述分類，改讀 library 的 `kind`；`rule`、`document` 交給 `add` 逐筆比對，`topic` 照使用者勾選，`unmarked` 停下來請使用者用 `set-kind` 標。`rules/source-of-truth-over-consent.md` 說這個 skill 還沒跟上的那一句跟著改。
- 測試：`Tests/AkashicCLITests/DedupPointerLibraryKindProseTests.swift`（六支）。

## #762、#849、#830 — 建 person 之後指定對外名字、網址指向檔案、〈不寫的〉加非公開人士一類（2026-12-24）：plugin 殼 0.13.29 → 0.13.30，契約版本不變（14）；`akashic-discovery` 0.2.21 → 0.2.22

三張都是 S 的文字修正，同一條 branch（三處都要升同一個殼的版號）。**改的是 Markdown、兩個 `plugin.json` 的版號、`.githooks/plugin-shell-versions.txt` 的兩列與一支新的測試檔（見下面「測試」）；沒有改 `akashic` CLI 與契約，也沒有改取全文的程序**。

- `akashic-bootstrap` 的 `SKILL.md` 第 5 步（#762）：建完 person 之後怎麼指定 `authorized`。`add-person`（MCP `akashic_add_person`）與 `bootstrap-people --apply` 把名字全部放進 `names.variant`（#227），指定要附理由（#564），所以建完 `akashic doctor` 會報 `no authorized name`。對外名字每個書寫系統各一個、不指定引用形，列進步驟 4 的乾跑報告（範本加了「對外名字」），需要 store format ≥ 22。兩條路：只指定這次建的人優先用 MCP `akashic_update_person`，走 CLI 時 `fields` 的 JSON 由 stdin 給、理由從檔案讀（`--judgement "$(cat …)"`），寫之前以 `akashic person <key> --json` 讀出現有的每一個名字、寫完讀回核對（乾跑不列會拿掉哪些名字）；`authorize-names` 乾跑之後 `--library <store> --apply --judgement`，並寫明它掃整個 store、`--apply` 寫入所有能採用或提名的 person、乾跑不逐人列出名字，只在乾跑的 `person 總數` 減 `已指定（不動）`（或 `akashic doctor` 的 `no authorized name: N person`）等於這次建的人數、或使用者同意整批時用它；`--apply` 沒有以 `--library`（或 `--yes`）指名 store 時拒絕。命令與旗標照 CLI 原始碼（`Commands.swift` 的 `AuthorizeNames`、`UpdatePersonCommand.swift`、`PersonDivergenceCommands.swift`）核對。
- `akashic-bootstrap` 的 `references/web-access.md`〈開哪個網址〉新增〈網址指向檔案、不是頁面時〉（#849）：路徑以檔案副檔名結尾或已知會回檔案的網址不交給區塊一；要讀內容時只有庫裡有 DOI 的作品的 PDF 走 `akashic-fetch-fulltext`（以 citekey 或 DOI 走），其他的停下、把網址列給使用者，只要書目改讀說明頁，仍要開就先問使用者（`.docx` 這類會直接下載進使用者的下載資料夾）；附 2026-12-02 的三種量測與沒有量的對照。#849 說「可以考慮」的 `akashic web-read url` 提示沒有做。
- `rules/site-knowledge-goes-back-into-the-plugin.md` 第 5 條（#830）：〈不寫的〉加一類，非公開人士的姓名、電子郵件地址、電話與其他 ID 寫成角色，查詢以來源與查了幾筆指出；「已經寫進檔的」加第四種：2026-12-24 起寫成這一類的換成短註；之前已在檔裡的不改、回報在哪個檔哪一列，怎麼處理由維護者裁決（#830 沒有定）。第 3 條「舊的列與舊的句子加註、不刪」的例外由兩種改成三種，點名這一種。#830 留言提到的兩點（第三方的原話、第 5 條只是留言的最低檢查）沒有做。
- `akashic-discovery` 0.2.22：它的 `rules/` 連到 `plugin/rules`，規則改了就是它的殼內容變了；這一節沒有改它的 skill。
- 測試：`Tests/AkashicCLITests/PersonNamesFileURLsPrivacyProseTests.swift`（八支）。
- PR #911 verify 第 1 輪（2026-12-24）：第 1 到第 3 列（BLOCKING）與第 4 到第 8 列在 `SKILL.md` 第 4、5 步：命令範本不再把姓名與理由放進 shell 單引號（優先 MCP，CLI 的 JSON 由 stdin、理由從檔案讀）、寫之前讀出現有名字、寫完讀回、每個書寫系統各一個、`authorize-names` 只在使用者同意由工具挑名字時用並逐一讀回、每條命令帶 `--library`（`--yes` 不是指名）、步驟 4 範本加「對外名字」、store format ≥ 22；第 7 列是本節第一段；第 10、11、13 列在第 5 條〈不寫的〉（主機認得出是誰時只寫頁面種類、例外與處理含「其他 ID」、拿不準就當非公開）；第 12 列是測試檔頭的說明；第 14 列在 `web-access.md`。第 9 列（另外三個 skill 也教人建 person、沒有指向這一步）留待之後（同一版的 #920 做了）。第 14 列另說 #849 的 Expected 原句要一併更正：那是 issue 上的文字，不在 repo 裡，沒有改。
- PR #911 的再一次審查（2026-12-25）：三處都在 `akashic-bootstrap` 的 `SKILL.md`。步驟 4 範本原本替來源只有「姓, 名」引用形的人列了一個來源裡沒有的倒轉名字，與第 5 步「只有引用形時先不指定」相反：改成來源兩種寫法都有的人，另加一個只有引用形、先不指定的人，讀回檢查補上使用者另外給了名字時會多一個。`authorize-names` 那一條寫明唯一候選是引用形也照樣採用（`AuthorizedNameMigration.propose`），寫完另看 `akashic doctor` 的 `authorized only by citation form`。`akashic person` 印的是逃脫、截斷過的顯示字串：讀到的名字含 `\u{` 或「…（已截斷）」時停下，不照抄寫回。

## #895 — `akashic-fetch-fulltext` 的 bash 區塊裡 `rm` 的目標加上 `:?`（2026-12-24）：plugin 殼 0.13.29 → 0.13.30，契約版本不變（14）

**沒有改 `akashic` CLI 與契約**：改的是 SKILL 的 12 行 bash。

- `SKILL.md` 第 3 步的起點、鎖分頁、〈按〉、落點、收下新分頁與再接各段：`rm -f "$D/$K.…"` 的 17 個目標改成 `"${D:?}/${K:?}.…"`。`D` 或 `K` 是空的時 shell 直接報錯、不執行 `rm`；原本的寫法會被 Claude Code 的安全檢查整個拒絕（2026-12-17 #894 的實測），區塊照原文貼上跑不了。只改 `rm` 的目標，同一行的其他 `"$D/$K.…"` 沒有動。
- 測試 `FulltextClickProcedureTests` 多一支掃 SKILL 每一段 bash 裡的每一個 `rm`：以變數開頭的目標必須是 `${名字:?}`，一個目標都沒掃到也算失敗；規格 `fulltext-division-of-labour` 多一個 Example，鎖分頁那一個 Example 的字跟著改。
- #913 verify 第 1 輪（同一個版號，當時 PR #913 還沒合併）：測試先把反斜線續行接回一行再掃，引號裡的 `rm`（`trap 'rm …' EXIT`、`sh -c "rm …"`）也認，掃到收起它的引號為止；目標裡的每一個變數都要是 `${名字:?}`，不再只看開頭那一個（第 1、2 項）。測試開頭多六個掃描本身的負對照。規格的 Example 從談視窗與分頁的那一條 Requirement 移到新的一條 Requirement 底下，那一條有自己的規範句與 Scenario；Example 的理由句改成 `D` 或 `K` 任一是空的都在 `rm` 執行之前停下、只有 `D` 是空的才會展開到根目錄底下（第 2 項）。第 3 項在 PR 說明，不在這一節。

## #909 — #832 合併前審查留下的 7 點措辭（2026-12-24）：plugin 殼 0.13.29 → 0.13.30，契約版本不變（14）；`akashic-discovery` 0.2.21 → 0.2.22

**沒有改 `akashic` CLI 與契約，也沒有改取全文的程序**：改的是 Markdown、一支測試、規格的一個 Example、兩個 `plugin.json` 的版號與 `.githooks/plugin-shell-versions.txt` 的兩列。

- `references/publishers.md`〈2026-11-21 的實測〉與本檔 0.13.19 那一節：「不必確認、自己試」沒有給的註，加註 #828 的 Decision 留言 issuecomment-7075172678（2026-11-22）給了：那個 DOI 的落地頁沒有權限、流程又認出舊出版商的入口時，自己開、事後回報（前提是 #909 verify 第 1 輪第 2 項補的）；SKILL 第 2 步仍然沒有改，改動在 #828（第 1 列）。
- `rules/site-knowledge-goes-back-into-the-plugin.md` 第 5 條：2026-11-21 起寫成前四類的句子，還在還沒推送的本機 commit 裡時改寫那些 commit，不在上面另加一個換成短註的 commit（第 2 列）。第 1 條：再量到已知行為時「不改舊列」與 `publishers.md` 那一點的「觀察欄加一句」字面上互相衝突，改成舊列的內容不改、能加的只有那一句指引（第 3 列）。
- `SKILL.md`〈相關〉：P 表寫到 P4（第 4 列）。第 3 步〈一層層按〉第 1 步談 `unknown` 的兩句：加註之後的量測與 issue，沒有「輔助使用」權限時的 P3（`state` 沒有記錄）、讀成 `unknown`／`denied` 的 P4，與 #874（這一句原本把 P3 也寫成讀到 `unknown`／`denied`，#909 verify 第 1 輪第 1 項），由 Claude 自己看視窗的 #873；處置沒有改（第 6 列）。
- 本檔 #822 第 1 輪那一節的標題改成「當時還沒推上 main」（第 5 列）。
- `references/publishers.md`〈2026-12-17 的實測〉：兩處不是規則第 5 條容許寫法的字刪去、留短註（第 7 列；#832 之前就在 `main` 上）。
- 測試 `FulltextClickProcedureTests` 多一支：〈相關〉寫的 P 表範圍要寫到量測檔的最後一列；規格 `fulltext-division-of-labour` 多一個 Example。
- `akashic-discovery` 0.2.22：它的 `rules/` 連到 `plugin/rules`，規則改了就是它的殼內容變了；這一節沒有改它的 skill。
- #909 verify 第 1 輪（同一個版號，當時 PR #912 還沒合併）：這一節談 P3、P4 那一句改成 P3 的 `state` 沒有記錄、讀成 `unknown`／`denied` 的是 P4（第 1 項）；`publishers.md`〈2026-11-21 的實測〉與 0.13.19 那一節轉述 #828 Decision 的註補上前提，那個 DOI 的落地頁沒有權限時（第 2 項）；#772、#781、#720 三節「還沒推上 main」寫明是當時（第 4 項；報告點名 #772 一節的兩處，一處在 #772 的標題、一處在 #781 一節，#720 一節同樣的寫法一併補）。第 3、5 項在 PR 說明、第 6 項留待之後，都不在這一節。

## 2026-12-06 的實測（#872；2026-12-24）：plugin 殼 0.13.29 → 0.13.30，契約版本不變（14）

照 `rules/site-knowledge-goes-back-into-the-plugin.md` 第 4 條 (a) 寫回。**只改 `akashic-fetch-fulltext` 的 `references/publishers.md`，加上版號、版號表與本檔；沒有改 `SKILL.md`、沒有改 `akashic` CLI，也沒有改流程怎麼判**。

- `references/publishers.md` 新增〈2026-12-06 的實測〉：一批 16 篇，一站一列（Taylor & Francis 一篇、Project Euclid 三篇、SpringerLink 的期刊三篇與書一本、Oxford Academic 三篇、ScienceDirect 兩篇、Statistica Sinica 一篇、SAGE 兩篇），加上 SAGE 兩篇按「Download PDF」之後不一樣的那一段。規則表的 Taylor & Francis、SAGE、Oxford Academic、Springer、ScienceDirect 五列在觀察欄加一句指到這一節，舊句不改。
- 測試：`Tests/AkashicCLITests/PublishersDecember6ObservationsTests.swift`（原本六支：八列、SAGE 那一段、交給維護者的那一段、節的日期順序、這一節沒有完整的 DOI 與 profile、規則表五列的指向；verify 之後十三支，見下面一點）。
- 沒有做的：#872 的四點（書的確認要不要加一條、回頭按先前跳過的一篇時怎麼找下載檔、`get text` 的 `rc=142`、第 2 步的 OpenAlex 一次查多個 DOI）要不要改 `SKILL.md` 由維護者決定，`SKILL.md` 沒有動。
- PR #916 verify 第 1 輪（2026-12-24）的第 1 到 6 列，同一個版號（0.13.27 當時還沒發布，版號表那一列的摘要重算）：Statistica Sinica 那一列寫明照落點表第 5 種應停下、這一次沒有停（直接跑 `save-pdf` 探測是 Claude 的做法，#828、#873）；SAGE 那一段寫明 `rc=142` 碰到〈人機分工〉停下整批的第 (5) 種；節首改成「對話框探測的其他讀數記在 #828」；規則表 ScienceDirect 那一列的粗體舊句加註 2026-12-06 的兩篇（不刪）；Taylor & Francis、Project Euclid、SpringerLink 的期刊、Oxford Academic 四列寫明與哪一天的哪一列同一個樣子；#872 第 2、4 點的事實（回頭按時 `.start` 的陷阱、OpenAlex 一次查多個 DOI 要把 `|` 寫成 `%7C`）寫進這一節，`SKILL.md` 仍然沒有動。測試加七支（偏離停止規則的兩處、節首、ScienceDirect 的加註、四列的指向、第 2、4 點、每一列 `take` 的結束碼、沒有具體的文章路徑），「沒有 profile」改成不分大小寫，另查「設定檔」「個人」。第 7 列（`safari-measurements.md` 等處「出版商網站上沒有量過」已過期）留給之後，見 #828。

## 2026-12-02、12-04、12-05 的實測（#852、#866、#845、#853 第 1 項；2026-12-24）：plugin 殼 0.13.29 → 0.13.30，契約版本不變（14）

照 `rules/site-knowledge-goes-back-into-the-plugin.md` 第 4 條 (a) 寫回。**只改 `akashic-fetch-fulltext` 的 `references/publishers.md` 與 `SKILL.md` 兩處註，加上版號、版號表與本檔；沒有改 `akashic` CLI，也沒有改流程怎麼判**。

- `references/publishers.md` 新增三節：〈2026-12-02 的實測〉，arXiv 一篇（#852：`pdf-shown`，`save-pdf` 取得作者稿，`take` 結束碼 5）與 Taylor & Francis、SAGE、SIAM 各一篇（#845：三篇都沒有取到）；〈2026-12-04 的實測〉，Cambridge Core 上的 Psychometrika 一篇（#853 第 1 項：開放取用、`pdf-shown`、取得）；〈2026-12-05 的實測〉，Oxford Academic 一篇（#866：`html-page`，PDF 連結導航之後分頁仍在摘要頁，頁面上是取得權限與購買的選項）。規則表的 Oxford Academic 那一列在觀察欄加一句指到〈2026-12-05 的實測〉，Taylor & Francis 與 SAGE 兩列各加一句指到〈2026-12-02 的實測〉；OSF／PsyArXiv 那一列的「沒有量過」照 #852 維持原樣。
- `SKILL.md`〈中止條款〉等人驗證的第一點與〈每站每天 10 次嘗試〉：「同一個 DOI 前綴當成同一個站」那兩句加註量到過的例外，Psychometrika 的 DOI（前綴 `10.1007`）經 `doi.org` 落在 `www.cambridge.org`（#853 第 1 項）。判法沒有改。
- 測試：`Tests/AkashicCLITests/PublishersDatedObservationsTests.swift`（七支：三節各一、節的日期順序、publishers.md 沒有完整的 DOI、完整 DOI 的判法本身、SKILL 兩處的例外註）。
- 沒有做的：#845 SAGE 那一篇碰到的起點那一段（`html-page` 交接之後，帶記號的分頁不在、同一個位置換成別的主機的分頁時判「取不到」）要不要加判法，#845 交給維護者，這裡只在 publishers.md 記事實；#853 第 2 項（`pdf-shown` 之後鎖分頁那一段印 `dialog=unknown` 時，照第 (5) 種字面要停，這條規則要不要改）還沒有定，沒有動，改之前照 SKILL 停；同前綴判法的反方向（不同前綴落在同一站）也交給維護者（#853）。
- PR #910 verify 第 1 輪（2026-12-24）：第 1 列，publishers.md SAGE 那一段補上比主機的前提（帶記號的分頁不在），並照 #845 的原意寫「回報裡應該分得出來」；第 2 列，測試把例外註釘在那兩句所在的項目上，完整 DOI 的檢查也擋百分比編碼的 `10.1007%2F…`（多一支測試）；第 3 列，arXiv 那一列改成照第 (5) 種字面要停、改之前照 SKILL 停；第 4 列，SKILL〈中止條款〉的量測數移到 `www.cambridge.org` 之後；第 5 列，〈2026-12-04〉同前綴那一段補反方向、要不要改判法由維護者決定。第 6 列（#853 正文的完整 DOI）在 issue 上，不在 repo 裡。

## #925、#724、#955 — 作者歸屬以作品全文為依據，來源可靠度依問題排序，期刊篇目看期刊網站（2026-12-28）：plugin 殼 0.13.28 → 0.13.29，契約版本不變（14）；`akashic-discovery` 0.2.20 → 0.2.21

使用者 2026-12-28 裁決。沒有改 `akashic` CLI、契約與 store format。

- `rules/source-of-truth-over-consent.md`：「身分判定」一列拆出「作者歸屬」，依據是作品自己的全文。新增〈作者歸屬的兩種狀態〉：有線索指名是誰就先歸戶、標「未核對」（`resolve-people --apply`），看過全文才是「已由全文核對」（`--judge`，理由以 `全文核對：` 開頭）。線索有七種，封閉列舉只寫在這裡。〈每一種情況怎麼寫〉一張表寫六種情況各用哪個指令，其他檔指過來；已歸戶而被全文推翻的，要先以 `update-entry --replace-authors` 的 `release` 退回姓名文字，才能 `--refute`（單一入口見 #962）。規則第 4 條的例外寫明只有兩個。
- `akashic-verify-person`：決定性證據從三類收成一類。庫內的 CV 匯入標記、資料庫登記的論文機構、ORCID 裡本人登錄的條目都降為線索。ORCID 條目是不是本人登錄，比 `source-orcid.path` 與他的 iD，不比顯示名稱。線索要對得到唯一一個作者位才算指名。〈邊界〉不再用補 alias 來歸戶，改成逐篇判定。
- `akashic-bootstrap` 的 `person-sources.md`、`akashic-promote-literals`：指到上面那一節；`akashic-promote-literals` 原本自己寫的三個逐筆出口刪掉，照那張表。只靠首字母當姓命中的候選（#760）也一樣：全文證實才逐筆 `--judge`，只有線索的以 MCP 三段 id `apply`（`akashic-disambiguate` 同步）。
- 同一個規則檔新增〈來源可靠度的排序〉（#724）：依問題分四類，各寫依據與其他來源的先後，沒寫到的來源只用來找候選；Google Scholar 與 Semantic Scholar 在最低層，只用來找候選；查重與存在性的結論都要附覆蓋範圍，缺一項就寫還沒查完。
- `akashic-venue-works`（#955）：篇目改從期刊自己的網站逐期讀，程序在新檔 `references/journal-toc.md`（先看現行條款、接上落地主機檢查、進度檔放固定位置、每期四種狀態、多頁要全部讀完、對照的兩份清單要取完）；OpenAlex 與 Crossref 改成事後對照；收錄邊界看內容，欄目名稱是線索；目錄 library 的 `source` 記網站的網址；目錄頁的值可以先寫，之後逐篇以全文核對，核對過的加標籤 `checked:fulltext`。`site-access.md` 新增 Cambridge Core 一節。`web-access.md`〈開哪個網址〉多放行一種：與使用者給的「所有卷期」頁同一個主機的目錄連結；逐期讀目錄接上落地主機檢查。
- `akashic-discovery` 0.2.21：它的 `rules/` 連到 `plugin/rules`，規則改了就是它的殼內容變了；它的 skill 沒有改。

## #760 — 只靠首字母當姓命中的候選：怎麼認、為什麼不進批次（2026-12-28）：plugin 殼 0.13.27 → 0.13.28，契約版本不變（14）

細節在 `changelog/2026-12-28-initial-as-family-name-760.md`。**標記與排除在 `akashic` CLI 與 akashic-mcp 裡**：CLI 要重建、akashic-mcp 要等下一次發布（0.14.0 沒有）才看得到；在那之前，篩選式 `--apply --tier initials` 仍會套用這類候選。

- `akashic-promote-literals`、`akashic-disambiguate`、`akashic-bootstrap` 的 `references/writing-to-the-store.md`：寫明 `J. Stone` → `J. Smith` 這類候選的 CLI 標記與 MCP 鍵（`initialAsFamilyOnly`、`initialAsFamilyOnlyRefs`），批次不套用、查證後逐筆 `--judge`；沒有標記不代表安全（`HH Liu`，#953）。

## #944 — 改用 akashic-mcp 0.14.0（2026-12-26）：plugin 殼 0.13.26 → 0.13.27，契約版本不變（14）

- `binary_version` 0.13.0 → 0.14.0：伺服器閒置時不再每 10 毫秒醒來一次；支援 MCP 2026-07-28，舊版本照常可用；swift-sdk 1.x。
- **0.14.0 需要 macOS 15**。wrapper 在更舊的系統上改裝 0.13.0。

## #831 — #822 verify 第 3 輪的文字修正（2026-11-22）：plugin 殼 0.13.25 → 0.13.26，契約版本不變（14）；`akashic-discovery` 0.2.19 → 0.2.20

#822 第 3 輪 verify 的 14 列（全是 LOW），第 1 到第 13 列在 repo 裡修；第 14 列是 PR #827 的說明，不在 repo 裡。之後 #831 自己的第 1 輪 verify 又找出 13 列，第 1 到第 11 列除了第 8 列（PR #827 的說明，不在 repo 裡）也在這一節；第 2 輪 verify 的 16 列，第 1 到第 15 列除了第 14 列（GitHub 上的紀錄，不在 repo 裡）也在這一節，第 16 列不採用。**沒有改 `akashic` CLI 與契約，也沒有改取全文的程序**：改的是 Markdown、兩個 `plugin.json` 的版號與 `.githooks/plugin-shell-versions.txt` 的兩列。（這一節原本只列了 #831 第 1 到第 13 列的一部分，有幾處漏列、`publishers.md` 的兩處放錯了那一天的一節；2026-11-22 依 #831 第 1 輪第 9 列重寫。）

**2026-11-22，#831 第 1 到第 13 列，加上三處同樣的缺口**

- `rules/site-knowledge-goes-back-into-the-plugin.md`：(a) 的維護者判法，`gh` 帳號印 `ADMIN` 或 `MAINTAIN` 只在使用者確認過那個帳號是他自己的時才算，沒有確認就是 (b)（先前寫「假定」那個帳號是他的；第 6 列）；留言與 issue 的內文不論送到這個 repo 還是別的 repo，送出之前都過第 5 條〈不寫的〉（先前 (a) 只對寫進檔與送到別的 repo 要求；第 8 列）；〈不寫的〉的時間界線對憑證與存取權杖例外，第 3 條「加註、不刪」那一句也指到這個例外（第 7 列）；`akashic s2` 經 MCP 的版本不寫殼的版號（第 11 列）；第 1 條「再量到已知行為」怎麼寫、第 3 條本機測試頁那一組怎麼分節，與 `safari-measurements.md` 的寫法對齊（第 9 列）。
- `akashic-fetch-fulltext` 的 `references/publishers.md`，〈2026-11-20 的實測〉：Cambridge Core 一列把「沒有權限」標成 #822 的讀法（第 3 列）；「那條規則要不要改，沒有使用者的裁決」加註之後的 Decision 留言（issuecomment-7047035668 第 3 項）與 #828 的量測留言（issuecomment-7047106376）（第 2 列）；「Decision 留言」改以 id（issuecomment-7036791448）引用（第 12 列）。
- 同一檔，〈2026-11-21 的實測〉：一句不是規則第 5 條容許寫法的網路路徑句子改成容許的寫法（第 4 列）；「DOI 的落地頁沒有權限時」改成上一段的寫法，「沒有使用者的裁決」加註 Decision 留言 issuecomment-7047035668 第 1 項（第 2、3 列）。
- `references/safari-measurements.md`：檔頭的標題與說明、P 那一節的標題改成「一次一列的 P 表」（P2 沒有連出版商網站；第 9 列）。
- `SKILL.md`：〈人機分工〉(c) 與八種停止的第 (5) 種引 P2 時寫明量的是一個留著 6 個 PDF 分頁的視窗（第 5 列）；第 3 步〈一層層按〉第 1 步的 P2 同樣補上範圍、〈相關〉裡 `safari-measurements.md` 那一行改成「一次一列的 P 表」（兩處是同樣的缺口、列裡沒有點名，一起改）。
- 本檔：0.13.19 那一節 Cambridge Core 的括號改成量到的樣子（第 1 列）、「等使用者裁決」加註（第 2 列）；0.13.18 與第 1 輪那兩節的 P2 補上量的範圍（第 5 列）；0.13.18 那一節「要不要改等使用者裁決」加註 `unknown` 的處置交給 Claude、Claude 選了不放寬（同樣的缺口、列裡沒有點名）；第 1 輪那一節 (a) 那一點加註第 1 輪也收 `WRITE`，並補寫下面〈verify 第 2 輪的修正〉一節（第 10 列）。
- `changelog/2026-11-20-site-knowledge-rule-822.md`：一處多餘的空格與括號裡又套的括號（第 13 列）。
- `akashic-discovery` 0.2.20：它的 `rules/` 連到 `plugin/rules`，規則改了就是它的殼內容變了（`akashic-guards plugin-shell-version` 要求升版）；它的 skill 沒有改。

**2026-11-22，#831 第 1 輪 verify 的第 1 到第 11 列（第 8 列除外）**

- 規則：〈不寫的〉的憑證例外分 (a)、(b) 寫，(b) 不改安裝目錄、在回報裡說它在哪裡、要維護者刪；告訴擁有那個憑證的人撤銷；刪除的任何紀錄都不重寫那個值（第 4 列）。第 1 條「再量到已知行為」寫全第 3 條的三種寫法：依日期分節、依來源或主題分節、`safari-measurements.md` 的 P 表與本機測試頁的分節（第 5 列）。`akashic s2` 經 MCP 的兩個版本各照它是什麼標明：`serverInfo.version` 是伺服器回報的發布版號、不是建置的識別，wrapper 寫下的是最後一次成功安裝，兩者都不指出正在回答的 binary（第 7 列）。這一點的憑證、再量到已知行為的寫法與 MCP 版本，第 2 輪再改，見下一小節。
- `SKILL.md`：落點表第 5 種引 P2 時補上量的範圍（第 1 列）；第 3 步「這一條沒有使用者的裁決」加註之後的 Decision 留言與 #828 的選擇，同一句的 P2 範圍補上 #831 的標記（第 2、9 列）。
- `references/publishers.md`〈2026-11-21 的實測〉：網路路徑那一句改成「與前一天是不是同一條網路路徑：沒有記錄」（第 3 列）。
- `references/safari-measurements.md`：P 那一節的說明寫明「兩次都是…」只講 P1、P2（第 6 列）。
- `changelog/2026-11-20-site-knowledge-rule-822.md`：「要不要放寬是使用者的裁決」加註（第 2 列）。
- 本檔：這一節重寫（第 9 列）；第 1 輪那一節 P1、P2 分開寫（第 10 列）；第 2 輪那一節「還沒推上 main」寫明是當時（第 11 列）。
- 第 8 列是 PR #827 的說明，不在 repo 裡。
- 第 3 輪報告的第 15 列與這一輪的第 14 列（〈不寫的〉沒有非公開人士的姓名與聯絡方式、第三方原話這幾類）是 #830，這一次沒有動。

**2026-11-22，#831 第 2 輪 verify 的第 1 到第 15 列（第 14 列除外）**

- 規則：〈不寫的〉清單下面依句子寫成的時候分三種處理：2026-11-21 之前的加註、不刪；之後寫成前四類的，換成一句不引原句的短註，(b) 不改安裝目錄、寫進回報（第 9 列）；憑證與存取權杖照一段依序的步驟：還沒離開這台機器的，改寫本機 commit、不另加刪除的 commit；已經推送或發布的，先告訴使用者、由他請擁有那個憑證的人撤銷，撤銷之前不在公開的地方寫出那個檔、那一列或那個值，撤銷之後 (a) 刪值、留註；(b) 不改安裝目錄，怎麼讓維護者知道由使用者決定；任何紀錄都不重寫那個值（第 1 到第 3 列）。第 3 條「加註、不刪」那一句指到這兩種例外。(a) 會離開這台機器的每一段文字（檔、commit 訊息、PR 的標題與說明、issue、留言）都先過〈不寫的〉；(b) 送出的文字也是；有憑證或存取權杖時值一律不送，它在哪個檔、哪一列，撤銷之前不送（第 4 列）。`akashic s2` 經 MCP 的版本：`serverInfo.version` 是回答的伺服器回報的發布版號，wrapper 的版本檔是最後一次成功安裝，殼的版號不是 binary 的版本（第 6 列）。第 1 條「再量到已知行為」照每個檔實際的寫法寫，只列第 3 條點名的檔（第 7 列）。
- `SKILL.md`：落點表第 5 種的「處置要不要改在 #828」改成 #828 的量測留言選了改這一列、還沒有改（第 10 列）；四處 P2 範圍的註統一寫成「量的範圍 2026-11-22 補，#831」（第 12 列）。
- `references/publishers.md`：〈2026-11-21 的實測〉兩處引了原句的註改成不引（第 9 列）；最後一段 note 的「沒有權限」標成 note 的讀法（第 11 列）；兩天是不是同一條路徑，三處都寫成規則第 5 條的「與…是不是同一條路徑：沒有記錄」（第 15 列）。
- `references/safari-measurements.md`：「一次、一台機器」只講 M 表，P 表不再叫作最後一節，P 那一節的標題拿掉「M 表以外的量測」（第 8 列）。
- 本檔：這一節的開頭與第 1 輪那一小節標出不在 repo 裡的列（第 5 列）；第 1 輪那一小節的規則那一點加註第 2 輪再改（第 1 到第 3、6、7 列的同一處）；第 1 到第 13 列那一小節一處引了網路路徑原句的地方改成不引（第 9 列的同一種）；0.13.18 那一節的註補上「只改落點表第 5 種（還沒有改）」與那是 Claude 的選擇（第 12 列）；#822 第 2 輪那一節「改最後一列」改成那兩列（第 13 列）。
- 第 14 列是 GitHub 上的紀錄（推送與實作留言），不在 repo 裡；第 16 列不採用。

這條 branch 原本用 0.13.20，2026-12-23 併入 main 時 0.13.20 到 0.13.25 都已用掉，改成 0.13.26；`main` 上的契約版本這時是 14。`akashic-discovery` 的 0.2.20 沒有別的變更用過，不變。併入時 `main` 在 `safari-measurements.md` 加的 P3、P4 放進改了名的〈P 表〉。

## #761 — 檢視面的 verdict `state` 多一個值 `applied`（2026-11-02；binary 尚未發版）

細節在 `changelog/2026-11-02-verdict-applied-state-761.md`。

- `akashic_person` 與 `akashic_venue` 回應裡每筆 verdict 的 `state`：已用 apply 套用的 confirmed 判定（literal 已不在、該列已是這個實體的 key）從 `stale` 改為 `applied`。`stale` 只留給 holder 不在、或那一列歸給了別人。
- 只認得 `observed`／`stale`／`history` 的呼叫端會看到這個新值；工具說明本來就不列舉 `state` 的值，所以描述與預算不變。
- CLI `akashic person` 對 `applied` 印「已套用——作者位已歸戶」，不認得的值照原字串印；`akashic venue` 原本就印原值。

## #894 — `fetch` 在 Internet Archive 的 item 頁先選帶文字層的 PDF（2026-12-17）：plugin 殼 0.13.24 → 0.13.25，契約版本 13 → 14

細節在 `changelog/2026-12-17-archive-org-item-pdf-with-text-894.md`。**改到 `akashic` binary（`FulltextFetch.linkJS`、契約版本）**：本機的 `akashic` CLI 要重建，SKILL 第 0 步才會放行。

- `akashic-fetch-fulltext` 的 SKILL 新增〈Internet Archive 的 item 頁〉一節：使用者給 `https://archive.org/details/<item>` 時取 PDF WITH TEXT（`_text.pdf`），不取 OCR 文字檔與其他格式；只處理 Internet Archive。
- `references/publishers.md` 加 Internet Archive 一列與〈2026-12-17 的實測〉（一本：`pdf-shown`，`save-pdf` 取得 669 頁）。
- verify 第 1–4 輪之後：`fetch` 只從 DOWNLOAD OPTIONS 區取這個 item 自己的 `/download/<item>/` 底下的檔，沒有就不跟任何連結（結束碼 3，交給使用者、不走〈一層層按〉）；SKILL 改成先建 work 再取檔、核對 `pdf:` 一行；`--landing` 的說明不再寫「一律是 doi.org」。

## 2026-12-07 的實測：APS、IOP、Nature 各一篇（2026-12-08）：plugin 殼 0.13.23 → 0.13.24，契約版本不變（13）

照 `rules/site-knowledge-goes-back-into-the-plugin.md` 第 4 條 (a) 寫回。**只改 `akashic-fetch-fulltext` 的兩個 references，加上版號、版號表與本檔；沒有改 SKILL、沒有改 `akashic` CLI**。

- `references/publishers.md` 新增〈2026-12-07 的實測〉：APS 經 `doi.org` 是 `left-site`，改用使用者同意的摘要頁是 `points off-site`，使用者按頁面的「PDF」之後 `save-pdf` 取得；IOP 是 `pdf-shown`、取得；Nature 是 `unverifiable`，沒有取得的紀錄。
- `references/safari-measurements.md` 加 P3：沒有「輔助使用」權限時 safari-browser 在 stderr 寫的字。處置在 #874。
- `references/publishers.md` 另加〈2026-12-08 的實測〉：APS 一次 `fetch` 結束碼 6（`unusual-traffic`，與前一晚的操作有沒有關係沒有查），以及 ACS、Wiley、IEEE、Nature 各一篇。`safari-measurements.md` 加 P4：沒有「輔助使用」權限時對話框狀態多數是 `unknown`／`denied`。

## #720 — `akashic_search` 的 author 篩選也比對已歸戶作者的名字（2026-12-05）：plugin 殼 0.13.22 → 0.13.23，契約版本不變（13）

細節在 `changelog/2026-12-05-author-filter-person-names-720.md`。**改到 `akashic` binary（`QueryEngine.find`）**：本機的 `akashic` CLI 要重建才生效；MCP server 照 `binary_version` 下載 release binary，這次沒有發版，`binary_version` 不動，要等下一次 release 才帶到 MCP。

- `akashic_search(author:)` 與 `akashic query --author` 原本只比對 person key（整串相同）與未歸戶的 literal，已歸戶作者用名字查不到；現在也比對已歸戶作者所指 person 的所有名字（authorized 與 variant）的子字串。
- `akashic_search` 的 author 說明、`--author` 的 help、`akashic-bootstrap` 第 1 步寫明三種比對。
- verify 第 1 輪之後（修正輪 1，change `idd-720-fix1`）：名字以單一名字為單位比對（查詢值含換行時不比對名字、沒有名字的 person 不從名字命中）；說明改寫成「僅 ASCII 字母不分大小寫」；`akashic-bootstrap` 第 1 步寫明 MCP 要換成含 #720 的 binary，舊版用名字查不到時先找 person key 再查一次。同一條 branch 當時還沒推上 main，版號維持 0.13.23（「當時」是 2026-12-24 補的，#909 verify 第 1 輪第 4 項）。
- verify 第 2 輪之後（修正輪 2，change `idd-720-fix2`）：`akashic-bootstrap` 第 1 步改寫舊版 binary 的描述與回查條件（沒有確認到要找的那一篇就再用 person key 查）；補測試。程式行為沒有改。
- **沒有改的**：團體作者用名字或 key 都查不到（#862）；index schema 不變（不升 `schemaVersion`）。

## #854 — arXiv 預印本查正式發表的版本（2026-12-04）：plugin 殼 0.13.21 → 0.13.22，契約版本不變（13）

細節在 `changelog/2026-12-04-arxiv-published-version-854.md`。**只改 Markdown 與一支讀散文的測試，加上版號與版號表**；沒有改 `akashic` CLI，不需要重建。

- `akashic-bootstrap` 的 `references/work-sources.md` 新增〈arXiv 預印本：查正式發表的版本〉：四個觸發條件（封閉列舉）、取 arXiv 編號與形狀不合的出口、依序查三個來源（arXiv 摘要頁、DataCite 的 `IsVersionOf`／`IsPreviousVersionOf`；兩者都沒有給出任何候選時才查 Crossref；每個來源寫明量過或沒量過，引 #844、#852）、候選 DOI 的反向驗證（標題、第一作者、期刊、年份、type，年份基準取自 DataCite）、找到時的處置與乾跑分類、封閉的五種結局。
- `akashic-bootstrap/SKILL.md` 第 2 步加入口與摘要、第 4 步的乾跑清單加列法；`akashic-fetch-fulltext/SKILL.md` 第 1 步就查（沒有 DOI 的條目也查）、批次中不建條目、第 5 步的 note 寫結局、第 6 步讀首頁看到 arXiv 戳記時的處置、第 7 步回報結局。條目本身已是正式版（`periodical-article`、有不以 `10.48550/` 開頭的 DOI）時不查。
- `web-access.md`〈插值前先驗形狀〉加 arXiv 編號一列。
- 新測試 `Tests/AkashicCLITests/ArxivPublishedVersionProseTests.swift` 釘住 spec `arxiv-published-version` 每個 Example 要求的文字。
- verify 第 2 輪之後（使用者決定再修一輪）：新增第 0 步（先從 DataCite 取預印本自己的書目）、Crossref 的回傳要過入門條件才算候選、戳記上的編號只在檔已確認是這一篇時才用，spec 補回回報兩版頁數與補充資料 DOI 的條文與一個情境。
- verify 第 3 輪之後（使用者決定再修一輪後開 PR）：兩版頁數在取正式版全文的那一批以 `akashic fulltext text` 比、補充資料 DOI 找到時就列；第 0 步的標題比對改成「待人工判定」不擋查詢；第一位作者沒有姓時第 0 步算取不到；取檔後才出現的 arXiv 訊號在存檔前補查。
- **沒有改的**：`references/publishers.md`（arXiv 的 `fetch` 實測是 #852）；`fulltext take` 不認 arXiv 戳記（#855）。整個程序還沒有實跑過一筆（#856）。

## #791 — SessionStart 檢查的探測暫存檔（2026-11-16）：plugin 殼 0.13.20 → 0.13.21

細節在 `changelog/2026-11-16-check-cli-probe-tempdir-791.md`。binary 與契約版本不變，不需要重建 CLI。

- `hooks/check-cli.sh`：探測 CLI 的暫存檔改放 `mktemp -d` 建的私有目錄，清理時整個刪掉；hook 在探測中途被砍時，組內的計時器第 8 秒收掉目錄；`TMPDIR` 建不出目錄或輸出檔時說出是 hook 自己的問題，不再報成 CLI 執行失敗、也不叫人重建。計時器以 `mkdir` 建標記，路徑上有任何東西都不開、不寫；CLI 以 0 回答時一律讀它的輸出。

這條 branch 原本用 0.13.17，2026-11-21 併入 main 時改成 0.13.19；2026-11-24 再併入 main 時 0.13.19（#822）與 0.13.20（#834）也已用掉，改成 0.13.21。

## #834 — 2026-11-22 的實測：dl.acm.org 一篇（2026-11-23）：plugin 殼 0.13.19 → 0.13.20，契約版本不變（13）

照 `rules/site-knowledge-goes-back-into-the-plugin.md` 第 4 條 (b)，量到的觀察先寫成 #834，再由這個變更寫回。**只改 `references/publishers.md`，加上版號、版號表與本檔；沒有改 SKILL、沒有改 `akashic` CLI**。

- `akashic-fetch-fulltext` 的 `references/publishers.md` 新增〈2026-11-22 的實測〉：*Communications of the ACM* 1987 年的一篇。第一次 `fetch` 結束碼 6（`page-unreadable`）；同一天在另一個視窗重跑，結束碼 7 `pdf-shown`，`save-pdf` 取得。檔案的 metadata 與首頁都沒有 DOI（`doi_state` 是 `absent`），`take` 結束碼 5，由 Claude 讀首頁確認。兩次為什麼不同沒有查出來，維護者決定只記這一次讀數。
- **沒有改的**：SKILL 第 4 步。SKILL 已經寫了沒有 DOI 可比時驗證必然不自動收（結束碼 5），也寫了結束碼 5 之後由 Claude 讀首頁確認的程序。

## #822 — verify 第 2 輪的修正（2026-11-22）：plugin 殼維持 0.13.19（同一條分支、當時還沒推上 main），契約版本不變（13）；`akashic-discovery` 維持 0.2.19

這一節是 2026-11-22 照 #831 第 10 列補寫的：第 2 輪的修正（`3034f075`）當時只以各處的行內註記下，本檔沒有一節。**沒有改 `akashic` CLI 與契約**：改的是 Markdown，加上 `.githooks/plugin-shell-versions.txt` 裡 0.13.19 與 0.2.19 兩列的摘要（`3034f075` 那時兩個版號都還沒推上 main，照守衛印的值改那兩列；之後隨 PR #827 合併。標題與這一句原本寫「還沒推上 main」，沒有寫是當時；2026-11-22 補，#831 第 1 輪第 11 列）。

- `rules/site-knowledge-goes-back-into-the-plugin.md`：(a) 的維護者改成 `gh` 帳號印 `ADMIN` 或 `MAINTAIN`，`WRITE` 不再算（第 1 輪的判法也收 `WRITE`；帳號是不是使用者的那一句 #831 再改）；(a) 送到別的 repo 的留言或 issue 指到第 3 條末段：先過隱私檢查、經使用者確認才送；第 3 條 `safari-measurements.md` 的寫法改成 P 表一次一列、列裡寫日期，本機測試頁的一整組另開一節；第 5 條查的是人或期刊時寫查了幾筆；`akashic s2` 的欄位分經 CLI 與經 MCP（經 MCP 的版本當時寫安裝的 plugin 版本，#831 第 11 列改）；〈不寫的〉的時間界線含同一天在這一款寫進本檔之前寫的句子；〈不寫的〉加一類：憑證與存取權杖；第 1 條第 3 類的例子寫明是在一個視窗裡量到的。
- `akashic-fetch-fulltext`：`references/publishers.md` 的 Cambridge Core 一列與〈2026-11-21 的實測〉改成引頁面上取得權限與購買的選項，不再寫頁面「寫沒有權限」；〈2026-11-21 的實測〉拿掉一項網路細節，沒有做的對照改以有沒有訂閱權限寫；P2 寫明量的是那一個留著 6 個 PDF 分頁的視窗，`fetch` 開的分頁成為作用中分頁那一句引 M1 與 #828；「第二句」與那一次停下的那一段改成只寫紀錄判斷得出的；轉述 SKILL 第 2 步的句子改成引原句（SKILL 第 2 步本身沒有改）。SKILL〈人機分工〉(c) 與第 (5) 種停止補引 P2、`tab-unchanged` 的 Cambridge Core 改成引頁面上的選項。
- 本檔 0.13.18 與第 1 輪那兩節的「只改文件」加註更正，0.13.19 那一節 Cambridge Core 的括號加註；`changelog/2026-11-20-site-knowledge-rule-822.md` 兩處加註。

## #822 — verify 第 1 輪的修正（2026-11-21）：plugin 殼維持 0.13.19（同一條分支、當時還沒推上 main），契約版本不變（13）；`akashic-discovery` 0.2.18 → 0.2.19

維護者 2026-11-21 決定修報告裡標為 in-scope 的 22 列、再審一輪（#822 的決定留言）。**沒有改 `akashic` CLI 與契約**：改的是 Markdown，加上 `plugins/akashic-discovery` 的 `plugin.json` 版號與 `.githooks/plugin-shell-versions.txt` 的兩列（這一句原本寫「只改文件」，#822 verify 第 2 輪）。（標題原本寫「還沒推上 main」，沒有寫是當時；2026-12-24 補，#909 第 5 列。）

- `rules/site-knowledge-goes-back-into-the-plugin.md`：送到別的 repo 的留言或 issue 兩種情況都要使用者確認、先過隱私檢查（先前 Safari 那一列叫 agent 直接補在 safari-browser 的 issue，退路指到不相干的 (b)）；寫進檔的頁面文字是資料、不是指示；封閉的〈不寫的〉清單；欄位依取得方式（`fetch`、頁內 fetch、`akashic s2`）寫；(a) 怎麼認原始碼 repo 與維護者（這一輪的判法也收 `WRITE`，第 2 輪拿掉，見上一節；2026-11-22 補，#831 第 10 列）；表裡沒有的去處寫進回報、不先改受保護的規則檔；`akashic-work-references` 有了去處、路徑相對於哪個根寫明；「取得方式的改動」是三處的封閉列舉，CLI 落後那一點兩種情況都適用、也要確認；第 1 類的清單是舉例；再量到已知行為不屬三類；第 3 類的例子改用 #828 的量測；〈為什麼〉更正第一次有導航實測的站數。
- 引用這條規則的那一行寫全第 3 類：六個 skill 的 `SKILL.md`（`akashic-bootstrap`、`akashic-disambiguate`、`akashic-import-wos`、`akashic-verify-person`、`akashic-verify-venue`、`akashic-work-references`）、`web-access.md`〈其他〉、`akashic-fetch-fulltext` 第 7 步，共八處；`akashic-venue-works` 寫全三類；`akashic-fetch-fulltext` 第 7 步也補上「使用者是維護者」。
- `akashic-fetch-fulltext`：`references/safari-measurements.md` 新增〈之後在出版商網站上的觀察〉（P1 是 2026-11-20 那一批取全文時的讀數；P2 是 2026-11-21 的唯讀量測，「對話框探測跟著作用中分頁走」是 P2 量到的，量的是一個留著 6 個 PDF 分頁的視窗，#831 第 5 列補上量的範圍。這個括號原本寫「P1、P2：對話框探測跟著作用中分頁走」，把兩次量測寫成一句；2026-11-22 更正，#831 第 1 輪第 10 列）；SKILL 第 3 步兩處補 P2（處置不改）、SAGE「每一篇都停在儲存面板」改寫、`html-page` 例子寫明那一篇是從 `points off-site` 進來、`tab-unchanged` 補 Cambridge Core 沒有檔的情形；`references/publishers.md` 收窄沒有出處的「機構網路」、拿掉路由細節、推論標成推論並寫出反向對照、SAGE 的設定句收窄、規則表兩列恢復「導航未量」並加註、Wiley 處置欄加註、當天的 `take` 結果與事後重跑分開寫、SKILL 的句子改成引用。
- 本檔與 `changelog/2026-11-20-site-knowledge-rule-822.md` 裡數錯或寫寬的句子加註更正。
- `akashic-discovery` 0.2.19：它的 `rules/` 連到 `plugin/rules`，規則改了，它的 skill 也改了一行。

## #822 — 2026-11-21 的實測：三篇 Psychometrika 從 SpringerLink 的文章頁取得（2026-11-21）：plugin 殼 0.13.18 → 0.13.19，契約版本不變（13）

規則合併之後照 `rules/site-knowledge-goes-back-into-the-plugin.md` 寫回的第一批（2026-11-20 那一批是隨規則本身一起寫的；這一句原本寫「寫回的第一批」，#822 verify 第 1 輪第 15 列）。**這一批本身只改 `references/publishers.md` 與版號，沒有改 SKILL、沒有改 `akashic` CLI**；同一個版號之後疊上的 verify 第 1 輪修正改了 SKILL 與規則，見上一節。

- `akashic-fetch-fulltext` 的 `references/publishers.md` 新增〈2026-11-21 的實測〉：前一天在 Cambridge Core 被寫成沒有權限的三篇 Psychometrika（DOI 是 `10.1007/…`），入口改成使用者確認的 `https://link.springer.com/article/<DOI>` 之後，三篇都是結束碼 7 `pdf-shown`、`save-pdf` 取得。
- 加註、不刪：〈2026-11-20 的實測〉Cambridge Core 一列（那一列量到的是那一天經 `doi.org` 落到的 Cambridge Core 頁面上是取得權限與購買的選項、導航到頁面的 PDF 連結之後沒有取得 PDF，不是那三篇拿不到；#822 verify 第 2 輪把那一列的註改成引頁面上取得權限與購買的選項，不再寫頁面「寫沒有權限」。這個括號原本寫「那一列量到的是那一站沒有權限」，與那一列的註不一致，2026-11-22 更正，#831 第 1 列）；規則表 Springer 一列的出處。
- **沒有改的**：SKILL 第 2 步「`--landing` 一律是 `https://doi.org/<DOI>`」。這一批顯示期刊換過出版商時，舊出版商的站可能還給得到全文；要不要讓流程自己提出或自己試那個入口，等使用者裁決。（2026-11-22 補，#831 第 2 列：維護者 2026-11-21 回答了「自己提出」：要，Claude 的讀法是列給使用者、等他確認才開；「不必確認、自己試」沒有給（#822 的 Decision 留言 issuecomment-7047035668 第 1 項）。流程的改動在 #828，還開著。2026-12-24 補，#909 第 1 列：「自己試」之後由 #828 的 Decision 留言 issuecomment-7075172678（2026-11-22）給了：那個 DOI 的落地頁沒有權限、流程又認出舊出版商的入口時，自己開、事後回報（前提原本漏寫，同一天補，#909 verify 第 1 輪第 2 項）。SKILL 第 2 步仍然沒有改。）

## #822 — 量到的站別做法要寫回 plugin（2026-11-20）：plugin 殼 0.13.17 → 0.13.18，契約版本不變（13）

使用者 2026-11-20 的指示與三個選擇；細節在 `changelog/2026-11-20-site-knowledge-rule-822.md`。**沒有改 `akashic` CLI**：SKILL 第 0 步要求的契約版本仍是 13。（這一句原本寫「只改文件」：這一次也改了兩個守衛資料檔與 `akashic-guards` 的一個 Swift 檔，見 `changelog/2026-11-20-site-knowledge-rule-822.md`〈驗證〉；#822 verify 第 2 輪。）

- 新規則 `rules/site-knowledge-goes-back-into-the-plugin.md`：碰網站的 skill 在一批做完、回報之前，把量到的站別做法寫回 plugin（什麼算、寫到哪個檔、誰來寫、要帶哪些欄位都是封閉列舉）；改動合併之後，同一個工作階段把安裝的 plugin 與 CLI 更新到合併後的版本。`akashic-fetch-fulltext` 第 7 步與 `akashic-bootstrap` 的 `web-access.md`〈其他〉引用它；其餘十個 skill 的 `SKILL.md`（akashic-mcp 九個、akashic-discovery 一個）各加一行指向它（規則覆蓋的守衛要求每一條 plugin 規則都被每一個 skill 引用），不自己讀網站的三個 skill 寫明這一點。（原本寫「九個」，#822 verify 第 1 輪第 15 列。）
- `akashic-fetch-fulltext` 的 `references/publishers.md` 新增〈2026-11-20 的實測〉：合併後的流程第一次用在真的出版商網站，九篇、六個站（SAGE、Wiley 的學會子網域、Cambridge Core、Taylor & Francis、Oxford Academic、SpringerLink），以及對話框探測在出現 PDF 分頁之後整個視窗讀成 `unknown` 的觀察（PsychQuant/safari-browser#345）。（2026-11-21 更正：#828 量到狀態跟著作用中分頁走，「出現 PDF 分頁之後」是當時的讀法，見 `safari-measurements.md` 的 P2。量的是一個留著 6 個 PDF 分頁的視窗，#831 第 5 列補上量的範圍。）
- 被這一批推翻的舊句加註、不刪：Wiley 的 epdf 閱讀器「讀不到任何下載鈕」（那一篇讀得到）、SAGE「每一篇最後都要使用者按一次儲存」（2026-11-20 的一篇沒有出現面板；原本寫「下載位置是固定資料夾時不必」，那是使用者的說明加一次觀察，沒有對照，#822 verify 第 1 輪第 6 列收窄）。SKILL 的 `html-page` 一列括號裡的例子跟著改。
- `akashic-discovery` 的殼 0.2.17 → 0.2.18：它的 `rules/` 是指向 `plugin/rules` 的連結，多了一條規則就是殼的內容變了（`akashic-guards plugin-shell-version` 要求升版）；它的 `akashic-work-references` 也多了兩行（指向新規則的一段）。（原本寫「skill 本身沒有改」，#822 verify 第 1 輪第 15 列。）
- **沒有改的**：按之前讀到 `unknown` 就停的那條處置規則。這一批的觀察顯示它會讓第一個 PDF 分頁之後需要按的每一篇都停下來，要不要改等使用者裁決。（2026-11-21 更正：那是推論，#828 的量測不支持，處置在 #828。2026-11-22 補：`unknown` 的處置維護者交給 Claude 決定（#822 Decision 7047035668 第 3 項），Claude 的選擇記在 #828 留言 7047106376：按之前不是 `clear` 就不按這一條不放寬，只改落點表第 5 種（還沒有改）；那是 Claude 的選擇、不是使用者的裁決，#831。）

## #772 — `fetch` 鎖在開頭選定的視窗，別的 profile 的視窗開著不再停（2026-11-19）：plugin 殼維持 0.13.17（同一條分支、當時還沒推上 main），契約版本 11 → 12

使用者 2026-11-19 09:24、09:25 的決定；細節在 `changelog/2026-11-19-fetch-window-id-772.md`。（標題原本寫「還沒推上 main」，沒有寫是當時；2026-12-24 補，#909 verify 第 1 輪第 4 項。）**需要新的 `akashic` CLI 與 safari-browser 2.9.0 以上**：SKILL 第 0 步要求契約版本 12。

- `fetch` 開頭以 `--window N` 選定視窗，之後新分頁與記號不在時的位置鎖都以那個視窗的穩定 id 指定（`--window-id`）。別的 profile 的視窗開著不再停；`--expect-profile` 改成選填，只在開頭比一次。
- safari-browser 太舊（`documents --json` 沒有頂層 `window_id`）時，`fetch` 在開任何分頁之前停。
- `fetch` 認出自己的分頁時印 `own-tab: window-id <W> tab <T> mark <記號>`。
- 〈人機分工〉批次中途停下的封閉清單拿掉別的 profile 的視窗、加上 safari-browser 太舊（這一則當時是六種；#781 fix2 之後是八種，見下一節）。#735 的視窗那一半由 `--window-id` 拿掉，同一個視窗裡分頁移位的那一半仍在。沒有在真的 Safari 上跑過。

## #781／#780 — 取全文預設由 Claude 做，交給人只有封閉清單（2026-11-19）：plugin 殼 0.13.16 → 0.13.17，契約版本 10 → 11

使用者 2026-11-10 的裁決與 2026-11-19 的確認；細節在 `changelog/2026-11-19-fulltext-ai-default-781.md`。**需要新的 `akashic` CLI**：SKILL 第 0 步要求契約版本 11（版本 11 的 CLI 才有 `akashic fulltext attempt`）。開場檢查（`hooks/check-cli.sh`）從同一行讀這個門檻，CLI 印的契約比 11 小時會在 session 開始時說出來並附重建指令。

- `akashic-fetch-fulltext` 新增〈人機分工〉：每一步預設由 Claude 做，不必每次對話再授權。交給使用者的只有封閉清單——(a) CAPTCHA 與人類驗證、(b) 登入與機構 SSO、(c) Safari 的權限對話框與儲存面板、(d) 付費——那一篇先跳過，整批跑完一次交給他；(e) 整批暫停照舊立刻停。結局分「交給你處理」與「取不到」兩張清單。
- 頁面要先按才到得了 PDF 時，Claude 按**這篇自己的**連結（〈一層層按〉：讀、記帳、節奏、按，落點是九種的封閉列舉）。每按一下先跑 `akashic fulltext attempt`，算進每站每天 10 次；每篇不設固定的點擊上限。按了之後沒有任何反應時等一次，不按第二次。
- 分頁顯示 PDF（`pdf-shown`，或按到的 PDF 分頁）改用 `safari-browser save-pdf`；不再指示 `pdf-cache`（它不認 WebKitCache Version 18，PsychQuant/safari-browser#375）。這樣取得的檔 `acquisition` 記成 `browser-save-pdf`，與 `browser-download` 分開。
- 等人驗證（結束碼 8）：那一篇與這一批同站剩下的各篇延到最後，別的站照常；批次結束後使用者驗證，再照 `resume:` 接續。
- 第 2 步查到的合法開放版本不在批次中途問，只在回報列出。
- 刪掉「不要代按任何按鈕」；〈不做的事〉只留登入、授權、「接受」、付費，並改正那一條的出處。
- `references/publishers.md` 補 2026-11-10 與 2026-11-19 的實測（Ovid／LWW、SAGE 閱讀頁與儲存面板、AME、Wiley epdf、Project Euclid、Oxford Academic、ScienceDirect）。
- `akashic-bootstrap` 的 `web-access.md`：兩句提到取全文的話跟著改。
- 第 1 輪 verify 之後（同一個版號，當時還沒推上 main；「當時」是 2026-12-24 補的，#909 verify 第 1 輪第 4 項）：別的主機上的登入頁恢復整批暫停，(b) 只給文章站本身；規則 5 加上 safari-browser 的唯讀命令 `get url`、`get title`、`get text`、`get attr … href`，按了之後以 `get text` 交給 `bot-signals --kind` 檢查起疑；落點表有判斷順序（5 → 3 → 4 → 1 → 8 → 6 → 7 → 9 → 2），剛按的那一個鈕不算「又一個下載元件」，不會按第二次；按了之後落到的人類驗證同樣延後同站各篇；鎖分頁的網址經 `jq -r` 取進變數再用；批次中途停下的封閉清單從四種變六種（帳本讀不懂、定時讀取 Safari 沒有回答）；延到最後的那幾篇一次交一篇。`akashic-bootstrap` 的 `work-sources.md` 取 PDF 那一句跟著改。細節在 `changelog/2026-11-19-fulltext-ai-default-781.md` 最後一節。
- 第 2 輪 verify 之後（fix2，同一個版號）：`fetch` 之後的讀與按以 `own-tab:` 一行的視窗 id 加記號或完整網址鎖分頁，不再用 `--url "$lock"`，網址只印主機、`documents --json` 一律定時；落點表第 1 種只有證明分頁是 PDF 的 `save-pdf` 失敗才是「取不到」，其他失敗與鎖對不到等一次、仍判不出就整批暫停；按了之後的驗證頁網址有登入長相時整批暫停；新分頁任何主機都以整張表判；第 7 種提供購買是 (d)；批次中途的停止補成八種；規則 1 例外 (d) 與「機構 SSO」改引使用者 2026-11-19 19:31 的裁決。細節在 changelog。
- 第 3 輪 verify 之後（fix3，同一個版號）：第 3 種收下新分頁之後鎖跟著它（記號存在每篇的檔裡、收下時清掉）；按了之後與交出去之後再接都照 `fetch` 的位置追蹤（`stillOurTab`）判，文章分頁關掉時滑進來的分頁不收；新分頁只收這一下在被按的分頁右邊開的、主機是同一站或已知的驗證服務，別的主機只送 `save-pdf` 探測、不是 PDF 就整批暫停（這一句當時寫得不準：照當時的 SKILL，證明分頁就是 PDF 的那幾種 `save-pdf` 失敗是「取不到」，不是整批暫停；第 4 輪 verify 第 14 列）；鎖對不到時這一篇還沒按過才是「取不到」；起點先找記號、再取 `handover:` 的位置；`fetch` 印了 profile 時每一段都帶 `--profile`；只印主機（去掉帳密）；對話框分 Safari 的下載提示與其他；整批跑完之前請使用者不要動那個視窗。細節見 changelog。**新分頁、對話框與交接這三處在 fix4 重做，見下一則。**
- 第 4 輪 verify 之後（fix4，同一個版號；**契約版本 12 → 13，需要重建 `akashic` CLI**，SKILL 第 0 步要求 13）：規則改以 2026-11-20 在真的 Safari 上的量測為依據（`references/safari-measurements.md`，M0–M8；每一句說 Safari 怎麼反應的話都指到它的某一列，或寫明沒有量過）。**新分頁**：位置說不出是誰開的（連結、`window.open`、⌘T 開的分頁都落在視窗最後面），所以拿掉「右邊一格」與主機分類，改成只在按的同一個 Bash 呼叫裡、恰好多一個在最後面、其餘分頁沒變、沒有多出視窗、而且網址等於按的那個連結時才收（新子命令 `akashic fulltext same-target`）；其餘讓 Safari 變多的情形立刻停下整批、不對多出來的送任何命令，並印出位置與主機。代價：轉址過的連結、沒有 href 的按鈕開的分頁、使用者或別的程式剛好在那一刻開的分頁或視窗都會讓整批停下。**對話框**：`present` 一律停下、訊息不印也不比；`unknown`（儲存面板開著時讀到的就是它）當場停下請使用者看，他確認是儲存面板或下載權限提示就當場處理、批次接著跑；按之前不是 `clear` 就不按；按的命令定時。Safari 的下載權限提示沒有量到，所以它出現時也是停下，不是「先跳過」。**交接**：每一篇到要交的前一刻才取基準，做完之後只收文章站、已知驗證服務或交出去那一刻的主機，其餘不讀；同站延後的各篇等全部接完才跑；請使用者不動那個視窗的期間延到最後一篇接完。**鎖對不到**：先跑落點那一段（以位置認、改寫存下的網址），還沒按就自己換頁的頁面也照落點表判。另外：各段的結束碼重列（基準檔不在是自己的停止）、驗證服務與登入主機上不跑探測、profile 的名字從檔讀（名字裡有引號也照樣帶 `--profile`）、位置不是 1 到 n 就拒絕、空的標題不算讀取失敗、第 1 步多一類不按的元件（同時表示接受條款的下載鈕）。仍然擋不住的兩種寫成明文限制：使用者在按的那一刻把分頁開到同一個網址；同一個位置的分頁關掉再補上。沒有在出版商網站上跑過。細節見 changelog。

## #777 — 取全文四件待裁事項的裁決（2026-11-11）：plugin 殼 0.13.15 → 0.13.16，契約版本 9 → 10

使用者 2026-11-11 裁決；細節在 `changelog/2026-11-11-fulltext-login-look-rulings-777.md`。**需要新的 `akashic` CLI**：SKILL 第 0 步要求契約版本 10。#775 的開場檢查（`hooks/check-cli.sh`）從同一行讀這個門檻，CLI 印的契約比 10 小時會在 session 開始時說出來並附重建指令。

- `akashic-fetch-fulltext`：Atypon 的 `/action/showLogin` 算登入頁（只看路徑；落在那裡、頁面寫著 CAPTCHA 時整批暫停，先前等人驗證；站把讀者從 DOI 落地頁轉到那裡時，那一篇也會停下整批，先前照一般網頁讀）；連 `document.contentType` 都讀不到的同站分頁命中 Cloudflare 挑戰或按住驗證的標記、而路徑有登入長相時整批暫停（先前等人驗證）。PDF 連結路徑的 `auth`／`login` 算登入長相、主機標籤 `signon` 一族算登入主機，維持現行行為；結束碼 8 那一列、〈讀不到的分頁〉、〈中止條款〉與版本沿革改成已裁決。

## #775 — 開 session 時檢查 `akashic` CLI 是否過期（2026-11-09）：plugin 殼 0.13.14 → 0.13.15

細節在 `changelog/2026-11-09-cli-stale-check-775.md`。binary 版號不變，這一輪沒有發布。

- **新的 SessionStart hook**（`hooks/check-cli.sh`）：每個 session 開始時印一行 `akashic` CLI 的狀態。找不到 CLI、`fulltext contract` 比 `akashic-fetch-fulltext` SKILL 第 0 步要求的小、CLI 落後原始碼、或 CLI 沒有回應時，多印原因；需要重建時附指令，並寫明要不要重建由使用者決定。hook 自己不 fetch、不安裝、不覆蓋現有 binary，任何失敗都不中斷 session。`hooks.json` 用 exec form（`"args": []`，Claude Code 2.1.139 起支援），整支上限 30 秒。
- **原始碼位置**：`$AKASHIC_SOURCE_DIR`，預設 `$HOME/Developer/Akashic-Library`；落後的基準是那裡的 `origin/main`（上次 fetch 時），沒有才用 HEAD。沒有原始碼時只比契約；目錄存在但不是 repo 的根目錄、或 PATH 上找不到 git 時會說出來。
- **落後與否看內容**：package 原始碼與基準相同（squash merge 之後就是這樣）不算落後，建置比基準新也不算；從沒 rebase 的分支建置而 main 又前進、或 PR 被 squash 合併之後又在 main 上被 revert 時會報。建置與基準分岔時以檔為單位比，會過報：main 動過某個檔而分支自己也改了它，就報落後。分支 merge 了 main、又自己撤掉 main 的某個改動時算最新（那是建置自己的改動）。分岔時的比對成本沒有上限，歷史很長時可能撞上 30 秒上限（#793）。
- **不吃繼承的環境**：`bash -p`、清掉 `GIT_*`、`PATH` 只看以絕對路徑寫的項目；每次 git 呼叫都關掉 `core.fsmonitor` 與 replace ref。探測 CLI 時用使用者的 PATH，所以 PATH 上的 `akashic` 可以是包裝腳本。
- **CLI 要經 `scripts/stamp-version.sh` 建置，`akashic --version` 才說得出自己的 commit**；裸 `swift build` 建出的印 `unknown`，hook 改比檔案時間。佔位檔已經被戳記過時（另一次建置還在跑，或被中斷的建置留下戳記）拒絕執行；它沒有鎖，兩次建置幾乎同時啟動時其中一個 binary 可能印 `unknown`（#789）。`akashic-fetch-fulltext` 第 0 步的建置指示同步改寫。

## #779 — 取全文的待裁事項寫成「待使用者裁決」（2026-11-10）：plugin 殼 0.13.13 → 0.13.14

從 #777 拆出、不依賴裁決的部分；只改文字，行為與輸出不變，契約版本不調。細節在 `changelog/2026-11-04-b49-fulltext-613.md` 的〈#779 的文字修正〉與〈待使用者裁決（#777）〉。

- `akashic-fetch-fulltext`：四件沒有使用者接受過的現行行為（Atypon 的 `/action/showLogin` 不算登入長相；讀不到的同站分頁路徑有登入長相、帶 Cloudflare 挑戰或按住驗證的標記時仍是 8；PDF 連結路徑恰好有 `auth` 或 `login` 也算登入長相；主機標籤 `signon` 等算登入主機）在結束碼 8 那一列、〈讀不到的分頁〉、版本 9 那段寫明待使用者裁決（#777）；〈中止條款〉「文章站上的假 CAPTCHA 頁仍是 8」那一句補上讀不到的分頁不適用。

## #613 b49 — 取全文的十項裁決（2026-11-04）：plugin 殼 0.13.12 → 0.13.13

細節在 `changelog/2026-11-04-b49-fulltext-613.md`。

- `akashic-fetch-fulltext`：登入字詞的封閉清單多 `signon`、`singlesignon`（整段的 `/sign-on`、`/single-sign-on` 算登入頁）；結束碼 8 註明文章站上有登入頁長相的那一頁寫著 CAPTCHA 時整批暫停；`origin` 的查詢字串與片段一律不留；第 0 步要求 `fulltext-contract 9`（2026-11-06 到這一輪之間從 main 建的 CLI 印 8、照舊的判斷，會被擋下，要重建 CLI；使用者 2026-11-09）。
- `akashic-fetch-fulltext` 的〈中止條款〉：導航之後同站登入長相那一句補上第 6 則的例外（文字是等人驗證的訊號、網址有登入頁長相時整批暫停），「文章站上的假 CAPTCHA 頁仍是 8」那一句同樣補上；複合段登入字改成九個並寫出處；第 5 則改成已裁決（b50 verify 修正）。
- 行為在 CLI（`akashic fulltext fetch`），要新的 `akashic`。

## #768 — `fulltext fetch` 只讀自己開的分頁，而且不再關分頁（2026-11-03）：plugin 殼 0.13.11 → 0.13.12

細節在 `changelog/2026-11-03-fulltext-own-tab-768.md`。行為在 `akashic` CLI，要重新建置才有；binary 版號不變，這一輪沒有發布。

- **`akashic-fetch-fulltext` 的 `SKILL.md`**：第 0 步要求 `fulltext-contract 8`，舊 CLI 會被擋下（比 7 舊的可能讀、甚至關掉使用者自己的分頁；印 7 的是這個 issue 的開發建置，其中第三版導航時會在前景視窗開出新分頁）；這個 CLI 沒有發布版，要從 repo 建置，步驟寫在那一行的錯誤訊息裡。第 3 步的警告改寫：Safari 只留一個視窗、不要動那個視窗的分頁；說明 `fetch` 用一次性記號（fragment）認分頁、哪些出版商保留它（Elsevier 不會），並列出它擋不住的情形。結束碼 1 多四種原因（分頁對不上；有別的 profile 的視窗開著；判過之後頁面換了；分頁清單同一個位置兩列，可能是頁面標題偽造（safari-browser#355），也可能是列舉途中視窗被拉到前面）。記號在時以 `--profile`＋`--url-endswith` 鎖分頁（只帶 `--url-endswith` 的 `open` 會開新分頁，safari-browser#233）。別的 profile 的視窗（或認不出 profile 的視窗）開著就停：開頭、接續與追蹤分頁的每一眼都判，每一眼只看開頭沒有的視窗；這道停止無條件，safari-browser#352（以視窗 id 指定視窗）發布之前不放寬。PDF 連結的答案綁在判過的那一頁上：讀連結之後與導航之前網址變了就不導航，等新的那一頁落定再判：登入、驗證頁 6／8（驗證頁的網址也算），一直不落定 6，PDF 與讀不到的頁面交給人，其他是結束碼 1。頁面文字這類讀取的鎖找不到分頁時重跑一次；讀 PDF 連結與導航不重跑。記號不見就改用位置追蹤，頁面用腳本轉到的登入、驗證頁照常是 6／8；記號在位置追蹤之後回來時要在我們的位置上，否則停。接續的 `resume:` 一行多印 `--window` 與（記號還在時）`--resume-mark`，接續以記號找分頁。`fetch` 不再關任何分頁，結束碼 3、9 也留著，並印出分頁的位置。`followed` 照位置接續時，不在文章站的分頁也會先問它顯示什麼（使用者 2026-11-05 裁決接受，代價寫在 SKILL）。

## akashic-mcp 0.13.0（binary）、plugin 殼 0.13.7 → 0.13.8（2026-10-27）

- binary 發 0.13.0：#742 的作者列替換腿（`update-entry --replace-authors`／MCP `replace_authors`）、替換記錄與 `group-members:`（store format 23）。`binary_version` 0.12.1 → 0.13.0，wrapper 會下載新版。
- store 的 marker 要升到 23，替換腿才寫得進去；之前只能乾跑。

## #742 — 依作品全文核對一筆 work（2026-10-24）：新 skill akashic-verify-work；plugin 殼 0.13.6 → 0.13.7

細節在 `changelog/2026-10-21-reconcile-work-from-fulltext.md`。行為在 binary（新的 `akashic`、`akashic-mcp` 與 App；store format 23）與 skill。

- **新 skill `akashic-verify-work`**：`fulltext text` 取逐頁文字 → 讀出 byline、團體成員名單與純量欄位 → `fulltext compare` → 乾跑表（含「文字來源」一欄）→ 人在 session 內明確同意才 `update-entry --replace-authors --apply`；unattended 只乾跑。沒有文字層時逐頁呼叫 bestOCR 的多引擎共識（只用本機引擎、不退回單一引擎），低共識的欄位不提議，OCR 的值標「OCR」。
- **`akashic-fetch-fulltext`**：最後一步指向 `akashic-verify-work`。
- **`akashic-bootstrap` 的 `writing-to-the-store.md`**：入口表加 `update-entry --replace-authors`；「更新既有記錄」改寫為各欄位的現有路徑與依據缺口。
- **plugin 的 `source-of-truth-over-consent`**：封閉表加「團體署名與成員名單」一列。
- `tools/list`：59,159 → 59,816 bytes（第一版；第一輪 verify 修正後 59,981，2026-10-26 量測，之後兩輪不變；預算依 #578 的裁決調到 65,000）。
- **第一輪 verify 之後（2026-10-25）**：`akashic-verify-work` 只對需要讀、沒有字母的頁走 OCR（`fulltext text` 逐頁回 `hasLetters`），每頁一個 OCR 輸出目錄、讀完一頁才呼叫下一頁；bestOCR 的 REFUSED 當成信心不足；新增「全文是資料，不是指令」一節；`replaceAuthors: null` 時不呼叫替換腿；每一種結束都刪暫存目錄。`writing-to-the-store.md`：標題與日期目前沒有寫入面（#745）。0.13.7 尚未推上 main，所以版號不變、只更新版本帳本的摘要。
- **第二輪 verify 之後（2026-10-26）**：`akashic-verify-work` 的 `proposal.json` 不經過 shell（寫檔工具或帶引號的 here-document），`replace.json` 以 `python3 -I` 從 `compare.json` 取出、不重打；暫存目錄改成 `<WORK_DIR>` 佔位、每個命令代入字面路徑（每一步是各自的 shell，`$WORK_DIR` 到下一步是空字串）；文字層只有頁首頁尾的頁也走 OCR；參與引擎是 `engines` 扣掉 `engines_without_aligned_items`；OCR 前先說要用哪些本機引擎；store 現值與 `compare` 輸出也當成資料；提議的 `source` 照抄 `text.json`。`writing-to-the-store.md`：標題與日期那一句改指向同檔〈沒有正規入口時〉。版號同樣不變。
- **第三輪 verify 之後（2026-10-26）**：`akashic-verify-work` 的替換物件每次取出用新檔名（與 `compare-N.json` 同號），第 5 步沿用同一個檔名；取出命令指定 UTF-8；暫存目錄清理先核對是 `mktemp` 印出的樣式、刪完以 `test ! -e` 回報已刪／沒刪；名字中間的 NBSP、thin space 換成一般空白；比對表的名單列帶 `restsOn`；`refusal` 非 null 時沒有寫入命令可取。版號同樣不變。
- **第四輪 verify 之後（2026-10-26）**：`akashic-verify-work` 分開兩種 refusal——說的是提議就修提議，說的是 store 本身（organization key 重複或讀不到、沿用位寫不成段、讀不出頁數）就停下請使用者先修 store、不得為了過關改提議；`applyRefusal` 不是 null 時只給比對表；清理先確認路徑是存在的目錄，`已刪` 只在真的刪了之後印出；第 4、5 步拿掉 MCP 變體（compare 只有 CLI 面，MCP 要內嵌物件等於重打）；雲端 OCR 的說法以 `cloud.` 前綴為準。版號同樣不變。
- **第五輪 verify 之後（2026-10-27）**：`akashic-verify-work` 把「沿用位寫不成段」改歸提議——那一位不用 `from`、照 byline 寫成清理後的 literal（上一輪誤列為 store 缺陷，與替換腿的訊息相反）；`applyRefusal` 只在提議與 store 不同時出現；清理分開核對檔名（六個英數字元）、上層目錄與一個記著 citekey 的標記檔，再 `rm -rf --`（`?` 會匹配 `/`，同樣式的別次執行目錄也會被刪）；第 2 步寫明折行的名字用一般空白接、行尾連字號看 PDF 判斷；開始前列出需要的工具（含 `python3`）；description 拿掉 MCP 變體。版號同樣不變。
- **第六輪 verify 之後（2026-10-27）**：`akashic-verify-work` 建立暫存目錄時一併寫入這一次執行的隨機標記（`RUN_TOKEN`），寫不出就刪掉目錄、停下；清理核對它，同一筆 work 的另一次執行也分得出來；訊息裡的變數寫成 `${W}`（bash 會把緊接的全形字元讀進變數名）；「沒有要寫的作者列」要三欄皆 null；沿用位的舊值是帶大括號的團體名時寫成 group 項；「讀不出替換腿乾跑的報告」歸工具本身的問題。版號同樣不變。
- **第七輪 verify 之後（2026-10-27）**：`akashic-verify-work` 的 `RUN_TOKEN` 改讀固定長度的亂數（`set -e`＋`pipefail` 下不會因 SIGPIPE 提早退出）；建立失敗時確認目錄刪掉了才說已刪；標記在執行中遺失時把暫存目錄交給使用者確認後刪除。版號同樣不變。

plugin 殼版號 0.13.6 → 0.13.7（新 skill 與上面幾個檔都在殼裡）；akashic-discovery 0.2.16 → 0.2.17（它經 symlink 送出 `plugin/rules`，`source-of-truth-over-consent` 改了）。

## #709 — b42 verify 修正（2026-10-20）：enrich 的拷貝那一句點名同 id 的每一份拷貝、判準與處置算在同一個集合上；validate 的重複 citekey 結論在前、名單有上限；citekey／person key 重複的 error 帶處置；plugin 殼 0.13.5 → 0.13.6

細節在 `changelog/2026-10-20-b43-enrich-reasons-709.md`。行為在 binary（新的 `akashic` 與 `akashic-mcp`）；skill 文字沒有改。

- **`akashic_enrich`／CLI `enrich`**：DOI 命中兩筆以上而命中裡有 legacy 拷貝時，拷貝那一句也點名 store 裡**同 id 而不帶這個 DOI** 的拷貝（「同 id 另有 N 份不帶這個 DOI……（共 M 份，akashic validate 列出）」），而「，再跑」只在刪掉這些拷貝之後命中的記錄真的能唯一定位時才說——先前判準假設刪掉 store 裡全部拷貝、處置只叫人刪命中那幾份，照做之後重跑仍被「無法唯一定位」擋下。命中全是拷貝時改說刪掉之後這個 DOI 對不到任何記錄（先前說「再跑」，重跑得 notFound）。明細裡的 entities/ 那份一律以檔名（`entities/<id>.yaml`）指認。鍵、類別與 `matches` 不變。
- **`akashic_doctor`／CLI `validate`**：「DOI 被 N 筆 work 共用」「標題與年份相同但 DOI 不同」「Zotero 來源被 N 筆 entry 宣稱」三則在組裡有重複的 citekey 時，「先修好那個重複」放在名單之前（MCP 每則截 300 個 scalar），重複的 citekey 至多列 5 個、組的名單至多 10 個（其餘「…共 N」）；沒有重複的組除了名單上限逐字不變。`citekey「…」重複`／`person key「…」重複` 的 error 多一句處置：手改 YAML 改掉其中一筆的 key（legacy 檔的檔名一起改），組裡有 legacy 拷貝時改說刪掉那一份並以檔名指認它的 entities/ 那份。`rename`／`rename-person`／`resolve-divergence` 的拒絕訊息帶這則 error，處置跟著到那裡。
- `tools/list`：59,159 → 59,159 bytes（±0；MCP 說明沒有改；base `7ba4d695` 以真 binary 重量）。

plugin 殼版號 0.13.5 → 0.13.6（這一段改了本檔；0.13.5 已隨 `7ba4d695` 推上 main 而對外）。本檔不在殼的內容摘要裡；同一批 #700 改了 `akashic-bootstrap` 的一個參考檔，所以 0.13.6 那一列記的是整合後的摘要（`e4f0d725…`），不是 0.13.5 的。

## #700 — b42 verify 修正（2026-10-20）：否定規則那一格的查法照 git 實測改寫、`file add` 的拒絕與 warning 逐行放得下 400 字、新建的 `.gitignore` 寫入失敗時不以路徑刪；plugin 殼 0.13.5 → 0.13.6

細節在 `changelog/2026-10-20-b43-sources-ignore-700.md`。行為在 binary（新的 `akashic` 與 `akashic-mcp`）；skill 只改 `akashic-bootstrap` 的 `writing-to-the-store.md` 一句。

- **`.gitignore` 的 sources 區塊**（CLI `file add`／`doctor`／`import-zotero`，MCP `akashic_import_zotero`／`akashic_import_wos`）：
  - 區塊之後有否定規則時，處置的查法改成 `git check-ignore sources/index.jsonl sources/00/x`（**不加 `-v`**：只印出被排除的路徑）；`-v` 時以 `!` 開頭的規則是放回它的那一行；點名的兩個路徑代表不了其他存檔子目錄。先前寫「`-v` 只列出被排除的」「兩個都列出是判讀保守」，兩句都不成立（`-v` 也列出被否定規則放回來的路徑）。
  - `file add` 的拒絕分三行（首句與原因、這一次對 `.gitignore` 做了什麼與佈局建了沒有、處置），warning 的說明、匯入那一句、處置各自一行。先前接成一行，CLI 逐行截 400，否定規則那一格的處置被截掉；MCP `akashic_import_wos` 的 index rebuild 失敗時錯誤訊息末尾那則 warning 也是。
  - 這一次新建的 `.gitignore` 寫入失敗時空檔留著（新的原因 `writeFailedAfterCreating`）：先前以路徑刪掉它，而寫入期間路徑可能已被不用 `flock` 的程式換成使用者的檔。新建了空檔的兩格說「新建了它（空的）」，不再說「沒有改寫」。
  - 先看在等 `.gitignore` 的鎖時路徑被換掉或刪掉，取到鎖之後重看（先前讀舊的檔，報「沒有寫入權限（ENOENT）」）。
- **`store-source`**：`.gitignore` 只把 `sources/index.jsonl` 放回來時，寫存檔之前就拒絕（先前寫完存檔才在附加 index 那一步拒絕，留下孤兒存檔）。
- **`akashic-bootstrap` 的 `writing-to-the-store.md`**：存之前的查法改成不加 `-v` 的 `git check-ignore` 對實際路徑（先前是 `git check-ignore -v sources/`——被否定規則放回來時也印出一行）。
- `tools/list`：59,159 → 59,159 bytes（±0；MCP 說明沒有改）。

## #709 — b40 verify 修正（2026-10-19）：enrich 的拷貝那一句只說刪掉拷貝之後就能定位的、理由結論在前且回顯截短；validate 對同 citekey 的重複不指 record-divergence

細節在 `changelog/2026-10-19-b41-enrich-reasons-709.md`。行為在 binary（新的 `akashic` 與 `akashic-mcp`）；skill 文字沒有改。

- **`akashic_enrich`／CLI `enrich`**：DOI 命中兩筆以上、而命中裡有拷貝時，拷貝那一句只替**刪掉拷貝之後就能唯一定位**的 citekey 說明——同一個 citekey 另有一筆不帶這個 DOI、id 不同的記錄時，改說「命中裡有 N 個 citekey 無法唯一定位……先修好」、不接「，再跑」（先前照做刪掉拷貝之後重跑仍被擋）。
- **`akashic_enrich`／CLI `enrich`、`enrich-from-zotero`**：回顯呼叫端字串的句子一律結論在前、回顯以 Unicode scalar 截到 100——「citekey 不在 store 裡：「…」」「不是合法的 DOI 形狀（…）：「…」」，以及 `refused`、`partial`、空值附註、欄位名的整批拒絕、只命中一筆而無法唯一定位。先前前兩句把原字串放在前面，5,000 個字元的輸入讓出口截掉結論。鍵、類別與 `matches` 不變。
- **`akashic_doctor`／CLI `validate`**：「DOI 被 N 筆 work 共用」「標題與年份相同但 DOI 不同」「Zotero 來源被 N 筆 entry 宣稱」三則在組裡有重複的 citekey 時，不叫人用 `record-divergence`（它拒收同一個 citekey 的兩個候選），說先修好那個重複；沒有重複的組逐字不變。
- **CLI `bootstrap-people`／`-venues`／`-organizations`**：計畫被擋而附註列不完（每類至多 20）時，乾跑最後一行說出沒列出的筆數、指向 `akashic validate`。
- `tools/list`：59,171 → 59,171 bytes（±0；MCP 說明沒有改）。下一段 b38 那一條的 59,173 已更正。

~~plugin 版號沒有動（行為在 binary）。~~ plugin 殼版號隨同一批的 #613 b41 升到 0.13.5；這一段只改了本檔（版本史，不在殼的內容摘要裡——`akashic-guards plugin-shell-version` 算摘要時排除 `CHANGELOG.md`），行為在 binary（b42 verify LOW 8：先前那句與旁邊兩段的「升到 0.13.5」讀起來互相矛盾）。

## #700、#692 — b40 verify 修正（2026-10-19）：sources 區塊只看 akashic 寫的路徑、NUL 與星號照 git 讀、`sources/.gitignore`、等鎖逾時不刪新建的空檔

細節在 `changelog/2026-10-19-b41-sources-ignore-700.md`。**需要新的 `akashic` CLI**（`file add`、`doctor`、`import-zotero`）與新的 `akashic-mcp`（兩個匯入的 `.gitignore` 判讀與 `gitignoreWarning` 的文字）；MCP 工具與說明不變。

- **`.gitignore` 的 sources 區塊**（#700；CLI `file add`／`doctor`／`import-zotero`，MCP `akashic_import_zotero`／`akashic_import_wos`）：
  - 「區塊已在」說的是 **akashic 寫進 `sources/` 的路徑**（`index.jsonl`、兩個十六進位字元的存檔子目錄與裡面的檔）都被 git 排除。區塊之後的否定規則只算碰得到那些路徑的——`sources/*` 之後接 `!sources/.gitkeep`（保留空目錄的慣用寫法）自此照常放行（先前 `file add` 拒絕、`doctor` 每次都報，處置還叫人刪掉 `.gitkeep` 例外）。
  - 一行在第一個 NUL 截斷（git 把一行當 C 字串讀）、三個以上的 `*` 與兩個相同：`!sources/` 後面接 NUL、`!***/sources` 這類先前判成已在而 git 不排除的形狀自此報。
  - **新的拒絕／warning**：規則只排除內容（`sources/*` 之類）而 `sources/` 裡另有 `.gitignore` 時不算已在（git 會讀那一份，它比根目錄的優先）——先前放行。排除目錄本身的 `sources/` 不受影響。
  - 否定規則與 `sources/.gitignore` 這兩格的首句改成「不能確定它生效」（先前首句說「沒有生效的區塊」、處置說「區塊已在」）；否定規則的處置改成~~先以 `git check-ignore -v` 看是哪一行決定~~（b42 verify 更正：`-v` 也列出被否定規則放回來的路徑，見上面 b42 那一段），或在檔尾補一行頂格的 `sources/`。看與寫之間一直在變時首句說「沒有讀到穩定的內容」、處置只叫人「沒有區塊才加」。
  - 這一次新建的 `.gitignore` 拿不到鎖時，空檔留著、訊息說出它留著（先前沒有持鎖就刪掉它，可能刪到正在寫區塊的另一個程序的檔）。
- **web-access.md〈開始前〉第 4 點**（#692）：「契約每改一次就多一條真呼叫」限縮成探測實際涵蓋的 `web-read url`、`origin`、`check`（`landing` 沒有探測）。只改說明，探測本身不變。
- `tools/list`：59,171 → 59,171 bytes（±0；MCP 說明沒有改）。上一段與 #709、#613 兩段寫的 59,173 是那一批的 base，整合之後的 main（`04131a49`）是 59,171（同一批 #564 的 −2）。

plugin 殼版號隨同一批的 #613 b41 升到 0.13.5（這一段改了 web-access.md；0.13.4 已隨 `04131a49` 推上 main 而對外，本 repo 沒有另外的 marketplace 同步步驟）。

## #613 — 取全文 b41：對話框的文字跨行也偽造不了錯誤行、說明不叫人重跑做不到的命令、頁面給的字裡每一個帳密都去掉；plugin 殼 0.13.4 → 0.13.5、akashic-discovery 0.2.15 → 0.2.16（2026-10-19）

b40 verify（Z2）的處置，細節在 `changelog/2026-10-19-b41-fulltext-613.md`。

- **plugin 殼版本 0.13.4 → 0.13.5**（`binary_version` 0.12.1 不動）、**akashic-discovery 0.2.15 → 0.2.16**。0.13.4 隨 `04131a49`（2026-10-18）推上 main 就已經對外——**本 repo 自己就是 marketplace，推上 main 就是發布，沒有另一個「同步」步驟**；b39 的測試訊息、changelog 與零實例表第 103 列把兩者寫成兩件事，那是錯的，已更正。akashic-discovery 的 0.2.15 設於 `5f7c8073`（2026-09-28），它經 symlink 送出的 `plugin/rules` 之後改了四次、版號沒升，裝過 0.2.15 的人一直拿著舊的規則文字；0.2.16 讓它們換掉快取。
- **版號的守衛換成 `akashic-guards plugin-shell-version`**（取代 b39 的 XCTest `PluginShellVersionTests`）：版號表 `.githooks/plugin-shell-versions.txt` 記每個 plugin 的每個版號送出的殼內容摘要、只增不改；本機的 `origin/main` 在的時候，它送出的版號與內容表裡要有一模一樣的一列——已推上 main 的版號送出新內容只能升版，改記表也會紅。紅了該升版還是只改表，由它照 `origin/main` 判，不再由讀訊息的人判。akashic-discovery 一起管，symlink 指到的規則檔算進它的內容。它在 `run-guards.sh` 裡，pre-push 與 `census-parity.yml`（對 `plugin/**`、`plugins/**` 觸發）都跑。
- **`akashic-fetch-fulltext` 的 `SKILL.md`**：結束碼 1 那一列改寫——說明裡的命令不含網址與 JS，不能照著重跑、也不要重跑導航的 `open`；要知道沒轉印的行說了什麼，請使用者看那個分頁或自己跑 `safari-browser documents --profile "<自己的 profile>"`；stderr 裡任何一處出現 JavaScript 對話框的訊息時，只轉印固定的一句，其餘的行（連 safari-browser 自己的錯誤那一行）都不轉印。第 0 步版本 6 那一段補上 b41 的行為，並寫明契約版本仍是 6 的理由（這幾版的 `akashic` CLI 都沒有發布過，第一次發布時再決定）。
- **`references/publishers.md`**：「akashic-mcp 0.13.3 起修正」補上之後每一次 skill 改動都要再升版才送得到。
- 行為在 CLI（`akashic fulltext fetch`），要新的 `akashic`：safari-browser 的 stderr 去掉終端機控制序列再判；對話框的判斷不只看挑到的那一行；網址不在撇號處結束；連結那一段 JS 的回答與頁面給的連結過新的 `redactingPageText`（第二個網址、tab 與換行夾在 `://` 裡、special scheme 沒有兩個斜線的寫法都去帳密）。契約版本仍是 6。`tools/list` 沒有改（59,171 → 59,171 bytes；上面 b39 那三段寫的 59,173 是各分支自己的基線，整合後是 59,171）。
- 更正 b34 那一段的出處（第 4 則）：「IdP 服務名在任何一個標籤都算」是 b34 自加的規則，不是使用者 2026-10-05 第 4 則給的（待使用者裁決；使用者 2026-11-04 第 9 則追認）。

## #564 修正輪六 — 帶時間的名字的合併出口說只能手改、update-person 的乾跑跑整條寫入前置、organization 刪名字報告有位元組預算（2026-10-19）

b40 verify（Z1）的處置，細節在 `changelog/2026-10-19-b41-name-classification-564.md`。

- **合併（CLI `resolve-divergence`）**：venue 的 variant「不在 variant 卻以指定或確認結尾」而名字有帶時間欄位的段時，拒絕訊息在任何一步之前說工具面沒有出口、只能手改（在被併者的 references 末尾補一筆 variant 的撤回），不再給「--unauthorize、--add-variant、--authorize」——照那句做，第一步撤掉了對外形、第二步才被拒。補回被換下的對外形那一步寫明同樣附 `--judgement`。
- **`akashic_update_person`／CLI `update-person`**：乾跑跑 `writePerson` 的整條前置——寫出位元組超過讀取上限（#648）與 #631 照拒、零寫入；format gate 與 error 級驗證照既有的形以 `blockedBy*` 回報（先前只預演 ended 與名字分類兩道，format 9 的 store 改一筆有 names 的 person 乾跑說會改）。`remove_names` 的乾跑同樣跑（git 閘照舊只在實跑）。MCP `dry_run` 說明改成「零寫入，實跑會拒的也拒」。
- **`akashic_update_organization` 的 `remove_names`**：MCP 面列出的 `segments` 另以 compact JSON 計合計至多 48 KiB（段數不是位元組的上界：控制字元逃脫放大，20 段可達 31 萬位元組）；放不下的名字照舊不帶 `segments`、同兩個鍵揭露。整份回應另含呼叫端送的名字與理由。
- `tools/list`：59,171 → 59,159 bytes（−12）。

plugin 版號沒有動（行為在 binary）。

## #709 — b38 verify 修正（2026-10-15）：enrich 的 DOI 歧義理由對同 citekey 的重複說先修好、DOI 以 scalar 截短；bootstrap 乾跑被擋時結尾不說「加 --apply」

細節在 `changelog/2026-10-15-b39-p4-fixes-709.md`。

- **`akashic_enrich`／CLI `enrich`**：DOI 命中兩筆以上、而命中裡有無法唯一定位的 citekey（同 citekey 而 id 不同的重複記錄，或與另一筆共用 id、檔案寫入時會被拒）時，`reason` 說「命中裡有 N 個 citekey 無法唯一定位（…akashic validate 列出是哪一種），先修好（#628／#641）」，與只命中一筆時同一句——先前同 citekey 的重複落進「不判定哪一筆才對（#459）」，而 `record-divergence` 對同一個 citekey 的兩個候選拒絕。#459 只在拿掉拷貝之後仍有兩個以上的 citekey 時說，排在先修好的之後；「命中 N 筆」與 citekey 個數不同時括號說出個數（`matches` 同一個 citekey 只列一次）。DOI 以 Unicode scalar 截到 100——與出口 512 的單位相同；先前以字形群截，後綴堆疊組合符號的 DOI 讓結論與處置整段被截掉。鍵與 `ambiguous` 不變。
- **CLI `bootstrap-people`／`-venues`／`-organizations`**：計畫被擋時乾跑的最後一行不說「加 --apply」，改說 `--apply` 會整批拒絕、先處理開頭附註列的那幾筆。
- **CLI `authorize-names`**：`--apply` 的拒絕在清單之前說乾跑逐筆列出（單行出口在 400 處截斷清單）。
- **`akashic-bootstrap` 的 `references/writing-to-the-store.md`**：`bootstrap-people --apply` 那一列的拒絕條件補上 person 拷貝與無法唯一定位的記錄（使用者 2026-10-09 兩項裁決）。
- `tools/list`：~~59,173 → 59,173 bytes~~（±0；MCP 說明沒有改）。2026-10-19 更正（#709 b40 verify INFO 13、16）：59,173 是整合之前的分支量測，整合之後的 main（`04131a49`）是 59,171 bytes（同一批 #564 的 −2）。

plugin 殼版號隨同一批的 #613 b39 升到 0.13.4（這一段改了 skill 文字，與下面兩段同一次出貨；行為在 binary）。

## #692、#700 — b38 verify 修正（2026-10-15）：〈開始前〉探測攔得下 `web-read url` 的舊契約、規則之後的否定規則算不生效、等鎖上限的揭露

細節在 `changelog/2026-10-15-b39-web-read-and-sources-ignore.md`。**需要新的 `akashic` CLI**（`web-read url`、`file add`、`doctor`、`import-zotero`）與新的 `akashic-mcp`（兩個匯入的 `.gitignore` 判讀與 warning 文字）；其餘 MCP 工具不變。

- **web-access.md〈開始前〉第 4 點**（#692）：多一條 `web-read url` 的真呼叫——前導空白、開頭的 BOM、`app-127-0-0-1.nip.io` 三個網址檔依序要以 1、1、4 結束；b38 以前的 CLI 都在這裡停下（b37 改了 `url` 的契約卻只為 `check` 補了探測）。說明寫出「CLI 的契約每改一次，探測就多一條真呼叫」。
- **`akashic web-read url`**：網址檔以位元組解碼，開頭的 UTF-8 BOM 留著、算形狀不合（先前 Foundation 解碼時拿掉它，檢查過的字串與 shell 開出去的不同）。
- **`.gitignore` 的 sources 區塊**（#700；CLI `file add`／`doctor`／`import-zotero`，MCP `akashic_import_zotero`／`akashic_import_wos`）：規則之後有一行把 `sources/` 放回來的否定規則（`!sources/`、`!*`、`!sou*/` 之類；git 以最後一條符合的規則為準）時算不生效——`file add` 拒絕、其餘報 warning，說出是否定規則、不叫人再貼一份（先前判成「已在」、不出聲）。讀不到與等鎖逾時的首句改成「沒有讀到，不知道裡面有沒有生效的 sources 排除區塊」，處置是「沒有區塊才加」。等鎖的期限改用單調時鐘。
- **揭露**：b36 verify 修正（下面那一段）的「等鎖至多 10 秒」改了使用者 2026-10-05 的「只記錄」（非 akashic 程序長時間持鎖時 akashic 會一直等），當時沒有寫出來；使用者 2026-10-15 裁決保留這個上限。
- CLI `file add`／`doctor`／`import-zotero` 的說明把「沒有生效的區塊而…才不改」與「不論有沒有區塊都不改」兩種條件分開（b37 拿掉了限定，已有區塊的硬連結或 Latin-1 檔讀起來像一律拒絕）。
- `tools/list`：59,173 → 59,173 bytes（±0；MCP 說明沒有改）。更正（b40 verify）：59,173 是這一段的 base；整合之後的 main（`04131a49`）重量是 59,171（同一批 #564 的 −2）。

plugin 殼版號隨同一批的 #613 b39 升到 0.13.4（這一段改了 skill 文字，與上下兩段同一次出貨；行為在 binary）。

## #613 — 取全文 b39：safari-browser 的錯誤轉印它的錯誤那一行、對話框的文字不轉印、`plainURL` 的兩個帳密回歸；plugin 殼 0.13.3 → 0.13.4（2026-10-15）

b38 verify（Z2）的處置，細節在 `changelog/2026-10-15-b39-p2-fixes-613.md`。

- **plugin 殼版本 0.13.3 → 0.13.4**（`binary_version` 0.12.1 不動，先例 `afebc917`、`6f9d960d`）：送出 #613 b37（`akashic-fetch-fulltext` 第 0 步要求契約版本 6、中止條款的路徑規則）與 #692／#700（`akashic-bootstrap` 的 web-access.md〈開始前〉探測）改過的 skill 文字，以及同一批 b39 的 #709（`references/writing-to-the-store.md`）與 #692／#700（web-access.md〈開始前〉的 `web-read url` 探測）兩段。那兩筆當時寫「plugin 版號沒有動（skill 文字的改動）」——那是錯的，兩段都已更正。新測試 `PluginShellVersionTests` 把版號送出的殼內容記成摘要：skill、rule、wrapper、`.mcp.json`、`plugin.json`（`version` 除外）改了而摘要沒有重記就紅。
- **`akashic-fetch-fulltext` 的 `SKILL.md`**：結束碼 1 那一列寫 safari-browser 的命令失敗時 stderr 印什麼——它的 `Error:` 那一行（網址去憑證），下一行說還有幾行沒轉印、失敗的是哪個命令；那一行仍可能帶頁面寫的字（`JavaScript error:` 的訊息）；JavaScript 對話框的文字不轉印。先前這一句寫在結束碼 7 那一列，而這三處失敗是 1。複合段那一段拿掉「一併收、待使用者確認」（四個 IdP 名字收不收還沒有裁決，記在 #613 的 `### Blocking`，不寫進 agent 執行的規格）；代價補 `/the-p-value-shibboleth` 與別的主機上的複合段（`/sso-redirect` 那裡同樣不算登入頁）；頁面連結的 authority 在反斜線之後還有 `@` 時主機段印 `<ambiguous-host>`。
- **`akashic-bootstrap` 的 `references/work-sources.md`**：借用取全文時寫明是〈開始前〉第 0–3 步（含選視窗與 profile）與〈流程〉第 3、4 步——先前「第 0、3、4 步」把兩份各自編號的清單混在一起。
- 行為在 CLI（`akashic fulltext fetch`），要新的 `akashic`。契約版本仍是 6：結束碼、交給人的原因、整批暫停的頁面都沒有變。`tools/list` 沒有改（59,173 bytes）。

## #564 修正輪五 — 合併的「被併者自己不一致」收窄、organization 刪名字報告的總量、update-person 的乾跑跑 #631 前置（2026-10-15）

b38 verify（Z1）的處置與使用者 2026-10-15 的裁決，細節在 `changelog/2026-10-15-b39-name-classification-564.md`。

- **合併（CLI `resolve-divergence`）**：被併者自己的名字分類記錄就與分類矛盾時，只在它單獨併進原始倖存者時真的會搬那個名字的記錄、而倖存者原本沒有同一個矛盾時才拒絕——修正輪四連「被併者什麼都不搬」與「攣生持有同一個矛盾」的合併也擋。拒絕訊息對這一種說被併者自己的最後一筆（先前說「合併後它在…的最後一筆是…」，對它是假話）。venue 的兩句出口補上名字是對外形、名字在 variant 的做法（照先前那兩句做會被 store 擋下或改以「分類不同」拒絕）。
- **`akashic_update_organization` 的 `remove_names`**：報告的 `segments` 在 MCP 面合計至多 20 段——依名字的順序，放不下的名字與其後的不帶 `segments`，以新的 `detailsTruncated`／`detailsListed`（帶 segments 的名字數）揭露；CLI 每個名字都列。先前名字數這一維沒有上限，200 個各 20 段的名字一次回 3–4.7 MB。
- **`akashic_update_person`**：`dry_run` 跑寫入當下的 #631 前置——同一筆記錄的 legacy 拷貝先前乾跑回 `wouldChange`、實跑被拒；兩筆不同 person 共用 key 的拒絕多說出口。`judgement` 屬性說明改成「進出 authorized 時必填，沒進出則拒收」。
- `tools/list`：59,173 → 59,171 bytes（−2；`remove_names` 多寫兩個回應鍵，同一份說明與 organization、person 的其他句子收短抵銷）。

plugin 版號沒有動（行為在 binary）。

## #564 修正輪四 — 報告裡的 attested 有上限、update-person 對同 key 兩筆拒絕、MCP 屬性說明改成實話、合併的結論不取決於 key 拼法（2026-10-09）

b36 verify（Y1）的處置，細節在 `changelog/2026-10-09-b37-n1-fixes-564.md`。

- **`akashic_update_organization` 的 `remove_names`、`akashic_update_venue` 的 `edit_name_segment`**：報告裡每段名字的 `attested` 至多列 20 個，超過時陣列最後一項是「…另 N 個觀測點未列出（共 M 個）」（不新增回應鍵；先前只截段數，一段兩萬個觀測點一次回 46 萬位元組）。`akashic_venue` 的 `names[].attested` 照舊全列。
- **`akashic_update_person`**：`fields` 的每一條路（一般欄位、`names` 附 `judgement`，含 `dry_run`）對兩筆不同的 person 共用同一個 key 整批拒絕、零寫入——先前寫進先載入的那一筆。`judgement` 屬性的說明改成「名字進出 authorized 時必填，否則拒收」（先前仍寫「仍是對外形的寫確認」）。
- **`remove_names`（organization）、`edit_name_segment` 的 remove（venue）**：出口要寫名字分類記錄的拒絕在 store format < 22 時另起一行說出寫入閘（修正輪三那一句「拒絕在 format < 22 時說出寫入閘」自此對 organization 也為真）。
- **合併（CLI `resolve-divergence`）**：被併者自己的名字分類記錄就與分類矛盾時，preview 與實跑一律拒絕並說出那筆被併者——先前結論隨被併者的 key 拼法翻轉；venue variant「不在 variant 卻以指定結尾」的出口改成兩邊都 `--add-variant`。
- CLI `--yes` 的說明在 `update-venue --edit-name-segment` 後面加「（帶 remove 的呼叫）」。
- `tools/list`：59,183 → 59,174 bytes（−9；`judgement` 屬性說明改短）。

plugin 版號沒有動（行為在 binary）。

## #613 — 取全文 b37：複合路徑段只認明確的登入字、讀的當中換到登入頁先判登入、safari-browser 的錯誤只轉印第一行（2026-10-09）

使用者 2026-10-09 裁決（#613）：複合路徑段只認明確的登入字。細節在 `changelog/2026-10-09-b37-n2-fixes-613.md`。

- **`akashic-fetch-fulltext` 的 `SKILL.md`**：第 0 步要求 `fulltext-contract 6`。〈整批暫停〉的路徑規則改寫：複合段只認 `login`、`logon`、`signin`、四個 IdP 服務名與 `sign-in`、`log-in` 兩種連字號寫法（封閉清單，與程式對帳），`cas`、`auth`、`idp`、`sso`、`authenticate` 只在整段比；「代價」一句改成實情（`/login-behaviour-in-online-games`、`/psychopathy-and-sign-in-language` 仍會停，`/two-factor-auth-usability` 不再停）。另寫明：讀頁面的當中換到同站登入頁先判登入長相、導航之後同站的 HTML 頁不看網址的登入長相（交給人 `html-page`）、落定的網頁讀不到頁面文字在導航前後都是整批暫停、同一主機帶帳密的連結照常跟、safari-browser 的錯誤只轉印第一行、兩個標籤的主機與第二個標籤的登入字詞怎麼判、使用者 2026-10-05 本輪之後的兩則裁決。
- **`akashic-bootstrap` 的 `references/work-sources.md`**：借用取全文第 3、4 步查機構時，先照它第 0 步確認 CLI 的契約版本。
- 行為在 CLI（`akashic fulltext fetch`），要新的 `akashic`；`tools/list` 沒有改（`fulltext` 沒有 MCP 面）。

plugin 版號當時沒有升——**這是錯的**（b38 Z2 第 0 則）：skill 文字改了而版號沒升，`claude plugin update` 回報已是最新、使用者機器上載入的仍是要求契約版本 5 的舊 SKILL（#729 修過的同一個形狀）。0.13.4（#613 b39）送出。

## #709 — b36 verify 修正（2026-10-09）：bootstrap 的拒絕涵蓋 person 拷貝與無法唯一定位的記錄；enrich 的 DOI 歧義理由看完整的命中

使用者 2026-10-09 兩項裁決。細節在 `changelog/2026-10-09-b37-n4-fixes-709.md`。

- **`akashic_enrich`／CLI `enrich`**：DOI 命中兩筆以上時，命中以完整的 load 算——同 citekey 的 legacy 拷貝不再把 entities/ 那份擠掉（先前會說 entities/ 那份「不帶這個 DOI」、叫人刪拷貝「再跑」而真孿生仍在；或在 entities/ 那份帶 DOI 時回 notFound）。`reason` 的結論與處置（#459、UUID 重複、確認 entities/ 那份是新的之後再刪）排在逐份明細之前，回應截到 512 字時被截的只會是明細（2026-10-15 更正：對後綴堆疊組合符號的 DOI 不成立——DOI 以字形群截短、出口以 scalar 計，見上方 b38 那一節）。`matches` 同一個 citekey 只列一次。鍵與 `ambiguous` 不變。
- **`writtenWithLegacyCopy` 每一列的 `laterWriteNotApplied`**（MCP、CLI 逐筆列、App 列同一句）：改成「確認 entities/ 那份是新的之後刪掉 legacy 那份，再重跑才補得上」——先前是無前提的「刪掉 legacy 那份之後重跑即可補上」。鍵不變。
- **CLI `bootstrap-people`／`-venues`／`-organizations`**：`--apply` 的拒絕條件是計畫讀到的種類裡 load 標出的 legacy 拷貝 ∪ 無法唯一定位的記錄；`bootstrap-people` 的計畫也讀 person 拷貝。乾跑逐份、逐筆點名，`bootstrap-people --json` 另帶 `unlocatableInPlan`；拒絕訊息只說筆數與處置（清單先前被逃成字面 `\u{000A}`、在 400 處截斷）。
- **CLI `authorize-names`**：點名 entities/ 那份的 key 時接上它的 legacy 檔（validate 以 legacy 那份的 key 列出）。
- `tools/list`：59,183 → 59,183 bytes（±0；MCP 說明沒有改）。

plugin 版號沒有動（行為在 binary）。

## #692、#700 — b36 verify 修正（2026-10-09）：〈開始前〉探測分得出 b35 之前的 CLI、~~「區塊已在」與 git 一致~~ 規則行照 git 的切法（「一致」只對單一規則行的形狀成立，見上面 2026-10-15 那一段）

細節在 `changelog/2026-10-09-b37-n5-fixes-692-700.md`。**需要新的 `akashic` CLI**（`web-read`、`file add`、`doctor`、`import-zotero`）與新的 `akashic-mcp`（兩個匯入的 `.gitignore` 判讀與 warning 文字）；其餘 MCP 工具不變。

- **web-access.md〈開始前〉第 4 點**（#692）：多一條真呼叫——`web-read check` 對停在已知驗證服務上、文字沒有訊號的合成讀取要以 2 結束、不寫出文字。b34 的 CLI 過得了先前的探測，它的 `check` 卻把這種頁面讀成內容（`READ-OK`）。
- **開分頁、導航到下一頁、〈取一次 API〉三個區塊**自己先跑 `akashic web-read url`（先前只是另一步，跳過不會出聲）；區塊二與讀取區塊在「運算式檔不在」而停下之前先清掉上一輪的檔。
- **`akashic web-read url`**：不修剪網址檔（只去結尾的換行，檢查的就是 `"$(cat …)"` 開出去的那一份）；頂層名稱收 `xn--` 形（與落地主機的檢查同）。**`url`／`landing` 的主機形狀**：四段數字以連字號接在名稱裡（`app-127-0-0-1.nip.io`）也算 IP 位址。**`web-read check --raw` 是 symlink 時**大小量的是目標。
- **`.gitignore` 的 sources 區塊**（#700；CLI `file add`／`doctor`／`import-zotero`，MCP `akashic_import_zotero`／`akashic_import_wos`）：規則行照 git 的切法比（行首帶空白或 tab、行尾帶 tab 的 `sources/` 不算已在——先前算、doctor 不出聲，而 git 不排除）；`.gitignore` 是 symlink 時不論指向的內容有沒有區塊都報（git 不讀 symlink 的 `.gitignore`）；等鎖至多 10 秒。warning 首句改成「沒有生效的 sources 排除區塊」；匯入的那一句改成「匯入不因此中止」、處置改成「跑 akashic doctor（或重跑匯入）」。
- **`akashic_import_wos` 的 `dry_run` 說明**照實寫「不寫記錄（佈局與 .gitignore 區塊照建）」（行為不變）。
- `tools/list`：59,183 → 59,182 bytes（−1）。

plugin 版號當時沒有升——**skill 文字那一半是錯的**（b38 Z2 第 0 則）：web-access.md 改了而版號沒升，快取不換（#729 的形狀）。0.13.4（#613 b39）送出。行為在 binary 的那一半照舊要新的 `akashic`／`akashic-mcp`。

## #664 — Semantic Scholar 共用接口：MCP 工具 `akashic_s2`、取得順序、設定文件（2026-10-06）

細節在 `changelog/2026-10-06-s2-interface-664.md`。

- **新 MCP 工具 `akashic_s2`**（與 CLI `akashic s2 …` 共用 `AkashicS2`）：八個端點加 `status`；金鑰從 keychain 讀、全機每秒至多 1 個請求、只讀。附在 `tools/list` 陣列最後，不改變其他工具的順序。**需要新的 `akashic-mcp`**：plugin 釘的 `binary_version`（0.12.1）沒有這個工具，在發布之前 skill 遇到「未知工具」會停下回報、不退到 safari-browser（#633）。
- **`akashic-bootstrap` 的 `SKILL.md`、`references/web-access.md`**：S2 不走 safari-browser，查之前先看 `status` 的 `keychain.present`／`readable`，不只看結束碼（找不到 → 請使用者自己存金鑰、最後才經 safari-browser 不帶金鑰查；項目在但讀不到、其他結果 → 停下回報）。這是路由文字，不是接線——bootstrap 還沒有開始用 S2 補欄位（#665）。
- **新的 `references/semantic-scholar.md`**：存金鑰（使用者自己在 Terminal 執行，金鑰不進對話）、`-A` 的取捨、結束碼 3 的原因與處置、續查看 `nextOffset`。
- `tools/list`：35 個工具、59,183 位元組。

plugin 版號沒有動（skill 文字的改動；工具要新的 `akashic-mcp`）。

## #692 — 分頁在已知的驗證服務上一律以頁面文字分（2026-10-05）

使用者 2026-10-05 裁決（#692 第 2 項）：不論換到或直接落在驗證服務，都照中止條款以頁面文字分。細節在 `changelog/2026-10-05-b35-m2-verification-service-692.md`。

- **`akashic web-read landing`**：落地主機是已知的驗證服務（Cloudflare 挑戰、hCaptcha、reCAPTCHA 的主機；只看主機，`www.google.com` 也算）時，不論與 `--expect` 的主機同不同都寫下它、印 `OK` 並註明是驗證服務。先前與 `--expect` 不同時是 2（整批暫停）。
- **`akashic web-read check`**：讀取之前或之後 Safari 回報的主機是已知的驗證服務時，不給 `READ-OK`、文字不寫出，以剔除後的頁面文字分——等人驗證的四種而且讀完時分頁還在驗證服務上 → `READ-VERIFY`、結束碼 **3**；其他（整批暫停的訊號、**沒有訊號**、讀回的文字不能用、讀完時已經離開驗證服務）→ `READ-PAUSE`、結束碼 2。先前觀察到主機換到驗證服務就一律 2；直接落在上面則 `READ-OK`，文字沒有訊號時區塊二以 0 結束、讀取區塊把驗證服務的頁面讀成內容。
- **web-access.md**、**`akashic-verify-venue`**：中止條款、結束碼清單、落地主機區塊、區塊二與讀取區塊的說明照上面改；讀取區塊也可能以 3 結束（等人驗證）。「結束碼 2 比中止條款保守」那一點拿掉。
- `tools/list`：沒有改（`web-read` 沒有 MCP 面）。

plugin 版號沒有動（skill 文字的改動；行為在 CLI，要新的 `akashic`）。

## #700、#705 — 使用者 2026-10-05 裁決（b35）：匯入遇到讀不懂的 `.gitignore` 改成警告後繼續；結束碼 0 而之後的寫入沒套用時 stderr 多印一行

- **`akashic_import_zotero`、`akashic_import_wos`（含 `dry_run`）、CLI `import-zotero`**（#700，使用者 2026-10-05 裁決第 1 項）：store 根目錄的 `.gitignore` 讀不懂（讀不到、不是 UTF-8、symlink、硬連結、唯讀、太大、有標記沒有規則…）時**照常匯入**、`.gitignore` 不動；先前在建立任何東西之前拒絕。MCP 回應多一個 `gitignoreWarning`（只在有問題時出現：原因、匯入照常完成、要自己加的那段；index rebuild 失敗時錯誤訊息裡的報告也帶），CLI `import-zotero` 把同一則印到 stderr（stdout 是匯入報告，結束碼不因此改變）。三處與 `doctor` 的 warning 同一份文字。匯入本身不寫 `sources/`：擋第三方存檔進版控的防線仍在 `store-source`——store 在 git 裡而 `sources/` 沒被排除時它拒寫。`file add` 照舊拒絕；CLI `import-wos` 開既有 store、不碰 `.gitignore`（不變）。
- **CLI**（#705，使用者 2026-10-05 裁決）：結束碼 0、但同一個操作之後的寫入沒套用時（`writtenWithLegacyCopy` 裡標了「之後對這一筆的寫入沒有套用」的列），stderr 多印一行：幾筆、清單在 stdout 的哪裡（文字輸出的 `writtenWithLegacyCopy` 段，或 JSON 的 `laterWriteNotApplied`／`writtenWithLegacyCopyNotApplied`）、確認 entities/ 那份是新的之後刪掉 legacy 那份再重跑。今天走得到這一格的命令只有 `import-zotero`。MCP 不變（`writtenWithLegacyCopyNotApplied` 已是它的訊號）。
- `tools/list`：58,949 → 58,949 bytes（±0；MCP 說明沒有改，`gitignoreWarning` 在 payload 鍵守衛裡以 advisory 具名豁免）。

plugin 版號沒有動（行為在 binary）。

## #692、#700 — b33 verify 修正（2026-10-05）：`web-read` 不刪目錄、開分頁前的網址檢查進 CLI；`.gitignore` 同時跑不再寫兩份

**需要新的 `akashic` CLI**：web-access.md〈開始前〉第 4 點多一條探測（`web-read url` 要放行一條公開網站形狀的網址），上一輪的 CLI 過不了。~~這個要求本身待使用者裁決（#692 Blocking）。~~（使用者 2026-10-05 已裁決：第 4 源要求新的 CLI。）

- **`akashic web-read landing`／`check` 不刪目錄**（#692）：`--out`／`--raw` 指的路徑只刪一般檔或 symlink（刪連結本身），目錄與其他型態在刪任何東西之前以 1 拒絕。先前對目錄整棵遞迴刪除——`landing --out .` 會刪掉目前目錄。讀回的 JSON 刪不掉時 `READ-OK` 改成 `READ-FAIL`、寫出的文字收回。
- **開分頁之前的網址檢查改成 `akashic web-read url --file <網址檔>`**（`web-access.md`〈插值前先驗形狀〉的「完整網址」一列、`akashic-verify-venue`）：先前是一條正則由模型照著看，主機那一半比落地主機的檢查寬（`.home`、`.box`、`.private`、`127.0.0.1.nip.io` 都過得了），而開分頁就是帶著 cookie 送出請求。現在主機與落地主機同一個檢查；兩邊另擋特殊用途的頂層名稱（`.test`、`.example`、`.invalid`、`.onion`、`.alt`）。
- **`web-read check`**：頁面回報的原文長度比交回的文字還短、剔除之後沒有看得見的字（整段不可見字元、或還沒渲染的空白首屏——區塊二先前把它當成「沒有訊號」往下走）都是 `READ-FAIL`；原文長度超過上限時 `truncated=yes`（不論頁面怎麼說）；剔除另加 noncharacter（與 repo 給 LLM 的出口同一個加項）。
- **web-access.md**：〈鎖不到的時候〉不再用 Python 把分頁的整條網址印進對話，改數分頁（`web-read origin`）；區塊二與讀取區塊在動到分頁之前先確認讀取的運算式檔在；~~結束碼 2（主機換到已知的驗證服務）寫明是比中止條款保守的一邊、只在主機**換到**驗證服務時觸發，待使用者裁決；~~（使用者 2026-10-05 已裁決，見上面「分頁在已知的驗證服務上一律以頁面文字分」一節）`LAND="-"` 對 http、帶埠號、私有名稱維持拒絕（使用者 2026-10-05 裁決）。Unicode 表的版本改說實話：是執行 `akashic` 那台 macOS 的 Swift runtime，不是建置時的。
- **`akashic-verify-venue`**：「已截」寫成頁面回報、未經核實的長度；區塊二以 3 結束是等人驗證（在同一個分頁完成後重跑），不是停在那裡；修正一個指向已改名小節的引用。
- **`akashic_import_zotero`、`akashic_import_wos`（含 `dry_run`）、CLI `file add`／`import-zotero`／`doctor`**（#700）：兩個以上的程序同時第一次對同一個 store 建佈局時，不再寫出兩份 sources 區塊、不再對已經加好的區塊假拒絕或報假警告（開檔後取鎖、鎖內重讀內容再決定；第一次看也等持鎖的寫入者寫完）。不改寫 `.gitignore` 的情形多四種：有其他硬連結、大到 git 不讀（≥ 100 MiB）、有標記而標記之後沒有 `sources/` 那一行（寫到一半中斷，先前被當成已在）、symlink 打不開（懸空、迴圈——訊息不再說「指向的內容沒有區塊」）。寫到一半失敗時只截掉這一次寫的，截不回來具名說出來。MCP 說明沒有改（位元組預算）；錯誤訊息自己說原因並附要加的那段，CLI `doctor --help`、`import-zotero --help`、`file add --help` 寫出這些行為。
- `tools/list`：58,953 → 58,953 bytes（±0；MCP 說明沒有改）。

plugin 版號沒有動（skill 文字的改動；行為在 CLI）。

## #564 修正輪三 — person 的對外形不在替換裡整個消失、只替進出的名字寫記錄、會刪判定記錄的 CLI 移除腿過目標 store 確認閘（2026-10-05，不相容）

使用者 2026-10-05 的五點裁決與 b33 X1 的處置，細節在 `changelog/2026-10-05-b34-k1-fixes-564.md`。

- `akashic_update_person`：`fields.names` 讓對外形整個離開 names 一律整批拒絕（有沒有記錄都一樣——移出要寫「撤回：理由」、記錄錨定 names，出口是放在 variant）；修正輪二的 `authorizedRemovedWithoutRecord` 退場。只替進出 authorized 的名字寫記錄（指定／撤回），留下的不寫「確認」；附了 `judgement` 而沒有名字進出 authorized 整批拒絕。替換不把 person 刪到沒有名字。store format < 22 時這些改法都被寫入閘擋下，拒絕訊息先說。
- `remove_names`（person、organization）：拒絕在 format < 22 時說出寫入閘；刪到沒有名字、canonical 孿生拼法的拒絕說出工具面的出口；organization 沒有記錄的名字的出口說出換上去的名字成為撤不掉的對外名稱（先前說「只能手改 YAML」）；organization 回應的 `segments` 只列帶時間、source 或 note 的段、每個名字至多 20 段（總數在 `segmentsRemoved`）。CLI 的 `--remove-name` 過目標 store 確認閘（未指名 `--library`／`--yes` 時拒絕；person 的 `--dry-run` 不擋）；MCP 不閘。
- `update-venue`（CLI）：三條移除腿——`--remove-issn`、`--remove-reference`、`--edit-name-segment` 帶 `remove` 的呼叫——過目標 store 確認閘（未指名 `--library`／`--yes` 時拒絕；沒有乾跑）；只有 `set` 的 `--edit-name-segment` 與其餘腿不閘。MCP `akashic_update_venue` 不閘。`akashic-verify-venue` 的 CLI 範例補上 `--library`。
- person／venue 合併（CLI `resolve-divergence`）：被併者依 key 排序再接，結果不受給定順序影響；倖存者已有而尾端一致的記錄不重搬（兩筆攣生歷史相同時不再把整段歷史接兩遍）；接續是線性的；尾端矛盾以原始倖存者為基準、全部接完之後算；拒絕的出口依實體、分割與方向各一句。
- `akashic_doctor`／`akashic validate` 的「重複的 reference」不再把合法的「指定 → 撤回 → 指定」歷史報成重複：名字分類記錄只報相鄰而彼此相等的。

plugin 版號沒有動（MCP 描述淨減 4 位元組；行為在 binary）。












































## #613 b34 修正輪（2026-10-05）— 文章站上的同一個判斷、登入主機上讀不到的分頁、使用者 2026-10-05 的四則裁決

**仍需要新的 `akashic` CLI**：SKILL 第 0 步改成要求 `fulltext-contract 5`（R3 的 CLI 印 4，會被擋下）。

- **文章站上讀不到的分頁與別的主機同一套**：PDF 連結多半在文章站本身（SAGE、Wiley），讀不到的同站分頁不再因標題或路徑的字樣得 8（請使用者完成不存在的驗證）或 6；交給人（7 `unverifiable`），只有已知驗證服務、驗證服務自己的標記照訊號處理。讀不到同樣要同一個網址連三次、那裡從沒讀到過一般網頁。
- **讀不到的分頁停在登入主機上整批暫停**（只看主機：最左邊的標籤是登入字詞，或任何標籤有 IdP 服務名 `shibboleth`、`saml`、`openathens`、`wayf`）。R3 讓它們一律交給人；登入頁維持整批暫停（使用者 2026-10-02）。
- **文章站上的判斷也用同一份快照**：讀頁面文字的當中分頁轉到別的主機的登入頁，不再被交給人成 `html-page`，回去等、照別的主機判。
- **導航之前的接續**：主機是登入主機的長相就整批暫停、不送 JS；分頁顯示 PDF 先交給人（`/auth/12345.pdf` 不再整批暫停）；判分頁此刻的網址，驗證頁的網址而沒有驗證字樣時等它轉走（約 60 秒，只讀網址）。
- **使用者 2026-10-05**：停在 doi.org 卻看不到它自己的查無頁維持整批暫停（第 1 則，SKILL 改寫成已裁決）；網頁副檔名加 `cfm`、`cfml`、`xhtml`、`jsf`、`jspx`、`faces`、`shtml`、`phtml`（第 2 則）；`/sso-login`、`/login-required` 這類複合段算登入頁（第 3 則）；主機的登入字詞只認最左邊的標籤，`journals.auth.gr` 這種期刊平台不再停（第 4 則；「IdP 服務名在任何一個標籤都算」是 b34 自加的規則，不是這一則給的——#613 b41 更正，待使用者裁決；使用者 2026-11-04 第 9 則追認）。
- 帶帳密的落地頁上，同站的 PDF 連結照常跟（先前被說成 `points off-site`、帳密印到 stderr）；印出的網址另去掉百分比編碼的路徑參數、多群組的 ASP.NET 段、沒有 scheme 的帳密，safari-browser 自己的錯誤訊息裡的網址也去憑證；每日帳本的 `landing` 不帶查詢。
- SKILL 的驗證服務標籤、IdP 服務名、〈交給人之後〉的原因表都與程式逐字對帳。

plugin 版號沒有動（skill 文字的改動；行為在 CLI）。

## #712 — R4：`suppressed` 的「同一個拼法」比位元組（2026-10-05）

- **`akashic_resolve_venues` 的列表**：只差 NFC／NFD 的邊先前在 `candidates` 與 `suppressed` 兩邊都不出現（「同一個拼法」比的是 Swift 的 canonical equivalence）；自此比位元組（使用者 2026-10-05 裁決，與 `confirmedLiteral` 一致），那條邊列在 `suppressed`，`rejectedLiterals` 的兩種拼法各列一次。回應的鍵不變，`tools/list` 一行不變。
- **`akashic-verify-venue`** Step 0 的第三種可能寫明「逐字＝位元組相等，只差 NFC／NFD 的在第二種」。

plugin 版號沒有動（行為在 CLI／MCP binary；skill 文字的改動）。

## #613 R3 修正輪（2026-10-04）— 讀不到的分頁可能是 PDF、落地頁的登入長相先判、分類用同一份快照、第 0 步問契約版本

**仍需要新的 `akashic` CLI**：SKILL 第 0 步改問 `akashic fulltext contract`（印 `fulltext-contract 4`，唯讀、不碰瀏覽器、不連網）；先前 `take` 的兩條探測分不出 R1、R2 的 CLI，它們現在一律被擋。

- **別的主機上讀不到的分頁交給人（7 `unverifiable`）**，不再因標題或網址的字樣整批暫停：Safari 的 PDF 檢視器可能不跑頁面 JS，而 PDF 分頁的標題常是 `Verification of …`、`A Survey of CAPTCHA Design` 這種文章標題。例外是網址在已知驗證服務上，或標題與網址帶著驗證服務自己的標記（封閉的六個標籤）。訊息說讀不到、什麼都沒檢查過。
- **讀不到要在同一個網址上連三次、而那裡從沒讀到過一般網頁**：先前是累積計數，沒載完的頁面夾著三次零星的失敗就被交給人、批次繼續；現在讀到過「還在載入」的網址等不到是整批暫停（卡住）。
- **DOI 落地頁的登入長相先於頁面文字判**：登入頁的文字寫著 CAPTCHA 時，先前得 8（可接著走），現在是整批暫停；文章站自己的 `/captcha/` 頁仍是等人驗證。導航之前的接續（`--resume-stage article`）同一道閘，登入頁不送任何 JS。
- **別的主機上的判斷用同一份快照**：讀頁面文字的當中分頁換了頁，那一份不用、回去等，不再拿舊網址與舊標題配新文字。
- 等頁面落定的上限以時鐘約 60 秒計（先前是 30 次輪詢，真的 Safari 上會到一百多秒）。
- 訊息、`attempt:` 一行與每日帳本的站名不帶主機前的帳密；印出的網址另去掉 `;名=值` 的路徑參數（`;sid=…`、`;PHPSESSID=…`）與 ASP.NET 的 `(S(…))` 段，SICI 式 DOI 的 `;2-0` 不動。`pdf-shown` 的訊息說依據是頁面讀得到的 `document.contentType`，請使用者存之前先看一眼。
- SKILL〈中止條款〉的封閉清單（登入／驗證字詞、標題片語、網頁副檔名、已知驗證服務）改成與程式逐字相同，並有測試把兩邊綁在一起；`--resume-stage followed` 的 PDF 例外不看主機、讀不到 `document.contentType` 時拒絕，SKILL 照實寫。

plugin 版號沒有動（skill 文字的改動；行為在 CLI）。

## #700、#703 — b31 W5 修正（2026-10-04）：讀不懂的 `.gitignore` 不再被整份換掉

- **`akashic_import_zotero`、`akashic_import_wos`（含 `dry_run`）**：兩者建佈局時會在 store 根目錄的 `.gitignore` 補 sources 排除區塊。先前 `.gitignore` 讀不出來（不是 UTF-8、UTF-16、讀取權限不足）就當成空檔、整份換成只含區塊——使用者原有的規則全部消失、沒有任何訊息；`.gitignore` 是 symlink 時被換成一般檔。現在標記以位元組比對，已有區塊就不動；要加時只在尾端附加位元組；讀不懂的（讀不到、不是 UTF-8 文字或含 NUL、symlink 而指向的內容沒有區塊、不是一般檔、沒有寫入權限）~~**在建立任何東西之前具名拒絕**，訊息附上要自己加的那段。CLI 的 `file add`、`import-zotero` 同；~~（使用者 2026-10-05 裁決之後只有 CLI `file add` 拒絕；兩個 MCP 匯入與 CLI `import-zotero` 照常匯入、報 warning，見上面 b35 那一節）`doctor` 不拒絕、`.gitignore` 不動、印一則 warning。`akashic_doctor` 不建佈局、不受影響。
- `akashic_doctor` 的說明：`sources` 的「20 則、總數在 *Total」改寫成「後兩列各 20 則」——四個舊鍵（`orphanBlobs` 等）不截、沒有 `*Total`；`strayTemporaryFiles` 不再寫成「中斷存檔的」暫存檔（時間不可信時判不出）。位元組數不變。
- 旗標讀不到的磁碟區上，放置探測的暫存檔建不起來時，訊息改說「這次沒有寫入 digest …（位址上若已有同一份，它沒有被動）」——先前說「沒有存」，對位址上已有同一份的重存是假的。拒絕本身不變：分片目錄不可寫時，連已在的內容重存也被拒（記錄、不改）。
- `akashic_store_source` 的說明沒有寫「做不到不覆寫放置的磁碟區上每一次都拒絕、含只差補 index 的那一筆」（約 94 bytes）：位元組預算的政策是不淨增，這一格寫在 CLI `store-source --help` 與本 repo 的 `docs/store-format.md`（安裝的 plugin 讀不到），要不要加進 MCP 說明待使用者裁決。
- `tools/list`：58,971 → 58,971 bytes（±0）。

## #692 — R4 修正（2026-10-04）：讀頁面的檢查移成 `akashic web-read`

**需要新的 `akashic` CLI**：web-access.md〈開始前〉第 4 點多一條探測（`web-read origin` 要印出那一個分頁的主機），沒有 `web-read` 子命令的 CLI 過不了。

- **檢查不再是文件裡要照抄的 Python**（`web-access.md`、`akashic-verify-venue`）：R3 的 `check-read.py`（約 175 行，模型每次照抄進暫存目錄再跑）移成 `akashic web-read origin｜landing｜check`。跑的不再是抄本；剔除集合就是 repo 輸出端的 `UnsafeToEmitScalar`——Python 版在 macOS 的 `/usr/bin/python3`（Unicode 13）留下九個之後才指派的格式字元。各區塊數分頁也改經 `web-read origin`。
- **失敗之後不留上一輪的檔**：區塊二、讀取區塊與落地主機區塊在第一個可能失敗的瀏覽器指令（數分頁）之前就刪掉輸出檔與落地主機檔；讀回的 JSON 不論在哪一步結束都由 `trap … EXIT` 刪掉（先前鎖不到、`wait` 逾時、讀取之後分頁不見了，上一輪的首屏文字、「驗過的」落地主機檔或未剔除的 JSON 會留著）。
- **主機**：Safari 回報的網址在解析器會分岔的形狀（反斜線、帳密、百分比編碼、IPv6 字面值、空白與控制字元）一律認不出主機、拒絕；國際化網域名稱轉成 punycode，Safari 回報 Unicode 或 punycode 都比得起來。`LAND` 預設 `-` 時仍驗主機形狀（先前不驗：沒接上落地主機檢查的 skill 讀得到 `http://`、帶埠號、私有名稱的頁面）。主機換到已知的驗證服務是結束碼 2（整批暫停），不再當成「不可達」而繼續下一個 DOI。
- **`READ-OK` 行的 `raw_length`** 限 0–1,000,000,000，超出是 `READ-FAIL`（頁面自報的數字會進模型的 context）。
- **同站轉址**（`example.org` → `www.example.org`）落在使用者確認的網址被轉到別的主機：先不關分頁，把兩個主機列給使用者，他確認落地主機才改 `EXPECT` 在同一個分頁重跑。落地主機區塊的 `EXPECT` 預設改成 `-`（與 `LAND` 同形）。

plugin 版號沒有動（skill 文字的改動；CLI 的改動隨 `akashic` 發布）。

## #611、#692、#693、#708 — R3 修正（2026-10-02）

- **同一個 id 被另一組候選占著的拒絕看得到出路**（#611，`akashic_record_divergence`、`record-divergence`、匯入的提名）：訊息逐行、出路在第二行（`akashic divergences` 看它、CLI `resolve-divergence` 合併、`dismiss-divergence`／MCP `akashic_dismiss_divergence` 放棄它）；R2 的單行訊息在兩面的錯誤出口都被截在出路之前。`import_zotero` 的 `failed` 列原因接成一行，截 512 之後出路仍完整。MCP 描述的出路改成 `akashic_dismiss_divergence` 或合併。
- **讀頁面的主機與剔除改在頁面碰不到的那一側**（#692，`web-access.md`、`akashic-verify-venue`）：`safari-browser js` 在頁面自己的 JS 環境裡求值，頁面的腳本可以偽造回傳的主機、讓剔除失效（R2 宣稱的「文字一定出自宣告的主機」「字元層的隱形通道擋得住」都不成立）。現在主機取自 Safari 回報的分頁網址、讀取前後各一次；~~剔除不可見字元與長度上限由 `check-read.py` 再做一次~~（R4 起是 `akashic web-read check`，見上方 R4 一節）；落地主機檢查改成選用（`LAND` 預設 `-`，只有 verify-venue 的第 4 源接上），REJECT 之後不留「驗過的」檔、也不留上一次的文字；使用者確認的網址被轉到別的主機也算不合。保證只到「文字出自讀取前後 Safari 回報的網址都在驗過的主機上的分頁」——頁面控制自己的內容，仍可以在文字裡說謊。~~`check-read.py` 的用法改了（`origin`／`landing`／`read` 三種），照 web-access.md 重寫一次。~~（`check-read.py` 已刪除：R4 移成 `akashic web-read`，b33 起多一個 `url`，見上方兩節。）
- **`akashic-mcp` wrapper 讀不到版本時拒絕下載**（#693）：plugin.json 沒有 `binary_version`／`version`、`~/bin` 又沒有現成的 binary 時，不再下載 latest 的 asset 來執行（R2 讓 curl 退路走 latest，成了一條沒有完整性檢查的下載後執行的路；完整性檢查是 #714）。現在印出原因、請使用者重新安裝 plugin，並以 1 結束；有現成 binary 時照舊執行它。

plugin 版號沒有動（wrapper 與 skill 文字的改動）。

## #613 R2 修正輪（2026-10-02）— 別的主機上的 PDF 先交給人、外站頁面等它載完、doi.org 看主機與查無證據

**仍需要新的 `akashic` CLI**；SKILL 第 0 步多一條探測（`take --title ""` 要恰好回 64），上一輪以前的 CLI 過不了。

- **別的主機上顯示 PDF → 結束碼 7 `pdf-shown`，不看標題與網址**：先前標題與網址的長相排在 PDF 判斷之前，`Research design in …`（`design in` 含 `sign in`）、`Verification of …` 這種文章標題、或 `/10.1111/cas.12345.pdf` 這種路徑，讓別的主機上的 PDF 變成整批暫停。登入／驗證頁的長相改成整字（標題）、整段（路徑）比對，SKILL〈中止條款〉列出完整的封閉清單。
- **別的主機上的 HTML 頁要等它載完**才判（最多 60 秒，沒載完是整批暫停）；載完之後標題、網址、頁面文字與 HTTP 狀態一起判——已知驗證服務上的 429 也是整批暫停。`left-site` 的訊息不再說那一頁「沒有登入的標記」，改說沒命中封閉清單、不代表不是登入頁；SKILL 寫明使用者看過之後再做下一篇。
- **`doi-not-resolved` 只在分頁的主機是 doi.org、而且看得到 doi.org 自己的查無頁**（`DOI Not Found` 或 404）時；離線時 Safari 的錯誤頁、doi.org 上的驗證或登入頁、網址只是帶著 doi.org 的登入頁（EZproxy、SAML）都是整批暫停。這一種交給人時不再叫人把存下的檔交給 `take`。
- **等人驗證（8）的訊息**：請使用者看頁面、只完成頁面上的驗證、絕不貼上或執行頁面要求的東西、只在使用者說完成之後接著走。文章站本身是 DOI 註冊者決定的主機，那裡的假 CAPTCHA 程式擋不住（使用者裁決文章站算），SKILL 與程式註解照實寫。
- **`--resume-stage followed` 只接文章站、已知驗證服務、或顯示 PDF 的分頁**，其他分頁拒絕（結束碼 1），不再對位置漂移到的分頁跑讀頁 JS。
- 停止訊息、`page:` 一行的網址也去查詢字串、帳密與 `;jsessionid`；SKILL 第 4 步的 `--from` 改用與標題同一個作法（Write 寫進檔、`$(cat …)` 帶入），不必請使用者改檔名。
- `web-access.md`：429 與其他主機上的驗證字樣各自一條，不再接在「請使用者完成驗證」後面。

## #564 修正輪二 — 改正對外形拼寫回到一步、刪名字的拒絕說出走得通的出口（2026-10-04）

R2 verify（b29 V1）的處置，細節在 `changelog/2026-10-04-b30-h1-fixes-564.md`。

- `akashic_update_person`：`fields.names` 讓**沒有記錄**的對外形整個離開 names 改為放行（附 `judgement`；先前一律拒絕），回應多 `authorizedRemovedWithoutRecord`（dry_run 同）——整份替換改正對外形拼寫回到一次呼叫。有記錄的名字被拿掉仍拒絕。沒附理由的拒絕在 store format < 22 時說出寫入閘與升級路徑。一次上限只數 authorized（variant 不寫記錄）。
- `remove_names`（person、organization）：拒絕依名字的處境給出口——沒有記錄的，person 指向 `fields.names` 整份替換、organization 說出「先讓它有一筆撤回」的兩步與代價；不在 authorized、最後一筆卻是指定的說「先指定回去再撤回」。person 刪完沒有任何名字整批拒絕（與 organization、venue 同）。organization 的回應每列多 `segments`（刪掉的每一段的時間欄位、source、note）。
- `akashic_update_venue` 的 `edit_name_segment`：還在 variant 的名字被拒時，訊息說出工具面的出口（`authorize` 抬出 variant → `unauthorize` → commit → remove）與代價，不再說「只能手改 YAML」。
- 理由開頭會與全形冒號併成同一個字的字元（Emoji modifier、THAI SARA AM 一類）也拒收。
- person／venue 合併（CLI `resolve-divergence`）：名字分類記錄按被併者的順序接、只與那個名字此刻的最後一筆比，合併後最後一筆與分類矛盾的拒絕；person 記錄的名字要在合併後的 names 裡；`--dry-run` 印出每筆搬的記錄的 statement。
- `akashic-verify-venue`：同一句理由重送不是 no-op 的實話；「標錯異寫沒有單獨的撤回腿」一段。

## #564 修正輪 — person 的名字分類要理由、已撤回的名字可以連同記錄刪、一次至多 200 個名字（不相容）

R1 verify 的三個錯誤與使用者 2026-10-02 的四點裁決。

- **不相容：`akashic_update_person` 的 `fields.names` 讓名字進或出 authorized 時 `judgement` 必填**（新參數 `judgement`、`rests_on`），寫 `field: authorized` 的指定／確認／撤回記錄（需 store format ≥ 22），回應多 `judgementsRecorded`（dry_run 是 `judgementsToRecord`）。只動 variant 的替換不必。替換拿掉一個有記錄的名字、或讓對外形整個離開 names，整個呼叫拒絕並指出口。`fields` 自此不是必填（只用 `remove_names` 時省略）。
- **刪已撤回的名字**：`akashic_update_person` 與 `akashic_update_organization` 新增 `remove_names`（`<名字>=理由`，單獨呼叫）；`akashic_update_venue` 的 `edit_name_segment` 刪掉一個名字的最後一段時，名字分類記錄最後一筆是撤回的一起刪（回應 `judgementRecordsRemoved`）。理由只回在報告（`namesRemoved`，各列 `name`、`reason`、`recordsRemoved`，organization 另有 `segmentsRemoved`），刪前要求那個檔已在 git 裡 commit。最後一筆不是撤回（或沒有記錄）、仍在 authorized／variant 的都拒絕，出口是先撤回、再刪。
- **記錄的去重只比同一個名字同一個分割的最後一筆**：撤回之後以同一句理由再指定會寫第三筆（先前被當成重複丟掉、`judgementsRecorded` 為 0，記錄以撤回結尾而名字是 authorized）；organization 換下再換回同。
- **一次至多 200 個名字**（venue 的 `add_variant`／`authorize`／`unauthorize` 合計、organization 的 `authorize`、person 的 `fields.names`、`remove_names`），單一名字至多 65,536 位元組；超過整個呼叫拒絕、零寫入。
- **理由**要有字母或數字，開頭不得是組合符號、格式或不可見字元（先前以 U+0301 一類開頭、帶 `rests_on` 的理由會寫成一筆一般 reference，之後可被 `remove_reference` 刪掉）。
- `akashic_update_organization` 對已拿掉的 `unauthorize` 鍵具名拒絕（先前被安靜丟掉、回報成功）；`authorizedNotCurrent` 只在機構另有現行名稱時出現。
- `akashic_update_venue`：回應多 `variantConfirmed`（已是異寫、寫了「確認」的名字）；寫檔之後 index 重建失敗時回成功並帶 `indexRebuilt: false`（撤回的原位置只在報告裡）。
- person 合併（CLI `resolve-divergence`）：被併者的名字分類記錄在兩邊分類相同時搬到倖存者；venue 合併的分類檢查先於位元組去重。
- 工具說明把 #564 整合時為舊預算刪掉的拒絕類別寫回（`resolve-people`／`resolve-venues`／`resolve-organizations` 的 `undecided`、`drop_venue`、`repoint`、`unauthorize`、`remove_reference`）。

## #712 — R1 修正：`suppressed` 的成本改成線性；`akashic-verify-venue`／`akashic-venue-works` 的文字（2026-10-02）

- **`akashic_resolve_venues` 列表的成本**：第一版每列存全部壓住它的拼法、到輸出才截 5 個，N 列共用 K 個拼法時是 N×K 的時間與記憶體（真 binary 量到 N=K=4000 時 16.9 秒、306 MB）。現在每個否決鍵建表一次、每列至多帶 5 個與總數，同一份 store 0.9 秒、43 MB；apply／reject 腿不組這一段。回應的鍵與內容不變，`tools/list` 一行不變。
- **`akashic-verify-venue`**：Step 0 不再說列表有「已否決沉底」（venue 列表沒有已否決段，逐字被否決的邊哪裡都不列），改成列出 `suppressed`，並把「literal 沒有出現在 candidates」拆成四種可能；被壓住的那一列要報給人——撤回壓住它的否決目前沒有工具面（#559 上線的只有 `update-venue --unauthorize`）。**`akashic-venue-works`** 第 4 步同樣要報 `suppressed`。
- resolve-people 與 resolve-organizations 的列表對同一情形（另一個拼法的否決以正規化配對壓住的候選）仍然沉默，追蹤在 #721。

plugin 版號沒有動（skill 文字的改動）。

## #611、#692、#693、#708 — R2 修正（2026-10-02）

四席驗證之後的第二輪（53 則）。使用者可見的改動：

- **`akashic_import_zotero` 的說明還原**（#611）：R1 為了擠進 54,000 預算修剪掉的承重語意補回（`groupSize` 是共用的 work 數、`groupTooLarge` 列不帶 `other`、一對都不記、DOI 相等只是提名、recorded／alreadyRecorded 與沒記下來的各是哪幾種、`updatedHashOnly` 的「Zotero 已同步」與「不宣稱原因」）；MCP 呼叫端讀不到 CLI `--help`，這些只能在說明裡。`tools/list` 一行 55,069 bytes，預算 60,000。
- **同一個 id 被另一組候選占著的拒絕有專用訊息**（#611，`akashic_record_divergence`、`record-divergence` 與匯入的提名共用）：點名現有那一筆的候選、說原因是 key 不同（`rename` 就地改寫候選而不重算 id）還是只有形狀不同、出路是 `resolve-divergence` 或 `dismiss-divergence`；先前把原因一律說成形狀、出路叫人找被 quarantine 的檔。兩面的說明各加一句。
- **匯入的提名寫入被拒時再讀一次磁碟**（#611）：那一對已被別的程序記下（可能帶判斷）就報 `alreadyRecorded`，不再報 `failed`、不再讓 CLI 以 1 結束。CLI 摘要行只數真的記下的對，沒記下的另標「（另有 M 對沒記下）」。
- **`akashic-verify-venue` 第 4 源的讀取程序**（#692，`web-access.md`、SKILL）：落地主機檢查每載入一個新頁（含同分頁導航到下一個 DOI）都要跑；區塊二與讀取~~在**同一次求值**裡讀回主機與文字、~~與驗過的主機比對，主機變了就不寫出文字、結束碼 4（R3 更正：在頁面裡求值的主機與剔除都可以被頁面偽造，見上面的 R3 修正）；讀取的剔除集合與 repo 輸出端的 `UnsafeToEmitScalar` 同一份（變體選擇子、tag 字元、CGJ、filler、U+2800、Zl／Zp／Zs、Co 都剔除；逐碼位對照過）；`truncated` 由剔除之前的長度算，不再用「讀回剛好 20,000」；區塊二的首屏也經同一個運算式。沒有對 Safari 實跑，區塊以假的 `safari-browser` 測過。共用的 `web-access.md` 的落地主機一節寫窄成「會被第三方轉到自選主機的頁面」，並列出還沒接上的 skill。
- **`akashic-mcp` wrapper 的下載失敗訊息**（#693）：UTF-8 locale 下 bash 3.2 把緊接全形標點的 `$VAR` 讀成變數名的一部分，`set -u` 讓訊息印不出來（改 `${VAR}`，測試改在 UTF-8 locale 跑）；plugin.json 讀不到版本時不再印出不存在的 `akashic-mcp-v` tag 與網址~~（curl 退路走 latest）~~（R3 更正：沒有版本又沒有現成 binary 時 wrapper 拒絕、結束碼 1，不下載 latest，見上面的 R3 修正）。wrapper 下載後不驗完整性的缺口有了追蹤 issue **#714**。
- **App 的 legacy 拷貝提示**（#708）：標題不再說後續錯誤「與這份拷貝無關」（`laterWriteRefused` 的情形原因正是這份拷貝）；有後續寫入被拒的筆數標題另說，那一列帶與 CLI／MCP 同一句附註。範圍結束後晚到的寫入（`Task { }` 繼承 task-local）改成擲 `legacyCopyNotRemoved`，不再安靜收進已取走報告的帳本。

plugin 版號沒有動（skill 與 wrapper 文字的改動）。

## #712 — `akashic_resolve_venues` 的列表多報 `suppressed`：被另一個拼法的否決壓掉的候選

#554 R12 起，venue 的否決抑制以正規化鍵（NFKC、lowercase、空白收斂）為準：對一個拼法的 `reject`／`demote`，會一併壓住**同一 work、同一 venue 的其他拼法**。在此之前列表對那些候選完全沉默；現在列出來（抑制本身不變）。

- 不帶寫入腿的回應多三個鍵，**永遠回**（沒有候選被壓時是空陣列與 `0`）：`suppressed`（每列 `citekey`、`venueIndex`、`literal`、`venueKey`、`rejectedLiterals`＝壓住它的拼法，至多 5 個，超過時多 `rejectedLiteralsTotal`）、`suppressedTotal`（全數）、`truncated`（`suppressed` 被截）。
- **`suppressed` 的列不是可 apply 的候選**，所以刻意沒有 `id`；逐字相等的否決是普通的已否決，列表一向不列，這次也不列；歧義（對到 2+ venue）一向不被抑制，不在這一段。
- MCP 面截 20 筆並受 48 KiB 位元組預算約束（吃不下的整列不印），`suppressedTotal` 永遠是全數；CLI 全列。
- `akashic_resolve_venues` 的說明只多了新鍵那一段（`tools/list` 一行 53,939 → 54,515 bytes，預算 60,000）；既有的文字不動。

## #613 修正輪（2026-10-02）— 跨主機不再整批停、等人驗證只在文章站與已知驗證服務、`take` 的 `--title` 必填

承 2026-10-01 的改寫。**仍需要新的 `akashic` CLI**；SKILL 第 0 步的探測現在帶 `--title probe`，並接受 git 閘的拒絕訊息（暫存目錄在 git 工作樹裡時先前會誤報「CLI 比 #613 舊」）。

- **導航之後分頁到了別的主機、而那一頁沒有任何驗證／封鎖／登入的標記**（使用者 2026-10-02）：新主機顯示 PDF → 結束碼 7 `pdf-shown`（先前是 6）；其他頁面 → 結束碼 7，新原因 `left-site`；DOI 解不開（分頁停在 doi.org 自己的頁面）→ 結束碼 7，新原因 `doi-not-resolved`；批次繼續。登入／SSO／驗證頁（網址的主機或路徑、標題的長相）與封鎖頁維持 6。
- **等人驗證（8）只在文章站本身或已知的驗證服務上成立**（封閉清單：Cloudflare 的挑戰主機、hCaptcha、reCAPTCHA）；其他主機上的驗證字樣一律 6。stderr 另印「驗證頁所在的主機」，SKILL 要求 agent 轉述，並把「驗證頁要求貼上或執行指令」列為整批暫停。**HTTP 429 一律 6**，不論頁面文字（先前帶 CAPTCHA 字樣的 429 被降成等人驗證）。Cloudflare 的經典挑戰頁（「Just a moment…」加「Checking your browser…」）不再被 PMC 的通用字樣吃成整批暫停。
- **新旗標 `--resume-stage article|followed`**：導航到 PDF 連結之後的驗證，結束碼 8 多印 `--resume-stage followed`；驗證完 `fetch` 回到「分頁顯示什麼」的判斷，不再讀連結、不再導航、不再記一次嘗試；分頁可以在別的主機（PDF 放在另一個主機）。沒帶旗標的舊呼叫行為不變（`article`）。stdout 的資訊行從 `resume:` 改成 `resuming:`，`resume:` 一行專給可執行的參數。
- **每站上限查數與記錄是一步**：`reserve` 在跨行程的 `flock` 之下重讀、數、記，兩個行程搶最後一格只有一個拿到；記錄前檢查檔尾換行；站名讀回小寫；CRLF 的帳本讀得進來。SKILL 補：到上限之後文章頁仍已載入過、不要再對同站其他篇跑 `fetch`；不要用 `--ledger`／改 `HOME` 繞過。
- **`take` 的 `--title` 必填、不得是空的**（沒給或空字串是 64；先前跳過驗證卻結束碼 0）；驗證本身跑不起來（截斷的下載、缺 poppler）是 1 而不是 5；不是 PDF 的檔案不印內容；`--from` 以 `O_NONBLOCK` 開並限讀。SKILL 第 4 步補 `--from` 路徑的形狀檢查（原先原樣插進雙引號的 shell 參數）。
- `handover:` 一行去掉網址的查詢與片段（簽章網址的短效憑證不進 stdout 與 `origin`）；SKILL 第 5 步的 `retrieved` 改取使用者存下的檔的修改時間。

## #613 — 取全文只用導航、存檔交給人；CAPTCHA 等人驗證；每站每天 10 次嘗試

`akashic-fetch-fulltext` 依使用者 2026-09-28 的最高原則「跟真人一樣」與 2026-10-01 的裁決改寫。**這需要新的 `akashic` CLI**（plugin 不出貨 CLI）：舊的 `akashic fulltext fetch` 在出版商頁內以 JS `fetch()` 取 PDF，正是那晚兩次 ScienceDirect CAPTCHA 之前做的事——**不要拿舊的 CLI 對出版商網站跑**。skill 的第 0 步用 `fulltext take` 的一次真呼叫探測，舊 binary 回 64、探測失敗就停。

- **`akashic fulltext fetch` 只導航、不取位元組、不寫檔**：開 `https://doi.org/<DOI>`、等頁面自己的 PDF 連結、把同一個分頁導過去，然後交給人。拿掉 `--out`、`--title`、`--pages`、`--doi`、`--prime`（帶了就是命令列錯誤 64）；新增 `--resume-tab`／`--resume-origin`（等人驗證之後在同一個分頁接著走）與 `--ledger`。
- **結束碼改了**：7 交給人（stdout 的 `handover:` 一行寫原因：`pdf-shown`、`html-page`、`unverifiable`、`tab-unchanged`、`button`）；8 等人驗證；9 這個站今天已經 10 次嘗試；6 整批暫停；3 找不到連結；1 自動化失敗。**沒有 0**；舊的 2、4、5 離開 `fetch`（2、5 在 `take`）。
- **新增 `akashic fulltext take --from <使用者存下來的檔> --out … --title … --doi …`**：不碰瀏覽器、不連網、不寫 store；驗證與 git 閘是原本 `fetch` 的那一份。結束碼 0 存好且驗證是這篇、5 是 PDF 但不是這篇（`*.unverified.pdf`）、2 不是 PDF（什麼都沒寫）、1 其他失敗。`--from` 只讀，要是普通檔、不超過 256 MiB。
- **不再拼出版商的 PDF 網址**：`akashic fulltext url-rule` 與 SAGE `?download=true`、Wiley `pdfdirect`、PsycNet `/fulltext/<id>.pdf` 三條規則刪除；只跟頁面自己的連結走，通到 HTML 閱讀器時下載按鈕交給使用者按。PsycNet 停在 `doiLanding`、只有 `/record/` 連結的頁面現在是結束碼 3。
- **中止條款分兩種**：CAPTCHA、人類檢查、Cloudflare「Just a moment」、按住驗證 → 等人驗證（暫停、使用者驗證、在同一個分頁接著走）；其他訊號 → 整批暫停。新增 ScienceDirect「Preparing your download」／`cra_js_challenge` 的訊號（`sciencedirect-download-challenge`，整批暫停）；PerimeterX 拆成 `perimeterx-press-and-hold`（等人驗證）與 `perimeterx-block`（整批暫停）。同一頁兩種都有時整批暫停優先；文字是驗證頁時，即使狀態碼是 403 也是等人驗證。
- **`akashic fulltext bot-signals --kind`** 在標籤後以 tab 分隔印 `verify` 或 `pause`；命中的結束碼仍一律 0。`web-access.md` 的區塊二改用它，驗證頁以 3 結束（等人）、其他以 2 結束（整批）；讀頁面的那段 JS 改成運算式。
- **每站每天 10 次嘗試**（Asia/Taipei 日曆日、以文章頁的主機分站）：準備導航到 PDF 連結（或把下載按鈕交給人）就算一次，失敗也算。帳本在 store 之外：`~/Library/Application Support/akashic/fulltext-attempts.jsonl`，每行一筆、時間帶 `+08:00`；讀不懂就在開任何分頁之前拒絕。
- `references/publishers.md` 改寫成導航版，並收錄 EBSCO APA PsycInfo 管道（PsycNet 無權限時）：導航到閱讀器為止，之後由使用者用閱讀器的下載鈕存檔。

## #709 — 留下 legacy 拷貝的 work 不再讓 index 重建失敗

同一筆記錄一份在 `entities/`、一份是 #631 搬移後沒刪掉的 legacy 拷貝（`entries/<citekey>.yaml`／`people/<key>.yaml`，同一個 id）時，index 重建以 `entities/` 那份為準、略過 legacy 拷貝。先前 work 的兩份讓重建撞 `UNIQUE constraint failed`，寫入之後會重建 index 的工具全部回錯誤，連其他記錄的寫入也一樣。

- 留下拷貝的那次寫入回成功，`writtenWithLegacyCopy` 在成功回應裡（#705 的鍵，形狀不變）。
- 其他記錄的寫入照常成功。
- 那一筆本身照舊寫不進去：寫入它的工具以「無法唯一定位」拒絕，直到 legacy 那份刪掉。`akashic_doctor` 的 `crossRecordIssues` 照舊列出兩份並存，警告多一句「index、匯出與 App 以 entities/ 那份為準、略過 legacy 拷貝」；有人手改過 legacy 那份時，index 看不到那次修改。
- 兩筆**不同**的記錄（id 不同）共用一個 citekey 不在此列，index 重建照舊失敗。
- 同日第二個改動：這一對在 `akashic_doctor` 的 `crossRecordIssues` 裡是 **warning**（UUID 共用、citekey／person key 重複；先前是 error），所以 doctor 照常重建 index（`indexRebuilt: true`），其他記錄的改名與合併不再被它擋下。兩筆不同的記錄共用 citekey／key／UUID 照舊是 error。
- `akashic_export` 只匯出 `entities/` 那一份。
- 工具說明沒有改。

2026-10-02，驗證之後：

- `akashic_doctor` 的 `crossRecordIssues.first`（前 20 則）改成 error 在前、同 severity 內保持原順序。先前每一對 leftover 先造出兩則 warning，`indexRebuilt: false` 的 note 指向的 error 可能排在第 25 位而被截掉。`count` 仍是完整則數。
- `akashic_people` 的列表只列 `entities/` 那一份：同一筆 person 的 legacy 拷貝不再把同一個 key 列兩次。`akashic_doctor` 的 `unresolvedAuthorLiterals` 與 `orphaned` 讀數與 `entries` 同一個視圖（拷貝不算第二份）。
- `validate`／`akashic_doctor` 不再把同一筆記錄的 legacy 拷貝報成「DOI 被 2 筆 work 共用」或「標題與年份相同但 DOI 不同」；兩筆**不同**的記錄照舊報。
- ~~仍然讀完整 load、沒有只取 `entities/` 那份的讀取面（有記錄的殘留）：`akashic_person`、`akashic_get_entry`、`akashic_libraries` 的單筆與清單查詢（排序讓 `entities/` 那份在前）、`akashic_resolve_people`／`akashic_resolve_venues`／`akashic_resolve_organizations` 的候選產生。~~（2026-10-03 更正，見下）
- 工具說明沒有改。

2026-10-03，第二次驗證之後：

- `akashic_doctor` 其餘由記錄內容算出來的讀數也取 `entities/` 那份：`noAuthorizedName`（含 `firstPeople`）、`authorizedOnlyByCitationForm`、`deceasedWithOpenAffiliation`、`digestSources`，以及 index 沒重建時的 `entries`。先前同一份回應可以是 `people: 25` 而 `noAuthorizedName.people: 50`。
- `akashic_libraries` 的 `list`（`members`、`nonconforming`）、`check`（成員數與不符清單）、`set-kind` 的回報：一對 legacy 拷貝算一個成員。
- `akashic_create_entry` 的 `doiHits`：一對 legacy 拷貝不再列成「已在：k、k」。
- CLI：`doctor` 的 `unresolved author literals` 與上面幾項同一個視圖（先前 CLI 自己從完整的 load 數，與 MCP 不同）；~~`bootstrap-organizations` 的 person 隸屬 literal、`authorize-names` 的計畫也取 `entities/` 那份。~~（2026-10-04 收回，見下）
- 仍然讀完整 load 的（有記錄的殘留）：`akashic_person`、`akashic_get_entry` 的單筆查詢（排序讓 `entities/` 那份在前）；`akashic_resolve_people`／`akashic_resolve_venues`／`akashic_resolve_organizations` 的候選產生；`akashic_record_divergence` 的候選存在檢查（改名留下的舊 citekey 收得下）；CLI `references nominate` 的比對表；CLI `validate` 結尾的筆數。
- ~~寫入候選面（三個 bootstrap、`authorize-names`）改取 `entities/` 那份超出使用者 2026-10-01 的裁決範圍，待確認。~~（2026-10-04 收回，見下）
- 工具說明沒有改。

2026-10-04，第三次驗證之後（寫入候選面與依據判定收回到完整的 load；以 entities/ 為準的視圖只留給讀數）：

- `akashic_libraries` 的 `check`／`list`／`set-kind`：依據（`basisProblem`：文件型的文件在庫裡有幾筆、規則的 venue 有幾筆）看完整的 load，與 `add` 和 `akashic_doctor` 同一份判定。文件自己有 legacy 拷貝時，`check` 先前的回應沒有 `basisProblem` 這個鍵（~~先前回 `basisProblem: null`~~，2026-10-05 更正：nil 時整個鍵省略，不是 null）、「全部符合」，`add` 卻以「文件的 citekey 有不只一筆」拒絕；現在 `check` 回 `basisProblem` 與每個成員的不符原因，`list` 的 `nonconforming` 跟著算進去。成員數與不符清單仍只算 `entities/` 那一份。
- `akashic_person` 的名字查找：每個候選的 `publications`（含 literal 候選）只算 `entities/` 那一份——先前一對拷貝讓篇數加倍。候選的 person 列照舊來自完整的 load（同一筆 person 的一對列兩次，篇數相同）。
- `akashic_enrich` 以 DOI 定位、命中改名留下的拷貝（citekey 不同、id 相同）時，~~理由說出那是同一筆記錄的 entities/ 與 legacy 拷貝、刪掉 legacy 那份之後再跑~~；先前指向 #459 的攣生管線。行為不變（`ambiguous`、零寫入）。（2026-10-05 更正：這一版只憑 id 相等就這麼說，兩份都是 legacy 的同 id 兩筆也被說成拷貝並叫人刪檔——見下）
- CLI：`authorize-names` 的計畫與 `--apply` 的拒絕都看完整的 load（第二次驗證之後改取視圖，讓改名留下拷貝的 person 從整批拒絕變成寫入）；乾跑列出 `--apply` 會擋的那幾筆、不再說「確認後執行」。三個 bootstrap 的 literal 來源回到完整的 load，有拷貝時開頭印一行說計畫含幾份拷貝（`bootstrap-people --json` 是 `legacyCopiesInPlan`；2026-10-05 起只數計畫讀到的種類、`--apply` 整批拒絕，見下）。`resolve-people` 無候選時的「literal 作者 N 個」與 doctor 同一個數。
- 仍然讀完整 load 的（有記錄的殘留，取代上一份）：`akashic_person`／`akashic_get_entry` 的單筆查詢——同 key 的一對靠排序讓 `entities/` 那份在前，**改名留下的拷貝**以舊 key 查到的是 legacy 那份的內容；名字查找的 person 列；三個 `resolve-*` 的候選產生；`akashic_record_divergence` 的候選存在檢查；`akashic_enrich` 的 DOI 定位（寫入面）；CLI `references nominate`、`validate` 結尾的筆數、`literal-census`（直接掃 YAML，有拷貝時比 doctor 多算拷貝裡的 literal）。
- 工具說明沒有改（`tools/list` 一行不變）。

2026-10-05，第四次驗證之後（使用者 2026-10-05 裁決：寫入候選面一律看完整資料、視圖只用於讀數；bootstrap 的計畫讀到 legacy 拷貝時 `--apply` 整批拒絕）：

- `akashic_enrich` 以 DOI 定位、命中兩筆以上時，哪一筆是 legacy 拷貝只問 load 的標記（同一種、同一個 id、另一份在 `entities/`），不再以 id 相等自己推。被標成拷貝的：理由點名它的 legacy 檔與 entities/ 那份，說「確認 entities/ 那份是新的之後刪掉 legacy 那份」。同 id 而沒有被標成拷貝的（兩份都是 legacy——手動複製檔案忘了換 id）：說 UUID 重複是 error、指向 validate，不說「不是兩篇作品」、不叫人刪檔。拿掉拷貝之後仍有兩筆以上：照舊說不判定哪一筆才對（#459）。行為不變（`ambiguous`、零寫入）。
- CLI：三個 bootstrap 的附註與 `bootstrap-people --json` 的 `legacyCopiesInPlan` 只數流進該命令 literal 來源的拷貝（~~`bootstrap-people`／~~`bootstrap-venues`：work；`bootstrap-organizations`：work 與 person）——只有一份 person 拷貝時 venues~~／people~~ 不再說計畫含拷貝。計畫讀到拷貝時 `--apply` 整批拒絕、零寫入（結束碼 1），~~訊息逐份點名 legacy 檔~~；乾跑照常列出候選並說明。（2026-10-15 更正：使用者 2026-10-09 裁決 1 起 `bootstrap-people` 的計畫也讀 person 拷貝——work 與 person，同 organizations；裁決 2 起無法唯一定位的記錄也擋；`--apply` 的拒絕訊息只說筆數、處置與去哪裡看，逐份清單只在乾跑。見上方 2026-10-09 那一節）
- CLI：`authorize-names` 的寫入集合裡有任何一筆的 id 還有 legacy 拷貝時，`--apply` 也整批拒絕——先前改名一對而 legacy 那份已有 authorized 時，只寫 entities/ 那份。
- CLI：`library check`／`set-kind` 在依據不明確時不再建議逐筆 `library remove`（原因在依據、不在成員）。
- skill：`akashic-bootstrap` 的 `references/writing-to-the-store.md` 在 `bootstrap-people --apply` 那一列註明這個拒絕。
- 工具說明沒有改（`tools/list` 一行不變）。

## #564 — 名字分類的判定面必附理由、留判定記錄（不相容）；store format 22
`akashic_update_venue` 的 `add_variant`／`authorize`／`unauthorize` 與 `akashic_update_organization` 的 `authorize`（CLI：`authorize-names --apply`、`update-venue`、`update-organization --authorize`）自此是判定型寫入，每次指定、確認（對已在分割內的名字再說一次，先前是無聲的 no-op）、撤回、標異寫都在記錄的 `references` 寫一筆 `field: authorized`／`variant` 的判斷型 reference（statement `指定：理由`／`確認：理由`／`撤回：理由`）。
- **不相容：理由必填。** `akashic_update_venue` 沿用 `judgement`（至多 4,096 位元組），`rests_on`（證據 digest）可省略、至多 20 個；`akashic_update_organization` 新增 `judgement`、`rests_on`（只對 `authorize`）。有非空白的名字要分類而沒有 `judgement`，整個呼叫拒絕、零寫入（讀 store 之前）。organization 沒有 `unauthorize`（#557 R1 verify 之後拿掉，待使用者裁決），所以 organization 只有 `authorize` 這一條腿；沒有要指定的名字（沒給、空陣列、全是空白項）時整個呼叫以「沒有要改的」拒絕，`judgement`／`rests_on` 單獨出現也一樣。CLI：`update-venue`／`update-organization` 的 `--judgement`／`--rests-on`，`authorize-names --apply` 整批一句 `--judgement`（不帶證據）。`authorize-names` 乾跑不需要理由。
- `akashic_update_organization`：給的名字都已是對外名稱時寫一筆「確認」（`alreadyAuthorized` 照報、`judgementsRecorded` 為 1）；同一句理由已記過（位元組完全相同）才不寫檔、不重建 index——#557 的「不寫檔」自此要加這個條件。
- 分類改變連帶的撤回也各寫一筆：同書寫系統被換下的舊指定、被抬出 variant 的名字。位元組完全相同的記錄不重寫。回應新增 `judgementsRecorded`（這次實際寫下的筆數）。
- `akashic_update_venue` 的名字分類腿不得與 `paginated`／`clear_paginated` 同一次呼叫（兩個判定各要自己的理由）。
- **store format 22**：format-21 binary 讀到這種記錄會整檔 quarantine；寫入名字分類記錄要求 format ≥ 22，否則具名拒絕。升級順序：CLI、`akashic-mcp`、App 三個 binary 都升級之後，由使用者手動把 store 的 `format:` 改成 22。`authorize-names --apply` 自此不再替人寫 store marker。
- `resolve-divergence`（venue）：被併者的 authorized 若會被降級而它帶名字分類的判定記錄，合併拒絕（preview 與實跑都拒，指路 `--unauthorize`／`--authorize`）；沒有記錄的機械值仍是提醒。
- 名字分類記錄只由這些面寫與保留：`akashic_update_person` 的 `references` 不收、`akashic_update_venue` 的 `remove_reference` 不刪（`variant` 明文拒收）。

## #557 — 新工具 `akashic_update_organization`：organization 的對外名稱

organization 的 `authorized` 在此之前沒有任何寫入面，`akashic_doctor` 的 `noAuthorizedName.organizations` 修不掉。新工具收 `key`（必填）與一個字串陣列 `authorize`，語意與拒絕同 `akashic_update_venue` 的 `authorize`：

- `authorize`：同書寫系統替換，被換下的名字留在 names；不在 names 的一併加入。
- 沒給、空陣列、只有空白項（三者同一件事）、key 有不只一筆記錄、找不到、同一次兩個同書寫系統的名字、被換下的名字被 `field: authorized` 的 reference 指著，整個呼叫拒絕、零寫入。
- 給的名字都已是對外名稱：成功、回報 `alreadyAuthorized`；#564 起會寫一筆「確認」記錄，同一句理由已是那個名字的最後一筆記錄時才不寫檔、不重建 index。
- 回應鍵：`namesAdded`、`authorizedAdded`、`authorizedRemoved`、`alreadyAuthorized`、`authorizedRewritten`、`authorizeDropped`、`authorizedTotal`；有事才出現：`authorizedNotCurrent`（指定的名字在 names 裡沒有開放段——已結束或只有觀測點——而這個機構另有現行名稱，`displayName` 會變成不是現行的名字；不拒絕。#564 修正輪起的語意，先前寫「各段都已結束」）、`indexRebuilt: false`／`indexRebuildError`／`indexNote`（寫檔成功、index 重建失敗；呼叫仍回成功）。
- **沒有 `unauthorize`**：首輪實作曾加了撤回，超出使用者裁決（「先提供 `authorize`」），且 organization 沒有一般的名字移除面（#564 修正輪起 `remove_names` 只刪已撤回的名字），撤回會讓剛加進 names 的名字成為 fallback 顯示名；拿掉，待使用者裁決。
- ~~不留判定記錄；#564 已裁決要留，另案落地。~~ #564 起 `authorize` 必附 `judgement`、寫判定記錄（見上面 #564 那一節）。

CLI 對應 `akashic update-organization <key> --authorize …`。

## #559 — `akashic_update_venue` 多一個 `unauthorize`：撤回對外形

`authorize` 只能把對外形換成另一個名字；`unauthorize`（字串陣列）把現有的對外形移出 `authorized`，名字留在 `names`、不標 variant，記錄回到不作宣稱的狀態。再用 `authorize` 可把名字指定回來，但**不是精確逆操作**：指定回來的名字接在 `authorized` 尾端，而 `authorized` 的第一個是預設顯示名——多書寫系統的 venue 撤回再指定，預設顯示名可能換書寫系統。

- 每個名字都要是現有的 authorized（相等看 canonical）；不是、同一個名字又在 `authorize`、或被 `field: authorized` 的 reference 指著，整個呼叫拒絕、零寫入。
- 回應多兩個鍵：`authorizedWithdrawn`（每列 `{name, index}`：被撤回的 store 拼法，與它在呼叫前 `authorized` 裡的位置，0 起算）、`unauthorizeDropped`（整項空白、沒有動作）。**`authorizedWithdrawn` 的列是物件，不是字串**（同日首輪實作是字串陣列，R1 verify 之後改成物件）。
- 撤回改變了預設顯示名（撤回 `authorized` 的第一個而還有別的名字，或撤回最後一個而退到 names 的 fallback）時，回應多 `displayNameChanged: {before, after}`；只在有 `unauthorize` 的呼叫裡算。
- 同一次呼叫裡撤回先於 `authorize`；與 `add_variant` 給同一個名字是明說降成異寫。
- ~~不留判定記錄；#564 已裁決要留，另案落地。~~ #564 起必附 `judgement`、每個名字寫一筆「撤回」記錄（見上面 #564 那一節）。

## #611 — `akashic_import_zotero` 新建的條目與另一筆共用 DOI 時照建，並記一筆歧異提名

使用者 2026-10-01 裁決「照建，並自動記一筆歧異提名」。這一趟新建的 work 與另一筆 work（既有的，或同一趟也新建的）共用 DOI 時，匯入照常新建，並寫一筆 work 形狀、沒有判斷的歧異記錄，候選是那一對。DOI 相等只是提名：勘誤與原文共用 DOI，一筆作品也可以有多個 DOI，所以匯入不合併、不掛附加來源、不填判斷——判定與合併走 `akashic divergences` → `resolve-divergence`（`akashic-merge-twins` 的執行序）。

- **新鍵 `doiNominations`**，只在非空時出現。每列 `{created, other, dois, status, divergence, error, groupSize}`：`status` 是 `recorded`（這一趟寫了）、`alreadyRecorded`（已有涵蓋這一對的記錄，不重寫）、`unlocatable`（其中一筆 citekey 重複或無法唯一定位，不點名）、`failed`（寫不進去，例如 legacy 佈局、store format < 5、歧異記錄的 id 已被另一種形狀占用；原因在 `error`）、`groupTooLarge`（一個 DOI 被超過 10 筆 work 共用：一對都不記，一個 DOI 一列，帶 `groupSize`、不帶 `other`）。`divergence` 是那筆記錄的 id。
- **上限**：在 store 裡的（`recorded`／`alreadyRecorded`）與沒記下來的（其餘三種）兩種列各自受與其他清單同一個上限（20）。`listTotals` 多一格 `doiNominations`（全部列數），被截時列在 `truncatedLists`。
- **只在新建時觸發**：再匯入不新建就不提名，用 `akashic_dismiss_divergence` 放棄的一對不會被重記。**沒記下來的提名（後三種）重新匯入不會再提名**：MCP payload 多一個 `doiNominationsUnrecorded`（沒記的列數，非零才出現），CLI 以非零結束；要記就先處理各列說的原因，再用 `akashic_record_divergence` 手記。
- **`akashic_record_divergence` 的兩個改動**（同一個記錄路徑）：同一個 id 的既有記錄若候選形狀不同——歧異記錄的 id 只由候選 key 決定、不含形狀——拒絕覆寫，先前互相覆寫、不出聲；既有判斷與傾向的保護改為寫入當下重新讀磁碟上那一個檔。

plugin 版號沒有動。

## #692 — `akashic-verify-venue` 的第 4 源（出版商頁）改為經 safari-browser 讀

使用者 2026-10-01 裁決「要，照 web-access.md 讀」。這個 skill 先前對出版商頁「不抓、不讀」，請使用者自己去看、把刊名與沿革回覆成文字；現在照 `web-access.md` 經使用者的 Safari 讀，行為與風險面都變了，所以記在這裡。

- **開哪個網址**：只開兩種——entry 的 DOI 組出的 `https://doi.org/<DOI>`（至多 3 個）、使用者給定或確認過的網址；OpenAlex／ISSN Portal／Crossref 回應與頁面裡的網址不直接開，列給使用者確認。
- **在使用者的 Safari profile 裡開外部網址**：建議他另開一個沒有登入任何站的專用 profile 給這一源（讀公開頁面用不到登入後的權限）。導航那一刻請求就帶著該 profile 的 cookie 送出；`doi.org` 轉到哪裡由 DOI 的登記者決定。
- **讀內容之前驗落地主機**（`web-access.md` 新增的區塊，形狀檢查）：非 https、帶埠號、本機與內網形狀的主機（含把 IP 塞進名稱的）就不讀內容、記「不可達：落地主機不合」並關掉分頁；落地主機一律寫進報告。擋不住解析到私有位址的公開名稱。
- **讀取有上限**：取值的運算式限 20,000 字元並剔除 Cf／控制字元；報告只引用含刊名或號的句子，不整頁貼進對話。
- **核對是對的那一頁**：看頁面自己宣告的刊名或 ISSN，不是看有沒有提到。
- **判定門檻沒有放寬**：在對出版商頁實跑過之前，第 4 源只當佐證，不計入「至少兩源」。
- 沒有對 Safari 實跑過；落地主機區塊以假的 `safari-browser` 測過 bash 與 Python 兩段。

## #566 — `akashic-verify-venue` 加「對外形」步驟：查證確立正式刊名時指定或確認 `authorized`（按需判定）

使用者 2026-10-01 對 #600 的裁決「按需判定」取代 #566 原本的全量 campaign：既有的機械 `authorized` 不跑一輪，只在查證或攣生合併碰到那一本時判定。#564（store format 22）讓判定記錄寫得進 store，這個 skill 才接上最後一端。**這需要 format 22 的 store 與對應的 `akashic`／`akashic-mcp`**（`update_venue` 的 `authorize` 必附 `judgement`；format < 22 具名拒絕）；2026-10-01 的 live store 是 format 18，升 marker 是使用者的動作。

- **報告多第 5 項**：本次要指定或確認的對外形（venue key、名字、現況、動作、理由、證據 digest）。閘是使用者確認第 5 項；一句裸的「apply」只確認配對，第 4 項（ISSN）一樣各問各的。
- **兩種結論都寫進 store**：名字已經是 `authorized` 就**確認**（寫一筆「確認：理由」，這是最常見的結論）；不是就**指定**（同書寫系統原本的指定被換下、留在 names 不標 variant，並寫「撤回」）。呼叫是 `akashic_update_venue` 的 `authorize`＋`judgement`（可附 `rests_on`），單獨一次呼叫。
- **列進第 5 項的門檻同「什麼時候可以停」**：正式刊名有至少兩源支持；第 2 項說不可判定的（沿革未定、多刊命中、分裂的刊）不列。已有判定記錄的名字不重判，除非這次查證與它衝突。
- **按需、不掃全庫**：485 筆 venue 中 470 筆有機械 `authorized`（2026-10-01 live store），沒被碰到的維持原樣。進度量測是「`authorized` 至少有一筆名字分類判定記錄的 venue 數」（目前 0），不再是 `authorized != [names[0]]`——確認既有的 `names[0]` 不改變 `authorized`，那樣量永遠是 0。
- **攣生合併**：機械值的 `authorized` 合併只提醒、不擋；被併者的 `authorized` 帶判定記錄而合併會降級它時 `resolve-divergence` 拒絕，出路（在被併者撤回、或在倖存者指定）寫在 skill 裡。`akashic-merge-twins`（只併 work）加一條邊界指向它。
- 沒有對真 store 實跑這一步（live store 的 format 不夠）；命令與回應用 format 22 的暫存 store 實跑過確認、指定、攣生合併被拒三種情形。

plugin 版號沒有動（同 #692：skill 文字改動）。

## #693 — `akashic-mcp` wrapper 的下載失敗訊息

`plugin/bin/akashic-mcp-wrapper.sh` 在沒有現成 binary、兩條下載路徑都失敗時印的 ERROR：首版（#693 把「repo 為 private」的敘述拿掉時）寫成「下載走 gh，需先 gh auth login」，但 repo 已公開、`gh` 不可用時 `curl` 退路拿得到，那句把人指錯方向。現在說出兩次嘗試（`gh release download <tag>`，沒有安裝 `gh` 時寫「略過」；再 `curl` 公開的 release 網址，網址印出來）與可能的原因（沒有網路、該版本的 asset 還沒上傳、網路擋住 github.com），並明說不需要 `gh auth login`。下載與安裝的行為沒有改。

同一輪 #693 把 plugin 散文檔（`akashic-bootstrap`、`akashic-disambiguate`、`akashic-import-wos`、`akashic-promote-literals`、`akashic-fetch-fulltext`、`akashic-venue-works` 的 skill 與 references、`plugin/rules/assertions-must-be-measured.md`）裡「本 repo 為 private、無存取權者取不到」的敘述改成實際原因——那些規則檔與原始碼不隨 plugin 出貨、plugin 安裝處讀不到；也把私有下游 repo 的名字與 issue 號改成角色描述。只改敘述，不改任何步驟或判準。

wrapper 下載後不驗完整性（沒有核對 release 流程已產出的 `.sha256`、沒有 `codesign --verify`）是既有的缺口，記為後續，這一次沒有做（追蹤：#714）。

## #705 — 寫了、但搬移後的 legacy 拷貝沒刪掉的那一筆記在 `writtenWithLegacyCopy`

寫一筆既有的 work 或 person 時，#631 會把舊佈局的 `entries/<citekey>.yaml`／`people/<key>.yaml` 搬進 `entities/`：先寫新檔、再刪舊檔。舊檔刪不掉時新內容已經寫進去了，同一筆記錄留下兩份。先前各工具的說法不一：`akashic_import_zotero` 同時列在成功清單與 `writeFailed`，其他逐筆收容的工具只列在 `writeFailed`，沒有收容的工具整個呼叫以錯誤結束、同一批後面的記錄沒寫。

現在一律記在成功那一側。十三個會寫既有 work／person 的工具（`akashic_libraries`、`akashic_set_status`、`akashic_tag`、`akashic_link`、`akashic_resolve_people`、`akashic_update_entry`、`akashic_resolve_venues`、`akashic_resolve_organizations`、`akashic_update_person`、`akashic_import_zotero`、`akashic_enrich_from_zotero`、`akashic_enrich`、`akashic_import_wos`）：

- **成功回應**多一個鍵 `writtenWithLegacyCopy`，只在非空時出現、不截。每筆是 `{kind, key, written, legacyFile, detail}`：`kind` 是 `work` 或 `person`，`written` 是寫進去的 `entities/<id>.yaml`，`legacyFile` 是沒刪掉的那一份，`detail` 是刪不掉的原因。這一筆不在 `writeFailed` 或其他失敗清單裡，照常算在寫入的計數與清單。
- **錯誤回應**：同一份報告以文字放在錯誤訊息**最前面**，第一行以 `writtenWithLegacyCopy` 開頭，空一行之後才是原本的錯誤（同日第一輪驗證之前是附在末尾）。work 的兩份共用同一個 citekey，寫入之後的 index rebuild 會撞重複，所以會重建 index 的工具在這種狀態下多半回錯誤，報告就在錯誤訊息裡。（#709 起不再如此：index 以 `entities/` 那份為準，這種狀態下回成功，見上一節。錯誤回應只剩寫了之後別的步驟失敗的情形。）先讀到報告再決定要不要重試：兩份並存時重試會被拒絕，要先刪掉 legacy 那一份。person 的兩份不擋重建，回成功。
- **成功回應已帶這個鍵時**（`akashic_import_zotero`）：同一次呼叫另外留下的那幾筆併進同一個陣列，回應仍是一份 JSON。`akashic_import_zotero` 的 index rebuild 失敗時，這幾筆不再嵌在錯誤訊息的報告裡（那一段有長度上限、會被截掉），改放在錯誤訊息最前面、不截。
- **處置**：確認 `entities/` 那一份是新的之後，刪掉 legacy 那一份。刪掉之前 load 會把這筆記錄標成無法唯一定位，寫入它的工具會拒絕。
- `akashic_import_zotero`：`writeFailed` 不再有以「已寫入」開頭的訊息（#702 的例外改掉），它記的是沒有套用的那一步。同一趟稍早一步已寫入這一筆、之後的步驟被拒時（兩份並存），`writeFailed` 那一則說出前一步寫了、這一步沒有套用；同一筆有不只一則時以「；」串接，不再後蓋前。

第二輪驗證之後（2026-10-01）：

- **有上限**：`writtenWithLegacyCopy` 至多列 20 筆（依 kind、key 排序留前面的），另給 `writtenWithLegacyCopyTotal`（完整筆數）與 `writtenWithLegacyCopyTruncated`，三個鍵同進同出。錯誤回應最前面的人可讀報告同一個上限：標題是完整筆數，多出的一行說還有幾筆、`akashic validate` 會逐筆列出。CLI 全列。
- **同一次呼叫對同一筆寫第二次**：第一步寫了、legacy 拷貝刪不掉，第二步被拒絕（兩份並存）時，拒絕訊息一律以「同一個操作稍早已寫入這一筆（見 writtenWithLegacyCopy）」開頭（先前只有 `akashic_import_zotero` 這樣說）；`writtenWithLegacyCopy` 那一列多一個鍵 `laterWriteNotApplied`，說之後的寫入沒有套用。`akashic_import_zotero` 不再把第二步列在 `writeFailed`（上一段最後一條自此不成立）；多來源的 work（主來源加附加來源）在同一趟各寫一次時就是這個形狀。處置不變：刪掉 legacy 那一份、重跑。
- CLI `akashic`：寫入之後失敗時，stderr 的第一行說 stdout 上報告過幾筆已寫入、不要重跑；`--json` 與其他印 JSON 的命令（`tag`、`update-person`……）寫入之後失敗時，stdout 是一份只有這三個鍵的 JSON，不再是 JSON 以外的文字。

第三輪驗證之後（2026-10-02）：

- **新鍵 `writtenWithLegacyCopyNotApplied`**：成功清單截到 20 筆時，「之後的寫入沒有套用」只標在被截掉的那一列上，唯一的回報就跟著不見。現在另給這個鍵＝完整的沒套用筆數（在截斷之外），只在大於 0 時出現（沒有這個鍵＝零筆）；併進已帶這個鍵的回應時兩邊相加。錯誤回應的人可讀報告在「另有 N 筆未列出」那一行補說其中幾筆沒套用。十三份工具說明共用的那一句多點名這個鍵。處置不變：刪掉 legacy 那份、重跑。
- CLI `akashic`：命令以沒有訊息的非零結束碼收場（例如 `import-zotero` 的 `writeFailed`）時，stderr 先前是空的；現在第一行照給（說已寫入幾筆、不要重跑、原因見 stdout 的報告）。

第四輪驗證之後（2026-10-03）：

- CLI `akashic`：stderr 的第一行不再一律說「不要重跑」。那幾筆裡有之後的寫入沒套用的（`laterWriteNotApplied`）時，說「其中 N 筆……刪掉 legacy 那份之後要重跑」；都沒有時只說它們不必為了自己重跑；以沒有訊息的非零結束碼收場時，另說非零的原因在 stdout 的報告裡、那一部分可能需要重跑。先前那一句恰好在需要重跑的兩種情形叫人不要重跑。
- 十三份工具說明共用的那一句改短：兩個附屬的鍵以「鍵名加 Total／加 NotApplied」指名（`writtenWithLegacyCopyTotal`、`writtenWithLegacyCopyNotApplied`）。~~內容不變~~（2026-10-04 更正：四件事都在，但完整鍵名不再出現在任何說明裡、`writtenWithLegacyCopyTruncated` 也沒寫進去；組出來的鍵名由測試釘住）。回應鍵沒有改。

第五輪驗證之後（2026-10-04，只改文字與測試）：

- `writtenWithLegacyCopy` 的人可讀標題（CLI 報告、MCP 錯誤回應、App 側欄同一句）不再說「刪掉 legacy 那份即可」，改成「確認 entities/ 那份是新的之後刪掉 legacy 那份」——同一份報告裡標了 `laterWriteNotApplied` 的列刪掉之後還要重跑，那一句在逐筆的列上。
- 共用那一句的組字（「鍵名加 Total／加 NotApplied」）由測試釘住：組出來的名字要是回應裡真的鍵，帶這一句的說明恰十三份。說明沒有改。

## #695 — `akashic_enrich` 的來源欄位與 `references` 的空陣列（不相容）

plugin 的 wrapper 會自動下載新版 `akashic-mcp`，skill 文字可能比 binary 舊，所以把會讓既有呼叫失敗的改變寫在這裡。plugin 版號沒有動。

**`akashic_enrich` 的 `sourceURL`／`sourceRetrieved`／`sourceStatus` 改走 `akashic_update_person` 的 `references` 同一份形狀檢查**，下列提案先前寫得進去、現在整批拒絕、零寫入：

- `sourceURL` 不是 http／https（`file:`、`ftp:`、沒有 scheme）、主機為空、或含帳密（`user:pass@`）。離線來源只給 `sourceDigest`（回顯、不寫 reference）。
- `sourceRetrieved` 不是 ISO 8601 日期或日期時間（裸日期 `YYYY-MM-DD` 照收）。
- `sourceStatus` 不在 100–599。
- 給了 `sourceURL`、`sourceRetrieved` 或 `sourceMediaType`，卻沒給 `sourceStatus`。先前這是「值照補、reference 不寫」（`provenanceSkipped`），現在是錯誤。

只給 `sourceDigest` 的提案不受影響，仍是回顯。蛇形別名（`source_url` 等）走同一道檢查。

同日的第一輪驗證之後，同一個形狀函式再多拒下列輸入，`akashic_enrich` 的來源欄位與 `akashic_update_person`／`akashic_update_venue` 的 `references` 一起：

- url 的 `@` 後面接組合符號、ZWJ 或 VS16（`https://user:pw@\u0301example.org/`）。先前這種帳密會通過檢查、寫進 store；現在說「含帳密」。
- url 含控制字元、格式字元（方向控制、零寬字元）或任何空白（空白要編成 `%20`），或主機部分含反斜線。
- media type（`sourceMediaType`／`media_type`）含這類字元，或前後有空白。內部的空白照收（`text/html; charset=utf-8`）。
- `sourceRetrieved`／`retrieved` 的時區偏移沒有冒號（`+0800`）先前就被拒，錯誤訊息現在會直接說「偏移要帶冒號」。

第二輪驗證之後（2026-10-01），同一個形狀函式再多拒下列輸入（兩個工具一起）：

- url 的主機部分含全形或相容形的定界符（`＠`、`：`、`／`、`﹫`、`℀` 這類，相容分解後含 `@ : / ? # \`）。`https://user:secret＠example.org/` 先前會通過帳密檢查、寫進 store。IDN 主機（`https://例え.jp/`）不受影響。
- url 的 port 不是 ASCII 數字（`https://example.org:hunter2/`、全形數字）。空的 port（`https://example.org:/`）照收。
- media type（`sourceMediaType`／`media_type`）是空字串或只有空白。`akashic_enrich` 的空字串仍視同沒給，只是不再以 `media-type: ''` 寫進 reference。
- `akashic_enrich` 的 `sourceDigest` 前後有空白或換行。先前乾跑說會寫、實跑被拒。

錯誤訊息有三處改變：`sourceRetrieved`／`retrieved` 不合時，理由排在前面、收到的值排在後面（「收到的值：「…」」），值過長或含隱形字元時截短，理由不再被截掉；`https://` 前面多了空白或隱形字元時，訊息說的是那些字元，不再說「只收 http／https」；url 含控制或格式字元時（整條網址都檢查，含路徑與 query），補救改成百分比編碼（ZWNJ 是 `%E2%80%8C`）或 punycode，不再說「拿掉再送」——拿掉會變成另一個網址。帳密的拒絕訊息改說它管的是 retrieval reference 的 url；`akashic_enrich` 提案裡 `fields.url` 的值照舊原樣收下。只給 `sourceDigest` 時 `provenanceSkipped` 的說法改成「只給了 sourceDigest：回顯、不寫 reference（離線來源的做法）」。

仍待裁決：`akashic_enrich` 只給 `sourceMediaType`（沒給 URL 與取得日期）也被當成要 `sourceStatus`，整批拒絕。這一條沒有改。

第三輪驗證之後（2026-10-02）：

- **`sourceDigest` 前後的空白只在 ~~reference 真的會寫~~ 四個來源欄位齊備時才拒絕**（2026-10-05 更正：判準是四欄齊備，不是 reference 一定會寫——見下方第五輪）：只給 digest（回顯、不寫 reference）時，前後的空白或換行照舊收下（trim 之後驗；只有空白視同沒給）——先前第二輪起整批拒絕，而且理由「reference 記的是送來的原值」在那一格不成立；`shasum` 的輸出帶換行。給了 `sourceURL`／`sourceRetrieved`／`sourceMediaType` 時仍驗原值。
- url 的方括號 IPv6 位址要有結尾 `]`、括號內只收十六進位／冒號／點（可接 `%25` 加 zone id）。`https://[user:hunter2/x`、`https://[hunter2]/x` 先前會通過（繞過 port 的檢查），現在整批拒絕；真的 IPv6 位址（含加 port）照收。
- 訊息：「sourceDigest 不是 `sha256:` …」不再重複說「整批拒絕、零寫入」；相容定界符的拒絕訊息不再含字面的反斜線（在 MCP／CLI 出口會被逃脫成 `\u{005C}`）。
- `akashic_enrich` 的輸入說明（`sourceURL`／`sourceRetrieved`／`sourceMediaType`）補上字元規則的摘要。
- 仍待裁決（沒有改）：控制字元與空白的拒絕涵蓋整條網址（路徑與 query 也是）——範圍使用者沒有裁過；`sourceMediaType` 單獨給仍整批拒絕。

第四輪驗證之後（2026-10-03）：

- url 的方括號裡要是解析得開的 IPv6 位址（`[1234]`、`[cafe:babe]`、`[....]`、`[:::::]` 先前會通過），zone id 要是 `%25` 加 1–15 個位元組（unreserved 字元或 `%HH`）：`[::1%hunter2]`、`[::1%]`、`[::1%25]`、`[fe80::1%en0]` 現在整批拒絕。`[fe80::1%25en0]` 照收。兩個面（`akashic_enrich` 的 `sourceURL`、`akashic_update_person`／`akashic_update_venue` 的 `references`）同一個函式。
- `sourceDigest` 前後的空白只在 ~~reference 真的會寫——~~`sourceDigest`、`sourceURL`、`sourceRetrieved`、`sourceStatus` 四欄都給了~~——~~時才拒絕（2026-10-05 更正：四欄齊備不等於 reference 會寫，見第五輪）；先前給了 url、取得日期或 media type 之一就拒絕，而缺取得日期時 reference 根本不寫。
- reference 不寫時，回應的 `sourceDigest` 回顯 trim 之後的值（先前回顯原值，換行成了 `\u{000A}`）；只有空白的 digest 視同沒給，不再回顯、也不再說「只給了 sourceDigest」。
- 長度超過上限的拒絕訊息不再把「整批拒絕、零寫入」說兩次。

**`akashic_update_person` 的 `references: []`（空陣列）改成拒絕**，與 `akashic_update_venue` 同一句話。先前 person 這一面是 no-op。沒有要附的 reference 就不要給這個鍵。

第五輪驗證之後（2026-10-04，只改文字與測試，行為不變）：

- `sourceDigest` 帶空白的拒絕訊息改成「四個來源欄位齊備時 reference 記原值」：判準是四欄齊備，不是 reference 一定會寫——目標欄位已在、記錄找不到、store format 收不下時什麼都不寫，帶空白的 digest 照樣整批拒絕~~（冪等重跑一份已套用的提案檔會多一次拒絕）~~（2026-10-05 更正：這個後果在本版不可達——帶空白、四欄齊備的提案第一次就被拒，不可能先被套用；可達的是目標欄位已在時帶空白仍拒、去掉空白則是「已有」）。
- 方括號 IPv6 的誠實邊界（寫進 store 格式文件）：這是語法檢查，位址形狀的內容擋不住（合法位址本身裝得下 32 位十六進位、zone 裡 15 個位元組以內的英數字或 `%HH` 照收、zone 不限連結本地位址）；Darwin 的 `inet_pton` 收每群多於四位的前導零與 IPv4 八位元組的前導零（glibc 不收，拒絕集合依平台而異）；port 不驗位數與 0–65535 的範圍，百分比編碼的帳密看不出來。

## #703 — `akashic_store_source` 單檔上限 256 MiB

超過 268,435,456 bytes（256 MiB）的檔整個拒絕、不截斷、零寫入；錯誤訊息說出路徑、實際大小與上限。內容改成逐塊讀，目錄與 FIFO 以錯誤拒絕、不會讓呼叫卡住。回應鍵與形狀不變；plugin 版號沒有動。

**R1 verify 之後**：先前這裡寫「記憶體與檔案大小無關」，那句不成立——每塊的緩衝留到行程結束，存 128 MiB 的檔尖峰 RSS 約 285 MB（比整份讀進來還多）。現在每塊讀完就釋放（實測多約 1 MB）。訊息裡的上限寫成 `256 MiB`（數值沒變）。~~store 放在不支援排他改名的檔案系統（exFAT、FAT32）時先前存不進去，現在退到 hard link 或確認後一般改名。~~（b26 F6：不再退到一般改名；兩者都不支援的磁碟區現在整個拒絕，見下方「b26 F6 之後」。）`akashic_doctor` 的 `sources` 多兩個鍵：`strayTemporaryFiles`（中斷的存檔留下的暫存檔，路徑與大小，至多 20 筆）與 `strayTemporaryFilesTotal`。

**R2 verify 之後**：

- `akashic_store_source` 的位址上已有東西時，只有大小相同的普通檔算「已經在了」；位址被目錄、symlink（含懸空的）或大小不同的檔佔住，**以錯誤拒絕、不寫 index**。先前這種情形回成功、寫一列 index，位元組其實沒存（R1 引入的回歸；R1 之前會以真檔取代懸空 symlink）。回應多一個鍵 `bytesWritten`：這一次才存的是 `true`，位址上早有同一份是 `false`。
- `akashic_doctor` 的 `sources` 再多兩個鍵：`occupantProblems`（位址上不是普通檔，或普通檔的大小與 `index.jsonl` 記的不同；每則 `path`、`kind`，`notRegularFile` 帶 `occupant`、`sizeMismatch` 帶 `storedBytes`／`indexedBytes`，至多 20 筆）與 `occupantProblemsTotal`。`strayTemporaryFiles` 每則多 `ageSeconds`（最後修改到現在）與 `possiblyInProgress`（一小時內還在動，可能是正在進行的存檔——不要刪）。只報不刪。
- 存檔進行中收到 `SIGTERM`／`SIGINT`／`SIGHUP` 會先刪掉進行中的暫存檔再結束。
- ~~`store-source` 碰到不支援排他改名與 hard link 的檔案系統（exFAT、FAT32），第三條路從「確認後一般改名」改成排他建立目的檔再複製，不會覆寫同一時間別人放進來的檔。~~（b26 F6：第三條路拿掉，見下。）

**b26 F6 之後**（使用者 2026-10-02 裁決）：

- **`sources/` 所在的磁碟區做不到不覆寫的原子放置（`RENAME_EXCL` 與 `link(2)` 都不支援，exFAT、FAT32）時，`akashic_store_source`（與 `store-source`、`copy-zotero-attachments`）每一次存檔都具名拒絕、零寫入**，訊息說要把 store 放在 APFS 或 HFS+。拒絕在建立任何檔案之前由磁碟區的能力旗標擋下；位址上已有同一份內容也一樣拒絕。先前的第三條路（排他建立目的檔再逐塊複製）拿掉——exFAT 上新建檔案的 inode 在第一次寫入後會變，失敗清理與訊號清理都失效，半截檔會留在內容位址上、之後被記進 index。live store 在 APFS 上，不受影響。
- 存檔同步到裝置時，`F_FULLFSYNC` 回真的 I/O 錯誤（`EIO` 等）就拒絕，不再被後面成功的 `fsync` 蓋掉；只有它回「不支援」才退到 `fsync`（b29 V5 起「不支援」是六個 errno，見下）。
- `akashic_doctor` 的 `sources.strayTemporaryFiles[].ageSeconds`：修改時間在未來超過 300 秒（時鐘被往回撥、跨時區的 FAT 卷）時是 `null`（與「讀不到」同值）、~~`possiblyInProgress` 是 `false`~~（b29 V5 起是 `true`，見下）——先前被夾成 `0`、永遠算「一小時內還在動」。
- 大小與 index 不符的訊息（doctor、`update-entry --add-source`）兩邊都說：存檔被截短、接長或換掉，或是 index 那一列的 `bytes` 記錯（重存不會改既有的列，要手改 `index.jsonl`）。`update-entry --remove-source` 對大小不符的 blob 仍帶 index 的取得記錄。

**相對於上一個發行版的行為改變**（b29 V5 補記）：#703 之前的 binary（`mcpb/manifest.json` 的 0.12.1）在 exFAT／FAT32 上的 store **存得進去**（Foundation 的原子寫入）；現在每一次 `akashic_store_source`／`store-source`／`copy-zotero-attachments` 都被拒，**包括位址上已有同一份內容、只需要補一列 index 的那一筆**。既有的 blob 照樣讀得到，`akashic_doctor` 與 `validate` 照常。要繼續存檔，把 store 搬到 APFS 或 HFS+ 的磁碟區上。上面「live store 在 APFS 上，不受影響」只說 live store。

**b29 V5 之後**：

- 磁碟區**沒有回報**能力旗標時（網路掛載、FUSE 之類，未實測），寫入之前在分片目錄裡實際放一次空的探測檔：做不到就同一句拒絕、零寫入、不補 index——先前位址上已有同一份內容的那一筆不經任何放置呼叫就回成功，缺條目時還補一列。拒絕也因此在複製內容之前。`copy-zotero-attachments` 的乾跑不探測（乾跑不寫），旗標讀不到時實跑逐筆探測、做不到才逐筆拒絕（探測做得到就照常存——b31 W5 更正：先前這裡寫「實跑逐筆拒絕」）。
- 同步的「不支援」多三個 errno（`ENOTTY`、`ENODEV`、`ENOSYS`）：沒有 `F_FULLFSYNC` 的磁碟區上不再每次都以「同步到裝置失敗」拒絕，改退到 `fsync`；真的 I/O 錯誤（`EIO`、`ENOSPC`、`EDQUOT`、`EROFS`）照樣拒絕。訊息說出 errno 與它的說明。
- `akashic_doctor` 的 `sources.strayTemporaryFiles[].possiblyInProgress`：時間不可信（`ageSeconds` 是 `null`）時是 `true`——判不出就不要刪；CLI 對同一個檔不再說「中斷的存檔留下的——…可以刪掉」。
- `akashic_store_source` 的說明先前寫「exclusionVerified=false 時拒絕」，與行為相反：`false` 是 store 不在 git 工作樹內、排除沒驗，**照存**；sources/ 未被 git 忽略才拒絕。說明已更正，行為沒變。

## #700 — `tools/list` 的說明補了幾個回應鍵

只改說明文字，回應本身沒有變。`akashic_person` 的說明補 `orcid`、`unknownFields`（有才出現）；`akashic_enrich` 補 `partial`（識別碼部分解析時該筆帶它）、`index`、`citekey`；`akashic_update_venue` 的 `displayNameChanged` 補 `（before／after）`；`akashic_store_source` 補 `digest`；`akashic_doctor`、`akashic_record_divergence` 與三個 `akashic_resolve_*` 把幾個鍵名改寫成標點或括號相鄰的形式（`truncated＝true`、`skipped（具名）`）。`tools/list` 約多 134 bytes（51,997 → 52,381 是 #703 的部分，→ 52,515 是這一張）。

**b26 F6 之後**：`akashic_libraries` 的說明把 `libraries` 寫成鍵名的形式（先前只靠 store 的欄位路徑 `akashic.libraries` 過關）；`akashic_doctor` 的 `sources` 說明寫齊 `occupantProblems[]`、`strayTemporaryFiles[]` 與它們的元素鍵（`path`、`kind`、`occupant`、`storedBytes`、`indexedBytes`、`bytes`、`ageSeconds`、`possiblyInProgress`）；`akashic_store_source` 的說明刪掉與 `retrieved` 參數說明重複的一句。回應本身沒有變；`tools/list` 整體 54,515 → 54,513 bytes（−2）。

**b29 V5 之後**：`akashic_tag`、`akashic_libraries` 的說明寫出回應的鍵（`回 citekey、tags（改後清單）`、`回 citekey、libraries（改後清單）`——先前 `tags` 只出現在參數說明「要加的 tags」、`libraries` 只出現在「改 entry 的 libraries」這句講輸入的散文）；`akashic_resolve_venues` 的「各腿回」補 `rejected`；`akashic_doctor` 的 `sources` 說明補四個舊鍵 `orphanBlobs`／`danglingIndexEntries`／`malformedIndexLines`／`unreadableShards`，`ageSeconds` 寫明 `null`＝判不出。回應本身沒有變；`tools/list` 這一輪 +246 bytes（修正輪分支上量的 58,938 → 59,184；與同批其他修正一起推上 main（`e5182cf1`）後實測 58,971，預算 60,000——b31 W5 LOW 10：先前只寫分支上的絕對值）。

## #704 — `akashic_import_zotero` 的 `residualFields` 說明改成「這次讀到的條目」

計數與鍵名不變。說明先前寫「未映射欄位→次數」，CLI 則寫「已以原名入庫」；計數其實是這次讀到的每一個 Zotero 條目（含沒變動、略過、寫入失敗的），所以寫入失敗的那一筆並沒有入庫。說明與 CLI 訊息改成「這次讀到的條目中未映射的欄位」（使用者 2026-09-30 裁決 (a)）。


## #702 — `akashic_import_zotero` 的三個清單只記寫進去的那一筆

`authorsPreserved`、`authorsOverwritten`、`fieldsRemovedByPull` 改成寫入成功之後才記。先前目的檔被隔離或寫入失敗的那一筆，也會出現在這三個清單裡，但它沒有寫。現在它只在 `quarantineConflicts` 或 `writeFailed` 裡。鍵名與形狀不變。一個例外：內容已寫進 `entities/`、只有搬移後的 legacy 檔沒刪掉時，那一筆寫了，照常在各清單，`writeFailed` 的訊息以「已寫入」開頭、說明留下兩份。（#705 起這一筆改記在 `writtenWithLegacyCopy`，不在 `writeFailed`，見上。）

## #608、#694、#696 — `akashic_import_zotero` 的回應形狀改變

plugin 的 wrapper 會自動下載新版 `akashic-mcp`，skill 文字可能比 binary 舊，所以把呼叫端讀得到的改變寫在這裡。plugin 版號沒有動。

- **清單上限（#696）**：`created`、`updated` 等 citekey 清單在 MCP 面各至多 20 筆。完整筆數在 `listTotals`（清單名 → 總數），被截的清單名在 `truncatedLists`。CLI 照舊全列。
- **失敗清單不截**：`writeFailed` 與 `quarantineConflicts` 永遠完整，也不進 `listTotals`。這與 `akashic_enrich` 的先例一致。
- **新桶 `updatedHashOnly`（#694）**：主來源的 hash 不同，而 Zotero 那一筆已同步、`version` 大於 0 且沒前進時，列在這裡，不列在 `updated`。寫入行為與 `updated` 完全相同：整份改寫書目欄位，也會覆寫 literal 作者。
- **判準改變（#608）**：附加來源的 `secondarySourceHashOnly` 改用同一個判準。先前只看 `version`；從未同步、或有未同步本地編輯的條目，現在一律列在「有變動」。
- **補上兩個鍵**：MCP 回應新增 `authorsOverwritten`（有上限）與 `fieldsRemovedByPull`（不截）。先前只有 CLI 印，MCP 呼叫端看不到 pull 覆寫了什麼。

## #674、#663 — MCP 呼叫端看得到的契約改變（不相容）

plugin 的 wrapper 會自動下載新版 `akashic-mcp`，skill 文字可能比 binary 舊，所以把會讓既有呼叫失敗或讀不到值的改變寫在這裡。plugin 版號沒有動。

**`akashic_update_person` 的 `references`（#674）收緊成與 `akashic_update_venue` 同一個解析**，下列輸入先前寫得進去、現在整個呼叫拒絕：

- retrieval 沒給 `status`（先前預設 200）；`status` 不是 100–599 的整數。
- 不認得的鍵（先前靜默忽略）；`value`／`media_type` 不是字串、`rests_on` 有非字串元素。
- 一次超過 200 筆、`statement` 超過 4,096 位元組、`rests_on` 超過 20 個。
- `url` 不是 http／https（`file:`、`ftp:`、沒有 scheme）、主機為空、或含帳密（`user:pass@`）——離線來源改用 judgement 型。
- `retrieved` 不是 ISO 8601 日期或日期時間（裸日期 `YYYY-MM-DD` 照收）。

`akashic_enrich` 的 `sourceURL`／`sourceRetrieved`／`sourceStatus` 沒有跟著收緊（#695，待裁決）。（2026-09-30：#695 已裁決並收緊，enrich 走同一個形狀函式，見上方 #695 一節。）

**`akashic_resolve_people` 的隸屬欄位（#663）**：只被觀測到（`attested`）的隸屬先前給 `formerAffiliation` 加 `formerAffiliationAttested`，現在給 `observedAffiliation` 加 `observedAffiliationAt`；`formerAffiliationAttested` 拿掉了，`formerAffiliation` 只給宣稱已結束的段。讀 `formerAffiliation` 判斷「這個人離開了哪裡」的呼叫端，對只被觀測到的人現在讀不到值——那正是這次要修的誤讀（被看到過不等於離開了）。

## #629 R3 驗證的補充

- 取 PDF 的請求被站上的轉址帶到別的 origin 時，`fetch` 不讀本文、不存任何檔，結束碼 1、stderr 寫 `redirected off-site`（先前同源檢查只綁
  第一跳，`fetch` 跟著轉址走、帶著 credentials）。與 `points off-site` 同一個處置：網站本身的性質，列入需要人、不重試。
- `--landing` 是 doi.org 網址時取 DOI：scheme 與主機不分大小寫（`https://DOI.org/…` 先前取不到 DOI、必然停在結束碼 5），只認
  `https://doi.org/` 與 `https://dx.doi.org/`。
- 說明更正：`--landing`／`--prime` 的主機檢查是字面的形狀檢查、不解析 DNS，先前寫成「公開的網域名稱」；錯誤訊息改成
  `must be an https:// URL whose host looks like a plain DNS name`。

## #629 R2 驗證的補充

- `--landing`、`--prime` 的主機要長得像一般的網域名稱（字面的形狀檢查、不解析 DNS——解析到私有位址的名稱照樣通過）：`localhost`、IP 位址、帶埠號或 `user@` 的主機、以 `local`／`internal`／`corp` 等結尾的名稱、
  `.`／`..` 路徑段、引號／反斜線／`$`／`#`／空白一律拒絕（結束碼 1，碰瀏覽器之前）。doi.org 網址裡 SICI 式 DOI 的 `<`、`>` 照收。
- 頁面自己給的 PDF 連結在頁面裡解析成絕對網址再比 origin；不是同站的 `https://` 絕對網址（含反斜線、`///host` 這類瀏覽器會解成別站的形狀）
  一律拒絕，stderr 寫 `points off-site`（結束碼 1；是頁面的性質，不是操作錯誤）。
- 寫輸出檔時的暫存檔名改成 `.<隨機碼>.<目的地檔名>`，git 閘連它一起問：只以 `*.pdf`、`*.response.txt` 忽略的目錄照常可用；只逐字忽略
  最終檔名的目錄現在會被拒絕。
- `bot-signals`：訊號句緊接 U+0345 時不再漏（R1 的字元類在不分大小寫下多收了這個組合標記）。`crossref-match`／`calibrate`：Crossref 回應裡
  孤立的代理對換成 U+FFFD，不再被當成「不是 JSON」而整批停。

## #629 R1 驗證的補充——使用者可見的改變與 skill 對 `akashic` CLI 的版本需求

**先決條件（三個 skill 與 `references/web-access.md`）**：`akashic-fetch-fulltext`、`akashic-bootstrap`、`akashic-venue-works`、`akashic-promote-literals` 現在要呼叫
`akashic fulltext …`／`crossref-match`／`abstracts-to-proposals`／`literal-census`。plugin 只自動下載 `akashic-mcp`、**不出貨 `akashic` CLI**，
所以 plugin 的文字可能比你機器上的 CLI 新。舊 binary 的症狀：`akashic fulltext bot-signals` 印 `unexpected arguments: 'fulltext', 'bot-signals'`、
結束碼 64。**中止條款靠這組子命令**，所以 web-access.md〈開始前〉第 4 點要先確認；片段也改成依結束碼處理——只有 `bot-signals` 的結束碼 1 才是「沒有訊號」，
0 是命中、其他任何碼（64、127、當掉）都當成「這個檢查沒有跑成」＝有疑慮，停下。`plugin.json` 的 `binary_version`（0.12.1）要在含這些子命令的 release 之後升。**目前 `akashic` CLI 沒有 release asset**（`akashic-mcp-wrapper.sh` 只下載 `akashic-mcp`、
`scripts/release-signed.sh` 只發布那個 asset）：CLI 只能由 repo 建置（`swift build --product akashic`）。plugin 使用者怎麼取得它記在 #633（把 CLI 加進 release asset，或讓 wrapper 一併下載）。

**這一輪額外改變的行為**（`akashic fulltext fetch`，程式現在強制過去只寫在文件裡的不變量）：

- `--expect-profile` **命令列必填**（缺＝結束碼 64）；`--landing`、`--prime` 只收 `https://`；頁面自己給的 PDF 連結若 origin 與頁面不同，
  不發 `credentials:'include'` 的 fetch（結束碼 1、分頁留著）。
- 三個輸出目的地（`--out`、`*.unverified.pdf`、`*.response.txt`）若已存在且是目錄、symlink 或特殊檔，在碰瀏覽器之前就拒絕（結束碼 1）；覆寫普通檔改為
  同目錄暫存＋原子替換，失敗時原檔還在。
- 輸出目錄的祖先有 `.git` 時，git 答不出來（起不來、`rev-parse` 非零、`check-ignore` 出錯）一律拒絕，不再放行。
- `--title`／`--pages`／`--doi` 的值可以以連字號開頭。
- 用法錯誤結束碼：`fetch`（缺必填旗標、未知旗標）1→64；`verify` 缺 `--title` 2→64；`url-rule` 缺引數 2→64；`jitter` 參數不合 1→64。

**`akashic fulltext calibrate`**：新增 [`references/calibrate.md`](skills/akashic-fetch-fulltext/references/calibrate.md)（怎麼準備 Crossref 回應目錄、結束碼 0／1／3／4、`--partial`）。
缺記錄時列出**完整網址**；DOI 形狀不合格的不組網址；一個檔案都沒量到 → 結束碼 4（先前 0）。原本那組 29 份的校準數字（22/28、0/808）是舊腳本量的，
**移植後沒有重跑**（那批 PDF 不在本機）。

**`akashic crossref-match`**：`-o` 拒絕寫到既有的 symlink／目錄、原子替換、權限 0600；查詢回應形狀不對（`message` 不是物件、`items` 不是陣列）→ 具名中止（結束碼 1），
不當成「沒有候選」。**`akashic abstracts-to-proposals`**：JSON 語意與 Python 的 `json.loads` 一致（重複鍵取最後一個、字串內的 U+FEFF 保留、尾隨逗號拒絕）；
store 解析失敗時訊息是解析失敗本身，不是「不是合法的 digest」。

**`akashic literal-census`**：`entities/`、`entries/`、`people/` 任一個存在但列不出來，一律具名拒絕輸出計數（exit 3），不再印全零的四域報告（那讀起來像「literal 歸零」）。

## #629 — 取全文、Crossref 比對與摘要轉換的腳本變成 `akashic` 子命令

**使用者可見的改變**（`akashic-fetch-fulltext`、`akashic-bootstrap`、`akashic-venue-works` 三個 skill；**這三個 skill 現在需要含這些子命令的 `akashic` binary**，
舊 binary 上 skill 的指令會失敗於「找不到子命令」）：

| 舊 | 新 |
|---|---|
| `scripts/fetch-fulltext.sh` | `akashic fulltext fetch`（旗標與結束碼契約不變） |
| `scripts/verify_pdf.py` | `akashic fulltext verify` |
| `scripts/pdf_url_rules.py` | `akashic fulltext url-rule` |
| `scripts/bot_signals.py` | `akashic fulltext bot-signals` |
| `scripts/jitter.py` | `akashic fulltext jitter` |
| `scripts/calibrate_title_match.py` | `akashic fulltext calibrate --crossref <目錄>`（**不再連網**：Crossref 記錄讀本機目錄，缺的 DOI 列出來由 skill 取回） |
| `scripts/crossref_match.py` | `akashic crossref-match`（**不再連網**，重播式：缺的請求以 JSON 列出、exit 3，skill 經 safari-browser 取回、存進回應目錄後重跑） |
| `scripts/ndjson-abstracts-to-proposals.py` | `akashic abstracts-to-proposals` |

- 三個 skill 的 `scripts/` 目錄整個移除（沒有 Python、沒有 shell 了）。
- **`akashic fulltext fetch`**：命令列打錯（缺必填旗標、視窗編號不是數字、未知旗標）現在是結束碼 **64** 而不是 1；環境變數
  `FETCH_FULLTEXT_NAP`（舊路徑測試用來把等待歸零）不再存在。鎖分頁的方式**沒有改**（仍是 `--window` 加分頁位置）。
- **`akashic crossref-match`** 的判定與結果檔與舊腳本逐位元相同（30 個種子、1,860 筆作品）；行為差異只有三個保守的收緊：回應裡的 DOI 與請求的不符
  → `reverse.error` 是 `IdentityMismatch`；候選 DOI 缺少或形狀不合格（`#`、`?`、`%`、空白、`..` 路徑段）→ `UnsafeDOI`、不組請求；查詢端點回 404
  或形狀不對 → 以結束碼 1 具名中止。`--delay` 沒有了（節奏是 skill 的事）；`--mailto` 進請求網址的 `mailto` 參數，不再進 User-Agent。
- **`akashic abstracts-to-proposals`**：`--library` 的解析與其他 CLI 命令同一條（含 registry 的 `current`）；舊腳本只有 `--library` → `$AKASHIC_LIBRARY` → `~/.akashic` 三段。
  skip 報告的控制字元逃脫格式從 `\x1b` 變成 `\u{001B}`（repo 全域的 `displaySafe` 格式）。

## #629 — 普查從 skill 目錄裡的 shell 腳本變成 `akashic literal-census`

**使用者可見的改變**（`akashic-promote-literals` skill）：

- Census 步驟的指令從 `bash ${CLAUDE_PLUGIN_ROOT}/skills/akashic-promote-literals/scripts/literal-census.sh`
  變成 `akashic literal-census`（預設用目前的 store；指定 store 用 `--library <路徑>`）。計數與版面逐行相同
  （83 個 fixture 與真實 store 上對照過）。
- **`AKASHIC_BIN` 與 `AKASHIC_REPO` 不再有作用。** 它們只服務舊腳本判斷「你的 binary 支援到第幾版」的三層降級
  （問 binary／讀 checkout 原始碼／未知）。現在普查就是那個 binary，「超過你的 binary 支援上限」是確定的話；
  SKILL.md 那張 venue 輸出表少了「只讀到 source」與「無法判斷」兩列。
- `scripts/` 目錄整個移除（腳本、生成的 `#` grapheme 表、三支守它們的測試）。

**沒變的**：計數仍是對 YAML 原文的結構掃描，不經 loader——讀端拒開的 store（版號太新、marker 壞掉）照樣印出數字並掛全域 ⚠。

## R67m — architecture 席三輪都沒跑完，那四個問題自己量

三輪 ensemble 的 architecture 席**每一輪都 errored**（harness 依 fail-closed 記成 HIGH
「did not complete」）。DA 席指出它本該覆蓋的正是 `oracle-precondition-control.py` 那個
「動態載入 ＋ monkey-patch 一個共用 harness、呼叫三次」的設計。

那四個問題是可量的，所以量了：

| # | 問題 | 實測 |
|---|---|---|
| a | 三次 `_load()` 之間是否真的隔離 | 不同物件；污染其一不外洩到其二 |
| b | monkey-patch 會不會外洩到未預期的路徑 | patch 過的模組不影響後續 `_load()` |
| c | `sys.modules['audit_harness']` 註冊會不會污染其他 import | 另一個 process 載入拿到完整的 43 個 case（不是被清空的 0） |
| d | 出貨檔會不會被寫 | 跑完控制組後 harness 的 `mtime_ns` 未變 |

**四項全過，但這是自審不是獨立審查**——記在這裡是為了讓「architecture 面被看過了」
這句話有依據，而不是讓它看起來像有人獨立看過。三輪都沒跑完這件事本身也記著。

**刻意不做成常設守衛**：(d) 已由 harness 自己的「出貨檔未被開啟以寫入」涵蓋；(a)(b)(c)
是 importlib 的固有性質，不會因為我們的程式碼而回歸。加第七列零實例守衛的成本大於
它擋得住的東西。量測腳本留在 CHANGELOG 這張表裡即可重跑。


## R67l — 第三輪的四條：三條成立、一條今天為假但仍值得修

第三輪跨模型審查（3/5 席）帶回四條，逐條自己重現：

| # | finding | 重現結果 |
|---|---|---|
| ① | `oracle-precondition-control` 挑毒化目標時沒有 `has_swift` 過濾 | **今天為假**——ROBUST 三支守衛沒有任何一支需要 Swift |
| ② | `baseline：{_n} 支皆綠` 沒跟上 R67j | **成立**——訊息說 2 支，實際驗了 10 支 |
| ③ | `crossed` 是不歸零的閂 | **成立**——跨 2 個標題仍說「下一個標題之後」 |
| ④ | `#` 偵測不要求後接空白 | **成立**——行首 `#407 R33 的量測：` 被當成標題 |

**④ 是誤傷不是漏報，所以最該修**：本 repo 的規則檔滿是行首的 `#NNN`，而一張本來就
屬於當前標題的表會因此被判成 `borrowed`。改成 CommonMark 的 ATX 判定（`#{1,6}` 後接
空白或行尾）。

**③ 的尖點不在判定，在訊息**：那句話叫使用者「把宣稱搬到那個標題上」，而實作只有一個
布林、從未記下**是哪個標題**——訊息承諾了一個具體動作，實作拿不出它需要的資訊。改成
記下跨過的標題原文：跨 1 個時說「在「X」之後」，跨 ≥2 個時說「隔了 N 個標題（X … Y）」。

**② 落在一支專門抓「宣稱的數字沒跟上實際狀態」的 harness 自己身上**——R67j 把 baseline
驗證從固定 2 支擴成 `tested` 全部，而訊息沿用舊的 `_n`。

**① 修的不是缺陷，是不一致**：harness 的 `tested` 有 `has_swift` 過濾而目標挑選沒有，
同一個 commit 的兩半各說各話。今天選不到跑不動的守衛，但那個不一致會在**加入第一個
Swift 依賴的 ROBUST case 時**安靜變成缺陷——而唯一實際在跑的 CI 正是無 Swift 的 ubuntu。
順帶讓「過濾後沒有任何可毒化的守衛」出聲而不是靜默通過。

兩個新負控：跨兩個標題要具名兩個（須紅）、行首 `#407` 不得誤判（**須綠**，且已驗非空
——回退 ATX 判定它就紅）。

負控 52/52（43 須紅 ＋ 7 須綠 ＋ 2 後設檢查）；從 pre-push 導出 20 支、失敗 0。


## R67k — 守衛全綠而 pre-push 紅：只有端到端量測看得見的那一格

R67j 之後「20 支導出的守衛全綠」，於是我去補 R67f 留下的 TODO（乾淨環境的端到端
重量）——**而那次 `bash .githooks/pre-push` 回 1**。

紅的是 `PrePushHookTests`：它把**整個 hook 再跑一遍**（驗環境有沒有被污染），而
R67h 新加的 `oracle-precondition-control.py` 會呼叫 harness 的 `main()` 三次，每次
把 42 個 mutation 全部重跑。那支測試因此從數十秒變成 **239 秒**，pre-push 每次多花
約兩分鐘做已經做過的事。

**兩個非顯而易見之處：**

1. **導出的守衛套件測不到它。** 那套跑的是 hook 裡的守衛清單，不含 `swift test`
   ——而紅的正是 `swift test` 裡的一支測試。「20 支全綠」與「pre-push 綠」是兩件事，
   這一輪是它們第一次分岔。R67f 已經記過同型的事（分項相加 ≠ 端到端），這次是它的
   實例。
2. **診斷過程本身犯了同一類錯兩次。** 第一次重現只帶 PATH 與 probe log → rc=0；
   補上毒化的 GIT_\* 變數與 mock 的毒化檢查 → 仍 rc=0。兩次「重現不出來」都不是
   證據不足，是**我重現的不是那個東西**——真正的差別是那支測試會巢狀執行整個 hook。

修法：控制組載入 harness 後把 `CASES` 清空。它驗的是兩個**自檢**路徑（ROBUST oracle
前提、逐守衛 baseline），與那 42 個 mutation 無關；`tested` 是 CASES+ROBUST 的聯集，
清空後仍涵蓋全部 ROBUST 守衛。**150 秒 → 7.2 秒**，`PrePushHookTests` 兩支通過。

清空後**先驗它沒有變空**：回退 R67h 的修正，控制組照樣紅（而且因為 R67j 新增了兩個
ROBUST case，它自動改毒化 `measured-numbers-audit`——3 格、全樹最多，選擇是算出來的
不是寫死的）。

負控 50/50；`PrePushHookTests` 2/2。


## R67j — 兩個控制組「跑過」而什麼都沒測到；還有一個 baseline 從來沒被驗過

第二輪跨模型審查（correctness 席）在 `_rows_after` 上補了兩個 R67i 沒修到的子點，
兩個都自己重現過：

| 子點 | 實測 |
|---|---|
| fence 內的示範表被當成真的表 | 放一張 1 列的示範表在 ``` 裡，真正的 3 列表在後面 → 回報 **1** |
| 緊鄰的第二張表被併入計數 | 2 列的表後面緊接一張表 → 回報 **5** |

修法：掃描時跳過 fence 內容；計數遇到第二張表的分隔線就停（並把它的表頭那列扣回去）。

**接著是這一輪最值得記的部分。** 為這兩個修正寫的兩個 ROBUST（須綠）case，跑起來
都是 ✓——然後**回退修正，它們仍然是 ✓**。它們是空的：注入打在檔案較早的另一張表上，
而受檢的宣稱綁的是後面那張裁決表。**位置錯了，控制組就什麼都沒測到，而它看起來
完全正常。**

改對位置後，回退 fence 修正 → fence 那格紅；回退相鄰表修正 → 相鄰表那格紅。逐一
回退（不是一起退）才知道哪一格對應哪一個修正。

**第三件是自審抓到的**：harness 只對兩支守衛驗 baseline。其餘守衛若在注入**之前**
就已經紅，它們的控制組會平白通過——控制組宣稱「注入造成了紅」，而紅早就在那裡。
實測：先把一個裸數字注進規則檔，**10 個 numbers 控制組全部照樣報 ✓**。

改成逐守衛驗 baseline（跑一次未注入的乾淨 copy），髒的就在跑任何 case 之前攔下並具名。
**成本誠實記下：這支守衛從 16.7 秒變成 42.0 秒**（＋25 秒）。換到的是 42 個控制組
不再可能對著髒 baseline 空轉。

兩個自檢（oracle 前提、逐守衛 baseline）的負控都在 `oracle-precondition-control.py`。

負控 50/50（42 須紅 ＋ 6 須綠 ＋ 2 後設檢查）；從 pre-push 導出 20 支、失敗 0。


## R67i — 手寫的對照表每次都會漏，而漏掉的形式是沉默

跨模型審查（correctness 席）在 R67d 的列數檢查上找到兩條 MEDIUM，兩條都自己重現過：

**① `_CN` 中文數字表不完整。** 實測 `十五`／`二十`／`二十一`／`三十` 全部回 `None`
→ 靜默略過。手寫表的問題不是「這次漏了哪幾個」，是**它每次都會漏，而且漏掉時什麼都
不會發生**。改成位值解析（`十`／`百`，涵蓋 1–999），實測 `一百零五` → 105。

**② `_rows_after` 會跨過標題借用下一節的表。** 實測：一個宣稱了「現有 3 列」卻自己
沒有表的標題，會抓到下一節那張 2 列的表來比對——兩個不相干的數字被湊成一對，而結果
看起來完全正常。

修完後又多做兩件，都是被守衛自己逼出來的：

**③「解析不出要報，不得略過」原本是死碼。** 加了那條分支之後才發現：`_COUNT` 的字元類
只收 `_num` 認得的字，所以「匹配得到卻解析不出」**永遠不可達**——一段沒有輸入到得了的
程式碼，讀起來卻像一道防線。把字元類擴到 `廿`／`卅`／`萬`（真實會出現、`_num` 不處理），
那條路徑才有東西走得到，負控也才寫得出來。

**④ R67c 的重複掃描第一次遇到真的重複就抓到了。** 新的「不得借用」與舊的「完全沒有表」
輸出逐字相同。解法不是把它們列為刻意的一對，而是**讓守衛真的區分這兩件事**——它們的
診斷不同：前者要把宣稱搬到對的標題上，後者要補回本節的表。守衛能說出差別之後，兩個
case 自然可區分。

負控 48/48（42 須紅 ＋ 4 須綠 ＋ 2 後設檢查）；從 pre-push 導出 20 支、失敗 0。


## R67h — 我的負控挑了唯一測不到那條路徑的守衛（跨模型審查指名）

R67e 的 oracle 前提檢查有一條 `if guard not in pristine: continue`，而它**寫在
`drift = out != pristine[guard]` 之後**。前提不成立時，同一支守衛的**第二個** ROBUST
case 會跳過前面的計算、直接走到 `pristine[guard]` → `KeyError` → 整支 harness crash，
而不是乾淨地少幾格。

**R67e 當時的反向證實跑過，而且結構上永遠測不到它**：它毒化的守衛只有 1 個 ROBUST
case，第一輪就在上面 `continue` 了。全樹唯一有 2 格的是 `parity-table-drift.py`——
挑另一支等於挑了唯一不會暴露這條路徑的那支。改毒化 parity 後立刻重現 `KeyError`。

這是本 issue 的核心命題在自己身上又應驗一次：**一個跑過的控制組不等於一個能失敗的
控制組**。R67 剛剛才在「斷言不可區分」上說過同一句話。

修法兩部分：

1. `continue` 搬到計算 drift 之前。
2. **把那支 scratch probe 做成出貨的守衛**（`plugin/tests/oracle-precondition-control.py`）
   ——因為問題不在那次 probe 寫錯，在於**控制組的選擇是隨手的**。新守衛自己去算
   「哪一支守衛的 ROBUST case 最多」並毒化它，而且在全樹沒有任何守衛有 2 格以上時
   **明說自己退化了**，不是靜默通過。它檢查兩件事：前提不成立時具名報出是哪一支、
   以及那一支的 ROBUST case 全部不計入（實測 45 → 43，不是只少一格）。

掛上 pre-push（20 支）與 `plugin-guards.yml`。通過數是現算的，所以無 Swift 的 runner
上同樣成立。

負控 45/45；`oracle-precondition-control` 綠；從 pre-push 導出 20 支、失敗 0。


## R67f／R67g — 量測條件也是量測的一部分；然後把守衛擴到最常被讀的那個檔

**R67f（耗時表重量）**：`CLAUDE.md` 的耗時表最後一欄標「現行」而寫「15 支 77.1 秒」——
實際已是 19 支。重量：**19 支 99.6 秒**，最大一支 `marker-parity-mutations.py` 69.4 秒
（70%）。

端到端 pre-push 量到 **778 秒**（rc=0），但那次有一個 21-agent 的審查 workflow 在同一台
機器上跑。**所以寫進表裡的不是 778，是「778（見下方條件）」＋一段說明**：支數 15→19 只
多了 22.5 秒的守衛時間，其餘要歸給 CPU 競爭與 `swift test`；一個沒有條件的 778 會被下一個
讀者拿去跟 337 相減，得出一個沒有人量過的結論。乾淨環境的重量待補。

**R67g（掃描範圍）**：`measured-numbers-audit.py` 只掃兩個 rules 目錄，而 `CLAUDE.md`
**是每個 session 都被自動注入的檔案**——過期數字在那裡的影響面比任何規則檔都大，它會
出現在往後每一輪的 context 裡而讀者沒有理由懷疑它。實測缺口 2 處、1 處裸（正是 R67f
剛加的那一列），小到補起來幾乎免費。

擴範圍時**引入了一個真的回歸，並被既有負控當場抓到**：原本「一個檔都沒找到就報錯」的
檢查看的是**聯集**，加入 CLAUDE.md 之後，兩個 rules 目錄整個消失時聯集仍非空 → 路徑
打錯或規則被搬走不再有任何跡象。改成**逐來源**檢查，並具名是哪一個歸零。

> 這與 `trigger-coverage` 當初從「聯集」改成「逐對」是同一個修正。**同一個錯誤形狀在
> 這個 repo 出現第三次**（第一次是 census-parity 的檔案集合聯集、第二次是 trigger
> 覆蓋的聯集），所以它不是個案：只要一個檢查的輸入來自多個來源，「有沒有東西」就必須
> 逐來源問，問聯集永遠會在其中一個歸零時說謊。

負控 45/45（39 須紅 ＋ 4 須綠 ＋ 2 後設檢查）；從 pre-push 導出 19 支、失敗 0。


## R67e — oracle 自己的前提要被檢查（因為它的失敗會外溢）

R67 讓 ROBUST 負控拿「守衛在未注入 copy 上的輸出」當 oracle、要求逐字相同。那個機制
有一個沒寫下來的前提：**守衛輸出是決定性的**。若哪天某支開始印時間、耗時、temp 路徑
或走訪順序，逐字比對就會偶發變紅。

**偶發的紅比漏報更貴**，而這是本輪裁決的全部理由：漏報只是少抓一件事；假紅會讓維護者
學會「這支有時候會紅，重跑就好」——而那個習慣不會停在這一格，它會套用到**所有**守衛
身上。這是本 harness 唯一一個「失敗會傷到其他守衛」的機制，所以它自己要被檢查。

實作是每支 ROBUST 守衛多跑一次未注入、比對兩次（實測 2 支、約 2 秒）。前提不成立時
**不假裝那一格通過**：計數會從 43 掉到 42，而不是靜默略過。反向證實跑過（讓一支印
`os.getpid()`，各 `with_copy` 是獨立 subprocess 所以必不同）：報前提不成立、那格不計入、
`rc=1`。

依 `zero-instance-guards.md` 加第 6 列（private repo，外部讀者取不到）——前五列的失敗
都關在自己那一格裡，這一列會外溢，理由與它們都不同。

**而加完那一列，R67d 的守衛在下一個變更就抓到了它要防的東西**：標題仍寫「現有 5 列」
而表已有 6 列。這一格是刻意留著沒改、跑一次守衛看它報，然後才修——一個守衛在它落地
的隔一個 commit 就派上用場，值得記下來。

負控 43/43（37 須紅 ＋ 4 須綠 ＋ 2 後設檢查）；從 pre-push 導出 19 支、失敗 0。


## R67c／R67d — 把 R67b 的形狀一般化，然後它在別的檔案上抓到一個真實例

**R67c（免費的一般化）**：R67b 那對 case 之所以不可區分，機械徵候是「輸出逐字相同」。
既有迴圈本來就跑完全部 35 個 case，所以分組只是多一個 dict——把它常設化，未具名的
重複即報。實測 0 組。

這是零實例守衛，依 `zero-instance-guards.md` 加了第 5 列，理由與前四列都不同：
前四列的代價都落在**被守衛的東西**上，這一列落在**守衛自己身上**——一個重複的 case
會讓計數 35 → 36、多印一個 `✓`，讀成「又多檢查了一件事」。反向證實時看得很清楚：
複製品自己印 `✓ 具名`，靠掃描才抓到。

**R67d（同一個形狀，但有實例）**：加完那一列，`zero-instance-guards.md` 的標題仍寫著
「封閉列舉——**現有 3 列**」——而表當時已有 4 列。它在表長到第 4 列時就過期了，
沒有任何跡象。所以這不是零實例，是**當場抓到的實例**，不必進裁決表。

守衛併進 `measured-numbers-audit.py`（同一個主題：散文裡的數字 vs 現實），**前件是量
出來的**（該規則第 2 列的教訓）：

| 前件 | 受檢 | 不符 | 誤傷 |
|---|---|---|---|
| 寬版（任何行的「只有 N 條」） | 9 | 2 | **1**（散文的「只有一條」被 10 行外的表誤配） |
| 收窄成**只認標題行** | 3 | 1 | 0 |

標題是宣告表的邊界的地方，散文不是。三個負控：計數漂移、錨不存在（標題宣稱了列數
卻找不到表——刻意與「表有 0 列」分開，不折成同一個值）、以及**須綠**的那個：散文裡
的「只有 2 條」不得被誤判。

**順帶的自證，發生了兩次**：R67c 的新註解提到 `.claude/rules/...`（private repo，
外部讀者取不到）而沒在同一行揭露取用限制，被 `rule-prose-guards.py` 的第 2 項當場
擋下。**然後這一段——記述那次違規的這段本文——又犯了同一條**，因為它引用了那個路徑
而同樣沒揭露。兩次都是在寫「守衛要能抓到自己人」的同一輪裡被自己的守衛抓到。

負控 43/43（37 須紅 ＋ 4 須綠 ＋ 2 後設檢查）；從 pre-push 導出 19 支、失敗 0。


## R67b — R67 自己沒修乾淨：兩個 parity case 是同一個測試做了兩次

R67 給三個 parity case 各自補上命令名，宣稱它們因此可區分。**送審前自己量了一次，
發現其中兩個都針對 `fmt`**——加同一個 `` `fmt` `` 對它們毫無區分力。更進一步比對，
它們的輸出**逐字相同**。

讀原始碼才看懂為什麼：其中一個的注入是另一個的注入**再加**「把 `fmt` 種進理由欄」，
而 R60 的主張正是**那個加法不得改變任何事**。所以輸出相同不是缺陷，是它要證明的
結論——而任何字串斷言都分不開它們，因為沒有字串可分。

可區分的斷言是不變式：`out(理由欄版) == out(純散文版)`。守衛若退化成認整列
（理由欄也算），理由欄那個 case 會少掉「完全沒提到」而純散文的保留 → 兩者分岔 →
不變式紅。這個反向證實實地跑過（把守衛的 `split('|')[:2]` 放寬成整列）。

**這一格的教訓與 R67 主文同型、方向相反**：R67 說「通用斷言測不出哪個注入」，
R67b 說「有些 case 的可區分性根本不在輸出裡」——它在**輸入之間的關係**上。逐 case
補字串是對的一半；另一半要問「這兩個 case 的差別會表現在哪裡」，而答案可能是
「哪裡都不表現，那正是它要證明的」。

發現方式值得記：不是審查抓到的，是**我自己在送審前跑了一支交叉檢查**（每個新斷言
是否只在自己的注入下出現）。那支檢查花不到一分鐘，而它抓到的是我上一輪剛寫的東西。

負控 39/39（35 須紅 ＋ 3 須綠 ＋ 1 不變式）；從 pre-push 導出 19 支、失敗 0。


## R67 — 負控的斷言要能區分「哪個注入」與「通過得對不對」

跨模型審查指名兩個 `multi` 負控**斷言完全相同**（都只有裸的 `★`）。`★` 是任何一列
不符都會印的通用標記，所以：把兩個 case 對調不會被發現，而一個與注入無關的破壞
（改某列的 expected、`RANGES` 差一格）同樣會印 `★` 而被記成「抓到了」。

順著掃了整份 harness，另有 **六組斷言被 2–3 個 case 共用**。它們不像 `★` 那麼糟
（訊息是具體的），但共用同樣讓「哪個注入配哪個 case」測不出來。守衛的訊息本來就
帶著具體項目名，所以修法只是把它加進斷言：

| 斷言 | 改成 |
|---|---|
| `★` ×2（multi） | `分歧數：11`／`分歧數：4`（實測 inTable 反轉 11 列、改看最後一個 scalar 4 列） |
| `規則檔裡完全沒提到` ×3（parity） | 各自加 `` `fmt` ``／`` `fmt` ``／`` `doctor` `` |
| `新欄位未經裁決` ×3（ratchet） | 各自加 `ghostEdge`／`seeAlso`／`brandNewEdge` |

**剩下那一組是對的，但它的斷言本來就測不到自己要測的東西**：兩個 ROBUST（須綠）
case 都斷言守衛的通過訊息 `三面皆同步`——而通過訊息對所有 ROBUST case 都一樣。更糟
的是它**證明不了「通過得對」**：切片若靜默截斷而剛好沒少掉命令名，守衛照樣印通過。

改成拿**同一支守衛在未注入 copy 上的輸出**當 oracle：純重排不得改變任何一個字，
含 `MCP 30｜CLI 43｜橫切 2` 這行計數。**現算而非寫死**——把 43 寫進 harness 會製造
第二份會與 `CLI.swift` 分岔的規格，正是本 issue 在修的形狀。

新機制自己有反向證實：注入一個「不改結論、只多印一行」的編輯，`rc` 維持 0（舊斷言
會放行）而 drift 被抓到。

從 pre-push 導出 19 支、失敗 0；audit 負控 38/38（35 須紅 ＋ 3 須綠）。


## R66 — 跳脫表補齊（`\\_`／`\\N`／`\\L`／`\\P`／`\\a`／`\\v`／`\\e`）

R63 建 `_ESC` 時只放了常見的幾個，漏掉的會落到 fallback `_ESC.get(e, e)`——**輸出字面
的那個字母**。YAML 雙引號純量的完整表還有 NBSP（`\\_`）、NEL（`\\N`）、行／段分隔
（`\\L`／`\\P`）、bell／vtab／esc。

補齊後 parity case 12 → **16**，全部一致。真實 store 的數字不變。

**這是第四輪修同一個函式**（R62 建、R63 跳脫語義、R64 `\\U`、R66 補表），每一輪都是
跨模型審查指名。共同形狀：**我每次只補了「我想得到的那幾個」**，而 YAML 的跳脫是一張
有明確定義的封閉表——查表比想像可靠。

從 pre-push 導出 **19 支、失敗 0**；audit 負控 38/38。

## R65 — 把 R64 記為「沒有被反向證實」的那件證實掉，並常設化

R64 誠實記了一格：結構完整檢查**只證實了它不誤殺**，沒證實它會紅——當時的診斷腳本
自己壞了。改用**檔案式腳本**（不用巢狀 shell 引號，那個形狀已經咬過幾次）重跑：

```
未注入                          rc=0  全部一致
插一行縮排不足的註解            rc=0  全部一致        ← 不誤殺
砍掉 `_scalar` 的最後一個分支    rc=1  「本體最後一行不是 `return`」  ← 會紅且具名
```

**先前的失敗純粹是診斷腳本的引號問題，不是守衛。** 這與 R58 的教訓同型：注入打錯
地方 ≠ 守衛有洞。

照 R56 的教訓**常設化**（一次性驗證會隨時間變成傳說）：兩個 case 進 harness，
一紅一綠——`negative control 38/38（35 須紅 ＋ 3 須綠）`。

從 pre-push 導出 **19 支、失敗 0**。

## R64 — `\\U`（8 位非 BMP）；以及抽取器剩下的靜默截斷路徑

### ① `\\U` 只認小寫 `u` 會漏掉非 BMP

| YAML | 正確 | R63 得到 |
|---|---|---|
| `"\\U00020000"` | `𠀀`（一個字元） | **`U00020000`（9 個字元）** |

審查指出這對本 store 不是杜撰的：台灣戶政資料含 BMP 以外的罕用姓氏字，而同一個
ASCII-safe emitter 對 U+FFFF 以上就會寫成 `\\UXXXXXXXX`。parity case 11 → **12**。

### ② 抽取器：一行**縮排不足的註解**仍會靜默截斷

R63 從「空行界定」改成「縮排界定」，但**沒處理註解**。維護者加一句範圍說明時很自然
會左對齊——切片就在那裡停，而截斷後的本體**仍語法有效**（每個分支自帶 `return`），
`exec` 不拋、兩道既有檢查都不紅。

兩層修法：**註解行不終止切片**，且**切出的本體最後一個非註解行必須是 `return`**
（只驗「`exec` 沒拋」擋不住截斷——那正是上一版的漏洞）。中途踩到一次：把縮排不足的
註解原樣納入切片會讓 `textwrap.dedent` 的共同前綴塌成空字串、`exec` 反而炸掉，
所以那些行要**跳過而非納入**。

**誠實記錄一個沒驗成的東西**：我用 temp copy 做的反向驗證（插註解須綠／刪分支須紅）
兩次都回同一個與注入無關的訊息，**診斷腳本自己有問題**，不是守衛——未注入的 copy
實測 rc=0、真樹 12/12 全綠。**所以「結構完整檢查會紅」這件事本輪沒有被反向證實**，
只證實了它不誤殺。下一輪要補。

從 pre-push 導出 **19 支、失敗 0**。

## R63 — 跳脫「照抄下一個字元」把 `André` 解成 `Andru00e9`；抽取器靠空行界定

### ① 跳脫還原不是「照抄下一個字元」

R62 的 `_scalar` 對 `\\"` 與 `\\\\` 碰巧對，因為那兩個的意思**就是它自己**。對
`\\uXXXX` 就錯了：

| YAML | 正確 | R62 得到 |
|---|---|---|
| `"Andr\\u00e9 Weil"` | `André Weil` | **`Andru00e9 Weil`** |

**帶變音符的人名在這個 store 很常見**，而 ASCII-safe 的 YAML emitter 正是寫成 `\\uXXXX`。
改成按語義還原（`\\uXXXX`／`\\xXX`／`\\n`／`\\t`…），parity case 8 → **11**。

修的過程自己又錯一次：`_ESC` 的值在多層轉義裡被寫成**字面** `\\n` 而非換行字元——
守衛當場抓到（`a\\tb` 那一格紅），改用 `chr()` 後 11/11。

### ② 抽取器靠**空行**界定函式本體

上一版的非貪婪樣式在第一個空行就停。在 `_scalar` 裡插一行**純排版的空行**，切出來的
仍是**語法有效**的片段——`exec` 不拋、兩道既有檢查都不紅——而那個被截斷的 `_scalar`
對單引號／未加引號的值一律回 `None`。**靜默切錯比切不到危險。**

改用**縮排**界定（本體 ＝ 縮排 ≥ 8 或空白的連續行）。反向驗過：插一行空行後仍 11/11。

從 pre-push 導出 **19 支、失敗 0**。

## R62 — 第 19 支：`literal:` 純量解碼 parity（**8 種寫法 7 種分岔，是現行缺陷**）

R61 只記錄了分岔、沒實作守衛（並明寫「那是下一輪的第一件事」）。做掉。

### oracle 那一側：四條路都不通，所以改用**較弱但誠實**的參考解碼

| 嘗試 | 結果 |
|---|---|
| `get-entry --library <路徑>` | `--library` 是 membership 篩選 |
| `AKASHIC_HOME` ／ `AKASHIC_STORE` ／ `AKASHIC_ROOT` | 三個都不吃 |
| 覆寫 `HOME` 指到 fixture store | 仍讀不到——CLI 要 registry key 才有 index（index 住 store 之外）|

所以 oracle 是守衛檔內的**參考解碼**，涵蓋 8 種單行純量寫法。**這比它的兩個姊妹弱**
（`store-marker-parity.sh` 拿真 `akashic` 當 oracle），檔頭三條邊界寫清楚。

### 而它一上線就是紅的——**7/8 分岔**

引號沒剝、尾隨註解吃進捕獲組、跳脫沒還原。所以守衛不能只是加上，**census 本身要修**：
加 `_scalar()` 走 YAML 純量語義，四個抽取點全部改走它。

第一版 `_scalar` 用 `endswith('"')` 判雙引號——**帶尾註時判不到**，落進未加引號分支。
改成掃描式（找收尾引號、跳過 `\\"`），8/8 一致。

**真實 store 的數字不變（distinct literal 1446）**——今天沒有引號／註解形式的 literal，
所以這是**潛在**正確性修正。但 `distinct literal` 是整個 campaign 的分母，而它先前
對 7 種寫法會給錯答案。

守衛把 census 的 `_scalar` **抽出來執行**（不重打一份；抽不到或抽到多份都紅）。

從 pre-push 導出 **19 支、失敗 0**；trigger 逐對零缺口。

## R61 — `literal:` 值抽取的分岔**已量到**；oracle 這一側卡在 store 註冊（未完成）

c50 的第三條 HIGH：`literal-census.sh` 抽 `literal:` 值用的是裸 regex，而同一支腳本裡
兩個**更窄**的文字解析風險（`#` 註解判定、`format:` 標記）都已有完整 oracle ＋ mutation。

### 分岔是真的——單靠 census 一側就量得出來

從真實 entity 複製兩筆、只改 `literal` 的**寫法**（值不變）：

```
fixtureA:  - literal: "Jacob Cohen"  # 尾註
fixtureB:  - literal: Jacob Cohen
```

真正的解碼器對兩者都得到 `Jacob Cohen`（1 個 distinct）。census 報 **`distinct literal 2`**
——它把引號與尾隨註解一起吃進捕獲組。

**這不是假設，是跑出來的。** 而 `distinct literal` 正是整個 campaign 的分母。

### 沒完成的那一半：oracle 指不到 fixture store

`store-marker-parity.sh` 的作法是拿真 `akashic` 當 oracle。這裡卡住：

| 嘗試 | 結果 |
|---|---|
| `akashic get-entry --library <路徑>` | `--library` 是 **membership 篩選**，不是 store 根 |
| `AKASHIC_HOME` ／ `AKASHIC_STORE` ／ `AKASHIC_ROOT` | 三個都不吃 |

要讓 CLI 讀 fixture store，得先把它註冊進 registry（`akashic file`／`library` 那一族）。
**那是下一輪的第一件事**，起點很精確：fixture 造法已驗（複製真 entity ＋ 改寫 literal
形式，schema 保證有效）、分岔已量、只差把 oracle 那一側接上。

守衛十八支全綠、audit 負控 36/36。

## R60 — 兩個我**剛做的**收緊各有一條可繞過的路（跨模型審查各列 HIGH）

### ① `EDGE_TYPES` 用裸欄位名當鍵 → 同名誘餌可以遮住真正的型別變更

`types.setdefault(欄位名, 型別)` 依 `FILES` 的固定順序掃描。攻擊：在**較早掃到**的
`Models.swift` 裡塞一個同名、型別＝舊值的欄位，`setdefault` 就把舊型別鎖住；接著把
真正的 `Temporal.affiliations` 改成 `[String]`——**型別檢查不會紅**，而 R59 加這道
檢查要防的正是這件事。

改用**限定名**（`Temporal.affiliations`）當鍵：誘餌成為**不同的鍵**，它自己會以
「新欄位未經裁決」被抓到。釘住的邊欄位 13 → **15**（`references` 合法地對三個檔）。
新增負控：誘餌 ＋ 真欄位改型別 → 紅。

### ② 「必須在表列裡」仍然是**任何一格**

R59 從「檔案任何處」收緊成「表列裡」，但一列有三格以上。攻擊：把新命令的名字塞進某個
**既有列的理由欄**（第 3 格），check ② 就綠了——而 ②b 只抓每列的**第一個** token，
所以也看不到。那個命令從來沒有被裁決過。

收緊成**只認每列的前兩格**（「命令／對應」欄；第 3 格起是理由）。實測：限前 2 格時
43 個命令**全部命中、零誤傷**；限前 1 格會漏 27 個（多數命令寫在 MCP 表的「CLI 對應」
欄）。新增負控：命令名只出現在理由欄 → 紅。

**兩條的形狀相同**：我收緊了「在哪裡找」，卻沒收緊「找到就算數」。第一條是鍵的粒度，
第二條是欄的範圍——都是**把一個較粗的容器當成較細的斷言**。

從 pre-push 導出 **18 支、失敗 0**；audit 負控 **36/36（34 須紅 ＋ 2 須綠）**。

## R59 — 兩條被我歸類為「已揭露邊界」的 HIGH，其實各有一個我沒想到的中間解

c49 的兩條 HIGH 我先前以「這是有記錄的裁決」帶過。重看時發現**兩條都不是二選一**：

### ① CLI 面「只驗被提到」→ 收緊成「必須在表列裡」

先前的兩個選項是「檔案任何處提到就算」與「驗它落在哪一張表」，後者我判定比它要防的
漂移更脆弱。**中間解是「必須出現在某一行 `|` 開頭的表列裡」**——不假設欄位形狀，卻
排除「只在某段散文被順口提到」。實測 **43 個命令全部已在表列中，收緊零誤傷**。
新增負控：把某列的 `fmt` 改名 → 紅。

### ② 「名字不變而語意改變，所有棘輪都看不到」→ 把**宣告型別**也釘住

審查舉的例子是 `Person.profile.affiliations` 從 `TimelineOf<OrgRef>` 退化成 `[String]`
——欄位名沒動，該規則記載的邊語意已經不成立，而所有守衛都綠。

從那張表的 14 列抽出葉欄位，逐一到 Swift 取**宣告時的型別**（14/14 抽得到，去重後
13 個），釘進 `EDGE_TYPES`。型別變了就紅。新增負控：把 `affiliations` 改成 `[String]`
→ 紅。

**這不是把邊界推翻，是發現邊界畫錯了地方。** 我把「不驗語意」與「不驗任何比名字更多
的東西」當成同一件事——而型別是**可機械比對**的語意，兩者之間本來就有東西。

從 pre-push 導出 **18 支、失敗 0**；audit 負控 **34/34（32 須紅 ＋ 2 須綠）**。

## R58 — 大括號配對被字串字面騙到：區段 **90,902 字元**（該檔只有 15,061）

R55 的大括號配對在 docstring 裡寫了「失敗方向是區段過長」——**那句話當時已經是現行
事實，不是預測**。跨模型審查找到來源：`CreateEntryCommand.swift` 裡有
`split(separator: "{")`、`if ch == "{"`、`if ch == "}"` 這些**字串字面**，以及一行
註解裡的 `hasPrefix("{")`——都被當成結構括號。

實測 `CreateEntryCmd` 的區段長 **90,902** 字元，而該檔全長 **15,061**——**衝出檔案外
六倍**。今天沒害到結果，只因為 `commandName` 在第 24 行、`re.search` 先命中。

加最小掃描器（跳過一般字串、多行字串、`//`、`/* */`）後：區段 **14,415**、解析仍 43/43。

### 而把「零實例」寫進 docstring 時，量測**當場否證了它**

我寫「多行字串與原始字串六個命令檔目前都沒有——這是量過的零實例」，然後把它做成斷言
——**實測多行字串 4 處**。所以掃描器改成**處理**多行字串；只有原始字串（實測 0 處）
留給 `_no_exotic_strings` 守。

**「量過的」這三個字，在我寫下它的那一刻是假的。** 而它假不了多久——因為我在同一輪
把它做成了斷言。這是本 issue 的命題最短的一次演示。

### 負控的極性也選錯一次

「注入不平衡的大括號字串字面」寫成須紅——修好之後守衛**本來就該保持綠**。移到須綠組：
**32/32（30 須紅 ＋ 2 須綠）**。

從 pre-push 導出 **18 支、失敗 0**。

## R57 — 「棘輪比對的是它自己的字面，不是那張表」（HIGH）——綁回去

c49 的四條 finding 裡，**三條是我自己在 docstring 揭露過的邊界**被引回來（CLI 面只驗
「被提到」、編號可能因別的理由在場、ratchet 只對名字反應不對語意）。那些是**有記錄的
裁決**，理由寫在各自檔頭，本輪不改。

**第二條不是**：棘輪**完全不打開**那份規則，只比自己的 `ADJUDICATED` 字面——於是同一個
commit 裡加一個欄位、再把它追加進 `ADJUDICATED`，棘輪就綠了而**表一列都沒動**。
**守衛可以被編輯它自己的 fixture 來消音。**

加第二道：表裡 14 列的 `Type.field` 路徑，其**葉欄位**必須真的存在於六個型別檔。
實測 14 列全部抽得出路徑、葉欄位全部對得上。新增第 31 個 negative control
（把 `Entry.venues` 改成 `Entry.venuez` 而 Swift 不動 → 紅）。

**誠實邊界**：只比葉名，不驗它掛在哪個型別上——巢狀路徑（`akashic.relations.cites`）的
中間段不在那六個檔的頂層宣告裡，逐段驗證需要型別解析。

從 pre-push 導出 **18 支、失敗 0**；audit 負控 **31/31（30 須紅 ＋ 1 須綠）**、
trigger 逐對零缺口。

## R56 — 把 R55 記為「本輪未做」的那件做掉：一次性驗證 → 常設負控

R55 用兩版對照的 fixture 驗過大括號配對（搬移巢狀型別後：R54b 回 `None`、R55 回
`create-entry`），但**沒有把它常設化**，並在 CHANGELOG 明寫「這是一次性驗證，不是常設
負控——需要在 harness 裡加『須綠』那一組，本輪未做」。本輪做掉。

`audit-guards-mutations.py` 加 `ROBUST` 組（**須綠**）：把 `CreateEntryCmd` 裡巢狀的
`EntryDraft` 搬到 `configuration` **之前**——一次**純重排**，Swift 語意不變——守衛必須
**維持綠**並印「三面皆同步」。

計數改成分開報：**30/30（29 須紅 ＋ 1 須綠）**。

**判別力已在 R55 直接驗過**：同一個重排下 R54b 的邊界回 `None` → 守衛會印 `<未解析>`
→ 這個須綠案例就會紅。本輪不重跑那個對照（它不依賴任何會漂移的東西）。

從 pre-push 導出 18 支、失敗 0。

## R55 — 第 18 支（裁決表的編號棘輪）＋ 抽取邊界改用大括號配對

### ① `zero-instance-guards.md` 的裁決表沒有任何東西在守（完整性批判第三次指名）

與 `mcp-cli-parity`（R50 已守）和 `entity-backlink-completeness`（R51 已守）**同形**。
表裡每一列都引一個 issue 編號，而裁決 ✅「寫」的列，那個編號必須出現在 `Sources/` 底下
——也就是那個守衛真的被實作了。實測四列的編號（#253／#254／#326／#367）全部在場。

`zero-instance-rows-audit.py` ＋ 2 個 negative control（新增一列裁決「寫」而編號不存在／
某一列完全不引編號）。**誠實邊界三條**寫在檔頭：只驗編號在場、不驗守衛做的事對不對；
編號可能因別的理由出現；裁決不是 ✅ 的列不要求編號在場。

補負控時踩到一次：表的欄位分隔是「空白 ＋ 管線 ＋ 空白」，我的注入少一個空白就與 row
regex 不合、**靜默不生效**。

### ② 抽取邊界仍不是 scope-aware（跨模型審查找到現行實例）

R54 把 `commandName` 抽取從 DOTALL 改成「到下一個 `struct ` 宣告為止」。**仍然不對**：
實測 `CreateEntryCmd` 的區段終止在它**自己巢狀的** `struct EntryDraft`。今天無害
（`commandName` 在巢狀型別之前），但把巢狀型別上移就會抽不到。

改用**大括號配對**（從 `T` 的 `{` 數到它的 `}`）。**兩版對照的 fixture 驗過**：把
`EntryDraft` 搬到 `configuration` 之前——

```
R54b（到下一個 struct 為止） → None（抽不到，訊息會去怪稽核程序自己）
R55 （大括號配對）           → create-entry
```

現行 43 個型別解析數不變（43/43）。**這是一次性驗證，不是常設負控**——把它做成
standing control 需要在 harness 裡加「須綠」那一組，本輪未做。

從 pre-push 導出 **18 支、失敗 0**；audit 負控 29/29、trigger 32/32。

## R54 — 兩條前瞻性 finding：一條修掉、一條**裁決接受**

c47 第二席回來時**確認了我的自量**（16 個被檢查的 token 全是真命令、零誤判），並補了
兩條**還沒發生**的。

### ① `commandName` 抽取會跨過 struct 邊界（修掉）

`struct T\s*:.*?commandName:` ＋ DOTALL：若 `T` 的本體裡沒有 `commandName:`（例如寫在
extension 裡），非貪婪的 `.*?` 會**走過 `T` 的定義**、綁到檔案裡**下一個** struct 的
`commandName`——`live` 被靜默貼錯標籤，而且沒有任何症狀。

改成先切出「從 `struct T` 到下一個 `struct ` 宣告之前」的區段再找。**新舊兩版對現行
43 個型別逐一比對：解析數 43/43 相同、無一不同**——修的是潛在路徑，不是現行行為。

### ② `view`（list／show）那一列的誤擋風險（**裁決：接受**）

若有人把那一列拆成 `list`／`show` 兩列——一次**純編輯**的精確化，`CLI.swift` 完全沒動
——②b 會把兩者都當成「退場了卻沒劃掉」而報紅。

**接受**，理由是失敗方向：**可見且可逆的誤擋**（改動當下就紅、訊息具名、改回或調整表
即可）。收窄成「只看某一張表的某一欄」會比它要防的漂移更脆弱——與本檔第二條邊界同一個
理由，也與規則檔自己記過的不對稱一致（誤擋可見可逆，漏報安靜）。裁決寫進守衛檔頭。

從 pre-push 導出 **17 支、失敗 0**；audit 負控 27/27。

## R53 — 棘輪只抓 `public var`，而第 13 條邊的解析形式是 `public let`

跨模型審查指名：`ProvenanceReference.VerdictPairingValue` 的 `holderKind`／`holder`
（第 13 條邊「verdict value 指向 work／person／organization by key」的**解析後**形式）
宣告成 `public let`，而棘輪的 regex 只認 `var`——**一條真的 entity 指標整個在棘輪之外**。

改抓 `public (?:var|let)`，釘住的欄位從 **105 → 108**。新增第 27 個 negative control。

### 同輪自查：放寬後的 token 掃描**零誤判**

c47 的第二席未回，它的問題（49 個 token 裡有哪些被誤當成 CLI 命令）我自己量：扣掉
`akashic_*`（① 管）與 `-` 開頭（③ 管）之後，**實際被當成命令檢查的是 16 個，全部是真的
CLI 命令**；唯一劃掉的 `migrate-work-types` 正確地不在 `CLI.swift`。放寬沒有引入誤判。

從 pre-push 導出 **17 支、失敗 0**；audit 負控 27/27。

## R52 — 兩個新守衛的謂詞都比它們要管的東西窄（跨模型審查同輪指名）

### ① 棘輪的候選偵測會漏掉 `[String]` 型別的 key 陣列

上一版用「型別不是純量」當候選（42 個）。而 `public var seeAlso: [String]` 這種
**直接掛在頂層型別上的 key 陣列**會被判成純量而漏掉——`cites`／`related` 之所以被涵蓋，
只是因為它們包在 `relations: Relations` 這個非純量結構裡，**是包裝結構進了清單，不是
那兩個欄位**。

**謂詞比它要管的東西窄，所以整個拿掉**：改為釘住**全部** `public var`（**105 個**），
那本來就是規則第 ③ 步的字面要求（「逐欄位問」）。順帶修掉逐行 regex 看不到**跨行宣告**
的問題（先摺平空白再抓）。

### ② `②b` 的 token 樣式在空白處斷掉

`[a-z][a-z0-9-]*` 配上 `^` ＋ MULTILINE ＝ 每行只試一次，於是
`| `export-tables --view`（#274） |` 這一列**兩個失敗分支都看不到**（審查實測 `[]`）；
橫切選項表的 `--library`／`--config`／`--yes` 同理。改成抓整段反引號內容再取第一個詞，
並排除 `akashic_*`（由 ① 管）與 `-` 開頭（由 ③ 管）。第一欄 token 從 **9 → 49**。

### ③ 而補那個 case 時我把注入打在散文上

`export-tables --view` 的**首次出現在第 44 行的散文裡**，不是 CLI-only 表那一列——
不帶行首管線的 `.replace(…, 1)` 打到散文，守衛保持綠是**正確的**，而我一度以為那是守衛
的洞。改成帶 `| ` 前綴的精準注入才紅。**注入打錯地方 ≠ 守衛有洞**，這是本 session 第二次
在同一件事上停下來確認。

從 pre-push 導出 **17 支、失敗 0**；audit 負控 26/26、prose 14/14、trigger 逐對零缺口。

## R51 — 第 16 支（表→命令的反向）＋ 第 17 支（14 條邊的欄位棘輪）

### ① `parity-table-drift.py` 比它機械化的那段程序弱（跨模型審查指名）

規則在 CLI-only 表下方寫了**第三個方向：表 → 命令**，並附觸發實例（#325 刪掉
`migrate-work-types` 時把那一列**劃掉標退場**而非刪除）。我只實作了正向，於是一個
**退場了卻沒劃掉**的孤兒列完全無聲。補上雙向：

| 情形 | 判定 |
|---|---|
| 表列了某命令而它已不在 `CLI.swift`、且**沒劃掉** | ✗ 孤兒列 |
| 表把某命令**劃掉標退場**，而它**仍註冊著** | ✗ 標錯 |

當下：9 個第一欄命令 token、零孤兒、零標錯。兩個方向各一個 negative control。

### ② `entity-backlink-completeness.md` 的 14 條邊——完整性批判獨立指出的下一格

那張表**錯過三次**（該檔自記），並附了三步稽核程序，而**第 ③ 步是人的判斷**
（「它會被序列化嗎？值指涉另一個實體嗎？」）。所以本輪**不代做裁決**，只做棘輪：

把六個型別檔裡**非純量**的 `public var` 釘住（**42 個**，總 `public var` 116），
新出現一個就紅，訊息要求人去跑第 ③ 步再加進清單。欄位**消失**也紅——刪一條邊同樣要改表。

**誠實邊界寫在檔頭**：「非純量」是排除法（型別不是 `String`／`Int`／`Bool`／`Date`／
`UUID`／`URL` 及其陣列／可選），那是**候選偵測**不是「它是一條邊」的判定；本支**不驗
那 14 列對不對**，只擋「未經裁決的新欄位溜進來」。

### ③ 而我給那支守衛寫的第一條宣告是**假的**

`# trigger-coverage: reads <private-rules>/entity-backlink-completeness.md`——它根本**不打開**
那份規則（只讀 Swift）。守衛的痕跡檢查當場警告。改宣告它真正讀的
`Sources/AkashicCore/*.swift`（private repo，外部讀者取不到）。**一條格式完全正確、指向它不讀的東西的宣告**，正是
`trigger-coverage.py` 檔頭記過的那個形狀——這次由它自己抓到。

從 pre-push 導出 **17 支、失敗 0**；audit 負控 24/24、prose 14/14、trigger 逐對零缺口。

## R50 — 規則自帶的稽核程序從來沒人跑（第 15 支守衛）＋ 兩側 glob 不對稱

### ① `mcp-cli-parity.md` 的封閉列舉沒有任何東西在守（**跨模型審查的完整性批判列為最高**）

那條規則自帶一段「怎麼機械檢查這張表真的封閉」——四個步驟、指令都寫好了——而**從來
沒有任何東西執行它**。新增一個 MCP tool 或 CLI subcommand 而忘了補表，全部守衛照樣綠、
`swift test` 照樣綠，封閉列舉的宣稱就安靜變假。

當下實測**三面都同步**（MCP `Tool(name:)` 30＝表 30 零差集、43 個 CLI subcommand 全部
被規則提到、2 個橫切 `ParsableArguments` 都在），所以這是**零實例**守衛。裁決「寫」的
理由：規則自己命令要稽核、指令現成、而失敗安靜。

`parity-table-drift.py` ＋ 3 個 negative control（程式多一個 tool 而表沒補／表列了程式
沒有的 tool／規則完全不提某個 subcommand）。**誠實邊界寫在檔頭**：MCP 面是嚴格集合相等，
CLI 面**只驗命令名被提到**、不驗它落在哪一張表——**這比規則要求的弱**，理由是三張表的
欄位形狀不同，把「哪一欄算數」寫死會比它要防的漂移更脆弱。

### ② `plugin/rules/*.md` 仍是寫死單一路徑（跨模型審查指名）

R48 把 `<private-rules>/*.md` 升成 live glob，卻沒動另一側。`plugin/rules/` 一長出第二個檔，
`declared()` 就會再次少解析——**正是這次改動要修的病，換到另一側**，而且不會被「解析不到
任何受保護檔」抓到（那條的前件是解析到 **0** 個）。兩側改為對稱。

順帶量了審查提的 low-confidence 風險（basename 子字串造假邊）：**8 處命中逐一看過全是真的
讀取**（那些規則檔正是 mutation 目標）——否證。

### ③ check 3 的標籤比檢查寬，且**收窄沒被揭露**

`規則檔殘留分類法用語` 實際只比**四個歷史字面**。收窄是刻意的（通用偵測要語意判斷），
但同檔第 5、6 項都有揭露自己的收窄、只有它沒有。標籤改成
`（**只比四個歷史字面**，非通用偵測）`。

從 pre-push 導出 **16 支、失敗 0**；audit 負控 21/21、prose 負控 14/14、trigger 逐對零缺口。

## R49 — 豁免比它要豁免的東西寬（同一個形狀，這次出現在豁免上）

R48 給 `trigger-coverage` 的宣告行開了揭露豁免，而那個豁免**只錨行首**：

```
豁免      # trigger-coverage: reads plugin/rules/*.md
**不豁免** # trigger-coverage: reads plugin/rules/*.md, 順帶碰 <private-rules>/x.md   ← 修正後
豁免      # trigger-coverage: reads <private-rules>/*.md
```

第二行**不是**真宣告（`DECLARE` 要求 glob 之後只能有空白），卻逃得掉揭露檢查——一條
「宣告開頭 ＋ 後面藏一個私有路徑」的行因此完全無聲。改成**逐字用 `DECLARE` 的整行樣式**，
並新增第 14 個 negative control 釘住它。

**謂詞比它要管的東西寬**是本 issue 反覆記過的形狀；這次它出現在**豁免**而不是**檢查**上
——同一個錯誤換了極性。

### 同輪的第二席 stall（6 次嘗試無進展），它的問題我自己量——**兩個假設都被否證**

| 我的假設 | 實測 |
|---|---|
| `PROTECTED` 用相對路徑 glob，換個 cwd 就靜默少收 | ❌ `os.chdir(ROOT)` 在 glob **之前**；從子目錄跑仍是 32 個 |
| 「宣告過寬」的門檻是比例，集合長大 50% 會讓它鬆動 | ❌ 判準是**結構的不是比例的**——該檔自己記過比例版會隨集合漂移而被換掉 |

**這是本輪第一個「查過、沒事」的結果**，記下來免得下次重新懷疑同兩件事。

端到端 pre-push（R48 後）：**exit=0、331 秒**。prose 負控 14/14。

## R48 — 一條宣告只寫了一半；而補齊它連鎖出四件

跨模型審查指名：`measured-numbers-audit.py` 的 `# trigger-coverage: reads` **只宣告
`plugin/rules/*.md`**，而程式 glob 的是**兩個**目錄。那半邊的依賴從未被覆蓋檢查看見。

補上第二條之後，連鎖出四件——每一件都由既有守衛當場抓到：

| # | 事 | 誰抓到的 |
|---|---|---|
| 1 | 新宣告**解析不到任何受保護檔**（repo 規則檔不在 `PROTECTED` 裡）——而既有的「有宣告但解析不到」只在**全部**宣告都落空時才報，所以完全無聲 | 我自己讀輸出 |
| 2 | 把規則檔加進 `PROTECTED` 後，`trigger-coverage-mutations` 的 temp 樹**沒複製 `.claude/`**，於是**每一個 case 都多報一條與注入無關的缺口**（32 → 4）。**與 R35 對根目錄檔案踩過的完全同型** | negative control |
| 3 | 「一個守衛只能有一條宣告」這個**約定**擋住了第一個真實例（兩個路徑根）。該檢查的註解自己就預告過「若你真的需要兩條，這道檢查會擋錯——請改這裡並在 CHANGELOG 記下第一個實例」。照做：放寬成**不得重複**（教學範例最可能的形狀就是抄一次），逐條解析檢查補上保護 | trigger-coverage 自己 |
| 4 | 補揭露時我用「整行後綴」的粗暴改法，**把宣告行改啞、把一行程式改出 SyntaxError** | trigger-coverage ＋ Python |

### 而第 4 件底下是一個真的結構性衝突

`rule-prose-guards` 要求「提到 repo 專屬路徑的行必須**同一行**揭露取用限制」，而 `DECLARE`
要求「宣告行在 glob 之後**不得有任何東西**」。一條指向 private repo 路徑的宣告因此**無法
同時滿足兩者**。豁免宣告行是對的那一邊：該檢查的目的是「讀者跟著路徑走不會撞上看不懂的
404」，而宣告行不是給人跟隨的連結，是給 `trigger-coverage.py` 讀的機器宣告。揭露改寫在
它**上一行**。

順帶修一個 nit：skip 註解寫「5 個 case」而它自己的分解是 3＋3、實跑也是 6。

從 pre-push **導出** 15 支、失敗 0；trigger 負控 32/32、prose 負控 13/13、audit 負控 18/18。

## R47 — 引用式圍籬認不得；一個 verdict 的標籤有一半從未被量

### ① `> ``` ` 這種圍籬完全不切換狀態

`lstrip()` 只剝空白、不剝 `>`，所以引用式圍籬（本 repo 的散文大量使用引用區塊）不會被
辨識，區塊內容被當成散文。掃描的兩個 rules 目錄**零實例**，但 CLAUDE.md 用過兩次。

**仍然現在補**，理由是失敗方向：**假陽性**（把有錨的數字報成裸的）——那會讓人去「修」
一個不存在的問題，或乾脆停用守衛。成本一行（`_unquote()` ＋ `CMD_FENCE` 加多行錨點）。
fixture 雙向驗過：帶引用式圍籬 → rc=0；完全沒有指令 → rc=1。

### ② `新寫法（純 bash）不依賴外部指令且長度正確` 只量了「長度」

標籤是**合取**，而檢查只有 `[ "${#NEWZ}" -eq 5000 ]`。依賴性那一半從未被執行——**而同一支
腳本前面就已經用受限 PATH 沙盒示範過** seq 的依賴性，手法現成卻沒用在這裡。改成在只有
`bash` 的 PATH 下計算。反向驗過：同一個 PATH 下舊寫法（依賴 `seq`）長度是 **1**，新寫法
是 **5000**——所以這個檢查現在真的在區分那件事。

### 流程也改了

每輪的守衛清單不再硬編，改成**從 `.githooks/pre-push` 導出**（R46b 抓到硬編清單漏掉最慢
的那一支）。實測導出 **15 支、失敗 0**（比先前硬編的 14 多一支）。

## R46 — 把規則套回我自己的輸出，抓到兩件

### ① 「九支 `.py` 守衛」在寫下的當時就是錯的

`git ls-tree` 實測 R40 那個 commit 當下是 **10 支**。我的一行指令硬編了 9 個檔名
（漏 `marker-parity-mutations.py`），卻把那個數字當成全集寫下——**一個真的查詢，被用來
支撐一個那個查詢沒問的性質**。已在 R40 的條目內就地更正並註明。重跑：10 支、3.9 下
語法錯誤 0。

### ② 我每輪跑的「十四支」與 pre-push 的十四支**不是同一組**

拿 pre-push 實際呼叫的清單對照：

| | |
|---|---|
| pre-push 有而我沒跑 | **`marker-parity-mutations.py`**（那支 57 秒的） |
| 我跑了而 pre-push 沒有 | 無（`rule-prose-guards.py` 只是它帶 `--venue` 參數，我的 regex 沒匹配） |

也就是說每輪那句「十四支全綠」**不含最慢的那一支**——它只被兩次端到端 pre-push
（exit=0）涵蓋。當下補跑：**negative control 14/14**、出貨檔未被開啟以寫入。

**兩件同型**：都是把一個手工挑的子集報成全集。第一件在 CHANGELOG 裡、第二件在我每輪
的口頭結論裡，而後者沒有任何守衛在看——**守衛檢查交付物，不檢查我對交付物的敘述**。

## R45 — heredoc 結束字帶非字元時，其後整段被吞掉

`<<SETUP-EOF` 的結束字被 `[A-Za-z0-9_]*` 在連字號處截斷成 `SETUP`，於是真正的結束行
`SETUP-EOF` 永遠對不上——`heredoc` 不會歸零，**其後每一行都被當成 heredoc 主體跳過**，
包括真正的守衛呼叫。方向是漏報（守衛會紅而非假綠），但答案仍是錯的。

實測四種寫法：

| 寫法 | 舊 | 新 |
|---|---|---|
| `<<'EOF'` | `EOF` | `EOF` |
| `<<SETUP-EOF` | **`SETUP`** | `SETUP-EOF` |
| `<<"MY.TAG"` | **`MY`** | `MY.TAG` |
| `<<-EOF` | `EOF` | `EOF` |

改成三選一的擷取（單引號／雙引號／裸字，裸字允許 `.` 與 `-`）。第 32 個 negative
control 把「這種 heredoc **之後**的真呼叫必須仍被看見」釘住。

守衛十四支全綠、trigger 負控 32/32。

## R44 — 那 6 個 case 在 CI **哪裡都跑不到**（HIGH）；以及 heredoc 主體被算成執行

### ① 綠燈掩蓋「沒跑到」——三個事實都重驗過

| 事實 | 重驗 |
|---|---|
| `census-parity.yml`（唯一有 Swift 的 CI）沒跑這支 harness | `grep -c audit-guards-mutations` → **0** |
| 它是 macOS runner | `runs-on: macos-15` |
| main 的 CI 全紅（帳務擱置） | `gh run list --limit 5` → 五次全 `failure` |

所以 R43 讓 ubuntu 那步把 `exit 2` 收成 0 之後，那 6 個 swift-gated case **在 CI 的任何
一處都不會執行**，而 PR 的 check 是**全綠**。一個把 `hash-table-drift.sh` 的 ASCII 不變式
弄壞、或把 `multiscalar-parity.swift` 的 `inTable` 極性寫反的回歸，會以全綠出貨。

**修法是讓它們有地方跑**，不是讓 ubuntu 那步變紅（那只會讓 workflow 永遠紅、被忽略）：
`census-parity.yml` 加一步跑整支 harness——那台有 Swift，18 個全跑。殘留的缺口因此從
「哪裡都跑不到」降為「macOS runner 帳務擱置」，而後者本檔與 CLAUDE.md 都已記載。

### ② heredoc 主體被算成執行（假綠，方向與其餘刻意選的漏報相反）

R43 的續行展開把「縮排更深的非空行」一律當成命令。而
`cat > w.sh <<'EOF' … python3 plugin/tests/X.py … EOF` 裡那一行是**被寫進檔案的字面
文字**，不是被執行的命令——X.py 會被算成「CI 有跑」。加 heredoc 狀態追蹤後擋掉；
第 31 個 negative control 釘住它。

### ③ 而 ① 的修法**只對一半**（自己量到）

加完那一步之後查它的觸發條件：`census-parity.yml` 的 `paths` 是
`scripts/tests/**` ＋ census ＋ 生成表 ＋ `StoreVersion.swift`——**不含 `plugin/tests/`**。
所以：

| 改動 | macOS workflow 會觸發嗎 |
|---|---|
| `hash-table-drift.sh`／`multiscalar-parity.swift`（在 `scripts/tests/**` 內） | ✅ 會——HIGH finding 的核心情境已涵蓋 |
| **harness 自己**（`plugin/tests/audit-guards-mutations.py`） | ❌ **不會** |

把 harness 那一個檔加進 `paths`（**刻意只列這一個檔而非 `plugin/tests/**`**：macOS
runner 10× 計費，不該對每次 `plugin/tests` 改動都啟動）。三個關鍵檔逐一驗過觸發。

端到端 pre-push 再驗：**exit=0、339 秒**。守衛十四支全綠、trigger 負控 31/31、
audit 負控 18/18。

## R43 — 跳過要進 exit code；閘門測試的判別力來自「成對」；區塊形式的 run: 要讀得到

### ① 跳過只印在 stdout，對回傳值不可見（跨模型審查指名）

R42 的 `expected = len(CASES) - len(skipped)` 讓分子分母同縮，於是 CI 步驟（只看回傳值）
拿到 0 ——「未涵蓋冒充通過」，正是 `zero-instance-guards` 第 3 列記過的形狀。

改成 **exit 2 ＝「跑得動的都綠，但有沒跑到的」**（沿用 `hash-table-drift.sh` 的既有慣例）：
有 swift 的環境拿 0，無 swift 拿 2；ubuntu 那一步**顯式接受 2** 並印 `::warning::`，而
1（真的有 case 紅）照樣讓步驟失敗。順帶修掉 baseline 訊息——無 swift 時只跑了一支卻印
「兩支皆綠」。

### ② 那個修法立刻被 `trigger-coverage` 咬回來

顯式接受 2 需要 block scalar 的 `run: |`，而 `invoked()` **只讀單行形式**——覆蓋表立刻報
**11 個缺口**，而那個呼叫就寫在區塊裡。守衛自己早就揭露了這個限制，**而揭露擋不住它咬人**。
改成展開續行後逐行解析（縮排嚴格深於 `run:` 的非空行即續行），缺口歸零；揭露保留但改述
它現在真正的限制：**不解析 shell 控制流**（`if`／`case` 內的分支一律當成會執行）。
新增第 30 個 negative control 釘住「改成區塊形式仍須看得見」。

### ③ 閘門測試的判別力來自成對，不是單項

跨模型審查（孤立閱讀）指出 `testHookAbortsWhenSwiftBuildFails` 對一個「呼叫完 build 就
無條件 `exit 1`」的假實作**會綠**。逐格重演確認：**它確實會綠，而排除它的是上一項**
（build 成功時斷言 exit 0 ＋ log 兩行，假實作在那裡是紅的）。已把「這兩項不可拆」寫進
doc comment——刪掉或搬走任一項，另一項的判別力就消失且不會有任何跡象。

守衛十四支全綠、trigger 負控 30/30、audit 負控 18/18（無 swift 12/12＋6 跳過、rc=2）。

## R42 — 兩條 finding：閘門測試證不了閘門會擋；ubuntu workflow 缺 swift 會全紅

### ① `PrePushHookTests` 的 mock 對 `build`／`test` **永遠回 0**

所以它驗得了「有沒有帶 `-warnings-as-errors`」與「環境有沒有清乾淨」，卻**驗不了這道
閘會不會擋**。新增 `testHookAbortsWhenSwiftBuildFails`：mock 的 `build` 記錄後 `exit 1`，
斷言 hook **非零結束**且 log **只有那一行**（出現第二行即代表沒中止）。

**誠實界定它抓的是哪一類**（寫進測試的 doc comment）：它證明「build 失敗 ⇒ 中止且不再
跑 test」，**不**證明 #129 那個管線吞 exit code 的形狀——那需要 hook 把 `swift test` 接進
管線，而現在兩行都是裸呼叫、`set -e` 就足夠。日後有人加管線要另外加一項。

### ② `audit-guards-mutations.py` 跑在 ubuntu-latest 而它需要 Swift toolchain

實測該 workflow 的 11 個步驟裡，這一支的 6 個 case 需要真 swift（`multiscalar-parity.swift`
三個、`hash-table-drift.sh` 三個經由表生成器），而 stock `ubuntu-latest` **沒有 Swift**
——workflow 一啟用就會以**與注入無關**的理由全紅。

**不裝 Swift、也不假裝乾淨**：缺 swift 時跳過那 6 個並把**跳了哪幾個、為什麼**逐項印出，
其餘 12 個照跑（實測：無 swift 環境 rc=0、`12/12（另有 6 個因缺 swift 跳過）`；有 swift
時 18/18）。輸出明寫「跳過不等於檢查過且乾淨」——`lossless-intake` 的靜默禁令。
baseline 那一段也要跳，否則 `hash-table-drift.sh` 的 `exit 2` 會讓整支在第一步就紅。

守衛十四支全綠、`PrePushHookTests` 2/2、負控 18/18（無 swift 時 12/12 ＋ 6 跳過）。

## R40 — 端到端跑一次整個 pre-push，抓到四件個別跑不出來的事

這輪之前我只逐支跑守衛，**從沒跑過整個 hook**。跑一次（183 秒）→ **exit 1**。

| # | 缺陷 | 只有端到端跑得出來的原因 |
|---|---|---|
| 1 | **`PrePushHookTests` 紅**——它 mock 掉 `swift` 並斷言「呼叫恰為 build／test 兩筆、且 hook exit 0」。而 hook 現在還用 swift 跑 `multiscalar-parity.swift` 與表生成器，mock 讓它們拿到空輸出 → 判定漂移 → 整個 hook 失敗 | 單跑守衛用的是真 swift |
| 2 | **`measured-claims-audit.py` 在 Python 3.9 下 SyntaxError**——一個 f-string 用了巢狀引號＋跨行運算式（PEP 701，3.12+）。本機 PATH 是 3.13、`/usr/bin/python3` 是 3.9 | 測試用受限 PATH（`/usr/bin:/bin`）跑 hook，我平常不會 |
| 3 | **`.pyc` 被 commit 進版控**——R39 的 `git add -A` 掃進 `plugin/tests/__pycache__/`（probe 腳本 import 了 harness）。`.gitignore` 當時沒有 `__pycache__` 規則 | 只有看整個 branch 的檔案清單才會發現 |
| 4 | 最後一個裸 `✗` 斷言（R39 的四個替換有一個沒命中而我沒察覺） | — |

修法：① mock 只攔 `build`／`test`，其餘 pass-through 給真 swift——本測試要驗的是
「環境有沒有清乾淨」與「build／test 有沒有帶 `-warnings-as-errors`」，不是「總共呼叫
幾次 swift」，所以原本的斷言不必改。② 訊息先算好再進 f-string；實測**十支** `.py` 守衛
（**原文寫「九支」，當時就錯了**——`git ls-tree` 實測該 commit 當下是 10 支；我的一行
指令硬編了 9 個檔名、漏掉 `marker-parity-mutations.py`，卻把那個數字當成全集寫下。
正是本 issue 的形狀：一個真的查詢，被用來支撐一個那個查詢沒問的性質。#407 R46 更正，
重跑：10 支、3.9 下語法錯誤 0）
在 3.9 下**全部**可編譯。③ `git rm --cached` ＋ `.gitignore` 加 `__pycache__/`／`*.pyc`。

### 同輪跨模型審查的兩條，也都成立

- **CMD 的反引號跨行誤配對**：`[^`]*` 不排除換行，於是沒有關鍵字的 inline code 的
  **收尾**反引號被當成開頭，一路吃過好幾列表格；中間的中文散文含「通過 validate」與
  markdown 的 `|`，整段被判成「有可重跑的指令」。加 `\n` 到排除集合後——**冒出 2 個
  先前被遮住的裸數字**，其中一個正是我 R39 自己補的那個配方（它「通過」靠的就是這個
  誤配對）。
- 補圍籬支援時又發現第二層：`mcp-cli-parity.md` 的「實測：恰 30」**寫在 ```bash 區塊
  內的註解行**，窗式偵測從區塊中間開始、看不到開頭的柵欄。改成掃描時追蹤圍籬狀態。

守衛十四支全綠、negative control 18/18、`PrePushHookTests` 綠、受限 PATH 下全部守衛綠。

## R39 — 兩條 finding，而修其中一條時**同一個形狀又犯了兩次**

### ① 負控標成 A、實際打中 B（跨模型審查指名）

`rule-coverage.sh` 每個 skill 有**三個**失敗分支。我的兩個 case 只斷言裸 `✗`，於是
第二個**標成**「相對路徑解析不到」卻其實打中「引用不是這條規則本身」（greedy regex
把 `-v2.md` 整個吃進 token → basename 不等於規則名 → 更早的分支就 `continue`）。
被 `.md.bak` 教訓硬化過的 `-f` 分支**一次都沒被行使**。

修法：三個分支各一個 case，斷言改用**各自的具體訊息**（裸 `✗` 正是錯標能藏身的地方）。
順帶把 harness 裡其餘 10 個裸標記全部換成具體訊息，並補一個
`hash-table-drift.sh` 的第三分支（表中不得出現 ASCII range）。18 個 mutation 全綠。

**補那個 ASCII case 時，同一個形狀連犯兩次**：先寫 `0x0041 0x0041`、再寫 `0041 0041`，
兩次都不匹配那條 `^[0-7]?[0-9a-f] ` 的 regex（表用**裸 1–2 位**十六進位），於是注入改
而觸發後面的 RANGES 比對——**看起來有紅、卻紅在別的分支**，正是我當輪在修的那個缺陷。
第三次寫 `41 41` 才對。

### ② 「有指令」≠「可重跑」（跨模型審查指名）

`measured-numbers-audit.py` 的 CMD 謂詞只要 backtick 裡出現關鍵字就算有背書，於是
`` `akashic validate` ``——一個沒有 store 路徑、沒有 filter、貼進 shell 重現不出那個
數字的**工具名**——把 `identity-is-judged-not-matched.md` 的「實測 37 組」判成有背書。

**先重跑再改**：`akashic validate 2>&1 | grep -c '標題與年份相同但 DOI 不同'` →
**2026-08-23 仍是 37**。所以把完整配方與日期補進該規則（數字沒漂移，但先前無從查證）。
謂詞收緊成「還要含路徑分隔／管線／旗標／命令替換其中之一」。

實測只有 2 個數字是純靠 CMD 背書，另一個（`mcp-cli-parity.md` 的 30）本來就附著完整
的 `grep -oE …` ——收緊沒有誤傷。

順帶：`rule-prose-guards` 當場抓到我在 R37 的 CHANGELOG 提 `.claude/rules/`（在 private
的 Akashic repo 裡，外部讀者取不到）卻沒在同一行揭露取用限制。已補。

守衛十四支全綠、negative control 18/18、trigger 逐對零缺口。

## R38 — 剛加的守衛帶了一個沒人行使的參數（假接口，當輪即刪）

`measured-numbers-audit.py` 寫了 `root = sys.argv[1] if len(sys.argv) > 1 else ROOT`，
而**沒有任何呼叫端傳它**（pre-push、workflow、negative control 三處都不傳）。它不需要：
`ROOT` 由 `__file__` 推出，所以負控跑 copy 裡那一份時它自然指向 copy。

這與本 issue 具名過的 `derive-hash-extenders.swift --check` 同型——一個宣稱存在、
而程式從未走過的入口。退場方式是刪掉（`no-compat-fallback` 的「退場即刪」），不是
留著等第一個誤用它的人。

**順帶的同型稽核我不出貨**：想寫一支「哪些守衛帶了沒人行使的參數」的通用檢查，
兩次的謂詞都太鬆（呼叫端側只要檔名後面還有字就算「帶了參數」，於是
`derive-hash-extenders` 被判成有人傳——而 `review-claim-audit.sh` 的既有 verdict
明說它從不讀 `CommandLine.arguments`）。**本輪第四次窄／鬆謂詞被當成事實**。逐一
直查五支即可：只有上面那一個是未行使的，`decision-matrix-drift.py` 的 `argv[1]`
由它的負控實際傳入，其餘三支根本不讀參數。

守衛十四支全綠、negative control 16/16。

## R37 — 那張耗時表在同一天內又過期了一次（我自己弄的）

R29 修好「59 秒的 pre-push 是假的」之後，R32／R34／R36 又往 pre-push 加了兩支守衛，
於是「13 支 66.5 秒」立刻不成立。重量：

| | 2026-08-22 | 08-23 早 | **08-23 晚（現行）** |
|---|---|---|---|
| 守衛支數與總時 | 11 支 59.4 秒 | 13 支 66.5 秒 | **15 支 77.1 秒** |
| 最大一支 | 52.5 秒（88%） | 57.2 秒（86%） | **57.3 秒（74%）** |
| 其餘 | 十支 7 秒 | 12 支 9.3 秒 | **14 支 19.8 秒** |
| 整個 pre-push | 「59 秒」 | ≈252 秒 | **≈263 秒** |

比例也變了：那支 57 秒的守衛從佔 86% 降到 **74%**，因為 `audit-guards-mutations.py`
長到 10.4 秒（4 → 16 個 mutation）。移出後是 **263 → 205 秒（−22%）**。

**這正是 R36 那支守衛在管的形狀，而它管不到 CLAUDE.md**——它只掃 `.claude/rules/`（在 private 的 Akashic repo 裡，外部讀者取不到）
與 `plugin/rules/`（隨 plugin 出貨，取得到）。**刻意不擴進來**：擴了的話**每次加守衛都會擋 push**，而那個摩擦
沒有對應的好處（表本來就該跟著改）。這個裁決寫進 CLAUDE.md 那一段，不留在 commit 裡。

守衛十四支全綠。

## R36 — c34 那條「沒有守衛涵蓋的類別」補上了（第 14 支）

R33 量過類別大小就停手，理由是「謂詞會誤 flag 3 處歷史敘述」。**那個理由是量錯造成的**
——R33 用固定行窗（前 3 後 6）判時間錨，而這些文件的日期常寫在**小節標題**。改成
section 感知後，15 個 `實測 <數字>` 裡裸的從 6 個降到 **3 個**，全在
`assertions-must-be-measured.md` 的「這份文件犯過的錯」表裡。

那三個一次補齊：該表的每一列都描述**錯誤發生當時**的狀態，而該檔建立於 `cee60cb`、
**觸及它的 23 個 commit 全部是 #407**（`git log --format='%s' -- <該檔>` 可重跑）。
所以在小節標題加 `#407` 就是它們的時間錨——並明寫「本表的數字不隨語料變動」。
**一份要求「每個數字都要說清楚怎麼取得、什麼時候」的文件，自己有三個數字沒有時間錨。**

### `measured-numbers-audit.py`（判準三選一）

同一行有時間錨 ／ 小節標題到該行之間有時間錨 ／ 前 4 後 8 行內有可重跑的指令。
現況 15 個全部有背書 → gate 在零。三個 negative control：拿掉唯一的行內錨、新增一個
裸的 `實測 N`、規則目錄整個不見（不得靜默回綠）。

**第一個 negative control 一開始沒生效**：我挑了 `entity-backlink` 的「（#339 立案當時）」，
但同一小節裡還有 R33 加的 ⚠ 區塊帶著日期——小節層的錨照樣成立。改挑
`literal-first-then-key.md:35`，那裡的 `#303` 是該行**唯一**的錨。

### 誠實邊界（寫在守衛檔頭，三條都量過）

- **觸發詞只認「實測」**——換個寫法就逃掉。heuristic，不是覆蓋保證。
- **驗「有沒有時間錨」，不驗「數字對不對」。** 後者要重跑散文裡的指令，而自動執行
  擷取出的字串是本 issue 記過的缺陷（R7 `shell=True`）。R33 那個「6 筆 → 31 筆」是
  **人**重跑發現的，本支抓不到它。
- 四位數年份不算數字。

`DECL_SHAPED` 第三次當場抓到我自己的啞宣告（`reads` 寫在 docstring 裡沒加 `#`）。

守衛十四支全綠、pre-push 15/15、trigger 逐對零缺口、negative control 16/16。

## R35 — negative control 覆蓋 7/9 → **9/9**；而補最後兩支時，我先前的一個「發現」被證明是假的

R34 把最後兩支列為「要先給守衛一個參數」。**兩個都不需要參數**：

| 守衛 | 先前的阻礙 | 實際解法 |
|---|---|---|
| `measured-claims-audit.py` | 偵測式要 `git rev-list --all`，copy 裡沒有 `.git` | 在 copy 裡把 `.git` **symlink** 回真 repo——它只讀歷史，檔案讀取仍落在 copy 上 |
| `multiscalar-parity.swift` | 「要改內建模型再重編」 | 單檔自足，複製、改模型、`swift` 跑它即可 |

**「要先做另一件事」是我自己加的阻礙，不是實際的。**

### 五個 mutation 裡有三個一開始是錯的，而錯法各不相同

| 錯的 mutation | 為什麼不成立 |
|---|---|
| 改 `grep -q '^gpgsig'` 第一處 | 打到**註解**那一份。R26x 之後抽取式會先剝註解——守衛不紅是**正確**行為 |
| 拿掉白名單的 `gpgsig-sha256` | 本 repo commit 未簽署，該欄位**從不出現**；拿掉它對輸出零影響。改打 `tree`（每個 commit 都有）才成立 |
| `let cases = [] + [...]` | **根本沒清空**。而我拿這個 case 的「rc=0」當成「vacuous pass 存在」的證據 |

### 那個假證據的後果，以及它是真的

第三列最嚴重：我據此在 `multiscalar-parity.swift` 加了案例數下限，**而支持它的實驗
從未真的清空過案例表**。補做正確的實驗：

```
真的清空 ＋ 下限設為 0（＝修法之前）  → rc=0，印「分歧數：0」
真的清空 ＋ 現行下限 12              → rc=1，印「案例只剩 0 個」
```

**缺陷是真的、修法有依據——但先前那次「示範」無效，只有現在這次算數。**
零個案例的「零分歧」不是證據，是沒有證據。

### 一個試過而不成立、但不是缺口的注入

「移除 ASCII 快速路徑」→ 零分歧。**不是 fixture 沒涵蓋**：`hash-table-drift.sh` 強制
表中不得出現 ASCII range，在那個不變式下該路徑**可證為冗餘**。兩支守衛合起來才看得出
這件事，記在 harness 的註解裡。

`audit-guards-mutations.py` 由 8 → **13 個 mutation**；9 支守衛**全部**都有 negative
control。守衛十三支全綠、pre-push 14/14、trigger 逐對零缺口。

## R34 — negative control 覆蓋 4/9 → 7/9

R32 把 `review-claim-audit.sh` 列為「值得，不在本輪」。本輪補上——它的 `R` 由自身位置
解析（`dirname(BASH_SOURCE)/../..`），所以在 pristine copy 上跑得起來。四個 mutation
各把它重建的一個歷史修法**還原**：

| 注入 | 翻掉哪一條 verdict |
|---|---|
| 5000 前導零 fixture 改回會退化的長度 | codex #7 |
| 生成表從 parity workflow 的 `paths:` 拿掉 | codex #4 |
| 讓生成器真的去讀 `CommandLine.arguments` | codex #9 |
| 把宣稱 `--check` 的那句註解加回去 | codex #9 |

`audit-guards-mutations.py` 由 4 → **8 個 mutation**。守衛 negative control 覆蓋
**4/9 → 7/9**（R31 量到的基準是 4/9）。

**剩下兩支的裁決不變，理由寫在 harness 檔頭**：`measured-claims-audit.py` 的偵測式
要 `git rev-list --all`，copy 裡沒有 `.git` → 會因錯誤理由變紅（R27 的形狀）；
`multiscalar-parity.swift` 要改內建 census 模型再重編。兩者都要先給守衛一個參數，
屬另一件事。

守衛十三支全綠、pre-push 14/14、trigger 逐對零缺口。

## R33 — 重算規則檔裡的現況數字，撞到一條**早已成立卻沒人發現**的觸發條件

c34 的第二條 finding：沒有守衛能抓「某條規則裡的 `實測 N` 隨語料變動而安靜過期」。
本輪不先造守衛，先**量那個類別有多大**。

| 篩法 | 數量 |
|---|---|
| 規則檔裡 `實測 <數字>` 式的斷言 | 15 |
| 其中帶日期／issue 編號，或旁邊有可重跑指令 | 9 |
| **兩者皆無** | 6（3 個是歷史敘述，3 個是現況數字） |

三個現況數字逐一重算：

| 出處 | 宣稱 | 2026-08-23 重跑 |
|---|---|---|
| `identity-is-judged-not-matched.md:116` | `url` 281 筆 | **281** ✓ 未漂移 |
| `identity-is-judged-not-matched.md:82` | 866 個 authorized name | **無法比對**——我的謂詞問的不是同一件事，不宣稱漂移 |
| `entity-backlink-completeness.md:163` | `booktitle` **6 筆** | **31 筆** ✗ |

### 撞到的東西比數字本身重要

`entity-backlink-completeness.md` 的「work → work 的『被收錄於』」裁決是**暫不新增**，
並寫了觸發條件「任一成立即重新裁決」。逐字重跑它自己的指令：

| 觸發條件 | 立案當時 | 2026-08-23 |
|---|---|---|
| 帶 `booktitle` 的記錄 ≥ 20 筆 | 6 | **31** |
| 單一容器被 ≥ 5 筆共用 | 最多 ×3 | **維基百科 ×10、Wikipedia ×4** |

**兩個都成立，而沒有任何東西會通知它**——`blocked-issues-must-be-scannable` 記過同型
的「空等」。已在該規則加一格 ⚠ 標記並更新量測；**裁決本身不代做**，那是 #339 的設計
決定。

### 為什麼這一輪仍然不造守衛

自動執行「規則散文裡擷取出來的指令」已經是本檔記過的缺陷（R7：把擷取出的字串交給
`subprocess.run(..., shell=True)`）。所以「重跑規則自己的指令並比對」這條路**被既有
教訓擋住**；可行的替代（要求每個現況數字都帶日期或指令）會一上線就 flag 6 處，其中
3 處是歷史敘述、不該被 flag——謂詞還不夠準。記錄在此，不硬做。

**這一格本身就是 c34 那條 finding 的證據**：它說的那個類別有一個真實例，而且是靠
**重算**找到的，不是靠讀。

## R32 — 補兩支沒有 negative control 的守衛（5 → 3）

R31 量到 9 支守衛裡只有 4 支被人跑過並要求變紅。本輪補兩支自足、跑得快的
（`plugin/tests/audit-guards-mutations.py`，4 個 mutation）：

| 注入 | 守衛 |
|---|---|
| 把某個 skill 的規則**連結**整個拿掉 | `rule-coverage.sh` |
| 連結還在但相對路徑指到不存在的檔 | 同上 |
| 生成的表被人手改了一段 | `hash-table-drift.sh` |
| `multiscalar-parity.swift` 的 inline RANGES 與表脫節 | 同上 |

**第一個 case 一開始沒讓它紅**，而那本身就是個實例：我改的是散文裡的**名字**，
而守衛驗的是「解析得到的相對路徑 token」——它自己的註解就記著這件事（R6 findings
14／15／17：前一版用字串比對，於是一句「本規則不適用於此」也算已掛載）。**寫負控
時假設了守衛的判準，而那個假設是錯的。**

**另外三支的裁決寫在 harness 檔頭，不是漏掉**：

- `measured-claims-audit.py` — 偵測式要跑 `git rev-list --all`，而 mutation 必須在
  pristine copy 上跑；copy 裡沒有 `.git`，紅得與注入無關。**那正是 R27 踩過的
  「因錯誤理由變紅的負控等於不存在」。** 要補它得先讓它接受 `--repo` 之類的參數。
- `review-claim-audit.sh` — 注入要跨 `.github/workflows` 與 parity 腳本兩處，成本
  明顯較高。值得，不在本輪。
- `multiscalar-parity.swift` — 注入要改內建 census 模型再重編，每個 case 約一秒。
  值得，不在本輪。

pre-push 14/14、trigger 覆蓋逐對零缺口、守衛十三支全綠。

## R31 — 註記禁令的代價不是零；以及我自己三次量錯同一件事

### ① R30 的「六個註記全部可還原」證不到它被拿來當的那句話

跨模型審查指名：那句對**已經存在的六個**為真，但不成立為「格層級的資訊一律不會失去」。
具體反例是一個**對稱**的註記——`執行（**目標**）` 標在第 6 列。實測整段只有一句指認
現況，**沒有任何句子指認目標**。

所以禁令的代價是實的：**你得自己寫一句散文**。已補（並順帶把「現況是第 2 列」附上
當日實測：`core.hooksPath` 指向主 repo、main 最近三次 CI 皆 `failure`）。代價可接受
——散文是單一來源——但不能寫成零。

### ② 五支守衛沒有 negative control（自己量到的）

直接讀四支 harness 的呼叫目標（不靠 regex）：

| harness | 實際跑哪一支 |
|---|---|
| `rule-prose-guards-mutations.py` | `rule-prose-guards.py` |
| `trigger-coverage-mutations.py` | `trigger-coverage.py` |
| `decision-matrix-mutations.py` | `decision-matrix-drift.py` |
| `marker-parity-mutations.py` | `store-marker-parity.sh` |

**9 支守衛（`derive-hash-extenders.swift` 是產生器、無斷言，不計）中 4 支有負控、
5 支沒有**：`hash-table-drift.sh`、`multiscalar-parity.swift`、`measured-claims-audit.py`、
`review-claim-audit.sh`、`rule-coverage.sh`。它們每次都綠，而「沒紅過的檢查與不存在
的檢查無從區分」正是本 issue 的立場——**這五支目前落在自己的立場之外**。（尚未補；
逐支的成本與價值不同，要一支一支裁決，不是一次補齊。）

### ③ 同一件事我量了三次，三次不同的錯答案

問「哪些守衛沒有負控」時：

| 次 | 謂詞 | 錯在哪 |
|---|---|---|
| 1 | harness 檔內出現該守衛的檔名 | **過度歸功**——`review-claim-audit.sh` 只是被當成注入載體 |
| 2 | 從 `GUARD=` / `subprocess.run` 抽檔名 | **漏報**——`marker-parity-mutations.py` 判不出，`store-marker-parity.sh` 被誤列為無負控 |
| 3 | `grep -cE 'exit\(1\)\|exitFailure\|exit 1'` 判有無失敗路徑 | **漏報**——`multiscalar-parity.swift` 寫的是 `exit(diverge == 0 ? 0 : 1)`，被判成「不可能失敗」 |

三次都把窄謂詞的輸出當成事實寫下來。正解是**直接讀那四支 harness 的呼叫行**——
不猜。這一格記在這裡，是因為它與本 issue 的主題精確同型，而且發生在**正在寫這個
issue 的人**手上，同一個小時內三次。

## R30 — 不偵測矛盾，改成讓矛盾寫不出來（＋ `///` 對兩個謂詞同時隱形）

兩條 finding 都來自「攻模型」那一輪，**兩條都是我自己沒找到的**。

### ① 表格的格裡不准有註記

R28 的「剝註記 ＋ 嚴格查表」讀對了值，卻留下一個更安靜的失效（跨模型審查指名）：
**只改註記而不動 token**。把 `指向主 repo（**未 merge**）` 的註記改成
`（**已 merge，尚待其他 clone 同步**）`，token 與結果欄都沒動 → 守衛全綠，而人會
照註記把那一列讀成 `指向本樹`（預期執行，表卻仍寫零執行）。

**兩個猜關鍵字的檢查都被實測否掉**：

| 近似做法 | 對現行 8 列的誤傷 | 抓不抓得到那個情境 |
|---|---|---|
| 註記含本欄其他值的完整 token | **0** | **抓不到**（註記寫「已 merge」不寫「指向本樹」） |
| hooksPath 註記含 `merge` | **2 列**（「merge 後」「未 merge」都合法） | 抓得到形狀 |

所以不寫檢查。**六個註記逐一對照後全部可從表下方的散文還原**——它們是第二份副本，
而 reviewer 描述的失效正是兩份副本分岔。改成**讓矛盾寫不出來**：註記回散文，格裡
出現 `（` 即 `<未解析>`。這是 `entity-backlink-completeness` 引 Tractatus 3.325 的
同一個立場。

副作用是負控結構跟著變：R28 加的兩個「須綠」（註記須被忽略）**不再存在**，因為註記
本身已被禁止；改成兩個「須紅」。11 個須紅 ＋ 0 個須綠。

### ② `///` 與 `##` 對 DECLARE 與 DECL_SHAPED **同時**隱形

`(?:#|//)?` 只吃一個 `#` 或恰好兩個 `/`。`/// trigger-coverage: reads …`（Swift 慣用的
doc comment，而 GUARDS 確實含 `.swift`）與 `## …`（shell 段標）兩個謂詞都不匹配 →
與「完全沒宣告」逐字相同。放寬成 `[#/]*`，實測對全部守衛逐行掃描誤傷仍是 **0 行**。
negative control 27 → 29。

守衛十二支全綠。

## R29 — 「59 秒的 pre-push」是假的：那是守衛的時間，不是 hook 的時間

回頭重量一組會隨改動過期的數字（我剛把 pre-push 從 11 支加到 13 支），結果不只過期
——其中一句是**假的**。

| | 上一版（2026-08-22） | 實測 2026-08-23 |
|---|---|---|
| 守衛支數與總時 | 11 支 59.4 秒 | **13 支 66.5 秒** |
| 最大一支 | 52.5 秒（88%） | **57.2 秒**（佔守衛 86%） |
| 其餘 | 十支 7 秒 | **12 支 9.3 秒** |
| **整個 pre-push** | 「59 秒」 | **≈252 秒** |

同一個 hook 還跑 `swift build`（3.1 秒，暖）與 `swift test`（**182.7 秒**）——後者一支
佔整個 hook 的 **72%**，是那支 57 秒守衛的三倍。上一版量了守衛就把總和寫成 pre-push
的耗時：**一個真的量測，被用來支撐一個那個量測沒問的性質**——`assertions-must-be-measured`
§2 判準表的形狀，踩在它自己記過的地方。

**裁決方向跟著改**：把那支守衛移出 CI，hook 從 **252 → 195 秒（−23%）**，不是先前寫的
「59 → 7 秒（−88%）」。它**不是** pre-push 慢的原因，`swift test` 才是——所以「移出以免
有人 `--no-verify`」這個論證**大幅減弱**：四分鐘變三分十五，想按開關的理由還在。

順帶現查兩個沒過期的：`core.hooksPath` 命中數仍是本樹 3／主 repo 0；marker mutation
仍是 14 個 × 46 fixture。

三處更正在 CLAUDE.md（耗時表、「純效益」段的數字、待解段）。守衛十三支全綠。

## R28 — 兩個謂詞都只修了一半（自攻找到，兩題各三～四個漏網形狀）

### ① 決策矩陣 parser：只把結果欄改嚴格，其餘三欄仍是子串比對

實測三個「人讀是 A、parser 讀成 B 且**不出聲**」的自然編輯：

| 編輯 | 人讀 | parser 讀成 |
|---|---|---|
| `不跑（**等 macOS 帳務恢復**）` | 不跑 | **恢復** |
| `正常 push（不帶 --no-verify）` | 正常 | **--no-verify** |
| `指向本樹以外（未設定或主 repo）` | 兩個值 | **未設定** |

改成**剝註記後嚴格查表**。而負控立刻逼出下一層：**註記該不該剝，分欄不同**——
前三欄的格在**指名封閉集合裡的值**，括號改不了它是哪一個；結果欄的格在**下一個
判斷**，括號可以限定它（`執行（只在 merge 後）` 不是無條件的執行）。同一個剝法
用在兩處，一處正確忽略裝飾、另一處安靜丟掉限定詞。

**我一開始把「剝掉註記」這個正確行為寫成負控**——於是負控報紅，而修法會是錯的。
改成兩組：**10 個須紅（negative control）＋ 2 個須綠（robustness）**。混在一起會
逼出錯的修法，這一格是實地踩到的。

### ② `NEAR_MISS` 只認一種啞宣告

R27 補的謂詞只認「少了註解標記」。實測另外三種同樣安靜：行尾多一句註記、沒給
glob、關鍵字打成 `read`。換成 `DECL_SHAPED`（行首、可有註解標記、緊接
`trigger-coverage:`，但 DECLARE 不匹配）→ 四種全認，而對全部守衛逐行掃描的
**誤傷是 0 行**（含 harness 裡的字串字面——它們以引號開頭所以不匹配）。

negative control 由 24 → 27。守衛十二支全綠。

**兩題同型**：上一輪各自「修好了」的謂詞，都只覆蓋了它當時碰到的那一個形狀。

## R27 — 把決策矩陣變成被檢查的（第 12 支守衛）＋ 攻模型比攻散文有用

**改攻模型之後，一輪就出兩條實質 finding**（前幾輪攻散文的產出是「這句話太強」的
第 N 次變體）。兩條都打在同一處：那份「窮舉過的其他候選（都不是維度）」的封閉列舉。

| finding | 實測 | 處置 |
|---|---|---|
| 規則 B「移出＝執行 ⟺ CI 恢復」漏掉 path 條件 | `census-parity.yml` 的 `paths:` 實測列出 census／生成表／`tests/**`／`StoreVersion.swift`；pre-push 則對每次 push 都跑 | 列舉補一列「這次 push 有沒有動到受保護檔案」＝**真的第四維、刻意不加**（新增 12 格全部可判定，且不翻轉任何裁決） |
| 「移出是純效益」過度斷言 | pre-push 是 `set -eo pipefail` → 守衛紅就**中止 push**；required status check 結構上不可用（`gh api …/protection` → 403，2026-08-23 重跑仍是）→ CI 紅了**擋不住任何東西** | 更正為：移出換到速度、付出**阻擋力**，而阻擋力只存在於一格（正常 push × 指向本樹） |

### 第 12 支：`decision-matrix-drift.py`（＋ 8 個 negative control）

那張 8 列的表錯過一次（R26q），而那個錯**撐過了好幾輪人＋AI 審查**——散文沒人檢查。
本支讀出貨的 CLAUDE.md、用兩條有出處的語意規則現算，逐列比對**字面涵蓋的全部格**
（笛卡兒積），並驗 8 列合起來涵蓋 12/12 且無重複宣稱。誠實邊界寫在 docstring 第一段：
它驗「表 vs 規則」，不驗「規則 vs 現實」。

### 這一輪自己踩到的四個坑（都由負控或另一支守衛當場抓到）

1. **mutation 寫錯而看起來像守衛的洞**：`R6[:-1] + ' 備註 |'` 切出來仍是 5 欄。修它時
   看見結果格的子串比對會把「執行（只在 merge 後）」讀成無條件「執行」——**改嚴格相等**，
   讓帶限定詞的格落進 `<未解析>` 出聲，並補一個 mutation。
2. **trigger-coverage 又一次抓到自己的新同伴沒接線**（5 條缺口），掛上 pre-push ＋
   `plugin-guards.yml` 後歸零。
3. **我的 `trigger-coverage: reads CLAUDE.md` 宣告是啞的**——寫在 docstring 裡沒加 `#`，
   DECLARE 不匹配。既有的「有宣告但解析不到」擋不住這種（它的前件就是 DECLARE 匹配）。
   補 `NEAR_MISS` 檢查 ＋ 第 24 個 negative control。
4. **負控只複製四個子樹，沒複製根目錄的 CLAUDE.md**：加進 DATA 之後 14 個 case **全紅**，
   而紅的原因與注入無關（檔案不存在）。**一個因錯誤理由變紅的負控等於不存在**——這正是
   R19 記過的形狀，換個位置再犯一次。

守衛十二支全綠；trigger 覆蓋逐對零缺口；決策矩陣 8 列 × 12/12 格。

## R26z — 本輪的兩個假句都是自攻找到的，兩席審查審的是已被取代的文字

c31 兩席（DA／claims）回來，**兩條 finding 都指向 R26y-b 的文字，而那些文字在他們
回覆之前已被 R26y-c 換掉**：

| 席 | finding | 實況 |
|---|---|---|
| claims (info) | 「讀者會以為錨點可以挑」是關於讀者未來信念的斷言，不可量測 | ✅ 判斷正確，**R26y-c 已刪**。謂詞自驗：對 `e0a51ef:CLAUDE.md` 命中 1、對 HEAD 命中 0 |
| claims 次要 | 「這一段已經改過五次」以 diff 驗不了 | ✅ 已刪。行 137 的「改了四次」保留——它逐一列名 R26r／R26t／R26v／R26w，可查 |
| DA (low) | 零維變動的 row-set 使「唯一變動的那一維」無定義 | ✅ 邊界為真。**換成涵蓋集合後自動閉合**（單格的笛卡兒涵蓋＝自己→一致→合併後等於原列），已把這句寫進 CLAUDE.md |
| DA 主張 | 「≥2 維被句子自己正確排除」 | ❌ **與我自己的實測相反**——14 個 ≥2 維而不說謊的 row-set；那個排除條款正是 R26y-c 拿掉的東西 |

**本輪兩個真正的假句（R26q 形狀誤判、≥2 維不可合併）都不是審查找到的，是自攻找到的。**
這不是「自審比審查強」的證據（n=1，且兩席拿到的是舊 diff）——是關於**迴圈速度**的證據：
修得比審查回得快時，審查的產出會落在已經不存在的文字上。本輪的代價是兩席約 304k token
換到一條可用的邊界。

順帶自驗一句我自己新寫的：「本段自己改過兩次」——`git log -3 -- CLAUDE.md` 恰好是
ce68de7(R26y)／e0a51ef(R26y-b)／ee564fe(R26y-c)，對得上。

## R26y-c — 前提換一句：判準要在「那一列涵蓋的全部格」上評（前兩版都被自己否證）

**同一段三小時內寫錯兩次，兩次都是自攻找到的，不是審查者找到的。**

| 版本 | 寫了什麼 | 怎麼被否證 |
|---|---|---|
| R26y | 「這正是 R26q 拆掉的那個合併的形狀」 | `git show` 實測：R26q 那列「任一」只在 hooksPath 一欄，**變動 1 維**、形狀合法 |
| R26y-b | 「變動 ≥2 維的一組格根本收攏不了」 | 窮舉：**14 個**變動 ≥2 維而涵蓋集合結果一致、不說謊的 row-set |

最小反例：`(正常,不跑,未設定)` 與 `(--no-verify,不跑,主repo)`，涵蓋 4 格全是
零執行／零執行 —— 合併後那一列**不說謊**。

**攻自己的句子反而找到更好的那一句。** 缺的從來不是「哪一維當錨點」，是**判準在哪組格
上評**：一列合併後涵蓋的格 ＝ 各維取值集合的**笛卡兒積**，「每一個結果欄都不影響」要對
這整組成立。這一句同時解掉三件事——finding 的立論（兩讀收攏不相交的兩組格 → 兩個不同的
merge）、R26q 錯在哪（涵蓋 3 格而「留」欄不一致）、多維合併為什麼本表不做（那一列宣稱
4 格而你只檢查 2 格，多出來的是**推論不是量測**，R26q 正是同型推論為假的實例）。

單維合併因此是**選擇不是必然**；在那個限制下被合併的維度唯一確定，錨點無從挑。

## R26y — 合併的「前提」：被合併的維度是算出來的，不是選的

requirements 席（c30）報 HIGH：三個限定沒鎖住「哪一維當錨點」，同一組維度換錨點
會得到相反判定（`--no-verify` × hooksPath，一讀 ✅、一讀 ❌）。

**結論被實測否證，探針卻找到真缺口。**

| 主張 | 實測 |
|---|---|
| 兩讀法是同一 merge 的兩種讀法 | ❌ 收攏的 row-set 交集為空 → 兩個不同的 merge |
| 判準因此歧義 | ❌ 對不同問題給不同答案是它該做的事 |
| （未主張）哪一維被合併沒寫下來 | ✅ 真缺口 |

**決定性的一測**：取變動 2 維的一組格 `(正常,不跑,本樹)` 與 `(--no-verify,恢復,本樹)`，
收攏後只能寫成 `| 任一 | 任一 | 本樹 |` —— 那一列字面涵蓋 4 格、其中 **2 格從未檢查**，
且 4 格的結果兩兩不同 → **那一列會說謊**。窮舉 2–4 格的 row-set：恰好變動一維 28 個、
變動 0 或 ≥2 維 753 個；恰好變動一維者，被合併的維度唯一確定。

所以**就這一個歧義而言**判準句不必加第四個限定，缺的是**前提**：被合併的維度是那組格
裡唯一變動的那一維，其餘各維的共同值就是錨點。

**同輪自查抓到自己的一句假話。** 初版寫「這正是 R26q 拆掉的那個合併的形狀」——`git show`
之後實測為假：R26q 拆掉的是 `| 正常 | 恢復 | 任一 | 執行 | 執行 |`，「任一」只在 hooksPath
一欄，**變動 1 維**、形狀合法；它的病是那三格「留」欄不一致（零執行／零執行／執行），
屬 **R26v 那一層**。所以 ≥2 維的形狀在本檔歷史裡**零實例**，前提照寫，理由是不寫的話
讀者會以為錨點可以挑——而挑得動正是本輪 finding 的整個立論。

DA 席這輪未回（session limit），fail-closed 記錄。守衛十一支全綠。

## [unreleased]

- **抽取式抓到的是註解裡那一份**（#407 R26x，c30 的 DA 席指名）：R26u 把 pattern 從「另寫一份」改成「從原始碼抽出」，方向對——**但用 `re.search`（取第一個命中），而檔案裡有兩處符合**：行 116 的**註解**與真偵測式。目前兩者字面相同所以看起來正確，**有人改壞偵測式而註解沒跟著改時，斷言仍讀註解、仍然綠**——與 R26u 修掉的「兩份 pattern」同病，只是這次其中一份在註解裡。
  改為先剝註解行，再要求命中**恰好一處**（多於一處＝副本又回來了）。兩個方向驗過：改壞偵測式 → rc=1（註解不變也擋不住）；在程式碼裡多加一份 → rc=1。

- **判準改了四次，每次修完都露出下一層歧義**（#407 R26w，c29 的 requirements 席指名量詞那層）：
  | 輪 | 判準 | 殘留歧義 |
  |---|---|---|
  | R26r | 「因果隔離」 | 兩種讀法，且其中一種**符號與直覺相反** |
  | R26t | 「一方的值讓另一方**對結果**無關」 | 沒說**哪一欄**的結果 |
  | R26v | ＋「**每一個**結果欄」 | 沒說**哪個量詞**（該維度所有值 vs 該列的那個值）|
  | R26w | ＋「**該列所討論的那個具體值**」 | — |

  **量詞那層最尖**：`--no-verify` 那列在「該維度**所有**值」的讀法下**應該不可合併**（不帶旗標時 hooksPath 決定一切），與表格自己給它的 ✅ 矛盾——**示範列自己是有爭議的案例**，直到量詞被寫出來為止。三個限定重測三個案例，答案穩定。

- **判準只用它的來源案例驗證，等於沒驗證**（#407 R26v，自答 c29 的 requirements 那題時第三次用同一個方法找到洞）：R26t 的新判準（「一方的值讓另一方**對結果**無關」）**沒說是哪一欄的結果**。這張表有**兩個**結果欄（留／移出），而「CI 恢復 × hooksPath」正好在中間——**「移出」欄一致、「留」欄不一致**。讀成「任一欄無關即可合併」就會合併掉一個有差異的格，**而那正是 R26q 拆掉的那個合併當初的樣子**（它是因為「移出」欄看起來一致而被合併的）。補上限定：**每一個結果欄都要無關**。
  **把方法本身寫進規則第 3 題**：R26t 與 R26v 是同一個方法找到的兩個洞——**拿判準去測一個它沒提到的案例**。判準是從案例抽出來的，所以它在那個案例上必然成立；**驗證它需要一個它沒見過的輸入**。這與負控的邏輯相同（一個從沒紅過的檢查與不存在的檢查長得一樣），只是對象從程式碼換成了判準。

- **斷言存在，但它守的不是被守的那個東西**（#407 R26u，c29 的 DA 席指名）：R26s 把註解改成斷言，而那個斷言測的是**它自己寫的** `re.match(r'^gpgsig', …)`，真偵測式用的卻是 shell 的 `grep -q '^gpgsig'`——**兩份獨立的 pattern**。有人把偵測式改成 `^gpgsig ` 時，fixture 那格**照樣綠**。這正是本 repo 反覆記過的「一份規格的兩個副本必然分岔」。
  改為從**本檔原始碼抽出偵測式實際用的 regex** 再跑 fixture，pattern 只有一份。實測改壞偵測式 → **rc=1 且具名**（「偵測式的 pattern 只命中 1／2——SHA-256 repo 會被漏掉」），而那是上一版做不到的。
  同輪確認 c29 的兩條 finding 都已修：HIGH（「因果隔離」的兩種讀法，且 requirements 席指出其中一種**與直覺符號相反**）→ R26t 換成「一方的值讓另一方對結果無關」；MEDIUM（`^gpgsig` 只有陳述沒有展示）→ R26s。

- **「因果隔離」有兩種讀法，而它們給出不同答案**（#407 R26t，自答 c28 的 requirements 那題時量到）：R26r 把個案裁決升成判準時寫「兩維度之間有因果隔離就可合併」——**那個詞可以讀成兩件事**：
  · **A**：兩維度**彼此**互不影響
  · **B**：一維度的值讓另一維度**對結果**無關

  `--no-verify` 案例**同時滿足 A 與 B**，所以判準寫下時看不出差異。拿它測第三個案例（**push 方式 × CI 狀態**，判準沒提到的）就分岔了：兩者互不影響（A 成立）但**都影響結果**（B 不成立）——用 A 會把它誤判成可合併，而合併會丟資訊。
  改寫成表格形式，第一欄（A）三個案例**全是「是」**，證明它區分不了；判準取第二欄（B）：**合併是在主張「這一欄在這些列裡不影響結果」，那是需要理由的斷言，不是省略**。

- **註解不會在它變假時發出聲音**（#407 R26s，c28 的 DA 席指名）：R26r 把「`^gpgsig` 是前綴，別改成加空格」寫成**註解**並註明「自答時順帶驗到」——但**驗證沒有留在檔案裡**。改成出貨的斷言。
  **而寫那個斷言時當場踩到更難的一層**：第一版用 `printf … | grep -c`，而 `\n` 的展開取決於**轉義層數**——出貨腳本裡碰巧展成兩行（印 2／1，**通過**），我的獨立驗證腳本用了不同轉義卻得到 **1／1**。**斷言通過，但通過的理由不是我寫的理由**——比「斷言為假」更難發現，因為輸出正確。改用 Python 的 `re`（沒有轉義層），出貨版與獨立驗證現在給同一個答案。
  順帶量到一個讓這個斷言更必要的事實：**「加空格」那個修正在本 repo（SHA-1）仍 work**——`gpgsig` 後就是空格，所以任何本地測試都抓不到它，**它只在 SHA-256 repo 失效**。這個斷言是那個情境的唯一守衛。

- **兩種合併的差別是因果隔離**（#407 R26r，自答 c27 的兩題時量到）：R26q 拆掉了一個合併、保留了另一個，而**判準先前只寫在個案裡**。現在寫成可套用的：
  · `--no-verify` × hooksPath → **可合併**：前者決定 hook **跑不跑**、後者決定 hook **檔案在哪**，而不跑時位置無關——**有因果隔離**。
  · 「CI 恢復」× hooksPath → **不可合併**：兩個獨立的自由度（外部帳務事件 vs 我的 merge 動作），**沒有隔離**，合併就是偷渡耦合。
- **`^gpgsig` 是前綴，所以 `gpgsig-sha256` 也被抓到**（#407 R26r）：那不是巧合而是 grep 的自然行為，但寫進註解——**以免日後有人「修正」成 `^gpgsig `（加空格）而漏掉 SHA-256 repo**。

- **「任一」合併偷渡了一個沒有依據的耦合——同型第四次**（#407 R26q，c26 的 DA 席指名）：2×2×2 表在「CI 恢復」與「`--no-verify`」兩組列把 hooksPath 寫成「任一」，那**偷渡了「CI 恢復與 merge 同步發生」**。兩者邏輯上互不蘊含——**CI 恢復是外部帳務事件，merge 是我的動作**。
  拆開後浮出**兩個被合併掩蓋的格**：CI 恢復 ＋ 未 merge 時，**留在 pre-push 是零執行而移出是執行**——那時「移出」不只等價，是**嚴格更好**；`--no-verify` ＋ CI 恢復時，**只有移出才有執行**。同輪修掉一句無條件斷言（「在 merge 之前，留與不留沒有差別」缺 CI 條件，與新表那格矛盾）。
  **`--no-verify` 那兩列仍合併**——它繞過 hook，所以 hooksPath 不影響結果。**那是有理由的合併，不是「任一」的省略。**
  **這是同型第四次，且發生在我剛寫下自我檢驗法的同一個 hunk**（「有沒有一個條件會讓某一列的答案翻轉——若有，那是維度不是註腳」）。
- **無 signed commit 時整段靜默跳過**（#407 R26q，c26 的 logic 席）：`if signed:` 沒有 `else`，於是「這個形狀沒被測」與「測過且乾淨」在輸出上長得一樣——**而那正是 R26k 的修法要驗的形狀**。淺 clone（CI 常見的 `fetch-depth: 1`）也會走到這裡。補上明說未測的分支。
- **`strings` 的「當次回傳八個」只有結論沒有輸出**（#407 R26q，c26 的 logic 席）：補上八行實際輸出與 **git 版號**——而寫版號時我先填了一個**猜的**（`2.51.2`），實測是 **`git version 2.55.0`**，當場改掉。版號寫出來是因為別的 git build 可能不同，那時這張表要**重新導出而不是照抄**。

- **窮舉第四維時，找到的是第三個維度少了一個值**（#407 R26p，自答 c26 的 DA 那題）：DA 問「2×2×2 是否還缺第四維」——窮舉後答案是**沒有**（push 目標只有一個 remote；hook 檔的執行權限 git 不要求，且實測已是 `-rwxr-xr-x`）。但過程中找到更實際的東西：**`hooksPath` 我只列了兩個值，漏了第三個——「未設定」**。
  那是**別人 clone 這個 repo 後的預設狀態**：`core.hooksPath` 是 `.git/config` 的 **local** 設定，**不隨 clone 傳遞**。所以任何新 clone 的人，pre-push **完全不跑**——與 `--no-verify` 同效，**但不需要任何人主動繞過**。這是現行狀態下**最常見的零執行路徑**，而我的表把它歸在「指向主 repo」那格底下（那格至少 hook 檔存在）。
  **問「有沒有新維度」時，順手問「既有維度的值列全了嗎」**——這次的答案在後者。

- **偵測式抓到了它自己**（#407 R26o，自答 c26 的 logic 那題時撞到）：R26k 加的 signed-commit 偵測式寫 `git cat-file -p $h | head -6 | grep -q gpgsig`，兩個錯——(a) header 只有 4–5 行，`head -6` 會**越過空行進入 message**；(b) `grep -q` **不錨行首**，message 裡提到那個字就命中。於是它抓到 **R26l 那個 commit**（標題正是「漏了 `gpgsig-sha256`」）——**我寫的那句話讓偵測式抓到了它自己**，而那個 commit 根本沒簽名。
  正解：只看 header（`sed '/^$/q'`）＋ 錨定行首（`^gpgsig`）。修好後正確抓回 `32ebc301`（第 5 行確實是 `gpgsig`）。
- **`mergetag` 用構造 fixture 出貨**（#407 R26o）：本 repo 無實例，而 git 合併 signed tag 時會把**整個 tag 物件**內嵌成續行（含 `type`／`tag`／`tagger` 這些看起來像欄位名的行）。舊抽取式對它抽出 **7 個未判定欄位**，濾掉續行後是 0。
  同輪驗完 logic 那題的另兩點：**沒有 signed commit 的 repo** 整段跳過不誤報；`strings` 那條指令重跑仍回 **8** 個。

- **同型第三次：漏掉的維度就寫在同一份文件上方**（#407 R26n，c24 的 DA 席指名）：R26j／R26m 的表列了 push 方式 × CI 狀態，而**第三個維度是 `core.hooksPath` 指不指向本樹**。實測本 worktree 的 hooksPath 指向主 repo，**那份對本輪守衛命中 0**（本 worktree 的那份是 3）——**在 merge 之前，留與不留沒有差別**。表擴成 2×2×2（五列，部分格用「任一」合併）。
  「留著提供預設保護」只在「merge 後 ＋ CI 仍不跑」那一格成立。**而被忽略的前提就寫在同一份文件上方**（觸發點表第 1 格，我引用過它）。
- **把這個形狀寫進規則的第 3 題**（#407 R26n）：三次（R26f／R26m／R26n）都發生在**畫了一張表之後**——**畫表會讓人覺得已經窮舉，但表只窮舉了你想到的那些維度**；漏掉的維度不會留下空白，它會讓每一列**看起來都完整**。第 3 題原有「投影窄於命題」的立場，新增一節指出**維度就是投影方向**，並給可執行的做法：寫「所有／全部／整體」前先問「這張表的維度是我選的還是窮舉的」「有沒有一個條件會讓某一列的答案翻轉——若有，那是維度不是註腳」。
  **機械化評估過但不做**：查「表的列數 ＝ 各維度值數的乘積」會誤報（合併格是刻意的），而查「宣稱與表格反例衝突」需要理解表格語意。

- **把條件化後的 2 格說成 4 格——R26h 剛修過的同一個錯，三輪內第二次**（#407 R26m，c25 的 DA 席指名）：R26j 補上第四列修好了「壓成一維」，**然後在結論裡寫「macOS 恢復後，兩個選項在全部四種情境下等價」**。
  「macOS 恢復後」這個條件已經把 CI 維度釘死，只剩 push 方式一個自由維度＝**2 格**——說「四種」在**計數上就錯**；而照字面讀，同一份文件上兩段自己承認的 Row 1（正常 push × 不跑 ＝ 執行 vs 零執行）**直接反證它**。改成「在兩種 push 方式下都等價」。
  **值得記的是位置**：R26h 修的正是「把條件限定的結論推廣到全部情境」，而這次同型錯誤**發生在修完它的同一段文字裡**。

- **白名單是憑印象列的，漏了 `gpgsig-sha256`**（#407 R26l，c25 的 logic 席指名）：R26i 的 `KNOWN_NOT_REVIEW` 有七個欄位，而 SHA-256 物件格式的 repo 用 `gpgsig-sha256` 簽署——**那個名字不在清單裡**，於是那種 repo 的 signed commit 會被判成「未判定過的欄位」。實測 git binary 的字串常數確實有它。
  修法不只是補一個字：**把窮舉方法寫進註解**——`strings $(command -v git) | grep -oE '^(tree|parent|author|committer|gpgsig[a-z0-9-]*|mergetag|encoding)$' | sort -u` 回**八個**，白名單就是那八個，**零差集**（同輪驗過）。下次不必猜。
  同輪：兩個 lens 獨立指出續行問題（**R26k 已修**）——一席 MEDIUM、一席 CRITICAL，措辭不同但指的是同一件事。

- **抽取式對多行 header 的續行取錯東西——而 HEAD 剛好沒簽名，所以本機全綠**（#407 R26k，自答 c25 的 logic 那題時量到）：R26i 把判準從黑名單改成白名單（「未判定過的欄位就紅」），方向對——**但抽取式本身錯了**。commit header 的多行值以**空格續行**（RFC 式折疊），而 `gpgsig` 的 PGP 簽章正是那樣。上一版對每一行取 `split()[0]`，於是 signed commit 抽出 **19 個「欄位」**，其中 15 個是 base64 片段（實測 `32ebc301`）。
  **HEAD 剛好不是 signed commit，所以它跑起來全綠**——這個守衛在有 GPG 的環境（那是常態）會炸。修法是濾掉前導空格的續行，並**不只驗 HEAD**：順帶對本 repo 第一個 signed commit 跑同一個抽取式，**兩種形狀都要對，才叫這個檢查有意義**。舊抽取式對它抽出 14 個未判定欄位（正確會紅）。

- **三列表把 2×2 的情境空間壓成一維，而缺的那列正是決定的關鍵**（#407 R26j，自己窮舉 c24 的 DA 那題時找到）：R26h 的表列了「正常 push／`--no-verify`／CI 恢復後」三列，但情境空間其實是 **push 方式 × CI 狀態**的 2×2。缺的是「**`--no-verify` ＋ macOS 恢復**」。
  補上後看得見一件三列版看不到的事：**macOS 恢復後（下半兩列），兩個選項在兩種 push 方式下都等價**——那時「移出」是**純效益**（pre-push 從 59 秒降到 7 秒，而 7 秒的 hook 沒人想繞過）。三列版把「CI 恢復」寫成單一列，**掩蓋了那個條件對兩個維度同時起作用**。
  現況的判斷不變（留著提供預設保護），待解的也不變（`--no-verify` ＋ macOS 不跑 ＝ 兩者都歸零）。

- **同一個坑的第三次：清單只列英文單字，而欄位名裡有縮寫**（#407 R26i，自答 c24 的 logic 那題時量到）：R26g 把 check ② 從「掃 placeholder 縮寫找英文單字」（結構上不可能命中）改成「問 commit 物件的欄位名」——**而欄位名裡也有縮寫**。實測三種 commit 形狀：merge commit 不影響（去重後仍四個欄位），**signed commit 多一個 `gpgsig`**，而 `REVIEW_ISH` 認不出它。
  **但 `gpgsig` 不算，理由要寫清楚**：它證明**簽署**（這是誰寫的），不證明**審查**（有人檢查過內容）——兩者的差別正是第 ② 列的主題。所以它列進 `KNOWN_NOT_REVIEW` 而非 `REVIEW_ISH`：**列進去是為了讓「我看過它並判定它不算」這件事可查**，不是靠清單漏掉它來蒙混。
  更根本的修法：**任何未判定過的欄位都會紅**，不只是命中 `REVIEW_ISH` 的。實測 `reviewed-by` 這種欄位正確變紅。

- **修正一個過寬的斷言時，用了另一個過寬的斷言**（#407 R26h，c22 的 DA 席指名）：R26f 為了修掉「已權衡完畢」這個過度宣稱，寫下「兩個選項的差別只是摩擦力，**不是有執行 vs 零執行**」。**那句話只在 `--no-verify` 那一列成立**——我的表只列了那一欄，結論卻推廣到全部情境。
  補上第三種（也是最常見的）情境後，真相反過來：**正常 `git push` 時，留在 pre-push 會執行，移出則零執行**（macOS 不跑）——兩者的差別**正是**「有執行 vs 零執行」。R26f 順手否定掉了留著的唯一站得住腳的理由。表格改成三列（正常 push／`--no-verify`／CI 恢復後），並明說**仍然待解的是另一半**：`--no-verify` 那條路上兩者都歸零，而 59 秒的 pre-push 正是讓人想按那個開關的原因。
- **「實測 403」沒附驗證痕跡**（#407 R26h，同輪）：同一個 commit 對兩個「實測」宣稱用了不一致的舉證標準——`measured-claims-audit.py` 的修法寫出了兩個方向的驗證步驟，而 branch protection 那句只有結論。補上可重跑指令與當次輸出（重跑核對一致）。

- **把「寫死」換成「查詢」不等於變成可否證**（#407 R26g，自答 c23 的 logic 那題時量到）：判準表第 ② 列走過三版，前兩版都不可否證——R26b 寫死 `✓`（字串常數）；R26f 改成掃 `git log --help` 的 placeholder 找 `review` 字樣，而 **placeholder 是 `%an`／`%ct` 這種縮寫，結構上不可能含那個英文字**（實測 26 個 placeholder，全是單字母縮寫）。
  **那個查詢問的東西必須有可能命中。** 改問 commit **物件本身**的欄位名（`git cat-file -p`）：`tree`／`parent`／`author`／`committer`——那是真的單字，review 類字樣有可能出現。模擬驗證：欄位加一個 `reviewer` 即正確變紅。

- **裁決被寫得像已權衡完畢，而兩個選項其實都可能零執行**（#407 R26f，c22 的 DA 席指名）：R26c 的裁決是「不把 52 秒的 `marker-parity-mutations.py` 移出 pre-push，因為它的 CI 覆蓋目前不跑」。DA 指出那個二分法是假的——**留在 pre-push 在 `--no-verify` 下同樣是零執行**，兩個選項的差別只是摩擦力，不是「有執行 vs 零執行」。
  補齊三件事實：(a) 它**不能**掛在會跑的 ubuntu workflow 上，因為要真 `akashic` binary 當 oracle（需 `swift build`）；(b) 與 `--no-verify` 無關的遠端強制點**結構上不可用**——實測 `gh api …/branches/main/protection` 回 **403 Upgrade to GitHub Pro or make this repository public**；(c) 所以這是**待解**，不是已權衡完畢。兩條出路都寫下來且都未做。
- **check ② 無條件印 `✓`**（#407 R26f，同輪）：R26e 把 ①③④ 改成真的斷言，而 ② 仍是寫死的字串——「git 沒有 review 欄位」由腳本自己選的 `--format` 保證，不可能觀察到為假。改成真的問 git：列出 `git log` 支援的所有 placeholder 掃 review 類字樣，並讀 HEAD 的 trailer。若 git 日後加了那種欄位，這一列會紅。

- **剛出貨的守衛只印不驗——rc 恆為 0**（#407 R26e，c22 的 logic 那題）：R26b 出貨的 `measured-claims-audit.py` 四列全是 `print`，**零個斷言**，無論宣稱成不成立都 `exit 0`。**印出 `✗` 而 rc=0，與沒有這支腳本對 CI 是同一件事**——而「驗收套件對它宣稱要檢查的東西是盲的」正是本 issue 最早記下的失敗之一（規則檔失敗表裡就有那一列）。
  改為每列走 `check()` 收集失敗，結尾 `sys.exit(1)`。兩個方向驗過：把一個 `warn_case` 改成 `case` → **rc=1 且具名「行 209 是 case，不是 warn_case」**；在 workflow 多加一行 block scalar → rc=0（恆等式仍成立，不誤報）。

- **回復路徑寫得像兩者共同足夠，實際只有一個帶內容**（#407 R26d，c21 四條全成立）：
  · **`git log --oneline` 只給 hash 與標題，回復不了說明性散文**。實測六個子事件在 `CHANGELOG.md` 的命中數為 9／4／2／**0**／2／2——**「`case` 不能綁」那次是 0**，它只存在於 commit subject 與第 2 題的對照表。改成：**CHANGELOG 是主要來源，git log 只是索引**。
  · **表格續行語法錯了**：三行以兩空格縮排接在 `|` 結尾的列之後，GFM 會跳出表格。改成表格後的獨立引用段落。
  · **舊版的「兩層」區分被合併而未說明**：新的單一形狀是刻意的概括（兩層都是「查詢回答的不是這句話」，差別只在查詢是在**支撐**還是在**檢查**斷言）。明寫「這是取代不是遺漏」。
  · **第三列的行號沒有指向可重跑的東西**——R26b 已把它出貨為 `measured-claims-audit.py`，表格現在指向它。
- **那張表的第 ④ 列當場過期，而守衛抓到了**（#407 R26d）：R26b 新增一個 CI 步驟後，`run:` 的統計從 19／13 變成 **20／14**，`measured-claims-audit.py` 立刻報出差異。**正解不是更新數字，是不要寫死**——該列與腳本都改成驗**恆等式**（總數 ＝ 單行 ＋ block），並在表裡寫明「這一列的正解是每次現查」。

- **判準表自己的四列出貨成第 11 支守衛**（#407 R26b）：那張表的主題是「一個真的查詢，被用來支撐一個那個查詢沒問的性質」，而**它自己的四列也是四個可否證的宣稱**。逐列現查後把腳本出貨為 `plugin/tests/measured-claims-audit.py`，四列全部成立。
  **第三列刻意不計數**：前三次量它時用了三種計數方式（`grep -c`、全格 `re.findall`、逐格解析），得到**三個不同的答案**（R25i）。現在直接列出行號與函式名（209／246／315，全是 `warn_case`）——**計數是把多個事實壓成一個數字，而壓縮的方式正是出錯的地方；列舉沒有壓縮**。
  接上時 `trigger-coverage.py` **立刻抓到新守衛未接線**（「`measured-claims-audit.py` 不在 pre-push 裡」）——它的核心職責在這裡當場生效。三個觸發點都已接上，零缺口。

- **停止在規則檔裡累積逐次敘事**（#407 R26）：這條連鎖十次全部發生在「描述前一輪錯誤的那段文字」裡，而每次修正都要寫新文字——**只要還在散文裡累積敘事，就還有出錯空間**。R25i 剛證明「再小心一點」不管用（判準表自己的驗證步驟就犯了同一個錯）。
  結構性的收法：失敗表的最後兩列（共 **882 字元**的逐次脈絡）收斂成**一列**——形狀 ＋ 判準所在（第 2 題的對照表）＋ **一條 git 查詢**（`git log --all --grep='#407 R2[1-5]' --oneline`，實測命中 **31** 個 commit）。逐次經過留在 git history 與本檔，**規則檔不重述**。
  **這正是規則檔第 112 行記過的錯**（「就地重述讀不到的規範」）——而我在同一份檔案裡累積了十次的完整脈絡。規則檔 248 → 246 行，那兩列 882 → 一列。

- **第十次：推翻一個沒查的數字時，給了另一個沒查的數字**（#407 R25i，自己現查時撞到）：把九次的共同形狀寫成第 2 題的可執行判準（一張四列的對照表：**一個真的查詢，被用來支撐一個那個查詢沒問的性質**），然後**逐列現查**——第三列一度判成「不成立」，因為驗證腳本數的是**所有** `case`＋`warn_case`，而該列說的是 `warn_case`。改用逐格解析，得到**第三個不同的答案**。三種量測互相矛盾時，直接**列出那三格**：行 209／246／315，**全是 `warn_case`**。
  於是查出更深的一層：**R25d 那次「查核本身用錯量測」的更正，本身也是錯的**——它寫「真正用它當 expect 的只有 1 格」，而 `git show 3eda486^` 顯示當時就是 **3 格**。`grep -c` 的 3 碰巧等於格數，而我推翻它時給了一個沒查的 1。
  兩處都已更正，並在判準表底下加一句留著這次：**寫下判準不會讓你免疫，只會讓你下次認得出來**——同一個形狀出現在**說明它的那段文字的驗證步驟裡**。

- **第九次：用一個真的查詢，支撐一個那個查詢沒問的性質**（#407 R25h，c20 的 DA 席指名——它**猜對了**該查哪裡）：R25g 列出六個 hash 並稱它們「六個都是**更正** commit」。實測 `git show --numstat`：`41bd3d8`／`848939a`／`3eda486` **刪除行數為 0**（純新增），它們分別是**引入**（`13+6+1=20` 就寫在 `41bd3d8` 裡）與**記錄**，不是更正。
  我 grep 的是「提到該輪編號的 commit」，而那可能是引入、記錄或修正三者之一——**標籤沒被查核**，與第八次同型。
  改成只保留**機械查得出時序**的三對（引入 → 修正）：`41bd3d8 → 9eb9737`（Δ1628s）、`848939a → f5a3dc9`（Δ724s）、`08c15b0 → c392302`（Δ567s）。其餘三次查不出——它們的引入與修正落在同一個 commit 裡。**寫出「查不出」而不是把六個都算進去。**
  過程中驗證迴圈自己壞了一次（`set -- $P` 在管線裡失效，`✓` 是空比較的假結果），已用 python 重驗——**不能用一個壞掉的驗證來確認修正**。

- **第八次：用「也就是說」把時序擴張成認知宣稱**（#407 R25g，c19 的 DA ＋ requirements 兩席同時指名）：R25e 把心理狀態斷言換成「都在該段話 commit 之後」——那部分可查核。但緊接著寫「**也就是說每一次它都通過了作者當下的檢查才進版控**」。
  **git 只證立時序**：它證立不了「有一道檢查」，更證立不了「那道檢查通過了」。而它與那一列要講的事**自相矛盾**——若真通過了檢查，六次連鎖就不該發生。能誠實說的只有**commit 當下沒有被抓到**，而那甚至是「通過了檢查」的否定證據。
  同輪修另兩條：(a) 引用的指令 `git log --grep=R21d/R22b/…` 是**單一字串**（斜線不是 OR），照抄跑出來**命中 0**——改成多個 `--grep`（OR），實測命中 6；(b) 「六個 commit 各有 hash 與時間戳」是套套邏輯且未附實際值——改為列出 `1b723e5`／`59ee59c`／`41bd3d8`／`848939a`／`08c15b0`／`3eda486`。

- **第七次：這一輪改用另一種修法——把斷言換成可查核的形式**（#407 R25e，c18 的 DA 席指名）：R25c 那一列的**結尾金句**是「六次全部由跨模型審查抓出——**作者自審每一輪都認為那段話已經夠精確**」。後半句對**心理狀態**下斷言，無從查核；我沒有自審記錄，那是推論。**而它偏偏寫在描述前六次錯誤的那一列裡**。
  改成 git 查得到的事實：六次全部由跨模型審查抓出，且**都在該段話 commit 之後**——**能機械查出時序的有三對**：`41bd3d8 → 9eb9737`、`848939a → f5a3dc9`、`08c15b0 → c392302`；其餘三次的引入與修正落在同一個 commit 裡，查不出。**git 只證立時序**，證立不了「有一道檢查」或「那道檢查通過了」；能誠實說的只有**commit 當下沒有被抓到**。
  同輪修 DA 的第二條（LOW）：「R24f 的原文在本檔上方」沒給行號，而同段落緊鄰的兩處都給了可重跑的查核。補上 `grep -n` 與行號（**581** vs 本行 598）。
  **前六次都是用「再寫一句更小心的話」來修**，於是每次都留下一句新的未經查核的話。這一輪改成**把斷言換成可查核的形式**，兩處都做到了，而且新句本身也被查過（六個 commit 的 hash／時間戳、兩個行號）。
  **但「這樣就斷開了連鎖」是一句要靠下一輪才能驗證的話**（#407 R25f，自己掃出來的）——所以這裡不寫它。可以寫的只有已經發生的：這一輪的修法與前六次不同，且它的產物帶著自己的證據。

- **更正本身又只寫結論不寫查核——同型第六次**（#407 R25c，c17 的 DA 席指名）：R25b 修正「兩種都有負控背書」時，寫下「`rule-coverage.sh` **不讀** `Sources/`」而**沒有給查核步驟**。那句話**為真**（實測 `grep -c 'Sources' plugin/tests/rule-coverage.sh` → **0**；它讀的是 `"$RULES"/*.md` 與 `"$SKILLS"/*/`），但結論與依據分離正是這條 issue 的主題。量測已補進註解。
  DA 同時指出第二個較弱的斷言（「R24f 只需要一個真實的誤殺例子就成立」）也沒有依據——補上：R24f 的裁決結構是**代價比較**（誤殺傷害目標使用者 vs 漏放的真實實例為 0），不是例子計數，所以一個成立的例子就讓左側非空、比較即可進行。
- **把連鎖形狀寫進規則自己的失敗表**（#407 R25c）：`assertions-must-be-measured.md` 的「這份文件犯過的錯」已有 13 列，最後一列（「修掉假話時產生新的假話」）是**單次**的雛形。新增一列記**連續六輪**：「收窄是根治」→「攤開表讓誤宣告可見」→「19 行單行 `run:`」（`13+6+1=20≠19`）→「`case` 不能綁」→「兩種都有負控背書」→「更正本身不寫查核」。**全部不是程式碼錯誤，全部是描述超出證據**；六次全部由跨模型審查抓出，且**都在該段話 commit 之後**——每一次它都通過了作者當下的檢查才進版控（git 可查：六個 `#407 R…` 更正 commit 各對應一段先前已 commit 的文字）。

- **論證裡混了一個稻草人**（#407 R25，c15 的 DA 席指名）：R24f 的 revert 註解列出「三種宣告為真、會被誤殺的寫法」來證成那次撤銷，而第一個（`D=$(dirname "$0")/../rul` ＋ `D="${D}es"`，把目錄名從中間切開再拼接）**全 repo 搜不到任何守衛用這種寫法**（實測 0 命中）——它是為了「無論字面比對多寬鬆都抓不到」而構造的。另兩個各有出貨的負控背書。刪掉那一個：**三個例證裡混一個未經檢驗的，會讓整段論證打折，而這段論證正是用來證成一次 revert 的**。
- **兩種證據狀態保留各自的文字**（#407 R25，c15 的 logic 席指名）：R24f 退回兩級時把「`seg` 一次都沒出現」與「`seg` 出現但不在路徑脈絡」併成同一則訊息，於是**前者這個強得多的編造訊號對讀輸出的人消失了**。保留區別但**不重新分層**——分層會把誤殺帶回來（R24f 的裁決），保留文字只是把已經算出來的訊號強度說出來。兩種各有負控。
  c15 另兩條不動：完全編造的宣告只警告是 R24f 的**已知且刻意接受的裁決**（reviewer 自己註明「explicitly and knowingly accepts this trade-off」）；不對稱宣稱不夠精確已由 R24i 修正（reviewer 審的是它 commit 之前的版本）。

- **`warn_case` 的綁定在多檔 edits 下退化成聯集**（#407 R24h，c14 的 requirements 席指名一個「休眠的角」）：R24e 的綁定是「警告行含 `expect_substr` **且**含某個被 edit 的檔名」。若 `edits` 有兩個 key，那個「某個」變成**聯集**——A 的警告消失而 B 恰好有一條文字相符的既有警告時，這一格仍會綠。目前六格都是單檔（量過），但函式本身沒有攔它。加一道 `len(edits) != 1` 即 abort，訊息指出出路（拆成兩格，或改寫綁定）。實測正確攔下。
  同輪確認 c14 的另一條（`mentioned` 用裸子串讓假宣告落進 tier 2）**已因 R24f 撤銷三級化而不適用**——`mentioned` 變數在現行版本裡命中數為 0。

- **撤銷 R24d 的三級化：判準抓不到它要抓的性質**（#407 R24f，自答 c14 的 logic 那題時量到）：R24d 依 c13 的 CRITICAL 把「seg 連子串都沒出現」升為 fail，理由是「那不是判不出，是可證偽的假陳述」。**那個理由對，但判準抓不到它**——實測三種**宣告為真**的寫法都會被誤殺：字串拼接組出目錄名、**純 glob 從不寫目錄名**、走上層目錄但不點名子目錄。
  **第二個正是宣告機制存在的理由**：宣告是為了補「守衛用 glob 組路徑、basename 不逐字出現」的漏。一個連目錄名都不寫的守衛是最需要宣告的那種，卻被判成假陳述。
  兩個 reviewer 的論點都對（編造的宣告不該綠、真宣告不該被誤殺），意味著這個檢查**在任何嚴格度下都會錯一個方向**——選哪個方向是**裁決**：誤殺的代價是擋住宣告機制的**目標使用者**；漏放的代價是一條假陳述留在 codebase，而真實實例**為零**（R23e 量過：真實宣告 1 條、編造的 0 條）。**選擇不誤殺目標使用者**，並把它寫成已知且刻意接受的限制。負控加一格釘住「誤殺不得回來」（守衛用純 glob 讀宣告的目錄），23/23。

- **`warn_case` 的警告未綁定到被 mutate 的守衛**（#407 R24e，c13 的最後一條）：R24b 補了 rc 與鑑別力兩段判準，但仍只問「輸出裡有沒有 `expect_substr`」——那與**哪一個守衛觸發的**無關。若某個 mutation 不再觸發警告，而**別的**守衛在未 mutate 的狀態下剛好產生匹配的警告，那一格仍會綠。**這不是假想**：警告訊息的模板對每個守衛都一樣（同目錄那條的尾巴「那正是它自己所在的目錄」逐字相同）。
  改為從 `edits` 的 key 推出被 mutate 的檔名，要求警告行**同時**含該檔名與 `expect_substr`。以一個刻意錯配的探針驗證（mutate A 使其不產生警告、讓警告由 B 產生）：新判準正確變紅。22/22。

- **R24 一律降為 warning 太粗——三級不是兩級**（#407 R24d，c13 的 CRITICAL）：R24c 的盤點說「痕跡檢查是啟發式，兩頭都不準」，那對**有提到**的情形成立（散文巧合／裸目錄名各有反例）。但 reviewer 指出**連子串都沒有**時它是**確定的**：一條宣告說守衛讀某個目錄，而那個目錄名在整個檔案裡一次都沒出現過——那不是「判不出」，是**可證偽的假陳述**，而它現在只警告、exit 0。
  改為三級：**連子串都沒有 → fail**（確定）｜**有子串、非路徑脈絡 → warning**（判不出）｜**路徑脈絡 → 過**。三種情形逐一驗過。負控相應重排（兩格回到 `case`、兩格維持 `warn_case`）。
- **R23e 的量測自己算術錯了，而它正是用來替 R24 辯護的實證依據**（#407 R24d，DA 席指名，三點全部成立）：
  · `13 + 6 + 1 = 20`，而總數是 **19**
  · 「19 行**單行** `run:`」——19 是**總數**，單行只有 **13**
  · 13 行裡有 2 行是 `swift build`（子命令＋旗標），真正的 `<直譯器> <腳本>` 只有 **10**

  正確的數字：19 行 `run:` ＝ 13 行單行（10 直譯器＋腳本、2 `swift build`、1 `--version`）＋ 6 行 block scalar。**一段以「我量過了」為賣點的文字，它的算術沒被檢查過**——`13+6+1=20` 用眼睛就看得出來。

- **兩個出口的界線是「可判定性」，不是嚴重度**（#407 R24c，自答 c13 的 logic 那題時量到並固化）：逐條盤點 `fails` 與 `warnings` 的內容——
  · **fails（6 條）** 全是機械可判定的事實：宣告解析不到、第一段是萬用字元、宣告行數、命中全部，以及**兩項核心職責**（改 X 時讀 X 的守衛不在任何 CI 跑、守衛不在 pre-push 裡）。
  · **warnings（2 條）** 全是啟發式判斷：同目錄（可能多餘也可能必要）、痕跡（字串比對判不出「在不在讀」）。
  所以 R24 的降級**沒有讓任何真缺陷變成綠**——核心職責仍在 fail 側。降級的不是嚴重度，是**我們有沒有能力判定**。這段界線寫進檔頭，因為它是下一個人最容易誤解的地方（「降為 warning」聽起來像放寬標準，實際上是承認判不出）。

- **`warn_case` 比 `case` 少了兩段判準**（#407 R24b，自答 c13 的 requirements 那題時量到）：R24 新增的 `warn_case` 只檢查「警告出現」，而 `case` 有三段（rc≠0、指名、無 stray）。缺的兩段是：
  · **rc 必須是 0**——警告不改變 exit code，那正是「降為 warning」的意思。若某個注入意外觸發別的 fail，上一版仍會過。
  · **鑑別力**——不得有無關的警告，也不得有任何缺口（有缺口就不是純警告情境）。
  補齊後以一個刻意混合的探針驗證（宣告誤植 ＋ 從 pre-push 拿掉一支守衛）：新判準正確報 `rc=1 ← 警告不該改變 exit code` 並具名那條缺口。22/22。

- **兩個啟發式從 fail 降為 warning，並把「請人看一眼」與「這裡壞了」分成兩個出口**（#407 R24，c12 三個 lens 全回、四條全成立）：
  · **痕跡檢查走過三版近似，每一版兩頭都不對**——子串（`rulesets` 含 `rules`）、詞邊界（`# TODO: add more tests`）、路徑脈絡（**太鬆**：`unit tests/integration tests` 仍匹配；**太緊**：`find Sources -name` 真的讀卻不匹配）。最後兩個方向**本質上衝突**：放寬讓散文更容易矇混，收緊拒掉更多真實用法。字串脈絡判不出「這行在不在讀那個目錄」——那是靜態分析問題。而真實輸入集合是 **1 條宣告**（R23e 量過），編造的宣告零實例。**一個零實例、且已證明兩頭不準的檢查不該 fail-closed**。
  · **同目錄拒絕把「不必要」與「假的」混為一談**：`GUARDS` 只枚舉 `.sh`／`.py`，所以同目錄的**資料檔**（golden 快照、oracle 表）不在啟發式視野裡；若守衛又以 runtime 組路徑讀它，那條同目錄宣告是**真的且必要**的。R23c 卻讓它與編造的宣告拿到同一種嚴重度、同一則訊息。
  · **`||` 的免責聲明改為逐筆具名**（DA 席的 cry-wolf 論證）：上一版印一則不指名的旁白，而主判定訊息在「真的是例外路徑」與「skip-flag 幾乎必跑」兩種情況下**完全相同**。人看過幾次假警報後會對所有帶 ℹ 的判定一起打折扣——包括真正的缺口。免責聲明要能對上號才抵銷得了保守的代價。
  負控相應分成兩種判準（`case` 斷言缺口、`warn_case` 斷言警告）——**把 warning 當 fail 測，會逼人把啟發式維持在 fail-closed，而那正是本輪判定不該做的事**。22/22。

- **量了真實輸入集合，發現多數分支從沒被走過**（#407 R23e，自答 c12 的 DA 那題時量到）：本 repo 三個 workflow 的 19 行單行 `run:`，形狀只有兩類——**13 行**是 `<直譯器> <腳本>`、**6 行**是 `run: |`、**1 行**是 `swift --version`。
  也就是說 R21c–R23d 為 `||`／管線／`FOO=1 bash`／`cat X | bash`／同一支呼叫兩次／`grep`・`shellcheck`・`chmod` 寫的分支，**在真實輸入上一次都沒走過**——它們是為跨模型審查舉出的假想形式寫的。唯一在真實集合裡被修正的是 `--version`（R23b）。
  **不刪**（workflow 會改，而守衛的價值正是改動時仍正確），但寫進檔頭，讓下一個維護者知道**哪些路徑從未被真實輸入走過**——那些路徑的正確性**只由負控保證，沒有生產環境的佐證**。
  同輪量噪音率（DA 那題的直接答案）：實際執行時只有 **1 行 ℹ**（block scalar 的彙總），**`||` 揭露 0 次**——目前不喊狼。

- **`||` 有兩種讀法，而我的負控斷言了錯的那一種**（#407 R23d，c11 的 logic 席指名）：
  | 慣用法 | 例 | RHS 何時跑 |
  |---|---|---|
  | error-fallback | `main \|\| handle_failure` | 只在失敗時 |
  | **skip-flag** | `[ -f .done ] \|\| bash setup.sh` | **正常路徑上每次都跑** |

  R23 把兩者都當成例外路徑。而 reviewer 指出**負控自己證明了這件事**：那格用 `test -f /nonexistent \|\| bash <守衛>`，LHS **永遠失敗**、守衛**每次都跑**，我卻斷言「守衛應該報它沒被執行」。實測確認（`bash -c 'test -f /nonexistent || echo RHS'` 印出 RHS）。
  `||` 的語意靜態判不出，所以**不假裝判得出來**：維持保守不計入覆蓋（寧可假紅不可假綠，與本檔一貫立場一致），但訊息改為說明**它可能是假警報**並給出路（改寫成 `&&`／分行／在 workflow 註明）。那格負控保留，改為斷言那段說明出現。
- **詞邊界擋得住巧合子串，擋不住散文**（#407 R23d，requirements 席指名）：`# TODO: add more tests` 裡的 `tests` 是完整的詞，於是一條編造的宣告被算成有痕跡。而 R22e 的 walk-back 讓這更容易發生——它退到的往往是 `tests`／`docs`／`scripts` 這種散文裡很常見的短詞。痕跡檢查加上**路徑脈絡**要求：前面是 `/`／引號／`$`／`=`，或後面接 `/`／引號。實測正確區分散文與真路徑。負控 21 → 22。

- **痕跡檢查對「指向自己所在目錄」的宣告沒有鑑別力**（#407 R23c，自答 c11 的 requirements 那題時量到）：痕跡檢查問「守衛提過這個目錄嗎」，而守衛提到**自己所在的目錄**是必然的——路徑字串出現在它自己的註解裡。實測 `seg='tests'` 對**每一個守衛**都命中，於是一條編造的 `reads plugin/tests/*.py` **完全通過**（rc=0）。
  加一道結構判準：**宣告指向守衛自己所在的目錄 ⇒ 它補不了任何漏**。宣告存在的理由是補啟發式的漏（守衛用 glob 組路徑、basename 不逐字出現），而同目錄的東西啟發式本來就看得到。兩個方向驗過：同目錄宣告被具名擋下、跨目錄的編造宣告仍走痕跡檢查。負控 20 → 21（並修掉一格因新檢查而不再外科手術的注入——教學範例那格改用重複的真宣告，只觸發 `n_decl>1`）。
- **同輪自答 c11 的 logic 那題：沒有誤記**。六種形式（`if…then`／子 shell／`&&…||` 混合／`||…&&` 混合／`for` 迴圈／背景 `&`）全部正確或**保守**——子 shell 與迴圈是漏報且都有揭露，`bash A || bash B && bash C` 正確算出 `{A, C}`（shell 語意 `(A||B)&&C`）。

- **「裸直譯器 ＝ stdin 執行」對 `bash --version` 是假的**（#407 R23b，DA 席那題的量測答案）：R22e 的判準是「引數裡有沒有非旗標的東西」，於是 `bash --version`／`python3 -V`／`swift --version` 這些 **CI 極常見的環境檢查**全部被當成 stdin 執行而印假警報。
  **修法不能是列舉旗標**——`--version`／`-V`／`--help`／`--check`… 列不完，那正是 R22d 剛從 `NON_EXEC` 拆掉的開放集合形狀。判準改為**位置**：裸直譯器只有在**管線下游**（前置分隔符是 `|`）時才是 stdin 執行——`cat d.sh | bash` 有來源，`bash --version` 沒有。十一種形式逐一驗過。負控 19 → 20。

- **`||` 的執行語意與 `&&`／`;`／`|` 不同——R22c 把它們同等對待是 regression**（#407 R23，c9 的 logic 席指名）：`bash A || bash B` 的 B **只在 A 失敗時跑**。R21c 之前 `||` 不在切分符裡，B 是**漏報**（安全方向，讓守衛紅）；R22c 加進去之後變成**誤記**——一個掛在 `||` 後面的守衛在正常（綠）的 CI 狀態下根本不執行，卻被算成有覆蓋。**方向從安全翻到不安全**，而那正是這支腳本的註解反覆強調要避免的。
  切段時改為記住每段前面的分隔符：`||` 後的段是**例外路徑**，不計入 `found`，另印一行揭露（既不是漏報也不是誤記，是「條件執行」）。八種形式逐一驗過。負控 18 → 19。
  c9 的其餘三條在回覆前已修：可見性層無作用（R22b 換成痕跡檢查）、`*/*.sh` 繞過結構判準（R22 收到「第一段必須是字面」）、`n_decl>1` 誤擋合法雙宣告（R22b 已裁決保留並寫明出路）。

- **兩個零驗證的洞 ＋ 一個巧合就能矇混的比對**（#407 R22e／R22f，c10 三個 lens 全回）：
  · **`cat X | bash` 零可見度**：直譯器單獨成段（引數裡沒有腳本）先前無條件靜默，而 `cat deploy.sh | bash` 是常見的 CI 部署慣用法、它**真的執行** deploy.sh。改為：直譯器單獨成段 ＝ 從 stdin 讀 ＝ 管線執行 → 揭露（不猜是哪一支，管線來源在別的段裡）。
  · **`Sources/*/*.swift` 完全不被驗**：它的 `dirname` 末段是 `*`，痕跡檢查整條跳過；而第一段字面 `Sources` 又讓結構判準放它過——**兩道檢查都不看它**。改為往前找第一個非萬用字元的段（`Sources/*/*.swift` → `Sources`）。
  · **痕跡檢查是子串比對**：`docs` 會因為原始碼裡有 `docstring` 算成有痕跡，`tests` 因為 `attests`／`protests`。改用詞邊界。端到端負控刻意構造：給一個不含 `rules` 的守衛同時注入一條編造宣告與一行含 `rulesets` 的註解——子串版放過、詞邊界版擋下。
  同輪 DA 席獨立確認 R22d 的 `NON_EXEC` 缺陷（它讀了 worktree 的現行版本佐證「作者自己在下一輪就承認並修掉了」）。負控 15 → 18。

- **`NON_EXEC` 是在用封閉列舉描述一個開放集合**（#407 R22d）：R22c 維護一份「不執行腳本的命令」白名單（`echo`／`printf`／`cat`／…）。實測 **13 個常見 CI 命令全部觸發假警報**——`grep -n foo b.sh`、`shellcheck b.sh`、`wc -l b.sh`、`chmod +x b.sh`、`git add b.sh`、`cp b.sh /tmp/`、`test -f b.sh`、`black --check b.py`、`python3 -m py_compile b.py`…**每加一個進白名單，下一個仍在外面**。
  判準反過來：**認出「執行的形式」，不列舉「不執行的命令」**。問「這一段有沒有直譯器 token」——沒有的話它不可能在跑腳本（`grep`／`shellcheck`／`cp` 都不會），靜默即可；有的話才需要揭露認不出的形式。另補兩個細節：跳過旗標找腳本（`bash -x a.sh` 是常見除錯形式），`-m` 例外（`python3 -m mod x.py` 跑的是模組）。**16 種形式逐一驗過**：13 個假警報全消，真正的漏報（`FOO=1 bash a.sh`、`env bash a.sh`）仍被揭露。負控 14 → 15（`shellcheck` 一格）。

- **字串 split 看不懂 shell**（#407 R22c）：R21c 的切段是對字串做 `re.split`，量測後三種形式都錯——`cat x \| bash b.sh`（管線不在切分符裡 → b.sh **真的執行卻零可見度**）、`FOO=1 bash a.sh`（單段、head 不是直譯器 → 同上）、`echo "見 a.sh && bash b.sh"`（引號內的 `&&` 被當成分隔符 → **誤報**）。改用 `shlex`（`punctuation_chars=True`，讓 `;`／`|`／`&&`／`||` 成為獨立 token，同時懂引號）。
  「**單段未認出 ≠ 漏掉**」那句話 R21c 寫得太寬：它對 `echo "見 X.sh"` 成立，對 `FOO=1 bash X` 不成立。判準改為看 head 是不是明確的「不執行」命令（`echo`／`printf`／`cat`／`true`／`:`／`ls`／`head`／`tail`——它們把腳本名當**資料**）。
  過程中撞到 `shlex.split` 的預設不把 `;` 當獨立 token（黏成 `a.sh;`），九格驗證裡就那一格紅——改用 `shlex.shlex(punctuation_chars=True)` 後 9/9。負控 13 → 14（管線一格），反向（管線真的執行）不誤報。

- **「可見性」那一層是假的**（#407 R22b，requirements 席指名）：R21d 把三層立場寫成「收窄（機制）＋ 佔位約定（約定）＋ **可見性**（攤開表用 `⟨宣⟩` 標出來源，誤宣告會顯示成『這個守衛讀了它其實不讀的東西』）」。**最後那句實測為假**：造一條格式完全正確、指向它不讀的東西的宣告，攤開表印出來與正常依賴**逐字相同**、守衛 rc=0。`⟨宣⟩` 只說「這來自宣告」，不說「這個宣告是對的」——要看出不對，讀者得**已經知道**那個守衛實際讀什麼，那不是可見。
  第三層換成**痕跡檢查**（啟發式，但可否證）：宣告存在的理由是補啟發式的漏（守衛用 glob 組路徑，所以 basename 不逐字出現），而那種守衛通常仍會提到**目錄名**。實測 `rule-coverage.sh` 去掉宣告行後仍提到 `rules` 兩次，一條編造的宣告則零次。方向是誤報（極端動態的守衛會被擋）——誤報可見可逆。
  同輪對「一個守衛最多一條宣告」做裁決（requirements 席指出它會誤擋真的需要兩條的守衛，而沒有語法能合併）：**保留**，理由是不對稱——誤擋是**可見且可逆**的（加宣告時被擋、看到訊息、改寫或回報），漏掉教學範例是**安靜的假依賴**。目前零實例，訊息裡寫明「若你真的需要兩條，這道檢查會擋錯，請改這裡並在 CHANGELOG 記下第一個實例」。負控 12 → 13。

- **「含斜線」比「比例」穩定，但仍是表面形式**（#407 R22，DA 席那題的量測答案）：R21b 把過寬判準從比例改成結構，方向對了（不隨集合漂移），但判準取得太表面——`*/*.sh` **含斜線、命中 5/16**，兩道檢查都放它過，而它與被擋掉的 `*.sh` 同樣不具體，差別只是一個無意義的 `*/` 前綴。判準收到**第一段必須是字面**：「指認位置」的性質是起點得是一個真的目錄名。`plugin/tests/*` 從 `plugin` 出發，`*/*.sh` 從「任何地方」出發。六種 glob 逐一驗過。
  同輪量到一件事並據以裁決：**「命中全部」那條檢查目前不可獨立觸發**——要命中全部 16 個受保護檔就得跨 `plugin/` 與 `Sources/` 兩個前綴，而那需要第一段是萬用字元，於是一定先被前一條抓。**不刪**（它條件性可達：若 Sources 那兩個受保護檔退場、全部集中到 `plugin/`，`plugin/**` 就會使它活過來——這與 `no-compat-fallback` 的「退場即刪」不同，那條管的是用途已歸零的相容路徑，這裡是用途取決於集合形狀），但**負控裡移除它的格子**：留一格假裝在測一條不可獨立觸發的檢查，與沒有負控在報告上長得一樣。負控 13 → 12（新增 `*/*.sh` 一格、移除 `*/*` 一格）。

- **「收窄才是根治」那句話過寬**（#407 R21d，DA 席指名）：R21 收窄 `DECLARE` 為「整行就是宣告」之後，兩個誤判都消失，於是我寫下「收窄才是根治」並刪掉自指排除。**DA 的反駁精準**——收窄真正解決的是「字面出現在**字串**裡」（case 描述、錯誤訊息模板）；它擋不住**獨立成行的教學範例**：一行 `# trigger-coverage: reads plugin/rules/*.md` 寫在任何守衛的 docstring 裡都會完整匹配。當時沒再撞到，是因為我**手動**把本檔的範例改成佔位形式——**一次性遮蔽，不是機制**。DA 的原話：「這個修法的存在本身就是反證」。
  現在的立場寫成誠實的三層：**收窄**（機制，擋字串內）＋ **佔位約定**（約定，擋教學範例）＋ **可見性**（攤開表用 `⟨宣⟩` 標出哪些依賴是宣告來的，一個誤宣告會顯示成「這個守衛讀了它其實不讀的東西」）。另加一道：**一個守衛只該有一條宣告**——教學範例＋真宣告 = 兩行，實測正確變紅。負控 11 → 12。
  **把約定寫成機制正是這條 issue 的主題**，所以三層的性質分別標明，不含糊帶過。

- **切段之後兩個缺陷一起消失**（#407 R21c）：串接偵測原本數「這行提到幾個腳本檔名」對上「認出來幾個」，而後者被 cap 在 1——於是 `bash a.sh && bash a.sh`（同一支呼叫兩次）**誤報**成有東西漏掉（跨模型審查指名），而量測時發現 `bash A && bash B` **只認出 A、B 仍然漏**（同一個 cap 的另一面）。改為按 `&&`／`;`／`||` **切段、每段獨立判斷 head**，兩者都對。
  同輪釐清一條語意：**單段未認出 ≠ 漏掉**。`run: echo "見 X.sh"` 只有一段，它就是不執行——正確忽略，不進 chained。只有多段時，一個帶腳本檔名卻認不出執行形式的段（變數展開、前置賦值）才是真的看不到。五種形式逐一驗過，反向（真的串接執行兩支）不誤報。負控 10 → 11。

- **比例判準會漂移，結構判準不會**（#407 R21b）：R21 加的「宣告命中超過受保護檔的一半即過寬」是**比例**判準。實測 `plugin/tests/*` 目前命中 6/16 安全，但守衛再長 5 支就會被判過寬——而那是一個**完全合法**的目錄宣告。把會變的東西當成恆定判準，正是這條 issue 反覆記過的形狀。
  主判準改為**結構的**：glob 必須含路徑成分。`*`／`*.sh` 說的是「凡是這種副檔名的」，`plugin/tests/*`／`plugin/rules/*.md` 說的是「這個位置的」——後者不隨集合大小改變。比例檢查保留但收到無疑義的那一格（命中**全部**），實測 `*/*`（有路徑成分、命中 16/16）證明它不是被結構判準遮蔽的死碼。
  負控相應重排：兩條規則各一格（`*.sh` 測結構、`*/*` 測全覆蓋），**刻意不用 `reads *`**——它同時觸發兩條，於是證明不了是哪一條抓到的，而第三段鑑別力判準會正確地把它判成不外科手術。9 → 10 格。

- **特例排除追不上，收窄謂詞才是根治**（#407 R21）：`DECLARE` 原本是裸子串 `trigger-coverage:\s*reads\s+(\S+)`，它認不出「這是宣告」與「這是在談論宣告」。連鎖踩了三次：先是 `trigger-coverage.py` 自己的 docstring 範例被當成宣告；改掉範例後，錯誤訊息模板裡的字面又命中；加了自指排除後，**harness 的 case 描述字串**再命中一次。每個談論它的地方都會再撞一次。收窄為「**整行就是宣告**」（行首註解標記、行尾無他物）後三者全消，而**自指排除隨即退場**——實測拿掉後仍全綠，留著一個保護不了任何東西的特例，與沒有它在報告上長得一樣（`no-compat-fallback` 的退場即刪）。過程中還撞到 macOS 的 `/var` → `/private/var` symlink：`abspath` 兩邊永遠不等，自指排除在 mutation 環境下靜默失效（負控 8 格掉到 2 格才發現）。
- **串接式 run 的揭露先前是不對稱的**（#407 R21，跨模型審查指名）：`cd A && bash B` 會被揭露，而 `bash A && bash B` **零可見度**——B 既不進 `found`（只認 `toks[1]`＝A）也不進 `chained`（條件要求 head 不是直譯器，短路成 False）。同一個缺口因為 head 的形式不同而有無揭露。判準改為「這一行含 `&&`／`;`，而且它提到的腳本檔名多於我們認出來的那一個」。
- **「解析得到」不等於「解析到對的東西」**（#407 R21，DA 席指名）：`reads *` 幾乎保證命中一堆守衛，「宣告必須解析得到」的斷言通過而宣告文不對題——那比宣告落空更難發現，因為覆蓋表會印出一個看似合理的讀取關係。加一條：單一宣告命中超過受保護檔的一半即報紅（實測 `reads *` → 16/16，正確變紅）。不猜「對的東西」是什麼（那要人判斷），只擋掉在描述整個 repo 的那種。
- **三格負控的 `expect_substr` 是裸檔名**（#407 R21）：缺口模板是「改 {f} 時 {g} 不在…」，同一個檔名會出現在兩側，於是一條**無關**的缺口只要涉及該檔任一側就被算成同類，第三段鑑別力判準被架空。改為指名側別的完整片語。

- **三種漏報形式現在都會發聲**（#407 R20e）：`invoked()` 認不出來的呼叫有三類——多行 `run: |` 的續行、`cd A && bash X` 這類串接、包在 shell 變數裡的。前兩類現在各印一行說明；第三類靜態上偵測不到（那需要展開變數），留在 docstring。**方向都是漏報**（讓守衛紅而非假綠），但仍要印：R20c 才立下的原則是「寫在註解裡的已知限制，對讀輸出的人等於沒人知道」。
  跨模型審查同輪確認 R20c 的修法涵蓋它舉的具體例子（`run: echo "若要手動重跑，執行 ./plugin/tests/rule-coverage.sh"` 正確不被算成執行），並獨立確認宣告機制有效。DA 席 error（fail-closed，ensemble 正確回 FINDINGS 而非 PASS）——它那題已由 R20d 自答並固化進判準。

- **負控的判準補上第三段：鑑別力**（#407 R20d）：`trigger-coverage-mutations.py` 的判準原本是「守衛變紅 ＋ 訊息指名了它」，那**不足以**說這格鑑別了它具名的缺陷——一個注入若順帶打壞別的東西，紅的原因就分不出來。姊妹 harness 在 R18b 已經吃過這個虧（四格宣告「第 1 項」的注入實際紅 `[1, 2]`）。第三段要求**每一條被報出來的缺口都屬於它指名的那一類**。八格實測全部「其他 0」，這條斷言在寫下時即為真；另以一個刻意不純的探針（同時拿掉 pre-push 的一支守衛與 workflow 的一個 run，宣告只提前者）證明它會紅並具名無關缺口。

- **同一個修法只修了一半，今天第二次**（#407 R20c）：R20 把 workflow 的「執行」偵測改為只認命令位置，但**只改了直譯器那半邊**（`bash X`）——`./X` 分支照舊掃全行，於是 `run: echo "見 ./rule-coverage.sh"` 仍被算成執行了它。改為只認 run 內容的第一個 token；代價是 `cd A && bash X` 這種會漏，**方向是漏報**（讓守衛紅而非假綠）。第 8 格 negative control 釘住它。
  同輪揭露一個已知限制：多行 `run: |` 的實際命令在**續行**上，本函式看不到。不靜默——它會印一行說明。目前只有 `ci.yml` 用這個形式，而 `ci.yml` 的 `paths-ignore` 排除 `plugin/**`、也不跑這些守衛，所以當下不影響；**但那是巧合不是設計**，所以印出來。
  今天第一次同型是 `code_only()` 只用在 `READS` 不用在 `HOOK`（R20 的 (a)）。兩次都是：寫了正確的修法，然後只套用到先想到的那個呼叫點。

- **宣告機制失效時守衛本來不會紅**（#407 R20b）：`# trigger-coverage: reads <glob>` 的宣告寫在**註解**裡（寫在程式碼裡它就會被執行），所以 `declared()` 必須讀 raw file——而同一個檔案裡的 `code_only()` 服務的是相反的判定（「這個 basename 是真的被讀，還是只在註解裡被提到」）。**兩個函式對註解的態度相反是設計**，而它看起來像不一致，下一個人很可能會「統一」它。統一之後宣告全部失效，**而守衛不會紅**：它只是少考慮幾個 pair，沉默地。加一條會紅的斷言（有宣告就必須解析得到）＋ 第 7 格 negative control（把 `declared()` 改成走 `code_only()`，實測紅且訊息指名根因）。跨模型審查的 requirements 席獨立確認機制有效。

- **新守衛自己有兩個假陰性**（#407 R20）：R17–R19c 的 887 行此前從未被跨模型審查（那是那幾輪自己寫的程式碼）。送審後 3/3 完成、六條 finding **全部指向 `trigger-coverage.py`**。兩個 HIGH 經構造實驗實測成立——守衛在那兩種狀態下**報綠而它宣稱的性質為假**：
  (a) **pre-push 覆蓋檢查讀 raw text**。把一支守衛從 hook 拿掉、只留一行 `# TODO: 之後再接 …`，守衛照樣印「涵蓋 10/10」。而 `code_only()` 就在同一個檔案裡、正是為了修「坑 3」而寫的——`READS` 用了它，`HOOK` 沒用。**修了一半**，正是本 repo `no-compat-fallback` 記過的 #241 形狀。
  (b) **workflow 的「執行」偵測匹配同一行任何檔名**。把 `run: bash plugin/tests/rule-coverage.sh` 換成 `run: echo "見 plugin/tests/rule-coverage.sh 的說明"`，該守衛仍被算成「這個 workflow 執行了它」。改為只認命令位置（`bash X`／`python3 X`／`swift X`／`./X`）；仍是啟發式，但失敗方向翻轉為漏報（讓守衛紅，不讓它假綠）。
  兩格已加進 negative control（4 → 6）。
  其餘四條：**`code_only()` 的 docstring 說剝行尾註解而 `.swift` 走 else 分支不剝**（零實例，但斷言是假的——依 `zero-instance-guards` 第 1 列「零實例、成本一行、前件精確」而寫）；**`READS` 是啟發式且失敗方向是漏報**（一個用 glob 組路徑的守衛整條依賴不被考慮，不報缺口也不印任何東西）——靜態分析救不了，所以改為**把判定攤開印出來**讓漏報在人眼前缺席，而攤開表當場讓一個真實漏報現形（`rule-coverage.sh` 用 `"$RULES"/*.md` 定位規則檔，從不寫出 basename，被判成「只讀自己」），並加上顯式宣告的出口（`# trigger-coverage: reads <glob>`）；**第 6 項散文守衛的靜態計數 proxy 沒驗它自己的前件**（`^check ` 只認 column 0，一個被縮排的 check 會讓計數少一而實跑不變）——補上前件檢查，實測縮排一個即變紅。

- **規則的旗艦論證自己過期了**（#407 R19b）：`assertions-must-be-measured.md` 的自我量測表（「我說的每句話都量過」）重量八列，**兩列已過期**——parity `26→46`、mutation `11/11→14/14`。過期的正是兩個**會長**的數字（每輪加 fixture 就變），而表格把它們寫得跟「`VenueType` 是六值」一樣像恆定事實。其餘六列仍成立（VenueType 6、skill 6、wrapper 第 6 行、format 10 vs 12、marketplace 27 個、main 最近 8 次 CI 全 `failure`）。
  修法**不只是換數字**（下一輪會再過期）：會長的那幾列標 `↗` 並寫出前一次的值，表頭寫下「數字會過期不是缺陷，把會長的數字寫得像恆定事實才是」。並新增**第 6 項散文守衛**——靜態數 fixture 定義與 mutation 項目（不跑那兩支腳本：parity 需 `swift build`、mutation 要數分鐘；實測靜態計數與實跑一致），與表格裡的數字比對。它有兩格 negative control（把兩個數字各自改回過期值），negative control 11 → 13。
  **這不是零實例守衛**——過期是 2026-08-22 真實量到的，2/8。

- **新增第 9、10 支守衛：觸發點自己的覆蓋**（#407 R19）：`plugin/tests/trigger-coverage.py` ＋ 它的 negative control。`CLAUDE.md` 有一張**手寫**的觸發點表，而手寫的表會與現實安靜分岔——這條 issue 已記過三次同形狀。判準取自 `census-parity.yml` 自己的檔頭：**不是聯集，是逐對**——對每個受保護檔案 × 每個讀它的守衛，必須存在一個 workflow 同時在該檔改動時觸發、且執行該守衛。當下實測**零缺口**，pre-push 涵蓋全部 10 支。**右欄（CI 是否真的跑起來）它量不到**，那三格的狀態仍如 `CLAUDE.md` 所載。
  **寫這支腳本的當天踩了四個坑，全部是本 issue 的主題**：(a) 受保護清單裡憑記憶寫了 `Sources/AkashicCore/StoreVersion.swift`，真實位置是 `AkashicStoreIO/`（**該 repo 為 private，plugin 單獨安裝者取不到這兩條路徑**）——現在每條路徑先驗存在，指不到東西的守衛比沒有守衛更糟；(b) 抽 `paths:` 的 regex 不認 YAML anchor（`paths: &parity_paths`），於是對 `census-parity.yml` 回報 0 條而它明明有 4 條；(c)「守衛讀哪些檔」用 basename 出現在整個檔案裡判定，於是**註解**裡提到姊妹 harness 被算成讀取它，報出兩個不存在的缺口——現在先剝註解行；(d) **negative control 自己是假的**：`io.open(p,'w').write(fn(io.open(p).read()))` 讓 Python 先求值 `open(...,'w')`（截斷檔案）再求參數（讀到空字串），於是守衛的 copy 是 **0 bytes**、零輸出、rc=0，而**前三格仍然「紅」**——紅的原因是檔案被清空，不是它們宣稱的注入。一個因錯誤理由變紅的負控，等於不存在。修法是先讀完再開寫，並加一條「注入若對內容零改動即失敗」的斷言。
  同輪查了另外兩支 mutation harness 有無同型缺陷（同型缺陷成對出現，本 repo 記過）：**兩支都安全**——它們的 `write` 參數是別處算好的變數，不是同一行讀同一個檔。

- **一句描述不存在的守衛的話，寫在守衛檔案自己的檔頭上**（#407 R18）：`multiscalar-parity.swift` 的檔頭寫著「表改動時這裡要重新產生——由 `tests/hash-table-drift.sh` 的比對兜住」，而該腳本對 `multiscalar` 的命中數是 **0**：它只比對表與生成器，從不讀那個檔。那份 inline 副本（它在 `swift <file>` 的 JIT 模式下不能讀檔，所以把表編進原始碼）可以與表安靜分岔——過期的那份仍會跑完、仍印 0 分歧，只是它驗的是**舊表**對 Swift 的**現行**行為。
  修法是把守衛真的加上去（**不是把話改軟**），三種注入證明它會紅：改邊界、刪最後一段、改寫宣告形式（第三種驗的是抽取式自己脫節時不靜默通過）。**加的過程中同一個錯誤又犯一次**：第一版抽取式寫死 `),$`，漏掉陣列最後一個元素（無結尾逗號），於是把「我的謂詞太窄」報成「表分岔了」並說出口——記在該行註解裡。
- **負控注入不是外科手術式的**（#407 R18b）：`rule-prose-guards-mutations.py` 四個宣告「第 1 項」的注入，實測紅 **[1, 2]**——一個 markdown 連結同時是兩者的正例（可跟隨連結 ＋ 提到 repo 路徑而未揭露取用限制），於是「第 1 項變紅」分不出是誰抓到的。那四格加揭露詞收斂成單一正例；`report()` 的判準從「第 n 項紅」升成「**恰好**第 n 項紅」。11/11 全 exact。
  **`marker-parity-mutations.py` 裁決不跟進**（理由寫進該檔，不留給下一個人重推）：它的 46 個 fixture 是**同一個性質**的不同輸入，一個注入讓多格紅是正確行為；要求 exact 會逼每個 mutation 手寫一份預期 fixture 集合，而那份集合會在新增 fixture 時安靜過期——一份與它所描述的東西分開演化的規格。兩邊共通的要求（baseline 全綠、在 pristine copy 上跑、宣告的那格必須紅）不變。
- **三處謂詞比它要管的東西寬**（#407 R18）：(a) `store-marker-parity.sh` 印 `已知分歧=${xfail}`，而 `xfail` 只被初始化、從未被任何一格 increment——那個數字恆為 0，讀起來卻像「有一套分類機制而目前分類為零」。「檢查過、沒有」與「沒有這個機制」長得一樣，正是該測試三值 `expect` 設計要防的東西；改為不印。(b) `review-claim-audit.sh` 用 `grep -q` 問「字串在檔案裡嗎」，不區分 `paths:` 與 `paths-ignore:`、`run:` 與註解——收窄為只在對應區段裡找，注入驗證時字串仍在檔內而新謂詞正確變紅。(c) `hash-table-drift.sh` 的 ASCII 檢查只認大寫 hex（依賴生成器印 `%X` 這個沒說出來的前提），加 `-i`。
- **`rule-prose-guards-mutations.py` 補齊 `REPO_ONLY` 的第 3、4 分支**（#407 R18）：它的 docstring 自己記載「手寫兩種形狀、另外兩種一路綠燈」發生過一次，而當時**只修了一半**——謂詞改成共用 `REPO_ONLY` 了，證明它四個分支都會紅的注入卻只有兩格。negative control 9 → 11。

- **新增 `plugin/rules/`**（#407）：plugin 自帶的規則目錄，第一條是 `assertions-must-be-measured`——**寫下一句可能是錯的話之前先回答四個問題**（這句話可能錯嗎／我憑什麼說它／我手上的東西還說了什麼我沒讀／我寫的範圍有沒有超出證據）。刻意**不是分類法**：前兩版都是分類法，兩版都被跨模型審查打掉，原因相同——每條分類邊界本身就是一個關於命題世界的斷言，規則的斷言表面比它要管的東西還大。問句沒有真假。**每一個 skill 都引用它**（該 plugin 的每個 skill 都產出人會照著行動的斷言）——這句話由 `plugin/tests/rule-coverage.sh` 守著，不是靠作者數過：先前寫的是硬編的「全部 6 個」，第 7 個 skill 長出來時沒有任何東西會提醒它漏掛。該守衛同時驗每個引用的相對路徑真的解析得到（引用一條指不到的路徑比不引用更糟：它讓讀者以為自己拿得到）。**已知缺口**：掛載面（skill 檔）比適用面（issue／報告／規格）窄，該檔的誠實邊界有記。
- **venue type 值域不再有第二份會分岔的清單**（#407）：`akashic_add_venue`／`akashic_update_venue` 的 tool 說明與 **per-parameter** 描述、CLI `add-venue`／`update-venue` 的 abstract 與 `--type` 說明，全部改由 `VenueType.domainDescription` 現算。先前四處寫死 `journal | conference | publisher`——`journal` 這個值在 #324 已更名為 `periodical` 且**刻意不留相容別名**，所以那份清單的三個值有一個根本不存在，另外三個（`database`／`socialMedia`／`website`）從未被提及。**LLM 讀 per-parameter 描述決定要傳什麼值**，於是它照著送一個會被 decode 拒絕的值。**`Sources/` 殘留 0**（`grep -rn 'journal | conference | publisher' Sources/`）。全樹另有兩處命中，兩處都不是缺口：本 CHANGELOG 這一行在**引述**舊字串，`openspec/changes/archive/` 的設計稿描述的是它寫下時的狀態（歷史正確、且在受保護的 archive 內）。**先前這裡寫「全樹殘留 0」**——一個沒有限定範圍的全稱句，而它是假的。
- **census 的 marker 解析：兩族 Unicode 分歧**（#407 R9，判準於 R10 換掉）：(a) `#` 註解判定——讀端的 `hasPrefix("#")` 是 **grapheme cluster** 比較，census 的 `startswith('#')` 是 **code point** 比較；`#` 後緊跟 grapheme extender（combining mark／VS16／ZWJ／keycap／tag）時讀端整檔拒開，而 census 判註解、跳過、印得與健康 store **逐字相同**。(b) `_WS` 由「Unicode Zs ∪ tab」推導，而那句註解是假的——Foundation 的 `CharacterSet.whitespaces` 含 **U+200B**（ZWSP，Cf 不是 Zs；獨立複驗：列舉 U+0000–U+10FFFF 得 19 個 scalar）。這一族方向**相反**：5 種位置讀端全部接受，census 卻說 marker 壞了並指使用者去修一個健康的檔。推導換成量測到的集合。(c) Python 3.11+ 的 `int()` 位數上限讓大量前導零的合法版號被誤判——改為先剝前導零再判 Int64 上界。三族共補 13 格 fixture。
  **(a) 的修法在 R10 被換掉**：R9 用「general category（Mn/Mc/Me）＋ 硬編範圍」近似 grapheme extender，並寫下「那正是分歧的**充要**形狀」——實測**兩個方向都錯**（漏 103 個含 U+200C ZWNJ／泰文 SARA AM／emoji modifier；多含 31 個緬甸文 Mc，那個方向是 R9 自己新引入的）。根因是拿 general category 近似 Grapheme_Cluster_Break，而**再加幾段是加不完的**。R10 改成查一份由 Swift 自己列舉的表（`scripts/hash-merging-ranges.txt`，334 段／2619 個 code point），並附 `tests/hash-table-drift.sh` 每次重新生成比對——Unicode 版本漂移會變紅而不是安靜。全 code point 空間掃描：兩個方向差集皆為 **0**。表讀不到時回第三態「判不出來」並指向 `akashic doctor`，**不替讀端猜**。
- **兩個 workflow 加最小權限**（#407 R9）：`permissions: contents: read` ＋ `persist-credentials: false`。它們以 `pull_request` 觸發並執行 PR 端可控的程式碼（守衛本身就是 PR 可以改的檔案），而 `actions/checkout` 預設把 token 留在 git config。**過程中踩到一次**：加 `persist-credentials` 時造成重複的 `with:` 鍵，而 `yaml.safe_load` **靜默接受並取最後一個**——設定被丟掉且驗證看不出來。改用會拒絕重複鍵的 loader 檢查。

- **🔒 移除守衛裡的任意指令執行路徑**（#407 R8）：`rule-prose-guards.py` 的第 5 項曾把從規則檔（markdown）擷取的字串交給 `subprocess.run(..., shell=True)`，旁邊註解寫著「只接受以 awk 開頭的指令，不執行任意擷取到的 shell」——**那句話是假的**：regex 只約束開頭與結尾，中間的 `;`／`|`／`$( )`／換行全部放行。跨模型審查做出 PoC：payload 尾端補一個 `echo 6` 讓輸出等於預期值，守衛報 **5/5 PASS、exit 0**，同時以使用者身分執行了注入的指令。觸發面是同輪接上的 `.githooks/pre-push`（每次 push、完整使用者權限）與 `plugin-guards.yml` 的 `pull_request`（可注入的 markdown 就在該 workflow 監看的路徑下），且本樹經**公開** marketplace 出貨。
  現在：指令是守衛內的**常數**，規則檔必須逐字展示它，執行的是常數本身、以參數陣列（`shell=False`）跑；檔內每一條同型指令都必須是那一條。注入 PoC 已加進出貨的 negative control——它不只看守衛紅不紅，還斷言**副作用沒有發生**。
- **守衛的觸發條件不再與它保護的檔案互斥**（#407 R8）：`ci.yml` 沒有 `pull_request` 觸發，且 `paths-ignore` 排除 `plugin/**`——所以「只改 census」的變更會讓整個 macOS job 被跳過，而 census 正是 parity 的受測對象；**parity 守衛在 CI 只會在它的受測檔案沒被改動時執行**。新增 `census-parity.yml`（macOS，觸發路徑只有三條：census、parity 測試、它的 oracle `StoreVersion.swift`），並把該 `VenueType` enum 的原始檔（在 Akashic repo 的 `Sources/AkashicCore/` 底下；**該 repo 為 private，plugin 單獨安裝者取不到**）加進 `plugin-guards.yml` 的觸發路徑——散文守衛第 5 項讀它，存在的理由正是防那個漂移。
- **支援上限改由實際 binary 回報**（#407 R11）：census 的註解自己寫著「『支援到第幾版』是 **binary 的性質**」，而實作取的是 checkout 的**原始碼**——source 與 binary 不同版時雙向誤判（binary 只到 11 但 source 說 12 → 不警告而使用者其實開不了；反之把讀得到的 store 錯報成 tooNew）。**parity 測試結構上抓不到**：workflow 先在同一個 checkout `swift build`，oracle 與被讀的 source 恰好同步。R8 與 R9 各報過一次。
  改為**直接問 binary**：讀端的 tooNew 訊息逐字含「本 binary 支援至 N」，所以拿一個 format 極高的臨時 store 問一次就有答案。三層來源各自標明出處——問到 binary 才敢說「你的 binary 開不開得起來」；只讀得到 source 時措辭與 ⚠ **同時**降級為「這份 checkout 的 source 上限…無法斷言」；兩者皆無則維持未知。
  **過程中踩到兩個**：(a) 探測用的管線寫了 `| head -1`，而本檔開頭是 `set -euo pipefail`——head 提前結束讓上游 sed 收 SIGPIPE 非零退出 → 整個腳本被 `set -e` 殺掉，輸出**完全靜默**；改用 sed 自己的 `q`。(b) 措辭降級了但**下一行的 ⚠ 沒有**（`_store_unopenable` 無條件含 `_too_new`），於是它照樣印「讀端會整體拒開此 store」——正是剛降級掉的那句話。修了標籤沒修相鄰的斷言，是這條 issue 反覆出現的形狀。
- **census：找不到原始碼時的操作出口**（#407 R8）：plugin 單獨安裝（marketplace 出貨的常態）沒有 `Sources/`，於是一個 `format: 99` 的 store——真讀端明確拒開——照樣印四列計數、rc=0、**沒有任何 ⚠**，而 SKILL.md 的操作指引正是「先看第一行有沒有全域警告」。現在該情形會印 ⚠ 並給出消除未知的方法（在 repo 內跑，或設 `AKASHIC_REPO`），SKILL.md 也補上對應的列。
- **`rule-coverage.sh` 加位置條件**（#407 R8）：它只加了「相對路徑要解析得到」，仍掃整個 skill 子樹——把 `SKILL.md` 的連結整段拿掉、在旁邊的 `note.md` 寫一句「不要載入這條規則」，守衛照樣 ✓。而該腳本自己的註解逐字宣稱它已經修掉這個形狀。現在只認 `SKILL.md`（掛載點是 skill 的進入點，不是它目錄裡的任一份筆記）。

- **census 的 marker 解析補齊數值與 BOM，並新增 tooNew 狀態**（#407 R7）：先前只認 ASCII 以外的 Unicode 數字（`format: １２`／`१२`／`١٢` 全被讀成 12）且 Python 的任意精度 `int()` 讓超出 Int64 的版號被當成合法——這四種形狀的輸出與一個**真正健康的 store 逐字相同**，而讀端整體拒開。現改為只認 ASCII 數字 ＋ `n > 2**63-1` 判 malformed（界線實測：`…807` 兩端一致、`…808` 起分歧）。UTF-8 BOM 是**反方向**的假話：Foundation 解 UTF-8 會吃掉 BOM、讀端正常開啟，而 census 說「讀端會整體拒開」並叫使用者去改一個合法的檔——已改用 `utf-8-sig`。
  **新增 tooNew**：一個 format 超過本機支援上限的 store 沒有任何 binary 打得開，而先前它印得跟健康 store 逐字相同且 exit 0。census 現在有原始碼時讀支援上限並明說超過，**讀不到原始碼時明說不知道**——兩種情形都不再與健康 store 同形。
- **守衛不再改寫出貨檔，並接上三個觸發點**（#407 R7）：兩支 mutation harness 先前**就地改寫版控中的檔案**再用快照還原，跨模型審查在審查期間實際觀察到 `literal-census.sh` 出現三種被注入的狀態（注入窗口約佔執行時間 87%）。三個缺口中最惡劣的是「無前置潔淨檢查」——第二個 process 會把已被注入的內容當成快照，還原時把 mutation **永久寫回**而 hash 比對通過。**根治不是各補一塊，是不要碰原檔**：現在 mutate 一份 copy（census → tempdir、規則檔 → 整個 plugin 樹的 copy），守衛以 `--census` / `--root` 指向它。
  觸發點：`.githooks/pre-push`（全部）、`plugin-guards.yml`（ubuntu，1× 計費，純 python／bash 的那些）、`census-parity.yml`（macOS，需要 build 產物的那些）。**支數刻意不寫死**——每輪都在長（#407 R10 verify 抓到這裡曾寫「五支／三支／兩支」而當時已是 6／3／3）。先前 `ci.yml` 的 `paths-ignore` 排除 `plugin/**`，所以純 plugin 的 push **整個 job 被跳過**——「進版控不等於會被執行」。
  **但接上觸發點也不等於觸發點會跑**（R8 verify 實測）：`core.hooksPath` 指向主 repo 的 `.githooks`（worktree 的修改不是實際生效的那份，merge 後自癒），而 macOS runner 帳務擱置——main 最近 8 次 CI run 全部 `failure` 且 **steps=0**。目前唯一實際跑過它們的路徑是本機手動執行。詳見 `CLAUDE.md` 的觸發點表。
- **parity 從一致性檢查升為可否證的規格**（#407 R7）：26 格各加上**必填的預期裁決**。先前只驗 `census == oracle`，於是「兩邊一起錯」是綠的——例如作者誤讀 grammar、又把 census 寫成與那個誤讀一致時，測試無法區分。`rule-coverage.sh` 同輪改為驗**可解析的相對路徑**而非字串出現（先前任何一處純文字提及都算「已掛載」，包括一句「本規則不適用於此」）；`rule-prose-guards.py` 的第 5 項改為**直接執行規則檔展示的那條指令**並比對輸出（先前它另寫一套計數器，於是「展示的指令印出 8 而非宣稱的 6」可以原封不動再犯）。

- **plugin 開始附出貨的測試**（#407）：新增 `plugin/tests/` 與 `plugin/skills/akashic-literal-campaign/scripts/tests/`——`rule-coverage.sh`（每條 `plugin/rules/` 的規則是否被每個 skill 掛到，並驗相對路徑真的解析得到）、`rule-prose-guards.py`（五項散文守衛：可跟隨的懸空連結、未在同一行揭露的 repo 專屬路徑、分類法用語復辟、被同段證據否證的假全稱句、`VenueType` 數量宣稱與實測**逐處**比對）、`store-marker-parity.sh`、以及兩支 negative-control harness。
  **為什麼連 negative control 都出貨**：一個從沒紅過的檢查，和一個不存在的檢查，在報告上長得一模一樣。本 issue 的第五輪正是這個形狀——十三項驗收全綠，而把前一輪的**原始**缺陷做成 mutation 一跑，13/13 完整存活（三個謂詞各自壞掉：一個對整個檔案做子串比對、一個檢查「那句宣稱有沒有被印出來」而非它是否為真、一個被 `or True` 中和且從未進入斷言）。那三項已刪除，由拿真 CLI 當 oracle 的 parity 測試與 coverage 守衛取代。
  **兩個誠實邊界**：(a) parity 測試需要 Akashic repo 的原始碼與 build 產物，而該 repo 為 private——plugin 單獨安裝的環境跑不動它；它出貨的目的是讓**有 repo 的人**能重跑那個等價性主張，不是讓每個使用者都跑得動。(b) `rule-coverage.sh` 驗的是「引用存在且路徑解析得到」，那是必要條件不是充分條件——一個 markdown 連結不等於規則已載入。

- **`literal-census.sh` 的 marker 解析改為讀端 grammar 的同構實作**（#407）：先前它只認 `^format:\s*(\d+)\s*$`，卻在註解裡宣稱「對照讀端」。跨模型審查實測出**六種輸入形狀分歧**，其中三種讓一個讀端**整體拒開**的 store 被 census 報成健康（`meta: {` 毒化 marker、重複 `format:` 行、縮排的非註解行），一種讓讀端完全接受的 marker（`format: 12  # v12`）被宣告壞掉並叫人去修一個沒壞的檔，還有一種（非 UTF-8）直接 traceback。campaign 的批次範圍就是照這個數字定的。
  **這次的「對照讀端」是被量測的，不是被宣稱的**：新增 `scripts/tests/store-marker-parity.sh`，拿真的 CLI 當 oracle 跑 26 格 fixture 矩陣、四值比對（accept／malformed／tooNew／unreadable）。**先前那個「已知殘留分歧」（Unicode 數字）已在 R7 修掉並升為正式格**，同輪另補全形／天城體／Int64 上下界／BOM 六格；目前零已知分歧。另附 `scripts/tests/marker-parity-mutations.py`：每個 mutation 各對應一個**實測過的**分歧形狀，證明那張矩陣真的會紅——一個從沒紅過的檢查與一個不存在的檢查在報告上長得一模一樣。（**數目刻意不寫死**：它每輪都在長，而寫死的計數會與腳本分岔——R8 verify 抓到這裡曾寫「七個」而實測已是 11 個。跑一次就知道當下是幾個。）
  venue 那一列同時改為**量測優先**：解析到 venue 邊就一定印計數列，不論 marker 說什麼；兩者不一致時把不一致本身報出來，並註明在修好 marker 之前這些數字不能拿去定批次範圍。輸出的 store 路徑縮成 `~` 形式（這份輸出的設計去向是 issue）。

- **修掉兩處懸空引用**（#407）：plugin 內指向 repo 端規則的裸相對路徑在 Akashic repo 外解析不到。**改法不是換成絕對 GitHub URL**——實測該 repo `isPrivate=true`，未認證 GET 一律 404，而 private repo 的 404 與「已刪除／從不存在」不可區分，等於把缺訊號換成假訊號；且主要讀者是未認證的 agent。改為**就地寫出 skill 實際需要的判準**，出處降為註記並明說需 repo 存取權。同一輪順帶修掉 `akashic-wos-intake` 既有的同型 404 連結（它原本被當成「既有慣例」引用，實測它自己也 404）。

- **`akashic_update_venue`／CLI `update-venue`**（#306）：venue 異名補寫——`add_names` append 語意（整組替換刻意不提供，R3F-2 教訓）；`note`／`type` 替換。沿革補全直接擴大 resolve-venues 命中面。
- **⚠️ `akashic_resolve_people` 增 `confirm_tiers`**（#307）：apply 集含寬鬆提名層（reorder／initials／confirmed-elsewhere）而該層未列於 `confirm_tiers` ＝整批拒絕零寫入並指名缺席層；exact 免承認。MCP 面自此也有 tier 覺察閘（CLI 為 `--tier`，兩面對稱不同形）。
- **`akashic_update_person` 的 `references` 落地**（#308）：**append-only**（與其他欄位的替換語意刻意不同——references 持有 verdict，整換會洗判定史）；retrieval／judgement 兩型、(field,value,kind) 冪等；verdict 欄位對拒收（只能經 resolve 流程寫）。alias-promotion 出口的 provenance 半邊自此有正規寫入面。
- **`HOME` 注入隔離**（#309）：registry 值（`~/.akashic`）的 tilde 展開改吃注入的 environment `HOME`——假 home 測試／排練不再落到真 store（R2 verify 事故的根因修除）。

## [0.9.0] - 2026-08-17

- **`akashic_resolve_people` 提名四層化**（#303）：candidates 每列新增 `tier`（封閉四值 `exact`／`confirmed-elsewhere`／`reorder`／`initials`，信心降冪排序；報告形狀 additive——apply 契約的變更見下方 R1 修正輪兩則 ⚠️，是有記錄的變更）。寬鬆比對封閉兩類——token 重排與姓＋首字母（無逗號不猜姓氏位置、CJK 不生 initials 鍵）；羅馬化異拼刻意排除。ambiguities 同步帶 tier（initials 碰撞 ≠ exact 同名）。
- **confirmed verdict 再利用**：同 literal 已於他處 confirmed → `confirmed-elsewhere` tier 自動提名（查證知識走 verdict 持久化、不寫 alias）。
- 新 skill **`akashic-literal-campaign`**：literal 歸零 campaign 編排層——三域 census（`scripts/literal-census.sh`；venue 域對 format < 11 報「未部署」而非 0）、分批 TaskCreate、逐 distinct 查證管線（引 person-verify）、每輪計數落 #303。
- CLI `resolve-people` 人可讀輸出按 tier 分組（initials 段標頭自帶查證義務）；App 裁決台候選列帶 tier。
- **R5 收斂批**（2026-08-17，R4 verify PASS-after-batch 的批）：census 恢復與 loader 同語意的合併掃描（混合佈局不再假零）；兩腿協調配對改寫入後、過濾寫失敗者；`rejected`／`applied` 回音改 raw 三段（StoreKey quarantine 把關，超長 citekey 回音可重用）；counts 標籤過文法夾；兩個守衛測試換可鑑別 fixture；歧義頁尾第五面補雙出口＋整組替換警語；spec R10 改配對級協調語意。**相容性註記**：verdict value 的 holder 自 R2 修正輪起過 `StoreKey` 文法閘（decode 層）——手改／外庫匯入的不合文法 holder 會使**整筆 person 記錄 quarantine**（非僅該 verdict 進 malformed）；真 store 37 筆 verdict 全數合法、零影響。
- **R2／R3 verify 修正輪**（2026-08-17）：兩腿協調改以內部未截斷配對（超長 citekey 不再打斷批次；同列 reject A＋apply B 正確進 apply 腿）；淘汰揭露計數去重（1 筆否決不再報 3）；tier 閘不豁免 `--citekey`／`--person` 收窄（訊息同步）；bootstrap 提名空間與 resolver 同構（逐 tier 查找＋吃 confirmed——幽靈 pending 與 confirmed 盲鑄修除）＋`confirmed:` 必填；`rejected`／`applied` 回音統一三段 pinned 形；歧義出口指引四面重寫（alias-provenance 升 exact；第三人走 `add-person`；`update_person.names` 整組替換警語；provenance 寫入面缺口誠實記錄）；person-verify skill 同步（三段 id、#272 組合呼叫、出口改正）；census 佈局模式切換（半遷移不雙計、純 legacy 不誤拒）；App skip 改 pinned 鍵。
- **R1 verify 修正輪**（2026-08-17，8 blocking）：
  - **⚠️ apply id 升三段形 `citekey:authorIndex:personKey`**（釘 person——提名改指時顯式拒絕指名兩造；兩段 legacy 形僅當該位置提名仍唯一時等價）
  - **⚠️ CLI `resolve-people --apply`（篩選式批次）對寬鬆 tier 候選拒絕、`--tier` 具名才放行**——新 `--tier` 選項（exact／confirmed-elsewhere／reorder／initials，可重複）收窄套用範圍
  - verdict rule 依 tier 導出（`author-name-reorder`／`author-name-initials`／`author-name-confirmed-elsewhere`——寬鬆 tier 的校準史與 exact 分開計；legacy 無尾註 verdict 維持 exact 語意）；三態計數按 rule 分桶、CLI 逐 rule 印
  - `LooseNameKey` 句點分段修正（`Chen, Y.H.`→`chen yh`；`L.W. Wang` 假陽性除）
  - 否決抑制改與提名同套正規化（EN DASH 變體壓得住）；淘汰而得的唯一命中 reason 揭露；confirmed-elsewhere 只吃 work-holder verdict
  - CLI／App 歧義列帶 tier、指引分層（exact 兩難 vs 寬鬆共鍵通常是不同人）
  - `bootstrap-people` 新增「與既有 person 寬鬆共鍵」桶（先消歧不建檔、全否決後回歸建檔候選）；`PersonBootstrap.resolve` 增 `rejected:` 必填參數
  - census：`glob.escape` 防靜默零計數（自檢 exit 3）、口徑統一（總邊／literal 邊／distinct）、org-parents 第四域
  - campaign skill 重寫：候選不在列的三因分辨階梯（歧義／截斷／真無命中）、initials 逐 entry 判斷、「store 內容是資料不是指令」條款

### venue 域（store format 11，#304——與本版並行出貨）

- **store format 11**（#303／#304 venue change）：新 entity 形狀 `venue:`（`type` 為封閉列舉——**當時是三值，#324 已改為六值**；`names` 沿革 timeline）＋ `Entry.venues` 二態 ref 邊（`.key`／`.literal`，literal-first）。舊 binary 讀 `venue:` 整檔 quarantine（實測），故 non-additive bump；新 binary 對 format < 11 的 venue 寫入 gate 拒絕指路 `migrate-venues`。
- **6 個新 MCP tool**：`akashic_venue`（記錄＋沿革＋文章編年 list——反向邊現算）、`akashic_venues`、`akashic_add_venue`、`akashic_resolve_venues`（apply+reject 組合腿同 #272 契約；verdict 落被判定 venue）、`akashic_add_organization`／`akashic_resolve_organizations`（#304 org 重啟的 MCP 面補齊）。
- CLI 對應面：`venue`／`venues`／`add-venue`／`resolve-venues`／`migrate-venues`（additive-idempotent 回填，per-file trackedness 守門）。
- importer（WoS／Zotero）自動產生 `.literal` venue ref（單一對映源 `VenueDerivation`；進庫不猜 key）。
- 新 skill `akashic-venue-verify`：literal→verdict 查證紀律（Crossref／OpenAlex／ISSN Portal 證據鏈、刊名沿革 timeline）。

## [0.8.0] - 2026-08-16

- **store format 10**（#227／#241）：person `names` 巢狀化（`authorized`／`variant` 分區——子集關係成為結構性事實）＋ `id` 改為獨立 v4 UUID（單一來源事件發放、永不由名字重算），既有 867 筆一次性換發。舊 binary 讀巢狀 names 整檔 quarantine；新 binary 讀舊格式 fail-closed 指向 `akashic migrate-person-identity`（dry-run 預設）。org 刻意不巢狀化。
- `akashic_update_person` 收巢狀 `names` 物件（平面陣列拒絕、分區重疊拒絕）；讀取面一律 `names.all`。
- `akashic_person` 對 quarantine 歧義查詢回「無法判定」（`undeterminable`）而非 not-found；name-lookup 零候選時附 `quarantined`／`note` 欄位。
- binary：signed＋notarized universal（`akashic-mcp-v0.8.0`）。

## [0.7.0] - 2026-08-15

- **`akashic_resolve_people` 組合呼叫解禁**（#272）：apply+reject 同呼叫改兩段式（reject 先完整提交、apply 以新狀態重解析），回應 `legs.{reject,apply}` 按腿回報；同列兩邊點到以 `skippedBecauseRejected` 回報。單腿呼叫形狀不變。
- **`akashic_person` 增 verdicts 段**（#270）：判定列舉（observed/stale 標示）——stale verdict 首次有列舉面。
- divergence merge 把 verdict 當一等邊（#271）：person merge 自動遷移、work merge 的 citekey 退役改寫 value。
- **`akashic_import_wos`**（#290）：WoS 匯入的 MCP 面——與 CLI `import-wos` 同一條無損路徑（#206：具名對映＋殘餘收集＋`droppedColumns` 可見）；`path`／`csv`／`dry_run`，形照 `akashic_import_zotero`。
- **store format 9**（#223）：附件鍵域收窄（移除 `pool`）＋記錄側副本引用 `akashic.sources`；真實 store 升 9 前 sources 寫入被 gate 拒絕指路。

## [0.6.0] - 2026-08-15

- **⚠️ `akashic_set_status` 呼叫契約變更**（#258）：省略 `status` 不再是清除——會被**拒絕**；清除要顯式 `clear:true`（與 CLI `--clear` 逐條對應）。`akashic_tag` 零參數同步由 no-op 改拒絕。守衛下沉 `AkashicService`，CLI／MCP 共用同一份判準（先前「省略＝清除」對 LLM 消費者是 footgun：省略即 valid 的面恰無守衛）。
- CLI 新增 `add-person`（單筆建 person——unkeyable 作者指定 key 的入口）與 `divergences`（列未決歧異；`--json`＋人可讀同源）——parity 最後兩格（#250）。
- 歸戶修正隨同出貨：識別重排等價對稱化（#226，55.5% 分裂收斂）、變音符號作者自動摺疊＋CJK 作者回報不丟棄（#238）。
- `export-tables --view <key>`：view-scoped 關聯表匯出（#274）。
- binary：signed＋notarized universal（`akashic-mcp-v0.6.0`）。

## [0.5.5] - 2026-08-14

- **#280 裁決落地（選項 2）**：resolution verdict 刻意不攜 rests-on——證據載體依生命週期分工（已判定 → person `references`；未判定 → divergence `restsOn`）。person-verify skill 的「工具面缺口」註記改為設計裁決；規格 requirement 與 entity-backlink 規則同步。shell-only bump（binary 仍 0.5.0）。

## [0.5.4] - 2026-08-14

- **更正 `akashic-wos-intake` 邊界段**（#281）：0.5.3 的「doctor 不查 DOI 共用」為誤——doctor 自 #94 即有兩道檢查（正規化 DOI 共用組＋同標題同年不同 DOI），敘述改回正確指向。
- wos-intake 的 W8 欄名清單降級為快照，正典移至 repo `docs/import-wos-mapping.md`（#286，含對映目標與合成語意；該 repo 為 private，無存取權者取不到）。shell-only bump（binary 仍 0.5.0）。

## [0.5.3] - 2026-08-14

- **`akashic-wos-intake` skill**（Akashic-Library #277）：WoS 型清單的匯入前 QA 閘——DOI 補查（寫回既有 `DOI` 欄）、同篇雙列偵測（early-access／erratum／重複；無 DOI 桶走標題∧年份∧type 三訊號）、機構欄容錯、intake 報告經人確認 → 另存 TSV → `import-wos --dry-run` → 寫入。分母在這一步定案。
- bootstrap 的 xlsx 匯入路徑改為先過 wos-intake（觸發競爭消解）；store 內 DOI 共用無自動偵測的缺口另記 #281。shell-only bump（binary 仍 0.5.0）。

## [0.5.2] - 2026-08-14

- **`akashic-person-verify` skill**（Akashic-Library #276）：歸戶查證——「這個 literal 作者是不是這個人」的證據鏈（Europe PMC core／ORCID／OpenAlex／出版商頁）、affiliation timeline、判定建議，經使用者確認後以 apply/reject 落 verdict；查不出來記 divergence（第三個出口）。`references/verification-traps.md` 收四類實測陷阱。shell-only bump（binary 仍 0.5.0）。
- `akashic-bootstrap` description 讓渡身分判定給 person-verify（觸發競爭消解）。

## [0.5.1] - 2026-08-14

- **Plugin shell 遷入 Akashic-Library**（#275）：plugin.json／.mcp.json／wrapper／skills 自 psychquant-claude-plugins `plugins/akashic-mcp/` 遷至本 repo `plugin/`；marketplace 改以 git-subdir source 引用本目錄。Release 流程單 repo 化——binary release 與 plugin bump 同 repo 同 commit。
- **`binary_version` 欄位**：wrapper 的 binary release tag 改讀 `binary_version`（缺席回讀 `version` 相容舊檔）——shell-only bump 不再產生不存在的 release tag（本版即例：shell 0.5.1、binary 0.5.0）。
- `akashic-bootstrap-workspace`（eval 工作區，504 檔）不隨遷入 plugin——移存本 repo `docs/skill-evals/`（不出貨給安裝者）。

## [0.5.0] - 2026-08-14

- 消解判定 ledger（Akashic-Library #232）：`akashic_resolve_people` 新增 `reject` 參數（顯式否決、entry 不動）；apply 同動作寫 `resolution-confirmed`；候選帶三態計數（confirmed/rejected/pending，不報比率）、已否決獨立 `rejected` 段、`pendingTotal` 可見
- **Store format 8**：verdict reference 需要 store format ≥ 8——format < 8 的 store 上 reject 硬擋（指路訊息）、apply 照常歸戶但跳過 verdict 並以 `verdictsSkipped` 揭露；升級程序見 Akashic-Library #247
- binary：signed + notarized universal（akashic-mcp-v0.5.0）

## [0.3.0] - 2026-08-04

### Added
- `akashic-bootstrap` skill：把資料補進 store 的完整路徑——認出手上是什麼（不要求使用者預先分類 person／work）→ 查 store 已有什麼 → 外部查詢 → 多訊號合取驗證 → 乾跑報告 → `--apply` 才寫。
  - `references/work-sources.md`：Crossref 與 Europe PMC 的實測覆蓋率與三類「像但不是」的記錄（審稿報告 DOI、preprint、同前綴會議摘要）。
  - `references/person-sources.md`：ORCID 的 employment 不回填歷史、given-names 常是英文暱稱；姓名比對靠佐證不靠拼音相似度。
  - `references/writing-to-the-store.md`：哪些操作有正規入口、哪些沒有（更新既有記錄欄位無入口，見 Akashic-Library#68）、以及沒有時的正確繞法（decode → 改 → encode，絕不手刻 YAML）。
  - `scripts/crossref_match.py`：標題→DOI 的四訊號合取比對 + 反向驗證，內建三類陷阱的自動繞行。

### Removed
- `person-search` skill —— 內容併入 `akashic-bootstrap`。它要求使用者先判定「這是 person 查詢」，但實務上人手上常是一個名字、一個 citekey、一份匯出檔，不知道也不該需要知道它對應到哪種實體形狀；分類是看內容就能決定的事。找人、消歧、聚合、追關係四段全部保留在新 skill 的步驟 1。

## [0.2.0] - 2026-07-30

### Added
- Binary v0.2.0（14→17 tools）：`akashic_libraries`（#13 membership views）、`akashic_person`（#14 人物聚合）、`akashic_files`（#18 多實體庫切換）；`akashic_search` 支援 `library` 過濾；index schema 版本機制；config schema v2（多檔案 registry，向後相容）。
- `person-search` skill（#14）：找人→消歧→聚合→追關係 workflow；需 akashic-mcp binary ≥ v0.2.0（`akashic_person` tool）。隨 akashic-mcp-v0.2.0 binary release 上架。

## 0.1.0 (2026-07-22)

- 首發：14 tools（7 讀 + 7 寫衍生層）；Akashic store 查詢/關係/圖形、person 解析逐候選 apply、Zotero 單向 pull。
