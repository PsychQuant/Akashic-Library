# author-attribution Specification

## Purpose

How the store records who wrote a work: the work's own full text settles an attribution, every other source is a clue, and an attribution that rests on a clue is marked as unverified.

## Requirements

### Requirement: The source-of-truth rule SHALL name the work's own full text as the basis of an author attribution

The table of `plugin/rules/source-of-truth-over-consent.md` SHALL have a row for author attribution (whether a person wrote a work) whose source of truth is the work's own full text: the byline, the affiliation and the correspondence details printed in it. The row for the other identity judgements (literal to venue or organization, merging of duplicate records) SHALL stay separate.

#### Scenario: A skill looks up what an author attribution rests on

- **WHEN** a skill is about to attribute a work to a person
- **THEN** the rule SHALL tell it that the full text is the basis and that every other source is a clue

##### Example: The table has one author attribution row that names the full text

- **GIVEN** `plugin/rules/source-of-truth-over-consent.md`
- **WHEN** the table rows are read
- **THEN** exactly one row SHALL begin with `| 作者歸屬` and it SHALL contain `全文`, and the row that begins with `| 身分判定` SHALL NOT contain `person`

---
### Requirement: The rule SHALL define two states of an author attribution and how each is written

The section 〈作者歸屬的兩種狀態〉 of the rule SHALL define exactly two states. 未核對: a clue names the person and the full text has not been read; it is written with `resolve-people --apply`. 已由全文核對: the full text was read and the printed name and affiliation match; it is written with `resolve-people --judge`, with a reason that begins with `全文核對：` and carries the page, the printed name and affiliation, and the `sha256:` digest of the full text. A `judged` record whose reason does not begin with `全文核對：` SHALL count as 未核對. A literal that no clue names SHALL stay a literal.

#### Scenario: A work is attributed before its full text is available

- **WHEN** a clue names the person and the full text cannot be read
- **THEN** the work SHALL be attributed in the state 未核對 and carry a tag that says which kind of clue named the person

##### Example: The section gives one command for each state

- **GIVEN** the section 〈作者歸屬的兩種狀態〉
- **WHEN** its state table is read
- **THEN** the 未核對 row SHALL contain `--apply` and not `--judge`, and the 已由全文核對 row SHALL contain `--judge` and `全文核對：`

---
### Requirement: The kinds of clue SHALL be one closed list, kept in the rule

The rule SHALL list the kinds of clue in descending order of credibility as a closed list of seven: `orcid-self`, `cv`, `department`, `crossref`, `openalex`, `semantic-scholar`, `google-scholar`. The list SHALL state for each kind when it names a person. An author profile that a database built by name matching SHALL NOT name a person by itself. The other files SHALL point to the rule and SHALL NOT call any clue decisive evidence.

#### Scenario: A skill meets an ORCID work list

- **WHEN** a work is on an ORCID record and its source is the person
- **THEN** the skill SHALL treat it as the most credible kind of clue, and not as evidence that settles the attribution

##### Example: The clue list has seven kinds in order

- **GIVEN** the section 〈線索的種類〉 of the rule
- **WHEN** the first column of its table is read
- **THEN** it SHALL be `orcid-self`, `cv`, `department`, `crossref`, `openalex`, `semantic-scholar`, `google-scholar` in that order

##### Example: The verification skill has one kind of decisive evidence

- **GIVEN** the section 〈什麼算「決定性」〉 of `plugin/skills/akashic-verify-person/SKILL.md`
- **WHEN** it is read
- **THEN** it SHALL contain `只有 1 類` and `全文`, and SHALL NOT contain `現有 3 類`

##### Example: Retired statements about ORCID are gone

| File | Text that SHALL NOT be there |
| ----- | ----- |
| `plugin/skills/akashic-bootstrap/references/person-sources.md` | `**最高**——本人維護、零消歧錯誤` |
| `.claude/skills/akashic-cv/SKILL.md` | `清單的權威來源是 ORCID` |
| `.claude/skills/akashic-cv/SKILL.md` | `可直接寫入？` |
| `plugin/skills/akashic-verify-person/references/verification-traps.md` | `要當**決定性**證據，只採本人那一批` |
