# 2026-12-30 #806 兩個 C 檔列進「一律 Swift」規則的例外

`Sources/AkashicTestGuardLoader/loader.c` 與 `include/loader.h` 在規則成文之前就在，卻不在任何一類例外裡，〈語言組成〉也沒有算到它們：
成文時的盤點與量法只數 Swift、Python、shell。

## 改了什麼（使用者 2026-12-25 裁決）

- `.claude/rules/swift-is-the-implementation-language.md`：例外從兩類改成三類。例外 3 逐檔列出這兩個檔，寫明它做什麼、為什麼不是 Swift、
  界線，以及何時重新檢查（最低 toolchain 升到 Swift 6.3 以上時，實測 `@section`）。
- 同一份規則的〈語言組成〉補一筆 2026-12-30 的量測，量法加上 C 與標頭；〈觸發過的實例〉加一列。
- `CLAUDE.md` 的規則表摘要同步改成三類。

程式沒有動。三個移植候選（`+load`、`NSPrincipalClass`、`@section`）都沒有實測，規則裡照寫。
