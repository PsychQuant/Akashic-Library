import AkashicStoreIO
import CryptoKit
import Darwin
import Foundation

/// 衍生索引的失效條件，與必須逐位元組驗證的 StoreRevision 分開。
/// 比對完整的檔名集合，並記錄檔案身分、長度、修改與狀態變更時間。
/// 即使外部工具保留 mtime，換檔、原地修改或刪檔也會使索引失效。
struct IndexInputs: Equatable {
    let digest: String
    let hasLegacyWorks: Bool
    /// 完整摘要保持與第 6 版相容。編輯時從同一份清冊另算排除指定檔案的
    /// 摘要，才能證明兩次讀取之間沒有漏掉第三方對其他檔案的修改。
    let unaffectedDigest: String
    let trackedCount: Int

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.digest == rhs.digest
    }

    init?(_ store: LibraryStore, tracking namesToEdit: Set<String> = []) {
        guard store.textOverrides.isEmpty else { return nil }
        var legacyWorks = false
        var bytes = Data()
        var excluded: [Range<Int>] = []
        func append(_ name: String) {
            bytes.append(contentsOf: name.utf8)
            bytes.append(0)
        }
        func include(_ path: String, optional: Bool = false) -> Bool {
            var info = stat()
            guard fstatat(AT_FDCWD, path, &info, 0) == 0 else {
                if optional && errno == ENOENT {
                    append("absent")
                    return true
                }
                return false
            }
            let fields = [Int64(info.st_dev), Int64(bitPattern: info.st_ino), info.st_size,
                          Int64(info.st_mtimespec.tv_sec), Int64(info.st_mtimespec.tv_nsec),
                          Int64(info.st_ctimespec.tv_sec), Int64(info.st_ctimespec.tv_nsec)]
            fields.withUnsafeBytes { bytes.append(contentsOf: $0) }
            return true
        }

        append(LibraryIndex.canonicalRootPath(store.root))
        append(store.incarnation ?? "")
        guard include(StoreVersion.url(in: store.root).path, optional: true) else { return nil }
        for dir in [store.entitiesDir, store.entriesDir, store.peopleDir, store.librariesDir] {
            append(dir.lastPathComponent)
            let path = dir.path
            let names: [String]
            do {
                names = try FileManager.default.contentsOfDirectory(atPath: path)
            } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
                append("")
                continue
            } catch {
                return nil
            }
            let track = !namesToEdit.isEmpty && dir == store.entitiesDir
            let legacy = dir == store.entriesDir
            for name in names.sorted(by: { $0.utf8.lexicographicallyPrecedes($1.utf8) })
                where !name.hasPrefix(".") && name.lowercased().hasSuffix(".yaml") {
                if legacy { legacyWorks = true }
                let start = bytes.count
                append(name)
                guard include(path + "/" + name) else { return nil }
                if track && namesToEdit.contains(name) { excluded.append(start..<bytes.count) }
            }
            append("")
        }
        digest = Data(SHA256.hash(data: bytes)).base64EncodedString()
        hasLegacyWorks = legacyWorks
        trackedCount = excluded.count
        if excluded.isEmpty {
            unaffectedDigest = digest
        } else {
            var hash = SHA256()
            var start = 0
            for range in excluded {
                hash.update(data: bytes[start..<range.lowerBound])
                start = range.upperBound
            }
            hash.update(data: bytes[start...])
            unaffectedDigest = Data(hash.finalize()).base64EncodedString()
        }
    }
}
