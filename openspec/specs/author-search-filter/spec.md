# author-search-filter Specification

## Purpose

Define which author positions the author filter of `akashic_search` and `akashic query --author` matches, and how the tool descriptions state it.

## Requirements

### Requirement: The author filter SHALL match resolved authors by any of their person's names

The author filter of `QueryEngine.find` (used by the MCP tool `akashic_search` and the CLI `akashic query --author`) SHALL select an entry when any one of its author positions satisfies one of three conditions: the position's person key equals the filter value exactly; the position is a resolved author whose person, in the index `people` table, has a name (authorized or variant) that contains the filter value as a substring; or the position is an unresolved literal author whose literal contains the filter value as a substring. A name match SHALL be a substring of one single name: a filter value containing a line feed SHALL NOT match through the names branch, because the index stores a person's names joined by line feeds, and a person with no names SHALL NOT match through the names branch. Substring comparisons SHALL be case-insensitive for ASCII letters only, in the same way for names and literals (SQLite `lower()`), and the LIKE metacharacters `%`, `_` and `\` in the filter value SHALL match only themselves.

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

- **GIVEN** an entry whose author is resolved to a person named `Ada Cree`, found by author `cree`
- **WHEN** `find` runs with author `c_e`
- **THEN** that entry is not returned

##### Example: A name containing a LIKE metacharacter is found by that text

- **GIVEN** an entry resolved to a person whose variant name is `Ada_Ferrand`, and another entry resolved to a different person named `Ada Ferrand`
- **WHEN** `find` runs with author `a_f`
- **THEN** only the first entry is returned

##### Example: Percent and backslash in a name are found by that text

- **GIVEN** entries resolved to three different people named `Ada Ferrand`, `Ada%Ferrand` and `Ada\Ferrand`
- **WHEN** `find` runs with author `a%f`, and then with author `a\f`
- **THEN** the first query returns only the `Ada%Ferrand` entry and the second only the `Ada\Ferrand` entry

##### Example: A value spanning two names does not match

- **GIVEN** an entry resolved to a person with the names `Ada Ferrand` and `Ada Ferrand-Lowe`, found by author `Ferrand`
- **WHEN** `find` runs with author `Ferrand` followed by a line feed and `Ada`
- **THEN** that entry is not returned

##### Example: A value with a carriage return and line feed does not match across a CR LF seam

- **GIVEN** an entry resolved to a person whose first name ends with a carriage return (`Ada Ferrand` followed by CR) and whose second name is `Ada Lowe`, so the index joins them as `Ada Ferrand`, CR, LF, `Ada Lowe`
- **WHEN** `find` runs with author `Ferrand` followed by CR, LF and `Ada`
- **THEN** that entry is not returned

##### Example: A value with a line feed still matches a literal author

- **GIVEN** an entry whose literal author is `Ada` followed by a line feed and `Ferrand`, and an entry resolved to a person with the names `Ada` and `Ferrand`
- **WHEN** `find` runs with author `Ada` followed by a line feed and `Ferrand`
- **THEN** only the literal entry is returned

##### Example: A person without names is not matched through names

- **GIVEN** an entry whose only author is resolved to a person with no names
- **WHEN** `find` runs with an empty author value
- **THEN** that entry is not returned

---
### Requirement: The author filter descriptions SHALL state the three conditions

The description of the `author` argument of the MCP tool `akashic_search`, the help of the CLI option `akashic query --author`, and step 1 of the `akashic-bootstrap` skill SHALL say that the filter matches a person key exactly, or a substring of a resolved author's person names, or a substring of an unresolved literal author. Where they state case-insensitivity they SHALL say it covers ASCII letters only. Step 1 of the `akashic-bootstrap` skill SHALL also say that the MCP server has this behaviour only with a binary that contains #720; that an older binary still matches a person key exactly but matches a name substring only against unresolved literal authors; and that with an older binary a name query whose result does not confirm the work being looked for, including a result that lists other entries, is not evidence that the store lacks the work, so the person key is found and queried as well. The repository skill `akashic-cv` SHALL count a person's works with `akashic person <key>`, not with `akashic query --author`.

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

##### Example: The descriptions limit case-insensitivity to ASCII letters

- **GIVEN** the MCP author description and step 1 of the akashic-bootstrap SKILL.md
- **WHEN** they are read
- **THEN** each says the name substring is matched case-insensitively for ASCII letters only

##### Example: Step 1 says which MCP binary has name search for resolved authors

- **GIVEN** step 1 of the akashic-bootstrap SKILL.md
- **WHEN** it is read
- **THEN** it says the MCP server needs a binary that contains #720, that an older binary still matches a person key exactly but matches a name substring only against unresolved literal authors, and that a name result that does not confirm the work being looked for, even when it lists other entries, is followed by a person key query

##### Example: The CV skill counts a person's works by person key

- **GIVEN** the repository skill akashic-cv
- **WHEN** its count of a person's works is read
- **THEN** it uses `akashic person` with a person key argument and does not use `akashic query --author` for the count
