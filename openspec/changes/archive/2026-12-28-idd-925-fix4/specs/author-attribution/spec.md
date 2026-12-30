## MODIFIED Requirements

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
