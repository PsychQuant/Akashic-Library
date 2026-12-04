# arxiv-published-version Specification

## Purpose

When a work in the Akashic store, or a file obtained for it, is an arXiv preprint, the akashic-bootstrap and akashic-fetch-fulltext skills look for the version published in a journal and record both. This capability fixes when that lookup runs, which sources it reads in which order, how a candidate is verified, and what is written when it is found and when it is not.

## Requirements

### Requirement: The published-version lookup SHALL run on four triggers

The akashic-bootstrap skill (when it creates a work or completes its bibliographic fields) and the akashic-fetch-fulltext skill (for every work in a batch) SHALL run the published-version lookup when any one of these holds: the work's `fields.eprinttype` is `arxiv` (case-insensitive); one of its DOIs starts with `10.48550/arXiv.` (case-insensitive); the URL the work or file came from is on `arxiv.org`; or, when Claude reads the first page of a file after `fulltext take` ended with exit 5, that page carries an arXiv version stamp. The skills SHALL state that `fulltext take` does not report an arXiv stamp and that a file taken with exit 0 is not covered by the fourth trigger. The stamp SHALL only decide that the file is a preprint: the identifiers used for the lookup (title, first author) SHALL come from the work, and no lookup SHALL run from a file that the verification or the first-page reading judges to be another paper. The lookup SHALL NOT run for a work that is already a published version: one whose type is `periodical-article` and that has a DOI not starting with `10.48550/`. akashic-fetch-fulltext SHALL run the lookup for triggers one to three at its first step, from the arXiv identifier alone, including for a work that has no DOI.

#### Scenario: A DOI-only arXiv entry triggers the lookup

- **WHEN** bootstrap completes a work whose only DOI is `10.48550/arxiv.2301.00001`
- **THEN** it SHALL run the published-version lookup before its dry-run report

##### Example: Triggers are listed in the procedure and both skills

- **GIVEN** the procedure section in work-sources.md and the two SKILL.md files
- **WHEN** they are read
- **THEN** the procedure lists the four triggers and the published-version exclusion, and both skills point to the procedure section

##### Example: A stamp on an unconfirmed file does not drive the lookup

- **GIVEN** the fourth trigger in work-sources.md
- **WHEN** it is read
- **THEN** it says the lookup keys come from the work and that a file judged to be another paper starts no lookup

##### Example: Fetch-fulltext looks up at step one even without a DOI

- **GIVEN** the first step of akashic-fetch-fulltext
- **WHEN** it is read
- **THEN** it runs the lookup at step one for triggers one to three and covers a work with no DOI

---
### Requirement: The lookup SHALL read three sources in a fixed order through safari-browser

The lookup SHALL read (1) the arXiv abstract page `https://arxiv.org/abs/<id>` for its journal reference and related DOI fields, then (2) the DataCite record `https://api.datacite.org/dois/10.48550/arxiv.<id>`, taking every entry of `relatedIdentifiers` whose `relationType` is `IsVersionOf` or `IsPreviousVersionOf` and whose `relatedIdentifierType` is `DOI` as a candidate, and (3) only when neither source (1) nor source (2) gives any candidate, a Crossref `query.bibliographic` search on the title and first author with `filter=type:journal-article` and `rows=5`. The lookup SHALL stop at the first candidate that passes the reverse verification. When sources (1) or (2) give candidates and none passes, Crossref SHALL NOT be searched and those candidates SHALL be reported. Every request SHALL go through safari-browser as web-access.md describes. The skill text SHALL mark as not measured the label and position of the two abstract-page fields and the relation type `IsPreviousVersionOf`, and the skills SHALL NOT read the `export.arxiv.org` API. An arXiv identifier SHALL be checked against the arXiv identifier row of the web-access.md shape table before it is put into a URL.

#### Scenario: A failed declared candidate does not open a title search

- **WHEN** the DataCite `IsVersionOf` DOI fails the reverse verification and the abstract page gave no candidate
- **THEN** Crossref SHALL NOT be searched and the DataCite candidate SHALL be reported with the item that failed

##### Example: Crossref only when neither earlier source gives a candidate

- **GIVEN** the procedure section and the bootstrap summary
- **WHEN** they say when Crossref is searched
- **THEN** both say it is searched only when sources one and two give no candidate, and the retired wording that moved on after a failed candidate is gone

##### Example: Both DataCite relation types give candidates

- **GIVEN** the DataCite row of the procedure
- **WHEN** it is read
- **THEN** it takes both `IsVersionOf` and `IsPreviousVersionOf` DOIs as candidates and marks the latter as not measured

##### Example: arXiv identifier shapes

- **GIVEN** the arXiv identifier row of the web-access.md shape table
- **WHEN** `2301.00001`, `math/0601001`, `math.GT/0309136`, `arXiv:2301.00001`, `2301.00001#x` and `math/../0601001` are checked
- **THEN** the first three pass and the last three fail

---
### Requirement: Every candidate DOI SHALL be reverse-verified against the preprint

A candidate DOI SHALL first pass the DOI row of the web-access.md shape table and SHALL then be looked up at `https://api.crossref.org/works/<doi>`, the returned DOI matching the requested one without regard to case. It SHALL be compared on five signals: title against the work's title (similarity at least 0.92); first author, the family name of the first Crossref author matching the work's first author; journal against the abstract page's journal reference when there is one (similarity at least 0.75), otherwise the Crossref `container-title` SHALL be non-empty and the report SHALL say there was no preprint-side journal to compare; year within one of the journal reference's year when there is one, otherwise the published year SHALL NOT be earlier than one year before the preprint's first submission, taken from the DataCite record (read for this purpose even when the lookup stopped at source one); and type `journal-article`. When the year needs the first submission and DataCite has no record of it, the year signal SHALL NOT pass. When the title falls below the threshold but the first author and the year pass, the candidate SHALL be reported as needing human judgement and SHALL NOT be written.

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

---
### Requirement: A found published version SHALL be recorded beside the preprint, never merged into it

When a candidate passes, the published version SHALL be created as, or matched to, one `periodical-article` work carrying the arXiv identifier in `fields.eprint` and `arxiv` in `fields.eprinttype`. A match SHALL be looked for by DOI and then by title and year as bootstrap step one describes. When the preprint is also a work in the store, the two SHALL be linked with a `related` relation; neither SHALL be merged or deleted, and no field of the published version SHALL be written into the preprint work. Creating a new published-version work, completing a work matched by title, and any candidate from the Crossref search SHALL be shown to the user as a dry run before anything is written; only completing volume, issue, pages and the eprint fields of a published-version work matched by the DOI of a candidate from source one or two MAY be written directly. akashic-fetch-fulltext SHALL NOT create works during a batch: it SHALL list the found versions in its report as the dry run, and the published full text SHALL be fetched in a later batch. An arXiv file in hand SHALL be stored as a separate source, whose note names it a preprint with its version, only when it passes the confirmation of akashic-fetch-fulltext; otherwise it SHALL be reported as not obtained.

#### Scenario: Both versions already exist

- **WHEN** the preprint and its verified journal version are both works in the store
- **THEN** they SHALL be linked as `related` and both SHALL remain

##### Example: New published-version works wait for the dry run

- **GIVEN** the procedure's found section and the first step of akashic-fetch-fulltext
- **WHEN** they are read
- **THEN** fetch-fulltext does not create works during a batch, and a Crossref candidate or a title match is a picked value shown in the dry run

##### Example: The arXiv file is stored only after confirmation

- **GIVEN** the published-version exclusion paragraph of the procedure
- **WHEN** the file in hand is an arXiv preprint
- **THEN** it is stored only when the step six confirmation passes

---
### Requirement: A lookup that finds nothing SHALL leave the work unchanged and say what was searched

The lookup SHALL end in exactly one of these outcomes, and the report and any source note SHALL name it: found (a candidate passed); candidates that did not pass (each listed with its DOI, its source and the signals that failed, those meeting the human-judgement condition marked as such); searched and found nothing (all three sources were read and none gave a candidate); not finished (a step stopped: an abort signal, a daily cap, an unreadable page, or an arXiv identifier that failed the shape check); and not looked up by rule (the work is already a published version). Only the third outcome SHALL be reported as "searched these three sources and found no published version", with the search date, and no outcome SHALL be stated as "there is no published version". The work SHALL NOT be changed in the second to fifth outcomes. When an arXiv file is stored as a source in the same run, its note SHALL carry the outcome, including not looked up by rule, and the date.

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
