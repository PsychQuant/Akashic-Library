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

The section 〈作者歸屬的兩種狀態〉 of the rule SHALL define exactly two states. 未核對: the position is attributed to the person on the strength of a clue, and the full text has not confirmed it; it is written with `resolve-people --apply`. 已由全文核對: the full text was read and the printed name and affiliation match; it is written with `resolve-people --judge`, with a reason that begins with `全文核對：` and carries the page, the printed name and affiliation, and the `sha256:` digest of the full text. A work that only a clue leads to MAY be created with the bibliographic values of that source, crawled aggregators excepted, to be checked against the full text later: this is part of the second exception in rule 4. A `judged` record whose reason does not begin with `全文核對：` SHALL count as 未核對. A literal that no clue names and that the full text does not confirm SHALL stay a literal. A literal that `--apply` refuses (it matches several people, or the person is not a candidate) SHALL stay a literal too, and the work SHALL still carry the tag of the clue; it SHALL NOT be written with `--judge` on the strength of a clue, because a later judgement with another reason is skipped and the state could not be raised.

#### Scenario: A work is attributed before its full text is available

- **WHEN** a clue names the person, the literal has one candidate, and the full text cannot be read
- **THEN** the work SHALL be attributed in the state 未核對 and carry a tag that says which kind of clue named the person

##### Example: The section gives one command for each state

- **GIVEN** the section 〈作者歸屬的兩種狀態〉
- **WHEN** its state table is read
- **THEN** the 未核對 row SHALL contain `--apply` and not `--judge`, and the 已由全文核對 row SHALL contain `--judge` and `全文核對：`

#### Scenario: A clue names a person on an ambiguous row

- **WHEN** a clue names one of the people that an ambiguous literal matches, and the full text has not been read
- **THEN** the literal SHALL stay and the work SHALL carry the tag `clue:<kind>:<person-key>`

##### Example: The first case keeps the literal and still records the clue

- **GIVEN** the section 〈每一種情況怎麼寫〉 of the rule
- **WHEN** the row that begins with `| 有線索指名他，全文還沒證實也沒推翻` is read
- **THEN** it SHALL contain `歧義列` and `留姓名文字`, and the section SHALL contain `不論落在哪一列`

---
### Requirement: The kinds of clue SHALL be one closed list, kept in the rule

The rule SHALL list the kinds of clue in descending order of credibility as a closed list of seven: `orcid-self`, `cv`, `department`, `crossref`, `openalex`, `semantic-scholar`, `google-scholar`. The list SHALL state for each kind when it names a person. An ORCID entry counts as `orcid-self` only when the `source-orcid.path` of its source equals the person's iD; an equal display name SHALL NOT be enough. The affiliation that names a person through OpenAlex SHALL be the printed one (`raw_affiliation_strings`), not the institution that OpenAlex assigned, and a clue of any kind SHALL name a person only when it points to one author position of the work. A source outside the list SHALL only be used to find works. An author profile that a database built by name matching SHALL NOT name a person by itself. The other files SHALL point to the rule and SHALL NOT call any clue decisive evidence.

#### Scenario: A skill meets an ORCID work list

- **WHEN** a work is on an ORCID record and its source is the person
- **THEN** the skill SHALL treat it as the most credible kind of clue, and not as evidence that settles the attribution

##### Example: The clue list has seven kinds in order

- **GIVEN** the section 〈線索的種類〉 of the rule
- **WHEN** the first column of every data row of its table is read
- **THEN** it SHALL be exactly `orcid-self`, `cv`, `department`, `crossref`, `openalex`, `semantic-scholar`, `google-scholar` in that order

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

#### Scenario: Two people have the same name on ORCID

- **WHEN** an ORCID entry has a source whose display name equals the person's name and whose iD is another one
- **THEN** the entry SHALL NOT count as `orcid-self`

##### Example: The clue and the skill compare the iD

- **GIVEN** the row `orcid-self` of the clue table and the section 〈兩則來源可靠性事實〉 of `plugin/skills/akashic-verify-person/SKILL.md`
- **WHEN** they are read
- **THEN** the row SHALL contain `source-orcid.path`, and the section SHALL contain `只有 `source-orcid.path` 等於本人 iD 的條目算自報` and SHALL NOT contain `.institutions`; `verification-traps.md` and `person-sources.md` SHALL name the iD on every line that speaks of entries the person made (`本人登錄`)

#### Scenario: Two authors of one work share a family name and initials

- **WHEN** OpenAlex lists two authors of a work whose family name and initials equal the literal
- **THEN** neither affiliation SHALL count as a clue that names the person

##### Example: The clue needs exactly one matching author

- **GIVEN** the section 〈線索的種類〉 of the rule and the section 〈兩則來源可靠性事實〉 of `plugin/skills/akashic-verify-person/SKILL.md`
- **WHEN** they are read
- **THEN** the first SHALL contain `這一篇有兩個作者位都可能是他時，不算指名` and the second SHALL contain `相同的要剛好一位`

---
### Requirement: The rule SHALL hold the only table of what to write in each case

The section 〈每一種情況怎麼寫〉 of `plugin/rules/source-of-truth-over-consent.md` SHALL hold a closed table of six cases, read from the top, the first case that matches being the one to use: first what the full text shows, then whether a clue names the person. It SHALL say for each case what to write when the author position is still a literal and when it is already attributed to the person. A position that a clue names SHALL carry the tag of the clue in every case. The other files SHALL point to that table and SHALL NOT give a way out of their own. An attribution that the full text disproves SHALL be taken back before it is refused: `--refute` rejects a position that is attributed to the person, so the position is first returned to the printed name with `update-entry --replace-authors` and its `release`, and only then refused. The user SHALL see every write of that sequence and agree before the first of them. A position that is attributed to another person SHALL be changed only after the full text confirms the person: the other person is taken back first. A pair that was judged before with another reason cannot be raised, because a later judgement is skipped; the skill SHALL report it. The rule SHALL say which contradiction remains afterwards and that no tool deletes a work; a work SHALL NOT be deleted by hand.

#### Scenario: The full text shows that a recorded attribution is wrong

- **WHEN** a position is attributed to a person and the full text prints another person
- **THEN** the skill SHALL return the position to the printed name, record the refusal, and report the older judgement that stays in the store

##### Example: The table covers six cases and says how to take an attribution back

- **GIVEN** the section 〈每一種情況怎麼寫〉
- **WHEN** the first column of every data row and the row that begins with `| 全文證實不是他` are read
- **THEN** the column SHALL be `全文證實是他`, `全文證實不是他`, `有線索指名他，全文還沒證實也沒推翻`, `沒有線索指名他，年代或領域明顯不合`, `沒有線索指名他，查過仍判不出來`, `沒有線索指名他，也還沒查`; the row SHALL contain `先退回姓名文字，再 `--refute``; and the section SHALL contain `--replace-authors`, `release`, `用第一個符合的`, `作者位已經歸給別人時` and `升不上去`

#### Scenario: A skill is about to write the result of a check

- **WHEN** `akashic-verify-person`, `akashic-promote-literals` or `akashic-cv` has a result to write
- **THEN** it SHALL use the case table of the rule

##### Example: The skills no longer give their own way out

- **GIVEN** the three skill files
- **WHEN** they are read
- **THEN** each SHALL contain `每一種情況怎麼寫`; `akashic-verify-person` SHALL NOT contain `→ 顯式 apply` or `**只記錄結論、不寫入**`; and `akashic-promote-literals` SHALL NOT contain `升 exact 再 apply`, `把未核對的核對完` or `只是這個提名明顯不合`; and `akashic-cv` SHALL NOT contain `補進 person 的 `names` 再跑一次`

---
### Requirement: A batch attribution SHALL be limited to the works that a clue names

`akashic-cv` SHALL pass the citekeys of the works that a clue names to `resolve-people`, together with the tier. The filter on the person alone SHALL NOT be used to write, because it also takes older works that only have the same name. A clue outside the closed list SHALL NOT attribute a work. The tag of the clue SHALL be written before the attribution, so that an interrupted run leaves no attribution without its clue.

#### Scenario: A CV brings in a batch of works

- **WHEN** the works of a CV were imported and one older work in the store has the same author name but no clue
- **THEN** the older work SHALL stay as it is

##### Example: The batch command names the works

- **GIVEN** `.claude/skills/akashic-cv/SKILL.md`
- **WHEN** its command lines that begin with `akashic resolve-people` and contain `--apply` are read
- **THEN** there SHALL be exactly one, it SHALL contain `--citekey` and `--tier exact`, the first line that begins with `akashic tag <citekey> --add clue:<種類>:` SHALL come before it, and the file SHALL NOT contain `OpenAlex、Scopus 等聚合來源`
