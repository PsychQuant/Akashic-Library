import ArgumentParser
import Foundation
import AkashicCore
import AkashicSkillTools

/// `akashic-venue-works` skill 從期刊網站逐期讀目錄的步驟（#958；步驟的說明在 `references/journal-toc.md`）。
///
/// 全部**不寫 store**：`list` 與 `read` 只在使用者自己的 Safari 裡開頁面、把結果寫進 `--dir`；`mark`、`check`、`layout` 只碰本機的檔。本身沒有 HTTP client
/// （`.claude/rules/web-access-via-safari-browser.md`）。MCP 沒有對應面：輸入是使用者的瀏覽器與本機資料夾，不是 store 狀態（`mcp-cli-parity` 的 CLI-only 表一列）。
struct JournalTocCmd: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "journal-toc",
        abstract: "從期刊自己的網站逐期讀目錄：取期別清單、逐期讀、記下人的判斷、檢查有沒有讀完；不寫 store",
        discussion: """
        順序：list 取期別清單 → read --max 1 先讀一期、check 看欄位對不對 → read 讀完其餘 → check。重跑 read 只讀還沒完成的期別。\
        網站沒有內建版面時，先把 layout cambridge-core 印出來當範本，照那個網站的頁面改選擇器，以 layout --check 檢查，再用 --layout <檔> 給 list。\
        list 與 read 在 --profile 指定的 Safari profile 裡用一個分頁，一次一頁，頁與頁之間停 5 到 60 秒。\
        結束碼：0 做完（或讀到 --max）；1 這台電腦讀不到（已經在同一個分頁隔一段時間試過幾次）：晚一點重跑；\
        2 網站起疑，整批停；3 網站要人驗證：請使用者在那個分頁做完，再重跑；4 分頁到了別的主機；5 要人看頁面，訊息說是哪一種（常見的是標題第二次仍不同、連續兩期一篇都沒抓到、後面的頁沒有新的內容、重讀的篇數比原來少、\
        網站回錯誤、頁面載完了而幾乎沒有文字、自己的分頁不見了）；64 呼叫或檔案不對。\
        2 到 5 都不重試，分頁留著給人看。
        """,
        subcommands: [JournalTocLayoutCmd.self, JournalTocListCmd.self, JournalTocReadCmd.self, JournalTocMarkCmd.self, JournalTocCheckCmd.self])

    static func say(_ line: String) { print(line); fflush(stdout) }   // display-safe-exempt: line 由 AkashicSkillTools 組成，外來的字已過 displaySafeInvisible
    static func complain(_ line: String) { FileHandle.standardError.write(Data((line + "\n").utf8)) }   // display-safe-exempt: 同上

    /// 檔案或呼叫不對一律 64，與 1（這台電腦讀不到，可以重跑）分開。
    static func orUsage<T>(_ work: () throws -> T) throws -> T {
        do { return try work() } catch {
            complain("✗ " + displaySafeErrorText(error))
            throw ExitCode(JournalContentsReader.ExitCode.usage)
        }
    }

    static func read(_ path: String) throws -> Data {
        do { return try Data(contentsOf: URL(fileURLWithPath: path)) } catch {
            throw SkillToolError.failure("cannot read \(displaySafeInvisible(path, max: 300)): \(displaySafeError(error, max: 200))")
        }
    }

    /// `list` 與 `read` 用同一個讀取器；找不到 safari-browser 是呼叫的問題（64），不是這台電腦忙。
    static func reader(dir: String, profile: String, bin: String) throws -> JournalContentsReader {
        guard ProcessSafariBrowser.isAvailable(bin) else {
            complain("✗ safari-browser not found: \(displaySafeInvisible(bin, max: 300))")
            throw ExitCode(JournalContentsReader.ExitCode.usage)
        }
        return JournalContentsReader(browser: ProcessSafariBrowser(executable: bin), profile: profile, folder: JournalFolder(path: dir), out: say, err: complain)
    }

    static func checkBrowserOptions(dir: String, profile: String) throws {
        guard !dir.isEmpty else { throw ValidationError("--dir 不可為空") }
        guard !profile.isEmpty else { throw ValidationError("--profile 不可為空") }
    }

    /// 網址一律放在檔案裡（一行），不經過 shell。
    static func address(_ path: String) throws -> String { String(String(decoding: try read(path), as: UTF8.self).reversed().drop { $0.isNewline }.reversed()) }

    /// `--layout` 的值：內建的名稱，不是就當成檔案。
    static func layoutText(_ value: String?) throws -> Data? {
        guard let value else { return nil }
        return try JournalLayout.builtInText(value).map { Data($0.utf8) } ?? read(value)
    }
}

struct JournalTocLayoutCmd: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "layout",
        abstract: "列出內建的網站版面；給名稱就印那一份（當範本）；--check 檢查一份版面檔",
        discussion: """
        版面檔是 JSON，只有選擇器、屬性名、正規表示式與標題的寫法，不收 JavaScript；不認得的欄位會被具名拒絕。\
        index：issue 是每一期的連結；group 是連結前面寫著卷與年的元素；volume、year、label 的樣式比對「group 的文字、換行、連結的文字」（label 只比對連結的文字，省略就用全文）；more 是其他頁的連結，不能選到連回第一頁的那一個。\
        issue：headings 依序試，第一個找得到文字的決定，expected 的代號是 {volume} {year} {label} {plain}（期別去掉括號裡的名稱）{name}（括號裡的名稱）；article 是每一篇的連結；\
        title、pages、doi、published 各是 {selector, attribute, pattern}（在那一篇自己的區塊裡找；沒有 selector 就取連結自己，pattern 有括號就取第一組）；section 是欄目標題，authors 是每一位作者；\
        more 是目錄下一頁的連結，這時 position 必填，pattern 的兩組是第幾頁與共幾頁；只寫 position 時，遇到不只一頁的期別 read 會停下。
        """)

    @Argument(help: "內建版面的名稱")
    var name: String?

    @Option(name: .long, help: "要檢查的版面檔")
    var check: String?

    func validate() throws {
        if name != nil, check != nil { throw ValidationError("名稱與 --check 只能給一個") }
    }

    func run() throws {
        try JournalTocCmd.orUsage {
            if let check {
                let layout = try JournalLayout.parse(JournalTocCmd.read(check))
                JournalTocCmd.say("ok: \(displaySafeInvisible(layout.name, max: 80))")
            } else if let name {
                guard let text = JournalLayout.builtInText(name) else {
                    throw SkillToolError.failure("no built-in layout \"\(displaySafeInvisible(name, max: 80))\": journal-toc layout without a name lists them")
                }
                JournalTocCmd.say(text)
            } else {
                JournalLayout.builtInNames.forEach(JournalTocCmd.say)
            }
        }
    }
}

struct JournalTocListCmd: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "從「所有卷期」頁取期別清單，寫 issues.json；重跑會加上新的期別，讀過的不動，這次沒列到的留著並列出",
        discussion: "網址放在檔案裡（--url-file），由使用者給或確認過。一個資料夾只對一個「所有卷期」頁；換了網址要用新的資料夾。結束碼見 journal-toc --help。")

    @Option(name: .long, help: "放結果的資料夾，一個期刊網站一個：issues.json、progress.ndjson、layout.json")
    var dir: String

    @Option(name: .long, help: "在哪一個 Safari profile 裡開分頁（必填：這台 Mac 可能有別人的 profile）")
    var profile: String

    @Option(name: .long, help: "網站的版面：內建的名稱（journal-toc layout 列出），或版面檔的路徑；第一次必填，之後省略就用資料夾裡的那一份")
    var layout: String?

    @Option(name: .long, help: "safari-browser 的路徑")
    var bin: String = "safari-browser"

    @Option(name: .customLong("url-file"), help: "放著「所有卷期」頁網址的檔（一行）")
    var urlFile: String

    func validate() throws { try JournalTocCmd.checkBrowserOptions(dir: dir, profile: profile) }

    func run() throws {
        let (url, text) = try JournalTocCmd.orUsage { () -> (String, Data?) in
            let line = try JournalTocCmd.address(urlFile)
            let text = try JournalTocCmd.layoutText(layout)
            try JournalFolder(path: dir).create()
            return (line, text)
        }
        throw ExitCode(try JournalTocCmd.reader(dir: dir, profile: profile, bin: bin).list(index: url, layoutText: text))
    }
}

struct JournalTocReadCmd: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "read",
        abstract: "逐期讀還沒完成的目錄，一期一行寫進 progress.ndjson；停下之後重跑會接著讀",
        discussion: "整個卷期標題與清單相同才採用；讀到的是換頁之前就在分頁上的文章時，重新載入一次再看；目錄分頁的，每一頁都讀到才算讀完。結束碼見 journal-toc --help。")

    @Option(name: .long, help: "放結果的資料夾，一個期刊網站一個：issues.json、progress.ndjson、layout.json")
    var dir: String

    @Option(name: .long, help: "在哪一個 Safari profile 裡開分頁（必填：這台 Mac 可能有別人的 profile）")
    var profile: String

    @Option(name: .long, help: "換一份版面：內建的名稱，或版面檔的路徑；省略就用資料夾裡的那一份")
    var layout: String?

    @Option(name: .long, help: "safari-browser 的路徑")
    var bin: String = "safari-browser"

    @Option(name: .long, help: "最多讀幾期；新的網站先給 1，看過結果再讀其餘")
    var max: Int?

    @Option(name: .long, help: "只讀這一卷的某一期（與 --label 一起給），已經讀完的也重讀；沒有讀成、或比原來少，就留著原來的結果")
    var volume: String?

    @Option(name: .long, help: "期別，照清單上的原文")
    var label: String?

    @Option(name: .long, help: "年；同一卷期在清單上不只一項時才需要")
    var year: String?

    @Option(name: .customLong("url-file"), help: "放著那一項網址的檔（一行）；年、卷、期別都相同的不只一項時才需要")
    var urlFile: String?

    func validate() throws {
        try JournalTocCmd.checkBrowserOptions(dir: dir, profile: profile)
        if let max, max < 1 { throw ValidationError("--max 必須是 1 以上的整數") }
        guard (volume == nil) == (label == nil), year == nil || volume != nil else { throw ValidationError("--volume 與 --label 要一起給；--year 只和它們一起用") }
        guard max == nil || volume == nil else { throw ValidationError("--max 與 --volume／--label 不能同時給") }
        guard urlFile == nil || volume != nil else { throw ValidationError("--url-file 只和 --volume、--label 一起用") }
    }

    func run() throws {
        let (text, address) = try JournalTocCmd.orUsage { (try JournalTocCmd.layoutText(layout), try urlFile.map(JournalTocCmd.address)) }
        let only = volume.flatMap { v in label.map { (year: year, volume: v, label: $0) } }
        throw ExitCode(try JournalTocCmd.reader(dir: dir, profile: profile, bin: bin).read(max: max, layoutText: text, only: only, address: address))
    }
}

struct JournalTocMarkCmd: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "mark",
        abstract: "記下人看過的判斷，只有三種：absent、no-articles、wrong-heading",
        discussion: """
        absent：網站明說沒有這一期，或看過了、這一項就是清單上的另一項（換了名稱或網址）；不在清單上時會加進去，這時 --year 必填。no-articles：看過了，這一期沒有自己的文章（真的沒有，或網站給的是清單上另一項的同一份目錄、文章已經記在那一項）；沒有網址的期別不能記。\
        wrong-heading：看過了，這一頁就是這一期，只是網站把標題印錯，或標題對另一期也對；只對 mismatch 的期別，之後再跑一次 read 就會採用。\
        --note 必填：看到什麼、在哪裡。已經讀到文章的期別不會被改。
        """)

    @Option(name: .long, help: "期刊網站的資料夾")
    var dir: String

    @Option(name: .customLong("as"), help: "absent、no-articles 或 wrong-heading")
    var judgement: String

    @Option(name: .long, help: "卷") var volume: String
    @Option(name: .long, help: "期別，照清單上的原文，例如 \"Issue 3 September 1947\"") var label: String
    @Option(name: .long, help: "年；期別不在清單上，或同一卷期在清單上不只一項時必填") var year: String?
    @Option(name: .customLong("url-file"), help: "放著那一項網址的檔（一行）；年、卷、期別都相同的不只一項時才需要") var urlFile: String?
    @Option(name: .long, parsing: .unconditional, help: "看到什麼、在哪裡") var note: String

    func validate() throws {
        guard JournalFolder.Judgement(rawValue: judgement) != nil else { throw ValidationError("--as 只能是 absent、no-articles 或 wrong-heading") }
    }

    func run() throws {
        guard let judgement = JournalFolder.Judgement(rawValue: judgement) else { throw ExitCode(JournalContentsReader.ExitCode.usage) }
        try JournalTocCmd.orUsage {
            let time = ISO8601DateFormatter()
            time.timeZone = .current
            let line = try JournalFolder(path: dir).mark(judgement, year: year, volume: volume, label: label, url: try urlFile.map(JournalTocCmd.address), note: note, at: time.string(from: Date()))
            JournalTocCmd.say("\(line.status.rawValue) \(displaySafeInvisible("\(line.year) v\(line.volume) \(line.label)", max: 300)): \(line.count)")
        }
    }
}

struct JournalTocCheckCmd: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "check",
        abstract: "只看檔案：列出還沒讀完的期別，與可能讀錯的地方；全部讀完＝0，還有沒讀完的＝1",
        discussion: """
        沒有 DOI、頁碼、作者，頁碼接不起來，或一期只有一篇的，是線索、不是錯誤；同一個 DOI、或同一個網站的同一個文章網址，出現在兩個不同的期別才是矛盾。\
        期刊換過出版社時各給一個 --dir：年、卷與期別的每一個字都相同（只有期號在前在後不算），而且每一邊恰好一項的，算同一期，\
        有期號、寫法相同的，在一邊讀到文章就不必在另一邊再讀；absent 與沒有文章不算。寫法不同或沒有期號的兩邊都要讀，讀完之後文章相同就只算一期。檔案讀不到是 64。
        """)

    @Option(name: .long, parsing: .singleValue, help: "期刊網站的資料夾；可以給不只一個")
    var dir: [String]

    @Flag(name: .long, help: "印 JSON")
    var json = false

    func validate() throws {
        guard !dir.isEmpty else { throw ValidationError("至少要一個 --dir") }
    }

    func run() throws {
        let check = try JournalTocCmd.orUsage { try JournalCatalogCheck(folders: dir.map(JournalFolder.init)) }
        if json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            FileHandle.standardOutput.write(try encoder.encode(check) + Data("\n".utf8))   // display-safe-exempt: 未消毒——給程式讀的機器格式；網頁來的值在讀取時已剔除不可見字元
        } else {
            check.lines().forEach(JournalTocCmd.say)
        }
        if !check.complete { throw ExitCode(1) }
    }
}
