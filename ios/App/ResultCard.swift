import GameCore
import SwiftUI

/// The shared picture, for people who may never have seen the game: how the run went, over a
/// scene that says what kind of game it is. The bricks in the scene are not the day's wall.
struct ResultCard: View {
    let day: Int
    let score: DailyScore

    static let size = CGSize(width: 330, height: 440)

    private var isWon: Bool { score.stars > 0 }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Contribrick").font(.pixelDots(24)).foregroundStyle(Color(Theme.phosphor.accent))
                Spacer()
                Text(DailyStore.date(of: day)).font(.pixel(16)).foregroundStyle(Color(Palette.text))
            }
            .padding(.horizontal, 18)
            // Room for the art, which is drawn behind so its light can spread past here.
            Color.clear.frame(height: 112)
            Text(isWon ? "\(score.outcome)!" : score.outcome)
                .font(.pixel(24)).foregroundStyle(Color(isWon ? Theme.phosphor.accent : Palette.rose))
            BlockNumber(text: score.groupedPoints).padding(.top, 4)
            HStack(spacing: 8) {
                PixelIcon.stopwatch.frame(height: 20)
                Text(score.clock).font(.pixel(24)).foregroundStyle(Color(Palette.text))
            }
            .padding(.top, 6)
            RunGraph(squares: score.graph, side: 16).padding(.top, 10)
            Spacer(minLength: 0)
            Text("Can you beat it?").font(.pixel(16)).foregroundStyle(Color(Theme.phosphor.accent))
        }
        .padding(.top, 16)
        .padding(.bottom, 14)
        .frame(width: Self.size.width, height: Self.size.height)
        .background { ResultArt(stars: score.stars) }
        .background { BrickValley() }
        .background(Color(Palette.glass))
        // The picture looks the same whatever the player's text size is.
        .dynamicTypeSize(.large)
    }
}

/// The score in heavy letters with a dark edge, to read at the size a chat shows it.
private struct BlockNumber: View {
    let text: String

    var body: some View {
        ZStack {
            ForEach((1...5).reversed(), id: \.self) { depth in
                heavy(Theme.phosphor.cells[1]).offset(x: CGFloat(depth), y: CGFloat(depth))
            }
            heavy(.white)
        }
    }

    /// The pixel font has one weight, so a second copy half a pixel over makes it bold.
    private func heavy(_ color: UIColor) -> some View {
        ZStack {
            Text(text).offset(x: -1.5)
            Text(text).offset(x: 1.5)
        }
        .font(.pixel(56))
        .foregroundStyle(Color(color))
    }
}

/// Three stars for a cleared wall or a broken heart for a lost one, with light and sparks around it.
private struct ResultArt: View {
    let stars: Int

    var body: some View {
        Canvas { context, size in
            let middle = CGPoint(x: size.width / 2, y: 100)
            let glow = stars > 0 ? Theme.phosphor.accent : Palette.rose
            light(glow, at: middle, in: context)
            sparks(stars > 0 ? [Palette.gold, Theme.phosphor.accent, .hex(0xa78bfa)] : [Palette.rose, .hex(0xa78bfa)],
                   around: middle, in: context)
            if stars > 0 {
                // The big one fills first.
                star(at: CGPoint(x: middle.x - 74, y: middle.y + 14), pixels: 19, isLit: stars > 1, in: context)
                star(at: CGPoint(x: middle.x + 74, y: middle.y + 14), pixels: 19, isLit: stars > 2, in: context)
                star(at: middle, pixels: 33, isLit: true, in: context)
            } else {
                brokenHeart(at: middle, in: context)
            }
        }
    }

    private static let pixel: CGFloat = 2.5

    private func light(_ color: UIColor, at middle: CGPoint, in context: GraphicsContext) {
        func fade(_ strength: Double, _ radius: CGFloat) -> GraphicsContext.Shading {
            .radialGradient(Gradient(colors: [Color(color).opacity(strength), Color(color).opacity(0)]),
                            center: middle, startRadius: 0, endRadius: radius)
        }
        let area = CGRect(x: middle.x - 130, y: middle.y - 130, width: 260, height: 260)
        context.fill(Path(area), with: fade(0.26, 105))
        var rays = Path()
        for ray in 0..<20 {
            let angle = Double(ray) / 20 * 2 * .pi
            rays.move(to: middle)
            for side in [-0.06, 0.06] {
                rays.addLine(to: CGPoint(x: middle.x + cos(angle + side) * 130, y: middle.y + sin(angle + side) * 130))
            }
            rays.closeSubpath()
        }
        context.fill(rays, with: fade(0.22, 120))
    }

    /// The same places every time, so a result always gives the same picture.
    private func sparks(_ colors: [UIColor], around middle: CGPoint, in context: GraphicsContext) {
        let places: [(CGFloat, CGFloat)] = [
            (-118, -20), (-104, 34), (-92, -34), (-66, -44), (-128, 8), (-40, -48), (44, -46), (70, -36),
            (96, -40), (112, -12), (128, 14), (106, 40), (-60, 46), (62, 48), (-112, 50), (84, -16),
        ]
        for (index, place) in places.enumerated() {
            let side: CGFloat = index.isMultiple(of: 3) ? 4 : 2.5
            let square = CGRect(x: middle.x + place.0, y: middle.y + place.1, width: side, height: side)
            context.fill(Path(square), with: .color(Color(colors[index % colors.count]).opacity(0.85)))
        }
        for (x, y, reach) in [(-84, -20, 8), (62, -44, 6), (118, 28, 8), (-28, 48, 5)] as [(CGFloat, CGFloat, CGFloat)] {
            let c = CGPoint(x: middle.x + x, y: middle.y + y)
            var twinkle = Path()
            for step in 0..<8 {
                let angle = Double(step) / 8 * 2 * .pi
                let length = step.isMultiple(of: 2) ? reach : reach * 0.2
                let point = CGPoint(x: c.x + cos(angle) * length, y: c.y + sin(angle) * length)
                if step == 0 { twinkle.move(to: point) } else { twinkle.addLine(to: point) }
            }
            twinkle.closeSubpath()
            context.fill(twinkle, with: .color(.white))
        }
    }

    /// Ten facets, light and dark in turn, make a flat star look folded.
    private func star(at center: CGPoint, pixels: Int, isLit: Bool, in context: GraphicsContext) {
        let light = isLit ? UIColor.hex(0xffe27a) : .hex(0x2f3a4a)
        let base = isLit ? Palette.gold : .hex(0x263040)
        let dark = isLit ? UIColor.hex(0xe89a1c) : .hex(0x1c2430)
        let outer = Double(pixels) / 2, inner = outer * 0.5
        draw(columns: pixels, rows: pixels, at: center, in: context) { x, y in
            let angle = atan2(x, -y) + 2 * .pi
            let slice = angle / (.pi / 5)
            let facet = Int(slice) % 10
            // Distance to the edge that joins an outer corner to an inner one.
            let turn = slice.truncatingRemainder(dividingBy: 1)
            let tenth = Double.pi / 5
            let a: Double = (facet.isMultiple(of: 2) ? turn : 1 - turn) * tenth
            let edge: Double = outer * inner * sin(tenth) / (outer * sin(a) + inner * sin(tenth - a))
            guard hypot(x, y) <= edge else { return nil }
            return facet.isMultiple(of: 2) ? (x < 0 && y < 2 ? base : dark) : (x < 0 || y < 0 ? light : base)
        }
    }

    private func brokenHeart(at center: CGPoint, in context: GraphicsContext) {
        let crack = [0, 0, 1, 2, 1, 0, -1, -2, -1, 0, 1, 2, 1, 0, -1, 0]
        for half in [-1.0, 1.0] {
            let middle = CGPoint(x: center.x + half * 8, y: center.y - 6)
            draw(columns: 35, rows: 33, at: middle, in: context) { x, y in
                let u = x / 14, v = -(y - 1) / 14
                guard isInHeart(u, v) else { return nil }
                let split = Double(crack[(Int(y + 16) / 2) % crack.count])
                guard half < 0 ? x < split : x >= split else { return nil }
                if !isInHeart(u * 1.16, v * 1.16) { return y < -3 ? .hex(0xffa3bd) : .hex(0xc9335f) }
                return y > 5 || x > 9 ? .hex(0xe84475) : Palette.rose
            }
        }
        for (x, y) in [(-9, 33), (9, 30), (0, 41)] as [(CGFloat, CGFloat)] {
            context.fill(Path(CGRect(x: center.x + x, y: center.y + y, width: 5, height: 5)), with: .color(Color(Palette.rose)))
        }
    }

    private func isInHeart(_ u: Double, _ v: Double) -> Bool {
        let circle = u * u + v * v - 1
        return circle * circle * circle <= u * u * v * v * v
    }

    /// Fills a grid of square pixels. `color` gets each one's place from the middle, in pixels.
    private func draw(
        columns: Int, rows: Int, at center: CGPoint, in context: GraphicsContext,
        color: (_ x: Double, _ y: Double) -> UIColor?
    ) {
        for row in 0..<rows {
            for column in 0..<columns {
                let x = Double(column) - Double(columns - 1) / 2, y = Double(row) - Double(rows - 1) / 2
                guard let color = color(x, y) else { continue }
                let square = CGRect(x: center.x + (x - 0.5) * Self.pixel, y: center.y + (y - 0.5) * Self.pixel,
                                    width: Self.pixel, height: Self.pixel)
                context.fill(Path(square.insetBy(dx: -0.1, dy: -0.1)), with: .color(Color(color)))
            }
        }
    }
}

/// Bricks on both sides, a paddle and a ball in flight.
private struct BrickValley: View {
    /// Bricks in each column, from the edge in.
    private static let heights = [8, 9, 7, 5, 3]
    private static let pitch: CGFloat = 13

    var body: some View {
        Canvas { context, size in
            for (column, height) in Self.heights.enumerated() {
                for row in 0..<height {
                    let isTop = row == height - 1
                    let color = Theme.phosphor.cells[isTop ? 4 : row > height / 2 ? 3 : 2]
                    let y = size.height - CGFloat(row + 1) * Self.pitch
                    let strength = isTop ? 0.95 : 0.25 + 0.5 * Double(row) / Double(height)
                    for x in [CGFloat(column) * Self.pitch, size.width - CGFloat(column + 1) * Self.pitch] {
                        let brick = CGRect(x: x + 1, y: y + 1, width: Self.pitch - 2, height: Self.pitch - 2)
                        context.fill(Path(roundedRect: brick, cornerRadius: 2), with: .color(Color(color).opacity(strength)))
                    }
                }
            }
            let paddle = CGRect(x: size.width / 2 - 30, y: size.height - 46, width: 60, height: 7)
            context.fill(Path(roundedRect: paddle, cornerRadius: 3.5), with: .color(Color(Theme.phosphor.accent)))
            for step in 0..<6 {
                let t = CGFloat(step) / 6
                let rise: CGFloat = 5 + 17 * t * (2 - t)
                let dot = CGRect(x: paddle.midX + 44 * t, y: paddle.minY - rise, width: 2.5, height: 2.5)
                context.fill(Path(dot), with: .color(.white.opacity(0.3 + 0.6 * t)))
            }
            let ball = CGRect(x: paddle.midX + 44, y: paddle.minY - 26, width: 9, height: 9)
            context.fill(Path(ellipseIn: ball), with: .color(.white))
        }
    }
}
