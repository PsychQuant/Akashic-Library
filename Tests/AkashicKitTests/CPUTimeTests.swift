import AkashicTestGuard
import Foundation
import XCTest

/// #752：`childCPUSeconds` 數的是子行程的運算、不是等待。少了這一支，效能上限可能什麼都沒量到（子行程還沒被等到、欄位讀錯、永遠回 0）
/// 還是綠的。`threadCPUSeconds` 的同一種對照是 `FulltextB45Tests.testTheBoundCountsWorkNotWaiting`。
final class CPUTimeTests: XCTestCase {
    private func run(_ path: String, _ arguments: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = arguments
        try p.run()
        p.waitUntilExit()
        XCTAssertEqual(p.terminationStatus, 0)
    }

    func testChildCPUSecondsCountsWorkNotWaiting() throws {
        let waited = try childCPUSeconds { try run("/bin/sleep", ["0.5"]) }
        XCTAssertLessThan(waited, 0.2, "子行程睡 0.5 秒量到 \(waited) 秒")
        let loop = "i=0; while [ $i -lt 200000 ]; do i=$((i+1)); done"
        var child = 0.0
        let here = try threadCPUSeconds { child = try childCPUSeconds { try run("/bin/bash", ["-c", loop]) } }
        XCTAssertGreaterThan(child, 0.05, "子行程數到二十萬量到 \(child) 秒")
        // 兩個函式不能互換：子行程的運算不在這條執行緒上
        XCTAssertLessThan(here, child, "這條執行緒量到 \(here) 秒、子行程 \(child) 秒")
    }
}
