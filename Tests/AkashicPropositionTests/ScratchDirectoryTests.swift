import Foundation
import XCTest

/// #947: tests must not put their scratch folders under a fixed `/tmp` path.
///
/// `/tmp` is shared by every account of a Mac. A fixed folder there is made by whichever account runs the test
/// first, with that account's permissions, and the next account cannot make its own folder inside it. The
/// per-account `FileManager.default.temporaryDirectory` (which follows `TMPDIR`) has no such owner.
///
/// This scans the sources of this test target for the two fixed folders the issue named. It does not catch a new
/// fixed path with another name; that would need a wider rule, which #947 did not ask for.
final class ScratchDirectoryTests: XCTestCase {
    private static let fixedScratchFolders = [
        "/tmp/akashic-214-red-classical",
        "/tmp/akashic-214-red-unicode",
    ]

    func testNoTestOfThisTargetUsesAFixedTmpScratchFolder() throws {
        let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "ScratchDirectoryTests.swift" }
        XCTAssertFalse(files.isEmpty, "no Swift source found next to \(#filePath)")
        var hits: [String] = []
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for folder in Self.fixedScratchFolders where text.contains(folder) {
                hits.append("\(file.lastPathComponent): \(folder)")
            }
        }
        XCTAssertEqual(hits, [], "a test makes its scratch folder under a fixed /tmp path (#947)")
    }
}
