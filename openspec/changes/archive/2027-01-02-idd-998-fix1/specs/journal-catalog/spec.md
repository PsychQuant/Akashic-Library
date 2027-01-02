## MODIFIED Requirements

### Requirement: Every issue SHALL have a state

The progress file SHALL hold one line for each issue that was read to its end or judged, with one of four states: `read`, `absent`, `empty` and `mismatch`. An issue without a line SHALL count as not read. `absent` SHALL mean that the website itself shows that the issue does not exist, or that a person looked and found the entry to be another entry of the list under an earlier name or address, with a note of what was seen and where; an issue that is only missing from the list SHALL NOT be `absent`. Only `read` and `absent` SHALL count as done, and a new run SHALL take the list again from every page of the index and open only the issues that are not done; an `absent` issue that has a link by then SHALL lose its line, a run that reads another page of all issues SHALL start from the beginning, and an issue may be opened again to look up a difference. The report SHALL list the issues that are not done. A page SHALL count as `read` only when its whole issue heading (volume, issue, month and year) equals the entry in the list, or is the heading that a person recorded as printed wrong by the website; the volume alone SHALL NOT be enough, and neither SHALL a heading that would be just as right for another entry of the list that the website shows or that is not done, nor any heading above an article that the tab showed before it was sent to the page, unless the page was loaded again since. The name of a special issue SHALL only stand for a number that the page does not print. An issue whose contents span several pages SHALL count as `read` only when every page was read and checked; a run that stops in between SHALL write no line for it and start again at its first page. An issue that was confirmed to have no articles of its own SHALL count as `read` with a count of zero. The list of issues and the progress file SHALL be created in a fixed place before the first issue is read, and the list SHALL hold the full address, host included, of every issue that has one. The address of an article SHALL be kept whole, with its host and query.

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

#### Scenario: An issue has several pages of contents

- **WHEN** the run stops after the first of two pages of an issue
- **THEN** the issue SHALL NOT be recorded as `read`

##### Example: The read state needs every page

- **GIVEN** the row `read` of 〈每期的狀態〉
- **WHEN** it is read
- **THEN** it SHALL contain `每一頁都讀完` and `篇數 0`

### Requirement: The contents pages SHALL be read by the journal-toc command

`akashic journal-toc read` SHALL read the contents page of every issue on the list that is not done, in the order of the list, in one tab of the Safari profile that the caller names, one page at a time, with a pause between two pages that `safari-browser wait --jitter cauchy` makes, and with a pause before its first page when the last request for this folder was less than a minute ago. When the pause cannot run, the run SHALL stop. A page that the tab of this command already shows, and that was loaded less than an hour ago, SHALL be read without a new request; this holds for `list` too. Issues that were never tried SHALL come first; an issue that has a line, or at which an earlier run stopped, SHALL come after them, the one whose last try is the longest ago first, so that no page that cannot be read, and no number of them, keeps another from being read. Which try was earlier SHALL NOT be told by the clock. An issue at which a run stopped for a human check SHALL keep its place while the tab still shows the page at which it stopped and it was not read since. What a page returns SHALL be used only when the host that Safari reports before and after the reading is the host of the page of all issues, the text at the start of the page holds no stop signal, and the whole issue heading equals the entry in the list. A page whose heading differs SHALL be read once more, without a new request, after a pause; when it still differs the issue SHALL get the state `mismatch` without the articles of that page and the run SHALL stop. A heading that equals the entry SHALL be treated in the same way when it would also be right for another entry of the list that the website shows or that is not done: it does not tell which of the two the page is. Before the tab is sent to another address, the addresses of the articles that it shows SHALL be noted in the folder, and the note SHALL be kept as long as the tab. When an article on the first page of an issue is among them, the browser can still be drawing the page before, or two entries of the list can lead to the same contents: the page SHALL be read once more in the same way, and when that is still so it SHALL be requested once more, in the same tab and after a pause, and what it shows from then on SHALL count as its own. This SHALL come before the heading is judged, and SHALL NOT stop the run. A heading that a person accepted for the issue (`mark --as wrong-heading`) SHALL be used as if it were equal, when the page shows that same heading at the second of two readings. When every article on such a page is already in the line of another entry of the list that the website shows or that is not done, the run SHALL stop and name that entry with its address. The line SHALL keep the accepted heading and the note when any page of the issue needed it, and a reading that finds another heading, or the right one without an article, SHALL leave the judgement as it was and stop the run; the other heading SHALL be written down, so that a person who looks at the page can accept that one. When the page of an issue shows one article only, its fields SHALL be looked for in the part of the page around its link that holds no issue heading, no section heading, no page number and no link to a further page; a field that is not there SHALL be left empty. An issue with several pages of contents SHALL be read to the last page that its first page states. A page that states another number of its own, or a later page that shows no article that the pages before it did not show, SHALL be read once more after a pause; when it still does, or when it states another number of pages than the first, the run SHALL stop without a line for the issue. Articles SHALL be told apart by their full address, with what follows the `#`. A layout that names the links to further pages SHALL also name where a page states its number and how many there are. The line of an issue SHALL be written after its last page and SHALL replace an earlier line of the same issue, but the line of an issue that is done SHALL stay when a new reading finds no article or fewer articles than it holds, and the run SHALL stop. Two issues in a row without a single article, in one run, SHALL stop the run. Given a volume and a label, `read` SHALL read that one issue, also when it is done; when several entries have the same year, volume and label it SHALL refuse until the address of one of them is given too. A run that ends with exit code 0 SHALL say how many issues of the list are not done, and SHALL name those whose page showed no article. The command SHALL NOT write to the store.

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
- **WHEN** `read` runs until only the second is left, and `mark --as no-articles` runs on the second
- **THEN** every run SHALL end with 5 and name the first entry with its address, and after the mark `check` SHALL end with 0 and count two articles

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

### Requirement: What a person judged SHALL be recorded with a note

`akashic journal-toc mark` SHALL record three judgements and no other: that the website says an issue does not exist, or that an entry which the website does not show any more is another entry of the list (`absent`), that an issue was looked at and has no articles of its own, because there are none or because the website gives it the contents of another entry, which has them in its line (`no-articles`, which gives the state `read` with a count of zero), and that the page of an issue with the state `mismatch` is the right one and the website printed its heading wrong (`wrong-heading`, which leaves the state as it is until the page is read again). Each SHALL need a note that says what was seen and where. An issue that is not on the list SHALL be added to it, without an address, only for `absent`. The command SHALL refuse to change a line that has articles, to mark an issue `absent` while the website shows a link to it, to mark an issue without an address as having no articles, and to add an issue when the list has one with the same year, volume and number whose label has every other word of the given label; the month, the season, the year and a name in parentheses SHALL NOT count, unless both labels have a month or a season and not the same one. A given label that holds nothing but a month or a season, and no number, SHALL be refused only for an entry with exactly the same ones. When several entries have the same year, volume and label, it SHALL refuse until the address of one of them is given, and the message SHALL give their addresses. What it refuses, and what it cannot write, SHALL leave the files as they were.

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
