## MODIFIED Requirements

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
