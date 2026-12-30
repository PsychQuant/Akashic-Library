# s2-interface-bounds Specification

## Purpose

Five bounds of the Semantic Scholar (S2) interface: when a test may redirect the throttle state, which identifiers may leave the machine, how callers queue behind a back-off, what may shorten a result, and what the status line may claim about the key.

## Requirements

### Requirement: The throttle state directory is redirected only beside another test override

The interface SHALL accept `AKASHIC_S2_STATE_DIR` only while `AKASHIC_S2_BASE_URL` or `AKASHIC_S2_KEYCHAIN_SERVICE` holds an accepted value. Otherwise it SHALL stop before any keychain read or request, name the variable, and exit with code 1 on the CLI, because a redirected state file takes the process out of the machine-wide rate limit.

#### Scenario: The state directory alone is refused

- **WHEN** `AKASHIC_S2_STATE_DIR` is an absolute path and neither other override is set
- **THEN** the command is refused and the message names `AKASHIC_S2_STATE_DIR` and both other overrides

##### Example: Only the state directory is set

- **GIVEN** `AKASHIC_S2_STATE_DIR=/tmp/s2-state`
- **WHEN** the settings are resolved
- **THEN** resolution fails with the error for a state directory outside tests

#### Scenario: A test override lets the state directory through

- **WHEN** `AKASHIC_S2_STATE_DIR` is an absolute path and at least one other override is accepted
- **THEN** the throttle state file lives in that directory

##### Example: Either of the other two overrides

| Other override | State directory |
| --- | --- |
| `AKASHIC_S2_BASE_URL=http://127.0.0.1:9` | `/tmp/s2-state` |
| `AKASHIC_S2_KEYCHAIN_SERVICE=akashic-test-x` | `/tmp/s2-state` |

---
### Requirement: Batch sends only documented identifier forms

`batch` SHALL check every identifier before sending and SHALL send none when one of them is in no accepted form. The accepted forms are a closed list taken from the S2 API documentation: 40 hexadecimal characters; `CorpusId:`, `MAG:`, `PMID:` followed by digits; `PMCID:` followed by digits, with or without `PMC`; `DOI:` followed by a DOI; `ARXIV:` and `ACL:` followed by any text; `URL:` followed by an `http` or `https` address with a host and without a user name or password; and a bare DOI. Prefixes SHALL be compared without regard to case. An identifier SHALL be at most 512 characters and hold no whitespace or control character. The refusal SHALL give the position and the accepted forms and SHALL NOT repeat the identifier. The CLI and the MCP tool SHALL share this check.

#### Scenario: A line in no accepted form is refused

- **WHEN** one of the identifiers matches no accepted form
- **THEN** no request is sent, and the error names the position of that identifier without its text

##### Example: Secrets and other text in the ids file

- **GIVEN** the ids `DOI:10.1/ok` and `API_KEY=SECRET-VALUE`
- **WHEN** `batch` runs
- **THEN** it is refused, the message names the second identifier and does not contain `SECRET-VALUE`, and no request is sent

#### Scenario: Every documented form is sent

- **WHEN** every identifier matches an accepted form
- **THEN** one request carries them all as given, with `DOI:` added to a bare DOI

##### Example: The accepted forms

| Identifier | Sent as |
| --- | --- |
| `649def34f8be52c8b66281af98ae884c09aef38b` | unchanged |
| `corpusid:215416146` | unchanged |
| `ARXIV:2106.15928` | unchanged |
| `PMCID:PMC2323736` | unchanged |
| `URL:https://arxiv.org/abs/2106.15928v1` | unchanged |
| `10.1/x` | `DOI:10.1/x` |

---
### Requirement: Slots queued behind a back-off are kept

While a 429 back-off is in effect, a reserved send slot SHALL be no earlier than the end of the back-off, and the 60-second threshold that marks a stored slot as stale SHALL be measured from the end of the back-off. Without a back-off it is measured from now.

#### Scenario: Callers behind a back-off keep their slots

- **WHEN** several callers reserve a slot while a back-off of at most 60 seconds is in effect
- **THEN** each gets the next slot after the end of the back-off, 1.05 seconds apart

##### Example: Three callers behind a 60-second back-off

- **GIVEN** a back-off that ends 60 seconds from now
- **WHEN** three callers reserve a slot now
- **THEN** their slots are 60, 61.05 and 62.10 seconds from now

##### Example: A queued caller sleeps instead of polling

- **GIVEN** a back-off that ends 60 seconds from now and one caller already queued
- **WHEN** another caller waits for its turn
- **THEN** it sleeps once, for 61.05 seconds

#### Scenario: A stale slot is reset to the end of the back-off

- **WHEN** the stored slot is more than 60 seconds after the end of the back-off
- **THEN** the slot is reserved at the end of the back-off

##### Example: A corrupt slot behind a 10-second back-off

- **GIVEN** a stored slot 5000 seconds from now and a back-off that ends 10 seconds from now
- **WHEN** two callers reserve a slot now
- **THEN** their slots are 10 and 11.05 seconds from now

---
### Requirement: Only the caller's limit shortens a paged result

A paged endpoint SHALL keep every record S2 returns, up to the caller's `limit` when one is given. When a page holds more records than were asked for, paging SHALL continue after the records received, without repeating any of them.

#### Scenario: Without a limit every returned record is kept

- **WHEN** no limit is given and S2 returns more records on a page than were asked for
- **THEN** the result holds every record once, in order, and reports no further page after the last one

##### Example: A page with more records than asked for

- **GIVEN** 2300 references and pages that hold 5 records more than asked for
- **WHEN** all references are read without a limit
- **THEN** the result holds the 2300 references once each

#### Scenario: A limit is the only cut

- **WHEN** a limit larger than one page is given and a page is overfull
- **THEN** the result holds exactly that many records and reports a further page

##### Example: A limit of 1500 over overfull pages

- **GIVEN** 2300 references and pages that hold 5 records more than asked for
- **WHEN** references are read with a limit of 1500
- **THEN** the result holds the first 1500 references

---
### Requirement: The status text does not claim an unconfirmed key

The human-readable output of `akashic s2 status` SHALL say that the key is present only when it was read. When the keychain neither returned the key nor answered that it was not found, the text SHALL say that this is uncertain. The JSON output SHALL keep `present: true` in that case, because a skill chooses its next step from it.

#### Scenario: An unanswered keychain is not shown as present

- **WHEN** the key cannot be read and the keychain did not answer that it was not found
- **THEN** the text says uncertain instead of present

##### Example: The four states of the status line

| `present` | `readable` | Text for present |
| --- | --- | --- |
| true | true | 是 |
| false | false | 否 |
| true | false | 不確定 |
| not probed | not probed | 未檢查 |
