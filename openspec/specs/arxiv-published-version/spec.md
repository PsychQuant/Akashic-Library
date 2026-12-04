# arxiv-published-version Specification

## Purpose

When a work in the Akashic store, or a file obtained for it, is an arXiv preprint, the akashic-bootstrap and akashic-fetch-fulltext skills look for the version published in a journal and record both. This capability fixes when that lookup runs, which sources it reads in which order, how a candidate is verified, and what is written when it is found and when it is not.

## Requirements

### Requirement: The published-version lookup SHALL run on four triggers

The akashic-bootstrap skill (when it creates a work or completes its bibliographic fields) and the akashic-fetch-fulltext skill (when it obtains a full text) SHALL run the published-version lookup when any one of these holds: the work's `fields.eprinttype` is `arxiv` (case-insensitive); one of its DOIs starts with `10.48550/arXiv.` (case-insensitive); the URL the work or file came from is on `arxiv.org`; or, when Claude reads the first page of a file after `fulltext take` ended with exit 5, that page carries an arXiv version stamp. The skills SHALL state that `fulltext take` does not report an arXiv stamp, so the fourth trigger is judged by Claude reading the first page, and that a file taken with exit 0 is not covered by it. The lookup SHALL NOT run for a work that is already a published version: one whose type is `periodical-article` and that has a DOI not starting with `10.48550/`. In akashic-fetch-fulltext the lookup SHALL run before the file is stored, so that the stored source's note can carry its result.

No executable check: the lookup is performed by the model following the skill text; a check that the text contains a sentence verifies wording, not behaviour. Acceptance is traceability of each trigger to a sentence in the skill text, and the first real run writes its observations back under site-knowledge-goes-back-into-the-plugin.

#### Scenario: A DOI-only arXiv entry triggers the lookup

- **WHEN** bootstrap completes a work whose only DOI is `10.48550/arxiv.2301.00001`
- **THEN** it SHALL run the published-version lookup before its dry-run report

#### Scenario: A published version does not trigger the lookup again

- **WHEN** a `periodical-article` work with DOI `10.1000/journal.1` carries `fields.eprinttype: arxiv`
- **THEN** the lookup SHALL NOT run for it

---
### Requirement: The lookup SHALL read three sources in a fixed order through safari-browser

The lookup SHALL read, in this order, stopping at the first source whose candidate passes the reverse verification and moving to the next source when a source gives no candidate or only candidates that fail (including candidates held for human judgement): (1) the arXiv abstract page `https://arxiv.org/abs/<id>` for its journal reference and related DOI fields; (2) the DataCite record `https://api.datacite.org/dois/10.48550/arxiv.<id>`, taking the entry of `relatedIdentifiers` whose `relationType` is `IsVersionOf` and whose `relatedIdentifierType` is `DOI`; (3) only when both give nothing, a Crossref `query.bibliographic` search on the title and first author with `filter=type:journal-article`. Every request SHALL go through safari-browser as web-access.md describes. The skill text SHALL mark as not measured the label and position of the two abstract-page fields and the relation type `IsPreviousVersionOf`; a DOI under `IsPreviousVersionOf` SHALL NOT be taken as a candidate and SHALL be named in the report. The skills SHALL NOT read the `export.arxiv.org` API.

No executable check: same reason as the trigger requirement; the order is followed by the model reading the procedure.

#### Scenario: DataCite gives the published DOI

- **WHEN** the abstract page shows no journal reference and the DataCite record has an `IsVersionOf` entry of type DOI that passes the reverse verification
- **THEN** that DOI SHALL be taken and Crossref SHALL NOT be searched

#### Scenario: A failed candidate moves the lookup on

- **WHEN** the DataCite `IsVersionOf` DOI fails the reverse verification
- **THEN** the lookup SHALL go on to the Crossref search

---
### Requirement: Every candidate DOI SHALL be reverse-verified against the preprint

A candidate DOI SHALL be looked up at `https://api.crossref.org/works/<doi>` and compared on four signals: title against the preprint title (similarity at least 0.92); journal against the abstract page's journal reference when there is one (similarity at least 0.75), otherwise the Crossref `container-title` SHALL be non-empty and the report SHALL say there was no preprint-side journal to compare; year within one of the journal reference's year when there is one, otherwise the published year SHALL NOT be earlier than one year before the preprint's first submission; and type `journal-article`. When the title falls below the threshold but the first author's family name matches and the year condition holds, the candidate SHALL be reported as needing human judgement and SHALL NOT be written.

No executable check: the comparison is carried out by the model on fetched records; the thresholds are stated in the text for the model to apply.

#### Scenario: A retitled journal version is held for review

- **WHEN** the candidate's title similarity to the preprint is 0.70 and its first author and year match
- **THEN** the dry-run report SHALL list it under needing human judgement and nothing SHALL be written for it

---
### Requirement: A found published version SHALL be recorded beside the preprint, never merged into it

When a candidate passes, the published version SHALL be created as, or matched to, one `periodical-article` work carrying the arXiv identifier in `fields.eprint` and `arxiv` in `fields.eprinttype`. When the preprint is also a work in the store, the two SHALL be linked with a `related` relation; neither SHALL be merged or deleted. The published full text SHALL be obtained through akashic-fetch-fulltext, and an arXiv file already in hand SHALL be kept as a separate source whose note names it a preprint with its version (v1, v2 and so on). The report SHALL give the page counts of both versions, say where they differ when the counts differ greatly, and list any supplementary-material DOI for the user to decide on. Creating a new published-version work SHALL be shown to the user as a dry run before it is written; adding a reverse-verified DOI and volume, issue and pages to an existing work MAY be written directly.

No executable check: the writes go through existing store commands chosen by the model; no command in this change enforces the procedure.

#### Scenario: Both versions already exist

- **WHEN** the preprint and its verified journal version are both works in the store
- **THEN** they SHALL be linked as `related` and both SHALL remain

---
### Requirement: A lookup that finds nothing SHALL leave the work unchanged and say what was searched

When none of the three sources yields a candidate that passes, the work SHALL NOT be changed. The result SHALL be reported as "searched these three sources and found no published version" with the search date, and SHALL NOT be stated as "there is no published version". When an arXiv file is being stored as a source in the same run, the same sentence and date SHALL be written into that source's note.

No executable check: the reporting is done by the model following the skill text.

#### Scenario: A preprint with no journal version

- **WHEN** bootstrap runs the lookup on an arXiv-only work and no source yields a candidate
- **THEN** the work SHALL be unchanged and the report SHALL name the three sources and the date
