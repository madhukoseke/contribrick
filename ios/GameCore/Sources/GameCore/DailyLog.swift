/// Everything remembered about daily boards on this device. One try per day is scored, and
/// only while that board is today's. After that, and on older boards, play is unlimited.
///
/// There is no streak here on purpose, and nothing counts the days you missed.
public struct DailyLog: Sendable, Equatable, Codable {
    public enum Status: Sendable, Equatable {
        /// Today's board, with the scored try still unused.
        case ready
        /// A scored try to carry on with, even if its day has passed.
        case unfinished(Replay)
        case scored(DailyScore)
        /// An older board, open for fun.
        case open
    }

    private var scores: [Int: DailyScore] = [:]
    /// The highest points on each board that was finished, scored or not.
    public private(set) var bests: [Int: Int] = [:]
    private var unfinished: [Int: Replay] = [:]
    /// How long an unfinished try is kept. Each one makes every save slower.
    static let daysToFinish = 7

    public init() {}

    public func status(of day: Int, today: Int) -> Status {
        if let score = scores[day] { return .scored(score) }
        // After an update that changed the rules, an old try can't be carried on fairly.
        if let replay = unfinished[day], replay.rulesVersion == Rules.version { return .unfinished(replay) }
        return day == today ? .ready : .open
    }

    /// The highest points on this board, scored or not. Zero if never finished.
    public func best(on day: Int) -> Int { bests[day] ?? 0 }

    /// Keeps a scored try for later. Looking at the board without launching doesn't use it up.
    public mutating func save(_ replay: Replay, day: Int) {
        guard scores[day] == nil, replay.hasLaunched else { return }
        unfinished[day] = replay
        unfinished = unfinished.filter { $0.key > day - Self.daysToFinish && $0.value.rulesVersion == Rules.version }
    }

    /// Ends the scored try. A second one for the same day changes nothing.
    @discardableResult
    public mutating func finish(_ replay: Replay, day: Int) -> DailyScore? {
        if let score = scores[day] { return score }
        guard let score = DailyScore(replay) else { return nil }
        scores[day] = score
        unfinished[day] = nil
        practiced(day: day, points: score.points)
        return score
    }

    public mutating func practiced(day: Int, points: Int) {
        bests[day] = max(best(on: day), points)
    }
}
