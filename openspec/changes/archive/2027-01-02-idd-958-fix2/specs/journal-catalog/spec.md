## MODIFIED Requirements

### Requirement: The contents pages SHALL be read by the journal-toc command

`akashic journal-toc read` SHALL read the contents page of every issue on the list that is not done, in the order of the list, in one tab of the Safari profile that the caller names, one page at a time, with a pause between two pages that `safari-browser wait --jitter cauchy` makes, and with a pause before its first page when the last request for this folder was less than a minute ago. When the pause cannot run, the run SHALL stop. A page that the tab of this command already shows, and that was loaded less than an hour ago, SHALL be read without a new request; this holds for `list` too. Issues that were never tried SHALL come first; an issue that has a line, or at which an earlier run stopped, SHALL come after them, so that one page that cannot be read does not keep the others from being read. An issue at which a run stopped for a human check SHALL keep its place while the tab still shows its address. What a page returns SHALL be used only when the host that Safari reports before and after the reading is the host of the page of all issues, the text at the start of the page holds no stop signal, and the whole issue heading equals the entry in the list. A page whose heading differs SHALL be read once more, without a new request, after a pause; when it still differs the issue SHALL get the state `mismatch` without the articles of that page and the run SHALL stop. A heading that a person accepted for the issue (`mark --as wrong-heading`) SHALL be used as if it were equal, when the page shows that same heading at both of two readings. When the page of an issue shows one article only, its fields SHALL be looked for in the part of the page around its link that holds no issue heading, no section heading, no page number and no link to a further page; a field that is not there SHALL be left empty. An issue with several pages of contents SHALL be read to the last page that its first page states. A page that states another number of its own, or a later page that shows no article that the pages before it did not show, SHALL be read once more after a pause; when it still does, or when it states another number of pages than the first, the run SHALL stop without a line for the issue. Articles SHALL be told apart by their full address, with what follows the `#`. A layout that names the links to further pages SHALL also name where a page states its number and how many there are. The line of an issue SHALL be written after its last page and SHALL replace an earlier line of the same issue, but the line of an issue that is done SHALL stay when a new reading finds no article or fewer articles than it holds, and the run SHALL stop. Two issues in a row without a single article, in one run, SHALL stop the run. Given a volume and a label, `read` SHALL read that one issue, also when it is done. A run that ends with exit code 0 SHALL say how many issues of the list are not done, and SHALL name those whose page showed no article. The command SHALL NOT write to the store.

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

#### Scenario: The website printed a wrong heading

- **WHEN** a person looked at the page and recorded that the heading is wrong
- **THEN** the articles of that page SHALL be used

##### Example: A person says that the page is right

- **GIVEN** the issue 90(1) with the state `mismatch` and the heading of 90(3), and a person who ran `mark --as wrong-heading` with a note
- **WHEN** `read` runs again and the page shows the same heading
- **THEN** the line SHALL have the state `read`, the articles, the heading of 90(3) and the note

### Requirement: The list of issues SHALL come from every page of the index

`akashic journal-toc list` SHALL read the page of all issues, and its further pages when it has any, and SHALL write each issue with its year, volume, label and full address. Two entries SHALL be one only when all four are the same. A further page that shows no issue that the pages before it did not show SHALL be read once more after a pause, and when it still does the command SHALL stop with the files as they were. Run again, it SHALL take the list anew: an issue that the website now has SHALL be added, the lines of the progress file SHALL stay, and an `absent` issue that has a link by then SHALL lose its line. An issue that was on the list and is not on the page this time SHALL stay on the list, recorded as not shown, and SHALL be named in the output. An issue of the old list SHALL be replaced by one of the new list, and its line SHALL take the year, volume, label and address of that one, only when all four are the same, when the address is the same and the two are the same issue in other words, when the two are the same issue and the old one was recorded as `absent` without an address, or when the two are the same issue, it has a number, and each of the two lists has it once. Every other issue of the old list SHALL stay, and no line SHALL be given to an issue that it was not read from. After the first list the folder SHALL have a progress file. It SHALL refuse a page of all issues other than the one the folder began with, and it SHALL refuse a link to an issue on another host; in both cases the files SHALL stay as they were.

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

#### Scenario: The index has several pages

- **WHEN** a further page brings nothing new
- **THEN** the list SHALL NOT be taken for complete

##### Example: A further page brings no new issue

- **GIVEN** a page of all issues whose second page shows the issues of the first at both readings
- **WHEN** `list` runs
- **THEN** the exit code SHALL be 5, the message SHALL name the page, and no list SHALL have been written

### Requirement: A stop SHALL tell what this computer could not do from what the website signalled

The exit code of `list` and `read` SHALL be 0 when the work is done or the given number of issues was read, 1 when this computer could not read a page, 2 when the website shows a sign of suspicion that ends the batch, 3 when the journal's website or a known verification service asks for a human check, 4 when the tab is on another host, 5 when a person has to look at a page, and 64 when the call is wrong. The words of a human check on any other host SHALL be a sign of suspicion, and the message SHALL NOT ask for anything to be done on that page. A page SHALL count as loaded when it says that it is complete, was not answered with an error status and has more than 200 characters of text; an error status SHALL give 5, and so SHALL a page that says that it is complete and, after another pause, still has no more than 200 characters of text. Only what this computer could not do SHALL be tried again: the one page that failed, in the same tab, after a wait that grows from one to ten minutes, and at most seven times in a row. A tab that was opened and has not appeared SHALL be waited for, and no second one SHALL be opened in the same run. A sign of suspicion, a human check and another host SHALL NOT be tried again, and the tab SHALL stay open. The next run SHALL first look at that tab, without a request, and SHALL stop again while the sign is still there. Every time before the tab is sent to another page or loaded again the command SHALL look at it in the same way. The command knows its tab by a mark at the end of the address. When no tab carries the mark any more, the run SHALL end without another request: with 2 when a tab of the profile is on a known verification service, and otherwise with 5, with a message that says that the tab was closed or was sent to another page by the website. The command SHALL NOT infer from the number or the place of the other tabs where its own tab went, and SHALL NOT name their addresses. What `safari-browser` prints SHALL be passed on as its one line of error, without the query of an address and without the text of a dialog. A run SHALL also stop with 64 when another run uses the folder or a file in it cannot be read, and with 5 when two tabs carry the mark or when the list or an issue has more than 200 pages.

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

- **GIVEN** issue pages that the website answers with the status 404, 500 and 503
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

### Requirement: The check SHALL list what is not done and what may be misread

`akashic journal-toc check` SHALL work on the files alone. It SHALL list every issue of the list that is neither `read` nor `absent`, with the ones that have no line among them, and its exit code SHALL be 1 while there is one. Every entry of a list SHALL be judged by itself, also when two entries have the same number. It SHALL list, as hints, the articles without a DOI, without page numbers, without authors or without a title, the only article of an issue, the second article of an issue that prints the same DOI, the titles that hold the source of a formula, and the places inside an issue where the page numbers do not join. One blank page before an article that begins on an odd page SHALL NOT be listed: that is how a journal begins an article on a right-hand page. A DOI under two different issues SHALL be listed as a contradiction. It SHALL also list the lines whose issue is not on the list, and the issues that the website did not show when the list was last taken. Given the folders of two websites of one journal, an issue that each of them has once SHALL be listed as one issue seen twice, and a DOI that both print under that issue SHALL NOT be a contradiction. Two entries are the same issue when the year, the volume, the number and the rest of the label are the same; the month, the season, the year in the label and a name in parentheses, also one that holds parentheses itself, SHALL NOT count, and the kinds of hyphen and dash SHALL be taken as one. Parentheses that hold only a part or a supplement, such as `(Part 1)`, SHALL count as a part of the label. Such an issue SHALL be done on both websites when it is `read` on one; `absent` on one SHALL NOT make it done on the other. With `--json` the command SHALL print the same as JSON, with the same exit code. The month of the issue, the online date and the digits of a DOI SHALL be kept as the page prints them and SHALL NOT be derived from one another or compared.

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
- **THEN** every issue SHALL be done both times, and no contradiction SHALL be listed

##### Example: Two parts in parentheses on two websites

- **GIVEN** one folder with `Issue 4 (Part 1)`, which is `read`, and another with `Issue 4 (Part 2)` of the same volume, which is not
- **WHEN** `check` runs over both
- **THEN** it SHALL list the second as not read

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

`akashic journal-toc mark` SHALL record three judgements and no other: that the website says an issue does not exist (`absent`), that an issue was looked at and has no articles (`no-articles`, which gives the state `read` with a count of zero), and that the page of an issue with the state `mismatch` is the right one and the website printed its heading wrong (`wrong-heading`, which leaves the state as it is until the page is read again). Each SHALL need a note that says what was seen and where. An issue that is not on the list SHALL be added to it, without an address, only for `absent`. The command SHALL refuse to change a line that has articles, to mark an issue `absent` while the website shows a link to it, to mark an issue without an address as having no articles, and to add an issue when the list has one with the same year, volume and number whose label has every other word of the given label; the month, the season, the year and a name in parentheses SHALL NOT count. What it refuses SHALL leave the files as they were.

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
