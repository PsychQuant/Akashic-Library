# author-search-filter Specification

## Purpose

Define which author positions the author filter of `akashic_search` and `akashic query --author` matches, and how the tool descriptions state it.

## Requirements

### Requirement: The author filter SHALL match resolved authors by any of their person's names

The author filter of `QueryEngine.find` (used by the MCP tool `akashic_search` and the CLI `akashic query --author`) SHALL select an entry when any one of its author positions satisfies one of three conditions: the position's person key equals the filter value exactly; the position is a resolved author whose person, in the index `people` table, has a name (authorized or variant) that contains the filter value as a substring; or the position is an unresolved literal author whose literal contains the filter value as a substring. Substring comparisons SHALL be case-insensitive in the same way for names and literals (SQLite `lower()`), and the LIKE metacharacters `%`, `_` and `\` in the filter value SHALL match only themselves.

#### Scenario: A surname finds both a literal author and a resolved author

- **WHEN** one entry has the literal author `Ada Ferrand` and another entry has an author resolved to a person whose name is `Ada Ferrand`, and the filter value is `ferrand`
- **THEN** both entries SHALL be returned

#### Scenario: A person key still matches exactly

- **WHEN** the filter value is a person key
- **THEN** every entry with an author resolved to that key SHALL be returned

##### Example: A surname returns the literal entry and the resolved entry

- **GIVEN** an index with one entry whose author is the literal `Ada Ferrand` and one entry whose author is resolved to a person named `Ada Ferrand`
- **WHEN** `find` runs with author `Ferrand`
- **THEN** both citekeys are returned

##### Example: A variant name of the person matches

- **GIVEN** an entry whose author is resolved to a person with the authorized name `Ada Ferrand` and the variant name `Ada Ferrand-Lowe`
- **WHEN** `find` runs with author `lowe`
- **THEN** that entry is returned

##### Example: LIKE metacharacters in the value do not act as wildcards on names

- **GIVEN** an index whose people have names that would match `c_e` only if `_` were a wildcard
- **WHEN** `find` runs with author `c_e`
- **THEN** no entry is returned

##### Example: A name containing a LIKE metacharacter is found by that text

- **GIVEN** an entry whose author is resolved to a person whose variant name is `Ada_Ferrand`
- **WHEN** `find` runs with author `a_f`
- **THEN** that entry is returned

---
### Requirement: The author filter descriptions SHALL state the three conditions

The description of the `author` argument of the MCP tool `akashic_search`, the help of the CLI option `akashic query --author`, and step 1 of the `akashic-bootstrap` skill SHALL say that the filter matches a person key exactly, or a substring of a resolved author's person names, or a substring of an unresolved literal author.

#### Scenario: A reader of the tool description knows names of resolved authors are searched

- **WHEN** an agent reads the `akashic_search` author description
- **THEN** it SHALL learn that a name substring finds resolved authors as well as literal ones

##### Example: The MCP description and the CLI help name person names and literals

- **GIVEN** the source of the MCP server and of the CLI query command
- **WHEN** the author description and help are read
- **THEN** both mention the person key, the person names of resolved authors, and literal authors

##### Example: The bootstrap skill's step 1 says name search covers resolved authors

- **GIVEN** the akashic-bootstrap SKILL.md
- **WHEN** step 1 is read
- **THEN** it says the author filter matches resolved authors by their person names as well as literal authors
