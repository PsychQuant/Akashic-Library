import Foundation
import XCTest
import AkashicCore
import AkashicIndex
import AkashicQuery
import AkashicStoreIO
@testable import AkashicMCPKit

final class LibraryOperationTests: XCTestCase {
    private var root: URL!
    private var store: LibraryStore!
    private var service: AkashicService!
    private var first: Entry!
    private var second: Entry!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let environment = ["AKASHIC_HOME": root.appendingPathComponent("home").path]
        store = LibraryStore(root: root, environment: environment)
        try store.ensureLayout()
        service = AkashicService(root: root, environment: environment)
        first = Entry(id: UUID(), citekey: "a", type: .book, title: "First")
        second = Entry(id: UUID(), citekey: "b", type: .book, title: "Other")
        first.akashic.tags = ["kept"]
        first.akashic.status = "reading"
        first.akashic.relations.cites = ["b"]
        first.akashic.libraries = ["reading"]
        try store.writeEntry(first)
        try store.writeEntry(second)
        try store.writeLibrary(Library(key: "reading", name: "Reading", membership: .topic))
        try LibraryIndex(store: store).rebuild()
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    private func inode(_ url: URL) throws -> UInt64 {
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        return try XCTUnwrap(attrs[.systemFileNumber] as? NSNumber).uint64Value
    }

    private func json(_ text: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    func testIdenticalEditsPreserveBothFilesAndStillReturnCurrentValues() throws {
        let file = store.entityURL(id: first.id)
        let entryID = try inode(file), indexID = try inode(store.indexURL)
        let tag = try json(service.tag(citekey: "a", add: ["kept"], remove: ["missing"]))
        XCTAssertEqual(tag["tags"] as? [String], ["kept"])
        XCTAssertEqual(try inode(file), entryID)
        XCTAssertEqual(try inode(store.indexURL), indexID)
        _ = try service.setStatus(citekey: "a", status: "reading")
        XCTAssertEqual(try inode(file), entryID)
        XCTAssertEqual(try inode(store.indexURL), indexID)
        _ = try service.link(citekey: "a", kind: "cites", add: ["b"], remove: [])
        _ = try service.link(citekey: "a", kind: "related", add: [], remove: ["b"])
        XCTAssertEqual(try inode(file), entryID)
        XCTAssertEqual(try inode(store.indexURL), indexID)

        _ = try service.tag(citekey: "a", add: ["new"], remove: [])
        XCTAssertNotEqual(try inode(file), entryID)
        XCTAssertNotEqual(try inode(store.indexURL), indexID)
        XCTAssertTrue(try service.search(tag: "new").contains("First"))
    }

    func testMembershipReportsOnlyChangedEntriesAndReturnsUnchangedMemberships() throws {
        let file = store.entityURL(id: first.id)
        let entryID = try inode(file)
        let report = try service.setMembership(action: "add", key: "reading", citekeys: ["a", "b", "a"])
        XCTAssertEqual(report.written, ["b"])
        XCTAssertEqual(report.libraries, ["a": ["reading"], "b": ["reading"]])
        XCTAssertTrue(report.skipped.isEmpty)
        XCTAssertEqual(try inode(file), entryID)
        let indexID = try inode(store.indexURL)
        let response = try json(service.libraries(action: "add", key: "reading", name: nil,
                                                  description: nil, citekey: "a"))
        XCTAssertEqual(response["written"] as? Bool, false)
        XCTAssertEqual(response["libraries"] as? [String], ["reading"])
        let removed = try service.setMembership(action: "remove", key: "absent", citekeys: ["a", "b"])
        XCTAssertTrue(removed.written.isEmpty)
        XCTAssertEqual(try inode(store.indexURL), indexID)
        XCTAssertEqual(try inode(file), entryID)
        XCTAssertEqual(try store.load().entries.last?.akashic.libraries, ["reading"])
    }

    func testRepeatedPersonAndVenueEditsDoNotReplaceFiles() throws {
        _ = try service.addPerson(key: "ada", names: ["Ada Example"], orcid: nil, openalex: nil)
        _ = try service.addVenue(key: "journal", names: ["Test Journal"], type: "periodical", note: nil)
        _ = try service.updatePerson(key: "ada", fields: ["note": "existing"], dryRun: false)
        let loaded = try store.load()
        let person = store.entityURL(id: try XCTUnwrap(loaded.people.first).id)
        let venue = store.entityURL(id: try XCTUnwrap(loaded.venues.first).id)
        let oldPerson = try inode(person), oldVenue = try inode(venue), index = try inode(store.indexURL)
        _ = try service.updatePerson(key: "ada", fields: ["note": "existing"], dryRun: false)
        XCTAssertEqual(try inode(store.indexURL), index)
        XCTAssertEqual(try inode(person), oldPerson)
        _ = try service.updateVenue(key: "journal", addNames: ["Test Journal"], note: nil, type: nil)
        XCTAssertEqual(try inode(store.indexURL), index)
        XCTAssertEqual(try inode(venue), oldVenue)
    }

    func testNoChangeStillRestoresMissingAndStaleIndexesWithoutRewritingRecord() throws {
        let file = store.entityURL(id: first.id)
        let entryID = try inode(file)
        try FileManager.default.removeItem(at: store.indexURL)
        _ = try service.setStatus(citekey: "a", status: "reading")
        XCTAssertEqual(try inode(file), entryID)
        let indexID = try inode(store.indexURL)
        try FileManager.default.setAttributes([.modificationDate: Date.distantFuture], ofItemAtPath: store.indexURL.path)
        second.akashic.tags = ["external"]
        try store.writeEntry(second)
        _ = try service.tag(citekey: "a", add: ["kept"], remove: [])
        XCTAssertEqual(try inode(file), entryID)
        XCTAssertNotEqual(try inode(store.indexURL), indexID)
        var filter = QueryFilter()
        filter.tag = "external"
        XCTAssertEqual(try QueryEngine(indexPath: store.indexURL).find(filter).map(\.citekey), ["b"])
    }

    func testLookupRefreshesReverseEdgesEvenWhenIndexTimestampIsLater() throws {
        try FileManager.default.setAttributes([.modificationDate: Date.distantFuture], ofItemAtPath: store.indexURL.path)
        second.akashic.relations.cites = ["a"]
        try store.writeEntry(second)
        let payload = try json(service.getEntry(citekey: "a"))
        XCTAssertEqual(payload["citedBy"] as? [String], ["b"])
        try FileManager.default.removeItem(at: store.entityURL(id: second.id))
        XCTAssertNil(try json(service.getEntry(citekey: "a"))["citedBy"])
    }

    func testRepeatedEditsCannotUseAnOldIndexToHideDuplicateRecords() throws {
        var duplicate = Entry(id: UUID(), citekey: "a", type: .book, title: "Second A")
        duplicate.akashic.tags = ["kept"]
        try store.writeEntry(duplicate)
        let prior = try inode(store.indexURL)
        XCTAssertThrowsError(try service.tag(citekey: "a", add: ["kept"], remove: [])) {
            guard case ServiceError.invalid = $0 else { return XCTFail(String(describing: $0)) }
        }
        XCTAssertEqual(try inode(store.indexURL), prior)
    }

    func testMultipleValuesKeepOrderAndRemovalWinsForTagAndLink() throws {
        let response = try json(service.tag(citekey: "a", add: ["z", "kept", "new", "z", "a"],
                                            remove: ["kept", "new", "new"]))
        XCTAssertEqual(response["tags"] as? [String], ["z", "a"])
        let related = try json(service.link(citekey: "a", kind: "related",
                                            add: ["z", "b", "z", "last"], remove: ["b"]))
        XCTAssertEqual(related["related"] as? [String], ["z", "last"])
        XCTAssertEqual(related["cites"] as? [String], ["b"])
    }

    func testVenueListCountsDistinctWorksAndPreservesZeroWorks() throws {
        for key in ["journal", "unused"] {
            _ = try service.addVenue(key: key, names: [key], type: "periodical")
        }
        first.venues = [.key("journal"), .key("journal")]
        second.venues = [.key("journal")]
        try store.writeEntry(first)
        try store.writeEntry(second)
        let result = try json(service.venues())
        let rows = try XCTUnwrap(result["venues"] as? [[String: Any]])
        XCTAssertEqual(rows.compactMap { $0["key"] as? String }, ["journal", "unused"])
        XCTAssertEqual(rows.compactMap { $0["workCount"] as? Int }, [2, 0])
    }

    func testSingleLookupReportsAQuarantinedRecordWithoutReusingTheOldResult() throws {
        XCTAssertEqual(try json(service.getEntry(citekey: "b"))["title"] as? String, "Other")
        try Data("bad: [".utf8).write(to: store.entityURL(id: second.id), options: .atomic)
        XCTAssertThrowsError(try service.getEntry(citekey: "b")) {
            guard case ServiceError.undeterminable = $0 else { return XCTFail(String(describing: $0)) }
        }
        XCTAssertEqual(try json(service.getEntry(citekey: "a"))["title"] as? String, "First")
        try FileManager.default.removeItem(at: store.entityURL(id: second.id))
        XCTAssertThrowsError(try service.getEntry(citekey: "b")) {
            guard case ServiceError.notFound = $0 else { return XCTFail(String(describing: $0)) }
        }
    }

    // spectra-scenario: library-index / The key is not found / absent key with and without a quarantined file
    func testAbsentKeyIsOnlyReportedAsAbsentWithoutQuarantinedFiles() throws {
        XCTAssertThrowsError(try service.getEntry(citekey: "nobody2020x")) {
            guard case ServiceError.notFound = $0 else { return XCTFail(String(describing: $0)) }
        }
        try Data("bad: [".utf8).write(to: store.entityURL(id: UUID()))
        XCTAssertThrowsError(try service.getEntry(citekey: "nobody2020x")) {
            guard case ServiceError.undeterminable(let what) = $0 else { return XCTFail(String(describing: $0)) }
            XCTAssertTrue(what.contains("1 "), what)
        }
    }
}
