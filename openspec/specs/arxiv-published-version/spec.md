# arxiv-published-version Specification

## Purpose

When a work in the Akashic store, or a file obtained for it, is an arXiv preprint, the akashic-bootstrap and akashic-fetch-fulltext skills look for the version published in a journal and record both. This capability fixes when that lookup runs, which sources it reads in which order, how a candidate is verified, and what is written when it is found and when it is not.

## Requirements

### Requirement: The published-version lookup SHALL run on four triggers

The akashic-bootstrap skill (when it creates a work or completes its bibliographic fields) and the akashic-fetch-fulltext skill (for every work in a batch) SHALL run the published-version lookup when any one of these holds: the work's `fields.eprinttype` is `arxiv` (case-insensitive); one of its DOIs starts with `10.48550/arXiv.` (case-insensitive); the URL the work or file came from is on `arxiv.org`; or, when Claude reads the first page of a file after `fulltext take` ended with exit 5, that page carries an arXiv version stamp. The skills SHALL state that `fulltext take` does not report an arXiv stamp and that a file taken with exit 0 is not covered by the fourth trigger. The stamp SHALL only decide that the file is a preprint. The bibliographic data used for the lookup SHALL come from step zero (the preprint's DataCite record), never from the file. The identifier printed in the stamp SHALL be used for the lookup only when the file is confirmed to be this work: its first page was read and its title matches the work's title; not being judged another paper SHALL NOT count as a confirmation, and, when the work has no arXiv identifier of its own, an unconfirmed stamp identifier SHALL end the lookup as not finished. When no arXiv identifier can be taken from any of the four places, the lookup SHALL end as not finished. When step one of akashic-fetch-fulltext gave no outcome, or ended as not finished because no arXiv identifier was available, the identifier failed the shape check or the stamp was not confirmed, and the file brings an identifier that step one did not have (the landing URL of the file is on `arxiv.org`, or a confirmed stamp identifier), akashic-fetch-fulltext SHALL run the lookup once before storing the file and report that outcome. A lookup that already has another outcome, or that stopped on a 404, a daily cap or an unreadable page, SHALL NOT run again; a work that is already a published version SHALL NOT be looked up; each work SHALL be reported with one outcome; and a file judged to be another paper SHALL supply nothing to the lookup. The reason given for confirming the stamp by the title alone SHALL NOT be stated as a frequency. No lookup SHALL run from a file that the verification or the first-page reading judges to be another paper. The lookup SHALL NOT run for a work that is already a published version: one whose type is `periodical-article` and that has a DOI not starting with `10.48550/`. akashic-fetch-fulltext SHALL run the lookup for triggers one to three at its first step, from the arXiv identifier alone, including for a work that has no DOI.

#### Scenario: A DOI-only arXiv entry triggers the lookup

- **WHEN** bootstrap completes a work whose only DOI is `10.48550/arxiv.2301.00001`
- **THEN** it SHALL run the published-version lookup before its dry-run report

#### Scenario: A published version does not trigger the lookup again

- **WHEN** a `periodical-article` work with DOI `10.1000/journal.1` carries `fields.eprinttype: arxiv`
- **THEN** the lookup SHALL NOT run for it

##### Example: Triggers are listed in the procedure and both skills

- **GIVEN** the procedure section in work-sources.md and the two SKILL.md files
- **WHEN** they are read
- **THEN** the procedure lists the four triggers and the published-version exclusion, and both skills point to the procedure section

##### Example: A stamp on an unconfirmed file does not drive the lookup

- **GIVEN** the fourth trigger in work-sources.md
- **WHEN** it is read
- **THEN** the trigger row, the identifier paragraph and fetch-fulltext step six all say the stamp identifier is used only when the first page was read and its title matches the work's title, and a file judged to be another paper starts no lookup

##### Example: Fetch-fulltext looks up at step one even without a DOI

- **GIVEN** the first step of akashic-fetch-fulltext
- **WHEN** it is read
- **THEN** it runs the lookup at step one for triggers one to three and covers a work with no DOI

##### Example: A late arXiv signal is looked up before the file is stored

- **GIVEN** the sixth step of akashic-fetch-fulltext and the identifier paragraph of the procedure
- **WHEN** they are read
- **THEN** a landing URL on `arxiv.org` or a confirmed stamp identifier triggers one lookup before step five stores the file, a lookup with another outcome is not repeated, each work has one outcome, and no identifier from any of the four places is not finished

##### Example: The stamp confirmation states its reason without a frequency

- **GIVEN** the sixth step of akashic-fetch-fulltext
- **WHEN** it explains why the stamp is confirmed by the title alone
- **THEN** it says the three storing conditions confirm a published version and names the one observed preprint, without saying preprints usually lack a journal DOI


<!-- @trace
source: idd-854-fix3
updated: 2026-12-05
code:
  - plugin/CHANGELOG.md
  - changelog/2026-12-04-arxiv-published-version-854.md
  - plugin/skills/akashic-bootstrap/references/work-sources.md
  - plugin/skills/akashic-fetch-fulltext/SKILL.md
  - plugin/skills/akashic-bootstrap/SKILL.md
  - .githooks/plugin-shell-versions.txt
  - Tests/AkashicCLITests/ArxivPublishedVersionProseTests.swift
-->

---
### Requirement: The lookup SHALL read three sources in a fixed order through safari-browser

The lookup SHALL take candidates in this order: (1) the arXiv abstract page `https://arxiv.org/abs/<id>` for its journal reference and related DOI fields, then (2) the DataCite record read at step zero `https://api.datacite.org/dois/10.48550/arxiv.<id>`, taking every entry of `relatedIdentifiers` whose `relationType` is `IsVersionOf` or `IsPreviousVersionOf` and whose `relatedIdentifierType` is `DOI` as a candidate, and (3) only when neither source (1) nor source (2) gives any candidate, a Crossref `query.bibliographic` search on the title and first author from step zero with `filter=type:journal-article` and `rows=5`. A returned Crossref record SHALL count as a candidate only when it passes an entry condition: its title similarity to the preprint is at least 0.92, or its first author's family name matches the preprint's; records that pass neither SHALL only be counted, so that a search whose records all fail the entry condition ends as searched and found nothing. The lookup SHALL stop at the first candidate that passes the reverse verification. When sources (1) or (2) give candidates and none passes, Crossref SHALL NOT be searched and those candidates SHALL be reported. Every request SHALL go through safari-browser as web-access.md describes. The skill text SHALL mark as not measured the label and position of the two abstract-page fields and the relation type `IsPreviousVersionOf`, and the skills SHALL NOT read the `export.arxiv.org` API. An arXiv identifier SHALL be checked against the arXiv identifier row of the web-access.md shape table before it is put into a URL.

#### Scenario: A failed declared candidate does not open a title search

- **WHEN** the DataCite `IsVersionOf` DOI fails the reverse verification and the abstract page gave no candidate
- **THEN** Crossref SHALL NOT be searched and the DataCite candidate SHALL be reported with the item that failed

##### Example: Crossref only when neither earlier source gives a candidate

- **GIVEN** the procedure section and the bootstrap summary
- **WHEN** they say when Crossref is searched
- **THEN** both say it is searched only when sources one and two give no candidate, and the retired wording that moved on after a failed candidate is gone

##### Example: Crossref results pass an entry condition before they count

- **GIVEN** the Crossref row of the source table and the outcomes table
- **WHEN** they are read
- **THEN** a returned record is a candidate only with title similarity at least 0.92 or a matching first author, other records are only counted, and searched and found nothing covers records that all fail the entry condition

##### Example: Both DataCite relation types give candidates

- **GIVEN** the DataCite row of the procedure
- **WHEN** it is read
- **THEN** it takes both `IsVersionOf` and `IsPreviousVersionOf` DOIs as candidates and marks the latter as not measured

##### Example: arXiv identifier shapes

- **GIVEN** the arXiv identifier row of the web-access.md shape table
- **WHEN** `2301.00001`, `math/0601001`, `math.GT/0309136`, `arXiv:2301.00001`, `2301.00001#x` and `math/../0601001` are checked
- **THEN** the first three pass and the last three fail


<!-- @trace
source: idd-854-fix3
updated: 2026-12-05
code:
  - plugin/CHANGELOG.md
  - changelog/2026-12-04-arxiv-published-version-854.md
  - plugin/skills/akashic-bootstrap/references/work-sources.md
  - plugin/skills/akashic-fetch-fulltext/SKILL.md
  - plugin/skills/akashic-bootstrap/SKILL.md
  - .githooks/plugin-shell-versions.txt
  - Tests/AkashicCLITests/ArxivPublishedVersionProseTests.swift
-->

---
### Requirement: Every candidate DOI SHALL be reverse-verified against the preprint

A candidate DOI SHALL first pass the DOI row of the web-access.md shape table and SHALL then be looked up at `https://api.crossref.org/works/<doi>`, the returned DOI matching the requested one without regard to case. It SHALL be compared on five signals: title against the preprint's title from step zero (similarity at least 0.92); first author, the family name of the first Crossref author matching the preprint's first author from step zero; journal against the abstract page's journal reference when there is one (similarity at least 0.75), otherwise the Crossref `container-title` SHALL be non-empty and the report SHALL say there was no preprint-side journal to compare; year within one of the journal reference's year when there is one, otherwise the published year SHALL NOT be earlier than one year before the preprint's first submission, taken from the DataCite record read at step zero; and type `journal-article`. When the year needs the first submission and DataCite has no record of it, the year signal SHALL NOT pass. When the title falls below the threshold but the first author and the year pass, the candidate SHALL be reported as needing human judgement and SHALL NOT be written.

#### Scenario: A retitled journal version is held for review

- **WHEN** the candidate's title similarity to the preprint is 0.70 and its first author and year match
- **THEN** the dry-run report SHALL list it under needing human judgement and nothing SHALL be written for it

##### Example: The first author is compared on every candidate

- **GIVEN** the reverse-verification table of the procedure
- **WHEN** it is read
- **THEN** it has a first-author row that every passing candidate must meet

##### Example: The year baseline comes from DataCite

- **GIVEN** the year row of the reverse-verification table
- **WHEN** there is no journal reference
- **THEN** the first submission is read from DataCite even when the lookup stopped earlier, and without it the year does not pass


<!-- @trace
source: idd-854-fix2
updated: 2026-12-05
code:
  - changelog/2026-12-04-arxiv-published-version-854.md
  - plugin/CHANGELOG.md
  - plugin/skills/akashic-bootstrap/references/work-sources.md
  - plugin/skills/akashic-bootstrap/SKILL.md
  - Tests/AkashicCLITests/ArxivPublishedVersionProseTests.swift
  - plugin/skills/akashic-fetch-fulltext/SKILL.md
  - .githooks/plugin-shell-versions.txt
-->

---
### Requirement: A found published version SHALL be recorded beside the preprint, never merged into it

When a candidate passes, the published version SHALL be created as, or matched to, one `periodical-article` work carrying the arXiv identifier in `fields.eprint` and `arxiv` in `fields.eprinttype`. A match SHALL be looked for by DOI and then by title and year as bootstrap step one describes. When the preprint is also a work in the store, the two SHALL be linked with a `related` relation; neither SHALL be merged or deleted, and no field of the published version SHALL be written into the preprint work. Creating a new published-version work, completing a work matched by title, and any candidate from the Crossref search SHALL be shown to the user as a dry run before anything is written; only completing volume, issue, pages and the eprint fields of a published-version work matched by the DOI of a candidate from source one or two MAY be written directly. The published full text SHALL be obtained through akashic-fetch-fulltext. The report SHALL list any supplementary-material DOI taken from the Crossref record when the version is found, without waiting for a file. The page counts of both versions SHALL be compared in the batch that fetches the published full text: after storing it, when the published work is linked as `related` to a preprint work that holds a stored arXiv source, the report SHALL give the `pageCount` of both files read with `akashic fulltext text`, and say where they differ only after reading both, otherwise that where they differ was not looked at; a publisher page SHALL be opened only through `https://doi.org/<published DOI>`. akashic-fetch-fulltext SHALL NOT create works during a batch: it SHALL list the found versions in its report as the dry run, and the published full text SHALL be fetched in a later batch. An arXiv file in hand SHALL be stored as a separate source, whose note names it a preprint with its version, only when it passes the confirmation of akashic-fetch-fulltext; otherwise it SHALL be reported as not obtained.

#### Scenario: Both versions already exist

- **WHEN** the preprint and its verified journal version are both works in the store
- **THEN** they SHALL be linked as `related` and both SHALL remain

##### Example: The found report and the published full text are in the spec

- **GIVEN** this requirement and the procedure's found section
- **WHEN** they are read
- **THEN** both say the published full text is obtained through akashic-fetch-fulltext and the report gives the page counts of both versions and the supplementary-material DOI

##### Example: New published-version works wait for the dry run

- **GIVEN** the procedure's found section and the first step of akashic-fetch-fulltext
- **WHEN** they are read
- **THEN** fetch-fulltext does not create works during a batch, and a Crossref candidate or a title match is a picked value shown in the dry run

##### Example: The arXiv file is stored only after confirmation

- **GIVEN** the published-version exclusion paragraph of the procedure
- **WHEN** the file in hand is an arXiv preprint
- **THEN** it is stored only when the step six confirmation passes

##### Example: Two-version page counts come from the published-version batch

- **GIVEN** the fourth point of the procedure's found section and the seventh step of akashic-fetch-fulltext
- **WHEN** they are read
- **THEN** the supplementary-material DOI is listed when found without waiting for a file, and the two page counts come from `akashic fulltext text` in the batch that fetches the published version, through the `related` link


<!-- @trace
source: idd-854-fix3
updated: 2026-12-05
code:
  - plugin/CHANGELOG.md
  - changelog/2026-12-04-arxiv-published-version-854.md
  - plugin/skills/akashic-bootstrap/references/work-sources.md
  - plugin/skills/akashic-fetch-fulltext/SKILL.md
  - plugin/skills/akashic-bootstrap/SKILL.md
  - .githooks/plugin-shell-versions.txt
  - Tests/AkashicCLITests/ArxivPublishedVersionProseTests.swift
-->

---
### Requirement: A lookup that finds nothing SHALL leave the work unchanged and say what was searched

The lookup SHALL end in exactly one of these outcomes, and the report and any source note SHALL name it: found (a candidate passed); candidates that did not pass (each listed with its DOI, its source and the signals that failed, those meeting the human-judgement condition marked as such); searched and found nothing (all three sources were read and none gave a candidate, Crossref records that fail the entry condition included, the report and any note giving how many records Crossref returned); not finished (a step stopped: an abort signal, a daily cap, an unreadable page, an arXiv identifier that failed the shape check, step zero not yielding the preprint's record, or a stamp identifier not confirmed for this work, or no arXiv identifier in any of the four places); and not looked up by rule (the work is already a published version). Only the third outcome SHALL be reported as "searched these three sources and found no published version", with the search date, and no outcome SHALL be stated as "there is no published version". The work SHALL NOT be changed in the second to fifth outcomes. When an arXiv file is stored as a source in the same run, its note SHALL carry the outcome, including not looked up by rule, and the date.

#### Scenario: A preprint with no journal version

- **WHEN** bootstrap runs the lookup on an arXiv-only work and no source gives a candidate
- **THEN** the work SHALL be unchanged and the report SHALL name the three sources and the date

##### Example: Five closed outcomes

- **GIVEN** the outcomes section of the procedure and the note rule of akashic-fetch-fulltext step five
- **WHEN** they are read
- **THEN** the procedure lists the five outcomes as a closed list and the note rule names candidates that did not pass and a lookup not finished

##### Example: An identifier that fails the shape check is not a search

- **GIVEN** the procedure
- **WHEN** an arXiv identifier fails the shape check
- **THEN** the outcome is not finished and the report does not say three sources were searched

##### Example: Searched and found nothing names the Crossref count

- **GIVEN** the note rule of akashic-fetch-fulltext step five, its seventh step and the bootstrap summary
- **WHEN** they describe searched and found nothing
- **THEN** each of them names how many records Crossref returned


<!-- @trace
source: idd-854-fix3
updated: 2026-12-05
code:
  - plugin/CHANGELOG.md
  - changelog/2026-12-04-arxiv-published-version-854.md
  - plugin/skills/akashic-bootstrap/references/work-sources.md
  - plugin/skills/akashic-fetch-fulltext/SKILL.md
  - plugin/skills/akashic-bootstrap/SKILL.md
  - .githooks/plugin-shell-versions.txt
  - Tests/AkashicCLITests/ArxivPublishedVersionProseTests.swift
-->

---
### Requirement: The lookup SHALL first read the preprint's own record from DataCite

Before reading the three sources, the lookup SHALL read the DataCite record `https://api.datacite.org/dois/10.48550/arxiv.<id>` through safari-browser, accept it only when the returned DOI `data.attributes.doi` equals the requested one without regard to case, and take from `data.attributes` the title (`titles[0].title`), the first author (`creators[0]` `familyName` and `givenName`) and the first submission (the `dates[]` entry whose `dateType` is `Submitted` and `dateInformation` is `v1`). The Crossref search, the entry condition and the reverse verification SHALL use this record, not the work's own fields, so that a work holding only an arXiv identifier can be looked up. The same response SHALL serve as source two without a second request. When DataCite returns 404, the returned DOI differs, the record has no title or no creator, or `creators[0]` has no non-empty `familyName` (the name SHALL NOT be split by the skill), the lookup SHALL end as not finished at step zero; a missing first submission SHALL only affect the year signal. When the work has its own title and, after the normalisation of the decision thresholds, its similarity to the DataCite title is below 0.92, the lookup SHALL continue, the report SHALL mark the work as needing human judgement and print both titles, and nothing found for it SHALL be written without the user's approval, even where requirement four would allow a direct write. This mark belongs to the work, does not change the outcome, and SHALL be listed apart from the human-judgement mark on candidates. No sixth outcome SHALL be added. The two skills SHALL name this step by the title of its section in work-sources.md, not as a bare step zero.

#### Scenario: A work with only an arXiv identifier

- **WHEN** bootstrap runs the lookup on a work that has an arXiv DOI and no author
- **THEN** the title and first author used for the comparisons SHALL come from the DataCite record

##### Example: Step zero reads the preprint record from DataCite

- **GIVEN** the procedure's step zero, the first step of akashic-fetch-fulltext and the bootstrap summary
- **WHEN** they are read
- **THEN** step zero names `titles[0].title`, `creators[0]` and `dates[]`, says the Crossref search, the entry condition and the reverse verification use it, and says a failure is not finished; both skills point to it by its section title

##### Example: A DataCite creator without a family name ends step zero

- **GIVEN** the failure paragraph of step zero and the bootstrap summary
- **WHEN** `creators[0]` has only a `name`
- **THEN** step zero ends as not finished without splitting the name

##### Example: A title mismatch at step zero is held for review

- **GIVEN** step zero and the bootstrap summary
- **WHEN** the work's own title and the DataCite title differ after normalisation
- **THEN** the lookup continues, the report marks the work as needing human judgement and prints both titles, and nothing is written directly

##### Example: Both skills name the step by its section title

- **GIVEN** the two SKILL.md files
- **WHEN** they refer to the DataCite step
- **THEN** neither writes a bare step zero, and both point to the section title in work-sources.md

##### Example: The spec states step zero and the stamp rule as narrowly as the procedure

- **GIVEN** requirements one, two and six of this capability
- **WHEN** they are read
- **THEN** the stamp rule is limited to a work with no arXiv identifier of its own, requirement two gives the order in which candidates are taken, and requirement six limits the use of the DataCite record and checks the returned DOI

<!-- @trace
source: idd-854-fix3
updated: 2026-12-05
code:
  - plugin/CHANGELOG.md
  - changelog/2026-12-04-arxiv-published-version-854.md
  - plugin/skills/akashic-bootstrap/references/work-sources.md
  - plugin/skills/akashic-fetch-fulltext/SKILL.md
  - plugin/skills/akashic-bootstrap/SKILL.md
  - .githooks/plugin-shell-versions.txt
  - Tests/AkashicCLITests/ArxivPublishedVersionProseTests.swift
-->