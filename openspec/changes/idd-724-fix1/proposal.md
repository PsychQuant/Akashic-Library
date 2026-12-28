## Why

#724 第 1 輪驗證：查無的結論換個說法就能不附覆蓋範圍；(a) 列漏了同一份規則已有的兩個例外（DOI、沒有正式版的作品）。

## What Changes

- 拿掉「沒有附的，只能說……」；缺一項就寫還沒查完。
- (a) 列寫明 DOI 除外，沒有正式版時用原稿。
- 測試改讀整個項目與整張表。

## Non-Goals (optional)

- 排序本身不變。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `source-reliability-order`: 見上

## Impact

- Affected specs: `source-reliability-order`
- Affected code:
  - Modified: plugin/rules/source-of-truth-over-consent.md
  - Modified: .githooks/plugin-shell-versions.txt
  - Modified: plugin/CHANGELOG.md
  - Modified: Tests/AkashicCLITests/SourceReliabilityOrderTests.swift
