/// One wall a day, the same for everyone. Days change at midnight UTC, so the whole world
/// plays the same board at the same moment.
///
/// Changing anything here changes walls people are already sharing scores on. The test
/// `boardsNeverChange` fails if that happens by accident.
public enum Daily {
    /// Board 1 is 1 December 2026, counted in days since 1970.
    static let firstDay = 20_788
    static let secondsPerDay = 86_400.0

    static let bricks = 46...64
    static let totalHits = 78...100
    /// Weeks whose lowest brick, the first one the ball reaches, breaks in one hit. Without
    /// a few of these, nothing happens for the first ten seconds.
    static let quickStarts = 5

    public static func number(atUnixTime seconds: Double) -> Int {
        Int((seconds / secondsPerDay).rounded(.down)) - firstDay + 1
    }

    /// When the board becomes today's board.
    public static func unixTime(of number: Int) -> Double {
        Double(firstDay + number - 1) * secondsPerDay
    }

    /// Decides power-up drops and launch angles, so luck is shared too. A few seeds hand out
    /// a ten-second win or a slog, so `DailyLuck` says which one to use.
    public static func seed(for number: Int) -> UInt32 {
        seed(for: number, luck: DailyLuck.pick(for: number))
    }

    static func seed(for number: Int, luck: Int) -> UInt32 {
        SeededRandom.seed(from: "contribrick-luck-\(number)-\(luck)")
    }

    public static func board(_ number: Int) -> Board {
        let shape = shape(for: number)
        var random = SeededRandom(seed: SeededRandom.seed(from: "contribrick-daily-\(number)"))
        var levels = shape.levels(&random)
        balance(&levels, &random)
        do {
            return try Board(id: "daily-\(number)", name: shape.name, rows: marks(levels, &random))
        } catch {
            fatalError("Daily board \(number) is broken: \(error)")
        }
    }

    // MARK: Picking a shape

    /// Every shape comes up once before any repeats, and never twice in a row.
    static func shape(for number: Int) -> DailyShape {
        let shapes = DailyShape.allCases
        let day = max(0, number - 1)
        let cycle = day / shapes.count
        var order = shuffled(cycle)
        if cycle > 0, order[0] == shuffled(cycle - 1).last { order.swapAt(0, 1) }
        return order[day % shapes.count]
    }

    private static func shuffled(_ cycle: Int) -> [DailyShape] {
        var random = SeededRandom(seed: SeededRandom.seed(from: "contribrick-cycle-\(cycle)"))
        var shapes = DailyShape.allCases
        for i in stride(from: shapes.count - 1, to: 0, by: -1) {
            shapes.swapAt(i, Int(random.next() * Double(i + 1)))
        }
        return shapes
    }

    // MARK: Keeping it fair

    /// Nudges the wall until it takes about a minute, like the first wall.
    private static func balance(_ levels: inout [[Int]], _ random: inout SeededRandom) {
        func cells(_ matches: (Int) -> Bool) -> [(row: Int, column: Int)] {
            levels.indices.flatMap { row in
                levels[row].indices.filter { matches(levels[row][$0]) }.map { (row, $0) }
            }
        }
        func pick(_ cells: [(row: Int, column: Int)]) -> (row: Int, column: Int) {
            cells[Int(random.next() * Double(cells.count))]
        }
        while cells({ $0 > 0 }).count > bricks.upperBound {
            let faintest = levels.joined().filter { $0 > 0 }.min() ?? 1
            let cell = pick(cells { $0 == faintest })
            levels[cell.row][cell.column] = 0
        }
        while cells({ $0 > 0 }).count < bricks.lowerBound {
            let cell = pick(cells { $0 == 0 })
            levels[cell.row][cell.column] = 1
        }
        // Make sure there is a busiest day before counting, so adding one can't break the limit.
        if cells({ $0 == 4 }).isEmpty {
            let busiest = levels.joined().max() ?? 1
            let cell = pick(cells { $0 == busiest })
            levels[cell.row][cell.column] = 4
        }
        // The best day takes one hit more than any other brick of its level.
        func hits() -> Int { levels.joined().reduce(1) { $0 + Rules.hits[$1] } }
        while hits() > totalHits.upperBound {
            let busiest = cells { $0 == 4 }
            // Never turn the last busiest day down: it becomes the best day.
            let cell = pick(cells { $0 == 3 || ($0 == 4 && busiest.count > 1) })
            levels[cell.row][cell.column] -= 1
        }
        while hits() < totalHits.lowerBound {
            let cell = pick(cells { (1...3).contains($0) })
            levels[cell.row][cell.column] += 1
        }
        func lowest() -> [(row: Int, column: Int)] {
            levels[0].indices.compactMap { column in
                levels.indices.last { levels[$0][column] > 0 }.map { ($0, column) }
            }
        }
        while true {
            let front = lowest()
            guard front.count(where: { levels[$0.row][$0.column] <= 2 }) < quickStarts else { break }
            let onlyOneBusiest = cells { $0 == 4 }.count == 1
            let cell = pick(front.filter {
                let level = levels[$0.row][$0.column]
                return level == 3 || (level == 4 && !onlyOneBusiest)
            })
            levels[cell.row][cell.column] = 2
        }
        // Make up for the lost hits farther back.
        while hits() < totalHits.lowerBound {
            let front = lowest()
            let cell = pick(cells { (1...3).contains($0) }.filter { cell in
                !front.contains { $0.row == cell.row && $0.column == cell.column }
            })
            levels[cell.row][cell.column] += 1
        }
    }

    private static func marks(_ levels: [[Int]], _ random: inout SeededRandom) -> [String] {
        let busiest = levels.indices.flatMap { row in
            levels[row].indices.filter { levels[row][$0] == 4 }.map { (row: row, column: $0) }
        }
        // A best day in the upper rows takes some digging to reach.
        let high = busiest.filter { (1...4).contains($0.row) }
        let choices = high.isEmpty ? busiest : high
        let best = choices[Int(random.next() * Double(choices.count))]
        return levels.enumerated().map { row, line in
            line.enumerated().map { column, level in
                row == best.row && column == best.column ? "G" : String(level)
            }.joined()
        }
    }
}

/// Ways a quarter can go. Rows are weekdays, Sunday first, and columns are weeks.
enum DailyShape: CaseIterable, Sendable {
    case releaseWeek, fridayDeploy, sideProject, mergeConflict, refactor, standUp
    case hackathon, codeFreeze, sprints, onCall, longWeekend, deadline

    static let columns = 13

    var name: String {
        switch self {
        case .releaseWeek: "Release week"
        case .fridayDeploy: "Friday deploy"
        case .sideProject: "Side project"
        case .mergeConflict: "Merge conflict"
        case .refactor: "Refactor"
        case .standUp: "Stand-up"
        case .hackathon: "Hackathon"
        case .codeFreeze: "Code freeze"
        case .sprints: "Sprints"
        case .onCall: "On call"
        case .longWeekend: "Long weekend"
        case .deadline: "Deadline"
        }
    }

    /// Brick levels by row and column, from 0 for a rest day to 4.
    func levels(_ random: inout SeededRandom) -> [[Int]] {
        let isFlipped = random.next() < 0.5
        let phase = random.next(in: 0...(2 * DetMath.pi))
        let centers = (0..<3).map { index in
            (x: Double(index) * 4.3 + random.next(in: 0.8...3.4), y: random.next(in: 1.2...4.8))
        }
        return (0..<Rules.rows).map { row in
            (0..<Self.columns).map { index in
                let column = isFlipped ? Self.columns - 1 - index : index
                let busy = busyness(week: column, day: row, phase: phase, centers: centers)
                let mixed = busy <= 0 ? 0 : busy + random.next(in: -0.16...0.16)
                return mixed < 0.2 ? 0 : mixed < 0.42 ? 1 : mixed < 0.64 ? 2 : mixed < 0.84 ? 3 : 4
            }
        }
    }

    /// How busy one day was, from 0 to 1.
    private func busyness(week: Int, day: Int, phase: Double, centers: [(x: Double, y: Double)]) -> Double {
        let isWeekday = (1...5).contains(day)
        let x = Double(week), y = Double(day)
        switch self {
        case .releaseWeek:
            // Quiet at first, frantic at the end, then silence.
            if week == 12 { return isWeekday ? 0.25 : 0 }
            return isWeekday ? 0.1 + 0.08 * x : week > 8 ? 0.55 : 0
        case .fridayDeploy:
            // The ball meets Friday first, so it can't be all three-hit bricks.
            return [0, 0.25, 0.3, 0.36, 0.44, 0.6, 0][day]
        case .sideProject:
            return [0.95, 0.15, 0.2, 0.55, 0.2, 0.35, 0.68][day]
        case .mergeConflict:
            let gap = min(abs(x / 2 - y), abs((12 - x) / 2 - y))
            return gap < 0.6 ? 0.92 : gap < 1.1 ? 0.55 : 0
        case .refactor:
            return (week + day).isMultiple(of: 2) ? 0.72 : 0
        case .standUp:
            return week % 3 == 2 ? 0 : isWeekday ? 0.62 : 0.3
        case .hackathon:
            let nearest = centers.map { DetMath.length($0.x - x, $0.y - y) }.min() ?? 9
            return 1.1 - nearest / 3
        case .codeFreeze:
            if day == 0 || day == 6 || week <= 1 || week >= 11 { return 0.55 }
            return (2...4).contains(day) && (5...7).contains(week) ? 1 : 0
        case .sprints:
            return isWeekday ? 0.25 + 0.24 * Double(week % 4) : week % 4 == 3 ? 0.4 : 0
        case .onCall:
            let gap = abs(y - 3 - 2.3 * DetMath.sin(x * 0.62 + phase))
            return gap < 0.75 ? 0.95 : gap < 1.6 ? 0.6 : gap < 2.3 ? 0.3 : 0
        case .longWeekend:
            return [0, 0.28, 0.75, 0.9, 0.75, 0.28, 0][day]
        case .deadline:
            // Two pushes with a breather between them.
            return isWeekday ? 0.95 - 0.13 * min(abs(x - 2.5), abs(x - 9.5)) * 2 : 0.18
        }
    }
}
