import SwiftUI

struct FramePress: View, Animatable {
    var progress: Double
    /// Shown beside the start and end of the press's travel.
    var from: String?
    var to: String
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private static let travel: CGFloat = 74
    private static let gaugeTop: CGFloat = 41
    private let teal = Color(rgb: 0x49E1D3)
    private let navy = Color(rgb: 0x101C34)

    var body: some View {
        Canvas { context, size in
            // All parts share a 500 × 200 drawing space.
            context.scaleBy(x: size.width / 500, y: size.height / 200)
            drawHousing(in: &context)
            let jaw = 25 + Self.travel * CGFloat(progress)
            drawFilm(in: &context, top: jaw + 21, bottom: 160)
            drawBar(in: &context, y: jaw, stripe: Color(rgb: 0xFFE497))
            drawBar(in: &context, y: 160, stripe: Color(rgb: 0x7185A3))
            drawIndicators(in: &context, jaw: jaw)
            if let from { drawLabel(from, in: context, y: Self.gaugeTop) }
            drawLabel(to, in: context, y: Self.gaugeTop + Self.travel)
        }
        .aspectRatio(2.5, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityRepresentation {
            ProgressView(from.map { "Compression from \($0) to \(to)" } ?? "Compression to \(to)", value: progress)
        }
    }

    private func drawHousing(in context: inout GraphicsContext) {
        context.fill(Path(CGRect(x: 0, y: 0, width: 500, height: 200)), with: .linearGradient(
            Gradient(colors: [Color(rgb: 0x102538), Color(rgb: 0x12203C)]),
            startPoint: .zero, endPoint: CGPoint(x: 480, y: 200)
        ))
        var dots = Path()
        for x in stride(from: 10, to: 500, by: 16) {
            for y in stride(from: 4, to: 200, by: 16) {
                dots.addEllipse(in: CGRect(x: x, y: y, width: 2, height: 2))
            }
        }
        context.fill(dots, with: .color(Color(rgb: 0x395069)))

        for x: CGFloat in [126, 374] {
            let post = CGRect(x: x - 7, y: 8, width: 14, height: 177)
            context.fill(Path(roundedRect: post, cornerRadius: 6), with: .linearGradient(
                Gradient(colors: [Color(rgb: 0x556885), Color(rgb: 0xD1DFF2), Color(rgb: 0x546986)]),
                startPoint: CGPoint(x: post.minX, y: 0), endPoint: CGPoint(x: post.maxX, y: 0)
            ))
            var threads = Path()
            for y in stride(from: CGFloat(12), to: 178, by: 6) {
                threads.move(to: CGPoint(x: x - 7, y: y + 3))
                threads.addLine(to: CGPoint(x: x + 7, y: y))
            }
            context.stroke(threads, with: .color(Color(rgb: 0x304561)), lineWidth: 2)
        }
    }

    /// A film strip folded back and forth, whose pleats close as the jaw comes down.
    private func drawFilm(in context: inout GraphicsContext, top: CGFloat, bottom: CGFloat) {
        let colors = [0x89EBEB, 0x45C7EC, 0x568EFF, 0x9B86FA, 0xFF8097, 0xFFB76B]
        let height = (bottom - top) / CGFloat(colors.count)
        // Each panel keeps its length, so it leans further over as it loses height.
        let lean = (24 * 24 - height * height).squareRoot()
        for (index, color) in colors.enumerated() {
            let y = top + CGFloat(index) * height
            let side: CGFloat = index.isMultiple(of: 2) ? 1 : -1
            func panel(_ x: CGFloat, _ width: CGFloat, from start: CGFloat, to end: CGFloat) -> [(CGFloat, CGFloat)] {
                let upper = x + side * lean * (start - 0.5), lower = x + side * lean * (end - 0.5)
                return [(upper, y + height * start), (upper + width, y + height * start),
                        (lower + width, y + height * end), (lower, y + height * end)]
            }
            let face = panel(158, 184, from: 0, to: 1)
            context.polygon(face, color: Color(rgb: color))
            if side < 0 { context.polygon(face, color: navy.opacity(0.18)) }
            for x: CGFloat in [165, 327] {
                context.polygon(panel(x, 8, from: 0.3, to: 0.7), color: navy)
            }
            var crease = Path()
            crease.move(to: CGPoint(x: face[3].0, y: face[3].1))
            crease.addLine(to: CGPoint(x: face[2].0, y: face[2].1))
            context.stroke(crease, with: .color(side > 0 ? .white.opacity(0.55) : navy.opacity(0.7)), lineWidth: 1.2)
        }
    }

    private func drawBar(in context: inout GraphicsContext, y: CGFloat, stripe: Color) {
        context.block(106, y, 288, 23, radius: 6, color: Color(rgb: 0x091225))
        let face = CGRect(x: 106, y: y, width: 288, height: 18)
        context.fill(Path(roundedRect: face, cornerRadius: 5), with: .linearGradient(
            Gradient(colors: [Color(rgb: 0xD7E5EF), Color(rgb: 0x8195AF)]),
            startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: face.maxY)
        ))
        context.block(149, y + 2, 202, 14, radius: 3, color: Color(rgb: 0x334766))
        for x: CGFloat in [126, 374] {
            context.disc(x, y + 9, radius: 5, color: navy)
            context.disc(x, y + 9, radius: 3.8, color: Color(rgb: 0x889AB4))
            context.stroke(Path { path in
                path.move(to: CGPoint(x: x - 1.6, y: y + 10.6))
                path.addLine(to: CGPoint(x: x + 1.6, y: y + 7.4))
            }, with: .color(navy), lineWidth: 1.3)
        }
        for x in stride(from: CGFloat(155), to: 347, by: 16) {
            context.polygon([(x, y + 14), (x + 7, y + 4), (x + 15, y + 4), (x + 8, y + 14)], color: stripe)
        }
    }

    private func drawLabel(_ label: String, in context: GraphicsContext, y: CGFloat) {
        let text = context.resolve(Text(label).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(.white))
        let size = text.measure(in: CGSize(width: CGFloat.infinity, height: .infinity))
        // Long sizes shrink to fit between the gauge and the edge.
        let scale = min(1, 60 / size.width)
        var context = context
        context.translateBy(x: 434, y: y)
        context.scaleBy(x: scale, y: scale)
        context.draw(text, at: .zero, anchor: .leading)
    }

    private func drawIndicators(in context: inout GraphicsContext, jaw: CGFloat) {
        for side: CGFloat in [-1, 1] {
            let x = 250 + side * 164
            var ticks = Path()
            for index in 0...10 {
                let y = Self.gaugeTop + CGFloat(index) * Self.travel / 10
                let length: CGFloat = index.isMultiple(of: 5) ? 15 : 7
                ticks.move(to: CGPoint(x: x, y: y))
                ticks.addLine(to: CGPoint(x: x + side * length, y: y))
            }
            context.stroke(ticks, with: .color(Color(rgb: 0x7389A2)), lineWidth: 1.5)
            context.polygon([(x - side * 10, jaw + 16), (x + side * 2, jaw + 9), (x + side * 2, jaw + 23)], color: teal)
        }
        for x: CGFloat in [205, 250, 295] {
            var arrow = Path()
            arrow.move(to: CGPoint(x: x, y: 6))
            arrow.addLine(to: CGPoint(x: x, y: jaw - 8))
            arrow.move(to: CGPoint(x: x - 6, y: jaw - 13))
            arrow.addLine(to: CGPoint(x: x, y: jaw - 7))
            arrow.addLine(to: CGPoint(x: x + 6, y: jaw - 13))
            context.stroke(arrow, with: .color(teal), style: StrokeStyle(lineWidth: 2.7, lineCap: .round, lineJoin: .round))
        }
    }
}

private extension GraphicsContext {
    func block(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, radius: CGFloat, color: Color) {
        fill(Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius), with: .color(color))
    }

    func disc(_ x: CGFloat, _ y: CGFloat, radius: CGFloat, color: Color) {
        fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)), with: .color(color))
    }

    func polygon(_ points: [(CGFloat, CGFloat)], color: Color) {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        fill(path, with: .color(color))
    }
}

private extension Color {
    init(rgb: Int) {
        self.init(red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}
