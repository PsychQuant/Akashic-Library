import Foundation

// 效能上限量的是「做了多少運算」，不是「過了多久」（#752）：pre-push 的全套測試與別的工作共用一台機器，負載高時牆上時鐘會把排隊等 CPU 的
// 時間算進去，算法沒有變慢，測試卻紅、推送被擋。放在 AkashicTestGuard 是因為每個需要它的 test target 都已經依賴它；它只給測試用，不對外。
//
// 兩個函式各量各的，**不能互換**：受測的工作在這條執行緒上同步跑完用 `threadCPUSeconds`；工作在子行程裡（`CLITestHarness`）用
// `childCPUSeconds`——拿前者量子行程得到接近 0 的數字，測試恆綠。受測的程式若自己開執行緒，兩個都會少算，要另想辦法。

/// 這條執行緒實際花掉的 CPU 時間（秒）。
public func threadCPUSeconds(_ body: () throws -> Void) rethrows -> Double {
    func now() -> Double {
        var t = timespec()
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t)
        return Double(t.tv_sec) + Double(t.tv_nsec) / 1e9
    }
    let start = now()
    try body()
    return now() - start
}

/// `body` 期間結束的子行程花掉的 CPU 時間（秒，user ＋ system）。只算**已經結束而且被等過**的子行程：`body` 要在裡面等它結束
/// （`CLITestHarness.run` 會等），沒等到的算不到。同一個測試行程的測試是依序跑的，不會混進別支測試的子行程。
public func childCPUSeconds(_ body: () throws -> Void) rethrows -> Double {
    func now() -> Double {
        #if canImport(Darwin)
        let children = RUSAGE_CHILDREN
        #else
        let children = RUSAGE_CHILDREN.rawValue
        #endif
        var u = rusage()
        getrusage(children, &u)
        return Double(u.ru_utime.tv_sec) + Double(u.ru_utime.tv_usec) / 1e6
            + Double(u.ru_stime.tv_sec) + Double(u.ru_stime.tv_usec) / 1e6
    }
    let start = now()
    try body()
    return now() - start
}
