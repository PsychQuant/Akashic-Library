## Why

#724 第 2 輪驗證：只寫了四類問題是封閉列舉，沒寫每一列的來源也是。

## What Changes

- 每一列寫的來源也是封閉列舉，沒寫到的只用來找候選。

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
