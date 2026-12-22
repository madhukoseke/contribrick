/// Somebody's contribution graph, and the walls it makes.
public struct ContributionGraph: Sendable, Equatable, Codable {
    public struct Day: Sendable, Equatable, Codable {
        public let date: CalendarDay
        public let count: Int
        /// 0 for a rest day, then 1 to 4, the same shades the graph uses.
        public let level: Int

        public init(date: CalendarDay, count: Int, level: Int) {
            self.date = date
            self.count = max(0, count)
            self.level = count > 0 ? min(max(level, 1), 4) : 0
        }
    }

    /// One year's walls, newest first, after the year's best weeks.
    public struct Year: Sendable, Equatable, Identifiable {
        public let id: Int
        public let walls: [Board]
    }

    /// Fewer bricks than this is over before it starts.
    static let fewestBricks = 8
    static let bestWeeks = 13

    public let login: String
    public let days: [Day]

    /// Days after `today` are dropped. They are not rest days, so they must not charge a pull.
    public init(login: String, days: [Day], through today: CalendarDay) {
        self.login = login
        self.days = days.filter { $0.date <= today }.sorted { $0.date < $1.date }
    }

    /// Years with at least one wall, newest first. A quarter with too few bricks is left out,
    /// and a year without a full quarter can still have a wall made of its best weeks.
    public var years: [Year] {
        Dictionary(grouping: days, by: \.date.year)
            .map { year, days in Year(id: year, walls: walls(of: year, days)) }
            .filter { !$0.walls.isEmpty }
            .sorted { $0.id > $1.id }
    }

    private func walls(of year: Int, _ days: [Day]) -> [Board] {
        let quarters = (1...4).reversed().compactMap { quarter in
            wall(
                "\(year)-Q\(quarter)", name: "Q\(quarter) \(year)",
                weeks(days.filter { ($0.date.month - 1) / 3 + 1 == quarter })
            )
        }
        // With one quarter to choose from, the best weeks would be the same wall again.
        guard quarters.count != 1 else { return quarters }
        let best = weeks(days)
            .map { week in (week: week, total: week.reduce(0) { $0 + $1.count }) }
            .filter { $0.total > 0 }
            .sorted { ($1.total, $0.week[0].date) < ($0.total, $1.week[0].date) }
            .prefix(Self.bestWeeks)
            .map(\.week)
            .sorted { $0[0].date < $1[0].date }
        return [wall("\(year)-best", name: "Best of \(year)", best)].compactMap(\.self) + quarters
    }

    /// Splits days into weeks that start on Sunday, in order.
    private func weeks(_ days: [Day]) -> [[Day]] {
        Dictionary(grouping: days, by: \.date.weekStart).sorted { $0.key < $1.key }.map(\.value)
    }

    private func wall(_ id: String, name: String, _ weeks: [[Day]]) -> Board? {
        let days = weeks.joined()
        guard days.count(where: { $0.level > 0 }) >= Self.fewestBricks else { return nil }
        let most = days.map(\.count).max()
        let best = days.first { $0.count == most }?.date
        var marks = Array(repeating: Array(repeating: Character("."), count: weeks.count), count: Rules.rows)
        for (column, week) in weeks.enumerated() {
            for day in week {
                marks[day.date.weekday][column] = day.date == best ? "G" : Character("\(day.level)")
            }
        }
        return try? Board(id: "\(login.lowercased())/\(id)", name: name, rows: marks.map { String($0) })
    }
}
