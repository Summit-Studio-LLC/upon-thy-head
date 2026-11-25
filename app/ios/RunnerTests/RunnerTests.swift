import Flutter
import UIKit
import XCTest

@testable import Runner

class RunnerTests: XCTestCase {

  /// Two files handed over together both sit in Documents/Inbox. Reading the first must remove
  /// only that file; wiping the folder here makes the second come back unreadable. The folder
  /// goes once, after the batch, which is what both scene handlers do.
  func testReadingOneInboxFileLeavesTheRestOfTheBatch() throws {
    let fm = FileManager.default
    let inbox = BlessingInbox.inbox
    try fm.createDirectory(at: inbox, withIntermediateDirectories: true)
    let aBytes = Data("share9-a".utf8)
    let bBytes = Data("share9-b-different".utf8)
    let a = inbox.appendingPathComponent("a.blessing")
    let b = inbox.appendingPathComponent("b.blessing")
    try aBytes.write(to: a)
    try bBytes.write(to: b)

    let first = BlessingInbox.read(a)
    XCTAssertEqual(blessingBytes(first), aBytes, "first file: \(first)")
    XCTAssertFalse(fm.fileExists(atPath: a.path), "the copy that was read should be gone")
    XCTAssertTrue(fm.fileExists(atPath: b.path), "reading the first file removed the rest of the inbox")

    let second = BlessingInbox.read(b)
    XCTAssertEqual(blessingBytes(second), bBytes, "second file was unreadable: \(second)")

    // a file iOS put there for a later handover keeps the folder, and the file
    let later = inbox.appendingPathComponent("later.blessing")
    try Data("share9-later".utf8).write(to: later)
    BlessingInbox.removeEmptyInbox()
    XCTAssertTrue(fm.fileExists(atPath: later.path), "a file still to be handed over was removed")
    XCTAssertEqual(blessingBytes(BlessingInbox.read(later)), Data("share9-later".utf8))
    BlessingInbox.removeEmptyInbox()
    XCTAssertFalse(fm.fileExists(atPath: inbox.path), "Documents/Inbox should be gone after the batch")
  }

  /// On its own, so a sandbox that refuses the write skips only this check.
  func testAFileOutsideTheAppIsLeftAlone() throws {
    try assertFileOutsideHomeIsLeftAlone()
  }

  private func blessingBytes(_ item: [String: Any]) -> Data? {
    (item["bytes"] as? FlutterStandardTypedData)?.data
  }

  /// A file opened in place, outside the app's home, must stay. NSTemporaryDirectory() is inside
  /// the home on the simulator, so this tries another path and skips the check when the sandbox
  /// will not allow a write there.
  private func assertFileOutsideHomeIsLeftAlone() throws {
    let fm = FileManager.default
    let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path
    let candidate = URL(fileURLWithPath: "/private/tmp/uth-share9-\(UUID().uuidString).blessing")
    let bytes = Data("share9-outside".utf8)
    do {
      try bytes.write(to: candidate)
    } catch {
      throw XCTSkip("outside-home check: /private/tmp is not writable (\(error))")
    }
    let resolved = candidate.resolvingSymlinksInPath()
    let path = resolved.path
    if path == home || path.hasPrefix(home + "/") {
      try? fm.removeItem(at: resolved)
      throw XCTSkip("outside-home check: \(path) resolves inside the app home")
    }
    defer { try? fm.removeItem(at: resolved) }
    _ = BlessingInbox.read(candidate)
    XCTAssertTrue(fm.fileExists(atPath: path), "a file outside the app home was removed")
  }

}
