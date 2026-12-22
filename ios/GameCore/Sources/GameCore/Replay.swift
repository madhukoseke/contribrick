/// A finished or running game that remembers every input, so it can be played again exactly.
public struct Replay: Sendable, Equatable, Codable {
    public struct Entry: Sendable, Equatable {
        public let tick: Int
        public let input: Input
    }

    public let rulesVersion: Int
    public let board: Board
    public let seed: UInt32
    public internal(set) var entries: [Entry] = []
    public internal(set) var lastTick = 0

    init(board: Board, seed: UInt32) {
        rulesVersion = Rules.version
        self.board = board
        self.seed = seed
    }

    /// True once the first ball has left the paddle.
    public var hasLaunched: Bool { entries.contains { $0.input == .launch } }

    /// Plays the recording from the start. Returns nil if it was made under other rules.
    public func play() -> Game? { playback { _, _ in } }

    /// Plays the recording and hands over the game and its events after every step.
    func playback(_ afterStep: (Game, [GameEvent]) -> Void) -> Game? {
        guard rulesVersion == Rules.version else { return nil }
        var game = Game(board: board, seed: seed)
        var next = entries.startIndex
        func applyInputs() {
            while next < entries.endIndex, entries[next].tick == game.tick {
                game.apply(entries[next].input)
                next += 1
            }
        }
        while game.tick < lastTick {
            applyInputs()
            let before = game.tick
            game.step()
            afterStep(game, game.takeEvents())
            if game.tick == before { break }
        }
        // Inputs given after the last step, such as a launch just before pausing.
        applyInputs()
        return game
    }
}

/// Saved as two numbers, because a minute of play has thousands of these: the tick, then
/// the paddle position, or -1 for a launch, or -2 for a pull.
extension Replay.Entry: Codable {
    public init(from decoder: any Decoder) throws {
        var values = try decoder.unkeyedContainer()
        tick = try values.decode(Int.self)
        let code = try values.decode(Int32.self)
        switch code {
        case 0...: input = .move(sixteenths: code)
        case -1: input = .launch
        case -2: input = .pull
        default: throw DecodingError.dataCorruptedError(in: values, debugDescription: "Unknown input \(code)")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.unkeyedContainer()
        try values.encode(tick)
        switch input {
        case .move(let sixteenths): try values.encode(sixteenths)
        case .launch: try values.encode(-1)
        case .pull: try values.encode(-2)
        }
    }
}

/// Plays a game and records it at the same time. The app drives this, not `Game` directly.
public struct GameRun: Sendable {
    public private(set) var game: Game
    public private(set) var replay: Replay

    public init(board: Board, seed: UInt32) {
        game = Game(board: board, seed: seed)
        replay = Replay(board: board, seed: seed)
    }

    /// Carries on exactly where a saved run stopped. Nil if it was made under other rules.
    public init?(resuming replay: Replay) {
        guard var game = replay.play() else { return nil }
        // Whatever these events were, the player has already seen and heard them.
        _ = game.takeEvents()
        self.game = game
        self.replay = replay
    }

    public mutating func apply(_ input: Input) {
        // Only the last paddle position before a step matters, so keep just that one.
        if case .move = input, let last = replay.entries.last, last.tick == game.tick, case .move = last.input {
            replay.entries.removeLast()
        }
        replay.entries.append(.init(tick: game.tick, input: input))
        game.apply(input)
    }

    public mutating func step() {
        game.step()
        replay.lastTick = game.tick
    }

    public mutating func takeEvents() -> [GameEvent] {
        game.takeEvents()
    }
}
