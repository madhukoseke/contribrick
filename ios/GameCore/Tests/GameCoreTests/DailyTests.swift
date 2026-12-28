import Foundation
import Testing
@testable import GameCore

@Suite("Daily boards")
struct DailyBoardTests {
    @Test func daysChangeAtMidnightUTC() {
        // 1 December 2026, 00:00 UTC.
        let start = 1_796_083_200.0
        #expect(Daily.unixTime(of: 1) == start)
        #expect(Daily.number(atUnixTime: start - 1) == 0)
        #expect(Daily.number(atUnixTime: start) == 1)
        #expect(Daily.number(atUnixTime: start + 86_399) == 1)
        #expect(Daily.number(atUnixTime: start + 86_400) == 2)
    }

    @Test func everyBoardIsFair() {
        for day in 1...800 {
            let board = Daily.board(day)
            let game = Game(board: board, seed: Daily.seed(for: day))
            #expect(Daily.bricks.contains(game.brickCount), "day \(day)")
            #expect(Daily.totalHits.contains(game.bricks.reduce(0) { $0 + $1.maxHits }), "day \(day)")
            #expect(game.bricks.count(where: \.isGold) == 1, "day \(day)")
            #expect(game.restTiles.count >= 20, "day \(day)")
        }
    }

    @Test func boardsDoNotRepeatTooSoon() {
        let boards = (1...400).map(Daily.board)
        #expect(Set(boards.map(\.rows)).count == boards.count)
        #expect(zip(boards, boards.dropFirst()).allSatisfy { $0.name != $1.name })
        #expect(Set(boards.prefix(12).map(\.name)).count == 12)
    }

    /// People compare scores on these walls, so a wall must never change once it is out.
    @Test func boardsNeverChange() {
        let everything = (1...DailyLuck.picks.count).map { "\(Daily.board($0).rows.joined()) \(Daily.seed(for: $0))" }.joined()
        #expect(SeededRandom.seed(from: everything) == 1_786_193_795)
    }

    /// `printLuck` checked every day. This samples them, to notice rule changes that spoil the balance.
    @Test("A day is a fair game of about a minute")
    func luckIsFair() async {
        let days = Array(stride(from: 1, through: DailyLuck.picks.count, by: 13))
        let unfair = await withTaskGroup(of: String?.self) { group in
            for day in days {
                group.addTask {
                    let pace = Pace(day: day, seed: Daily.seed(for: day))
                    return pace.isFair ? nil : "day \(day): \(pace.times.map { Int($0) })"
                }
            }
            return await group.reduce(into: [String]()) { if let line = $1 { $0.append(line) } }
        }
        #expect(unfair.isEmpty)
    }

    /// Finds the letters for `DailyLuck`. See the note there.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CURATE_DAILY"] != nil))
    func printLuck() async {
        let days = 1096
        let letters = await withTaskGroup(of: (day: Int, luck: Int?).self) { group in
            for day in 1...days {
                group.addTask {
                    (day, DailyLuck.letters.indices.first { Pace(day: day, seed: Daily.seed(for: day, luck: $0)).isFair })
                }
            }
            return await group.reduce(into: [Int: Int?]()) { $0[$1.day] = $1.luck }
        }
        let text = (1...days).map { day in
            (letters[day] ?? nil).map { String(UnicodeScalar(DailyLuck.letters[$0])) } ?? "?"
        }
        for start in stride(from: 0, to: days, by: 100) {
            print("LUCK \(text[start..<min(start + 100, days)].joined())")
        }
    }

    /// How ten computer players do on one day, half of them careful and half casual.
    /// Stops at the first game that breaks a rule, because nothing can make up for it.
    private struct Pace {
        let times: [Double]
        /// When the first brick fell.
        let openings: [Double]

        init(day: Int, seed: UInt32) {
            let board = Daily.board(day)
            var times: [Double] = [], openings: [Double] = []
            for number in 1...10 {
                var game = Game(board: board, seed: seed)
                var player = Autoplayer(style: number.isMultiple(of: 2) ? .aims : .onlyReturns, seed: UInt32(number))
                var opening = Double.infinity
                while !game.isFinished, game.tick < 240 * 150 {
                    for input in player.inputs(for: game) { game.apply(input) }
                    game.step()
                    if opening == .infinity, game.bricksLeft < game.brickCount { opening = Double(game.tick) * Rules.step }
                }
                times.append(game.phase == .cleared ? Double(game.tick) * Rules.step : .infinity)
                openings.append(opening)
                if times.last! < 25 || times.last! == .infinity || opening > 10 { break }
            }
            self.times = times.sorted()
            self.openings = openings.sorted()
        }

        var isFair: Bool {
            times.count == 10 && times[0] >= 25 && (45...75).contains(times[5]) && times[9] < .infinity
                && openings[5] <= 4 && openings[9] <= 10
        }
    }
}

@Suite("Daily tries")
struct DailyLogTests {
    private func run(day: Int = 5, seconds: Int = 400, pull: Bool = false) -> GameRun {
        var run = GameRun(board: Daily.board(day), seed: Daily.seed(for: day))
        var player = Autoplayer(style: .aims, seed: 9)
        play(&run, &player, seconds: seconds)
        return run
    }

    private func play(_ run: inout GameRun, _ player: inout Autoplayer, seconds: Int) {
        let end = run.game.tick + 240 * seconds
        while !run.game.isFinished, run.game.tick < end {
            for input in player.inputs(for: run.game) { run.apply(input) }
            run.step()
        }
    }

    @Test("Stopping and carrying on changes nothing", arguments: [1, 7, 20, 41])
    func resumingIsExact(seconds: Int) throws {
        var straight = GameRun(board: Daily.board(5), seed: Daily.seed(for: 5))
        var player = Autoplayer(style: .aims, seed: 9)
        play(&straight, &player, seconds: seconds)
        // An input that has not been stepped yet must survive too.
        straight.apply(.move(to: 300))
        straight.apply(.pull)

        let saved = try JSONEncoder().encode(straight.replay)
        var resumed = try #require(GameRun(resuming: JSONDecoder().decode(Replay.self, from: saved)))
        #expect(resumed.game.fingerprint == straight.game.fingerprint)

        var otherPlayer = player
        play(&straight, &player, seconds: 400)
        play(&resumed, &otherPlayer, seconds: 400)
        #expect(resumed.game.fingerprint == straight.game.fingerprint)
        #expect(resumed.replay == straight.replay)
    }

    @Test func onlyTheFirstTryCounts() throws {
        var log = DailyLog()
        #expect(log.status(of: 5, today: 5) == .ready)
        let firstTry = log.finish(run().replay, day: 5)
        let first = try #require(firstTry)
        #expect(log.status(of: 5, today: 5) == .scored(first))

        var better = run().replay
        better.lastTick = 240
        let secondTry = log.finish(better, day: 5)
        #expect(secondTry == first)
        log.practiced(day: 5, points: first.points + 500)
        #expect(log.status(of: 5, today: 9) == .scored(first))
        #expect(log.best(on: 5) == first.points + 500)
        log.practiced(day: 5, points: 10)
        #expect(log.best(on: 5) == first.points + 500)
    }

    @Test func lookingWithoutLaunchingDoesNotUseTheTry() {
        var log = DailyLog()
        var run = GameRun(board: Daily.board(5), seed: Daily.seed(for: 5))
        run.apply(.move(to: 200))
        for _ in 0..<240 { run.step() }
        log.save(run.replay, day: 5)
        #expect(log.status(of: 5, today: 5) == .ready)
        run.apply(.launch)
        log.save(run.replay, day: 5)
        #expect(log.status(of: 5, today: 5) == .unfinished(run.replay))
    }

    @Test func aStartedTryCanBeFinishedTheNextDay() throws {
        var log = DailyLog()
        log.save(run(seconds: 10).replay, day: 5)
        guard case .unfinished = log.status(of: 5, today: 6) else {
            Issue.record("The try was lost overnight")
            return
        }
        let finished = log.finish(run().replay, day: 5)
        let score = try #require(finished)
        #expect(log.status(of: 5, today: 6) == .scored(score))
        let before = log
        log.save(run(seconds: 10).replay, day: 5)
        #expect(log == before)
    }

    @Test func abandonedTriesAreDroppedAfterAWeek() {
        var log = DailyLog()
        for day in [5, 6, 12] { log.save(run(day: day, seconds: 2).replay, day: day) }
        #expect(log.status(of: 5, today: 12) == .open)
        for day in [6, 12] {
            guard case .unfinished = log.status(of: day, today: 12) else {
                Issue.record("The try from day \(day) is gone")
                continue
            }
        }
        // Going back to an older try leaves the newer ones alone.
        log.save(run(day: 6, seconds: 3).replay, day: 6)
        guard case .unfinished = log.status(of: 12, today: 12) else {
            Issue.record("The newer try is gone")
            return
        }
    }

    @Test func olderBoardsStayOpen() {
        #expect(DailyLog().status(of: 3, today: 9) == .open)
    }

    @Test func theLogSurvivesBeingSaved() throws {
        var log = DailyLog()
        log.finish(run().replay, day: 5)
        log.save(run(day: 6, seconds: 8).replay, day: 6)
        let data = try JSONEncoder().encode(log)
        print("daily log with one score and one unfinished try: \(data.count / 1024) KB")
        #expect(try JSONDecoder().decode(DailyLog.self, from: data) == log)
        #expect(data.count < 60_000)
    }

    @Test func theGraphTellsTheStoryOfTheRun() throws {
        let replay = run().replay
        let score = try #require(DailyScore(replay))
        #expect(score.stars == 3)
        #expect(score.bricksLeft == 0)
        #expect(score.graph.last == .merged)
        #expect(!score.graph.contains(.lost))
        #expect(score.graph.count <= DailyScore.mostSquares)
        #expect(abs((score.graph.count - 1) * 5 - score.seconds) <= 5)
    }

    /// A gold square means the best day fell before the merge, and never goes missing.
    @Test func goldShows() throws {
        var shown = 0
        for day in 1...24 {
            let replay = run(day: day).replay
            let score = try #require(DailyScore(replay))
            var fellInMerge: Bool?
            _ = replay.playback { game, events in
                for case .brickBroken(let id, _, _, _) in events where game.bricks[id].isGold {
                    // The last brick of a merge ends it, so the game is already clearing.
                    fellInMerge = game.phase == .merging || game.phase == .clearing
                }
            }
            #expect(score.graph.contains(.best) == (fellInMerge == false), "day \(day)")
            if score.graph.contains(.best) { shown += 1 }
        }
        #expect((6...23).contains(shown))
    }

    @Test func aLostGameIsWorthSharingToo() throws {
        var run = GameRun(board: Daily.board(5), seed: Daily.seed(for: 5))
        while !run.game.isFinished {
            let isRight = (run.game.balls.first?.x ?? 0) > Rules.width / 2
            run.apply(.move(to: isRight ? 0 : Rules.width))
            run.apply(.launch)
            run.step()
        }
        let score = try #require(DailyScore(run.replay))
        #expect(score.stars == 0)
        #expect(score.graph.contains(.lost))
        #expect(score.shareText(day: 5).contains("\(score.bricksLeft) bricks to go"))
    }

    @Test func sharedTextIsShortAndSpoilerFree() throws {
        let json = #"{"stars":3,"points":12480,"bricksLeft":0,"seconds":62,"graph":["quiet","bricks","best","bricks","lost","bricks","bricks","quiet","merged"]}"#
        let score = try JSONDecoder().decode(DailyScore.self, from: Data(json.utf8))
        #expect(score.shareText(day: 22) == """
        Contribrick Daily #22
        ⭐⭐⭐ 12,480 in 1:02
        ⬛🟩🟨🟩🟥🟩🟩
        ⬛🟪
        https://apps.apple.com/app/contribrick/id6850547613
        """)
        // This one goes with a picture that already shows the squares.
        #expect(score.shareMessage(day: 22) == """
        Contribrick Daily #22
        ⭐⭐⭐ 12,480 in 1:02. Can you beat it?
        https://apps.apple.com/app/contribrick/id6850547613
        """)
    }

    @Test func aLostRunIsSharedWithoutStars() throws {
        let json = #"{"stars":0,"points":900,"bricksLeft":1,"seconds":9,"graph":["bricks","lost"]}"#
        let score = try JSONDecoder().decode(DailyScore.self, from: Data(json.utf8))
        #expect(score.outcome == "1 brick to go")
        #expect(score.shareMessage(day: 3).contains("1 brick to go, 900 in 0:09. Can you beat it?"))
    }
}
