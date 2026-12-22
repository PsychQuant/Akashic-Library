## REMOVED Requirements

### Requirement: The fetch contract version SHALL be 13

**Reason**: Version 14 adds the link choice on Internet Archive item pages (capability `fulltext-archive-item-link`); a skill that relies on it has to tell a version-13 CLI apart.

**Migration**: Replaced by "The fetch contract version SHALL be 14" below. A CLI at version 13 is rejected by the skill's step 0; rebuild or update the CLI.

## ADDED Requirements

### Requirement: The fetch contract version SHALL be 14

`akashic fulltext contract` SHALL print `fulltext-contract 14`, and the skill's step 0 SHALL require at least 14. Version 14 SHALL mean that on an Internet Archive item page `fetch` follows the page's `_text.pdf` link before any other PDF link (see the capability `fulltext-archive-item-link`); the subcommands, the exit codes and stdout lines of `fetch`, `take` and `attempt`, the hand-over reasons, the hints and the pages that pause the whole run are those of version 13.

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
