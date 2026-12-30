import AkashicCore
import XCTest
@testable import AkashicS2

/// #727：`semantic-scholar-interface` 留下的五個小決定（capability `s2-interface-bounds`）。
final class S2InterfaceBoundsTests: XCTestCase {
    private let home = ["HOME": "/Users/tester"]
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("s2-bounds-\(UUID().uuidString)", isDirectory: true)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    private func endpoints() throws -> S2Endpoints {
        S2Endpoints(client: S2Client(settings: try S2Settings.resolve(environment: home),
                                     keyProvider: CountingKeyProvider(.success(S2APIKey(value: "k-123"))),
                                     throttle: NoThrottle(), session: StubURLProtocol.session()))
    }

    // MARK: 1 — 狀態檔目錄只在測試時改得動

    /// spectra-scenario: s2-interface-bounds / The state directory alone is refused / Only the state directory is set
    func testStateDirectoryAloneIsRefused() {
        XCTAssertThrowsError(try S2Settings.resolve(environment: home.merging(["AKASHIC_S2_STATE_DIR": "/tmp/s2-state"]) { $1 })) { error in
            XCTAssertEqual(error as? S2SettingsError, .stateDirectoryOutsideTests("/tmp/s2-state"))
            let text = displaySafeErrorText(error)
            for name in ["AKASHIC_S2_STATE_DIR", "AKASHIC_S2_BASE_URL", "AKASHIC_S2_KEYCHAIN_SERVICE"] {
                XCTAssertTrue(text.contains(name), text)
            }
        }
    }

    /// spectra-scenario: s2-interface-bounds / A test override lets the state directory through / Either of the other two overrides
    func testStateDirectoryIsAcceptedBesideATestOverride() throws {
        for other in [["AKASHIC_S2_BASE_URL": "http://127.0.0.1:9"], ["AKASHIC_S2_KEYCHAIN_SERVICE": "akashic-test-x"]] {
            let env = home.merging(["AKASHIC_S2_STATE_DIR": "/tmp/s2-state"]) { $1 }.merging(other) { $1 }
            XCTAssertEqual(try S2Settings.resolve(environment: env).stateDirectory.path, "/tmp/s2-state", "\(other)")
        }
    }

    // MARK: 2 — batch 只送認得的格式

    /// spectra-scenario: s2-interface-bounds / A line in no accepted form is refused / Secrets and other text in the ids file
    func testBatchRefusesAnythingOutsideTheAcceptedForms() async throws {
        StubURLProtocol.install { _ in .init(status: 200, headers: [:], body: Data("[]".utf8)) }
        let sha = String(repeating: "a", count: 40)
        for bad in ["API_KEY=SECRET-VALUE", "https://user:SECRET-VALUE@example.org/x", "https://example.org/x",
                    "URL:https://user:SECRET-VALUE@example.org/x", "URL:https://user@example.org/x",
                    "URL:https://user%3ASECRET-VALUE%40example.org/x", "ARXIV:SECRET-VALUE x", "ACL:SECRET-VALUE\u{1B}[31m",
                    "ARXIV:" + String(repeating: "1", count: 507),
                    "URL:ftp://example.org/x", "URL:SECRET-VALUE", "URL:https://", "URL:",
                    "SECRET-VALUE", "TOKEN:SECRET-VALUE", "DOI:", "DOI:SECRET-VALUE", "10.SECRET-VALUE", "10./x", "10.1/",
                    "CorpusId:SECRET-VALUE", "PMID:SECRET-VALUE", "MAG:12a", "PMCID:SECRET-VALUE",
                    String(sha.dropLast()), sha + "a", String(repeating: "g", count: 40), "649def34"] {
            do {
                _ = try await endpoints().batch(ids: ["DOI:10.1/ok", bad], fields: [])
                XCTFail("應該拒絕：\(bad)")
            } catch {
                XCTAssertEqual(error as? S2ArgumentError, .malformedIdentifier(endpoint: "batch", position: 2), bad)
                let text = displaySafeErrorText(error)
                XCTAssertTrue(text.contains("第 2 個"), text)
                XCTAssertFalse(text.contains("SECRET-VALUE"), text)
                XCTAssertTrue(text.contains("CorpusId:"), text)
            }
        }
        XCTAssertEqual(StubURLProtocol.requests.count, 0)
    }

    /// spectra-scenario: s2-interface-bounds / Every documented form is sent / The accepted forms
    func testBatchAcceptsEveryDocumentedForm() async throws {
        StubURLProtocol.install { _ in .init(status: 200, headers: [:], body: Data("[]".utf8)) }
        let ids = ["649def34f8be52c8b66281af98ae884c09aef38b", "649DEF34F8BE52C8B66281AF98AE884C09AEF38B",
                   "CorpusId:215416146", "corpusid:215416146", "CorpusID:1",
                   "DOI:10.18653/v1/N18-3011", "doi:10.1002/(SICI)1097-0258(19980815/30)17:15/16<1661::AID-SIM968>3.0.CO;2-2",
                   "10.1/x", "ARXIV:2106.15928", "arXiv:math/0211159v1", "MAG:112218234", "ACL:W12-3903",
                   "PMID:19872477", "PMCID:2323736", "PMCID:PMC2323736",
                   "URL:https://arxiv.org/abs/2106.15928v1", "url:http://www.aclweb.org/anthology/N18-3011"]
        let r = try await endpoints().batch(ids: ids, fields: [])
        XCTAssertEqual(StubURLProtocol.requests.count, 1)
        XCTAssertEqual(r.request["ids"], .array(ids.map { .string($0 == "10.1/x" ? "DOI:10.1/x" : $0) }))
    }

    // MARK: 3 — 排在封鎖後面的時段留著

    /// spectra-scenario: s2-interface-bounds / Callers behind a back-off keep their slots / Three callers behind a 60-second back-off
    func testSlotsBehindABackOffAreKept() throws {
        let throttle = FakeClock(t0).throttle(dir)
        try throttle.backOff(until: t0.addingTimeInterval(60))
        let slots = try (0..<3).map { _ in try throttle.reserveSlot().timeIntervalSince(t0) }
        for (slot, expected) in zip(slots, [60, 61.05, 62.10]) { XCTAssertEqual(slot, expected, accuracy: 1e-6) }
    }

    /// spectra-scenario: s2-interface-bounds / Callers behind a back-off keep their slots / A queued caller sleeps instead of polling
    func testAQueuedCallerSleepsInsteadOfPolling() async throws {
        let clock = FakeClock(t0)
        let throttle = clock.throttle(dir)
        try throttle.backOff(until: t0.addingTimeInterval(60))
        _ = try throttle.reserveSlot()              // 別的呼叫者排在封鎖結束那一刻
        try await throttle.acquire()
        XCTAssertEqual(clock.slept.count, 1, "\(clock.slept)")
        XCTAssertEqual(clock.now.timeIntervalSince(t0), 61.05, accuracy: 1e-6)
    }

    /// spectra-scenario: s2-interface-bounds / A stale slot is reset to the end of the back-off / A corrupt slot behind a 10-second back-off
    func testAStaleSlotBehindABackOffIsResetToItsEnd() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let t = t0.timeIntervalSince1970
        try Data("{\"nextAllowedAt\":\(t + 5000),\"blockedUntil\":\(t + 10)}".utf8)
            .write(to: dir.appendingPathComponent(S2FileThrottle.fileName))
        let throttle = FakeClock(t0).throttle(dir)
        XCTAssertEqual(try throttle.reserveSlot().timeIntervalSince(t0), 10, accuracy: 1e-6)
        XCTAssertEqual(try throttle.reserveSlot().timeIntervalSince(t0), 11.05, accuracy: 1e-6)
    }

    // MARK: 4 — 只有呼叫端的 limit 會截斷

    /// S2 每一頁都多給 `extra` 筆、共 `count` 筆。`next` 照 S2 的習慣是 offset 加回傳筆數；`nextIgnoresExtra` 時只加要的筆數。
    private func installOverDelivering(count: Int, extra: Int, nextIgnoresExtra: Bool = false) {
        StubURLProtocol.install { request in
            let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            func int(_ n: String) -> Int? { items.first { $0.name == n }?.value.flatMap(Int.init) }
            guard let offset = int("offset"), let limit = int("limit") else {
                return .init(status: 200, headers: [:], body: Data("{\"referenceCount\":\(count)}".utf8))
            }
            let end = min(count, offset + limit + extra)
            var page: [String: Any] = ["offset": offset, "data": (offset..<max(offset, end)).map { ["i": $0] }]
            if end < count { page["next"] = nextIgnoresExtra ? offset + limit : end }
            return .init(status: 200, headers: [:], body: try! JSONSerialization.data(withJSONObject: page))
        }
    }
    private func indices(_ r: S2Result) -> [Int] { r.data.arrayValue?.compactMap { $0["i"]?.intValue } ?? [] }

    /// spectra-scenario: s2-interface-bounds / Without a limit every returned record is kept / A page with more records than asked for
    func testWithoutALimitAnOverfullPageIsKept() async throws {
        for ignoresExtra in [false, true] {
            installOverDelivering(count: 2300, extra: 5, nextIgnoresExtra: ignoresExtra)
            let r = try await endpoints().references(id: "DOI:10.1/x", fields: [], limit: nil, offset: 0)
            XCTAssertEqual(indices(r), Array(0..<2300), "next 不含多給的：\(ignoresExtra)")
            XCTAssertEqual(r.hasMore, false)
        }
    }

    /// spectra-scenario: s2-interface-bounds / A limit is the only cut / A limit of 1500 over overfull pages
    func testALimitIsTheOnlyCut() async throws {
        installOverDelivering(count: 2300, extra: 5)
        let r = try await endpoints().references(id: "DOI:10.1/x", fields: [], limit: 1500, offset: 0)
        XCTAssertEqual(indices(r), Array(0..<1500))
        XCTAssertEqual(r.hasMore, true)
    }

    /// `next` 是 S2 給的整數：接近 `Int.max` 時不得因為加法溢位而停掉整個程式。
    func testANextNearTheIntegerLimitDoesNotTrap() async throws {
        StubURLProtocol.install { req in
            let first = req.url!.absoluteString.contains("offset=0")
            let body = first ? #"{"data":[{"i":0}],"next":9223372036854775806}"#
                : #"{"data":[{"i":1},{"i":2}],"next":9223372036854775807}"#
            return .init(status: 200, headers: [:], body: Data((req.url!.path.hasSuffix("/references") ? body : "{}").utf8))
        }
        let r = try await endpoints().references(id: "DOI:10.1/x", fields: [], limit: 3, offset: 0)
        XCTAssertEqual(indices(r), [0, 1, 2])
    }

    // MARK: 5 — 人可讀的 status 不把「不確定」說成「是」

    /// spectra-scenario: s2-interface-bounds / An unanswered keychain is not shown as present / The four states of the status line
    func testTheStatusLineSaysWhatTheKeychainAnswered() {
        XCTAssertEqual(S2Output.presenceText(S2KeyProbe(present: true, readable: true)), "是")
        XCTAssertEqual(S2Output.presenceText(S2KeyProbe(present: false, readable: false)), "否")
        let unsure = S2Output.presenceText(S2KeyProbe(present: true, readable: false))
        XCTAssertTrue(unsure.hasPrefix("不確定"), unsure)
        XCTAssertTrue(unsure.contains("沒有回答「找不到」"), unsure)
        XCTAssertTrue(S2Output.presenceText(nil).hasPrefix("未檢查"))
    }

    /// skill 靠 `--json` 的 `present` 選路：讀不到而 keychain 沒說找不到時仍是 true（主規格同一條 requirement）。
    func testTheStatusJSONKeepsPresentWhenTheKeyIsUnreadable() throws {
        let settings = try S2Settings.resolve(environment: ["AKASHIC_S2_KEYCHAIN_SERVICE": "akashic-test-x"])
        let text = S2Output.statusJSON(settings: settings, probe: S2KeyProbe(present: true, readable: false))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        let keychain = try XCTUnwrap(object["keychain"] as? [String: Any])
        XCTAssertEqual(keychain["present"] as? Bool, true)
        XCTAssertEqual(keychain["readable"] as? Bool, false)
    }
}
