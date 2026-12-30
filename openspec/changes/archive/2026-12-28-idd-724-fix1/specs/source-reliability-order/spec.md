## MODIFIED Requirements

### Requirement: The rule SHALL order sources by the kind of question asked

The section 〈來源可靠度的排序〉 of `plugin/rules/source-of-truth-over-consent.md` SHALL hold a closed list of four kinds of question: the value of a bibliographic field, the works of a person, the articles of a journal, and whether a topic or a work already exists. Each row SHALL name the basis and the order of the other sources. The basis of the first row SHALL be the original (the published version of the work, print or publisher PDF alike; the work's own manuscript when there is no published version). The first row SHALL say that it does not cover the DOI, whose basis is the registration agency. The basis of the third row SHALL be the journal's own website, and of the fourth row the text of the work itself.

#### Scenario: A skill picks a source

- **WHEN** a skill has to choose between sources
- **THEN** it SHALL use the row for the kind of question it is asking, and not a single order for all questions

##### Example: The table has four questions with their bases

| Row begins with | The row contains |
| ----- | ----- |
| `(a)` | `原典`, `DOI 除外`, `原稿` |
| `(b)` | `作者歸屬的兩種狀態` |
| `(c)` | `期刊自己的網站` |
| `(d)` | `原文` |

### Requirement: A statement that nothing was found SHALL carry its coverage

The section SHALL require that a conclusion about novelty or existence names the databases searched, the date, the query, and the databases not searched. A softer wording SHALL NOT replace any of the four parts: when one is missing, the statement is that the search is not finished. It SHALL also say that sources that copy one upstream count as one.

#### Scenario: A novelty check is reported

- **WHEN** a skill reports that no earlier work was found
- **THEN** the report SHALL name what was searched and what was not

##### Example: The section lists the four parts of the coverage

- **GIVEN** the section 〈來源可靠度的排序〉
- **WHEN** the paragraph on coverage is read
- **THEN** it SHALL contain `查了哪些資料庫`, `日期`, `檢索式`, `沒查` and `缺任何一項，就不寫查無的結論`, and SHALL NOT contain `只能說`

##### Example: The section says that the number of sources is not the amount of evidence

- **GIVEN** the section 〈來源可靠度的排序〉
- **WHEN** it is read
- **THEN** it SHALL contain `來源數量不等於證據數量` and `2026-08-21`
