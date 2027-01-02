## MODIFIED Requirements

### Requirement: A layout SHALL hold what differs between websites

Everything about the pages that differs between websites SHALL be in a layout: the selectors of the links to issues, of the headings, of the articles and of their fields, the patterns that take a value out of a text, and the template of the issue heading. A layout SHALL NOT hold JavaScript, and a field that the command does not know SHALL be refused by name. A layout that is part of the command SHALL belong to a website whose pages were read, and SHALL NOT hold anything that belongs to one journal. A layout that says where a page states its number SHALL give a selector and a pattern for the number of the page and for how many there are, also when it does not say where the links to further pages are. When a page states that there is more than one and the layout does not name those links, the run SHALL stop without a line for the issue and SHALL name the missing field. For another website the caller SHALL give a layout file. The layout of a run SHALL be kept beside its progress file, so that a later run reads the pages in the same way.

#### Scenario: A journal on a website that was read before

- **WHEN** the caller names the built-in layout
- **THEN** no layout file SHALL be needed

##### Example: The built-in layouts are those of websites that were read

- **GIVEN** the command without a layout file
- **WHEN** `akashic journal-toc layout` runs
- **THEN** it SHALL print `cambridge-core` and no other name

#### Scenario: A journal on another website

- **WHEN** the caller gives a layout file
- **THEN** the pages SHALL be read with it

##### Example: A mistyped field is refused by name

- **GIVEN** a copy of the built-in layout with the field `article` of `issue` written as `articles`
- **WHEN** `akashic journal-toc layout --check <file>` runs
- **THEN** the exit code SHALL be 64 and the message SHALL contain `articles`

##### Example: Another website is read with a layout file

- **GIVEN** a layout file for a made-up publisher with its own selectors, its own heading template `Vol. {volume} {label}` and the DOI inside the address of the article
- **WHEN** `list` and `read` run against the pages of that publisher
- **THEN** the articles SHALL have the titles, authors, page ranges and DOIs of those pages

#### Scenario: The layout does not find the further pages

- **WHEN** a page states that it is one of several and the layout does not say where the links to the others are
- **THEN** the issue SHALL NOT be recorded as `read`

##### Example: A page that says it is one of two

- **GIVEN** the built-in layout without `issue.more`, and an issue whose page has 20 articles and states `Page 1 of 2`, or `Page 1 of 1`
- **WHEN** `read` runs against each
- **THEN** the first SHALL have no line, the exit code SHALL be 5 and the message SHALL contain `issue.more`, and the second SHALL be `read`

##### Example: A position that cannot give the number of pages

- **GIVEN** the built-in layout without `issue.more`, whose `issue.position` has no selector, no pattern, or a pattern with one group
- **WHEN** the layout is checked
- **THEN** it SHALL be refused and the message SHALL contain `issue.position`
