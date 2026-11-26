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

  /// The sweep when Dart is ready: a file iOS has put in Inbox but not yet handed over (it is
  /// young) stays; one left long ago (a crash) goes.
  func testTheSweepAtLaunchKeepsAFileStillToBeHandedOver() throws {
    let fm = FileManager.default
    let inbox = BlessingInbox.inbox
    try fm.createDirectory(at: inbox, withIntermediateDirectories: true)
    // a copy keeps the original's date: an old modification date does not make it a leftover
    let fresh = inbox.appendingPathComponent("fresh.blessing")
    try Data("share9-fresh".utf8).write(to: fresh)
    try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -400 * 86400)], ofItemAtPath: fresh.path)
    let was = BlessingInbox.listening
    defer {
      BlessingInbox.listening = was
      try? fm.removeItem(at: inbox)
    }
    BlessingInbox.ready { _ in }
    XCTAssertTrue(fm.fileExists(atPath: fresh.path), "a file not yet handed over was swept away")
  }

  /// A copy left behind long ago (a crash) goes, and the folder with it.
  func testTheSweepRemovesACopyLeftLongAgo() throws {
    let fm = FileManager.default
    let inbox = BlessingInbox.inbox
    try fm.createDirectory(at: inbox, withIntermediateDirectories: true)
    try Data("share9-old".utf8).write(to: inbox.appendingPathComponent("old.blessing"))
    defer { try? fm.removeItem(at: inbox) }
    BlessingInbox.sweepInbox(now: Date(timeIntervalSinceNow: 2 * 3600))
    XCTAssertFalse(fm.fileExists(atPath: inbox.path), "a copy left behind should go, and the empty folder")
  }

  /// Cleaning up after a read removes the one file iOS put in Inbox: never a folder, never what a
  /// link points to, never a file elsewhere in the app.
  func testCleanupAfterAReadTouchesOnlyThatFile() throws {
    let fm = FileManager.default
    let inbox = BlessingInbox.inbox
    try fm.createDirectory(at: inbox, withIntermediateDirectories: true)
    let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("share9-probe", isDirectory: true)
    try fm.createDirectory(at: support, withIntermediateDirectories: true)
    defer {
      try? fm.removeItem(at: inbox)
      try? fm.removeItem(at: support)
    }
    // a folder named like a blessing, with something in it
    let folder = inbox.appendingPathComponent("folder.blessing", isDirectory: true)
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    let inside = folder.appendingPathComponent("inside.txt")
    try Data("x".utf8).write(to: inside)
    _ = BlessingInbox.read(folder)
    XCTAssertTrue(fm.fileExists(atPath: inside.path), "a folder handed over was removed with what is in it")
    // a link in Inbox to a file elsewhere in the app
    let target = support.appendingPathComponent("target.txt")
    try Data("keep".utf8).write(to: target)
    let link = inbox.appendingPathComponent("link.blessing")
    try fm.createSymbolicLink(at: link, withDestinationURL: target)
    _ = BlessingInbox.read(link)
    XCTAssertTrue(fm.fileExists(atPath: target.path), "the file a link points to was removed")
    XCTAssertNil(try? fm.destinationOfSymbolicLink(atPath: link.path), "the link itself should go")
    // a file in the app's own folders, outside Inbox
    let mine = support.appendingPathComponent("mine.blessing")
    try Data("mine".utf8).write(to: mine)
    _ = BlessingInbox.read(mine)
    XCTAssertTrue(fm.fileExists(atPath: mine.path), "a file of the app's own, outside Inbox, was removed")
  }

  /// A PDF that cannot be written: the path (which holds the title) reaches no log. The script
  /// that runs these tests searches the simulator's log for the probe word afterwards.
  func testAPdfThatCannotBeWrittenLogsNoPath() {
    let doc = SharedPdf(["fileName": "SHARE9PDFPROBE title.pdf", "title": "SHARE9PDFPROBE title", "date": "March 3, 2026", "paragraphs": ["Words."]])
    let url = URL(fileURLWithPath: "/nonexistent-share9/SHARE9PDFPROBE title, March 3, 2026.pdf")
    XCTAssertThrowsError(try doc.write(to: url))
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
