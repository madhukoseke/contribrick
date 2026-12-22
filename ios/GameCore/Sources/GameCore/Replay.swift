/// A finished or running game that remembers every input, so it can be played again exactly.
public struct Replay: Sendable, Equatable, Codable {
    public struct Entry: Sendable, Equatable, Codable {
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

    /// Plays the recording from the start. Returns nil if it was made under other rules.
    public func play() -> Game? {
        guard rulesVersion == Rules.version else { return nil }
        var game = Game(board: board, seed: seed)
        var next = entries.startIndex
        while game.tick < lastTick {
            while next < entries.endIndex, entries[next].tick == game.tick {
                game.apply(entries[next].input)
                next += 1
            }
            let before = game.tick
            game.step()
            if game.tick == before { break }
        }
        return game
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
