# journal-catalog Specification

## Purpose

How the list of a journal's articles is made: read issue by issue from the journal's own website, with a state for every issue, and compared with databases only afterwards.

## Requirements

### Requirement: The list of a journal's articles SHALL come from the journal's own website

`akashic-venue-works` SHALL take the list of issues from the journal's own page of all issues and the list of articles from the table of contents of each issue. OpenAlex and Crossref SHALL only be compared with that list afterwards, and a difference SHALL be looked up on the journal's website before anything is written.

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

---
### Requirement: Every issue SHALL have a state

The progress file SHALL hold one line for each issue that was opened, with one of three states: `read`, `empty` and `mismatch`. An issue without a line SHALL count as not read. Only `read` SHALL count as done, and a new run SHALL open only the issues that are not done. The report SHALL list the issues that are not done. A page SHALL count as `read` only when its whole issue heading (volume, issue, month and year) equals the entry in the list; the volume alone SHALL NOT be enough.

#### Scenario: The run stops halfway

- **WHEN** the run stops and is started again
- **THEN** it SHALL open only the issues that have no `read` line

##### Example: The reference lists the three states

- **GIVEN** the section 〈每期的狀態〉 of `plugin/skills/akashic-venue-works/references/journal-toc.md`
- **WHEN** the first column of its table is read
- **THEN** it SHALL be `read`, `empty`, `mismatch` in that order, and the section SHALL contain `沒有這一行`

#### Scenario: The tab still shows the previous issue

- **WHEN** the browser reports the new address and the page still holds the previous issue of the same volume
- **THEN** the issue SHALL NOT be recorded as `read`

##### Example: The reference compares the whole issue heading

- **GIVEN** `references/journal-toc.md`
- **WHEN** the sections 〈逐期讀〉 and 〈每期的狀態〉 are read
- **THEN** the first SHALL contain `不只比卷號`, and the row `read` of the second SHALL contain `卷期標題與清單完全相同`

---
### Requirement: The pages SHALL be read one at a time with random pauses

The reference SHALL say that the terms of the website are read first, that one tab is used and one page is opened at a time, that the pauses follow a truncated Cauchy distribution, and that any sign of suspicion stops the whole run.

#### Scenario: A run over several hundred issues

- **WHEN** the skill reads a journal's issues
- **THEN** it SHALL pause with `safari-browser wait --jitter cauchy` between two pages and SHALL NOT open pages in parallel

##### Example: The reference names the pause and the stop rule

- **GIVEN** the section 〈逐期讀〉 of `references/journal-toc.md`
- **WHEN** it is read
- **THEN** it SHALL contain `--jitter cauchy`, `一次一頁` and `中止條款`

---
### Requirement: Field values SHALL be checked against the article itself

The skill SHALL say that the table of contents decides which articles exist and not whether a field value is right, and SHALL hand the articles whose full text is available to `akashic-fetch-fulltext`.

#### Scenario: The website misprints an author

- **WHEN** the full text of an article prints another name than the table of contents
- **THEN** the value of the full text SHALL win

##### Example: The skill has a section on checking with the full text

- **GIVEN** the section 〈目錄建好之後：逐篇以全文核對〉 of the skill
- **WHEN** it is read
- **THEN** it SHALL contain `akashic-fetch-fulltext` and `Thurstonb`
