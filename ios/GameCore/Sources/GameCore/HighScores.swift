/// The best games played on this device, and the best score on each wall.
///
/// These are only ever your own games. Nothing here compares you with anyone else.
public struct HighScores: Sendable, Equatable, Codable {
    public struct Entry: Sendable, Equatable, Codable {
        /// The `id` of the board.
        public let wall: String
        public let name: String
        public let points: Int
    }

    public static let places = 10

    /// Best first. The same wall can be here more than once.
    public private(set) var top: [Entry] = []
    private var bests: [String: Int] = [:]

    public init() {}

    /// Zero if this wall was never finished.
    public func best(on wall: String) -> Int { bests[wall] ?? 0 }

    /// Adds a finished game and returns the place it took, or nil if it missed the list.
    /// On a tie, the older game stays ahead.
    @discardableResult
    public mutating func record(_ points: Int, wall: String, name: String) -> Int? {
        guard points > 0 else { return nil }
        bests[wall] = max(best(on: wall), points)
        let index = top.firstIndex { $0.points < points } ?? top.endIndex
        guard index < Self.places else { return nil }
        top.insert(Entry(wall: wall, name: name, points: points), at: index)
        top = Array(top.prefix(Self.places))
        return index + 1
    }
}
