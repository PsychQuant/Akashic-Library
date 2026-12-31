import Foundation
import ArgumentParser
import AkashicCore
import AkashicMCPKit

/// #219：關係／狀態的寫入面（CLI）——`link`／`tag`／`set-status` 三格。
/// 各自與 MCP 的同名 tool 共用同一個 `AkashicService` 函式；kind 合法值、
/// citekey 存在性、寫入與 reindex 全由 service 判——CLI 不重寫一份判準，
/// 兩面才不會分岔（#206 → #218 → #219 同一條裁決線）。只看參數的那幾道由 service 暴露成 static 函式，
/// CLI 在 `validate()` 呼叫同一個函式（#654）。

struct LinkCmd: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "link",
        abstract: "建立／移除 entry 之間的關係邊（cites／related）")

    @OptionGroup var options: LibraryOptions

    @Argument(help: "citekey（邊存在它身上：cites 有向、related 對稱但存 entry 側）")
    var citekey: String

    @Option(name: .long, help: "關係種類：cites / related（與 MCP schema 一致）")
    var kind: String

    @Option(name: .long, parsing: .upToNextOption, help: "要加入的對端 citekey")
    var add: [String] = []

    @Option(name: .long, parsing: .upToNextOption, help: "要移除的對端 citekey")
    var remove: [String] = []

    /// 只看 argv 的兩道檢查早於開 store（#654）：kind 值域是服務的同一個函式；「至少一個」是 CLI 自己的（MCP 面沒有這一條）。
    func validate() throws {
        guard !add.isEmpty || !remove.isEmpty else {
            throw ValidationError("--add 與 --remove 至少要給一個")
        }
        try argvCheck { try AkashicService.checkLinkKind(kind) }
    }

    func run() throws {
        let store = try options.openStore()
        // `key:` 不可省（#220 HIGH）——寫入格經 writeAndReindex，丟 key 會在
        // 已註冊 store 的 root 長出第二份 index
        let service = AkashicService(root: store.root, key: store.key,
                                     environment: ProcessInfo.processInfo.environment)
        print(try LegacyCopyReport.payload { try service.link(citekey: citekey, kind: kind, add: add, remove: remove) })   // #705
    }
}

struct TagCmd: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "tag",
        abstract: "一次替一或多筆文獻增刪標籤。所有 citekey 放在 --add／--remove 前面。",
        discussion: """
        範例：akashic tag key1 key2 --add 來源 待讀 --remove 舊標籤
        先加再刪。重複的 citekey 只寫一次，任一筆找不到、無法唯一定位或預檢失敗則整批不寫。
        多筆回 written 與 writeFailures。部分寫入或索引重建失敗（indexRebuildError）時結束碼非零。
        """)

    @OptionGroup var options: LibraryOptions

    @Argument(help: "一或多個 citekey")
    var citekeys: [String]

    @Option(name: .long, parsing: .upToNextOption, help: "要加入的 tag")
    var add: [String] = []

    @Option(name: .long, parsing: .upToNextOption, help: "要移除的 tag")
    var remove: [String] = []

    /// 「至少給一個」的守衛在 service（#258 下沉——兩面共用同一份判準）；CLI 在 `validate()` 呼叫同一個函式，早於開 store（#654）
    func validate() throws { try argvCheck { try AkashicService.checkTagArguments(add: add, remove: remove) } }

    func run() throws {
        let store = try options.openStore()
        let service = AkashicService(root: store.root, key: store.key,
                                     environment: ProcessInfo.processInfo.environment)
        var failed = false
        print(try LegacyCopyReport.payload {   // #705：單筆和批次的 stdout 都只印一份 JSON
            if citekeys.count == 1 {
                return try service.tag(citekey: citekeys[0], add: add, remove: remove)
            }
            let report = try service.tag(citekeys: citekeys, add: add, remove: remove)
            failed = report.hasFailures
            return try service.tagPayload(report)
        })
        if failed { throw ExitCode(1) }
    }
}

struct SetStatusCmd: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "set-status",
        abstract: "設定／清除 entry 的閱讀狀態")

    @OptionGroup var options: LibraryOptions

    @Argument(help: "citekey")
    var citekey: String

    @Argument(help: "狀態值（與 --clear 互斥）")
    var status: String?

    @Flag(name: .long, help: "清除狀態（與狀態值互斥）")
    var clear: Bool = false

    /// 三態守衛（缺席拒絕、互斥拒絕）在 service（#258 下沉——原本只有 CLI 有這層、MCP 面「省略＝清除」，危害最大的面恰無守衛；
    /// 單一判準兩面共用）。CLI 在 `validate()` 呼叫同一個函式，早於開 store（#654）
    func validate() throws { try argvCheck { try AkashicService.checkStatusArguments(status: status, clear: clear) } }

    func run() throws {
        let store = try options.openStore()
        let service = AkashicService(root: store.root, key: store.key,
                                     environment: ProcessInfo.processInfo.environment)
        print(try LegacyCopyReport.payload { try service.setStatus(citekey: citekey, status: status, clear: clear) })   // #705
    }
}
