import Darwin
import Foundation

/// 發布索引時的跨行程互斥（`flock`，鎖在索引所在的目錄上）。行為由規格 `library-index` 定義。
enum IndexLock {
    case held
    /// 作業系統明確回報這個檔案系統不支援鎖。只有這兩個 errno 算，其他錯誤一律往上報。
    case unsupported

    static let waitSeconds: Double = 10

    static func isUnsupported(_ code: Int32) -> Bool {
        code == ENOTSUP || code == EOPNOTSUPP
    }

    /// 鎖隨 `fd` 關閉而釋放。期限用單調時鐘，不受系統時間調整影響。
    static func acquire(_ fd: Int32) throws -> IndexLock {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(IndexPublicationIO.lockWait ?? waitSeconds))
        while let code = attempt(fd, LOCK_EX) {
            if isUnsupported(code) { return .unsupported }
            guard code == EWOULDBLOCK || code == EINTR else {
                throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
            }
            guard clock.now < deadline else { throw IndexError.lockTimedOut }
            if code == EWOULDBLOCK { usleep(20_000) }
        }
        return .held
    }

    /// 只問支不支援：試一次共享鎖就放掉。別人正握著鎖也代表支援。
    static func isSupported(in directory: URL) -> Bool {
        let fd = open(directory.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard fd >= 0 else { return true }
        defer { close(fd) }
        return attempt(fd, LOCK_SH).map { !isUnsupported($0) } ?? true
    }

    /// 回 errno（拿到鎖時 `nil`）。
    private static func attempt(_ fd: Int32, _ operation: Int32) -> Int32? {
        if let replaced = IndexPublicationIO.tryLock { return replaced(fd, operation) }
        return flock(fd, operation | LOCK_NB) == 0 ? nil : errno
    }
}

/// 測試用的注入點（同 `SourcesIgnoreIO`）：不支援鎖的檔案系統造不出來，逾時也不該真的等 10 秒。`nil`＝真的 `flock`、預設上限。
enum IndexPublicationIO {
    /// 等鎖的上限（秒）。
    @TaskLocal static var lockWait: Double?
    /// 試一次 `flock(fd, operation | LOCK_NB)`：回 errno（拿到鎖時 `nil`）。
    @TaskLocal static var tryLock: (@Sendable (Int32, Int32) -> Int32?)?
}
