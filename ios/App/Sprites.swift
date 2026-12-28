import GameCore
import SpriteKit
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// Every texture the field uses, drawn once in code and packed into one atlas so SpriteKit
/// can draw most of the scene in a few batches. Sizes are in field units.
struct Sprites {
    /// Room for the glow. A shadow spreads about 1.4 times its blur, and any less room cuts it square.
    static let padding: CGFloat = 22
    static let brickSize = CGSize(width: Rules.cell + 2 * padding, height: Rules.cell + 2 * padding)
    static let ballSize = CGSize(width: 66, height: 66)
    static let capsuleSize = CGSize(width: 96, height: 70)
    static let paddleHeight = Rules.paddleHeight + 44
    static let paddleMargin: CGFloat = 22

    /// Index 1 to 4. A brick shows the shade of the hits it has left.
    let bricks: [SKTexture]
    let gold, crackLight, crackHeavy, flash, rest: SKTexture
    let ball, fireBall, glow, pixel, ring, thinRing, boxRing, beam: SKTexture
    /// The wide one keeps its end caps in proportion.
    let paddle, widePaddle: SKTexture
    let capsules: [PowerUp: SKTexture]

    /// `density` is pixels per field unit.
    init(theme: Theme, density: CGFloat) {
        let draw = SpriteArtist(density: density)
        var images: [String: UIImage] = [
            "gold": draw.brick(Palette.gold, glow: 0.9, blur: 15, sheen: 0.35, gloss: 0.4, star: true),
            "crack1": draw.crack(lines: 2, seed: 1408),
            "crack2": draw.crack(lines: 4, seed: 1479),
            "flash": draw.brick(.white, glow: 0.9, blur: 14, sheen: 0, gloss: 0),
            "rest": draw.restTile(theme.cells[0]),
            "ball": draw.ball(core: .white, halo: theme.accent),
            "fire": draw.ball(core: .hex(0xfff1c2), halo: PowerUp.fireball.color),
            "glow": draw.glow(),
            "pixel": draw.pixel(),
            "ring": draw.ring(diameter: 128, line: 5),
            "thin": draw.ring(diameter: 256, line: 3),
            "box": draw.boxRing(),
            "beam": draw.beam(),
            "paddle": draw.paddle(theme.accent, width: Rules.paddleWidth),
            "paddleWide": draw.paddle(theme.accent, width: Rules.widePaddleWidth),
        ]
        let glows: [CGFloat] = [0, 0.06, 0.32, 0.58, 0.85]
        for level in 1...4 {
            let l = CGFloat(level)
            images["brick\(level)"] = draw.brick(
                theme.cells[level], glow: glows[level], blur: 7 + l * 2, sheen: 0.16, gloss: 0.1 + l * 0.05
            )
        }
        for kind in PowerUp.allCases { images[kind.rawValue] = draw.capsule(kind) }

        let atlas = SKTextureAtlas(dictionary: images)
        func texture(_ name: String) -> SKTexture { atlas.textureNamed(name) }
        bricks = [texture("rest")] + (1...4).map { texture("brick\($0)") }
        gold = texture("gold")
        crackLight = texture("crack1")
        crackHeavy = texture("crack2")
        flash = texture("flash")
        rest = texture("rest")
        ball = texture("ball")
        fireBall = texture("fire")
        glow = texture("glow")
        pixel = texture("pixel")
        ring = texture("ring")
        thinRing = texture("thin")
        boxRing = texture("box")
        beam = texture("beam")
        paddle = texture("paddle")
        widePaddle = texture("paddleWide")
        capsules = Dictionary(uniqueKeysWithValues: PowerUp.allCases.map { ($0, texture($0.rawValue)) })
    }
}

/// Core Graphics versions of the web game's sprites in `js/30-fx.js`.
struct SpriteArtist {
    let density: CGFloat

    func image(_ size: CGSize, _ draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = density
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext) }
    }

    func brick(_ color: UIColor, glow: CGFloat, blur: CGFloat, sheen: CGFloat, gloss: CGFloat, star: Bool = false) -> UIImage {
        image(Sprites.brickSize) { g in
            let box = CGRect(x: Sprites.padding, y: Sprites.padding, width: Rules.cell, height: Rules.cell)
            let shape = UIBezierPath(roundedRect: box, cornerRadius: 8)
            if glow > 0 {
                g.saveGState()
                g.setShadow(offset: .zero, blur: blur * density, color: color.withAlphaComponent(glow).cgColor)
                color.setFill()
                shape.fill()
                g.restoreGState()
            }
            g.saveGState()
            shape.addClip()
            gradient(g, [color.lighter(sheen), color, color.darker(0.22)], [0, 0.55, 1],
                     from: box.origin, to: CGPoint(x: box.minX, y: box.maxY))
            UIColor.black.withAlphaComponent(0.22).setFill()
            g.fill(CGRect(x: box.minX, y: box.maxY - 5, width: box.width, height: 5))
            UIColor.white.withAlphaComponent(0.08 + gloss * 0.6).setFill()
            g.fill(CGRect(x: box.minX, y: box.minY, width: box.width, height: 3))
            gradient(g, [.white.withAlphaComponent(gloss), .white.withAlphaComponent(0)], [0, 0.5],
                     from: box.origin, to: CGPoint(x: box.minX + box.width * 0.6, y: box.minY + box.height * 0.6))
            g.restoreGState()
            UIColor.white.withAlphaComponent(0.06 + gloss * 0.5).setStroke()
            let edge = UIBezierPath(roundedRect: box.insetBy(dx: 1, dy: 1), cornerRadius: 7)
            edge.lineWidth = 1
            edge.stroke()
            if star {
                let path = starPath(center: CGPoint(x: box.midX, y: box.midY + 1), outer: 10, inner: 4.4)
                UIColor.white.withAlphaComponent(0.92).setFill()
                path.fill()
                UIColor.hex(0x7a4b00).withAlphaComponent(0.5).setStroke()
                path.lineWidth = 1.5
                path.stroke()
            }
        }
    }

    /// A rest day: a quiet cell with a small charge in the middle, there to be collected.
    func restTile(_ color: UIColor) -> UIImage {
        image(Sprites.brickSize) { g in
            let box = CGRect(x: Sprites.padding, y: Sprites.padding, width: Rules.cell, height: Rules.cell)
            let shape = UIBezierPath(roundedRect: box, cornerRadius: 8)
            color.withAlphaComponent(0.5).setFill()
            shape.fill()
            UIColor.white.withAlphaComponent(0.05).setStroke()
            shape.lineWidth = 1
            shape.stroke()
            g.setShadow(offset: .zero, blur: 7 * density, color: Palette.pull.withAlphaComponent(0.8).cgColor)
            Palette.pull.withAlphaComponent(0.5).setFill()
            UIBezierPath(ovalIn: CGRect(x: box.midX - 2.5, y: box.midY - 2.5, width: 5, height: 5)).fill()
        }
    }

    func crack(lines: Int, seed: UInt32) -> UIImage {
        image(Sprites.brickSize) { _ in
            let box = CGRect(x: Sprites.padding, y: Sprites.padding, width: Rules.cell, height: Rules.cell)
            UIBezierPath(roundedRect: box, cornerRadius: 8).addClip()
            var random = SeededRandom(seed: seed)
            for _ in 0..<lines {
                var point = CGPoint(x: box.minX + box.width * random.next(in: 0.3...0.7),
                                    y: box.minY + box.height * random.next(in: 0.3...0.7))
                let direction = random.next(in: 0...(2 * .pi))
                let path = UIBezierPath()
                path.move(to: point)
                for _ in 0..<4 {
                    let angle = direction + random.next(in: -0.6...0.6)
                    point.x += cos(angle) * random.next(in: 5...11)
                    point.y += sin(angle) * random.next(in: 5...11)
                    path.addLine(to: point)
                }
                path.lineJoinStyle = .round
                path.lineWidth = 2
                UIColor.black.withAlphaComponent(0.55).setStroke()
                path.stroke()
                path.apply(CGAffineTransform(translationX: 1, y: 1))
                path.lineWidth = 1
                UIColor.white.withAlphaComponent(0.28).setStroke()
                path.stroke()
            }
        }
    }

    func ball(core: UIColor, halo: UIColor) -> UIImage {
        image(Sprites.ballSize) { g in
            let c = CGPoint(x: Sprites.ballSize.width / 2, y: Sprites.ballSize.height / 2)
            let r = Rules.ballRadius
            radial(g, [halo.withAlphaComponent(0.7), halo.withAlphaComponent(0.28), halo.withAlphaComponent(0)],
                   [0, 0.32, 1], center: c, radius: c.x)
            g.saveGState()
            UIBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)).addClip()
            radial(g, [.white, core, core.mixed(with: halo, 0.55)], [0, 0.55, 1],
                   center: CGPoint(x: c.x - 3, y: c.y - 3), radius: r * 1.4)
            g.restoreGState()
        }
    }

    func glow() -> UIImage {
        image(CGSize(width: 64, height: 64)) { g in
            radial(g, [.white, .white.withAlphaComponent(0.35), .white.withAlphaComponent(0)], [0, 0.35, 1],
                   center: CGPoint(x: 32, y: 32), radius: 32)
        }
    }

    func pixel() -> UIImage {
        image(CGSize(width: 8, height: 8)) { g in
            UIColor.white.setFill()
            g.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
    }

    func ring(diameter: CGFloat, line: CGFloat) -> UIImage {
        image(CGSize(width: diameter, height: diameter)) { _ in
            UIColor.white.setStroke()
            let path = UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: diameter, height: diameter).insetBy(dx: line, dy: line))
            path.lineWidth = line
            path.stroke()
        }
    }

    func boxRing() -> UIImage {
        image(CGSize(width: 64, height: 64)) { _ in
            UIColor.white.setStroke()
            let path = UIBezierPath(roundedRect: CGRect(x: 3, y: 3, width: 58, height: 58), cornerRadius: 11)
            path.lineWidth = 3
            path.stroke()
        }
    }

    /// The line of light between the paddle and a pulled ball.
    func beam() -> UIImage {
        image(CGSize(width: 64, height: 16)) { g in
            gradient(g, [.white.withAlphaComponent(0), .white, .white.withAlphaComponent(0)], [0, 0.5, 1],
                     from: .zero, to: CGPoint(x: 0, y: 16))
        }
    }

    func paddle(_ color: UIColor, width: CGFloat) -> UIImage {
        let margin = Sprites.paddleMargin
        let size = CGSize(width: width + 2 * margin, height: Sprites.paddleHeight)
        return image(size) { g in
            let box = CGRect(x: margin, y: margin, width: width, height: Rules.paddleHeight)
            let shape = UIBezierPath(roundedRect: box, cornerRadius: 7)
            g.saveGState()
            g.setShadow(offset: .zero, blur: 15 * density, color: color.withAlphaComponent(0.65).cgColor)
            UIColor.hex(0x151b26).setFill()
            shape.fill()
            g.restoreGState()
            g.saveGState()
            shape.addClip()
            gradient(g, [.hex(0x2f3a4b), .hex(0x151b26), .hex(0x0a0e15)], [0, 0.5, 1],
                     from: box.origin, to: CGPoint(x: box.minX, y: box.maxY))
            for x in [box.minX, box.maxX - 13] {
                g.saveGState()
                UIBezierPath(rect: CGRect(x: x, y: box.minY, width: 13, height: box.height)).addClip()
                gradient(g, [color.lighter(0.35), color.darker(0.45)], [0, 1],
                         from: box.origin, to: CGPoint(x: box.minX, y: box.maxY))
                g.restoreGState()
            }
            g.restoreGState()
            color.lighter(0.45).setFill()
            UIBezierPath(roundedRect: CGRect(x: box.minX + 4, y: box.minY + 2, width: box.width - 8, height: 5), cornerRadius: 2.5).fill()
        }
    }

    func capsule(_ kind: PowerUp) -> UIImage {
        image(Sprites.capsuleSize) { g in
            let c = CGPoint(x: Sprites.capsuleSize.width / 2, y: Sprites.capsuleSize.height / 2)
            let box = CGRect(x: c.x - Rules.capsuleHalfWidth, y: c.y - Rules.capsuleHalfHeight,
                             width: Rules.capsuleHalfWidth * 2, height: Rules.capsuleHalfHeight * 2)
            let shape = UIBezierPath(roundedRect: box, cornerRadius: box.height / 2)
            g.saveGState()
            g.setShadow(offset: .zero, blur: 13 * density, color: kind.color.withAlphaComponent(0.85).cgColor)
            kind.color.setFill()
            shape.fill()
            g.restoreGState()
            g.saveGState()
            shape.addClip()
            gradient(g, [kind.color.lighter(0.35), kind.color, kind.color.darker(0.35)], [0, 0.5, 1],
                     from: box.origin, to: CGPoint(x: box.minX, y: box.maxY))
            g.restoreGState()
            UIColor.white.withAlphaComponent(0.55).setStroke()
            shape.lineWidth = 1.5
            shape.stroke()
            icon(kind, at: c)
        }
    }

    private func icon(_ kind: PowerUp, at c: CGPoint) {
        UIColor.white.setFill()
        UIColor.white.setStroke()
        let path = UIBezierPath()
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.lineWidth = 2.6
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: c.x + x * 1.15, y: c.y + y * 1.15) }
        switch kind {
        case .multiball:
            for x in [-7.0, 0, 7] {
                UIBezierPath(arcCenter: point(x, 0), radius: 3.1, startAngle: 0, endAngle: 2 * .pi, clockwise: true).fill()
            }
        case .fireball:
            path.move(to: point(0, -7))
            path.addCurve(to: point(4, 5), controlPoint1: point(5, -2), controlPoint2: point(6, 2))
            path.addQuadCurve(to: point(-4, 5), controlPoint: point(0, 8))
            path.addCurve(to: point(-2, -3), controlPoint1: point(-6, 2), controlPoint2: point(-4, -1))
            path.addQuadCurve(to: point(0, 1), controlPoint: point(-1, 0))
            path.addQuadCurve(to: point(0, -7), controlPoint: point(2, -3))
            path.fill()
        case .widePaddle:
            path.move(to: point(-8, 0)); path.addLine(to: point(8, 0))
            path.move(to: point(-4.5, -3.5)); path.addLine(to: point(-8, 0)); path.addLine(to: point(-4.5, 3.5))
            path.move(to: point(4.5, -3.5)); path.addLine(to: point(8, 0)); path.addLine(to: point(4.5, 3.5))
            path.stroke()
        case .extraLife:
            path.move(to: point(0, 6))
            path.addCurve(to: point(-2.5, -6), controlPoint1: point(-8, 0), controlPoint2: point(-6.5, -7))
            path.addQuadCurve(to: point(0, -3.5), controlPoint: point(-0.8, -5.5))
            path.addQuadCurve(to: point(2.5, -6), controlPoint: point(0.8, -5.5))
            path.addCurve(to: point(0, 6), controlPoint1: point(6.5, -7), controlPoint2: point(8, 0))
            path.fill()
        }
    }

    func starPath(center: CGPoint, outer: CGFloat, inner: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        for i in 0..<10 {
            let r = i.isMultiple(of: 2) ? outer : inner
            let angle = -CGFloat.pi / 2 + CGFloat(i) * .pi / 5
            let point = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.close()
        return path
    }

    func gradient(_ g: CGContext, _ colors: [UIColor], _ stops: [CGFloat], from: CGPoint, to: CGPoint) {
        guard let gradient = CGGradient(colorsSpace: nil, colors: colors.map(\.cgColor) as CFArray, locations: stops) else { return }
        g.drawLinearGradient(gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    func radial(_ g: CGContext, _ colors: [UIColor], _ stops: [CGFloat], center: CGPoint, radius: CGFloat) {
        guard let gradient = CGGradient(colorsSpace: nil, colors: colors.map(\.cgColor) as CFArray, locations: stops) else { return }
        g.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }
}
