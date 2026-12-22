/// One wall, written as text so people can draw and share boards without code.
///
/// Seven rows, Sunday first. `0` is a rest day, `1` to `4` is how busy the day was,
/// `G` is the best day, and `.` is a day with no data.
public struct Board: Sendable, Equatable, Codable, Identifiable {
    public enum Problem: Error, Equatable {
        case wrongRowCount(Int)
        case unevenRows
        case wrongColumnCount(Int)
        case unknownMark(Character)
        case tooManyGoldBricks
        case noBricks
    }

    enum Cell: Equatable {
        case rest
        case brick(level: Int, gold: Bool)
    }

    public let id: String
    public let name: String
    public let rows: [String]

    public init(id: String, name: String, rows: [String]) throws(Problem) {
        try Self.check(rows)
        self.id = id
        self.name = name
        self.rows = rows
    }

    private enum CodingKeys: String, CodingKey { case id, name, rows }

    /// Decoding runs the same checks, so a broken shared board can never reach the game.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            id: values.decode(String.self, forKey: .id),
            name: values.decode(String.self, forKey: .name),
            rows: values.decode([String].self, forKey: .rows)
        )
    }

    public var columns: Int { rows[0].count }

    /// Calls `body` for every day that has data, week by week.
    func forEachCell(_ body: (_ column: Int, _ row: Int, _ cell: Cell) -> Void) {
        let marks = rows.map(Array.init)
        for column in 0..<columns {
            for row in 0..<Rules.rows {
                if let cell = Self.cell(for: marks[row][column]) { body(column, row, cell) }
            }
        }
    }

    private static func cell(for mark: Character) -> Cell? {
        switch mark {
        case "0": .rest
        case "1": .brick(level: 1, gold: false)
        case "2": .brick(level: 2, gold: false)
        case "3": .brick(level: 3, gold: false)
        case "4": .brick(level: 4, gold: false)
        case "G": .brick(level: 4, gold: true)
        default: nil
        }
    }

    private static func check(_ rows: [String]) throws(Problem) {
        guard rows.count == Rules.rows else { throw .wrongRowCount(rows.count) }
        let columns = rows[0].count
        guard rows.allSatisfy({ $0.count == columns }) else { throw .unevenRows }
        guard (1...Rules.maxColumns).contains(columns) else { throw .wrongColumnCount(columns) }
        let marks = rows.joined()
        if let unknown = marks.first(where: { !"01234G.".contains($0) }) { throw .unknownMark(unknown) }
        guard marks.count(where: { $0 == "G" }) <= 1 else { throw .tooManyGoldBricks }
        guard marks.contains(where: { "1234G".contains($0) }) else { throw .noBricks }
    }
}

extension Board {
    /// A busy quarter with quiet weekends. Playable offline, with no account.
    public static let firstWall: Board = {
        do {
            return try Board(id: "first-wall", name: "First wall", rows: [
                "0010000200010",
                "1233024311232",
                "2340134212343",
                "1243123402G42",
                "0332214310331",
                "1220113200220",
                "0001000020001",
            ])
        } catch {
            fatalError("The bundled board is broken: \(error)")
        }
    }()
}
