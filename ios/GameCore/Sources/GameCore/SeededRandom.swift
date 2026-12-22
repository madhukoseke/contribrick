/// The same mulberry32 generator the web game uses (`js/00-core.js`), so a seed means
/// the same thing on both.
public struct SeededRandom: Sendable {
    private var state: UInt32

    public init(seed: UInt32) {
        state = seed
    }

    /// The next value in 0..<1.
    public mutating func next() -> Double {
        state &+= 0x6d2b_79f5
        var t = (state ^ (state >> 15)) &* (1 | state)
        t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
        return Double(t ^ (t >> 14)) / 4_294_967_296
    }

    public mutating func next(in range: ClosedRange<Double>) -> Double {
        range.lowerBound + next() * (range.upperBound - range.lowerBound)
    }

    /// FNV-1a over UTF-16 units, matching `hashStr` in the web game.
    public static func seed(from text: String) -> UInt32 {
        var hash: UInt32 = 2_166_136_261
        for unit in text.utf16 {
            hash ^= UInt32(unit)
            hash = hash &* 16_777_619
        }
        return hash
    }
}
