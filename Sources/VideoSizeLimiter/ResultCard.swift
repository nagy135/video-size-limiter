import AppKit
import QuickLookThumbnailing
import SwiftUI

/// The finished video as a Finder-style item that can be dragged into other apps.
struct ResultCard: View {
    let url: URL
    @State private var thumbnail: NSImage?
    @Environment(\.displayScale) private var displayScale
    private static let thumbnailSize = CGSize(width: 104, height: 72)

    var body: some View {
        let image = thumbnail ?? NSWorkspace.shared.icon(forFile: url.path)
        HStack(spacing: 14) {
            Image(nsImage: image).resizable().scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
            VStack(alignment: .leading, spacing: 4) {
                Text(url.lastPathComponent).font(.headline).lineLimit(2).truncationMode(.middle)
                if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                    Text(String(format: "%.3f MB", Double(size) / 1_000_000)).font(.caption).foregroundStyle(.secondary)
                }
                Label("Drag into another app", systemImage: "hand.draw").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(.background.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.quaternary))
        .accessibilityElement(children: .combine)
        .overlay(FileDragSource(url: url, image: image).accessibilityHidden(true))
        .help(url.path)
        .task(id: url) {
            thumbnail = nil
            let request = QLThumbnailGenerator.Request(fileAt: url, size: Self.thumbnailSize, scale: displayScale, representationTypes: .thumbnail)
            let result = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
            if !Task.isCancelled { thumbnail = result?.nsImage }
        }
    }
}

private struct FileDragSource: NSViewRepresentable {
    let url: URL
    let image: NSImage

    func makeNSView(context: Context) -> FileDragView { FileDragView() }
    func updateNSView(_ view: FileDragView, context: Context) {
        view.url = url
        view.image = image
    }
}

final class FileDragView: NSView, NSDraggingSource {
    var url: URL?
    var image: NSImage?
    private var mouseDownLocation: NSPoint?

    // Allow dragging straight from a background window without raising it over the drop target.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func shouldDelayWindowOrdering(for event: NSEvent) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

    override func mouseDown(with event: NSEvent) { mouseDownLocation = event.locationInWindow }
    override func mouseUp(with event: NSEvent) { mouseDownLocation = nil }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownLocation,
              hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) >= 4 else { return }
        mouseDownLocation = nil
        guard let item = draggingItem(at: convert(event.locationInWindow, from: nil)) else { NSSound.beep(); return }
        NSApp.preventWindowOrdering()
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingItem(at point: NSPoint) -> NSDraggingItem? {
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return nil }
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        let original = image?.size ?? .zero
        let scale = min(1, 104 / max(original.width, original.height, 1))
        let size = NSSize(width: max(original.width * scale, 1), height: max(original.height * scale, 1))
        item.setDraggingFrame(NSRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), contents: image)
        return item
    }

    // Copy only, so the saved video stays in place. Refuse drops back onto this app.
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        Self.operations(for: context)
    }
    static func operations(for context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }
}
