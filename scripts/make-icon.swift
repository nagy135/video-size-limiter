import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let context = NSGraphicsContext.current!.cgContext
        let ratio = CGFloat(pixels) / 1024
        context.scaleBy(x: ratio, y: ratio)
        context.interpolationQuality = .high
        // Exclude the faint registration dots in the corners of the emoji glyph.
        context.clip(to: CGRect(x: 96, y: 0, width: 790, height: 1024))
        let clamp = NSAttributedString(string: "🗜️", attributes: [.font: NSFont.systemFont(ofSize: 820)])
        let size = clamp.size()
        clamp.draw(at: NSPoint(x: 496 - size.width / 2, y: 522 - size.height / 2))
        NSGraphicsContext.restoreGraphicsState()

        let suffix = scale == 2 ? "@2x" : ""
        let url = directory.appendingPathComponent("icon_\(points)x\(points)\(suffix).png")
        try bitmap.representation(using: .png, properties: [:])!.write(to: url)
    }
}
