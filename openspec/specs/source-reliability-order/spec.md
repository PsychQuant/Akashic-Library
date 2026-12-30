# source-reliability-order Specification

## Purpose

Which source to believe for which kind of question about the literature, and what a statement that nothing was found has to say about its coverage.

## Requirements

### Requirement: The rule SHALL order sources by the kind of question asked

The section 〈來源可靠度的排序〉 of `plugin/rules/source-of-truth-over-consent.md` SHALL hold a closed list of four kinds of question: the value of a bibliographic field, the works of a person, the articles of a journal, and whether a topic or a work already exists. Each row SHALL name the basis and the order of the other sources, and the sources that a row names SHALL be a closed list too: a source that is not named SHALL only find candidates. The basis of the first row SHALL be the original (the published version of the work, print or publisher PDF alike; the work's own manuscript when there is no published version). After the basis, the first row SHALL list indexes made by hand from the original, Crossref, OpenAlex and crawled aggregators in that order, and the fourth row subject indexes, Crossref and OpenAlex, and crawled aggregators. Crawled aggregators SHALL be Google Scholar and Semantic Scholar only. The first row SHALL say that it does not cover the DOI, whose basis is the registration agency. The basis of the third row SHALL be the journal's own website, and of the fourth row the text of the work itself.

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

The section SHALL also contain `每一列寫的來源也是封閉列舉` and `沒寫到的只用來找候選`.

---
### Requirement: Crawled aggregators SHALL be the lowest source

Google Scholar and Semantic Scholar SHALL be last in every row that lists them. The section SHALL say that they only find candidates and that neither their bibliographic data nor an empty result is a basis.

#### Scenario: A search on Google Scholar returns nothing

- **WHEN** a Google Scholar search for a topic returns no match
- **THEN** the skill SHALL NOT conclude that no work on the topic exists

##### Example: The section states both limits

- **GIVEN** the section 〈來源可靠度的排序〉
- **WHEN** the paragraph on crawled aggregators is read
- **THEN** it SHALL contain `Google Scholar`, `Semantic Scholar`, `只用來找候選` and `查無`

---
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
