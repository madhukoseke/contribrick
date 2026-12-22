import Foundation
import Testing
@testable import GameCore

/// The web game's last bricks took 16 to 20 seconds to hunt down. These tests keep the
/// squash merge honest: many seeded games, measured from its start to the clear.
@Suite("Endgame")
struct EndgameTests {
    struct Pace: Sendable {
        var total: Double
        var ending: Double
        var livesLost: Int
    }

    /// Made-up quarters: weekday-heavy, some busy, some sparse.
    static func board(seed: UInt32) throws -> Board {
        var random = SeededRandom(seed: seed)
        let busy = random.next(in: 0.35...0.95)
        var rows: [String] = []
        for row in 0..<Rules.rows {
            let chance = row == 0 || row == 6 ? busy * 0.3 : busy
            rows.append((0..<13).map { _ in
                random.next() < chance ? String(1 + Int(random.next() * 4)) : "0"
            }.joined())
        }
        return try Board(id: "seed-\(seed)", name: "Seed \(seed)", rows: rows)
    }

    /// Nil when the player ran out of lives or time.
    static func play(seed: UInt32, style: Autoplayer.Style, squash: Bool) throws -> Pace? {
        var game = Game(board: try board(seed: seed), seed: seed, squash: squash)
        var player = Autoplayer(style: style, seed: seed &+ 1)
        let share = Int((Double(game.brickCount) * Rules.squashShare).rounded(.up))
        let lastBricks = max(Rules.squashMinimum, share)
        var endingStart: Double?
        while !game.isFinished, game.tick < 240 * 600 {
            for input in player.inputs(for: game) { game.apply(input) }
            game.step()
            let time = Double(game.tick) * Rules.step
            if endingStart == nil, game.bricksLeft <= lastBricks { endingStart = time }
            if game.bricksLeft == 0, let endingStart {
                return Pace(total: time, ending: time - endingStart, livesLost: game.livesLost)
            }
        }
        return nil
    }

    static func measure(_ style: Autoplayer.Style, squash: Bool, games: ClosedRange<UInt32>) async throws -> [Pace] {
        try await withThrowingTaskGroup(of: Pace?.self) { group in
            for seed in games { group.addTask { try play(seed: seed, style: style, squash: squash) } }
            return try await group.reduce(into: []) { if let pace = $1 { $0.append(pace) } }
        }
    }

    static func percentile(_ values: [Double], _ share: Double) -> Double {
        let sorted = values.sorted()
        return sorted[min(sorted.count - 1, Int(Double(sorted.count) * share))]
    }

    @Test("The squash merge ends a level quickly", arguments: [Autoplayer.Style.aims, .onlyReturns])
    func endingIsShort(style: Autoplayer.Style) async throws {
        let games: ClosedRange<UInt32> = 1...80
        async let withSquash = Self.measure(style, squash: true, games: games)
        async let classic = Self.measure(style, squash: false, games: games)
        let (new, old) = try await (withSquash, classic)
        try #require(new.count >= 60)

        for (name, paces) in [("squash merge", new), ("classic", old)] {
            let endings = paces.map(\.ending)
            let totals = paces.map(\.total)
            print(String(
                format: "%@, %@: %d/80 cleared, ending median %.1fs p90 %.1fs, level median %.0fs p90 %.0fs",
                "\(style)", name, paces.count,
                Self.percentile(endings, 0.5), Self.percentile(endings, 0.9),
                Self.percentile(totals, 0.5), Self.percentile(totals, 0.9)
            ))
        }
        let endings = new.map(\.ending)
        #expect(Self.percentile(endings, 0.5) < 5)
        #expect(Self.percentile(endings, 0.9) < 8)
    }

    /// With a hit per level and a slower ball, only 9 to 11 bricks broke in the first
    /// 30 seconds and a level dragged past 100.
    @Test("The first wall falls at a satisfying pace", arguments: [Autoplayer.Style.aims, .onlyReturns])
    func firstWallMovesFast(style: Autoplayer.Style) async {
        let games = await withTaskGroup(of: (early: Double, total: Double).self) { group in
            for seed in 1...UInt32(60) {
                group.addTask {
                    var game = Game(board: .firstWall, seed: seed)
                    var player = Autoplayer(style: style, seed: seed + 1)
                    var early = 0
                    while !game.isFinished, game.tick < 240 * 400 {
                        for input in player.inputs(for: game) { game.apply(input) }
                        game.step()
                        if game.tick == 240 * 30 { early = game.brickCount - game.bricksLeft }
                    }
                    return (Double(early), Double(game.tick) * Rules.step)
                }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
        #expect(Self.percentile(games.map(\.early), 0.5) >= 15)
        #expect(Self.percentile(games.map(\.total), 0.5) < 80)
    }
}
