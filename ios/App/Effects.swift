import GameCore
import SpriteKit

/// Debris, rings, flashes and floating text. All nodes are created up front and reused, so a
/// big combo never allocates. Randomness here is only for looks and never reaches the game.
final class Effects {
    static let maxParticles = 600

    private struct Particle {
        var x, y, vx, vy, size, life: Double
        var age = 0.0
        var gravity = 620.0
        var angle = 0.0
        var spin = 0.0
    }

    private struct Ring {
        let node: SKSpriteNode
        var age = 1.0
        var life = 1.0
        var from = 0.0
        var to = 0.0
    }

    private struct Label {
        let node: SKLabelNode
        var age = 1.0
        var life = 1.0
        var y = 0.0
        var isBanner = false
    }

    let node = SKNode()
    /// Follows Reduce Motion: far less debris.
    var isCalm = false
    private var particles: [Particle] = []
    private var particleNodes: [SKSpriteNode]
    private var rings: [Ring]
    private var boxes: [Ring]
    private var labels: [Label]
    private let ringTexture, thinRingTexture: SKTexture
    private var nextRing = 0
    private var nextBox = 0
    private var nextLabel = 0

    init(sprites: Sprites) {
        ringTexture = sprites.ring
        thinRingTexture = sprites.thinRing
        particles.reserveCapacity(Self.maxParticles)
        particleNodes = (0..<Self.maxParticles).map { _ in
            let node = SKSpriteNode(texture: sprites.pixel)
            node.colorBlendFactor = 1
            node.zPosition = 30
            node.isHidden = true
            return node
        }
        rings = (0..<16).map { _ in Ring(node: Self.ringNode(sprites.ring)) }
        boxes = (0..<24).map { _ in Ring(node: Self.ringNode(sprites.boxRing)) }
        labels = (0..<14).map { _ in
            let label = SKLabelNode(fontNamed: PixelFont.solid)
            label.zPosition = 50
            label.verticalAlignmentMode = .center
            label.isHidden = true
            return Label(node: label)
        }
        for child in particleNodes { node.addChild(child) }
        for ring in rings + boxes { node.addChild(ring.node) }
        for label in labels { node.addChild(label.node) }
    }

    private static func ringNode(_ texture: SKTexture) -> SKSpriteNode {
        let node = SKSpriteNode(texture: texture)
        node.colorBlendFactor = 1
        node.blendMode = .add
        node.zPosition = 31
        node.isHidden = true
        return node
    }

    // MARK: Adding

    func burst(x: Double, y: Double, color: UIColor, count: Int, power: Double = 1) {
        for _ in 0..<(isCalm ? count / 4 : count) {
            let angle = Double.random(in: 0..<(2 * .pi))
            let speed = Double.random(in: 60...240) * power
            add(Particle(
                x: x, y: y, vx: cos(angle) * speed, vy: sin(angle) * speed - 70,
                size: .random(in: 3...8), life: .random(in: 0.5...1.1),
                angle: angle, spin: .random(in: -8...8)
            ), color: color)
        }
    }

    func sparks(x: Double, y: Double, color: UIColor, count: Int) {
        for _ in 0..<count {
            let angle = Double.random(in: 0..<(2 * .pi))
            let speed = Double.random(in: 280...560)
            add(Particle(
                x: x, y: y, vx: cos(angle) * speed, vy: sin(angle) * speed,
                size: .random(in: 2...3.5), life: .random(in: 0.16...0.32), gravity: 0, angle: angle
            ), color: color)
        }
    }

    func ember(x: Double, y: Double) {
        let colors = [PowerUp.fireball.color, Palette.gold, UIColor.hex(0xff4d1a)]
        add(Particle(
            x: x + .random(in: -4...4), y: y + .random(in: -4...4), vx: .random(in: -30...30), vy: .random(in: -60 ... -10),
            size: .random(in: 3...6), life: .random(in: 0.25...0.5), gravity: -40
        ), color: colors.randomElement()!)
    }

    /// Keeps the screen full of debris, for the speed test.
    func fill() {
        while particles.count < Self.maxParticles {
            burst(x: .random(in: 0...Rules.width), y: .random(in: 200...700), color: .hex(0x63f2a6), count: 10, power: 1.4)
        }
    }

    private func add(_ particle: Particle, color: UIColor) {
        guard particles.count < Self.maxParticles else { return }
        let node = particleNodes[particles.count]
        node.color = color
        node.isHidden = false
        particles.append(particle)
    }

    func ring(x: Double, y: Double, color: UIColor, radius: Double, life: Double = 0.45) {
        // Stretching a small ring to a big one would make its line fat.
        rings[nextRing].node.texture = radius > 100 ? thinRingTexture : ringTexture
        show(&rings[nextRing], x: x, y: y, color: color, from: 12, to: radius * 2, life: life)
        nextRing = (nextRing + 1) % rings.count
    }

    func boxRing(x: Double, y: Double, color: UIColor) {
        show(&boxes[nextBox], x: x, y: y, color: color, from: Rules.cell + 8, to: Rules.cell + 34, life: 0.24)
        nextBox = (nextBox + 1) % boxes.count
    }

    private func show(_ ring: inout Ring, x: Double, y: Double, color: UIColor, from: Double, to: Double, life: Double) {
        ring.node.position = CGPoint(x: x, y: Rules.height - y)
        ring.node.color = color
        ring.node.isHidden = false
        ring.age = 0
        ring.life = life
        ring.from = from
        ring.to = to
    }

    /// A message in the middle of the field, with an optional line under it. A new banner
    /// replaces the last one, so two power-ups in a row stay readable.
    func banner(_ title: String, _ subtitle: String? = nil, y: Double, color: UIColor, size: CGFloat, life: Double = 1.5) {
        for i in labels.indices where labels[i].isBanner { labels[i].node.isHidden = true }
        text(title, x: Rules.width / 2, y: y, color: color, size: size, life: life, isBanner: true)
        if let subtitle {
            text(subtitle, x: Rules.width / 2, y: y + 48, color: Palette.text, size: 24, life: life, isBanner: true)
        }
    }

    func text(_ string: String, x: Double, y: Double, color: UIColor, size: CGFloat, life: Double = 0.9, isBanner: Bool = false) {
        let label = labels[nextLabel].node
        label.fontSize = size
        label.fontColor = color
        label.text = string
        label.isHidden = false
        // Keep long words inside the walls.
        let half = Double(label.frame.width) / 2 + 20
        label.position.x = half * 2 > Rules.width ? Rules.width / 2 : min(max(x, half), Rules.width - half)
        labels[nextLabel].age = 0
        labels[nextLabel].life = life
        labels[nextLabel].y = y
        labels[nextLabel].isBanner = isBanner
        nextLabel = (nextLabel + 1) % labels.count
    }

    func clear() {
        particles.removeAll(keepingCapacity: true)
        for node in particleNodes { node.isHidden = true }
        for i in rings.indices { rings[i].node.isHidden = true }
        for i in boxes.indices { boxes[i].node.isHidden = true }
        for i in labels.indices { labels[i].node.isHidden = true }
    }

    // MARK: Moving

    func update(_ dt: Double) {
        updateParticles(dt)
        for i in rings.indices { update(&rings[i], dt) }
        for i in boxes.indices { update(&boxes[i], dt) }
        for i in labels.indices where !labels[i].node.isHidden {
            labels[i].age += dt
            let share = labels[i].age / labels[i].life
            let node = labels[i].node
            if share >= 1 { node.isHidden = true; continue }
            let rise = 1 - pow(1 - min(1, share * 1.4), 3)
            node.position.y = Rules.height - labels[i].y + 40 * rise
            node.alpha = share < 0.7 ? 1 : 1 - (share - 0.7) / 0.3
            node.setScale(share < 0.12 ? 0.6 + share / 0.12 * 0.4 : 1)
        }
    }

    private func updateParticles(_ dt: Double) {
        var i = 0
        while i < particles.count {
            particles[i].age += dt
            if particles[i].age >= particles[i].life {
                let last = particles.count - 1
                particleNodes[i].isHidden = true
                particles.swapAt(i, last)
                particleNodes.swapAt(i, last)
                particles.removeLast()
                continue
            }
            particles[i].vy += particles[i].gravity * dt
            particles[i].vx *= 1 - dt * 1.5
            particles[i].x += particles[i].vx * dt
            particles[i].y += particles[i].vy * dt
            particles[i].angle += particles[i].spin * dt
            let p = particles[i]
            let node = particleNodes[i]
            node.position = CGPoint(x: p.x, y: Rules.height - p.y)
            node.alpha = 1 - p.age / p.life
            node.zRotation = p.angle
            node.size = CGSize(width: p.size, height: p.size)
            i += 1
        }
    }

    private func update(_ ring: inout Ring, _ dt: Double) {
        guard !ring.node.isHidden else { return }
        ring.age += dt
        let share = ring.age / ring.life
        if share >= 1 { ring.node.isHidden = true; return }
        let eased = 1 - pow(1 - share, 3)
        let size = ring.from + (ring.to - ring.from) * eased
        ring.node.size = CGSize(width: size, height: size)
        ring.node.alpha = 0.85 * (1 - share)
    }
}
