/// The most stars earned on each wall of the player's own graph.
///
/// It lives apart from `HighScores`, whose file can't gain a field. Scores from before
/// version 1.1 have no stars here, and points alone don't prove a wall was cleared.
public struct GraphProgress: Sendable, Equatable, Codable {
    /// By the `id` of the board, which starts with the account's name.
    private var stars: [String: Int] = [:]

    public init() {}

    private enum CodingKeys: String, CodingKey { case stars }

    /// A missing field is fine, so a later version can add one.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        stars = try values.decodeIfPresent([String: Int].self, forKey: .stars) ?? [:]
    }

    /// Nil if no clear was recorded. That doesn't mean the wall was never played.
    public func stars(on wall: String) -> Int? { stars[wall] }

    public mutating func record(stars earned: Int, wall: String) {
        guard earned > 0 else { return }
        stars[wall] = max(stars[wall] ?? 0, earned)
    }
}
