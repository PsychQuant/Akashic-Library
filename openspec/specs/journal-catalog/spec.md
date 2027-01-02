# journal-catalog Specification

## Purpose

How the list of a journal's articles is made: read issue by issue from the journal's own website, with a state for every issue, and compared with databases only afterwards.

## Requirements

### Requirement: The list of a journal's articles SHALL come from the journal's own website

`akashic-venue-works` SHALL take the list of issues from the journal's own page of all issues and the list of articles from the table of contents of each issue. OpenAlex and Crossref SHALL only be compared with that list afterwards, and every difference SHALL be looked up on the journal's website before a work is created. No work SHALL be created while an issue on the list is not done and the user has not agreed, for that issue by name, to go on without it, while a list from a database was not read to its end or its length differs from the total that the service reports, or while a difference has not been looked up. A DOI that the website prints SHALL be written only when Crossref shows the same title, authors and first page under it. Articles without a DOI, or with a DOI on one side only, SHALL be nominated by volume, issue, first page and title and listed for a person; they SHALL NOT be paired automatically, and a DOI SHALL NOT be taken from the database.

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
- **THEN** the section SHALL contain `沒有 DOI，或只有一邊有 DOI`, `不自動配對`, `在匯入之前回期刊網站查完`, `total-results` and `標題、作者與起始頁`, and `site-access.md` SHALL NOT contain `永遠先試`

#### Scenario: An issue cannot be read

- **WHEN** every other issue is done and one cannot be read
- **THEN** the skill SHALL ask the user about that issue before it creates a work, and the report SHALL name the issue and say why it was not read

##### Example: The skill asks for each issue

- **GIVEN** the section 〈匯入序〉 of `plugin/skills/akashic-venue-works/SKILL.md` and the section 〈存檔〉 of `references/journal-toc.md`
- **WHEN** they are read
- **THEN** each SHALL contain `逐期同意` and `為什麼讀不到`

---
### Requirement: Every issue SHALL have a state

The progress file SHALL hold one line for each issue that was read to its end or judged, with one of four states: `read`, `absent`, `empty` and `mismatch`. An issue without a line SHALL count as not read. `absent` SHALL mean that the website itself shows that the issue does not exist, or that a person looked and found the entry to be another entry of the list under an earlier name or address, with a note of what was seen and where; an issue that is only missing from the list SHALL NOT be `absent`. Only `read` and `absent` SHALL count as done, and a new run SHALL take the list again from every page of the index and open only the issues that are not done; an `absent` issue that has a link by then SHALL lose its line, a run that reads another page of all issues SHALL start from the beginning, and an issue may be opened again to look up a difference. The report SHALL list the issues that are not done. A page SHALL count as `read` only when its whole issue heading (volume, issue, month and year) equals the entry in the list, or is the heading that a person recorded as printed wrong by the website; the volume alone SHALL NOT be enough, and neither SHALL a heading that would be just as right for another entry of the list that the website shows or that is not done, nor any heading above an article that the tab showed before it was sent to the page, unless the page was loaded again since. The name of a special issue SHALL only stand for a number that the page does not print. An issue whose contents span several pages SHALL count as `read` only when every page was read and checked; a run that stops in between SHALL write no line for it and start again at its first page. An issue that was confirmed to have no articles SHALL count as `read` with a count of zero. The list of issues and the progress file SHALL be created in a fixed place before the first issue is read, and the list SHALL hold the full address, host included, of every issue that has one. The address of an article SHALL be kept whole, with its host and query.

#### Scenario: The run stops halfway

- **WHEN** the run stops and is started again
- **THEN** it SHALL open only the issues that have neither a `read` line nor an `absent` line

##### Example: The reference lists the four states

- **GIVEN** the section 〈每期的狀態〉 of `plugin/skills/akashic-venue-works/references/journal-toc.md`
- **WHEN** the first column of every data row of its table is read
- **THEN** it SHALL be `read`, `absent`, `empty`, `mismatch` in that order, and the section SHALL contain `沒有這一行`, `只是清單上沒列的不算` and `只有 `read` 與 `absent` 算完成`

##### Example: The progress file has a fixed place

- **GIVEN** the section 〈期別清單〉 of the reference
- **WHEN** it is read
- **THEN** it SHALL contain `~/.cache/akashic-venue-works/<venue-key>/`, `讀第一期之前就建好`, `含主機`, `每次重跑先重新取一次清單` and `每一頁都讀`

#### Scenario: The tab still shows the previous issue

- **WHEN** the browser reports the new address and the page still holds the previous issue of the same volume
- **THEN** the issue SHALL NOT be recorded as `read`

##### Example: The reference compares the whole issue heading

- **GIVEN** `references/journal-toc.md`
- **WHEN** the sections 〈逐期讀〉 and 〈每期的狀態〉 are read
- **THEN** the first SHALL contain `不只比卷號`, and the row `read` of the second SHALL contain `卷期標題與清單完全相同`

##### Example: The heading is right for two issues

- **GIVEN** two issues whose headings are the same by the layout, `Issue 4 (Part 1)` and `Issue 4 (Part 2)` of volume 33, or two entries `Supplement`, and a second page that shows the first issue at the first reading
- **WHEN** `read` runs, and runs again after a person looked at each page and accepted its heading
- **THEN** the first runs SHALL end with 5 and the state `mismatch`, and after that each of the two SHALL be `read` with the articles of its own page

##### Example: The heading of the page before was printed wrong

- **GIVEN** issue 90(4), whose page prints the heading of 90(3), followed on the list by 90(3), whose page still shows 90(4) at the first reading
- **WHEN** `read` runs and runs again, once with the heading of 90(4) accepted by a person in between and once without
- **THEN** 90(3) SHALL be `read` with the articles of its own page both times, and its page SHALL have been requested once

##### Example: An entry that the website does not show any more is in the tab

- **GIVEN** an entry that the website does not show any more and that is `read` with three articles, another entry with the same heading, and a run on the first that stopped because its page shows two articles
- **WHEN** `read` runs while the page of the other entry still shows the first at the first reading
- **THEN** the other entry SHALL be `read` with the articles of its own page

##### Example: The page before is there at both readings

- **GIVEN** two entries `Supplement` of volume 33 whose headings a person accepted, the second of which goes on to show the first until it is loaded again
- **WHEN** `read` runs
- **THEN** the exit code SHALL be 0, each of the two SHALL be `read` with the articles of its own page, and the page of the second SHALL have been requested twice

##### Example: A link that leads to another issue

- **GIVEN** a list on which the link of 90(2) leads to the contents of 90(1), with the heading of 90(1), and 90(2) is read first or second
- **WHEN** `read` runs three times
- **THEN** 90(1) SHALL be `read` with its articles, 90(2) SHALL be `mismatch`, and every other issue on the list SHALL be `read`

##### Example: The run stops between the two readings

- **GIVEN** issue 90(4), whose page prints the heading of 90(3), the page of 90(3) that goes on to show 90(4) until it is loaded again, and a run that ended with 1 between the two readings of that page
- **WHEN** `read` runs on 90(3)
- **THEN** it SHALL be `read` with the articles of its own page, and the note of the page before SHALL be gone when the tab is closed

##### Example: A human check on the page that is loaded again

- **GIVEN** two entries whose pages show the same articles, and a website that asks for a human check when the page of the second is loaded again
- **WHEN** `read` runs, and runs again after a person passed the check
- **THEN** the first run SHALL end with 3, and the second SHALL make the entry `read` without another request

##### Example: The tab goes back before the page is loaded again

- **GIVEN** two entries with one heading that a person accepted, the page of the second goes on to show the first until it is loaded again, and the tab is sent back to the first in the pause before that, once or both times
- **WHEN** `read` runs
- **THEN** after one time the second SHALL be `read` with the articles of its own page, and after both times the run SHALL end with 5 without a change to its line

##### Example: The tab goes to another issue between the two readings

- **GIVEN** three entries with one heading that a person accepted, and a tab that is sent to the third in the pause between the two readings of the second
- **WHEN** `read` runs
- **THEN** the second SHALL be `read` with the articles of its own page

#### Scenario: An issue has several pages of contents

- **WHEN** the run stops after the first of two pages of an issue
- **THEN** the issue SHALL NOT be recorded as `read`

##### Example: The read state needs every page

- **GIVEN** the row `read` of 〈每期的狀態〉
- **WHEN** it is read
- **THEN** it SHALL contain `每一頁都讀完` and `篇數 0`

---
### Requirement: The pages SHALL be read one at a time with random pauses

The reference SHALL say that the present terms of the website are read before the first issue is read, that one tab is used and one page is opened at a time, that the pauses follow a truncated Cauchy distribution, and that any sign of suspicion, a request for a human check included, stops the run. A stored note about a website SHALL only help to find its terms. A limit that the terms state SHALL be kept; the pages of contents have no other daily limit, and the limit on fetching full texts stays as it is. The run SHALL stop and ask before it reads when the terms do not allow it or are unclear, and when an issue does not match a second time. The address of the page of all issues SHALL come from the user or be confirmed by the user, for each website; the rule in `web-access.md` on which addresses are opened SHALL allow the links to issues, further pages, articles and terms on the host of that page. Every page SHALL pass the check of the landing host in `web-access.md` before it is read.

#### Scenario: A run over several hundred issues

- **WHEN** the skill reads a journal's issues
- **THEN** it SHALL pause with `safari-browser wait --jitter cauchy` between two pages and SHALL NOT open pages in parallel

##### Example: The reference names the pause and the stop rule

- **GIVEN** the section 〈逐期讀〉 of `references/journal-toc.md`
- **WHEN** it is read
- **THEN** it SHALL contain `--jitter cauchy`, `一次一頁`, `停下這一批，包括等人驗證的那幾種` and `再看頁碼`

#### Scenario: The terms of the website changed

- **WHEN** a website was read before and its terms now forbid automated reading
- **THEN** the run SHALL stop before it reads the first issue and ask the user

##### Example: The present terms are read before the first issue

- **GIVEN** the section 〈開始前〉 of the reference
- **WHEN** it is read
- **THEN** its numbered steps SHALL be `網站`, `使用條款` and `主機`; the second SHALL contain `讀第一期之前`, `現在` and `停下來問使用者`, and the third `落地主機檢查` and `EXPECT`; the section 〈開哪個網址〉 of `plugin/skills/akashic-bootstrap/references/web-access.md` SHALL contain `只開三種` and `使用條款，而且與使用者給的「所有卷期」頁在同一個主機上`; and the section 〈逐期讀〉 SHALL contain `目錄頁沒有另外訂每天的上限`, `網站條款有上限時照條款` and `全文取檔的上限不變`

---
### Requirement: Field values SHALL be checked against the article itself

The skill SHALL say that the table of contents decides which articles exist and not whether a field value is right, and SHALL hand every work whose record has a DOI to `akashic-fetch-fulltext`; an access label in the table of contents SHALL NOT decide that. The values of the table of contents MAY be written first: this is the second of the two exceptions in rule 4 of `source-of-truth-over-consent`. A work in the catalogue without the tag `checked:fulltext` SHALL count as not checked, and the tag SHALL be added only after the values that the store holds were compared with the bibliographic fields that the full text prints, DOI and PMID excepted. A value that the full text contradicts SHALL be corrected with `akashic-verify-work` where it has a way to write it, and reported where it has none.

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

A catalogue library that the skill creates SHALL have the address of the page of all issues as its `source`; an existing library SHALL keep its value. When every issue is done, or the user agreed for each one that is not to go on without it, the list of issues and the progress file SHALL be stored with `akashic store-source`, with the page of all issues as the origin.

#### Scenario: The first catalogue read from a website

- **WHEN** the skill creates the catalogue library of a journal
- **THEN** its `source` SHALL be the address of the page of all issues

##### Example: Both ways to create it take the address of the page of all issues

- **GIVEN** `plugin/skills/akashic-venue-works/SKILL.md` and the section 〈存檔〉 of the reference
- **WHEN** they are read
- **THEN** the skill SHALL contain `source:"<「所有卷期」頁的網址>"` and `--source '<「所有卷期」頁的網址>'`, and the section SHALL contain `akashic store-source`

---
### Requirement: The contents pages SHALL be read by the journal-toc command

`akashic journal-toc read` SHALL read the contents page of every issue on the list that is not done, in the order of the list, in one tab of the Safari profile that the caller names, one page at a time, with a pause between two pages that `safari-browser wait --jitter cauchy` makes, and with a pause before its first page when the last request for this folder was less than a minute ago. When the pause cannot run, the run SHALL stop. A page that the tab of this command already shows, and that was loaded less than an hour ago, SHALL be read without a new request; this holds for `list` too. Issues that were never tried SHALL come first; an issue that has a line, or at which an earlier run stopped, SHALL come after them, the one whose last try is the longest ago first, so that no page that cannot be read, and no number of them, keeps another from being read. Which try was earlier SHALL NOT be told by the clock. An issue at which a run stopped for a human check SHALL keep its place while the tab still shows the page at which it stopped and it was not read since. What a page returns SHALL be used only when the host that Safari reports before and after the reading is the host of the page of all issues, the text at the start of the page holds no stop signal, and the whole issue heading equals the entry in the list. A page whose heading differs SHALL be read once more, without a new request, after a pause; when it still differs the issue SHALL get the state `mismatch` without the articles of that page and the run SHALL stop. A heading that equals the entry SHALL be treated in the same way when it would also be right for another entry of the list that the website shows or that is not done: it does not tell which of the two the page is. Before the tab is sent to another address, the addresses of the articles that it shows SHALL be noted in the folder. The note SHALL be kept until such a page was requested once more, as said below, or the tab is closed. When an article on the first page of an issue is among them, the browser can still be drawing the page before, or two entries of the list can lead to the same contents: the page SHALL be read once more in the same way, and when that is still so it SHALL be requested once more, in the same tab and after a pause, and what it shows from then on SHALL count as its own, in a later run too. This SHALL come before the heading is judged, SHALL be said in the output with the name of the issue, and SHALL NOT stop the run. In a pause the tab can be sent to another page of the same website: before a second reading the run SHALL make sure that the tab is still at the page, and request the page when it is not. A request from another address SHALL NOT count as the page requested once more, and after two such requests the run SHALL stop without a change to the line of the issue. A heading that a person accepted for the issue (`mark --as wrong-heading`) SHALL be used as if it were equal, when the page shows that same heading at the second of two readings. The line SHALL keep the accepted heading and the note when any page of the issue needed it, and a reading that finds another heading, or the right one without an article, SHALL leave the judgement as it was and stop the run; the other heading SHALL be written down, so that a person who looks at the page can accept that one. When the page of an issue shows one article only, its fields SHALL be looked for in the part of the page around its link that holds no issue heading, no section heading, no page number and no link to a further page; a field that is not there SHALL be left empty. An issue with several pages of contents SHALL be read to the last page that its first page states. A page that states another number of its own, or a later page that shows no article that the pages before it did not show, SHALL be read once more after a pause; when it still does, or when it states another number of pages than the first, the run SHALL stop without a line for the issue. Articles SHALL be told apart by their full address, with what follows the `#`. A layout that names the links to further pages SHALL also name where a page states its number and how many there are. The line of an issue SHALL be written after its last page and SHALL replace an earlier line of the same issue, but the line of an issue that is done SHALL stay when a new reading finds no article or fewer articles than it holds, and the run SHALL stop. Two issues in a row without a single article, in one run, SHALL stop the run. Given a volume and a label, `read` SHALL read that one issue, also when it is done; when several entries have the same year, volume and label it SHALL refuse until the address of one of them is given too. A run that ends with exit code 0 SHALL say how many issues of the list are not done, and SHALL name those whose page showed no article. The command SHALL NOT write to the store.

#### Scenario: A run continues where an earlier one stopped

- **WHEN** the progress file already has a `read` line or an `absent` line for some issues
- **THEN** the run SHALL open only the others

##### Example: Only the issues that are not done are opened

- **GIVEN** a list of volume 90, issues 1, 2 and 3, and a progress file with a `read` line for issue 1
- **WHEN** `read` runs to its end
- **THEN** the browser SHALL have been sent to issue 2 and issue 3 and to no other page, the progress file SHALL hold one line for each of the three issues, and the exit code SHALL be 0

##### Example: A page that never opens does not hold back another

- **GIVEN** four issues, the first of which always answers with 404, and a second that this computer could not read at the second run
- **WHEN** `read` runs a third and a fourth time
- **THEN** the fourth run SHALL have opened the second issue before the first, and every issue but the first SHALL be `read`

##### Example: An issue that was read after its human check

- **GIVEN** two issues, the first of which asks for a human check and, after a person passed it, shows the heading of another issue
- **WHEN** `read` runs a second and a third time
- **THEN** the first SHALL be `mismatch` after the second run, and the second SHALL be `read` after the third, although the tab still shows the first

#### Scenario: The page shows another issue

- **WHEN** the heading on the page is not the heading of the issue that was opened
- **THEN** the articles on that page SHALL NOT be used

##### Example: The heading is wrong twice

- **GIVEN** issue 90(1), whose page shows `Volume 90 - Issue 3 - June 2025` at both readings
- **WHEN** `read` runs
- **THEN** the line of 90(1) SHALL have the state `mismatch`, the heading that was shown and no articles, the page SHALL have been requested once, and the exit code SHALL be 5

##### Example: The heading is right at the second reading

- **GIVEN** issue 90(1), whose page shows the heading of 90(3) at the first reading and its own heading at the second
- **WHEN** `read` runs
- **THEN** the line of 90(1) SHALL have the state `read` and the articles of the second reading

##### Example: A special issue prints its number beside its name

- **GIVEN** the entry `Issue 2 (Special Issue on Forecasting) June 2022` of volume 87 and a page whose large heading is the name and whose small one is `Volume 87 - Issue 2 - June 2022`
- **WHEN** `read` runs with the built-in layout of Cambridge Core
- **THEN** the line SHALL have the state `read`

#### Scenario: The contents span two pages

- **WHEN** the page states that it is page 1 of 2
- **THEN** the issue SHALL be `read` only after page 2 was read too

##### Example: Twenty-six articles on two pages

- **GIVEN** an issue with 20 articles on `Page 1 of 2` and 6 articles on `Page 2 of 2`
- **WHEN** `read` runs
- **THEN** the line SHALL have the state `read` and a count of 26

##### Example: The run stops before the second page

- **GIVEN** the same issue, and a second page that shows a stop signal
- **WHEN** `read` runs
- **THEN** the progress file SHALL hold no line for the issue

##### Example: The second page brings nothing new

- **GIVEN** an issue whose second page states `Page 2 of 2` and still shows the 20 articles of the first, once at the first reading and once at both readings
- **WHEN** `read` runs against each
- **THEN** the first SHALL have the state `read` and a count of 26, and the second SHALL have no line and the exit code 5

##### Example: The second page states another number of pages

- **GIVEN** an issue whose first page states `Page 1 of 2` and whose second states `Page 2 of 3`
- **WHEN** `read` runs
- **THEN** the progress file SHALL hold no line for the issue and the exit code SHALL be 5

#### Scenario: The layout finds no articles

- **WHEN** the headings are right and no article is found in two issues in a row
- **THEN** the run SHALL stop and a person SHALL look

##### Example: Two empty issues in a row

- **GIVEN** a list of four issues whose pages have the right headings and no article that the layout finds
- **WHEN** `read` runs
- **THEN** two lines SHALL have the state `empty`, the third issue SHALL NOT be opened, and the exit code SHALL be 5

##### Example: One issue without an article is left

- **GIVEN** a list of three issues, the second of which has the right heading and no article
- **WHEN** `read` runs to its end
- **THEN** the exit code SHALL be 0 and the output SHALL say that one issue is left and name it

##### Example: One file holds the whole issue

- **GIVEN** an issue whose three articles link to `90-1.pdf#page=1`, `90-1.pdf#page=11` and `90-1.pdf#page=21`
- **WHEN** `read` runs
- **THEN** the line SHALL hold three articles with these three addresses

##### Example: An issue with one article that lacks its fields

- **GIVEN** an issue with one article that prints no authors, no pages and no DOI, on a page that prints those of other articles in a list beside it
- **WHEN** `read` runs
- **THEN** the line SHALL hold the article with its title, address and section, and without authors, pages and DOI

#### Scenario: Two pages follow each other

- **WHEN** a page was requested
- **THEN** there SHALL be a pause before the next request

##### Example: The pause does not run

- **GIVEN** a `safari-browser` that refuses `--jitter`
- **WHEN** `read` runs on two issues
- **THEN** the second issue SHALL NOT be requested and the exit code SHALL be 1

##### Example: A run begins right after another one

- **GIVEN** three runs with `--max 1`, the second 20 seconds after the first and the third an hour later
- **WHEN** they run
- **THEN** there SHALL be one pause, before the page of the second run

#### Scenario: One issue is read again

- **WHEN** the caller gives a volume and a label
- **THEN** only that issue SHALL be read

##### Example: A finished issue is read again

- **GIVEN** four issues with the state `read`
- **WHEN** `read --volume 90 --label "Issue 2 April 2025"` runs
- **THEN** only the page of 90(2) SHALL be requested and its line SHALL hold what the page shows now

##### Example: The second reading finds nothing

- **GIVEN** an issue with the state `read` and one article, whose page now shows another heading, or no article
- **WHEN** `read` runs on that issue
- **THEN** the line SHALL stay as it was and the exit code SHALL be 5

##### Example: The second reading finds fewer articles

- **GIVEN** an issue with the state `read` and 26 articles, whose page now shows 2
- **WHEN** `read` runs on that issue
- **THEN** the line SHALL stay as it was, the message SHALL give both numbers, and the exit code SHALL be 5

##### Example: An issue that a person judged to have no articles

- **GIVEN** an issue that `mark --as no-articles` recorded with a note
- **WHEN** `read` runs on that issue while its page shows no article, or another heading, and again while it shows two articles
- **THEN** the line SHALL stay with its note and the exit code SHALL be 5, and the last run SHALL replace the line

##### Example: One of two entries with the same name

- **GIVEN** a list with two entries `Supplement` of 2025, volume 90
- **WHEN** `read` runs with that volume and label, and again with the address of the second
- **THEN** the first run SHALL end with 64 and say how to give the address, and the second SHALL open the second entry and no other

#### Scenario: The website printed a wrong heading

- **WHEN** a person looked at the page and recorded that the heading is wrong
- **THEN** the articles of that page SHALL be used

##### Example: A person says that the page is right

- **GIVEN** the issue 90(1) with the state `mismatch` and the heading of 90(3), and a person who ran `mark --as wrong-heading` with a note
- **WHEN** `read` runs again and the page shows the same heading
- **THEN** the line SHALL have the state `read`, the articles, the heading of 90(3) and the note

##### Example: The accepted heading is not there for once

- **GIVEN** an issue whose wrong heading a person accepted, and a page that shows the heading of another issue at both readings
- **WHEN** `read` runs
- **THEN** the exit code SHALL be 5 and the line SHALL stay with its heading and its note

##### Example: Only the first of two pages has the wrong heading

- **GIVEN** an issue whose wrong heading a person accepted, whose first page shows that heading and whose second page shows the right one
- **WHEN** `read` runs on it twice
- **THEN** the line SHALL be `read` both times, with the articles of both pages, the accepted heading and the note

##### Example: The website printed another wrong heading later

- **GIVEN** an issue whose wrong heading a person accepted, and a page of the same issue that now has another misprint in its heading
- **WHEN** `read` runs, `mark --as wrong-heading` runs, and `read` runs again
- **THEN** the first SHALL end with 5, the mark SHALL accept the heading that the page shows now, and the last run SHALL make the issue `read`

##### Example: Two entries lead to the same contents

- **GIVEN** two entries `Supplement` of volume 33 whose headings a person accepted and whose pages show the same two articles
- **WHEN** `read` runs, and then `check`
- **THEN** both SHALL be `read` with the two articles, the page of the second SHALL have been requested twice and the output SHALL have said so once, and `check` SHALL list the DOIs of both articles under the two entries

---
### Requirement: A layout SHALL hold what differs between websites

Everything about the pages that differs between websites SHALL be in a layout: the selectors of the links to issues, of the headings, of the articles and of their fields, the patterns that take a value out of a text, and the template of the issue heading. A layout SHALL NOT hold JavaScript, and a field that the command does not know SHALL be refused by name. A layout that is part of the command SHALL belong to a website whose pages were read, and SHALL NOT hold anything that belongs to one journal. A layout that says where a page states its number SHALL give a selector and a pattern for the number of the page and for how many there are, also when it does not say where the links to further pages are. When a page states that there is more than one and the layout does not name those links, the run SHALL stop without a line for the issue and SHALL name the missing field. For another website the caller SHALL give a layout file. The layout of a run SHALL be kept beside its progress file, so that a later run reads the pages in the same way.

#### Scenario: A journal on a website that was read before

- **WHEN** the caller names the built-in layout
- **THEN** no layout file SHALL be needed

##### Example: The built-in layouts are those of websites that were read

- **GIVEN** the command without a layout file
- **WHEN** `akashic journal-toc layout` runs
- **THEN** it SHALL print `cambridge-core` and no other name

#### Scenario: A journal on another website

- **WHEN** the caller gives a layout file
- **THEN** the pages SHALL be read with it

##### Example: A mistyped field is refused by name

- **GIVEN** a copy of the built-in layout with the field `article` of `issue` written as `articles`
- **WHEN** `akashic journal-toc layout --check <file>` runs
- **THEN** the exit code SHALL be 64 and the message SHALL contain `articles`

##### Example: Another website is read with a layout file

- **GIVEN** a layout file for a made-up publisher with its own selectors, its own heading template `Vol. {volume} {label}` and the DOI inside the address of the article
- **WHEN** `list` and `read` run against the pages of that publisher
- **THEN** the articles SHALL have the titles, authors, page ranges and DOIs of those pages

#### Scenario: The layout does not find the further pages

- **WHEN** a page states that it is one of several and the layout does not say where the links to the others are
- **THEN** the issue SHALL NOT be recorded as `read`

##### Example: A page that says it is one of two

- **GIVEN** the built-in layout without `issue.more`, and an issue whose page has 20 articles and states `Page 1 of 2`, or `Page 1 of 1`
- **WHEN** `read` runs against each
- **THEN** the first SHALL have no line, the exit code SHALL be 5 and the message SHALL contain `issue.more`, and the second SHALL be `read`

##### Example: A position that cannot give the number of pages

- **GIVEN** the built-in layout without `issue.more`, whose `issue.position` has no selector, no pattern, or a pattern with one group
- **WHEN** the layout is checked
- **THEN** it SHALL be refused and the message SHALL contain `issue.position`

---
### Requirement: The list of issues SHALL come from every page of the index

`akashic journal-toc list` SHALL read the page of all issues, and its further pages when it has any, and SHALL write each issue with its year, volume, label and full address. Two entries SHALL be one only when all four are the same. A further page that shows no issue that the pages before it did not show SHALL be read once more after a pause, and when it still does the command SHALL stop with the files as they were. Run again, it SHALL take the list anew: an issue that the website now has SHALL be added, the lines of the progress file SHALL stay, and an `absent` issue that has a link by then SHALL lose its line. An issue that was on the list and is not on the page this time SHALL stay on the list, recorded as not shown, and SHALL be named in the output. No line SHALL be given to an issue that it was not read from. Whether two entries are the same issue SHALL be decided by their words alone: the year, the volume and every word of the label are the same, and only the place of the number in the label, punctuation, letter case and the kind of hyphen do not count. The command SHALL NOT take two entries for one because they differ only in a month, in a name in parentheses or in the way a part is written. An issue of the old list SHALL be replaced by one of the new list, and its line SHALL take the year, volume, label and address of that one, only when the two are the same issue and either have the same address, or have a number and are each the only such entry of their list. An entry that was recorded as `absent` without an address SHALL be dropped with its line when the new list has an entry that may be that issue. Every other issue of the old list SHALL stay. After the first list the folder SHALL have a progress file. It SHALL refuse a page of all issues other than the one the folder began with, and it SHALL refuse a link to an issue on another host; in both cases the files SHALL stay as they were.

#### Scenario: The journal published another issue

- **WHEN** the list is taken again after some issues were read
- **THEN** only the new issue SHALL be left to read

##### Example: One more issue than last time

- **GIVEN** a folder with two issues on the list, both `read`, and a page of all issues that now shows three
- **WHEN** `list` runs again
- **THEN** the list SHALL hold three issues, the progress file SHALL hold the same two lines, and `check` SHALL name the third as not read

##### Example: An absent issue has a link now

- **GIVEN** an issue without an address that a person marked `absent`, and a page of all issues that now links to it
- **WHEN** `list` runs again
- **THEN** the issue SHALL have the address and the progress file SHALL hold no line for it

##### Example: The address of an issue changed

- **GIVEN** an issue with the state `read` and a page of all issues that shows the same year, volume and label with another address
- **WHEN** `list` runs again
- **THEN** the list and the progress file SHALL each hold the issue once, with the new address, and `check` SHALL NOT list it

##### Example: The website writes a label in another way

- **GIVEN** an issue `Issue 1 March 2025` with the state `read`, and a page that gives the same address the label `March 2025, issue 1`; and an issue `Issue 1` with the state `read`, and a page that gives its address the label `Issue 1 March 2025`
- **WHEN** `list` runs on each
- **THEN** the first SHALL keep its line, and the second SHALL have to be read again, after which `check` SHALL count one issue and name both entries

#### Scenario: The folder belongs to another page of all issues

- **WHEN** the caller gives another page of all issues for the same folder
- **THEN** the command SHALL refuse

##### Example: The address of the index changed

- **GIVEN** a folder that began with one page of all issues
- **WHEN** `list` runs with another one
- **THEN** the exit code SHALL be 64, the browser SHALL NOT have been used, and the files SHALL stay as they were

#### Scenario: The page shows fewer issues than before

- **WHEN** an issue of the list is not on the page
- **THEN** it SHALL NOT be lost

##### Example: Two of four issues are missing

- **GIVEN** a list of four issues and a page of all issues that shows only the first two
- **WHEN** `list` runs again
- **THEN** the list SHALL still hold four issues, the output SHALL name the last two, and `check` SHALL list those that are not done

#### Scenario: An address or a name is used again

- **WHEN** the page of all issues gives an address or a name that an issue of the old list had
- **THEN** the line of an issue SHALL NOT be counted for another one

##### Example: The address of one issue is given to the next

- **GIVEN** a list whose address `current` belongs to 90(3), which is `read`, and a page on which `current` belongs to 90(4), with and without a new address for 90(3)
- **WHEN** `list` runs again
- **THEN** `check` SHALL list 90(4) as not read, and 90(3) SHALL be on the list with its articles

##### Example: Two entries with the same name

- **GIVEN** a list with two entries `Supplement` of volume 33, one or both of them `read`, and a page that shows one of them, or one with a third address
- **WHEN** `list` runs again
- **THEN** both entries SHALL stay on the list, each with its own line, `check` SHALL list those that were not read, and a further run of `list` SHALL be able to read the files

##### Example: Two issues link to the same address

- **GIVEN** a page on which 90(1) and 90(2) link to the same address
- **WHEN** `list` runs
- **THEN** the list SHALL hold both, and after `read` only the one whose heading the page shows SHALL have the state `read`

##### Example: The address of one part is given to another

- **GIVEN** an issue 90(3) with `(Part One)`, `(Part 1: Theory)`, `(Supp. 1)`, `(Part 1 of 2)` or `(Part 1)` in its label, which is `read`, and a page on which its address, or another one, belongs to the other part
- **WHEN** `list` runs again
- **THEN** `check` SHALL list the other part as not read, and the first SHALL stay on the list with its articles

#### Scenario: The index has several pages

- **WHEN** a further page brings nothing new
- **THEN** the list SHALL NOT be taken for complete

##### Example: A further page brings no new issue

- **GIVEN** a page of all issues whose second page shows the issues of the first at both readings
- **WHEN** `list` runs
- **THEN** the exit code SHALL be 5, the message SHALL name the page, and no list SHALL have been written

---
### Requirement: A stop SHALL tell what this computer could not do from what the website signalled

The exit code of `list` and `read` SHALL be 0 when the work is done or the given number of issues was read, 1 when this computer could not read a page, 2 when the website shows a sign of suspicion that ends the batch, 3 when the journal's website or a known verification service asks for a human check, 4 when the tab is on another host, 5 when a person has to look at a page, and 64 when the call is wrong. The words of a human check on any other host, or on a login page, SHALL be a sign of suspicion, and the message SHALL NOT ask for anything to be done on that page. A login page on the host of the journal to which the website sent the tab SHALL be a sign of suspicion also without such words; the page of all issues and the pages of the issues on the list SHALL NOT be taken for one by their addresses. A page SHALL count as loaded when it says that it is complete, was not answered with an error status and has more than 200 characters of text; a page that is loaded again SHALL NOT count as loaded while the tab still shows what it showed before, and the status and the text of what it showed before SHALL NOT be judged. An error status SHALL give 5, and so SHALL a page that says that it is complete and, after another pause, still has no more than 200 characters of text. Only what this computer could not do SHALL be tried again: the one page that failed, in the same tab, after a wait that grows from one to ten minutes, and at most seven times in a row. A tab that was opened and has not appeared SHALL be waited for, and no second one SHALL be opened in the same run. A sign of suspicion, a human check and another host SHALL NOT be tried again, and the tab SHALL stay open. The next run SHALL first look at that tab, without a request, and SHALL stop again while the sign is still there. Every time before the tab is sent to another page or loaded again the command SHALL look at it in the same way. The command knows its tab by a mark at the end of the address. When no tab carries the mark any more, the run SHALL end without another request: with 2 when a tab of the profile is on a known verification service, and otherwise with 5, with a message that says that the tab was closed or was sent to another page by the website. The command SHALL NOT infer from the number or the place of the other tabs where its own tab went, and SHALL NOT name their addresses. What `safari-browser` prints SHALL be passed on as its one line of error, without the query of an address and without the text of a dialog. An address to which the website sent the tab, a link that is refused, and an address of the caller that is refused, SHALL be printed without its query and without a name or password. A run SHALL also stop with 64 when another run uses the folder or a file in it cannot be read, and with 5 when two tabs carry the mark or when the list or an issue has more than 200 pages.

#### Scenario: This computer is busy

- **WHEN** the tab does not reach the page in time
- **THEN** the run SHALL wait and try the same issue again

##### Example: The tab arrives at the third try

- **GIVEN** an issue whose page does not arrive in time twice and arrives the third time
- **WHEN** `read` runs
- **THEN** the run SHALL have waited twice, the second time longer than the first, and the exit code SHALL be 0

##### Example: The computer stays busy

- **GIVEN** a page that never arrives
- **WHEN** `read` runs
- **THEN** the exit code SHALL be 1 and the progress file SHALL hold no line for that issue

##### Example: The first tab appears late

- **GIVEN** a first tab that appears only after the run has begun to wait
- **WHEN** `read` runs
- **THEN** one tab SHALL have been opened, the page SHALL have been requested once, and the exit code SHALL be 0

##### Example: The first tab appears during the wait

- **GIVEN** a first tab that appears while the run waits before its second try, and three issues
- **WHEN** `read` runs
- **THEN** each issue SHALL have been requested once, and the exit code SHALL be 0

##### Example: An old page is loaded again and the website is slow

- **GIVEN** a tab that shows the page of all issues as it was two hours ago, with three issues, and a website that answers the new request late, with four
- **WHEN** `list` runs
- **THEN** the list SHALL hold four issues

##### Example: The website does not answer when an old error page is loaded again

- **GIVEN** a tab that shows an error page, or a page of a few words, from two hours ago, and a website that does not answer the new request
- **WHEN** `read` runs
- **THEN** the exit code SHALL be 1 and the message SHALL NOT hold the status of the old page

#### Scenario: The website is suspicious

- **WHEN** the text at the start of the page holds a stop signal
- **THEN** the run SHALL end at once

##### Example: A human check and a block have different exit codes

- **GIVEN** one page that says `verify you are human` and another that says `too many requests`
- **WHEN** `read` runs against each
- **THEN** the exit codes SHALL be 3 and 2, no further page SHALL have been opened, and the tab SHALL still be open

##### Example: The sign is still there at the next run

- **GIVEN** a run that ended with exit code 3 and a tab that still shows the same page
- **WHEN** `read` runs again
- **THEN** the exit code SHALL be 3 and the browser SHALL NOT have been sent to any page

##### Example: The tab ends up on another host

- **GIVEN** an issue page that sends the tab to another host
- **WHEN** `read` runs
- **THEN** the exit code SHALL be 4 and nothing of that page SHALL be written

##### Example: Words of a human check on another host

- **GIVEN** an issue page that redirects to such a host, whose page says `Verify you are human`
- **WHEN** `read` runs
- **THEN** the exit code SHALL be 2 and the message SHALL name the host and SHALL NOT ask for the check to be done

##### Example: The website answers with an error

- **GIVEN** issue pages that the website answers with the status 400, 404, 500 and 503
- **WHEN** `read` runs against each
- **THEN** the exit code SHALL be 5, the page SHALL have been requested once, the message SHALL hold the status, and the next run SHALL read the other issues before it comes back to this one

##### Example: A short page without a status

- **GIVEN** an issue page that is complete, gives no status and has only the text `404 Not Found`, `Service Unavailable` or none
- **WHEN** `read` runs against each
- **THEN** the exit code SHALL be 5, the page SHALL have been requested once, and the next run SHALL read the other issues before it comes back to this one

##### Example: The title of an article looks like a sign

- **GIVEN** an issue page with an article whose title holds the words of a human check, and a person who closes the tab
- **WHEN** `read` runs again
- **THEN** the other issues SHALL be read first, and then the exit code SHALL be 3

##### Example: A human check on the second page of an issue

- **GIVEN** two issues, the first of which asks for a human check on its second page, and a person who passes the check
- **WHEN** `read` runs again
- **THEN** the first issue SHALL be read from its first page before the second issue, and the exit code SHALL be 0

##### Example: A login page

- **GIVEN** an issue whose address leads to a login page on the journal's host, with and without the words of a human check
- **WHEN** `read` runs
- **THEN** the exit code SHALL be 2, the page SHALL have been requested once, the message SHALL NOT ask for anything to be done there nor print the query of the address, and a further run of `read` or `list` SHALL end with 2 without a request

##### Example: The tab goes to a login page during the pause

- **GIVEN** a tab that during the pause between two issues comes to a login page on the journal's host, without the words of a human check
- **WHEN** `read` runs
- **THEN** the exit code SHALL be 2 and the second issue SHALL NOT have been requested

#### Scenario: The tab of the run is gone

- **WHEN** no tab carries the mark of the run any more
- **THEN** the run SHALL end without another request

##### Example: The person closed the tab

- **GIVEN** a person who closes the tab after the first issue was read
- **WHEN** `read` goes on, and runs once more
- **THEN** the exit code SHALL be 5, and the next run SHALL read the other issues in a new tab

##### Example: A script sends the tab to a verification service

- **GIVEN** an issue page whose script sends the tab to a known verification service, so that the mark is gone, once in the first tab and once at the second issue
- **WHEN** `read` runs
- **THEN** the exit code SHALL be 2, that page SHALL have been requested once, no second tab SHALL have been opened, and the message SHALL name the host

##### Example: A script sends the tab to another host

- **GIVEN** the second issue page, whose script sends the tab to a host that is neither the journal's nor a known verification service
- **WHEN** `read` runs
- **THEN** the exit code SHALL be 5, that page SHALL have been requested once, and the message SHALL NOT name the host

##### Example: Other tabs of the person do not change what is said

- **GIVEN** the same two kinds of page, and a person who opens, closes or moves another tab at that moment
- **WHEN** `read` runs
- **THEN** the exit codes SHALL be 2 and 5 as without the person

##### Example: The tab on the verification service is still open at the next run

- **GIVEN** a run that ended with exit code 2 because a script sent the tab to a verification service
- **WHEN** `read` runs again while that tab is open
- **THEN** the exit code SHALL be 2, and nothing SHALL have been requested or opened

#### Scenario: The tab is looked at before it is sent on

- **WHEN** the tab is about to be sent to another page
- **THEN** a sign on it SHALL stop the run

##### Example: The tab changed during the pause

- **GIVEN** a tab that during the pause between two issues comes to a verification service, to another host, or to a human check on the journal's website
- **WHEN** `read` runs against each
- **THEN** the exit codes SHALL be 2, 4 and 3, and the second issue SHALL NOT have been requested

---
### Requirement: The check SHALL list what is not done and what may be misread

`akashic journal-toc check` SHALL work on the files alone. It SHALL list every issue of the list that is neither `read` nor `absent`, with the ones that have no line among them, and its exit code SHALL be 1 while there is one. Every entry of a list SHALL be judged by itself, also when two entries have the same number. It SHALL list, as hints, the articles without a DOI, without page numbers, without authors or without a title, the only article of an issue, the second article of an issue that prints the same DOI, the titles that hold the source of a formula, and the places inside an issue where the page numbers do not join. One blank page before an article that begins on an odd page SHALL NOT be listed: that is how a journal begins an article on a right-hand page. A DOI under two different issues SHALL be listed as a contradiction, with the entries that print it; two entries of two websites that have the same year, volume and number, one of which has every article of the other, SHALL NOT be listed for that. The address of an article under two different issues of one website SHALL be listed too, with those entries, unless every one of them prints the same DOI there. The issues that are `read` without an article SHALL be listed with their notes. It SHALL also list the lines whose issue is not on the list, and the issues that the website did not show when the list was last taken. Given the folders of two websites of one journal, an issue with a number that each of them has once SHALL be listed as one issue seen twice, and a DOI that both print under that issue SHALL NOT be a contradiction. Whether two entries are the same issue SHALL be decided by their words alone, as for the list. Such an issue SHALL be done on both websites when it is `read` with an article on one; `absent`, or `read` without an article, on one SHALL NOT make it done on the other. Two entries in other words, or without a number, SHALL both have to be read. When both are `read`, have the same year, volume and number, and every single article of one is among those of the other, by its DOI or by its address, they SHALL be counted as one issue and both names SHALL be listed; on one website only when it does not show one of the two any more, so that two entries which the website shows, with the same DOI, stay a contradiction. With `--json` the command SHALL print the same as JSON, with the same exit code. The month of the issue, the online date and the digits of a DOI SHALL be kept as the page prints them and SHALL NOT be derived from one another or compared.

#### Scenario: A year has more issues than usual

- **WHEN** the list has an issue that the progress file does not
- **THEN** it SHALL be listed as not read

##### Example: The fifth issue of volume 90

- **GIVEN** a list of 90(1) to 90(5) and `read` lines for 90(1) to 90(4)
- **WHEN** `check` runs
- **THEN** it SHALL list 90(5) as not read and its exit code SHALL be 1

##### Example: A mismatch is not done

- **GIVEN** the same list with a fifth line of the state `mismatch`
- **WHEN** `check` runs
- **THEN** it SHALL list 90(5) as not done and its exit code SHALL be 1

#### Scenario: The journal changed its publisher

- **WHEN** two websites have the same issue
- **THEN** the overlap SHALL be told from a contradiction

##### Example: One issue on two websites

- **GIVEN** two folders that both have `89(4)`, December 2024, with the DOI `10.1007/s11336-024-10005-6` and different online dates
- **WHEN** `check` runs over both
- **THEN** it SHALL list 89(4) once as seen on two websites and SHALL list no contradiction

##### Example: One DOI under two issues

- **GIVEN** one folder where 89(4) and 90(1) print the same DOI
- **WHEN** `check` runs
- **THEN** it SHALL list that DOI with both issues as a contradiction

##### Example: Absent on one website and not read on the other

- **GIVEN** two folders that both have 33(4), `absent` in the first and without a line in the second
- **WHEN** `check` runs over both
- **THEN** it SHALL list 33(4) as not read and its exit code SHALL be 1

##### Example: A special issue has parentheses inside its name

- **GIVEN** one folder with `Issue 4 (Measures in the (PROMIS) Initiative) December 2022`, which is `read`, and another with `Issue 4 December 2022` of the same volume
- **WHEN** `check` runs over both, before and after the second is `read` with the same DOI
- **THEN** it SHALL list the second as not read before, and after it SHALL count one issue, list both names as one issue on two websites, and list no contradiction

##### Example: Two parts in parentheses on two websites

- **GIVEN** one folder with `Issue 4 (Part 1)`, which is `read`, and another with `Issue 4 (Part 2)` of the same volume, which is not, and the same with the parts written `Part One`, `Pt. 1`, `Supp. 1`, `Part 1 of 2` and `Part 1: Theory`
- **WHEN** `check` runs over both
- **THEN** it SHALL list the second as not read

##### Example: No articles on one website and not read on the other

- **GIVEN** two folders that both have 33(4), in the first `read` without an article and with a note, and in the second without a line
- **WHEN** `check` runs over both
- **THEN** it SHALL list 33(4) as not read, and SHALL print the note

##### Example: A supplement on two websites

- **GIVEN** two folders that both have `Supplement` of volume 33, which is `read` in the first
- **WHEN** `check` runs over both, before and after the second is `read` with the same DOI
- **THEN** it SHALL list the second as not read before, and after it SHALL count one issue

##### Example: An article that only one of two parts has

- **GIVEN** one folder with `Issue 4 (Part 1)`, which holds an article with the DOI of an editorial and one without a DOI, and another with `Issue 4 (Part 2)`, which holds the same editorial and another article
- **WHEN** `check` runs over both
- **THEN** it SHALL count two issues and SHALL list the DOI of the editorial as a contradiction with both parts

##### Example: One website has two parts and the other has one issue

- **GIVEN** one folder with `Issue 4 (Part 1)` and `Issue 4 (Part 2)`, and another with `Issue 4`, which holds the articles of both
- **WHEN** `check` runs over both, and again when both parts hold the articles of the first
- **THEN** it SHALL list no contradiction at first, and then one that names the two parts

##### Example: One address under two issues

- **GIVEN** one folder where 90(3) and 90(4) have an article with the same address, and at least one of the two prints no DOI, once alone and once beside 90(1), which prints the DOI of the other at another address
- **WHEN** `check` runs
- **THEN** it SHALL list that address with both issues each time; when both print the same DOI it SHALL list the DOI and not the address

#### Scenario: The page numbers leave a gap

- **WHEN** an article does not begin on the page after the one before it
- **THEN** the place SHALL be listed, unless the gap is a blank page before an odd page

##### Example: A blank page before an article on an odd page

- **GIVEN** three issues, where an article that ends on page 11 is followed by one on page 13, one that ends on page 12 by one on page 14, and one that ends on page 12 by one on page 15
- **WHEN** `check` runs over each
- **THEN** it SHALL list nothing for the first and one place for each of the others

#### Scenario: The dates differ

- **WHEN** the online date of an article is before or after the month of its issue
- **THEN** the article SHALL stay in the issue

##### Example: Online dates on both sides of the issue

- **GIVEN** 90(2), April 2025, with one article online on 3 January 2025 and the DOI `10.1017/psy.2024.25`, and one online on 13 June 2025
- **WHEN** `check` runs
- **THEN** both articles SHALL be counted, no hint SHALL name a date, and the progress file SHALL hold both online dates as they were printed

#### Scenario: Two entries have the same number

- **WHEN** a list has two entries with the same volume and number
- **THEN** each SHALL be an issue of its own

##### Example: Two parts of one number

- **GIVEN** a list with `Issue 4 Part 1 December 1968` and `Issue 4 Part 2 December 1968` of volume 33, of which the first is `read`
- **WHEN** `check` runs
- **THEN** it SHALL list the second as not read and its exit code SHALL be 1; when both are `read` and print the same DOI, it SHALL list that DOI as a contradiction

##### Example: The volumes were numbered anew

- **GIVEN** a journal with a volume 1, issue 1 of 1936, which is `read`, and another of 2001, which is not
- **WHEN** `check` runs
- **THEN** it SHALL list the issue of 2001 as not read

#### Scenario: A page prints what it should not

- **WHEN** a value on a page is not what such a value looks like
- **THEN** the check SHALL still run to its end

##### Example: One DOI twice in one issue

- **GIVEN** an issue with two articles that print the same DOI
- **WHEN** `check` runs
- **THEN** it SHALL count two articles and SHALL list the second one

##### Example: A page number with nineteen digits

- **GIVEN** an article with the page number `9223372036854775807`, followed by one with `5-6`
- **WHEN** `check` runs
- **THEN** its exit code SHALL be 0

#### Scenario: A program reads the check

- **WHEN** the caller gives `--json`
- **THEN** the output SHALL be JSON

##### Example: The check in JSON

- **GIVEN** a folder with one issue that has the state `empty`
- **WHEN** `check --json` runs
- **THEN** the field `unfinished` SHALL hold that issue with the state `empty` and the exit code SHALL be 1

---
### Requirement: What a person judged SHALL be recorded with a note

`akashic journal-toc mark` SHALL record three judgements and no other: that the website says an issue does not exist, or that an entry which the website does not show any more is another entry of the list (`absent`), that an issue was looked at and has no articles (`no-articles`, which gives the state `read` with a count of zero), and that the page of an issue with the state `mismatch` is the right one and the website printed its heading wrong (`wrong-heading`, which leaves the state as it is until the page is read again). Each SHALL need a note that says what was seen and where. An issue that is not on the list SHALL be added to it, without an address, only for `absent`. The command SHALL refuse to change a line that has articles, to mark an issue `absent` while the website shows a link to it, to mark an issue without an address as having no articles, and to add an issue when the list has one with the same year, volume and number whose label has every other word of the given label; the month, the season, the year and a name in parentheses SHALL NOT count, unless both labels have a month or a season and not the same one. A given label that holds nothing but a month or a season, and no number, SHALL be refused only for an entry with exactly the same ones. When several entries have the same year, volume and label, it SHALL refuse until the address of one of them is given, and the message SHALL give their addresses. What it refuses, and what it cannot write, SHALL leave the files as they were.

#### Scenario: The website says that an issue does not exist

- **WHEN** a person marks it
- **THEN** the issue SHALL count as done

##### Example: An absent issue with its note

- **GIVEN** a list without 12(3) and a person who read on the website that 12(3) was never published
- **WHEN** `mark --as absent` runs with the year, the volume, the label and a note
- **THEN** the list SHALL hold 12(3) without an address, the progress file SHALL hold an `absent` line with the note, and `check` SHALL NOT list 12(3)

##### Example: A judgement without a note is refused

- **GIVEN** an issue with the state `empty`
- **WHEN** `mark --as no-articles` runs with an empty note
- **THEN** the exit code SHALL be 64 and the line SHALL stay `empty`

#### Scenario: A person judges an issue

- **WHEN** the judgement does not fit what the files hold
- **THEN** the command SHALL refuse

##### Example: Articles that were read are not erased

- **GIVEN** an issue with the state `read` and one article
- **WHEN** `mark` runs on it with each of the three judgements
- **THEN** each SHALL be refused and the line SHALL stay as it was

##### Example: The label is shorter than on the list

- **GIVEN** a list with `Issue 1 March 2025` of volume 90
- **WHEN** `mark --as absent` runs with the year 2025, the volume 90 and the label `Issue 1`
- **THEN** it SHALL be refused, the message SHALL give the label on the list, and the list SHALL stay as it was

##### Example: The label leaves out the part

- **GIVEN** a list with `Issue 4 Part 1 December 1968` of volume 33
- **WHEN** `mark --as absent` runs with the label `Issue 4`, and with `Issue 4 Part 2`
- **THEN** the first SHALL be refused with the label on the list, and the second SHALL be added

##### Example: An issue without an address has no page to look at

- **GIVEN** an issue that was added as `absent` and has no address
- **WHEN** `mark --as no-articles` runs on it
- **THEN** it SHALL be refused and the line SHALL stay as it was

##### Example: A season is added to a label without a number

- **GIVEN** a list with `Supplement` of 1968, volume 33
- **WHEN** `mark --as absent` runs with the label `Summer Supplement`
- **THEN** it SHALL be refused and the list SHALL stay as it was

##### Example: Two entries with the same year, volume and label

- **GIVEN** a list with two entries `Supplement` of 1968, volume 33, one of them `read` and the other not shown any more
- **WHEN** `mark --as absent` runs with the year, the volume and the label, and again with the address of the second
- **THEN** the first SHALL be refused with both addresses, and after the second `check` SHALL find every issue done

##### Example: A file cannot be written

- **GIVEN** a folder in which the progress file or the list cannot be replaced
- **WHEN** `mark --as absent` runs for an issue that is not on the list
- **THEN** it SHALL end with an error, and both files SHALL hold what they held

##### Example: The label is only a month

- **GIVEN** a list with `Supplement` and `June 1968 Supplement` of 1968, volume 33
- **WHEN** `mark --as absent` runs with the label `March`, and with `June`
- **THEN** the first SHALL be added, and the second SHALL be refused with the label on the list
