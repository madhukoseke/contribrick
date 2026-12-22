/// Plays the game by itself, for tests, demos and measuring pace.
public struct Autoplayer: Sendable {
    public enum Style: Sendable {
        /// Works out which paddle angle sends the ball to a brick.
        case aims
        /// Reaches the ball but does not aim, closer to a casual player.
        case onlyReturns
    }

    private let style: Style
    private var random: SeededRandom
    private var targetBrick: Int?
    private var returnOffset = 0.0
    private var wasFalling = false
    private var waited = 0.0
    private var x = Rules.width / 2

    public init(style: Style, seed: UInt32) {
        self.style = style
        random = SeededRandom(seed: seed)
    }

    /// The inputs to apply before the next step.
    public mutating func inputs(for game: Game) -> [Input] {
        let reach = 1800 * Rules.step
        x += clamp(goal(in: game) - x, -reach, reach)
        var inputs = [Input.move(to: x)]
        if game.hasStuckBall {
            waited += Rules.step
            if waited > 0.35 {
                waited = 0
                inputs.append(.launch)
            }
        }
        return inputs
    }

    private mutating func goal(in game: Game) -> Double {
        let landingY = Rules.paddleY - Rules.ballRadius
        var soonest: (time: Double, ball: Game.Ball)?
        for ball in game.balls where !ball.isStuck && ball.vy > 0 {
            let time = (landingY - ball.y) / ball.vy
            if time >= 0, time < soonest?.time ?? .infinity { soonest = (time, ball) }
        }
        guard let soonest else {
            wasFalling = false
            if let capsule = game.capsules.max(by: { $0.y < $1.y }) { return capsule.x }
            return game.balls.first { !$0.isStuck }?.x ?? game.paddle.x
        }
        if !wasFalling {
            wasFalling = true
            targetBrick = nil
            returnOffset = random.next(in: -0.8...0.8)
        }
        let landingX = folded(soonest.ball.x + soonest.ball.vx * soonest.time)
        return landingX - offset(from: landingX, in: game) * game.paddle.width / 2
    }

    /// Where on the paddle the ball should land, from -1 to 1.
    private mutating func offset(from landingX: Double, in game: Game) -> Double {
        guard style == .aims else { return returnOffset }
        if targetBrick == nil || !game.bricks[targetBrick!].isAlive {
            let alive = game.bricks.filter(\.isAlive)
            guard !alive.isEmpty else { return 0 }
            targetBrick = alive[Int(random.next() * Double(alive.count))].id
        }
        let brick = game.bricks[targetBrick!]
        let angle = DetMath.atan2(brick.centerX - landingX, Rules.paddleY - brick.centerY)
        return clamp(angle / Rules.maxBounceAngle, -0.9, 0.9)
    }

    /// Follows side-wall bounces to find where a straight path ends up.
    private func folded(_ x: Double) -> Double {
        let low = Rules.left + Rules.ballRadius
        let span = Rules.right - Rules.ballRadius - low
        var u = (x - low).truncatingRemainder(dividingBy: 2 * span)
        if u < 0 { u += 2 * span }
        return low + (u > span ? 2 * span - u : u)
    }
}
