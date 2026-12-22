import Foundation
import Testing
@testable import GameCore

@Suite("Shared with the web game")
struct SeededRandomTests {
    @Test("Random numbers match js/00-core.js")
    func matchesWeb() {
        var random = SeededRandom(seed: 12345)
        let values = (0..<4).map { _ in random.next() }
        #expect(values == [0.9797282677609473, 0.3067522644996643, 0.484205421525985, 0.817934412509203])
    }

    @Test("Text seeds match js/00-core.js", arguments: [
        ("rubber-duck", UInt32(1_698_924_795)), ("héllo", UInt32(4_058_363_231)),
    ])
    func hashMatchesWeb(text: String, seed: UInt32) {
        #expect(SeededRandom.seed(from: text) == seed)
    }
}

@Suite("Portable math")
struct DetMathTests {
    @Test func staysCloseToTheSystemLibrary() {
        for i in -2000...2000 {
            let x = Double(i) / 150
            #expect(abs(DetMath.sin(x) - sin(x)) < 1e-12)
            #expect(abs(DetMath.cos(x) - cos(x)) < 1e-12)
            for y in [-3.0, -0.2, 0, 0.4, 7] where x != 0 || y != 0 {
                #expect(abs(DetMath.atan2(y, x) - atan2(y, x)) < 1e-11)
            }
        }
    }
}

@Suite("Boards")
struct BoardTests {
    private let empty = Array(repeating: "0000", count: 7)

    @Test func firstWallHasBricksRestDaysAndOneBestDay() {
        let game = Game(board: .firstWall, seed: 1)
        #expect(game.brickCount > 50)
        #expect(!game.restTiles.isEmpty)
        #expect(game.bricks.count(where: \.isGold) == 1)
    }

    @Test func brokenBoardsAreRefused() {
        func problem(_ rows: [String]) -> Board.Problem? {
            do throws(Board.Problem) {
                _ = try Board(id: "x", name: "x", rows: rows)
                return nil
            } catch { return error }
        }
        #expect(problem(["1"]) == .wrongRowCount(1))
        #expect(problem(empty) == .noBricks)
        #expect(problem(["1"] + Array(empty.dropFirst())) == .unevenRows)
        #expect(problem(["1x00"] + empty.dropFirst()) == .unknownMark("x"))
        #expect(problem(["GG00"] + empty.dropFirst()) == .tooManyGoldBricks)
        #expect(problem(Array(repeating: String(repeating: "1", count: 15), count: 7)) == .wrongColumnCount(15))
    }

    @Test func decodingChecksTheBoardToo() throws {
        let data = try JSONEncoder().encode(Board.firstWall)
        #expect(try JSONDecoder().decode(Board.self, from: data) == .firstWall)
        let broken = Data(#"{"id":"x","name":"x","rows":["1"]}"#.utf8)
        #expect(throws: Board.Problem.wrongRowCount(1)) { try JSONDecoder().decode(Board.self, from: broken) }
    }
}

@Suite("Playing")
struct GameTests {
    /// One brick of each level, a best day, and one rest day.
    private func board(_ firstRow: String = "1234G0") throws -> Board {
        try Board(id: "t", name: "t", rows: [firstRow] + Array(repeating: String(repeating: ".", count: firstRow.count), count: 6))
    }

    private func launched(_ board: Board = .firstWall, seed: UInt32 = 7) -> Game {
        var game = Game(board: board, seed: seed)
        game.step()
        game.apply(.launch)
        return game
    }

    @Test func busierDaysTakeMoreHits() throws {
        let game = Game(board: try board(), seed: 1)
        #expect(game.bricks.map(\.maxHits) == [1, 1, 2, 3, 4])
        #expect(game.restTiles.count == 1)
    }

    @Test func theBallWaitsOnThePaddleUntilLaunched() {
        var game = Game(board: .firstWall, seed: 3)
        for _ in 0..<240 { game.step() }
        #expect(game.hasStuckBall)
        game.apply(.move(to: 200))
        for _ in 0..<60 { game.step() }
        #expect(abs(game.balls[0].x - 200) < 20)
        game.apply(.launch)
        #expect(game.balls[0].vy < 0)
        #expect(game.takeEvents().contains(.launched))
    }

    @Test func thePaddleStaysInsideTheField() {
        var game = Game(board: .firstWall, seed: 3)
        for edge in [0.0, Rules.width] {
            game.apply(.move(to: edge))
            for _ in 0..<120 { game.step() }
            #expect(game.paddle.x - game.paddle.width / 2 >= Rules.left - 1e-9)
            #expect(game.paddle.x + game.paddle.width / 2 <= Rules.right + 1e-9)
        }
    }

    @Test("Balls stay in the field and never skate sideways", arguments: 1...12)
    func ballsBehave(seed: UInt32) {
        var game = Game(board: .firstWall, seed: seed)
        var player = Autoplayer(style: .aims, seed: seed)
        while !game.isFinished, game.tick < 240 * 60 {
            for input in player.inputs(for: game) { game.apply(input) }
            game.step()
            for ball in game.balls where !ball.isStuck {
                #expect(ball.x >= Rules.left && ball.x <= Rules.right && ball.y >= Rules.top)
                #expect(ball.vx.isFinite && ball.vy.isFinite && (ball.vx != 0 || ball.vy != 0))
            }
            #expect(game.balls.count <= Rules.maxBalls)
        }
        #expect(game.bricksLeft < game.brickCount)
    }

    @Test func losingEveryBallCostsALifeAndThreeEndTheGame() {
        var game = Game(board: .firstWall, seed: 5)
        game.apply(.move(to: 0))
        var remaining: [Int] = []
        while !game.isFinished, game.tick < 240 * 120 {
            // Launch, then get out of the way.
            if game.hasStuckBall { game.apply(.launch) }
            let ballX = game.balls.first?.x ?? 0
            game.apply(.move(to: ballX > Rules.width / 2 ? 0 : Rules.width))
            game.step()
            for case .lifeLost(let left) in game.takeEvents() { remaining.append(left) }
        }
        #expect(remaining == [2, 1, 0])
        #expect(game.phase == .over)
        #expect(game.result.stars == 0)
    }

    @Test func pullTurnsARisingBallAround() {
        var game = launched()
        for _ in 0..<60 { game.step() }
        #expect(game.balls[0].vy < 0)
        game.apply(.pull)
        #expect(game.pulls < 1)
        for _ in 0..<130 { game.step() }
        #expect(game.balls[0].vy > 0)
    }

    @Test func pullNeedsACharge() {
        var game = launched()
        game.apply(.pull)
        for _ in 0..<150 { game.step() }
        _ = game.takeEvents()
        let ball = game.balls[0]
        game.apply(.pull)
        #expect(game.takeEvents() == [.pullDenied])
        #expect(game.balls[0].vx == ball.vx)
    }

    @Test func restDaysChargeThePull() throws {
        // Rest days everywhere except one far corner, so the ball crosses only rest days.
        let rows = ["10000000000000"] + Array(repeating: "00000000000000", count: 6)
        var game = launched(try Board(id: "rest", name: "rest", rows: rows))
        let before = game.pulls
        // The flight up to the wall takes about a second.
        for _ in 0..<420 { game.step() }
        let collected = game.restTiles.count(where: \.isCollected)
        #expect(collected > 2)
        #expect(game.pulls > before + 0.5)
    }

    @Test func losingABallDuringTheSquashKeepsTheBricksTogether() throws {
        // In most games the ball merges the bricks before it can be dropped, so try a few.
        var game = try #require((1...40).lazy.compactMap { try? ballLostDuringSquash(seed: $0) }.first)
        let places = game.bricks.filter(\.isAlive).map(\.x)
        while game.phase == .respawning { game.step() }
        for _ in 0..<5 { game.step() }
        #expect(game.phase == .squash)
        #expect(game.bricks.filter(\.isAlive).map(\.x) == places)
    }

    /// Plays to the squash merge, lets the bricks slide together, then dodges the ball.
    private func ballLostDuringSquash(seed: UInt32) throws -> Game? {
        let rows = ["1000000001"] + Array(repeating: "0000000000", count: 5) + ["1111111111"]
        var game = Game(board: try Board(id: "s", name: "s", rows: rows), seed: seed)
        var player = Autoplayer(style: .onlyReturns, seed: seed)
        while game.phase != .squash, !game.isFinished, game.tick < 240 * 300 {
            for input in player.inputs(for: game) { game.apply(input) }
            game.step()
        }
        for _ in 0..<150 where game.phase == .squash { game.step() }
        while game.phase == .squash {
            let falling = game.balls.max { $0.y < $1.y }
            game.apply(.move(to: (falling?.x ?? 0) > Rules.width / 2 ? 0 : Rules.width))
            game.step()
        }
        return game.phase == .respawning ? game : nil
    }

    @Test func powerUpsDoWhatTheySay() {
        var game = launched()
        game.give(.multiball, x: 360)
        #expect(game.balls.count == 3)
        for _ in 0..<4 { game.give(.multiball, x: 360) }
        #expect(game.balls.count == Rules.maxBalls)
        game.give(.widePaddle, x: 360)
        for _ in 0..<240 { game.step() }
        #expect(game.paddle.width > 170)
        game.give(.fireball, x: 360)
        #expect(game.fireTime == Rules.fireTime)
        for _ in 0..<10 { game.give(.extraLife, x: 360) }
        #expect(game.lives == Rules.maxLives)
    }

    @Test func finishedGamesStopChanging() {
        var game = Game(board: .firstWall, seed: 2)
        var player = Autoplayer(style: .aims, seed: 2)
        while !game.isFinished, game.tick < 240 * 600 {
            for input in player.inputs(for: game) { game.apply(input) }
            game.step()
        }
        #expect(game.isFinished)
        let end = game.fingerprint
        for _ in 0..<100 { game.step() }
        #expect(game.fingerprint == end)
    }
}

@Suite("Replays")
struct ReplayTests {
    private func recorded(seed: UInt32, seconds: Int) -> GameRun {
        var run = GameRun(board: .firstWall, seed: seed)
        var player = Autoplayer(style: .aims, seed: seed)
        while !run.game.isFinished, run.game.tick < 240 * seconds {
            for input in player.inputs(for: run.game) { run.apply(input) }
            if run.game.tick % 500 == 0 { run.apply(.pull) }
            run.step()
        }
        return run
    }

    @Test("A replay ends exactly where the game did", arguments: [1, 2, 3, 99])
    func replayMatches(seed: UInt32) throws {
        let run = recorded(seed: seed, seconds: 45)
        let again = try #require(run.replay.play())
        #expect(again.fingerprint == run.game.fingerprint)
        #expect(again.score == run.game.score)
    }

    @Test func aReplaySurvivesBeingSaved() throws {
        let run = recorded(seed: 4, seconds: 10)
        let data = try JSONEncoder().encode(run.replay)
        let loaded = try JSONDecoder().decode(Replay.self, from: data)
        #expect(loaded.play()?.fingerprint == run.game.fingerprint)
    }

    /// Fails if any platform rounds differently, which would break shared replays.
    /// When the rules change on purpose, raise `Rules.version` and update the number.
    @Test func everyPlatformAgrees() {
        #expect(recorded(seed: 1, seconds: 30).game.fingerprint == 10_032_813_785_079_271_237)
    }

    @Test func differentSeedsPlayDifferently() {
        #expect(recorded(seed: 1, seconds: 10).game.fingerprint != recorded(seed: 2, seconds: 10).game.fingerprint)
    }
}
