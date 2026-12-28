## ADDED Requirements

### Requirement: An initials nomination that rests only on an initial read as the family name SHALL be disclosed

An initials key is an *initial-as-family key* when every segment of its family part, split on spaces and on hyphens, is a single letter; the family part is the key without its last space-separated component, which holds the initials. For each occurrence evaluated at the initials tier, the resolver SHALL determine, per person, whether every one of the literal's initials keys that matched that person is an initial-as-family key. When that holds, the candidate for that person SHALL carry `initialAsFamilyOnly` as true and its reason SHALL disclose that the family part of the shared key holds only single letters and is probably an initial rather than a family name; an ambiguity SHALL list which of its person keys are in that class.

The mark SHALL NOT change nomination: initials keys are generated exactly as before (the requirement "Initials matching SHALL NOT guess family-name position" continues to hold), and the set of nominated pairings and of ambiguities in the resolver's report SHALL be the same as without the mark. Candidates nominated at any tier other than initials SHALL carry `initialAsFamilyOnly` as false. The CLI listing SHALL tag a marked row with the class and a pointer to per-row judgement, except that a row which also falls into an exclusion class of higher precedence carries only that class's tag and discloses this class in its reason; a row tagged with this class SHALL also show its number of undecided checks when there are any. The MCP report SHALL carry the mark as a field on candidate rows and as a list of person refs on ambiguity rows. When the CLI shows an ambiguity that has a person in this class, its guidance SHALL point to per-row judgement for that person rather than to adding the spelling as an alias, which would turn a judgement about one work into exact nominations for every work with that spelling.

#### Scenario: A different family name reached through an initial is marked

- **WHEN** an occurrence is evaluated at the initials tier and every initials key it shares with a person is an initial-as-family key
- **THEN** that person's initials-tier candidate carries `initialAsFamilyOnly` as true and its reason discloses the class

##### Example: Which shared keys mark a candidate

| Literal | Person alias | Shared initials keys | `initialAsFamilyOnly` | Notes |
| ------- | ------------ | -------------------- | --------------------- | ----- |
| "J. Stone" | "J. Smith" | "j s" | true | the reported defect |
| "H-H Liu" | "H-H Lu" | "h-h l" | true | hyphenated initials |
| "Liu, H.-H." | "Liu, Hsin-Hui" | "liu hh" | false | comma fixes the family name |
| "J. Smith" | "John Smith" | "smith j" | false | family-last key shared |
| "O, J." | "O, Jin" | "o j" | true | a one-letter family name cannot be told apart by key; it is still nominated |
| "J-2 Stone" | "J-2 Smith" | "j-2 s" | false | a digit is not a letter |
| "HH Liu" | "HH Lu" | "hh l" | false | initials written without a separator form a two-letter family part, which the key cannot tell apart from a real family name such as "Lu" or "Wu"; this occurrence is not marked |

#### Scenario: A marked candidate is still nominated

- **WHEN** resolution runs on a literal whose only match is through an initial-as-family key
- **THEN** the candidate is produced at the initials tier exactly as before; only the mark and the reason text are new

##### Example: J. Stone still nominates J. Smith

- **GIVEN** an entry with literal author "J. Stone" and exactly one person, whose only alias is "J. Smith"
- **WHEN** resolution runs
- **THEN** exactly one candidate is produced, for that person, with tier `initials` and `initialAsFamilyOnly` true, and no ambiguity is reported for that occurrence

#### Scenario: An ambiguity names the persons in the class

- **WHEN** an initials-tier occurrence hits two or more persons and some of them matched only through initial-as-family keys
- **THEN** the ambiguity lists exactly those persons as the class, and the others are not listed

##### Example: J. Smith hits two people

- **GIVEN** an entry with literal author "J. Smith", a person A whose only alias is "John Smith", and a person B whose only alias is "J. Stone"
- **WHEN** resolution runs
- **THEN** an ambiguity with tier `initials` lists A and B, and its initial-as-family list contains B only

#### Scenario: Both faces surface the mark

- **WHEN** a report containing a marked candidate and an unmarked initials candidate is shown by the CLI and serialized by MCP
- **THEN** the CLI tags only the marked row, and the MCP candidate rows carry `initialAsFamilyOnly` true and false respectively

##### Example: MCP rows carry the field

- **GIVEN** the candidate "J. Stone" → the person with alias "J. Smith", and the candidate "Chen, Y.-H." → the person with alias "Chen, Yi-Hau"
- **WHEN** `akashic_resolve_people` lists candidates
- **THEN** the first row has `initialAsFamilyOnly: true` and the second has `initialAsFamilyOnly: false`

### Requirement: A nomination that rests only on an initial read as the family name SHALL NOT be bulk-applied or addressed by position

On the CLI's filter-driven bulk apply (`resolve-people --apply`, the surface gated by "Bulk apply SHALL NOT cross tiers implicitly"), a candidate whose `initialAsFamilyOnly` is true SHALL be excluded from the apply set whatever tier filter is given, and SHALL be listed as excluded with a pointer to per-row judgement. The tier gate SHALL be evaluated on the apply set after this exclusion, together with the exclusions that requirement already names; if there were candidates and these exclusions leave none, no write occurs and the face exits non-zero. When the tier gate itself refuses the run, the refusal SHALL state how many candidates are excluded under this class (a row excluded under a class of higher precedence counts there), and no listing is required. A candidate that falls into more than one exclusion class SHALL be listed exactly once, under the first that applies of: not uniquely locatable, eliminated survivor, initial read as the family name, checked but undecided.

A two-segment identifier resolving to such a candidate SHALL be refused for MCP apply, MCP reject and CLI `--reject`, by the same rule that refuses one resolving to an eliminated survivor; the refused leg SHALL write nothing (an MCP call that combines reject and apply commits its reject leg first and reports each leg separately, as before); a three-segment identifier naming its person SHALL proceed as usual. Per-row `--judge` SHALL remain available for these candidates.

#### Scenario: Bulk apply at the initials tier leaves the marked candidate unapplied

- **WHEN** `resolve-people --apply --tier initials` runs on a store whose initials-tier candidates include a marked and an unmarked one
- **THEN** only the unmarked candidate is applied, and the marked one is listed as excluded with a pointer to per-row judgement while its author slot stays a literal

##### Example: Only the Chen row is applied

- **GIVEN** an initials-tier candidate "J. Stone" → the person with alias "J. Smith" (marked) and an initials-tier candidate "Chen, Y.-H." → the person with alias "Chen, Yi-Hau" (not marked)
- **WHEN** `resolve-people --apply --tier initials` runs
- **THEN** the "Chen, Y.-H." author slot becomes that person's key, the "J. Stone" author slot is still the literal, and the output lists the J. Stone row as excluded

##### Example: Nothing left to apply

- **GIVEN** the only candidate in the store is the marked initials-tier candidate "J. Stone" → the person with alias "J. Smith"
- **WHEN** `resolve-people --apply --tier initials` runs
- **THEN** no work is rewritten, no verdict is written, and the command exits non-zero

#### Scenario: Per-row judgement still writes a marked candidate

- **WHEN** a marked candidate is judged by its three-segment identifier with a reason
- **THEN** the author slot becomes the person's key and a confirmed verdict is written

##### Example: Judge J. Stone for J. Smith

- **GIVEN** the marked candidate "J. Stone" → the person with alias "J. Smith" at author index 0
- **WHEN** `resolve-people --judge <citekey>:0:<personKey>=<reason>` runs
- **THEN** the author slot at index 0 holds that person's key and the person carries a `resolution-confirmed` verdict for the pairing

#### Scenario: A position-only identifier cannot reach a marked candidate

- **WHEN** MCP apply, MCP reject or CLI `--reject` receives a two-segment identifier that resolves to a marked candidate
- **THEN** that leg is refused, naming the three-segment form, and writes nothing; the same call with the three-segment identifier proceeds

##### Example: MCP apply by position is refused

- **GIVEN** the marked candidate "J. Stone" → the person with alias "J. Smith" at position `<citekey>:0`
- **WHEN** `akashic_resolve_people` is called with `confirm_tiers` `["initials"]` and apply `["<citekey>:0"]`, and then with the same `confirm_tiers` and apply `["<citekey>:0:<personKey>"]`
- **THEN** the first call is refused and writes nothing, and the second call applies the pairing

#### Scenario: A row in two exclusion classes is listed once

- **WHEN** a marked candidate is also an eliminated survivor
- **THEN** the bulk apply lists it once among the excluded rows, under the eliminated survivor class

##### Example: Eliminated and marked

- **GIVEN** a literal "J. Stone", a person with alias "J. Smith", and a second person with alias "J. Sand" whose pairing at that position is rejected, so the J. Smith candidate has `eliminatedPairings` 1 and `initialAsFamilyOnly` true
- **WHEN** `resolve-people --apply --tier initials` runs
- **THEN** the row appears once in the excluded listing, under the eliminated survivor heading, and the excluded counts sum to the number of excluded rows
