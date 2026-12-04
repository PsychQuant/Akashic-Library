## 1. 釘字測試先寫（修正前要失敗）

- [x] 1.1 Tests/AkashicCLITests/ArxivPublishedVersionProseTests.swift：新增列 2、3、4、5、6、7、9、10 的測試，並把列 1 點名的四支補成在自己那一列或那一段比。驗收：`swift test --filter ArxivPublishedVersionProseTests` 在 58c68557 的文字上 23 支裡 9 支失敗；列 1 的四支以刪掉對應句子的負例確認會紅

## 2. 程序與兩個 skill 的文字

- [x] 2.1 work-sources.md：第 0 步的取不到加 `familyName`、標題對不上改成待人工判定不擋查詢、比對範圍收窄；取號段加「四處都取不到」與晚到訊號的指引；〈找到時〉第 4 點改寫兩版頁數與補充資料 DOI 的時點。驗收：上面的測試除了讀 spec 的兩支都過
- [x] 2.2 akashic-fetch-fulltext/SKILL.md：第 1 步改指 work-sources.md 那一節的標題；第 5 步 note 補 Crossref 筆數；第 6 步戳記那一段改寫、加「取得檔之後才知道的 arXiv 訊號，在第 5 步存檔前補查」；第 7 步補充資料 DOI 不等檔、兩份頁數與 Crossref 筆數。驗收：同上
- [x] 2.3 akashic-bootstrap/SKILL.md：預印本書目那一項改名並寫姓氏與標題對不上的處置；結局那一項補 Crossref 筆數。驗收：同上

## 3. 紀錄與版號

- [x] 3.1 changelog 開頭改成現況、加修正輪 3 一節與量過表一列；plugin/CHANGELOG.md 加一行；版號表最後一列的摘要更新成守衛算出的值。驗收：封存後測試全過、`bash .githooks/run-guards.sh` 結束碼 0
