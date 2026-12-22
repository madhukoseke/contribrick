import Foundation
import Testing
@testable import GameCore

@Suite("Calendar days")
struct CalendarDayTests {
    @Test func countsFrom1970() {
        #expect(CalendarDay(year: 1970, month: 1, day: 1).rawValue == 0)
        #expect(CalendarDay(year: 2026, month: 12, day: 1).rawValue == Daily.firstDay)
        // A Thursday.
        #expect(CalendarDay(rawValue: 0).weekday == 4)
    }

    /// Foundation knows the calendar too, so check every day of 60 years against it.
    @Test func agreesWithFoundation() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        for number in stride(from: -3650, to: 18_250, by: 1) {
            let day = CalendarDay(rawValue: number)
            let parts = calendar.dateComponents(
                [.year, .month, .day, .weekday], from: Date(timeIntervalSince1970: Double(number) * 86_400)
            )
            try #require(day.year == parts.year && day.month == parts.month && day.day == parts.day, "day \(number)")
            try #require(day.weekday + 1 == parts.weekday, "day \(number)")
            try #require(CalendarDay(year: day.year, month: day.month, day: day.day) == day)
        }
    }

    @Test func readsOnlyRealDates() {
        #expect(CalendarDay("2026-12-21") == CalendarDay(year: 2026, month: 12, day: 21))
        #expect(CalendarDay("2024-02-29") != nil)
        for text in ["2026-02-29", "2026-13-01", "2026-00-10", "2026-1-1", "2026-12-21T00:00", "-026-12-21", "", "today"] {
            #expect(CalendarDay(text) == nil, "\(text)")
        }
    }
}

@Suite("Contribution graphs")
struct ContributionGraphTests {
    static let lastDay = CalendarDay(year: 2026, month: 12, day: 31)

    /// `count` decides how many contributions each day has.
    static func graph(
        _ years: ClosedRange<Int>, through today: CalendarDay = lastDay, _ count: (CalendarDay) -> Int
    ) -> ContributionGraph {
        let first = CalendarDay(year: years.lowerBound, month: 1, day: 1).rawValue
        let last = CalendarDay(year: years.upperBound, month: 12, day: 31).rawValue
        let days = (first...last).map(CalendarDay.init).map {
            ContributionGraph.Day(date: $0, count: count($0), level: min(4, count($0)))
        }
        return ContributionGraph(login: "Octocat", days: days, through: today)
    }

    @Test func aFullYearMakesFiveWalls() throws {
        let graph = Self.graph(2025...2026) { $0.weekday == 0 ? 0 : 1 + $0.day % 4 }
        #expect(graph.years.map(\.id) == [2026, 2025])
        let year = try #require(graph.years.first)
        #expect(year.walls.map(\.name) == ["Best of 2026", "Q4 2026", "Q3 2026", "Q2 2026", "Q1 2026"])
        #expect(year.walls.map(\.id).first == "octocat/2026-best")
        for wall in graph.years.flatMap(\.walls) {
            #expect((13...14).contains(wall.columns), "\(wall.name)")
            #expect(wall.rows.joined().count { $0 == "G" } == 1, "\(wall.name)")
        }
    }

    /// 1 October 2026 is a Thursday, so the first week has no Sunday to Wednesday.
    @Test func daysLandOnTheRightWeekday() throws {
        let busiest = CalendarDay(year: 2026, month: 11, day: 20)
        let graph = Self.graph(2026...2026) { $0 == busiest ? 40 : $0.weekday == 6 ? 0 : 2 }
        let wall = try #require(graph.years.first?.walls.first { $0.name == "Q4 2026" })
        #expect(wall.columns == 14)
        #expect(wall.rows.map { String($0.prefix(2)) } == [".2", ".2", ".2", ".2", "22", "22", "00"])
        // 20 November is the Friday of the eighth week.
        #expect(Array(wall.rows[5])[7] == "G")
        // The year ends on a Thursday, so there is no Friday or Saturday in the last week.
        #expect(wall.rows.map { String($0.suffix(1)) } == ["2", "2", "2", "2", "2", ".", "."])
    }

    @Test func futureDaysAreNotRestDays() throws {
        let today = CalendarDay(year: 2026, month: 10, day: 20)
        let graph = Self.graph(2026...2026, through: today) { $0 > today ? 0 : 1 }
        let wall = try #require(graph.years.first?.walls.first { $0.name == "Q4 2026" })
        #expect(wall.columns == 4)
        #expect(!wall.rows.joined().contains("0"))
        #expect(wall.rows.map { String($0.suffix(1)) } == ["1", "1", "1", ".", ".", ".", "."])
    }

    @Test func quietQuartersAreLeftOut() {
        // Only the summer has enough bricks. The other quarters have one each.
        let summer = Self.graph(2026...2026) { $0.month == 8 ? 1 : $0.day == 1 && [2, 5, 11].contains($0.month) ? 1 : 0 }
        #expect(summer.years.flatMap(\.walls).map(\.name) == ["Q3 2026"])
        // Three days a quarter is not a wall, but the year's best weeks are.
        let calm = Self.graph(2026...2026) { $0.day == 10 ? 3 : 0 }
        #expect(calm.years.flatMap(\.walls).map(\.name) == ["Best of 2026"])
        let empty = Self.graph(2026...2026) { _ in 0 }
        #expect(empty.years.isEmpty)
    }

    @Test func bestWeeksKeepTheirOrder() throws {
        // Weeks get busier all year, so the best 13 are the last 13, oldest first.
        let graph = Self.graph(2026...2026) { $0.weekday == 3 ? 1 + ($0.rawValue - 20_000) : 1 }
        let best = try #require(graph.years.first?.walls.first)
        #expect(best.name == "Best of 2026")
        #expect(best.columns == 13)
        #expect(Array(best.rows[3]).last == "G")
    }

    @Test func oddLevelsAreRepaired() {
        let date = CalendarDay(rawValue: 0)
        #expect(ContributionGraph.Day(date: date, count: 5, level: 0).level == 1)
        #expect(ContributionGraph.Day(date: date, count: 5, level: 9).level == 4)
        #expect(ContributionGraph.Day(date: date, count: 0, level: 3).level == 0)
        #expect(ContributionGraph.Day(date: date, count: -2, level: 3).count == 0)
    }

    @Test func survivesSaving() throws {
        let graph = Self.graph(2026...2026) { $0.day % 5 }
        #expect(try JSONDecoder().decode(ContributionGraph.self, from: JSONEncoder().encode(graph)) == graph)
    }

    /// Real graphs run from almost empty to solid green. Every one has to be a playable game.
    @Test("Sparse and solid walls both finish", arguments: [
        ("8 bricks", 8, 1), ("a third full", 30, 2), ("solid and quiet", 92, 1), ("solid and busiest", 92, 4),
    ])
    func everyDensityIsPlayable(name: String, bricks: Int, level: Int) async throws {
        let first = CalendarDay(year: 2026, month: 10, day: 1).rawValue
        let days = (0..<92).map { offset in
            // Spread the bricks evenly over the quarter.
            let isBrick = offset * bricks / 92 != (offset + 1) * bricks / 92
            return ContributionGraph.Day(date: .init(rawValue: first + offset), count: isBrick ? level : 0, level: level)
        }
        let graph = ContributionGraph(login: "octocat", days: days, through: Self.lastDay)
        let wall = try #require(graph.years.first?.walls.first)
        let times = await withTaskGroup(of: Double?.self) { group in
            for seed in 1...UInt32(24) {
                group.addTask {
                    var game = Game(board: wall, seed: seed)
                    var player = Autoplayer(style: .aims, seed: seed + 1)
                    while !game.isFinished, game.tick < 240 * 600 {
                        for input in player.inputs(for: game) { game.apply(input) }
                        game.step()
                    }
                    return game.bricksLeft == 0 ? Double(game.tick) * Rules.step : nil
                }
            }
            return await group.reduce(into: [Double]()) { if let time = $1 { $0.append(time) } }
        }
        try #require(times.count >= 12, "\(name): only \(times.count) of 24 games were won")
        let median = EndgameTests.percentile(times, 0.5)
        print(String(format: "%@: %d/24 won, median %.0fs, longest %.0fs", name, times.count, median, times.max() ?? 0))
        #expect((5.0...180).contains(median), "\(name): \(median)s")
    }
}
