import AppKit
import UniformTypeIdentifiers

enum VideoClipboard {
    static func suggestion(from board: NSPasteboard) -> URL? {
        guard board.availableType(from: [.init("org.nspasteboard.ConcealedType")]) == nil,
              let url = fileURL(from: board), canSuggest(url) else { return nil }
        return url
    }

    static func fileURL(from board: NSPasteboard) -> URL? {
        if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let first = urls.first {
            return first
        }
        guard let text = board.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.contains(where: \.isNewline), !text.contains("\0") else { return nil }
        if text.hasPrefix("/") || text.hasPrefix("~/") {
            return URL(fileURLWithPath: (text as NSString).expandingTildeInPath, isDirectory: false)
        }
        guard text.prefix(5).lowercased() == "file:", let url = URL(string: text), url.isFileURL else { return nil }
        return url
    }

    // Only inspect file metadata here. Probing a video waits for explicit confirmation.
    static func canSuggest(_ url: URL) -> Bool {
        let host = url.host?.lowercased() ?? ""
        guard url.isFileURL, url.path.hasPrefix("/"), host.isEmpty || host == "localhost" else { return false }
        let ext = url.pathExtension.lowercased()
        let type = UTType(filenameExtension: ext)
        guard type?.conforms(to: .movie) == true || type?.conforms(to: .video) == true ||
                ["mkv", "webm", "flv", "wmv"].contains(ext) else { return false }
        let files = FileManager.default
        let attributes = try? files.attributesOfItem(atPath: url.path)
        return attributes?[.type] as? FileAttributeType == .typeRegular && files.isReadableFile(atPath: url.path)
    }
}
