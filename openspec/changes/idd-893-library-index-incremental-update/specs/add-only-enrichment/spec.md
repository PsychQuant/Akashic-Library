## MODIFIED Requirements

### Requirement: Dry run is the default and apply is gated on the CLI only

The CLI command `enrich --from <file>` SHALL compute and print the report without writing unless `--apply` is given, and `--apply` SHALL pass through the destructive-target gate. The MCP tool `akashic_enrich` SHALL default `dry_run` to true and SHALL NOT apply the destructive-target gate, because its proposals name their targets explicitly. Both surfaces SHALL call the same service function, which applies all writable items in one call. Apart from the reading that a full index rebuild does itself, that function SHALL load the whole store at most once, and it SHALL update the index once after the last write, incrementally or by a full rebuild as `library-index` defines. When every proposal names its target by citekey, the function SHALL be allowed to read only the named works.

#### Scenario: CLI dry run writes nothing

- **WHEN** `akashic enrich --from proposals.json` runs without `--apply`
- **THEN** the report is printed and no entity file changes

#### Scenario: MCP dry run is the default

- **WHEN** `akashic_enrich` is called with `proposals` and without `dry_run`
- **THEN** the response carries the report and no entity file changes

#### Scenario: Several proposals are applied in one call

- **WHEN** a batch of proposals is applied
- **THEN** every writable item is written and the index afterwards equals a full rebuild of the same files

##### Example: two proposals located by citekey

- **GIVEN** works `A` and `B` without an abstract, and an index that matches the files
- **WHEN** one call applies an abstract to `A` and an abstract to `B`, both named by citekey
- **THEN** both files hold their abstract, the rows of other works are not rewritten, and a full rebuild produces the same rows in every table
