import Foundation
import GameCore
import Observation

/// Everything the renderer needs for one frame. The same as in ios/App/GameSession.swift.
struct Frame {
    let game: Game
    let blend: Double
    let events: [GameEvent]
    let gameNumber: Int
    let isRunning: Bool
}

/// Plays today's wall for fun, as often as you like. Nothing is scored for the day or saved.
///
/// The timing is copied from `GameSession` in the iPhone app, which is tied to saved scores and
/// sign-in. If the Mac app stays, both should share it.
@Observable
final class MacSession {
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
    private(set) var hasLaunched = false
    private(set) var result: Game.Result?
    private(set) var boardName = ""
    /// The best result since the app started, on this wall.
    private(set) var best = 0
    private(set) var isNewBest = false

    @ObservationIgnored private var day: Int
    @ObservationIgnored private var run: GameRun
    @ObservationIgnored private var gameNumber = 0
    @ObservationIgnored private let today: () -> Int

    @ObservationIgnored private var lastTime: TimeInterval?
    @ObservationIgnored private var backlog = 0.0
    /// How fast time runs. Eases toward its goal, so slow motion never snaps.
    @ObservationIgnored private var rate = 1.0
    @ObservationIgnored private var hitStop = 0.0
    @ObservationIgnored private var paddleGoal = Rules.width / 2

    #if DEBUG
    /// Open the app with `-demo YES` to watch it play by itself.
    @ObservationIgnored private var demoPlayer = UserDefaults.standard.bool(forKey: "demo")
        ? Autoplayer(style: .aims, seed: 1) : nil
    #endif

    init(today: @escaping () -> Int = { Daily.number(atUnixTime: Date.now.timeIntervalSince1970) }) {
        self.today = today
        day = max(1, today())
        run = Self.newRun(day)
        boardName = run.game.board.name
        publish()
    }

    private static func newRun(_ day: Int) -> GameRun {
        GameRun(board: Daily.board(day), seed: Daily.seed(for: day))
    }

    func restart() {
        let now = max(1, today())
        if now != day {
            day = now
            best = 0
        }
        run = Self.newRun(day)
        boardName = run.game.board.name
        gameNumber += 1
        backlog = 0
        hitStop = 0
        rate = 1
        paddleGoal = Rules.width / 2
        result = nil
        isNewBest = false
        hasLaunched = false
        stage = .playing
        publish()
    }

    // MARK: Input

    /// `x` is in field units.
    func steer(to x: Double) {
        guard stage == .playing else { return }
        let half = run.game.paddle.width / 2
        let goal = min(max(x, Rules.left + half), Rules.right - half)
        guard goal != paddleGoal else { return }
        paddleGoal = goal
        run.apply(.move(to: goal))
    }

    func click() {
        switch stage {
        case .playing: if run.game.hasStuckBall { run.apply(.launch) }
        case .paused: resume()
        case .finished: break
        }
    }

    func space() {
        switch stage {
        case .playing: run.apply(run.game.hasStuckBall ? .launch : .pull)
        case .paused: resume()
        case .finished: restart()
        }
    }

    func pause() {
        guard stage == .playing, !run.game.isFinished else { return }
        stage = .paused
    }

    private func resume() {
        stage = .playing
        // Ease back in, so the ball never surprises you.
        rate = 0.15
    }

    // MARK: Opening and closing

    func opened() {
        lastTime = nil
        // A wall nobody has started, or has finished, makes way for the new day's.
        if day != max(1, today()), !hasLaunched || stage == .finished { restart() }
    }

    func closed() {
        // Before the first launch there is nothing to pause.
        if hasLaunched { pause() }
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
        let goal = run.game.isFinalApproach ? 0.22 : 1
        rate += (goal - rate) * min(1, elapsed * (goal < rate ? 30 : 7))
        if hitStop > 0 {
            hitStop -= elapsed
            return
        }
        backlog += elapsed * rate
        while backlog >= Rules.step {
            backlog -= Rules.step
            #if DEBUG
            for input in demoPlayer?.inputs(for: run.game) ?? [] { run.apply(input) }
            #endif
            run.step()
        }
    }

    private func respond(to event: GameEvent) {
        switch event {
        case .launched: hasLaunched = true
        case .brickBroken(let id, _, _, _): if run.game.bricks[id].isGold { hitStop = 0.06 }
        case .mergeStarted: hitStop = 0.09
        default: break
        }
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
        if game.isFinished, stage != .finished {
            result = game.result
            isNewBest = game.result.total > best
            best = max(best, game.result.total)
            stage = .finished
        }
    }

    private func set<Value: Equatable>(_ path: ReferenceWritableKeyPath<MacSession, Value>, _ value: Value) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }
}
