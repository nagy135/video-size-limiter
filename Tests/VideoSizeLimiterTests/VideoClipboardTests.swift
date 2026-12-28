import AppKit
import XCTest
@testable import VideoSizeLimiter

final class VideoClipboardTests: XCTestCase {
    private var board: NSPasteboard!
    private var directory: URL!
    private var video: URL!

    override func setUpWithError() throws {
        board = NSPasteboard.withUniqueName()
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        video = directory.appendingPathComponent("Viktor's video #1.MOV")
        try Data().write(to: video)
    }

    override func tearDownWithError() throws {
        board.releaseGlobally()
        try FileManager.default.removeItem(at: directory)
    }

    private func copyText(_ text: String) {
        board.clearContents()
        XCTAssertTrue(board.setString(text, forType: .string))
    }

    @MainActor
    func testFinderCopyAndDismissalUntilCopiedAgain() async throws {
        let model = AppModel()
        XCTAssertTrue(board.writeObjects([video as NSURL]))
        model.refreshSuggestion(from: board)
        XCTAssertEqual(model.suggestion?.path, video.path)
        XCTAssertNil(model.source)
        XCTAssertEqual(model.stage, .intake)
        model.dismissSuggestion()
        model.refreshSuggestion(from: board)
        XCTAssertNil(model.suggestion)
        XCTAssertEqual(board.string(forType: .fileURL), video.absoluteString)

        copyText(video.path)
        model.refreshSuggestion(from: board)
        XCTAssertEqual(model.suggestion?.path, video.path)
        try FileManager.default.removeItem(at: video)
        model.refreshSuggestion(from: board)
        XCTAssertNil(model.suggestion)
    }

    @MainActor
    func testTextPathsAndFileURLs() async {
        let model = AppModel()
        for text in [video.path, "  " + video.absoluteString + "\n"] {
            copyText(text)
            model.refreshSuggestion(from: board)
            XCTAssertEqual(model.suggestion?.path, video.path)
        }
        copyText("~/Movies/A video.mp4")
        XCTAssertEqual(VideoClipboard.fileURL(from: board)?.path, NSHomeDirectory() + "/Movies/A video.mp4")
    }

    @MainActor
    func testInvalidClipboardClearsSuggestionWithoutAnError() async throws {
        let model = AppModel()
        let folder = directory.appendingPathComponent("folder.mp4")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let document = directory.appendingPathComponent("notes.txt")
        try Data().write(to: document)
        for text in ["notes", "https://example.com/v.mp4", "file://example.com" + video.path,
                     folder.path, document.path, video.path + "\n" + video.path, video.path + ".missing.mp4"] {
            copyText(video.path)
            model.refreshSuggestion(from: board)
            XCTAssertNotNil(model.suggestion)
            copyText(text)
            model.refreshSuggestion(from: board)
            XCTAssertNil(model.suggestion, text)
            XCTAssertNil(model.error)
        }
    }

    func testConcealedClipboardIsIgnored() {
        copyText(video.path)
        board.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
        XCTAssertNil(VideoClipboard.suggestion(from: board))
    }

    @MainActor
    func testActiveVideoIsLeftAloneAndCompletionAllowsANewOne() async {
        let model = AppModel()
        copyText(video.path)
        for stage in [AppModel.Stage.reading, .size, .working] {
            model.stage = stage
            model.refreshSuggestion(from: board)
            XCTAssertNil(model.suggestion)
            XCTAssertEqual(model.stage, stage)
        }
        model.stage = .done
        model.refreshSuggestion(from: board)
        XCTAssertEqual(model.suggestion?.path, video.path)
        XCTAssertEqual(model.stage, .done)
    }
}
