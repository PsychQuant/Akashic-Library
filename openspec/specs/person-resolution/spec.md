# person-resolution Specification

## Purpose

TBD - created by archiving change 'add-loose-nomination-campaign'. Update Purpose after archive.

## Requirements

### Requirement: Nomination SHALL never merge — apply is a separate, explicit act

The resolver SHALL only nominate pairings between a literal author reference and a person record. Promotion of a literal to a key SHALL occur only through an explicit apply step confirmed by the user. No tier of matching, however confident, SHALL cause an automatic rewrite of an entry.

#### Scenario: High-confidence match still requires apply

- **GIVEN** a literal that exactly matches an alias of exactly one person
- **WHEN** resolution runs
- **THEN** the pairing appears as a candidate and the entry remains unchanged until an explicit apply names that candidate


<!-- @trace
source: add-loose-nomination-campaign
updated: 2026-08-17
code:
  - .vscode/launch.json
-->

---
### Requirement: Matching tiers SHALL be a closed enumeration of four

Candidate nomination SHALL classify each pairing into exactly one of four tiers, in descending confidence order: `exact` (normalized alias equality), `confirmed-elsewhere` (same literal previously confirmed to the same person in another entry), `reorder` (token-reorder equality), `initials` (family-plus-initials equality). No other matching form SHALL nominate. Romanization variants (e.g. Wade-Giles vs pinyin) SHALL NOT match under any tier; adding such a form requires a new decision recorded in this spec.

#### Scenario: Token reorder nominates at reorder tier

- **GIVEN** an entry with literal author "Yung-Fong Hsu" and a person whose alias set includes "Hsu, Yung-Fong"
- **WHEN** resolution runs
- **THEN** a candidate for that person is nominated with tier `reorder`

#### Scenario: Initials form nominates at initials tier

- **GIVEN** an entry with literal author "Chen, Y.-H." and exactly one person whose alias set includes "Chen, Yi-Hau"
- **WHEN** resolution runs
- **THEN** a candidate for that person is nominated with tier `initials`

#### Scenario: Romanization variant does not nominate

- **GIVEN** an entry with literal author "Xu, Yung-Fong" and a person whose aliases contain only "Hsu, Yung-Fong"
- **WHEN** resolution runs
- **THEN** no candidate is nominated for that person under any tier


<!-- @trace
source: add-loose-nomination-campaign
updated: 2026-08-17
code:
  - .vscode/launch.json
-->

---
### Requirement: A literal occurrence SHALL nominate only at its highest matching tier

For each literal occurrence, the resolver SHALL evaluate tiers in descending confidence order and nominate only at the first tier with at least one hit. Lower tiers SHALL be suppressed for that occurrence, so the same pairing never appears twice in one report.

#### Scenario: Exact hit suppresses looser tiers

- **GIVEN** a literal that matches one person exactly and would also match the same person by token reorder
- **WHEN** resolution runs
- **THEN** exactly one candidate is nominated, with tier `exact`


<!-- @trace
source: add-loose-nomination-campaign
updated: 2026-08-17
code:
  - .vscode/launch.json
-->

---
### Requirement: Two or more hits within the nominating tier SHALL be reported as ambiguity

When the nominating tier yields two or more distinct person keys, the resolver SHALL report an ambiguity carrying that tier instead of any candidate. Ambiguities SHALL NOT be applicable.

The sanctioned exit for an ambiguity is verified alias promotion: after human verification, the literal's correct spelling is recorded as a variant alias on the right person **together with a provenance reference documenting the verification**, whereupon the occurrence nominates at the exact tier and is applied explicitly. Guidance surfaces SHALL NOT direct operators to add discriminator fields (ORCID, affiliation) as a way to change nomination — the matching key space is names only, and discriminators inform the human, not the resolver.

#### Scenario: Initials collision becomes ambiguity

- **GIVEN** a literal "C-H Chen" and two persons whose aliases reduce to the same family-plus-initials key
- **WHEN** resolution runs
- **THEN** an ambiguity with tier `initials` listing both person keys is reported and no candidate is produced for that occurrence


<!-- @trace
source: add-loose-nomination-campaign
updated: 2026-08-17
code:
  - .vscode/launch.json
-->

---
### Requirement: Initials matching SHALL NOT guess family-name position

When a name carries a comma, the resolver SHALL treat the token(s) before the comma as the family name. When a name carries no comma, the resolver SHALL evaluate both family-first and family-last readings and SHALL NOT prefer either. Initials keys SHALL be generated only for names containing Latin letters.

#### Scenario: Comma fixes the family name

- **GIVEN** the alias "Chen, Chun-Houh"
- **WHEN** initials keys are generated
- **THEN** exactly one key is produced, with family "chen" and initials "ch"

#### Scenario: CJK name skips initials tier

- **GIVEN** the literal "鄭澈"
- **WHEN** initials keys are generated
- **THEN** no initials key is produced and reorder-tier matching remains available


<!-- @trace
source: add-loose-nomination-campaign
updated: 2026-08-17
code:
  - .vscode/launch.json
-->

---
### Requirement: Confirmed verdicts SHALL be reused as nomination knowledge

The resolver SHALL accept the set of previously confirmed pairings, derived from `resolution-confirmed` verdict references on person records. A literal occurrence whose normalized form equals the normalized literal of a confirmed pairing SHALL be nominated for that person with tier `confirmed-elsewhere`, unless that exact (entry, literal, person) pairing has been rejected. Applying a candidate SHALL NOT write the literal into the person's name set.

#### Scenario: Confirmation in one entry nominates the same literal elsewhere

- **GIVEN** the literal "Yung-Fong Hsu" confirmed to person `hsu-yung-fong` in entry X
- **AND** entry Y carries the same literal with no exact alias match
- **WHEN** resolution runs
- **THEN** entry Y's occurrence is nominated for `hsu-yung-fong` with tier `confirmed-elsewhere` and applying it does not modify the person's names


<!-- @trace
source: add-loose-nomination-campaign
updated: 2026-08-17
code:
  - .vscode/launch.json
-->

---
### Requirement: Rejected pairings SHALL be suppressed across all tiers

A pairing rejected by verdict SHALL NOT be re-nominated at any tier. Suppression matching SHALL use the same normalization as nomination — a rejection recorded with a normalization-equivalent variant of the literal suppresses the pairing. The same literal in a different entry is a distinct observation and SHALL be nominated normally.

Hits within a tier are counted after rejected pairings are removed. Two consequences are normative, not incidental: (a) when removal leaves exactly one hit, that survivor is nominated as a candidate, and its reason SHALL disclose that same-key candidates were eliminated by rejection; (b) when removal empties a tier, evaluation falls through to lower tiers, and a nomination produced this way carries the same disclosure.

#### Scenario: Rejection suppresses loose re-nomination

- **GIVEN** a pairing (entry X, literal L, person P) rejected by verdict
- **AND** literal L would match person P at reorder tier
- **WHEN** resolution runs
- **THEN** no candidate for (X, L, P) appears, while the same literal in entry Y still nominates P

#### Scenario: Rejection recorded with a punctuation variant still suppresses

- **GIVEN** a rejection recorded with literal "Cheng–Der Fuh" (EN DASH)
- **AND** the entry carries literal "Cheng-Der Fuh" (ASCII hyphen)
- **WHEN** resolution runs
- **THEN** the pairing is suppressed — normalization applies to suppression exactly as it applies to nomination

#### Scenario: Elimination survivor is disclosed

- **GIVEN** two persons both matching a literal at the exact tier, one of whose pairings is rejected
- **WHEN** resolution runs
- **THEN** the other person is nominated as a candidate and the reason discloses the eliminated same-key candidate


<!-- @trace
source: add-loose-nomination-campaign
updated: 2026-08-17
code:
  - .vscode/launch.json
-->

---
### Requirement: Confirmed-pairing nomination SHALL consume only work-holder verdicts

The confirmed-elsewhere tier SHALL derive its knowledge exclusively from `resolution-confirmed` verdicts whose pairing holder kind is a work. Verdicts held for other pairing families SHALL NOT feed person nomination.

#### Scenario: Organization-family verdict does not nominate a person

- **GIVEN** a confirmed pairing whose holder kind is a person (an organization-family verdict)
- **WHEN** resolution runs against an entry carrying the same literal
- **THEN** no confirmed-elsewhere candidate is produced


<!-- @trace
source: add-loose-nomination-campaign
updated: 2026-08-17
code:
  - .vscode/launch.json
-->

---
### Requirement: Verdicts SHALL record the nominating tier's calibration class

Applying or rejecting a candidate SHALL write a verdict whose rule name is derived from the candidate's tier, drawn from a closed mapping (exact → `author-name-exact`; confirmed-elsewhere → `author-name-confirmed-elsewhere`; reorder → `author-name-reorder`; initials → `author-name-initials`). Calibration counts SHALL bucket pending candidates by each candidate's own tier-derived rule. Legacy verdicts without a rule tail default to the exact rule — they predate loose tiers and the default is semantically correct.

#### Scenario: Loose-tier apply is traceable afterwards

- **GIVEN** a reorder-tier candidate
- **WHEN** it is applied
- **THEN** the stored verdict's rule reads `author-name-reorder`, and the exact tier's calibration history is unchanged


<!-- @trace
source: add-loose-nomination-campaign
updated: 2026-08-17
code:
  - .vscode/launch.json
-->

---
### Requirement: Apply SHALL address a nominated pairing, not a position

Candidate identifiers listed for apply — and the identifiers every shipped face sends — SHALL pin the nominated person (`citekey:authorIndex:personKey`). When an identifier's pinned person no longer matches the current nomination at that position, apply SHALL fail explicitly, naming both persons, and SHALL NOT write anything. A two-segment legacy identifier is accepted and resolves to the position's current unique nomination — it carries no pin, so hand-typed legacy ids trade retarget protection for brevity; faces SHALL NOT emit the legacy form. In a combined apply+reject call, cross-leg coordination SHALL match at the pairing level (`citekey:authorIndex` plus the pinned person when the apply identifier carries one): a pinned apply id whose person differs from the rejected pairing at the same position is a distinct pairing and proceeds to the apply leg, while a legacy (unpinned) apply id at a rejected position is treated as the rejected pairing and skipped. Coordination SHALL use the service's internal untruncated pairings, never sanitised response echoes. Single-leg response shapes remain unchanged.

#### Scenario: Retargeted nomination refuses a stale pinned id

- **GIVEN** a listed identifier pinned to person A at some position
- **AND** the nomination at that position now targets person B
- **WHEN** apply is invoked with the stale identifier
- **THEN** the call fails naming A and B, and no entry or verdict is written


<!-- @trace
source: add-loose-nomination-campaign
updated: 2026-08-17
code:
  - .vscode/launch.json
-->

---
### Requirement: Bulk apply SHALL NOT cross tiers implicitly

The gated surface is a **closed enumeration of one**: the CLI's filter-driven bulk apply (`resolve-people --apply`, whose apply set is produced by filters rather than by naming identifiers). On that surface, applying any looser-than-exact candidate SHALL require naming the tier explicitly, and scoping by entry or person SHALL NOT exempt the requirement — narrowing does not attest tier awareness, and person scoping in particular selects exactly the co-keyed rows a name-collision defect produces.

The MCP apply is **deliberately outside this gate**: its apply set is a list of explicit per-row identifiers, each row's tier is disclosed in the listing, and the campaign skill binds its operators to per-tier batching discipline. This asymmetry is recorded in `mcp-cli-parity.md`; a tier-acknowledgment parameter for the MCP face is tracked as a follow-up, not silently absent. Do not generalize this requirement to "every face" — that unqualified form was the R2→R3 defect (an undefined blanket term whose reach exceeded the enumerated surfaces).

#### Scenario: Bare bulk apply refuses on mixed tiers

- **GIVEN** an apply set (the filtered candidates after eliminated survivors are excluded) containing reorder- and initials-tier rows
- **WHEN** an unscoped bulk apply is invoked
- **THEN** the face refuses with the tier breakdown and no write occurs

#### Scenario: Person-scoped bulk apply still requires the tier

- **GIVEN** a bulk apply scoped to one person whose selected rows include an initials-tier candidate
- **WHEN** it is invoked without a tier filter
- **THEN** the face refuses and no write occurs

#### Scenario: Bulk apply excludes an eliminated survivor (#624)

- **GIVEN** a candidate that is the sole survivor after other same-position candidates were rejected (its `eliminatedPairings` is greater than zero)
- **WHEN** a filter-driven bulk apply is invoked, with or without a tier filter
- **THEN** that candidate is not applied and is listed as excluded with a pointer to per-row judgement; the tier gate is evaluated on the apply set after this exclusion; if nothing remains, no write occurs and the face exits non-zero
- **AND** a two-segment identifier resolving to such a candidate is refused for MCP apply, MCP reject and CLI `--reject` (it names a position, not a person; the CLI bulk apply only ever sends three-segment identifiers), while a three-segment identifier naming its person proceeds as usual
- **AND** a three-segment identifier shared by two positions (duplicate citekey) is refused rather than resolved to either one

#### Scenario: A duplicated citekey is never resolved by guessing (#627)

- **GIVEN** a citekey that does not locate exactly one work (a supported corrupt state): two works share the citekey — including two copies of one work that also share its identifier — or the work shares its identifier with another work under a different citekey
- **WHEN** any resolve-people write targets that citekey — explicit apply or reject identifiers (two- or three-segment), judge or refute, author split, un-split, removal, organization attribution, or an adjudication accept — or a filter-driven bulk apply includes a candidate on it, or an unrelated apply runs in the same store
- **THEN** neither work is rewritten and no verdict is written for it: explicit identifiers, the author-slot operations and the adjudication accept are refused by name, judge and refute skip that pairing by name while the rest proceed (if the index then cannot be rebuilt, the call reports that failure naming the judged or refuted and the skipped pairings), and the bulk apply excludes and lists such candidates while applying the rest

#### Scenario: A confirmed verdict is written only where the author slot changed (#627)

- **GIVEN** an apply or judge call
- **WHEN** a pairing in it does not end up rewriting its author slot
- **THEN** no confirmed verdict is written for that pairing, it is not reported as applied or judged, and the response names it

#### Scenario: One author slot cannot be judged for two people in one call (#627)

- **GIVEN** a judge call that assigns the same author slot to two different people
- **WHEN** it is submitted
- **THEN** the whole call is refused and nothing is written; refuting several people for one slot remains allowed


<!-- @trace
source: add-loose-nomination-campaign
updated: 2026-08-17
code:
  - .vscode/launch.json
-->

---
### Requirement: Every reported row SHALL disclose its tier on all faces

Candidates and ambiguities SHALL carry their tier in the resolver report, and every consuming face (CLI, MCP, App) SHALL surface it. Existing fields remain; the recorded contract changes accompanying the tier work (three-segment pinned identifiers, tier-derived verdict rules, normalized rejection suppression, elimination disclosure, and the bulk-apply tier gate) are deliberate and documented — the report shape is additive, the apply contract is not.

#### Scenario: MCP report carries tier

- **GIVEN** a resolution report containing a reorder-tier candidate
- **WHEN** the MCP face serializes it
- **THEN** the candidate row includes a `tier` field with value `reorder` alongside the existing fields

<!-- @trace
source: add-loose-nomination-campaign
updated: 2026-08-17
code:
  - .vscode/launch.json
-->

---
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


<!-- @trace
source: idd-760-initial-as-family-name
updated: 2026-12-28
code:
  - .githooks/plugin-shell-versions.txt
  - Sources/AkashicCore/LooseNameKey.swift
  - Sources/AkashicEntity/PersonResolver.swift
  - Sources/AkashicMCPKit/AkashicService.swift
  - Sources/akashic-mcp/Server.swift
  - Sources/akashic/Commands.swift
  - changelog/2026-12-28-initial-as-family-name-760.md
  - docs/rulings/mcp-cli-parity.md
  - plugin/.claude-plugin/plugin.json
  - plugin/CHANGELOG.md
  - plugin/skills/akashic-bootstrap/references/writing-to-the-store.md
  - plugin/skills/akashic-disambiguate/SKILL.md
  - plugin/skills/akashic-promote-literals/SKILL.md
-->

---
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

<!-- @trace
source: idd-760-initial-as-family-name
updated: 2026-12-28
code:
  - .githooks/plugin-shell-versions.txt
  - Sources/AkashicCore/LooseNameKey.swift
  - Sources/AkashicEntity/PersonResolver.swift
  - Sources/AkashicMCPKit/AkashicService.swift
  - Sources/akashic-mcp/Server.swift
  - Sources/akashic/Commands.swift
  - changelog/2026-12-28-initial-as-family-name-760.md
  - docs/rulings/mcp-cli-parity.md
  - plugin/.claude-plugin/plugin.json
  - plugin/CHANGELOG.md
  - plugin/skills/akashic-bootstrap/references/writing-to-the-store.md
  - plugin/skills/akashic-disambiguate/SKILL.md
  - plugin/skills/akashic-promote-literals/SKILL.md
-->