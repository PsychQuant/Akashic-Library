## MODIFIED Requirements

### Requirement: The fetch contract version SHALL be 14

`akashic fulltext contract` SHALL print `fulltext-contract 14`, and the skill's step 0 SHALL require at least 14. Version 14 SHALL mean that on an Internet Archive item page `fetch` follows only this item's own download links, the `_text.pdf` one first, and follows no link when the item lists no PDF of its own (see the capability `fulltext-archive-item-link`); the subcommands, the exit codes and stdout lines of `fetch`, `take` and `attempt`, the hand-over reasons, the hints and the pages that pause the whole run are those of version 13.

#### Scenario: Contract printed

- **WHEN** `akashic fulltext contract` runs
- **THEN** it SHALL print `fulltext-contract 14`

##### Example: Skill and CLI agree on contract 14

- **GIVEN** the CLI's contract version and the skill's step-0 threshold
- **WHEN** they are compared
- **THEN** both SHALL be 14

##### Example: The tab-unchanged hint points to the landing table

- **GIVEN** a `fetch` run that ends with the hand-over reason `tab-unchanged`
- **WHEN** its stderr is read
- **THEN** it SHALL contain `Following the link was the click: do not click it again` and `judge what happened as the skill's landing table says`, and SHALL NOT contain `wait once and then hand the item to the person`
