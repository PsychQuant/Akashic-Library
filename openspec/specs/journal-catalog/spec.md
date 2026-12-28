# journal-catalog Specification

## Purpose

How the list of a journal's articles is made: read issue by issue from the journal's own website, with a state for every issue, and compared with databases only afterwards.

## Requirements

### Requirement: The list of a journal's articles SHALL come from the journal's own website

`akashic-venue-works` SHALL take the list of issues from the journal's own page of all issues and the list of articles from the table of contents of each issue. OpenAlex and Crossref SHALL only be compared with that list afterwards, and every difference SHALL be looked up on the journal's website before anything is written; a difference that was looked up SHALL be recorded, and a new run SHALL look up only the others. The list from Crossref SHALL be read to its end, and nothing SHALL be written while its length differs from the total that the service reports. A DOI that the website prints SHALL be written only when Crossref shows the same work under it. Articles without a DOI, or with a DOI on one side only, SHALL be nominated by volume, issue, first page and title and listed for a person; they SHALL NOT be paired automatically, and a DOI SHALL NOT be taken from the database.

#### Scenario: OpenAlex knows an article that the website does not list

- **WHEN** the comparison finds a DOI that no table of contents has
- **THEN** the skill SHALL report it as a difference and SHALL NOT create the work from the database alone

##### Example: The skill has a section for the website and calls OpenAlex a comparison

- **GIVEN** `plugin/skills/akashic-venue-works/SKILL.md`
- **WHEN** the paragraphs that begin with `**篇目（期刊自己的網站）**` and `**階段 A（對照，API）**` are read
- **THEN** the first SHALL contain `references/journal-toc.md` and the second SHALL contain `不直接採用`

##### Example: The rule no longer says that the skill lags behind

- **GIVEN** the row `(c)` of 〈來源可靠度的排序〉 in `plugin/rules/source-of-truth-over-consent.md`
- **WHEN** it is read
- **THEN** it SHALL contain `期刊自己的網站` and SHALL NOT contain `不是現況`

#### Scenario: Only one side has a DOI

- **WHEN** the website prints no DOI for an article and Crossref has one
- **THEN** the pair SHALL be listed for a person and SHALL NOT be merged

##### Example: The comparison nominates without a DOI

- **GIVEN** the section 〈對照〉 of `plugin/skills/akashic-venue-works/references/journal-toc.md` and `references/site-access.md`
- **WHEN** they are read
- **THEN** the section SHALL contain `沒有 DOI，或只有一邊有 DOI`, `不自動配對`, `在匯入之前回期刊網站查完`, `total-results`, `查不到或對不上的列出來` and `differences.ndjson`, and `site-access.md` SHALL NOT contain `永遠先試`

---
### Requirement: Every issue SHALL have a state

The progress file SHALL hold one line for each issue that was read to its end or judged, with one of four states: `read`, `absent`, `empty` and `mismatch`. An issue without a line SHALL count as not read. `absent` SHALL mean that the website itself shows that the issue does not exist, with a note of what it showed and where; an issue that is only missing from the list SHALL NOT be `absent`. Only `read` and `absent` SHALL count as done, and a new run SHALL read the page of all issues again, add new issues, and open only the issues that are not done; an issue may be opened again to look up a difference. The report SHALL list the issues that are not done. A page SHALL count as `read` only when its whole issue heading (volume, issue, month and year) equals the entry in the list; the volume alone SHALL NOT be enough. The name of a special issue SHALL only stand for a number that the page does not print. An issue whose contents span several pages SHALL count as `read` only when every page was read and checked; a run that stops in between SHALL write no line for it and start again at its first page. An issue that was confirmed to have no articles SHALL count as `read` with a count of zero. The list of issues and the progress file SHALL be created in a fixed place before the first issue is read, and the list SHALL hold the full address, host included, of every issue that has one. The address of an article SHALL be kept whole, with its host and query. A new run SHALL finish a trial that was not finished and SHALL NOT repeat one that was.

#### Scenario: The run stops halfway

- **WHEN** the run stops and is started again
- **THEN** it SHALL open only the issues that have neither a `read` line nor an `absent` line

##### Example: The reference lists the four states

- **GIVEN** the section 〈每期的狀態〉 of `plugin/skills/akashic-venue-works/references/journal-toc.md`
- **WHEN** the first column of every data row of its table is read
- **THEN** it SHALL be `read`, `absent`, `empty`, `mismatch` in that order, and the section SHALL contain `沒有這一行`, `只是清單上沒列的不算` and `只有 `read` 與 `absent` 算完成`

##### Example: The progress file has a fixed place and the trial is done once

- **GIVEN** the sections 〈期別清單〉 and 〈開始前〉 of the reference
- **WHEN** they are read
- **THEN** the first SHALL contain `~/.cache/akashic-venue-works/<venue-key>/`, `讀第一期之前就建好`, `含主機` and `每次重跑先重讀一次`, and the second SHALL contain `已經有三期（或全部）是 `read`，就不再試`

#### Scenario: The tab still shows the previous issue

- **WHEN** the browser reports the new address and the page still holds the previous issue of the same volume
- **THEN** the issue SHALL NOT be recorded as `read`

##### Example: The reference compares the whole issue heading

- **GIVEN** `references/journal-toc.md`
- **WHEN** the sections 〈逐期讀〉 and 〈每期的狀態〉 are read
- **THEN** the first SHALL contain `不只比卷號`, and the row `read` of the second SHALL contain `卷期標題與清單完全相同`

#### Scenario: An issue has several pages of contents

- **WHEN** the run stops after the first of two pages of an issue
- **THEN** the issue SHALL NOT be recorded as `read`

##### Example: The read state needs every page

- **GIVEN** the row `read` of 〈每期的狀態〉
- **WHEN** it is read
- **THEN** it SHALL contain `每一頁都讀完` and `篇數 0`

---
### Requirement: The pages SHALL be read one at a time with random pauses

The reference SHALL say that the present terms of the website are read first, before the page of all issues is opened, that one tab is used and one page is opened at a time, that the pauses follow a truncated Cauchy distribution, and that any sign of suspicion stops the whole run. A stored note about a website SHALL only help to find its terms. A limit that the terms state SHALL be kept; the pages of contents have no other daily limit, and the limit on fetching full texts stays as it is. The run SHALL stop and ask before it reads when the terms do not allow it or are unclear, when a trial issue does not match (the newest, the middle and the oldest; all of them when there are fewer than three), and before a host is opened for the first time; an address that fails `akashic web-read url --file`, or whose host the user has not confirmed, SHALL NOT be used, and a redirect to another host SHALL stop the run; the rule in `web-access.md` on which addresses are opened SHALL allow the links of a table of contents on that condition.

#### Scenario: A run over several hundred issues

- **WHEN** the skill reads a journal's issues
- **THEN** it SHALL pause with `safari-browser wait --jitter cauchy` between two pages and SHALL NOT open pages in parallel

##### Example: The reference names the pause and the stop rule

- **GIVEN** the section 〈逐期讀〉 of `references/journal-toc.md`
- **WHEN** it is read
- **THEN** it SHALL contain `--jitter cauchy`, `一次一頁` and `中止條款`

#### Scenario: The terms of the website changed

- **WHEN** a website was read before and its terms now forbid automated reading
- **THEN** the run SHALL stop before it opens the page of all issues and ask the user

##### Example: The first step is the present terms

- **GIVEN** the section 〈開始前〉 of the reference
- **WHEN** it is read
- **THEN** its first step SHALL contain `使用條款`, `現在`, `停下來問使用者` and `第一次開一個主機之前，先列給使用者確認`; the section SHALL contain `主機沒有確認過的，都不開`; the section 〈開哪個網址〉 of `plugin/skills/akashic-bootstrap/references/web-access.md` SHALL contain `只開三種` and `使用者確認過的主機上`; and the section 〈逐期讀〉 SHALL contain `目錄頁沒有另外訂每天的上限`, `網站條款有上限時照條款` and `全文取檔的上限不變`

---
### Requirement: Field values SHALL be checked against the article itself

The skill SHALL say that the table of contents decides which articles exist and not whether a field value is right, and SHALL hand every article that has a DOI or an article page to `akashic-fetch-fulltext`; an access label in the table of contents SHALL NOT decide that. The values of the table of contents MAY be written first: this is the second of the two exceptions in rule 4 of `source-of-truth-over-consent`. A work in the catalogue without the tag `checked:fulltext` SHALL count as not checked, and the tag SHALL be added only after the values that the store holds were compared with the full text. A value that the full text contradicts SHALL be corrected with `akashic-verify-work` where it has a way to write it, and reported where it has none.

#### Scenario: The website misprints an author

- **WHEN** the full text of an article prints another name than the table of contents
- **THEN** the value of the full text SHALL win

##### Example: The skill has a section on checking with the full text

- **GIVEN** the section 〈目錄建好之後：逐篇以全文核對〉 of the skill
- **WHEN** it is read
- **THEN** it SHALL contain `akashic-fetch-fulltext`, `Thurstonb`, `akashic-verify-work`, `checked:fulltext`, `不用來決定要不要試` and `庫裡存的值`

---
### Requirement: What a catalogue collects SHALL be decided by content

The section 〈收錄邊界〉 SHALL classify an item by what it is. The heading under which the journal prints it SHALL only be a hint. A heading that does not tell SHALL be put to the user, and every excluded kind SHALL be reported with its count.

#### Scenario: A journal has a section called Report

- **WHEN** a journal prints research reports under the heading `Report`
- **THEN** the skill SHALL NOT exclude the whole heading

##### Example: The boundary goes by content

- **GIVEN** the section 〈收錄邊界〉 of `plugin/skills/akashic-venue-works/SKILL.md`
- **WHEN** the first column of every data row and the text are read
- **THEN** the table SHALL have exactly three rows, none SHALL contain `Report`, and the section SHALL contain `依內容分類` and `對不上的問使用者，不猜`

---
### Requirement: A new catalogue SHALL record where it was read from

A catalogue library that the skill creates SHALL have the address of the page of all issues as its `source`; an existing library SHALL keep its value. When every issue is done, the list of issues and the progress file SHALL be stored with `akashic store-source`, with the page of all issues as the origin and without the raw text of the articles' entries.

#### Scenario: The first catalogue read from a website

- **WHEN** the skill creates the catalogue library of a journal
- **THEN** its `source` SHALL be the address of the page of all issues

##### Example: Both ways to create it take the address of the page of all issues

- **GIVEN** `plugin/skills/akashic-venue-works/SKILL.md` and the section 〈存檔〉 of the reference
- **WHEN** they are read
- **THEN** the skill SHALL contain `source:"<「所有卷期」頁的網址>"` and `--source '<「所有卷期」頁的網址>'`, and the section SHALL contain `去掉「那一格的文字」的 `progress.ndjson` 副本`
