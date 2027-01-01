## ADDED Requirements

### Requirement: The contents pages SHALL be read by the journal-toc command

`akashic journal-toc read` SHALL read the contents page of every issue on the list that is not done, in the order of the list and those without a line first, in one tab of the Safari profile that the caller names, one page at a time, with a pause between two pages that `safari-browser wait --jitter cauchy` makes. When the pause cannot run, the run SHALL stop. What a page returns SHALL be used only when the host that Safari reports before and after the reading is the host of the page of all issues, the text at the start of the page holds no stop signal, and the whole issue heading equals the entry in the list. A page whose heading differs SHALL be read once more, without a new request, after a pause; when it still differs the issue SHALL get the state `mismatch` without the articles of that page and the run SHALL stop. An issue with several pages of contents SHALL be read to the last page that the page itself states, each page SHALL state the number that was asked for, and a layout that names the links to further pages SHALL also name where a page states its number and how many there are. The line of an issue SHALL be written after its last page and SHALL replace an earlier line of the same issue. Two issues in a row without a single article SHALL stop the run. The command SHALL NOT write to the store.

#### Scenario: A run continues where an earlier one stopped

- **WHEN** the progress file already has a `read` line or an `absent` line for some issues
- **THEN** the run SHALL open only the others

##### Example: Only the issues that are not done are opened

- **GIVEN** a list of volume 90, issues 1, 2 and 3, and a progress file with a `read` line for issue 1
- **WHEN** `read` runs to its end
- **THEN** the browser SHALL have been sent to issue 2 and issue 3 and to no other page, the progress file SHALL hold one line for each of the three issues, and the exit code SHALL be 0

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

#### Scenario: The layout finds no articles

- **WHEN** the headings are right and no article is found in two issues in a row
- **THEN** the run SHALL stop and a person SHALL look

##### Example: Two empty issues in a row

- **GIVEN** a list of four issues whose pages have the right headings and no article that the layout finds
- **WHEN** `read` runs
- **THEN** two lines SHALL have the state `empty`, the third issue SHALL NOT be opened, and the exit code SHALL be 5

---
### Requirement: A layout SHALL hold what differs between websites

Everything about the pages that differs between websites SHALL be in a layout: the selectors of the links to issues, of the headings, of the articles and of their fields, the patterns that take a value out of a text, and the template of the issue heading. A layout SHALL NOT hold JavaScript, and a field that the command does not know SHALL be refused by name. A layout that is part of the command SHALL belong to a website whose pages were read, and SHALL NOT hold anything that belongs to one journal. For another website the caller SHALL give a layout file. The layout of a run SHALL be kept beside its progress file, so that a later run reads the pages in the same way.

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

---
### Requirement: The list of issues SHALL come from every page of the index

`akashic journal-toc list` SHALL read the page of all issues, and its further pages when it has any, and SHALL write each issue with its year, volume, label and full address. Run again, it SHALL take the list anew: an issue that the website now has SHALL be added, the lines of the progress file SHALL stay, and an `absent` issue that has a link by then SHALL lose its line. It SHALL refuse a page of all issues other than the one the folder began with, and it SHALL refuse a link to an issue on another host; in both cases the files SHALL stay as they were.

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

#### Scenario: The folder belongs to another page of all issues

- **WHEN** the caller gives another page of all issues for the same folder
- **THEN** the command SHALL refuse

##### Example: The address of the index changed

- **GIVEN** a folder that began with one page of all issues
- **WHEN** `list` runs with another one
- **THEN** the exit code SHALL be 64, the browser SHALL NOT have been used, and the files SHALL stay as they were

---
### Requirement: A stop SHALL tell what this computer could not do from what the website signalled

The exit code of `list` and `read` SHALL be 0 when the work is done or the given number of issues was read, 1 when this computer could not read a page, 2 when the website shows a sign of suspicion that ends the batch, 3 when it asks for a human check, 4 when the tab is on another host, 5 when a person has to look at a page, and 64 when the call is wrong. Only what this computer could not do SHALL be tried again, in the same tab, after a wait that grows, and only for a limited number of times in a row. A sign of suspicion, a human check and another host SHALL NOT be tried again, and the tab SHALL stay open. The next run SHALL first look at that tab, without a request, and SHALL stop again while the sign is still there. A tab that was closed SHALL end the run.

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

---
### Requirement: The check SHALL list what is not done and what may be misread

`akashic journal-toc check` SHALL work on the files alone. It SHALL list every issue of the list that is neither `read` nor `absent`, with the ones that have no line among them, and its exit code SHALL be 1 while there is one. It SHALL list, as hints, the articles without a DOI, without page numbers or without authors, the titles that hold the source of a formula, and the places inside an issue where the page numbers do not join. One blank page before an article that begins on an odd page SHALL NOT be listed: that is how a journal begins an article on a right-hand page. A DOI under two different issues SHALL be listed as a contradiction. Given the folders of two websites of one journal, an issue that both have SHALL be listed as one issue seen twice, and a DOI that both print under that issue SHALL NOT be a contradiction. The month of the issue, the online date and the digits of a DOI SHALL be kept as the page prints them and SHALL NOT be derived from one another or compared.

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

---
### Requirement: What a person judged SHALL be recorded with a note

`akashic journal-toc mark` SHALL record two judgements and no other: that the website says an issue does not exist (`absent`), and that an issue was looked at and has no articles (`read` with a count of zero). Each SHALL need a note that says what was seen and where. An issue that is not on the list SHALL be added to it, without an address, only for `absent`.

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
