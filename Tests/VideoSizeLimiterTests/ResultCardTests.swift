import AppKit
import XCTest
@testable import VideoSizeLimiter

final class ResultCardTests: XCTestCase {
    @MainActor
    func testDragCarriesTheFinishedFile() async throws {
        let video = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString) result #1.mp4")
        try Data().write(to: video)
        let view = FileDragView()
        view.url = video
        view.image = NSImage(size: NSSize(width: 208, height: 104))

        let item = try XCTUnwrap(view.draggingItem(at: NSPoint(x: 100, y: 50)))
        XCTAssertEqual(item.draggingFrame, NSRect(x: 48, y: 24, width: 104, height: 52))
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        XCTAssertTrue(board.writeObjects([try XCTUnwrap(item.item as? NSPasteboardWriting)]))
        XCTAssertEqual(VideoClipboard.fileURL(from: board)?.path, video.path)

        try FileManager.default.removeItem(at: video)
        XCTAssertNil(view.draggingItem(at: .zero))
    }

    @MainActor
    func testDragOnlyCopiesToOtherApps() async {
        XCTAssertEqual(FileDragView.operations(for: .outsideApplication), .copy)
        XCTAssertEqual(FileDragView.operations(for: .withinApplication), [])
    }
}
