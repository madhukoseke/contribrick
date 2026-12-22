public enum PowerUp: String, Sendable, CaseIterable {
    case multiball, fireball, widePaddle, extraLife

    var weight: Double {
        switch self {
        case .multiball: 34
        case .fireball: 26
        case .widePaddle: 30
        case .extraLife: 10
        }
    }
}

/// What the player can do. Positions are whole sixteenths of a unit, so a recorded input
/// is exactly the input that was played.
public enum Input: Sendable, Equatable, Codable {
    case move(sixteenths: Int32)
    case launch
    case pull

    public static func move(to x: Double) -> Input {
        .move(sixteenths: Int32((min(max(x, 0), Rules.width) * 16).rounded()))
    }
}

/// What just happened, for sound, haptics and effects. The simulation never calls those itself.
public enum GameEvent: Sendable, Equatable {
    case launched
    case paddleHit(x: Double, offset: Double)
    case wallHit(x: Double, y: Double)
    case brickHit(id: Int, combo: Int)
    case brickBroken(id: Int, combo: Int, points: Int, byFire: Bool)
    case restCollected(id: Int)
    case pullCharged(pulls: Int)
    case pulled
    case pullDenied
    case capsuleDropped(PowerUp)
    case capsuleCaught(PowerUp, x: Double)
    case ballLost(x: Double)
    case lifeLost(remaining: Int)
    case squashStarted(bricks: Int)
    case mergeStarted(bricks: Int)
    case cleared
    case gameOver
}

/// The whole game as a value. The same board, seed and inputs always give the same result,
/// on every device.
public struct Game: Sendable {
    public enum Phase: Sendable, Equatable {
        case playing
        /// The last bricks have slid together. One hit merges them.
        case squash
        case merging
        /// The wall is gone and the celebration is running.
        case clearing
        /// A ball was lost and the next one is on its way.
        case respawning
        case cleared
        case over
    }

    public struct Brick: Sendable, Identifiable {
        public let id: Int
        public let row: Int
        public let level: Int
        public let isGold: Bool
        public let maxHits: Int
        /// The brightness to show, 1 to 4. Every hit dims a brick by one.
        public var shade: Int { max(1, level - (maxHits - hitsLeft)) }
        public internal(set) var hitsLeft: Int
        /// Top-left corner.
        public internal(set) var x: Double
        public internal(set) var y: Double
        public internal(set) var isAlive = true
        var slide: Slide?

        public var centerX: Double { x + Rules.cell / 2 }
        public var centerY: Double { y + Rules.cell / 2 }
    }

    struct Slide: Sendable {
        let fromX, fromY, toX, toY: Double
    }

    public struct RestTile: Sendable, Identifiable {
        public let id: Int
        public let x: Double
        public let y: Double
        public internal(set) var isCollected = false
    }

    public struct Ball: Sendable {
        public internal(set) var x: Double
        public internal(set) var y: Double
        public internal(set) var previousX: Double
        public internal(set) var previousY: Double
        public internal(set) var vx = 0.0
        public internal(set) var vy = 0.0
        public internal(set) var isStuck = false
        var offset = 0.0
    }

    public struct Capsule: Sendable {
        public let kind: PowerUp
        public let x: Double
        public internal(set) var y: Double
        public internal(set) var previousY: Double
        var speed = 150.0
    }

    public struct Paddle: Sendable {
        public internal(set) var x = Rules.width / 2
        public internal(set) var previousX = Rules.width / 2
        public internal(set) var width = Rules.paddleWidth
        var target = Rules.width / 2
    }

    public struct Result: Sendable, Equatable {
        public let stars: Int
        public let score: Int
        public let clearBonus: Int
        public let perfectBonus: Int
        public let comboBonus: Int
        public var total: Int { score + clearBonus + perfectBonus + comboBonus }
    }

    struct Area: Sendable {
        var minX, minY, maxX, maxY: Double
        var centerX: Double { (minX + maxX) / 2 }
        var centerY: Double { (minY + maxY) / 2 }
    }

    // MARK: State

    public let board: Board
    public let brickCount: Int
    public private(set) var phase = Phase.playing
    public private(set) var phaseTime = 0.0
    public private(set) var tick = 0
    public private(set) var bricks: [Brick] = []
    public private(set) var restTiles: [RestTile] = []
    public private(set) var balls: [Ball] = []
    public private(set) var capsules: [Capsule] = []
    public private(set) var paddle = Paddle()
    public private(set) var score = 0
    public private(set) var lives = Rules.startingLives
    public private(set) var livesLost = 0
    public private(set) var bricksLeft: Int
    public private(set) var combo = 0
    public private(set) var bestCombo = 0
    public private(set) var multiplier = 1
    public private(set) var fireTime = 0.0
    public private(set) var wideTime = 0.0
    public private(set) var pulls = Rules.startingPulls
    public private(set) var pullTime = 0.0

    private var random: SeededRandom
    private var comboTime = 0.0
    private var brokenSinceLife = 0
    private var brokenSinceDrop = 0
    private var mergeQueue: [Int] = []
    private var mergeTime = 0.0
    /// Keeps running across a lost ball, unlike `phaseTime`, so the slide never replays.
    private var squashTime = 0.0
    private var cluster = Area(minX: 0, minY: 0, maxX: 0, maxY: 0)
    private let squashThreshold: Int
    private var events: [GameEvent] = []

    public init(board: Board, seed: UInt32) {
        self.init(board: board, seed: seed, squash: true)
    }

    /// `squash: false` plays the classic endless ending. Tests use it to measure the difference.
    init(board: Board, seed: UInt32, squash: Bool) {
        self.board = board
        random = SeededRandom(seed: seed)
        let wallWidth = Double(board.columns) * Rules.pitch - (Rules.pitch - Rules.cell)
        let startX = ((Rules.width - wallWidth) / 2).rounded()
        var bricks: [Brick] = []
        var tiles: [RestTile] = []
        board.forEachCell { column, row, cell in
            let x = startX + Double(column) * Rules.pitch
            let y = Rules.wallTop + Double(row) * Rules.pitch
            switch cell {
            case .rest:
                tiles.append(RestTile(id: tiles.count, x: x, y: y))
            case .brick(let level, let gold):
                let hits = gold ? Rules.goldHits : Rules.hits[level]
                bricks.append(Brick(
                    id: bricks.count, row: row, level: level, isGold: gold,
                    maxHits: hits, hitsLeft: hits, x: x, y: y
                ))
            }
        }
        self.bricks = bricks
        restTiles = tiles
        brickCount = bricks.count
        bricksLeft = bricks.count
        let share = Int((Double(bricks.count) * Rules.squashShare).rounded(.up))
        squashThreshold = squash ? min(max(Rules.squashMinimum, share), bricks.count - 1) : 0
        addBall()
    }

    // MARK: Reading

    public var isFinished: Bool { phase == .cleared || phase == .over }
    public var hasStuckBall: Bool { balls.contains { $0.isStuck } }

    /// True for the last moment before a ball reaches the merged bricks. Slow time down here.
    public var isFinalApproach: Bool {
        phase == .squash && balls.contains { !$0.isStuck && secondsToCluster($0) <= Rules.approachTime }
    }

    public var result: Result {
        let won = phase == .cleared || phase == .clearing
        return Result(
            stars: won ? max(1, 3 - livesLost) : 0,
            score: score,
            clearBonus: won ? 500 + 20 * brickCount : 0,
            perfectBonus: won && livesLost == 0 ? 2000 : 0,
            comboBonus: won ? bestCombo * 50 : 0
        )
    }

    /// A fingerprint of everything that matters. Equal fingerprints mean the replay matched.
    public var fingerprint: UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        func mix(_ value: UInt64) { hash = (hash ^ value) &* 0x0000_0100_0000_01b3 }
        mix(UInt64(tick))
        mix(UInt64(score))
        mix(UInt64(lives))
        mix(paddle.x.bitPattern)
        mix(pulls.bitPattern)
        for ball in balls {
            mix(ball.x.bitPattern)
            mix(ball.y.bitPattern)
            mix(ball.vx.bitPattern)
            mix(ball.vy.bitPattern)
        }
        for brick in bricks { mix(UInt64(brick.isAlive ? brick.hitsLeft : 0)) }
        return hash
    }

    /// Hands over the events since the last call.
    public mutating func takeEvents() -> [GameEvent] {
        defer { events.removeAll(keepingCapacity: true) }
        return events
    }

    // MARK: Input

    public mutating func apply(_ input: Input) {
        switch input {
        case .move(let sixteenths): paddle.target = Double(sixteenths) / 16
        case .launch: launch()
        case .pull: pull()
        }
    }

    private mutating func launch() {
        guard phase != .respawning, !isFinished else { return }
        var launched = false
        for i in balls.indices where balls[i].isStuck {
            let share = clamp(balls[i].offset / (paddle.width / 2), -1, 1)
            let angle = share * 0.45 + random.next(in: -0.08...0.08)
            balls[i].vx = DetMath.sin(angle) * speed
            balls[i].vy = -DetMath.cos(angle) * speed
            balls[i].isStuck = false
            launched = true
        }
        if launched { events.append(.launched) }
    }

    private mutating func pull() {
        guard phase == .playing || phase == .squash, balls.contains(where: { !$0.isStuck }) else { return }
        guard pulls >= 1 else {
            events.append(.pullDenied)
            return
        }
        guard pullTime <= 0 else { return }
        pulls -= 1
        pullTime = Rules.pullTime
        events.append(.pulled)
    }

    // MARK: Step

    /// Moves the game forward by exactly `Rules.step` seconds.
    public mutating func step() {
        guard !isFinished else { return }
        let dt = Rules.step
        tick += 1
        phaseTime += dt
        movePaddle(dt)
        runTimers(dt)
        moveBalls(dt)
        moveCapsules(dt)
        runPhase(dt)
    }

    private mutating func movePaddle(_ dt: Double) {
        let targetWidth = wideTime > 0 ? Rules.widePaddleWidth : Rules.paddleWidth
        paddle.width += (targetWidth - paddle.width) * min(1, dt * 10)
        paddle.previousX = paddle.x
        let next = paddle.x + (paddle.target - paddle.x) * Rules.paddleFollow
        paddle.x = clamp(next, Rules.left + paddle.width / 2, Rules.right - paddle.width / 2)
    }

    private mutating func runTimers(_ dt: Double) {
        fireTime = max(0, fireTime - dt)
        wideTime = max(0, wideTime - dt)
        pullTime = max(0, pullTime - dt)
        if comboTime > 0 {
            comboTime -= dt
            if comboTime <= 0 {
                combo = 0
                multiplier = 1
            }
        }
        if phase == .playing || phase == .squash, balls.contains(where: { !$0.isStuck }) {
            chargePull(Rules.pullPerSecond * dt)
        }
    }

    private mutating func chargePull(_ amount: Double) {
        let before = Int(pulls)
        pulls = min(Rules.maxPulls, pulls + amount)
        if Int(pulls) > before { events.append(.pullCharged(pulls: Int(pulls))) }
    }

    private mutating func runPhase(_ dt: Double) {
        switch phase {
        case .playing:
            if balls.isEmpty { loseLife() }
        case .squash:
            slideBricks(dt)
            if balls.isEmpty { loseLife() }
        case .merging:
            slideBricks(dt)
            mergeTime -= dt
            if mergeTime <= 0, let next = mergeQueue.popLast() {
                mergeTime += Rules.mergeInterval
                breakBrick(next, byFire: false)
            }
        case .clearing:
            if phaseTime >= Rules.clearingTime {
                enter(.cleared)
            }
        case .respawning:
            if phaseTime >= Rules.respawnTime {
                if lives > 0 {
                    // Losing a ball during the squash keeps the bricks merged.
                    enter(bricksLeft <= squashThreshold ? .squash : .playing)
                    addBall()
                } else {
                    enter(.over)
                    events.append(.gameOver)
                }
            }
        case .cleared, .over:
            break
        }
    }

    private mutating func enter(_ next: Phase) {
        phase = next
        phaseTime = 0
    }

    private mutating func addBall() {
        let offset = random.next(in: -14...14)
        let x = paddle.x + offset
        let y = Rules.paddleY - Rules.ballRadius - 1
        balls = [Ball(x: x, y: y, previousX: x, previousY: y, isStuck: true, offset: offset)]
    }

    private mutating func loseLife() {
        lives -= 1
        livesLost += 1
        brokenSinceLife = 0
        fireTime = 0
        wideTime = 0
        pullTime = 0
        combo = 0
        comboTime = 0
        multiplier = 1
        capsules.removeAll()
        enter(.respawning)
        events.append(.lifeLost(remaining: lives))
    }

    // MARK: Balls

    private var speed: Double {
        Rules.baseSpeed * (1 + min(Rules.maxSpeedGain, Rules.speedGainPerBrick * Double(brokenSinceLife)))
    }

    private mutating func moveBalls(_ dt: Double) {
        for i in balls.indices.reversed() {
            var ball = balls[i]
            ball.previousX = ball.x
            ball.previousY = ball.y
            if advance(&ball, dt) {
                balls[i] = ball
            } else {
                balls.remove(at: i)
                events.append(.ballLost(x: ball.x))
            }
        }
    }

    /// Returns false once the ball has left the field.
    private mutating func advance(_ ball: inout Ball, _ dt: Double) -> Bool {
        let radius = Rules.ballRadius
        if ball.isStuck {
            let reach = paddle.width / 2 - 8
            ball.offset = clamp(ball.offset, -reach, reach)
            ball.x = paddle.x + ball.offset
            ball.y = Rules.paddleY - radius - 1
            return true
        }

        if pullTime > 0 {
            steer(&ball, toX: paddle.x, toY: Rules.paddleY, by: Rules.pullTurnRate * dt)
        } else if phase == .squash, ball.vy < 0, ball.y > cluster.maxY {
            let rate = min(Rules.squashHomingMax, Rules.squashHomingStart + Rules.squashHomingGain * squashTime)
            steer(&ball, toX: cluster.centerX, toY: cluster.centerY, by: rate * dt)
        }

        let previousY = ball.y
        ball.x += ball.vx * dt
        ball.y += ball.vy * dt

        if ball.x - radius < Rules.left {
            ball.x = Rules.left + radius
            ball.vx = abs(ball.vx)
            keepMovingVertically(&ball)
            events.append(.wallHit(x: ball.x, y: ball.y))
        } else if ball.x + radius > Rules.right {
            ball.x = Rules.right - radius
            ball.vx = -abs(ball.vx)
            keepMovingVertically(&ball)
            events.append(.wallHit(x: ball.x, y: ball.y))
        }
        if ball.y - radius < Rules.top {
            ball.y = Rules.top + radius
            ball.vy = abs(ball.vy)
            events.append(.wallHit(x: ball.x, y: ball.y))
        }

        bounceOffPaddle(&ball, previousY: previousY)
        if phase == .playing || phase == .squash {
            collectRestTiles(under: ball)
            bounceOffBricks(&ball)
        }
        setSpeed(&ball, pullTime > 0 ? speed * Rules.pullSpeedUp : speed)
        return ball.y - radius < Rules.height + 10
    }

    private mutating func bounceOffPaddle(_ ball: inout Ball, previousY: Double) {
        let radius = Rules.ballRadius
        let half = paddle.width / 2
        guard ball.vy > 0,
              ball.y + radius >= Rules.paddleY,
              previousY + radius <= Rules.paddleY + Rules.paddleHeight * 0.6,
              abs(ball.x - paddle.x) <= half + radius
        else { return }
        let share = clamp((ball.x - paddle.x) / half, -1, 1)
        let angle = share * Rules.maxBounceAngle
        ball.vx = DetMath.sin(angle) * speed
        ball.vy = -DetMath.cos(angle) * speed
        ball.y = Rules.paddleY - radius - 0.5
        pullTime = 0
        events.append(.paddleHit(x: ball.x, offset: share))
    }

    private mutating func collectRestTiles(under ball: Ball) {
        guard phase == .playing else { return }
        for i in restTiles.indices where !restTiles[i].isCollected {
            let tile = restTiles[i]
            guard ball.x >= tile.x, ball.x <= tile.x + Rules.cell,
                  ball.y >= tile.y, ball.y <= tile.y + Rules.cell
            else { continue }
            restTiles[i].isCollected = true
            events.append(.restCollected(id: tile.id))
            chargePull(Rules.pullPerRestTile)
        }
    }

    private mutating func bounceOffBricks(_ ball: inout Ball) {
        let radius = Rules.ballRadius
        let cell = Rules.cell
        let burning = fireTime > 0
        var best: (index: Int, nx: Double, ny: Double, depth: Double)?
        for i in bricks.indices where bricks[i].isAlive {
            let brick = bricks[i]
            guard ball.x + radius > brick.x, ball.x - radius < brick.x + cell,
                  ball.y + radius > brick.y, ball.y - radius < brick.y + cell
            else { continue }
            let dx = ball.x - clamp(ball.x, brick.x, brick.x + cell)
            let dy = ball.y - clamp(ball.y, brick.y, brick.y + cell)
            let squared = dx * dx + dy * dy
            if squared >= radius * radius { continue }
            if burning && phase == .playing {
                hitBrick(i, byFire: true)
                continue
            }
            let push: (nx: Double, ny: Double, depth: Double)
            if squared > 1e-9 {
                let distance = squared.squareRoot()
                push = (dx / distance, dy / distance, radius - distance)
            } else {
                push = shortestWayOut(of: brick, for: ball)
            }
            if best == nil || push.depth > best!.depth {
                best = (i, push.nx, push.ny, push.depth)
            }
        }
        guard let hit = best else { return }
        ball.x += hit.nx * hit.depth
        ball.y += hit.ny * hit.depth
        let into = ball.vx * hit.nx + ball.vy * hit.ny
        if into < 0 {
            ball.vx -= 2 * into * hit.nx
            ball.vy -= 2 * into * hit.ny
        }
        keepMovingVertically(&ball)
        hitBrick(hit.index, byFire: false)
    }

    /// The ball's center is inside the brick, so push it out through the nearest side.
    private func shortestWayOut(of brick: Brick, for ball: Ball) -> (nx: Double, ny: Double, depth: Double) {
        let left = ball.x - brick.x
        let right = brick.x + Rules.cell - ball.x
        let up = ball.y - brick.y
        let down = brick.y + Rules.cell - ball.y
        let nearest = min(left, right, up, down)
        let depth = nearest + Rules.ballRadius
        if nearest == up { return (0, -1, depth) }
        if nearest == down { return (0, 1, depth) }
        if nearest == left { return (-1, 0, depth) }
        return (1, 0, depth)
    }

    private func setSpeed(_ ball: inout Ball, _ speed: Double) {
        let current = DetMath.length(ball.vx, ball.vy)
        guard current > 1e-6 else {
            ball.vx = 0
            ball.vy = -speed
            return
        }
        ball.vx *= speed / current
        ball.vy *= speed / current
    }

    private func keepMovingVertically(_ ball: inout Ball) {
        let current = DetMath.length(ball.vx, ball.vy)
        let least = current * Rules.minVerticalShare
        guard abs(ball.vy) < least else { return }
        ball.vy = ball.vy > 0 ? least : -least
        let sideways = max(0, current * current - ball.vy * ball.vy).squareRoot()
        ball.vx = ball.vx < 0 ? -sideways : sideways
    }

    /// Turns the ball toward a point by at most `angle` radians.
    private func steer(_ ball: inout Ball, toX: Double, toY: Double, by angle: Double) {
        let dx = toX - ball.x
        let dy = toY - ball.y
        let current = DetMath.length(ball.vx, ball.vy)
        let distance = DetMath.length(dx, dy)
        guard current > 1e-6, distance > 1e-6 else { return }
        let cross = (ball.vx * dy - ball.vy * dx) / (current * distance)
        let dot = (ball.vx * dx + ball.vy * dy) / (current * distance)
        let s = DetMath.sin(angle)
        if dot > 0, abs(cross) <= s {
            ball.vx = dx / distance * current
            ball.vy = dy / distance * current
            return
        }
        let c = DetMath.cos(angle)
        let turn = cross >= 0 ? s : -s
        (ball.vx, ball.vy) = (ball.vx * c - ball.vy * turn, ball.vx * turn + ball.vy * c)
    }

    // MARK: Bricks

    private mutating func hitBrick(_ index: Int, byFire: Bool) {
        if phase == .squash {
            startMerge(from: index)
            return
        }
        guard phase == .playing else { return }
        bricks[index].hitsLeft = byFire ? 0 : bricks[index].hitsLeft - 1
        if bricks[index].hitsLeft > 0 {
            score += Rules.hitPoints * multiplier
            events.append(.brickHit(id: index, combo: combo))
        } else {
            breakBrick(index, byFire: byFire)
        }
    }

    private mutating func breakBrick(_ index: Int, byFire: Bool) {
        let brick = bricks[index]
        bricks[index].isAlive = false
        bricks[index].hitsLeft = 0
        bricksLeft -= 1
        combo += 1
        bestCombo = max(bestCombo, combo)
        comboTime = Rules.comboWindow
        multiplier = min(Rules.maxMultiplier, 1 + combo / Rules.bricksPerMultiplier)
        let points = Rules.pointsPerLevel * brick.level * multiplier + (brick.isGold ? Rules.goldPoints : 0)
        score += points
        brokenSinceLife += 1
        brokenSinceDrop += 1
        events.append(.brickBroken(id: index, combo: combo, points: points, byFire: byFire))

        if bricksLeft == 0 {
            enter(.clearing)
            capsules.removeAll()
            events.append(.cleared)
        } else if phase == .playing {
            dropCapsule(from: brick)
            if bricksLeft <= squashThreshold { startSquash() }
        }
    }

    // MARK: Squash merge

    private mutating func startSquash() {
        let left = bricks.indices.filter { bricks[$0].isAlive }
        let columns = Int((Double(left.count) * 1.6).squareRoot().rounded(.up))
        let rows = (left.count + columns - 1) / columns
        let width = Double(columns) * Rules.pitch - (Rules.pitch - Rules.cell)
        let height = Double(rows) * Rules.pitch - (Rules.pitch - Rules.cell)
        let averageX = left.reduce(0.0) { $0 + bricks[$1].centerX } / Double(left.count)
        let centerX = clamp(averageX, Rules.left + 60 + width / 2, Rules.right - 60 - width / 2)
        let centerY = Rules.wallTop + Double(Rules.rows) * Rules.pitch / 2
        let minX = centerX - width / 2
        let minY = centerY - height / 2
        cluster = Area(minX: minX, minY: minY, maxX: minX + width, maxY: minY + height)
        for (slot, index) in left.enumerated() {
            let brick = bricks[index]
            bricks[index].slide = Slide(
                fromX: brick.x, fromY: brick.y,
                toX: minX + Double(slot % columns) * Rules.pitch,
                toY: minY + Double(slot / columns) * Rules.pitch
            )
        }
        enter(.squash)
        events.append(.squashStarted(bricks: left.count))
    }

    private mutating func slideBricks(_ dt: Double) {
        squashTime += dt
        for i in bricks.indices where bricks[i].isAlive {
            guard let slide = bricks[i].slide else { continue }
            let share = min(1, squashTime / Rules.squashSlideTime)
            let eased = share * share * (3 - 2 * share)
            bricks[i].x = slide.fromX + (slide.toX - slide.fromX) * eased
            bricks[i].y = slide.fromY + (slide.toY - slide.fromY) * eased
        }
    }

    private mutating func startMerge(from index: Int) {
        let origin = bricks[index]
        var others: [(id: Int, distance: Double)] = []
        for brick in bricks where brick.isAlive && brick.id != index {
            let dx: Double = brick.x - origin.x
            let dy: Double = brick.y - origin.y
            others.append((brick.id, dx * dx + dy * dy))
        }
        // Farthest first, because the queue is read from the end.
        others.sort { a, b in a.distance == b.distance ? a.id > b.id : a.distance > b.distance }
        mergeQueue = others.map { $0.id }
        events.append(.mergeStarted(bricks: mergeQueue.count + 1))
        enter(.merging)
        mergeTime = Rules.mergeInterval
        breakBrick(index, byFire: false)
    }

    /// Seconds until the ball reaches the merged bricks in a straight line, or infinity.
    private func secondsToCluster(_ ball: Ball) -> Double {
        var enter = 0.0
        var exit = Double.infinity
        let radius = Rules.ballRadius
        for (position, velocity, low, high) in [
            (ball.x, ball.vx, cluster.minX - radius, cluster.maxX + radius),
            (ball.y, ball.vy, cluster.minY - radius, cluster.maxY + radius),
        ] {
            if abs(velocity) < 1e-9 {
                if position < low || position > high { return .infinity }
                continue
            }
            let a = (low - position) / velocity
            let b = (high - position) / velocity
            enter = max(enter, min(a, b))
            exit = min(exit, max(a, b))
        }
        return enter <= exit ? enter : .infinity
    }

    // MARK: Power-ups

    private mutating func dropCapsule(from brick: Brick) {
        let lucky = random.next() < Rules.dropChance[brick.level]
        guard brick.isGold || lucky || brokenSinceDrop >= Rules.pityDrop else { return }
        guard capsules.count < Rules.maxFalling else { return }
        let kind = pickPowerUp()
        let x = clamp(brick.centerX, Rules.left + Rules.capsuleHalfWidth, Rules.right - Rules.capsuleHalfWidth)
        capsules.append(Capsule(kind: kind, x: x, y: brick.centerY, previousY: brick.centerY))
        brokenSinceDrop = 0
        events.append(.capsuleDropped(kind))
    }

    private mutating func pickPowerUp() -> PowerUp {
        let total = PowerUp.allCases.reduce(0) { $0 + $1.weight }
        var roll = random.next() * total
        for kind in PowerUp.allCases {
            roll -= kind.weight
            if roll <= 0 { return kind }
        }
        return .multiball
    }

    private mutating func moveCapsules(_ dt: Double) {
        for i in capsules.indices.reversed() {
            var capsule = capsules[i]
            capsule.previousY = capsule.y
            capsule.speed = min(320, capsule.speed + 80 * dt)
            capsule.y += capsule.speed * dt
            capsules[i] = capsule
            let caught = phase != .respawning
                && capsule.y + Rules.capsuleHalfHeight >= Rules.paddleY
                && capsule.y - Rules.capsuleHalfHeight <= Rules.paddleY + Rules.paddleHeight
                && abs(capsule.x - paddle.x) <= paddle.width / 2 + Rules.capsuleHalfWidth
            if caught {
                capsules.remove(at: i)
                give(capsule.kind, x: capsule.x)
            } else if capsule.y > Rules.height + 30 {
                capsules.remove(at: i)
            }
        }
    }

    /// Applies a power-up directly. Replays do not record this, so only tests and the speed test use it.
    public mutating func give(_ kind: PowerUp, x: Double) {
        events.append(.capsuleCaught(kind, x: x))
        switch kind {
        case .multiball: splitBalls()
        case .fireball: fireTime = Rules.fireTime
        case .widePaddle: wideTime = Rules.wideTime
        case .extraLife:
            if lives < Rules.maxLives { lives += 1 } else { score += 2000 }
        }
    }

    private mutating func splitBalls() {
        var added: [Ball] = []
        let c = DetMath.cos(0.36)
        for i in balls.indices {
            if balls[i].isStuck {
                balls[i].isStuck = false
                balls[i].vx = 0
                balls[i].vy = -speed
            }
            for s in [-DetMath.sin(0.36), DetMath.sin(0.36)] where balls.count + added.count < Rules.maxBalls {
                var ball = balls[i]
                (ball.vx, ball.vy) = (ball.vx * c - ball.vy * s, ball.vx * s + ball.vy * c)
                keepMovingVertically(&ball)
                added.append(ball)
            }
        }
        balls += added
    }
}

func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
    value < low ? low : (value > high ? high : value)
}
