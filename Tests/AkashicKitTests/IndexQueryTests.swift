import XCTest
@testable import AkashicCore
@testable import AkashicStoreIO
@testable import AkashicIndex
@testable import AkashicQuery
@testable import AkashicSQLite

/// Index/Query/Graph 共用 fixture：5 entries + 2 people，涵蓋
/// key/literal 作者、同期刊、cites/related、orphan。
enum QueryFixture {
    static func populate(_ store: LibraryStore) throws {
        var e1 = Entry(id: UUID(), citekey: "cheng2025identifiability", type: .periodicalArticle,
                       title: "Identifiability of polychoric models",
                       authors: [.key("cheng-che"), .literal("Hau-Hung Yang")], date: "2025-04-01")
        e1.fields["journaltitle"] = "Psychometrika"
        e1.akashic.tags = ["identifiability"]
        e1.akashic.relations.cites = ["olsson1979maximum"]
        e1.akashic.relations.related = ["foldnes2019bivariate"]
        try store.writeEntry(e1)

        var e2 = Entry(id: UUID(), citekey: "olsson1979maximum", type: .periodicalArticle,
                       title: "Maximum likelihood estimation of the polychoric correlation",
                       authors: [.literal("Ulf Olsson")], date: "1979")
        e2.fields["journaltitle"] = "Psychometrika"
        try store.writeEntry(e2)

        var e3 = Entry(id: UUID(), citekey: "foldnes2019bivariate", type: .periodicalArticle,
                       title: "On the bivariate normality assumption",
                       authors: [.literal("Njål Foldnes")], date: "2019")
        e3.fields["journaltitle"] = "Structural Equation Modeling"
        try store.writeEntry(e3)

        let e4 = Entry(id: UUID(), citekey: "chen2004matrix", type: .book,
                       title: "Matrix Visualization", authors: [.key("chen-chun-houh")], date: "2004")
        try store.writeEntry(e4)

        let e5 = Entry(id: UUID(), citekey: "chen2010gap", type: .periodicalArticle,
                       title: "Generalized association plots", authors: [.key("chen-chun-houh")], date: "2010")
        try store.writeEntry(e5)

        try store.writePerson(Person(key: "cheng-che", names: ["Che Cheng", "鄭澈"]))
        try store.writePerson(Person(key: "chen-chun-houh", names: ["Chun-Houh Chen", "陳君厚"]))
    }
}

final class IndexQueryTests: XCTestCase {
    var root: URL!
    var store: LibraryStore!
    var engine: QueryEngine!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("akashic-index-\(UUID().uuidString)")
        store = LibraryStore(root: root)
        try store.ensureLayout()
        try QueryFixture.populate(store)
        let stats = try LibraryIndex(store: store).rebuild()
        XCTAssertEqual(stats.entries, 5)
        XCTAssertEqual(stats.people, 2)
        XCTAssertEqual(stats.relations, 2)
        engine = try QueryEngine(indexPath: store.indexURL)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func citekeys(_ result: [EntrySummary]) -> [String] { result.map(\.citekey) }

    func testIndexedReadDecodesOnlyTheSelectedFileAndPreservesNormalizedFields() throws {
        let entry = try LibraryIndex(store: store).withEntry(citekey: "cheng2025identifiability") {
            try XCTUnwrap($0.record)
        }
        let single = try store.readIndexedRecord(id: entry.id, kind: .work, key: entry.citekey)
        XCTAssertEqual(single.entries, [entry])
        XCTAssertTrue(single.people.isEmpty)
        XCTAssertTrue(single.quarantined.isEmpty)
        XCTAssertEqual(entry.fields["journaltitle"], "Psychometrika")
        XCTAssertEqual(entry.akashic.tags, ["identifiability"])
        XCTAssertEqual(try LibraryIndex(store: store).withPerson(key: "cheng-che") { $0.record?.names.all.first }, "Che Cheng")
        XCTAssertNil(try LibraryIndex(store: store).ensureFresh())
    }

    func testRecordAndReverseLookupStayOnOneGenerationAcrossAtomicIndexReplacement() throws {
        try checkLookupDuringReplacement()
    }

    func testLookupThatHadToRebuildAlsoRetriesWhenReplaced() throws {
        try FileManager.default.removeItem(at: store.indexURL)
        try checkLookupDuringReplacement()
    }

    private func checkLookupDuringReplacement() throws {
        let index = LibraryIndex(store: store)
        let key = "olsson1979maximum"
        var first: (String, [String])?
        var calls = 0
        let second = try index.withEntry(citekey: key) { lookup -> (String, [String]) in
            let reader = try QueryEngine(lookup: lookup)
            var target = try XCTUnwrap(lookup.record)
            let title = target.title
            calls += 1
            if calls == 1 {
                first = (title, try reader.citedBy(key).map(\.citekey))
                // 另一個寫入者在讀書目與反向查詢之間同時改了兩者，並換掉整份索引。
                var edit = try XCTUnwrap(try store.load().entries.first { $0.citekey == "cheng2025identifiability" })
                edit.akashic.relations.cites.removeAll()
                target.title = "Changed at handoff"
                try store.writeEntry(edit)
                try store.writeEntry(target)
                try index.rebuild()
            }
            return (title, try reader.citedBy(key).map(\.citekey))
        }
        XCTAssertEqual(first?.0, "Maximum likelihood estimation of the polychoric correlation")
        XCTAssertEqual(first?.1, ["cheng2025identifiability"])
        XCTAssertEqual(calls, 2)
        XCTAssertEqual(second.0, "Changed at handoff")
        XCTAssertEqual(second.1, [])
    }

    func testContinuousIndexReplacementStopsWithoutReturningMixedData() throws {
        let index = LibraryIndex(store: store)
        var calls = 0
        XCTAssertThrowsError(try index.withEntry(citekey: "olsson1979maximum") { lookup in
            calls += 1
            try index.rebuild()
            return lookup.record
        }) {
            XCTAssertEqual($0 as? IndexError, .changedDuringRead)
        }
        XCTAssertEqual(calls, 2)
    }

    func testReusingAReadNeverPublishesOldOrForeignRecords() throws {
        let index = LibraryIndex(store: store)
        let old = try index.readRecords()
        try store.writeEntry(Entry(id: UUID(), citekey: "later", type: .book, title: "Later"))
        XCTAssertEqual(try index.ensureFresh(reusing: old)?.entries, 6)
        XCTAssertEqual(try QueryEngine(indexPath: store.indexURL).find(QueryFilter()).count, 6)
        let other = LibraryStore(root: root.appendingPathComponent("second"))
        try other.ensureLayout()
        let otherIndex = LibraryIndex(store: other)
        XCTAssertEqual(try otherIndex.ensureFresh(reusing: old)?.entries, 0)
        XCTAssertTrue(try QueryEngine(indexPath: other.indexURL).find(QueryFilter()).isEmpty)
    }

    func testSingleFileCheckDeclinesStaleAndShadowedWorkEvenAfterReindex() throws {
        let index = LibraryIndex(store: store)
        let key = "olsson1979maximum"
        let item = try XCTUnwrap(index.currentUniqueEntry(citekey: key))
        try FileManager.default.createDirectory(at: store.entriesDir, withIntermediateDirectories: true)
        try EntryYAML.encode(item).write(to: store.entryURL(citekey: key), atomically: true, encoding: .utf8)
        XCTAssertNil(index.currentUniqueEntry(citekey: key))
        try index.rebuild()
        XCTAssertNil(index.currentUniqueEntry(citekey: key))
        XCTAssertEqual(try index.withEntry(citekey: key) { $0.record?.id }, item.id)
    }

    func testIndexedLookupsRespectAChangedMarkerAndQuarantineInTheLibraryDirectory() throws {
        let index = LibraryIndex(store: store)
        let bad = store.libraryURL(key: "unreadable")
        try Data("malformed: [".utf8).write(to: bad)
        XCTAssertEqual(try index.withEntry(citekey: "absent") { $0.quarantinedCount }, 1)
        try FileManager.default.removeItem(at: bad)
        XCTAssertEqual(try index.withEntry(citekey: "absent") { $0.quarantinedCount }, 0)
        try Data("format: 9999\n".utf8).write(to: StoreVersion.url(in: root), options: .atomic)
        XCTAssertThrowsError(try index.withEntry(citekey: "olsson1979maximum") { $0.record })
    }

    /// 兩筆作品共用 citekey 時索引建不起來。找不到的鍵不必用到索引，仍要答得出來；用得到索引的才擲錯。
    // spectra-scenario: library-index / The index cannot be rebuilt / two works share a citekey
    func testAMissingKeyIsAnsweredWhenTheIndexCannotBeBuilt() throws {
        let index = LibraryIndex(store: store)
        let key = "olsson1979maximum"
        let twin = Entry(id: UUID(), citekey: key, type: .book, title: "Twin")
        try EntryYAML.encode(twin).write(to: store.entityURL(id: twin.id), atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try index.rebuild())
        for work in [try index.withEntry(citekey: "nobody2020x") { ($0.record == nil, $0.quarantinedCount) },
                     try index.withVenue(key: "nobody2020x") { ($0.record == nil, $0.quarantinedCount) }] {
            XCTAssertTrue(work.0)
            XCTAssertEqual(work.1, 0)
        }
        try Data("malformed: [".utf8).write(to: store.libraryURL(key: "unreadable"))
        XCTAssertEqual(try index.withEntry(citekey: "nobody2020x") { $0.quarantinedCount }, 1)
        XCTAssertThrowsError(try index.withEntry(citekey: key) { try QueryEngine(lookup: $0) })
        // 不是文獻庫的目錄讀出零筆，不能當成「找不到」。
        try FileManager.default.removeItem(at: store.entitiesDir)
        try? FileManager.default.removeItem(at: store.entriesDir)
        XCTAssertThrowsError(try index.withEntry(citekey: "nobody2020x") { $0.quarantinedCount })
    }

    func testBatchSummariesKeepEachAuthorOrderAndDoNotDropAuthorlessEntries() throws {
        for i in 0..<513 {
            let item = Entry(id: UUID(), citekey: "batch\(i)", type: .book, title: "Test",
                             authors: i == 512 ? [] : [.literal("Last \(i)"), .key("cheng-che"), .literal("First \(i)")])
            try store.writeEntry(item)
        }
        let index = LibraryIndex(store: store)
        try index.rebuild()
        let hits = try QueryEngine(indexPath: store.indexURL).find(QueryFilter()).filter { $0.citekey.hasPrefix("batch") }
        XCTAssertEqual(hits.count, 513)
        for row in hits {
            let i = String(row.citekey.dropFirst(5))
            XCTAssertEqual(row.authors, i == "512" ? [] : ["Last \(i)", "cheng-che", "First \(i)"])
        }
    }

    func testVerdictEvidenceBatchesDistinctWorksAndKeepsAuthorsSeparateFromVenues() throws {
        var item = Entry(id: UUID(), citekey: "evidence", type: .book, title: "Test",
                         authors: [.literal("Cafe\u{301}"), .key("cheng-che"), .literal("Quinn")])
        item.venues = [.literal("Review"), .key("journal")]
        try store.writeEntry(item)
        try LibraryIndex(store: store).rebuild()
        let query = try QueryEngine(indexPath: store.indexURL)
        var keys = Set((0..<805).map { "absent\($0)" })
        keys.insert("evidence")
        keys.insert("chen2010gap")
        keys.insert("missing' OR 1=1 --")
        let authors = try query.workLiterals(for: keys, field: .author)
        XCTAssertEqual(authors, ["evidence": Set(["Café", "Quinn"])])
        XCTAssertEqual(try query.workLiterals(for: keys, field: .venue), ["evidence": Set(["Review"])])
        XCTAssertTrue(try query.workLiterals(for: [], field: .venue).isEmpty)
    }

    func testFindByAuthorKey() throws {
        var filter = QueryFilter()
        filter.author = "cheng-che"
        XCTAssertEqual(citekeys(try engine.find(filter)), ["cheng2025identifiability"])
    }

    func testFindByAuthorLiteralSubstring() throws {
        var filter = QueryFilter()
        filter.author = "olsson"
        XCTAssertEqual(citekeys(try engine.find(filter)), ["olsson1979maximum"])
    }

    func testFindByJournal() throws {
        var filter = QueryFilter()
        filter.journal = "psychometrika"
        XCTAssertEqual(citekeys(try engine.find(filter)),
                       ["cheng2025identifiability", "olsson1979maximum"])
    }

    func testFindByYearRange() throws {
        var filter = QueryFilter()
        filter.yearFrom = 2000
        filter.yearTo = 2019
        XCTAssertEqual(citekeys(try engine.find(filter)),
                       ["chen2004matrix", "chen2010gap", "foldnes2019bivariate"])
    }

    func testFindByTagAndType() throws {
        var byTag = QueryFilter()
        byTag.tag = "identifiability"
        XCTAssertEqual(citekeys(try engine.find(byTag)), ["cheng2025identifiability"])
        var byType = QueryFilter()
        byType.type = "book"
        XCTAssertEqual(citekeys(try engine.find(byType)), ["chen2004matrix"])
    }

    func testSameJournalExcludesSelf() throws {
        XCTAssertEqual(citekeys(try engine.sameJournal(as: "cheng2025identifiability")),
                       ["olsson1979maximum"])
    }

    func testSameAuthorViaPersonKey() throws {
        XCTAssertEqual(citekeys(try engine.sameAuthor(as: "chen2004matrix")), ["chen2010gap"])
    }

    func testCitesAndCitedBy() throws {
        XCTAssertEqual(citekeys(try engine.cites(of: "cheng2025identifiability")),
                       ["olsson1979maximum"])
        XCTAssertEqual(citekeys(try engine.citedBy("olsson1979maximum")),
                       ["cheng2025identifiability"])
    }

    func testRelatedIsBidirectional() throws {
        XCTAssertEqual(citekeys(try engine.related(to: "cheng2025identifiability")),
                       ["foldnes2019bivariate"])
        XCTAssertEqual(citekeys(try engine.related(to: "foldnes2019bivariate")),
                       ["cheng2025identifiability"])
    }

    func testRebuildIsIdempotent() throws {
        let stats = try LibraryIndex(store: store).rebuild()
        XCTAssertEqual(stats.entries, 5)
        let again = try QueryEngine(indexPath: store.indexURL)
        var filter = QueryFilter()
        filter.journal = "psychometrika"
        XCTAssertEqual(try again.find(filter).count, 2)
    }
}

extension IndexQueryTests {
    func testSameAuthorLiteralIsCaseInsensitive() throws {
        var e6 = Entry(id: UUID(), citekey: "olsson1985more", type: .periodicalArticle,
                       title: "More on polychorics", authors: [.literal("ULF OLSSON")], date: "1985")
        e6.fields["journaltitle"] = "Applied Psych Measurement"
        try store.writeEntry(e6)
        _ = try LibraryIndex(store: store).rebuild()
        let engine2 = try QueryEngine(indexPath: store.indexURL)
        XCTAssertEqual(engine2.citekeysOf(try engine2.sameAuthor(as: "olsson1979maximum")),
                       ["olsson1985more"])
    }

    func testAuthorFilterEscapesLikeWildcards() throws {
        var filter = QueryFilter()
        filter.author = "u_f"
        // 未 escape 時 `_` 是萬用字元會誤中 "Ulf Olsson"；escape 後應為空
        XCTAssertTrue(try engine.find(filter).isEmpty)
    }
}

extension QueryEngine {
    func citekeysOf(_ result: [EntrySummary]) -> [String] { result.map(\.citekey) }
}

/// #13 多 library：index 的 entry_libraries 表 + query 的 library 篩選。
final class LibraryQueryTests: XCTestCase {
    var root: URL!
    var store: LibraryStore!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("akashic-libquery-\(UUID().uuidString)")
        store = LibraryStore(root: root)
        try store.ensureLayout()
        try store.writeLibrary(Library(key: "sinica", name: "中研院"))
        try store.writeLibrary(Library(key: "psychology", name: "心理學"))
        var e1 = Entry(id: UUID(), citekey: "cheng2025identifiability", type: .periodicalArticle,
                       title: "Identifiability", date: "2025")
        e1.akashic.libraries = ["sinica"]
        e1.akashic.tags = ["identifiability"]
        try store.writeEntry(e1)
        var e2 = Entry(id: UUID(), citekey: "chen2004matrix", type: .book,
                       title: "Matrix Visualization", date: "2004")
        e2.akashic.libraries = ["sinica", "psychology"]
        try store.writeEntry(e2)
        try store.writeEntry(Entry(id: UUID(), citekey: "olsson1979maximum", type: .periodicalArticle,
                                   title: "MLE", date: "1979"))
        _ = try LibraryIndex(store: store).rebuild()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func query() throws -> QueryEngine {
        try QueryEngine(indexPath: store.indexURL)
    }

    func testLibraryFilterReturnsMembersOnly() throws {
        var f = QueryFilter()
        f.library = "sinica"
        XCTAssertEqual(try query().find(f).map(\.citekey).sorted(),
                       ["chen2004matrix", "cheng2025identifiability"])
        f.library = "psychology"
        XCTAssertEqual(try query().find(f).map(\.citekey), ["chen2004matrix"])
    }

    func testLibraryFilterComposesWithOtherFilters() throws {
        var f = QueryFilter()
        f.library = "sinica"
        f.tag = "identifiability"
        XCTAssertEqual(try query().find(f).map(\.citekey), ["cheng2025identifiability"])
    }

    func testUnknownLibraryYieldsEmpty() throws {
        var f = QueryFilter()
        f.library = "ghost"
        XCTAssertTrue(try query().find(f).isEmpty, "未知 library＝空集合（無成員）")
    }

    func testNoLibraryFilterReturnsAll() throws {
        XCTAssertEqual(try query().find(QueryFilter()).count, 3, "未指定 library＝全集（零行為變化）")
    }
}

/// #13 verify fix round：index schema 版本——舊 index 撞新查詢不得炸 no such table。
final class IndexSchemaVersionTests: XCTestCase {
    func testStaleIndexIsDetectedAndRebuildRestoresQuery() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("akashic-schema-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LibraryStore(root: root)
        try store.ensureLayout()
        try store.writeLibrary(Library(key: "sinica", name: "中研院"))
        var e = Entry(id: UUID(), citekey: "cheng2025identifiability", type: .periodicalArticle, title: "T")
        e.akashic.libraries = ["sinica"]
        try store.writeEntry(e)
        _ = try LibraryIndex(store: store).rebuild()
        XCTAssertTrue(LibraryIndex.isCurrent(indexPath: store.indexURL, expectedRoot: root))

        // 模擬 v1.1 舊 index：砍掉新表 + 歸零版本
        let db = try SQLiteDB(path: store.indexURL.path, readOnly: false)
        try db.execute("DROP TABLE entry_libraries")
        try db.execute("PRAGMA user_version = 0")
        XCTAssertFalse(LibraryIndex.isCurrent(indexPath: store.indexURL, expectedRoot: root),
                       "舊 schema 必須被偵測為 stale")

        // ensureCurrent：stale → rebuild → 查詢可用
        _ = try LibraryIndex(store: store).ensureCurrent()
        var f = QueryFilter()
        f.library = "sinica"
        let hits = try QueryEngine(indexPath: store.indexURL).find(f)
        XCTAssertEqual(hits.map(\.citekey), ["cheng2025identifiability"])
    }
}

/// #14 人物檢索：person 聚合查詢（著作 + 合著者統計 + library 過濾疊加）。
final class PersonQueryTests: XCTestCase {
    var root: URL!
    var store: LibraryStore!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("akashic-person-\(UUID().uuidString)")
        store = LibraryStore(root: root)
        try store.ensureLayout()
        try QueryFixture.populate(store)   // 5 entries + 2 people（chen-chun-houh 有 2 篇）
        try store.writeLibrary(Library(key: "sinica", name: "中研院"))
        var e = try store.load().entries.first { $0.citekey == "chen2004matrix" }!
        e.akashic.libraries = ["sinica"]
        try store.writeEntry(e)
        _ = try LibraryIndex(store: store).rebuild()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testPersonPublicationsAndLibraryFilter() throws {
        let engine = try QueryEngine(indexPath: store.indexURL)
        let all = try engine.personPublications(key: "chen-chun-houh", library: nil)
        XCTAssertEqual(all.map(\.citekey).sorted(), ["chen2004matrix", "chen2010gap"])
        let scoped = try engine.personPublications(key: "chen-chun-houh", library: "sinica")
        XCTAssertEqual(scoped.map(\.citekey), ["chen2004matrix"], "library 過濾疊加")
        XCTAssertTrue(try engine.personPublications(key: "ghost-person", library: nil).isEmpty)
    }

    func testCoAuthorsAggregation() throws {
        let engine = try QueryEngine(indexPath: store.indexURL)
        // cheng-che 只有 e1（合著 literal "Hau-Hung Yang"）
        let co = try engine.coAuthors(of: "cheng-che")
        XCTAssertEqual(co.count, 1)
        XCTAssertEqual(co.first?.name, "Hau-Hung Yang")
        XCTAssertEqual(co.first?.count, 1)
        XCTAssertNil(co.first?.personKey, "literal 合著者無 person key")
        // chen-chun-houh 兩篇皆單獨掛名 → 無合著者
        XCTAssertTrue(try engine.coAuthors(of: "chen-chun-houh").isEmpty)
    }
}

/// #720：author 篩選也比對已歸戶作者的 person 名字。名字是虛構的。
extension IndexQueryTests {
    private func addFerrandEntries(names: PersonNames) throws -> QueryEngine {
        let literal = Entry(id: UUID(), citekey: "ferrand2001literal", type: .periodicalArticle,
                            title: "A literal-author paper", authors: [.literal("Ada Ferrand")], date: "2001")
        try store.writeEntry(literal)
        let resolved = Entry(id: UUID(), citekey: "ferrand2002resolved", type: .periodicalArticle,
                             title: "A resolved-author paper", authors: [.key("ferrand-ada")], date: "2002")
        try store.writeEntry(resolved)
        try store.writePerson(Person(key: "ferrand-ada", names: names))
        _ = try LibraryIndex(store: store).rebuild()
        return try QueryEngine(indexPath: store.indexURL)
    }

    // spec-example: author-search-filter / A surname returns the literal entry and the resolved entry
    func testAuthorSurnameReturnsLiteralAndResolvedEntries() throws {
        let engine2 = try addFerrandEntries(names: PersonNames(authorized: ["Ada Ferrand"]))
        var filter = QueryFilter()
        filter.author = "Ferrand"
        XCTAssertEqual(engine2.citekeysOf(try engine2.find(filter)),
                       ["ferrand2001literal", "ferrand2002resolved"])
    }

    // spec-example: author-search-filter / A variant name of the person matches
    func testAuthorVariantNameOfPersonMatches() throws {
        let engine2 = try addFerrandEntries(names: PersonNames(authorized: ["Ada Ferrand"], variant: ["Ada Ferrand-Lowe"]))
        var filter = QueryFilter()
        filter.author = "lowe"
        XCTAssertEqual(engine2.citekeysOf(try engine2.find(filter)), ["ferrand2002resolved"])
    }

    /// 一筆作者歸戶到 `key` 的條目，與那個 person（名字自訂、虛構）；重建 index。
    private func addResolved(citekey: String, key: String, names: PersonNames) throws -> QueryEngine {
        let entry = Entry(id: UUID(), citekey: citekey, type: .periodicalArticle,
                          title: "A resolved-author paper", authors: [.key(key)], date: "2003")
        try store.writeEntry(entry)
        try store.writePerson(Person(key: key, names: names))
        _ = try LibraryIndex(store: store).rebuild()
        return try QueryEngine(indexPath: store.indexURL)
    }

    private func found(_ engine: QueryEngine, _ value: String) throws -> [String] {
        var filter = QueryFilter()
        filter.author = value
        return engine.citekeysOf(try engine.find(filter))
    }

    // spec-example: author-search-filter / LIKE metacharacters in the value do not act as wildcards on names
    func testAuthorNameMatchEscapesLikeWildcards() throws {
        let engine2 = try addResolved(citekey: "cree2003resolved", key: "cree-ada",
                                      names: PersonNames(authorized: ["Ada Cree"]))
        XCTAssertTrue(try found(engine2, "cree").contains("cree2003resolved"), "前提：名字子字串查得到這一筆")
        // `_` 若是萬用字元，`c_e` 會中 "Cree" 的 "cre"
        XCTAssertFalse(try found(engine2, "c_e").contains("cree2003resolved"))
    }
}

extension IndexQueryTests {
    // spec-example: author-search-filter / A name containing a LIKE metacharacter is found by that text
    func testAuthorNameWithLikeMetacharacterIsFoundByThatText() throws {
        // 空格的名字屬於另一個人：`a_f` 若被當成萬用字元，會中 "Ada Ferrand" 的 "a F"
        _ = try addResolved(citekey: "ferrand2003plain", key: "ferrand-ada",
                            names: PersonNames(authorized: ["Ada Ferrand"]))
        let engine2 = try addResolved(citekey: "ferrand2004underscore", key: "ferrand-ada-u",
                                      names: PersonNames(variant: ["Ada_Ferrand"]))
        XCTAssertEqual(try found(engine2, "a_f"), ["ferrand2004underscore"])
    }

    // spec-example: author-search-filter / Percent and backslash in a name are found by that text
    func testAuthorNamePercentAndBackslashAreFoundByThatText() throws {
        _ = try addResolved(citekey: "ferrand2003plain", key: "ferrand-ada",
                            names: PersonNames(authorized: ["Ada Ferrand"]))
        _ = try addResolved(citekey: "ferrand2005percent", key: "ferrand-ada-p",
                            names: PersonNames(variant: ["Ada%Ferrand"]))
        let engine2 = try addResolved(citekey: "ferrand2006backslash", key: "ferrand-ada-b",
                                      names: PersonNames(variant: ["Ada\\Ferrand"]))
        XCTAssertEqual(try found(engine2, "a%f"), ["ferrand2005percent"])
        XCTAssertEqual(try found(engine2, "a\\f"), ["ferrand2006backslash"])
    }

    // spec-example: author-search-filter / A value spanning two names does not match
    func testAuthorValueSpanningTwoNamesDoesNotMatch() throws {
        let engine2 = try addResolved(citekey: "ferrand2002resolved", key: "ferrand-ada",
                                      names: PersonNames(authorized: ["Ada Ferrand"], variant: ["Ada Ferrand-Lowe"]))
        XCTAssertTrue(try found(engine2, "Ferrand").contains("ferrand2002resolved"), "前提：單一名字的子字串查得到")
        XCTAssertFalse(try found(engine2, "Ferrand\nAda").contains("ferrand2002resolved"))
    }

    // spec-example: author-search-filter / A value with a carriage return and line feed does not match across a CR LF seam
    func testAuthorCRLFValueDoesNotMatchAcrossCRLFSeam() throws {
        // 第一個名字以 CR 結尾，index 以 LF 接起後接縫是 CR LF。Swift 把 CR LF 當成一個 Character，
        // 所以這支分得出「看 UTF-8 的 LF」與「看 Character 的換行」兩種判斷（#720 verify 第 2 輪第 2 列）。
        let engine2 = try addResolved(citekey: "ferrand2008crlf", key: "ferrand-ada-cr",
                                      names: PersonNames(authorized: ["Ada Ferrand\r"], variant: ["Ada Lowe"]))
        XCTAssertTrue(try found(engine2, "Lowe").contains("ferrand2008crlf"), "前提：單一名字的子字串查得到")
        XCTAssertFalse(try found(engine2, "Ferrand\r\nAda").contains("ferrand2008crlf"))
    }

    // spec-example: author-search-filter / A value with a line feed still matches a literal author
    func testAuthorValueWithLineFeedStillMatchesLiteral() throws {
        let literal = Entry(id: UUID(), citekey: "ferrand2009literal", type: .periodicalArticle,
                            title: "A literal-author paper", authors: [.literal("Ada\nFerrand")], date: "2009")
        try store.writeEntry(literal)
        let engine2 = try addResolved(citekey: "ferrand2010resolved", key: "ferrand-ada-two",
                                      names: PersonNames(authorized: ["Ada"], variant: ["Ferrand"]))
        XCTAssertEqual(try found(engine2, "Ada\nFerrand"), ["ferrand2009literal"])
    }

    // spec-example: author-search-filter / A person without names is not matched through names
    func testAuthorPersonWithoutNamesIsNotMatchedThroughNames() throws {
        let engine2 = try addResolved(citekey: "nameless2007resolved", key: "nameless-person",
                                      names: PersonNames(authorized: [], variant: []))
        XCTAssertFalse(try found(engine2, "").contains("nameless2007resolved"))
    }
}
