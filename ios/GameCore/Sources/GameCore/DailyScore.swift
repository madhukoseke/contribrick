/// What happened in a few seconds of a run. `best` means the player broke the best day
/// themselves, before the final merge could sweep it up.
public enum RunSquare: String, Sendable, Codable, CaseIterable {
    case quiet, bricks, lost, best, merged

    /// When one square covers several of these, the biggest moment wins.
    private var weight: Int {
        switch self {
        case .quiet: 0
        case .bricks: 1
        case .lost: 2
        case .best: 3
        case .merged: 4
        }
    }

    static func bigger(_ a: RunSquare, _ b: RunSquare) -> RunSquare { a.weight >= b.weight ? a : b }

    public var emoji: String {
        switch self {
        case .quiet: "⬛"
        case .bricks: "🟩"
        case .lost: "🟥"
        case .best: "🟨"
        case .merged: "🟪"
        }
    }
}

/// The outcome of a finished run, worked out from its replay alone.
public struct DailyScore: Sendable, Equatable, Codable {
    public let stars: Int
    public let points: Int
    public let bricksLeft: Int
    /// Time with a ball in flight. Taking your time to aim is free.
    public let seconds: Int
    /// The run drawn like a contribution graph, seven squares to a row.
    public let graph: [RunSquare]

    static let secondsPerSquare = 5.0
    static let mostSquares = 28

    /// Nil if the replay was made under other rules.
    public init?(_ replay: Replay) {
        var moments: [(time: Double, square: RunSquare)] = []
        var time = 0.0
        var isMerged = false
        let end = replay.playback { game, events in
            if (game.phase == .playing || game.phase == .squash) && !game.hasStuckBall { time += Rules.step }
            for event in events {
                switch event {
                case .mergeStarted: isMerged = true
                case .brickBroken(let id, _, _, _) where !isMerged:
                    moments.append((time, game.bricks[id].isGold ? .best : .bricks))
                case .lifeLost: moments.append((time, .lost))
                default: break
                }
            }
        }
        guard let end else { return nil }
        let most = Self.mostSquares - (isMerged ? 1 : 0)
        let length = max(Self.secondsPerSquare, time / Double(most))
        let count = min(most, max(1, Int((time / length).rounded(.up))))
        var graph = Array(repeating: RunSquare.quiet, count: count)
        for moment in moments {
            let index = min(count - 1, Int(moment.time / length))
            graph[index] = .bigger(moment.square, graph[index])
        }
        // The merge closes the run with a square of its own, so it never covers the best day.
        if isMerged { graph.append(.merged) }
        stars = end.result.stars
        points = end.result.total
        bricksLeft = end.bricksLeft
        seconds = Int(time.rounded())
        self.graph = graph
    }

    /// The Daily Challenge is only in the app, so shared results lead there and not to the web game.
    static let link = "https://apps.apple.com/app/contribrick/id6850547613"

    /// "1:02"
    public var clock: String { "\(seconds / 60):\(seconds % 60 < 10 ? "0" : "")\(seconds % 60)" }

    /// "12,480"
    public var groupedPoints: String { grouped(points) }

    /// How the run ended, in words.
    public var outcome: String {
        stars > 0 ? "Wall cleared" : "\(bricksLeft) \(bricksLeft == 1 ? "brick" : "bricks") to go"
    }

    /// Goes with the picture of the result.
    public func shareMessage(day: Int) -> String {
        let headline = stars > 0 ? String(repeating: "⭐", count: stars) + " " : outcome + ", "
        return "Contribrick Daily #\(day)\n\(headline)\(groupedPoints) in \(clock). Can you beat it?\n\(Self.link)"
    }

    /// Plain text for any chat. It shows how the run went and nothing about the wall.
    public func shareText(day: Int) -> String {
        let headline = stars > 0 ? String(repeating: "⭐", count: stars) : outcome
        let rows = stride(from: 0, to: graph.count, by: 7).map { start in
            graph[start..<min(start + 7, graph.count)].map(\.emoji).joined()
        }
        return (["Contribrick Daily #\(day)", "\(headline) \(groupedPoints) in \(clock)"] + rows + [Self.link]).joined(separator: "\n")
    }

    /// 12480 becomes "12,480" everywhere, so shared results look the same in every country.
    private func grouped(_ number: Int) -> String {
        var text = ""
        for (index, digit) in String(number).reversed().enumerated() {
            if index > 0, index.isMultiple(of: 3) { text.append(",") }
            text.append(digit)
        }
        return String(text.reversed())
    }
}
