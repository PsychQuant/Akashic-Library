## Why

#724 第 3 輪驗證：中間各層的先後沒有規格；「爬蟲聚合」沒寫只有哪幾個；規格要任何查重結論都附覆蓋範圍，規則只寫了查無。

## What Changes

- 規格寫明中間各層的先後，與「爬蟲聚合」只指哪兩個。
- 覆蓋範圍適用每一種查重結論，不只查無。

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
