import Foundation
import GameCore
import Observation

/// Everything the renderer needs for one frame. It never touches the game itself,
/// so SpriteKit could be swapped for Metal without changing anything else.
struct Frame {
    let game: Game
    /// How far between the last two simulation steps this frame falls, 0 to 1.
    let blend: Double
    let events: [GameEvent]
    /// Goes up when a new game starts.
    let gameNumber: Int
    let isRunning: Bool
}

/// Runs the simulation in real time and turns touches into inputs and events into feedback.
@Observable
final class GameSession {
    enum Stage { case playing, paused, finished }

    private(set) var stage = Stage.playing
    private(set) var score = 0
    private(set) var lives = Rules.startingLives
    private(set) var multiplier = 1
    /// In steps of 0.05, so the meter redraws only when it visibly changes.
    private(set) var pulls = 1.0
    private(set) var progress = 0.0
    private(set) var bricksLeft = 0
    private(set) var isWaitingToLaunch = true
    private(set) var showsPullHint = false
    private(set) var showsSteerHint = false
    private(set) var hasLaunched = false
    private(set) var result: Game.Result?
    private(set) var isNewBest = false
    /// Where the finished game landed in the high scores, if it did.
    private(set) var place: Int?
    private(set) var best = 0
    /// Set once the day's scored try is over.
    private(set) var dailyScore: DailyScore?

    let challenge: Challenge
    /// The very first game on this iPhone. It ends once a result was shown.
    private(set) var isIntro: Bool
    var isScored: Bool { challenge.isScored }
    var title: String? {
        switch challenge {
        case .firstWall: "Practice"
        case .daily(let day, _): "\(DailyStore.title(of: day))\n\(run.game.board.name)"
        case .graph(let board): board.name
        }
    }

    @ObservationIgnored private var run: GameRun
    @ObservationIgnored private var gameNumber = 0
    @ObservationIgnored private let sound: SoundPlayer
    @ObservationIgnored private let haptics: Haptics
    @ObservationIgnored private let daily: DailyStore
    @ObservationIgnored private let scores: ScoreStore
    @ObservationIgnored private let graph: GraphStore

    @ObservationIgnored private var lastTime: TimeInterval?
    @ObservationIgnored private var backlog = 0.0
    /// How fast time runs. Eases toward its goal, so slow motion never snaps.
    @ObservationIgnored private var rate = 1.0
    @ObservationIgnored private var hitStop = 0.0

    @ObservationIgnored private var paddleGoal = Rules.width / 2
    @ObservationIgnored private var isHolding = false
    /// Lifting to launch must not count as lifting to pause.
    @ObservationIgnored private var pausesOnLift = false
    @ObservationIgnored private var liftedFor = 0.0
    /// When the first ball left the paddle.
    @ObservationIgnored private var launchTick = 0
    @ObservationIgnored private var hasPulled = UserDefaults.standard.bool(forKey: "hasPulled")

    #if DEBUG
    /// Launch with `-demo 0` to watch the game play itself, `-demo 60` to skip a minute ahead,
    /// `-demo end` for the last bricks, or `-demo lose` for the losing screen.
    @ObservationIgnored private var demoPlayer: Autoplayer?
    #endif

    private static let thumbGain = 1.35
    private static let liftSlowdownAfter = 0.12
    private static let liftPauseAfter = 0.6

    init(
        challenge: Challenge, isIntro: Bool,
        daily: DailyStore, scores: ScoreStore, graph: GraphStore, sound: SoundPlayer, haptics: Haptics
    ) {
        self.challenge = challenge
        self.isIntro = isIntro
        self.daily = daily
        self.scores = scores
        self.graph = graph
        self.sound = sound
        self.haptics = haptics
        let saved = Self.savedTry(challenge, daily.log)
        run = saved ?? challenge.newRun()
        if let saved {
            // Carry on from the pause screen, so the ball waits for a thumb.
            paddleGoal = saved.game.paddle.x
            hasLaunched = true
            stage = .paused
            sound.setMusicQuiet(true)
        }
        publish()
        #if DEBUG
        if UserDefaults.standard.object(forKey: "demo") != nil { startDemo() }
        #endif
    }

    #if DEBUG
    private func startDemo() {
        demoPlayer = Autoplayer(style: .aims, seed: 1)
        switch UserDefaults.standard.string(forKey: "demo") {
        case "end":
            while !run.game.isFinished, run.game.bricksLeft > run.game.brickCount / 6 + 2 { step() }
        case "lose":
            demoPlayer = nil
            while !run.game.isFinished {
                // Keep away from the ball.
                let isBallOnTheRight = (run.game.balls.first?.x ?? 0) > Rules.width / 2
                run.apply(.move(to: isBallOnTheRight ? 0 : Rules.width))
                run.apply(.launch)
                step()
            }
        default:
            let steps = Int(UserDefaults.standard.double(forKey: "demo") / Rules.step)
            for _ in 0..<steps where !run.game.isFinished { step() }
        }
        _ = run.takeEvents()
    }
    #endif

    func restart() {
        // A scored try happens once.
        guard !isScored else { return }
        // Starting over from the pause screen is still the first game.
        if result != nil { isIntro = false }
        run = challenge.newRun()
        gameNumber += 1
        paddleGoal = Rules.width / 2
        backlog = 0
        hitStop = 0
        rate = 1
        pausesOnLift = false
        result = nil
        hasLaunched = false
        stage = .playing
        sound.setMusicQuiet(false)
        publish()
    }

    // MARK: Touch

    func thumbDown() {
        isHolding = true
        liftedFor = 0
        pausesOnLift = true
        if stage == .paused {
            stage = .playing
            // Ease back in, so the ball never surprises you.
            rate = 0.15
            sound.setMusicQuiet(false)
        }
    }

    /// `distance` is in field units.
    func thumbMoved(_ distance: Double) {
        guard stage == .playing else { return }
        let half = run.game.paddle.width / 2
        paddleGoal = min(max(paddleGoal + distance * Self.thumbGain, Rules.left + half), Rules.right - half)
        run.apply(.move(to: paddleGoal))
    }

    func thumbUp(cancelled: Bool) {
        isHolding = false
        liftedFor = 0
        guard stage == .playing, run.game.hasStuckBall else { return }
        pausesOnLift = false
        if !cancelled { run.apply(.launch) }
    }

    func pull() {
        guard stage == .playing else { return }
        run.apply(.pull)
    }

    func pause() {
        guard stage == .playing, !run.game.isFinished else { return }
        stage = .paused
        isHolding = false
        sound.setMusicQuiet(true)
        saveTry()
    }

    func becameActive() {
        lastTime = nil
    }

    private static func savedTry(_ challenge: Challenge, _ log: DailyLog) -> GameRun? {
        guard case .daily(let day, true) = challenge,
              case .unfinished(let replay) = log.status(of: day, today: day) else { return nil }
        return GameRun(resuming: replay)
    }

    private func saveTry() {
        if case .daily(let day, true) = challenge { daily.save(run.replay, day: day) }
    }

    // MARK: Time

    /// Called once per display frame.
    func frame(at time: TimeInterval) -> Frame {
        let elapsed = min(max(time - (lastTime ?? time), 0), 0.1)
        lastTime = time
        if stage == .playing { advance(elapsed) }
        let events = run.takeEvents()
        for event in events { respond(to: event) }
        publish()
        return Frame(
            game: run.game,
            blend: min(1, backlog / Rules.step),
            events: events,
            gameNumber: gameNumber,
            isRunning: stage == .playing
        )
    }

    private func advance(_ elapsed: Double) {
        let game = run.game
        let ballIsMoving = game.balls.contains { !$0.isStuck } && (game.phase == .playing || game.phase == .squash)
        let isLifted = !isHolding && pausesOnLift && ballIsMoving
        liftedFor = isLifted ? liftedFor + elapsed : 0
        if liftedFor > Self.liftPauseAfter {
            pause()
            return
        }

        let goal: Double = if liftedFor > Self.liftSlowdownAfter { 0.12 }
            else if game.isFinalApproach { 0.22 }
            else { 1 }
        rate += (goal - rate) * min(1, elapsed * (goal < rate ? 30 : 7))

        if hitStop > 0 {
            hitStop -= elapsed
            return
        }
        backlog += elapsed * rate
        while backlog >= Rules.step {
            backlog -= Rules.step
            step()
        }
    }

    private func step() {
        #if DEBUG
        for input in demoPlayer?.inputs(for: run.game) ?? [] { run.apply(input) }
        #endif
        run.step()
    }

    private func publish() {
        let game = run.game
        set(\.score, game.score)
        set(\.lives, game.lives)
        set(\.multiplier, game.multiplier)
        set(\.pulls, (game.pulls * 20).rounded(.down) / 20)
        set(\.progress, 1 - Double(game.bricksLeft) / Double(game.brickCount))
        set(\.bricksLeft, game.bricksLeft)
        set(\.isWaitingToLaunch, game.hasStuckBall)
        set(\.showsPullHint, !hasPulled && game.pulls >= 1 && game.phase == .playing
            && !game.hasStuckBall && (5.0...13).contains(Double(game.tick) * Rules.step))
        set(\.showsSteerHint, isIntro && game.phase == .playing && !game.hasStuckBall
            && Double(game.tick - launchTick) * Rules.step < 3 && game.livesLost == 0)
        if game.isFinished, stage != .finished { finish(game) }
    }

    private func set<Value: Equatable>(_ path: ReferenceWritableKeyPath<GameSession, Value>, _ value: Value) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }

    private func finish(_ game: Game) {
        let result = game.result
        self.result = result
        let board = game.board
        let previousBest: Int
        let name: String
        switch challenge {
        case .firstWall, .graph:
            previousBest = scores.scores.best(on: board.id)
            name = board.name
        case .daily(let day, let isScored):
            previousBest = daily.log.best(on: day)
            name = "Daily #\(day)"
            if isScored {
                dailyScore = daily.finish(run.replay, day: day)
            } else {
                daily.practiced(day: day, points: result.total)
            }
        }
        if case .graph = challenge { graph.record(stars: result.stars, wall: board.id) }
        place = scores.record(result.total, wall: board.id, name: name)
        best = max(previousBest, result.total)
        isNewBest = result.total > previousBest
        stage = .finished
        sound.setMusicQuiet(true)
    }

    // MARK: Feedback

    func starAppeared(_ star: Int) {
        sound.play(.rest(step: star + 1))
        haptics.play(star == 3 ? .gold : .powerUp)
    }

    private func respond(to event: GameEvent) {
        let bricks = run.game.bricks
        switch event {
        case .launched:
            // From here on the scored try is used, even if the app is closed.
            if !hasLaunched {
                saveTry()
                launchTick = run.game.tick
            }
            hasLaunched = true
            sound.play(.launch)
            haptics.play(.tap)
        case .paddleHit(_, let offset):
            sound.play(.paddle(step: Int((offset * 4).rounded())))
            haptics.play(.paddle)
        case .wallHit:
            sound.play(.wall)
        case .brickHit(let id, let combo):
            sound.play(.brickHit(note: note(row: bricks[id].row, combo: combo)))
            haptics.play(.brickHit)
        case .brickBroken(let id, let combo, _, let byFire):
            let brick = bricks[id]
            if brick.isGold {
                sound.play(.gold)
                haptics.play(.gold)
                hitStop = 0.06
            } else {
                sound.play(byFire ? .burn : .brickBreak(note: note(row: brick.row, combo: combo), strength: brick.maxHits))
                haptics.play(.brickBreak(strength: brick.maxHits))
            }
        case .restCollected:
            sound.play(.rest(step: run.game.restTiles.count(where: \.isCollected) % 5))
            haptics.play(.rest)
        case .pullCharged:
            sound.play(.charged)
        case .pulled:
            sound.play(.pull)
            haptics.play(.pull)
            if !hasPulled {
                hasPulled = true
                UserDefaults.standard.set(true, forKey: "hasPulled")
            }
        case .pullDenied:
            sound.play(.denied)
            haptics.play(.denied)
        case .capsuleDropped:
            sound.play(.drop)
        case .capsuleCaught(let kind, _):
            sound.play(.powerUp(kind))
            haptics.play(.powerUp)
        case .ballLost:
            break
        case .lifeLost:
            // A crash must not hand back lost balls. The ball is out of play, so there is time.
            saveTry()
            sound.play(.lose)
            haptics.play(.lose)
        case .squashStarted:
            sound.play(.squash)
            haptics.play(.powerUp)
        case .mergeStarted:
            hitStop = 0.09
            haptics.play(.gold)
        case .cleared:
            sound.play(.clear)
            haptics.play(.clear)
        case .gameOver:
            sound.play(.over)
        }
    }

    /// Higher rows and longer combos climb the scale, like the web game.
    private func note(row: Int, combo: Int) -> Int {
        min(6 - row + combo / 3, 19)
    }
}
