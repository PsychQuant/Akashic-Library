# fulltext-archive-item-link Specification

## Purpose

An Internet Archive item page lists several downloadable files for one scanned work, among them an image-only PDF and a PDF with a text layer. This capability records which of those links the full-text fetch command follows and what the skill tells the model to do with such a page.

## Requirements

### Requirement: The fetch command SHALL prefer the text-layer PDF link on an Internet Archive item page

When the page's host is `archive.org` or `www.archive.org` and its path begins with `/details/<item>` (where `<item>` is the non-empty path segment after `/details/`), the script that reads the page's PDF link (`FulltextFetch.linkJS`) SHALL look only at this item's own download links inside the page's DOWNLOAD OPTIONS section (the `section.item-download-options` elements): links whose protocol is `https:`, whose port is the default one, whose host is the page's host and whose path begins with `/download/<item>/`, and whose path after that prefix contains none of `%2F`, `%5C` and `%25` (in either letter case). Among them it SHALL return the first whose path ends in `_text.pdf`, and otherwise the first whose path ends in `.pdf`; the path SHALL be compared without the query string and fragment, and case-sensitively. When none of them ends in `.pdf`, including when the page has no such section, the script SHALL return an empty string, so that `fetch` ends with exit code 3 (no PDF link on the page); on such a page it SHALL NOT fall back to the download form, the `citation_pdf_url` meta tag or the other link patterns. On every other page — another host, another subdomain of `archive.org`, or an `archive.org` path that does not begin with `/details/<item>` — the order SHALL be unchanged. The link SHALL still pass the same-site check before the command navigates to it, and the command's exit codes, stdout lines and hand-over reasons SHALL be unchanged.

#### Scenario: Item page with both PDF links

- **WHEN** `fetch` reads the PDF link on an `archive.org` item page that lists an image-only PDF first and a `_text.pdf` file after it
- **THEN** it SHALL navigate to the `_text.pdf` link

##### Example: An item page with both files yields the text-layer PDF

- **GIVEN** a page at `https://archive.org/details/dli.ernet.17775` whose first link ending in `.pdf` is `https://archive.org/download/dli.ernet.17775/book.pdf` and whose first link ending in `_text.pdf` is `https://archive.org/download/dli.ernet.17775/book_text.pdf`
- **WHEN** the link script runs
- **THEN** it SHALL return `GET https://archive.org/download/dli.ernet.17775/book_text.pdf`

##### Example: An item page with only the image PDF yields that PDF

- **GIVEN** a page at `https://archive.org/details/someitem` whose only PDF link is `https://archive.org/download/someitem/book.pdf`
- **WHEN** the link script runs
- **THEN** it SHALL return `GET https://archive.org/download/someitem/book.pdf`

##### Example: Pages that are not item pages keep the old order

| Page address | Links on the page, in order | Returned |
| ----- | ----- | ----- |
| `https://pub.example/details/x` | `https://pub.example/a.pdf`, `https://pub.example/a_text.pdf` | `GET https://pub.example/a.pdf` |
| `https://archive.org/search?query=x` | `https://archive.org/a.pdf`, `https://archive.org/a_text.pdf` | `GET https://archive.org/a.pdf` |
| `https://web.archive.org/details/x` | `https://web.archive.org/a.pdf`, `https://web.archive.org/a_text.pdf` | `GET https://web.archive.org/a.pdf` |

#### Scenario: Only this item's download links are preferred

- **WHEN** an item page also links to files under another item's download path
- **THEN** the script SHALL choose among this item's own download links only

##### Example: Item page links that are not this item's files

| Page address | Links on the page, in order | Returned |
| ----- | ----- | ----- |
| `https://archive.org/details/book1` | `https://archive.org/download/other/x_text.pdf`, `https://archive.org/download/book1/b.pdf`, `https://archive.org/download/book1/b_text.pdf` | `GET https://archive.org/download/book1/b_text.pdf` |
| `https://archive.org/details/book1` | `https://archive.org/download/other/x_text.pdf`, `https://archive.org/download/book1/b.pdf` | `GET https://archive.org/download/book1/b.pdf` |
| `https://archive.org/details/book1/page/n5` | `https://archive.org/download/book1/b.pdf`, `https://archive.org/download/book1/b_text.pdf?x=1` | `GET https://archive.org/download/book1/b_text.pdf?x=1` |
| `https://www.archive.org/details/book1` | `https://www.archive.org/download/book1/b.pdf`, `https://www.archive.org/download/book1/b_text.pdf` | `GET https://www.archive.org/download/book1/b_text.pdf` |
| `https://archive.org/details/book1` | `/download/book1/b.pdf`, `/download/book1/b_text.pdf` (relative) | `GET https://archive.org/download/book1/b_text.pdf` |
| `https://archive.org/details/book1` | `http://archive.org/download/book1/x_text.pdf`, `https://archive.org/download/book1/b_text.pdf` | `GET https://archive.org/download/book1/b_text.pdf` |
| `https://archive.org/details/book1` | `https://archive.org/download/book1/B_TEXT.PDF`, `https://archive.org/download/book1/b.pdf` | `GET https://archive.org/download/book1/b.pdf` |
| `https://archive.org/details/book1` | `https://archive.org:8443/download/book1/x_text.pdf`, `https://archive.org/download/book1/b_text.pdf` | `GET https://archive.org/download/book1/b_text.pdf` |
| `https://archive.org/details/book1` | `https://archive.org:443/download/book1/b_text.pdf` | `GET https://archive.org/download/book1/b_text.pdf` |
| `https://archive.org/details/book1` | `https://archive.org/download/book1/..%2Fother/x_text.pdf`, `https://archive.org/download/book1/b.pdf` | `GET https://archive.org/download/book1/b.pdf` |
| `https://archive.org/details/book1` | `https://archive.org/download/book1/..%5Cother/x_text.pdf`, `https://archive.org/download/book1/b.pdf` | `GET https://archive.org/download/book1/b.pdf` |
| `https://archive.org/details/book1` | `https://archive.org/download/book1/..%2fother/x_text.pdf`, `https://archive.org/download/book1/b.pdf` | `GET https://archive.org/download/book1/b.pdf` |
| `https://archive.org/details/book1` | `https://archive.org/download/book1/..%252Fother/x_text.pdf`, `https://archive.org/download/book1/b.pdf` | `GET https://archive.org/download/book1/b.pdf` |

##### Example: The item preference comes before the form and the meta tag

- **GIVEN** a page at `https://archive.org/details/book1` with a `citation_pdf_url` meta tag of `https://archive.org/download/book1/b.pdf` and the links `https://archive.org/download/book1/b.pdf` then `https://archive.org/download/book1/b_text.pdf`
- **WHEN** the link script runs
- **THEN** it SHALL return `GET https://archive.org/download/book1/b_text.pdf`

#### Scenario: An item page without its own PDF yields no link

- **WHEN** an item page has no link under this item's download path whose path ends in `.pdf`
- **THEN** the script SHALL return an empty string, whatever else the page links to

##### Example: Links outside the download section are not chosen

| Page address | Links outside the download section | Links inside it | Returned |
| ----- | ----- | ----- | ----- |
| `https://archive.org/details/book1` | `https://archive.org/download/book1/old_text.pdf` | `https://archive.org/download/book1/b.pdf` | `GET https://archive.org/download/book1/b.pdf` |
| `https://archive.org/details/book1` | `https://archive.org/download/book1/b_text.pdf` | (the page has no download section) | the empty string |

##### Example: Item pages that list no PDF of their own

| Page address | What else the page has | Returned |
| ----- | ----- | ----- |
| `https://archive.org/details/book1` | the link `https://archive.org/download/other/x_text.pdf` | the empty string |
| `https://archive.org/details/book1` | a `citation_pdf_url` meta tag of `https://archive.org/download/other/x.pdf` | the empty string |
| `https://archive.org/details/book1` | the link `https://archive.org/download/book1/b.epub` | the empty string |






<!-- @trace
source: idd-894-fix4
updated: 2026-12-18
code:
  - .githooks/plugin-shell-versions.txt
  - Sources/AkashicSkillTools/FulltextFetch.swift
  - Tests/AkashicKitTests/FulltextArchiveItemLinkTests.swift
  - changelog/2026-12-17-archive-org-item-pdf-with-text-894.md
  - docs/rulings/mcp-cli-parity.md
  - plugin/CHANGELOG.md
  - plugin/skills/akashic-fetch-fulltext/SKILL.md
  - plugin/skills/akashic-fetch-fulltext/references/publishers.md
-->

---
### Requirement: The skill SHALL state how an Internet Archive item page is handled

The skill `akashic-fetch-fulltext` SHALL have a section for Internet Archive item pages that states all of the following, in this order of work: the `--landing` value is the `https://archive.org/details/<item>` address the user gave in the conversation, checked with `akashic web-read url` before use; the section replaces the skill's steps 1 and 2 for such an address; the work SHALL be found in the store or created through `akashic-bootstrap` before `akashic fulltext fetch` runs, with the item page's bibliographic data treated as a lead only, and its citekey and title are what the later steps use; the site for the attempt ledger is the host that `fetch` prints on its `attempt:` line; the item address is a further `--landing` entry and does not replace the confirmation of an open-access address; `fetch` takes the user-given item address as `--landing`, and since nothing is clicked on an item page, `fetch`'s own ledger entry is the only one; the skill's clicking procedure SHALL NOT be used on an item page: when `fetch` ends with exit 3, or hands over a tab that does not show a PDF, the item SHALL be handed to the user, except that a `tab-unchanged` hand-over first follows the step-3 table's check of the download folder; the model SHALL check the `pdf:` line printed by `fetch`: when it is not under the `/download/<item>/` path of the item in the user-given address, the model SHALL stop that item without `save-pdf` and hand it over; when the record names a volume, the file name SHALL match it, and the item SHALL be handed over when that cannot be told; the OCR text file, the page-image archive, the torrent and the whole-item archive SHALL NOT be fetched; `take` is run with the record's title and without `--doi`, and a file for which `take` exits 5 SHALL be left for the user to confirm; an item that offers only lending or a login SHALL be handed to the user when `fetch` ends with exit 3 or hands over a tab that does not show a PDF, while the exits that stop the batch or the site keep their own handling; and the year and edition on the scan's title and copyright pages SHALL agree with the record before the file is linked. The skill's description SHALL name Internet Archive item addresses.

#### Scenario: The model is given an item address

- **WHEN** the model follows the skill for an address of the form `https://archive.org/details/<item>` given by the user
- **THEN** the skill SHALL tell it to create the work first, which file is fetched, which files are not, and when the item is handed to the user

##### Example: The section names the item address, the excluded files and the hand-overs

- **GIVEN** the skill file `plugin/skills/akashic-fetch-fulltext/SKILL.md`
- **WHEN** its Internet Archive section is read
- **THEN** it SHALL contain `https://archive.org/details/`, `_text.pdf`, `akashic web-read url`, `/compress/`, `akashic-bootstrap` and `#872`

##### Example: The work comes before the fetch

- **GIVEN** the Internet Archive section of the skill file
- **WHEN** the first mention of `akashic-bootstrap` and the first mention of `akashic fulltext fetch` in it are compared
- **THEN** `akashic-bootstrap` SHALL come first, and the section SHALL contain `pdf:`

##### Example: The description names item addresses

- **GIVEN** the skill file's front-matter description
- **WHEN** it is read
- **THEN** it SHALL contain `archive.org/details`

##### Example: The section hands over exit 3 on an item page

- **GIVEN** the Internet Archive section of the skill file
- **WHEN** it is read
- **THEN** it SHALL contain `結束碼 3` and the phrase `不走〈一層層按〉`

##### Example: The section stops on a pdf line outside the item

- **GIVEN** the Internet Archive section of the skill file
- **WHEN** it is read
- **THEN** it SHALL contain `attempt:` and the phrase `不 save-pdf`

<!-- @trace
source: idd-894-fix4
updated: 2026-12-18
code:
  - .githooks/plugin-shell-versions.txt
  - Sources/AkashicSkillTools/FulltextFetch.swift
  - Tests/AkashicKitTests/FulltextArchiveItemLinkTests.swift
  - changelog/2026-12-17-archive-org-item-pdf-with-text-894.md
  - docs/rulings/mcp-cli-parity.md
  - plugin/CHANGELOG.md
  - plugin/skills/akashic-fetch-fulltext/SKILL.md
  - plugin/skills/akashic-fetch-fulltext/references/publishers.md
-->