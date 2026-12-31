import Foundation
import AkashicCore
import AkashicStoreIO
import AkashicIndex

extension AkashicService {
    /// #988：保留原有的順序與重複值，只擋新加入的重複值。先加再刪，兩邊都給的以刪除為準。
    /// 建檔時也走這裡，直接在第一次編碼前填好 akashic.tags。
    static func editTags(_ entry: inout Entry, add: [String], remove: Set<String>) {
        var present = Set(entry.akashic.tags)
        for tag in add where present.insert(tag).inserted { entry.akashic.tags.append(tag) }
        if !remove.isEmpty { entry.akashic.tags.removeAll { remove.contains($0) } }
    }

    public struct BatchTagReport: Equatable {
        public struct WriteFailure: Equatable {
            public let citekey: String
            public let error: String
        }
        public fileprivate(set) var written: [String] = []
        public fileprivate(set) var writeFailures: [WriteFailure] = []
        public fileprivate(set) var indexRebuildError: String?
        public var hasFailures: Bool { !writeFailures.isEmpty || indexRebuildError != nil }

        // CLI／MCP 在外層收集（#705）。直接呼叫 service 而沒有收集範圍時也要記在已寫入側。
        public fileprivate(set) var writtenWithLegacyCopy: [LegacyCopyLeft] = []
        fileprivate var singleTags: [String] = []
    }

    /// 把副作用集中在這四步，測試可以計次、在預檢後精確注入第二筆的 I/O 失敗。
    struct TagBatchIO {
        var load: () throws -> [Entry]
        var preflight: (Entry) throws -> Void
        var write: (Entry) throws -> Void
        var rebuild: () throws -> Void

        init(store: LibraryStore) {
            load = { try store.load().entries }
            preflight = { try store.preflightWrite($0) }
            write = { _ = try store.writeEntry($0) }
            rebuild = { _ = try LibraryIndex(store: store).rebuild() }
        }
    }

    public func tag(citekeys: [String], add: [String], remove: [String]) throws -> BatchTagReport {
        try tag(citekeys: citekeys, add: add, remove: remove, using: TagBatchIO(store: store))
    }

    func tag(citekeys: [String], add: [String], remove: [String], using io: TagBatchIO) throws -> BatchTagReport {
        try Self.checkTagArguments(add: add, remove: remove)
        guard !citekeys.isEmpty else { throw ServiceError.invalid("citekeys 不得為空") }

        // 只讀一次做定位。歧義判準看全庫（包括未指定、卻與目標共用 id 的 work）。
        let entries = try io.load()
        let blocked = entries.unlocatableCitekeys
        let targets = Set(citekeys)
        var byKey: [String: Entry] = [:]
        for entry in entries where targets.contains(entry.citekey) { byKey[entry.citekey] = entry }

        // #455：全部通過才開始寫。沿用寫入端的目的檔、格式、編碼與大小檢查（#631、#648）。
        let removals = Set(remove)
        var planned: [Entry] = []
        var seen = Set<String>()
        for key in citekeys where seen.insert(key).inserted {
            guard !blocked.contains(key) else {
                throw ServiceError.invalid(
                    "work「\(displaySafeInvisible(key, max: 200))」無法唯一定位（\(UnlocatableReason.work)）——"
                    + "整批拒絕、零寫入；先修好（#628／#641）")
            }
            guard var entry = byKey[key] else {
                throw ServiceError.notFound("citekey「\(displaySafeInvisible(key, max: 200))」——整批拒絕，零寫入")
            }
            Self.editTags(&entry, add: add, remove: removals)
            do {
                try io.preflight(entry)
            } catch {
                throw ServiceError.invalid(
                    "citekey「\(displaySafeInvisible(key, max: 200))」預檢失敗，整批零寫入：\(displaySafeError(error, max: 512))")
            }
            planned.append(entry)
        }

        var report = BatchTagReport()
        for entry in planned {
            do {
                try io.write(entry)
            } catch StoreIOError.legacyCopyNotRemoved(let id, let file, let detail) {
                report.writtenWithLegacyCopy.append(.init(kind: .work, key: entry.citekey, id: id,
                                                          legacyFile: file, detail: detail))
            } catch {
                report.writeFailures.append(.init(citekey: entry.citekey, error: displaySafeError(error, max: 512)))
                continue
            }
            report.written.append(entry.citekey)
            if planned.count == 1 { report.singleTags = entry.akashic.tags }
        }
        // rebuild 本身再讀一次實際落盤的資料。重建失敗也要讓呼叫端知道哪些已經寫入。
        if !report.written.isEmpty {
            do { try io.rebuild() }
            catch { report.indexRebuildError = displaySafeError(error, max: 512) }
        }
        return report
    }

    /// 既有單筆 JSON 與錯誤出口（#156、#705）。
    public func tag(citekey: String, add: [String], remove: [String]) throws -> String {
        let report = try tag(citekeys: [citekey], add: add, remove: remove)
        if let copy = report.writtenWithLegacyCopy.first {
            throw StoreIOError.legacyCopyNotRemoved(id: copy.id, file: copy.legacyFile, detail: copy.detail)   // display-safe-exempt: copy.detail 來自 removeMovedLegacy 的 displaySafeError
        }
        if let failure = report.writeFailures.first {
            throw ServiceError.invalid("寫入失敗：" + failure.error)   // display-safe-exempt: failure.error 來自 displaySafeError
        }
        if let message = report.indexRebuildError {
            throw ServiceError.invalid("標籤已寫入，索引重建失敗：" + message)   // display-safe-exempt: message 來自 displaySafeError
        }
        return try jsonString(["citekey": displaySafe(citekey, max: 200),
                               "tags": report.singleTags.map { displaySafe($0, max: 200) }])
    }

    /// 批次只回報寫入結果，不把每筆既有的全部標籤送回 MCP。
    public func tagPayload(_ report: BatchTagReport) throws -> String {
        // 兩組鍵都已通過 StoreKey 檢查，必須完整保留，否則相同長前綴會讓重試目標不明。
        let failures = report.writeFailures.map {
            ["citekey": displaySafe($0.citekey, max: .max), "error": $0.error]   // display-safe-exempt: $0.error 已由 displaySafeError 消毒
        }
        var out: [String: Any] = ["written": report.written.map { displaySafe($0, max: .max) },
                                  "writeFailures": failures]   // display-safe-exempt: failures 逐項消毒（上方）
        if let message = report.indexRebuildError {
            out["indexRebuildError"] = message   // display-safe-exempt: message 已由 displaySafeError 消毒
        }
        return Self.reportingWrittenWithLegacyCopy(try jsonString(out), report.writtenWithLegacyCopy, isError: false)
    }
}
