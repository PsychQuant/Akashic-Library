# fulltext-archive-item-link Specification

## Purpose

An Internet Archive item page lists several downloadable files for one scanned work, among them an image-only PDF and a PDF with a text layer. This capability records which of those links the full-text fetch command follows and what the skill tells the model to do with such a page.

## Requirements

### Requirement: The fetch command SHALL prefer the text-layer PDF link on an Internet Archive item page

When the page's host is exactly `archive.org` and its path begins with `/details/`, the script that reads the page's PDF link (`FulltextFetch.linkJS`) SHALL return the first link whose address ends in `_text.pdf` when the page has one, before the download form, the `citation_pdf_url` meta tag and the other link patterns. When the page has no such link, the script SHALL return what it returned before this capability. On every other page — another host, a subdomain of `archive.org`, or an `archive.org` path that does not begin with `/details/` — the order SHALL be unchanged. The link SHALL still pass the same-site check before the command navigates to it, and the command's exit codes, stdout lines and hand-over reasons SHALL be unchanged.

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


<!-- @trace
source: idd-894-archive-org-item-pdf-with-text
updated: 2026-12-18
code:
  - .githooks/plugin-shell-versions.txt
  - changelog/2026-12-17-archive-org-item-pdf-with-text-894.md
  - plugin/.claude-plugin/plugin.json
  - plugin/CHANGELOG.md
  - plugin/skills/akashic-fetch-fulltext/SKILL.md
  - plugin/skills/akashic-fetch-fulltext/references/publishers.md
-->

---
### Requirement: The skill SHALL state how an Internet Archive item page is handled

The skill `akashic-fetch-fulltext` SHALL have a section for Internet Archive item pages that states all of the following: the `--landing` value is the `https://archive.org/details/<item>` address the user gave in the conversation, checked with `akashic web-read url` before use; the site for the attempt ledger is `archive.org`; the OCR text file, the page-image archive, the torrent and the whole-item archive SHALL NOT be fetched; an item that offers no downloadable PDF and only lending or a login SHALL be handed to the user; a work that is not in the store SHALL be created through `akashic-bootstrap` before its file is linked, with the item page's bibliographic data treated as a lead only; a file for which `take` exits 5 SHALL be left for the user to confirm; and the year and edition on the scan's title and copyright pages SHALL agree with the record before the file is linked.

#### Scenario: The model is given an item address

- **WHEN** the model follows the skill for an address of the form `https://archive.org/details/<item>` given by the user
- **THEN** the skill SHALL tell it which file is fetched, which files are not, and when the item is handed to the user

##### Example: The section names the item address, the excluded files and the hand-overs

- **GIVEN** the skill file `plugin/skills/akashic-fetch-fulltext/SKILL.md`
- **WHEN** its Internet Archive section is read
- **THEN** it SHALL contain `https://archive.org/details/`, `_text.pdf`, `akashic web-read url`, `/compress/`, `akashic-bootstrap` and `#872`

<!-- @trace
source: idd-894-archive-org-item-pdf-with-text
updated: 2026-12-18
code:
  - .githooks/plugin-shell-versions.txt
  - changelog/2026-12-17-archive-org-item-pdf-with-text-894.md
  - plugin/.claude-plugin/plugin.json
  - plugin/CHANGELOG.md
  - plugin/skills/akashic-fetch-fulltext/SKILL.md
  - plugin/skills/akashic-fetch-fulltext/references/publishers.md
-->