import GameCore
import SpriteKit

/// Draws frames. It asks for one per display refresh and changes nothing in the game.
final class FieldScene: SKScene {
    /// Supplies the next frame. The argument is the display time.
    var nextFrame: ((TimeInterval) -> Frame)?
    /// Keeps 600 particles on screen, for the speed test.
    var isStressed = false

    private let theme = Theme.phosphor
    private var layout: FieldLayout?
    private var displayScale: CGFloat = 0

    private let backdrop = SKSpriteNode()
    private let crt = SKSpriteNode()
    private let flash = SKSpriteNode(color: .white, size: .zero)
    private let world = SKNode()
    private var origin = CGPoint.zero

    private var sprites: Sprites?
    private var effects: Effects?
    private var brickNodes: [SKSpriteNode] = []
    private var crackNodes: [SKSpriteNode] = []
    private var restNodes: [SKSpriteNode] = []
    private var ballNodes: [SKSpriteNode] = []
    private var trailNodes: [[SKSpriteNode]] = []
    private var trails: [[CGPoint]] = []
    private var beamNodes: [SKSpriteNode] = []
    private var capsuleNodes: [SKSpriteNode] = []
    private let paddleNode = SKSpriteNode()
    private let paddleGlow = SKSpriteNode()

    private var shownGame: Int?
    /// Set when the screen changes size, which redraws the wall without restarting its entrance.
    private var needsWall = true
    private var gameAge = 0.0
    private var punches: [Double] = []
    private var lastTime: TimeInterval?
    private var shake = 0.0
    private var flashAlpha = 0.0
    private var paddleKick = 0.0
    private var mergePoints = 0
    private var fireworksLeft = 0
    private var fireworkClock = 0.0

    private static let trailLength = 14
    /// Dots this close together read as one line, at any frame rate.
    private static let trailSpacing = 7.0
    private var reducesMotion: Bool { UIAccessibility.isReduceMotionEnabled }

    override func didMove(to view: SKView) {
        backgroundColor = Palette.glass
        anchorPoint = .zero
        scaleMode = .resizeFill
        guard world.parent == nil else { return }
        backdrop.anchorPoint = .zero
        backdrop.zPosition = -100
        backdrop.blendMode = .replace
        crt.anchorPoint = .zero
        crt.zPosition = 200
        flash.anchorPoint = .zero
        flash.zPosition = 150
        flash.alpha = 0
        for node in [backdrop, world, flash, crt] { addChild(node) }
    }

    func apply(_ layout: FieldLayout, displayScale: CGFloat) {
        guard layout != self.layout || displayScale != self.displayScale, layout.size.width > 1 else { return }
        self.layout = layout
        self.displayScale = displayScale
        size = layout.size
        backdrop.texture = SKTexture(image: Backdrop.image(layout: layout, theme: theme, displayScale: displayScale))
        backdrop.size = layout.size
        crt.texture = SKTexture(image: Backdrop.crt(size: layout.size, displayScale: displayScale))
        crt.size = layout.size
        flash.size = layout.size
        origin = CGPoint(x: layout.field.minX, y: layout.size.height - layout.field.maxY)
        world.position = origin
        world.setScale(layout.scale)
        buildNodes(density: layout.scale * displayScale)
        needsWall = true
    }

    // MARK: Nodes

    private func buildNodes(density: CGFloat) {
        world.removeAllChildren()
        let sprites = Sprites(theme: theme, density: density)
        let effects = Effects(sprites: sprites)
        self.sprites = sprites
        self.effects = effects
        world.addChild(effects.node)

        paddleGlow.texture = sprites.glow
        paddleGlow.color = theme.accent
        paddleGlow.colorBlendFactor = 1
        paddleGlow.blendMode = .add
        paddleGlow.zPosition = 9
        paddleNode.texture = sprites.paddle
        paddleNode.zPosition = 10
        world.addChild(paddleGlow)
        world.addChild(paddleNode)

        ballNodes = pool(Rules.maxBalls, sprites.ball, size: Sprites.ballSize, z: 21)
        beamNodes = pool(Rules.maxBalls, sprites.beam, size: .zero, z: 8, glowing: Palette.pull)
        trailNodes = (0..<Rules.maxBalls).map { _ in
            pool(Self.trailLength, sprites.glow, size: .zero, z: 20, glowing: theme.accent)
        }
        trails = Array(repeating: [], count: Rules.maxBalls)
        capsuleNodes = pool(3, sprites.bricks[1], size: Sprites.capsuleSize, z: 15)
        brickNodes = []
        crackNodes = []
        restNodes = []
    }

    private func pool(_ count: Int, _ texture: SKTexture, size: CGSize, z: CGFloat, glowing: UIColor? = nil) -> [SKSpriteNode] {
        (0..<count).map { _ in
            let node = SKSpriteNode(texture: texture, size: size)
            node.zPosition = z
            node.isHidden = true
            if let glowing {
                node.color = glowing
                node.colorBlendFactor = 1
                node.blendMode = .add
            }
            world.addChild(node)
            return node
        }
    }

    private func buildWall(for game: Game) {
        guard let sprites else { return }
        for node in brickNodes + crackNodes + restNodes { node.removeFromParent() }
        restNodes = pool(game.restTiles.count, sprites.rest, size: Sprites.brickSize, z: 1)
        for (node, tile) in zip(restNodes, game.restTiles) {
            node.position = point(tile.x + Rules.cell / 2, tile.y + Rules.cell / 2)
            node.isHidden = false
        }
        brickNodes = pool(game.bricks.count, sprites.bricks[1], size: Sprites.brickSize, z: 5)
        crackNodes = pool(game.bricks.count, sprites.crackLight, size: Sprites.brickSize, z: 6)
        punches = Array(repeating: 0, count: game.bricks.count)
    }

    private func resetEffects(_ effects: Effects) {
        for i in trails.indices { trails[i].removeAll(keepingCapacity: true) }
        effects.clear()
        gameAge = 0
        mergePoints = 0
        fireworksLeft = 0
        shake = 0
        flashAlpha = 0
    }

    private func point(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: x, y: Rules.height - y)
    }

    // MARK: Drawing

    override func update(_ currentTime: TimeInterval) {
        guard let frame = nextFrame?(currentTime), let sprites, let effects, let layout else { return }
        let elapsed = min(max(currentTime - (lastTime ?? currentTime), 0), 0.1)
        lastTime = currentTime
        if shownGame != frame.gameNumber {
            shownGame = frame.gameNumber
            needsWall = true
            resetEffects(effects)
            // A saved game opens on the pause screen, so its wall is already standing.
            if !frame.isRunning { gameAge = 10 }
        }
        if needsWall {
            needsWall = false
            buildWall(for: frame.game)
        }
        let dt = frame.isRunning || frame.game.isFinished ? elapsed : 0
        gameAge += dt
        effects.isCalm = reducesMotion && !isStressed
        for event in frame.events { show(event, in: frame.game, effects) }
        if isStressed { effects.fill() }

        drawWall(frame.game, sprites, dt)
        drawPaddle(frame.game, blend: frame.blend, sprites, dt)
        drawBalls(frame.game, blend: frame.blend, sprites, effects, dt)
        drawCapsules(frame.game, blend: frame.blend, sprites)
        launchFireworks(effects, dt)
        effects.update(dt)

        shake = max(0, shake - dt * 44)
        let wobble = reducesMotion || dt == 0 ? 0 : shake * layout.scale
        world.position = CGPoint(x: origin.x + .random(in: -1...1) * wobble, y: origin.y + .random(in: -1...1) * wobble)
        flashAlpha = max(0, flashAlpha - dt * 1.8)
        flash.alpha = reducesMotion ? min(flashAlpha, 0.12) : flashAlpha
    }

    private func drawWall(_ game: Game, _ sprites: Sprites, _ dt: Double) {
        let restAlpha: CGFloat = game.phase == .playing || game.phase == .respawning ? 1 : 0.35
        for (node, tile) in zip(restNodes, game.restTiles) {
            node.alpha = (tile.isCollected ? 0.25 : 0.8 + 0.2 * sin(gameAge * 2 + Double(tile.id))) * restAlpha
        }
        for brick in game.bricks {
            let node = brickNodes[brick.id]
            let crack = crackNodes[brick.id]
            guard brick.isAlive else {
                node.isHidden = true
                crack.isHidden = true
                continue
            }
            punches[brick.id] = max(0, punches[brick.id] - dt * 7)
            // The wall pops in week by week, like the year filling up.
            let age = gameAge - Double(brick.id) * 0.7 / Double(game.brickCount)
            let entrance = reducesMotion ? 1 : age <= 0 ? 0.001 : overshoot(min(1, age / 0.22))
            let waiting = game.phase == .squash && !reducesMotion ? 0.05 * sin(gameAge * 9) : 0
            node.isHidden = false
            node.texture = brick.isGold ? sprites.gold : sprites.bricks[brick.shade]
            node.position = point(brick.centerX, brick.centerY)
            node.position.y += punches[brick.id] * 7
            node.setScale(entrance + waiting + punches[brick.id] * 0.1)
            let damage = Double(brick.maxHits - brick.hitsLeft) / Double(brick.maxHits)
            crack.isHidden = damage == 0
            if damage > 0 {
                crack.texture = damage > 0.5 ? sprites.crackHeavy : sprites.crackLight
                crack.position = node.position
                crack.setScale(node.xScale)
            }
        }
    }

    private func overshoot(_ t: Double) -> Double {
        let c = 1.70158
        return 1 + (c + 1) * pow(t - 1, 3) + c * pow(t - 1, 2)
    }

    private func drawPaddle(_ game: Game, blend: Double, _ sprites: Sprites, _ dt: Double) {
        let paddle = game.paddle
        paddleKick = max(0, paddleKick - dt * 6)
        let x = paddle.previousX + (paddle.x - paddle.previousX) * blend
        let position = point(x, Rules.paddleY + Rules.paddleHeight / 2 + paddleKick * 5)
        paddleNode.position = position
        paddleNode.texture = paddle.width > (Rules.paddleWidth + Rules.widePaddleWidth) / 2 ? sprites.widePaddle : sprites.paddle
        paddleNode.size = CGSize(
            width: paddle.width + 2 * Sprites.paddleMargin + paddleKick * 10,
            height: Sprites.paddleHeight - paddleKick * 4
        )
        paddleNode.alpha = game.phase == .respawning ? 0.45 + 0.3 * sin(gameAge * 28) : 1
        paddleGlow.position = position
        paddleGlow.color = game.pullTime > 0 ? Palette.pull : game.fireTime > 0 ? PowerUp.fireball.color : theme.accent
        paddleGlow.size = CGSize(width: paddle.width * 2.1, height: 130)
        paddleGlow.alpha = 0.22 + paddleKick * 0.4 + (game.pullTime > 0 ? 0.3 : 0)
    }

    private func drawBalls(_ game: Game, blend: Double, _ sprites: Sprites, _ effects: Effects, _ dt: Double) {
        let isBurning = game.fireTime > 0

        for i in ballNodes.indices {
            guard i < game.balls.count else {
                ballNodes[i].isHidden = true
                beamNodes[i].isHidden = true
                trails[i].removeAll(keepingCapacity: true)
                for node in trailNodes[i] { node.isHidden = true }
                continue
            }
            let ball = game.balls[i]
            let place = point(
                ball.previousX + (ball.x - ball.previousX) * blend,
                ball.previousY + (ball.y - ball.previousY) * blend
            )
            let node = ballNodes[i]
            node.isHidden = false
            node.texture = isBurning ? sprites.fireBall : sprites.ball
            node.position = place

            if extendTrail(i, to: place), isBurning, !ball.isStuck {
                effects.ember(x: place.x, y: Rules.height - place.y)
            }
            drawTrail(i, color: game.pullTime > 0 ? Palette.pull : isBurning ? PowerUp.fireball.color : theme.accent)
            drawBeam(i, to: place, isPulling: game.pullTime > 0 && !ball.isStuck, strength: game.pullTime / Rules.pullTime)
        }
    }

    /// Adds evenly spaced dots up to `place`. Returns false while the ball has barely moved.
    private func extendTrail(_ index: Int, to place: CGPoint) -> Bool {
        guard let last = trails[index].last else {
            trails[index].append(place)
            return false
        }
        let distance = hypot(place.x - last.x, place.y - last.y)
        if distance > 120 {
            // Another ball took this slot, so its trail starts fresh.
            trails[index].removeAll(keepingCapacity: true)
            trails[index].append(place)
            return false
        }
        let dots = Int(distance / Self.trailSpacing)
        guard dots > 0 else { return false }
        for dot in 1...dots {
            let share = Double(dot) * Self.trailSpacing / distance
            trails[index].append(CGPoint(x: last.x + (place.x - last.x) * share, y: last.y + (place.y - last.y) * share))
        }
        trails[index].removeFirst(max(0, trails[index].count - Self.trailLength))
        return true
    }

    private func drawTrail(_ index: Int, color: UIColor) {
        for (step, node) in trailNodes[index].enumerated() {
            guard step < trails[index].count else { node.isHidden = true; continue }
            let share = CGFloat(step + 1) / CGFloat(trails[index].count)
            let width = Rules.ballRadius * 2 * (0.4 + share * 1.1)
            node.isHidden = false
            node.color = color
            node.position = trails[index][step]
            node.size = CGSize(width: width, height: width)
            node.alpha = share * share * 0.5
        }
    }

    private func drawBeam(_ index: Int, to ball: CGPoint, isPulling: Bool, strength: Double) {
        let node = beamNodes[index]
        node.isHidden = !isPulling
        guard isPulling else { return }
        let from = paddleNode.position
        let dx = ball.x - from.x
        let dy = ball.y - from.y
        node.position = CGPoint(x: from.x + dx / 2, y: from.y + dy / 2)
        node.size = CGSize(width: hypot(dx, dy), height: 10)
        node.zRotation = atan2(dy, dx)
        node.alpha = 0.15 + 0.5 * strength
    }

    private func drawCapsules(_ game: Game, blend: Double, _ sprites: Sprites) {
        for (i, node) in capsuleNodes.enumerated() {
            guard i < game.capsules.count else { node.isHidden = true; continue }
            let capsule = game.capsules[i]
            node.isHidden = false
            node.texture = sprites.capsules[capsule.kind]
            node.position = point(capsule.x, capsule.previousY + (capsule.y - capsule.previousY) * blend)
            node.setScale(1 + 0.05 * sin(gameAge * 8 + Double(i)))
        }
    }

    // MARK: Events

    private func show(_ event: GameEvent, in game: Game, _ effects: Effects) {
        switch event {
        case .paddleHit(let x, _):
            paddleKick = 1
            effects.sparks(x: x, y: Rules.paddleY, color: theme.accent.lighter(0.5), count: 4)
        case .wallHit(let x, let y):
            effects.sparks(x: x, y: y, color: theme.accent, count: 2)
        case .brickHit(let id, _):
            let brick = game.bricks[id]
            punches[id] = 1
            effects.burst(x: brick.centerX, y: brick.centerY, color: color(of: brick), count: 4, power: 0.6)
            effects.boxRing(x: brick.centerX, y: brick.centerY, color: .white)
            jolt(0.8)
        case .brickBroken(let id, let combo, let points, _):
            // A merge breaks everything in one spot, so its points are added up and shown once.
            let isMerging = game.phase == .merging || game.phase == .clearing
            if isMerging { mergePoints += points }
            showBreak(game.bricks[id], combo: combo, points: isMerging ? nil : points, effects)
        case .restCollected(let id):
            let tile = game.restTiles[id]
            let x = tile.x + Rules.cell / 2, y = tile.y + Rules.cell / 2
            effects.ring(x: x, y: y, color: Palette.pull, radius: 30, life: 0.35)
            effects.sparks(x: x, y: y, color: Palette.pull, count: 3)
        case .pulled:
            effects.ring(x: game.paddle.x, y: Rules.paddleY, color: Palette.pull, radius: 120)
            effects.text("git pull", x: game.paddle.x, y: Rules.paddleY - 60, color: Palette.pull, size: 24, life: 0.7)
        case .capsuleCaught(let kind, let x):
            let callout = kind.callout
            effects.banner(callout.joke, callout.name, y: 820, color: kind.color, size: 48)
            effects.ring(x: x, y: Rules.paddleY, color: kind.color, radius: 90)
            effects.burst(x: x, y: Rules.paddleY, color: kind.color, count: 14)
            flash(kind.color, 0.2)
        case .lifeLost(let left):
            let message = left == 0 ? "game over" : left == 1 ? "last ball!" : "\(left) balls left"
            effects.banner(message, y: 820, color: Palette.rose, size: 40)
            jolt(14)
            flash(Palette.rose, 0.32)
        case .squashStarted:
            effects.banner("squash merge!", "One hit merges the rest", y: 700, color: Palette.gold, size: 56, life: 1.8)
            flash(Palette.gold, 0.14)
        case .mergeStarted:
            jolt(8)
            flash(.white, 0.25)
        case .cleared:
            celebrate(effects)
        case .launched, .pullCharged, .pullDenied, .capsuleDropped, .ballLost, .gameOver:
            break
        }
    }

    private func showBreak(_ brick: Game.Brick, combo: Int, points: Int?, _ effects: Effects) {
        let color = color(of: brick)
        let x = brick.centerX, y = brick.centerY
        effects.burst(x: x, y: y, color: color, count: 8 + brick.maxHits * 3, power: 1 + Double(brick.maxHits) * 0.12)
        effects.burst(x: x, y: y, color: color.lighter(0.4), count: 4, power: 0.7)
        effects.sparks(x: x, y: y, color: .white, count: 4)
        effects.boxRing(x: x, y: y, color: color.lighter(0.6))
        effects.ring(x: x, y: y, color: color, radius: brick.isGold ? 110 : 34 + Double(brick.maxHits) * 7)
        if let points {
            let size: CGFloat = brick.isGold ? 40 : combo >= 12 ? 32 : 24
            effects.text("+\(points)", x: x, y: brick.y, color: brick.isGold ? Palette.gold : color.lighter(0.5), size: size)
        }
        if brick.isGold {
            effects.banner("Best day!", y: 640, color: Palette.gold, size: 40)
            flash(Palette.gold, 0.3)
        }
        jolt(1.5 + Double(brick.maxHits) * 0.8)
    }

    private func celebrate(_ effects: Effects) {
        let x = Rules.width / 2, y = Rules.wallTop + 170
        for i in 0..<3 { effects.ring(x: x, y: y, color: i == 0 ? .white : theme.accent, radius: 160 + Double(i) * 110, life: 0.8) }
        for color in [theme.accent, Palette.gold, Palette.rose, Palette.pull] {
            effects.burst(x: x, y: y, color: color, count: 45, power: 2.6)
        }
        if mergePoints > 0 {
            effects.banner("+\(mergePoints.formatted())", y: y, color: Palette.gold, size: 64, life: 1.6)
        }
        fireworksLeft = reducesMotion ? 0 : 7
        fireworkClock = 0.25
        flash(.white, 0.4)
        jolt(12)
    }

    private func launchFireworks(_ effects: Effects, _ dt: Double) {
        guard fireworksLeft > 0 else { return }
        fireworkClock -= dt
        guard fireworkClock <= 0 else { return }
        fireworkClock = 0.17
        fireworksLeft -= 1
        let x = Double.random(in: 120...600), y = Double.random(in: 160...620)
        let color = [theme.accent, Palette.gold, Palette.rose, Palette.pull].randomElement()!
        effects.burst(x: x, y: y, color: color, count: 26, power: 1.7)
        effects.ring(x: x, y: y, color: color, radius: 80, life: 0.5)
    }

    private func color(of brick: Game.Brick) -> UIColor {
        brick.isGold ? Palette.gold : theme.cells[brick.level]
    }

    private func jolt(_ amount: Double) {
        shake = min(18, shake + amount)
    }

    private func flash(_ color: UIColor, _ strength: Double) {
        flash.color = color
        flashAlpha = max(flashAlpha, strength)
    }
}
