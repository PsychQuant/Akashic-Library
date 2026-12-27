import SwiftUI

enum SidebarSection: String, CaseIterable, Identifiable {
    case library = "文獻列表"
    case people = "裁決台：人物解析"
    case orphans = "裁決台：Orphans"
    case quarantine = "裁決台：Quarantine"
    case graph = "關係圖"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .library: return "books.vertical"
        case .people: return "person.2"
        case .orphans: return "questionmark.folder"
        case .quarantine: return "exclamationmark.triangle"
        case .graph: return "point.3.connected.trianglepath.dotted"
        }
    }
}

/// **App 的根 view,唯一跨 module 公開的表面**（#427）。
///
/// 本檔與另外三個 view 檔於 #427 從 `AkashicApp/Sources/` 搬進本 target,理由是
/// `AkashicApp/` 是獨立的 Xcode 專案、**不在任何一道防線的視野內**——`swift build`／
/// `pre-push`／`ci.yml`／14 支 plugin 守衛全部只認 SPM target。#325 把 `Entry.type`
/// 改成 enum 之後 `EntryViews.swift` 就編不過,而那個錯誤存活了一個月沒有人知道。
///
/// **public 只給這一個型別與這一個 init**:app 殼唯一用到的就是
/// `ContentView(onSwitchFile:)`。其餘 view 維持 internal——公開面越小,
/// 日後改動越不會被迫維持相容。
public struct ContentView: View {
    /// 健康區塊「sources 殘留暫存檔」的說明（b31 W5 LOW 3、8、15：與 CLI 的 doctor 同一種說法——時間不可信的檔判不出是中斷留下的、
    /// 還是正在進行的存檔，不能斷言它一小時沒動）。抽成常數讓測試讀得到。
    nonisolated static let strayTemporaryFilesHelp = "存檔留下的暫存檔（每個可以到 256 MiB）：數一小時沒動的，加上修改時間不可信（在未來或讀不到）、"
        + "判不出還在不在動的。不斷言它們是中斷留下的——確認沒有 store-source／copy-zotero-attachments 在跑之後才可以刪；"
        + "akashic doctor 會列出路徑、大小與最後修改的時間。"
    @Environment(AppState.self) private var state
    @State private var section: SidebarSection = .library
    @State private var selectedCitekey: String?
    /// #18：切換檔案（root view 注入,LaunchState 同步 rebind watcher）
    var onSwitchFile: (String) -> Void = { _ in }

    /// memberwise init 是 internal,跨 module 用不到——所以顯式給一個。
    public init(onSwitchFile: @escaping (String) -> Void = { _ in }) {
        self.onSwitchFile = onSwitchFile
    }

    public var body: some View {
        NavigationSplitView {
            SidebarView(section: $section, onSwitchFile: { key in
                selectedCitekey = nil   // 舊 universe 的選取無意義
                onSwitchFile(key)
            })
        } content: {
            switch section {
            case .library:
                EntryListView(selectedCitekey: $selectedCitekey)
            case .people:
                PeopleResolveView()
            case .orphans:
                OrphanView()
            case .quarantine:
                QuarantineView()
            case .graph:
                GraphControlView(selectedCitekey: $selectedCitekey)
            }
        } detail: {
            if section == .graph {
                GraphCanvasView(focusCitekey: $selectedCitekey)
            } else if let citekey = selectedCitekey {
                EntryDetailView(citekey: citekey, selectedCitekey: $selectedCitekey)
            } else {
                ContentUnavailableView("選一筆文獻", systemImage: "doc.text.magnifyingglass")
            }
        }
        .frame(minWidth: 1000, minHeight: 640)
    }
}

/// Library 健康總覽（doctor 的視覺版）+ 區塊切換。
struct SidebarView: View {
    @Environment(AppState.self) private var state
    @Binding var section: SidebarSection
    /// #18：切換檔案（由 root view 注入——需要同時 rebind FileWatcher）
    var onSwitchFile: (String) -> Void = { _ in }

    var body: some View {
        List(selection: $section) {
            // #708：剛才的寫入寫了、但留下 legacy 拷貝要清——放最上面，動作之後不必捲動就看得到。非阻斷，動作本身算成功
            if let notice = state.legacyCopyNotice {
                LegacyCopyNoticeSection(notice: notice)
            }
            Section("總覽") {
                LabeledContent("Entries", value: "\(state.entries.count)")
                LabeledContent("People", value: "\(state.people.count)")
                LabeledContent("未解析作者", value: "\(state.unresolvedLiteralCount)")
                LabeledContent("Orphans", value: "\(state.orphanedEntries.count)")
                // #609：主連結仍在、附加來源已在 Zotero 端刪除——與 Orphans 不相交。0 時不顯示。
                if !state.entriesWithOrphanedAdditionalSource.isEmpty {
                    LabeledContent("附加來源已刪除", value: "\(state.entriesWithOrphanedAdditionalSource.count)")
                        .help("另一個 Zotero library 的那份已被刪除，主連結仍在。到「裁決台：Orphans」拿掉已刪除的來源，或繼續等。")
                }
                LabeledContent("Quarantined", value: "\(state.quarantined.count)")
                // #31：與 Quarantined 並列但語意相反——這些檔**正常載入且完整保留**，
                // 只是本 binary 看不懂其中一部分。0 時不顯示，避免噪音。
                if !state.unknownFieldFiles.isEmpty {
                    LabeledContent("較新欄位", value: "\(state.unknownFieldFiles.count)")
                        .help("這些檔含本 binary 不認得的欄位。內容已完整保留，"
                              + "但升級 CLI / akashic-mcp / App 才看得到它們。")
                }
            }
            // #263：健康總覽走**同一條路徑**（`AppState.health` ← `StoreHealth`）。
            //
            // 先前這裡的六個數字全由 `AppState` 自行推導、**完全不呼叫**
            // `AkashicService.doctor()`——那是第三條獨立實作路徑，會與 doctor **分岔**
            // （App 顯示健康而 doctor 報問題，使用者無線索知道哪個對）。App 是取代
            // Zotero 的主要 UI，只用 App 的人先前永遠不會知道 audit trail 正在腐爛。
            //
            // **沉默即健康**：`hasFindings` 為 false 時整段不出現，避免噪音（同上方
            // 「較新欄位」0 時不顯示的既有慣例）。
            if let health = state.health, health.hasFindings {
                Section("健康") {
                    if !health.crossRecordIssues.isEmpty {
                        LabeledContent("跨記錄問題", value: "\(health.crossRecordIssues.count)")
                            .help("重複 citekey／person key 等。含 severity=error 時 index "
                                  + "無法重建——那是最該先修的。")
                    }
                    // #484：`fatalCrossRecordIssues` 是 `crossRecordIssues` 裡
                    // `severity == .error` 的子集。上一行的 help 用散文提過「含
                    // severity=error 時 index 無法重建」，但那個區分沒有綁到欄位上
                    // ——反射守衛因此看不到它，而它正是「最該先修的那些」。
                    if !health.fatalCrossRecordIssues.isEmpty {
                        LabeledContent("其中致命", value: "\(health.fatalCrossRecordIssues.count)")
                            .help("severity=error。index 無法重建，先修這些。")
                    }
                    // #484：未決的同一性問題。App 有完整的裁決台，但沒有任何地方
                    // 告訴使用者「還有幾件在等」——要點進去才知道。
                    if health.divergenceCount > 0 {
                        LabeledContent("未決歧異", value: "\(health.divergenceCount)")
                            .help("已記錄但尚未裁決的同一性問題。到「裁決」分頁處理。")
                    }
                    if !health.layoutResidue.isEmpty {
                        LabeledContent("佈局殘留", value: "\(health.layoutResidue.count)")
                            .help("依 format／key 不該存在的檔案。")
                    }
                    if let audit = health.sourcesAudit {
                        let n = audit.orphanBlobs.count + audit.danglingEntries.count
                            + audit.malformedLines.count + audit.unreadableShards.count
                            + audit.occupantProblems.count   // #703 R2：位址上不是普通檔、或大小與 index 不同
                        if n > 0 {
                            LabeledContent("sources 不一致", value: "\(n)")
                                .help("blob 與 index 對不上。audit sidecar 的腐爛只會從"
                                      + "這裡看得到——它不會自己修好。")
                        }
                        // #703 R1：存檔留下的暫存檔（只報不刪）。與 CLI／MCP 的 doctor 同一份 audit。R2 verify 第 22 則：數一小時沒動的——
                        // 還在動的可能是正在進行的存檔，不讓健康區塊因它亮起（`StoreHealth.hasFindings` 同一個判準 `isStale`）。`isStale` 也數
                        // 修改時間不可信的（在未來、讀不到；b26 F6 起）——說明要說出這一格，也不斷言它們是中斷留下的（b31 W5 LOW 3、8、15）
                        let staleStray = audit.strayTemporaryFiles.filter { $0.isStale() }.count
                        if staleStray > 0 {
                            LabeledContent("sources 殘留暫存檔", value: "\(staleStray)")
                                .help(ContentView.strayTemporaryFilesHelp)
                        }
                    }
                    if let err = health.sourcesAuditError {
                        LabeledContent("sources audit 失敗", value: "!")
                            .help(err)
                    }
                }
            }
            // #487：記錄層問題（含 warning 一族：死 verdict／本機缺承重存檔／venue verdict 預算）。
            // **獨立的閘**——不掛在上方 `hasFindings` 下：那個布林依 #416 只計 error，warning 永遠不會讓它亮。
            // 摘要是純模型（`RecordIssuesSummary`，可測），view 只收那個值（narrow input）。
            if let health = state.health, let summary = RecordIssuesSummary(health: health) {
                RecordIssuesSection(summary: summary)
            }
            // 外部變更同步提示（spec §6 的 write-through 落地：沒有草稿緩衝可遺失，
            // 但外部剛更新畫面時要讓使用者知道）
            if let syncedAt = state.lastExternalSyncAt {
                Section {
                    Label("外部變更已同步 \(syncedAt.formatted(date: .omitted, time: .shortened))",
                          systemImage: "arrow.triangle.2.circlepath")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            // #18 多檔案：實體庫切換（互不相通——切換即整個 universe 換掉）
            if !state.availableFiles.isEmpty {
                Section("檔案") {
                    ForEach(state.availableFiles) { file in
                        Button {
                            onSwitchFile(file.key)
                        } label: {
                            Label(file.key, systemImage:   // display-safe-exempt: file.key：registry key，AkashicConfig decode 驗 StoreKey
                                    state.root.path == (file.path as NSString).expandingTildeInPath
                                    ? "externaldrive.fill" : "externaldrive")
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            // #13 多 library：具名成員集合視角切換（store 是全集，view 只過濾）
            Section("Libraries") {
                Button {
                    state.filterLibrary = nil
                } label: {
                    Label("全部（\(state.entries.count)）", systemImage: "infinity")
                        .fontWeight(state.filterLibrary == nil ? .semibold : .regular)
                }
                .buttonStyle(.plain)
                ForEach(state.libraries, id: \.key) { library in
                    Button {
                        state.filterLibrary = library.key
                    } label: {
                        // 同 181-2：`displayName` 與 `memberCount` 拆行，否則整行
                        // exempt 會把前者也蓋掉（實測：換回 `library.name` 全綠）。
                        Label {
                            let n = memberCount(library.key)   // display-safe-exempt: 回傳 Int，key 只是引數
                            Text("\(library.displayName)（\(n)）")
                        } icon: {
                            Image(systemName: "books.vertical.circle")
                        }
                            .fontWeight(state.filterLibrary == library.key ? .semibold : .regular)
                    }
                    .buttonStyle(.plain)
                }
            }
            Section("工作台") {
                ForEach(SidebarSection.allCases) { item in
                    Label(item.rawValue, systemImage: item.systemImage)
                        .tag(item)
                }
            }
        }
        .navigationTitle("Akashic")
    }

    private func memberCount(_ key: String) -> Int {
        state.entries.filter { $0.akashic.libraries.contains(key) }.count
    }
}
