import SwiftUI

/// A small picture drawn square by square, like everything else in the game.
struct PixelIcon: View {
    let rows: [String]
    let colors: [Character: UIColor]

    var body: some View {
        let columns = rows.map(\.count).max() ?? 1
        Canvas { context, size in
            let pixel = size.height / CGFloat(rows.count)
            for (row, line) in rows.enumerated() {
                for (column, mark) in line.enumerated() {
                    guard let color = colors[mark] else { continue }
                    let square = CGRect(x: CGFloat(column) * pixel, y: CGFloat(row) * pixel, width: pixel, height: pixel)
                    // A hair wider, so no seams show between squares.
                    context.fill(Path(square.insetBy(dx: -0.15, dy: -0.15)), with: .color(Color(color)))
                }
            }
        }
        .aspectRatio(CGFloat(columns) / CGFloat(rows.count), contentMode: .fit)
        .accessibilityHidden(true)
    }

    static let controller = PixelIcon(rows: [
        "...##......##...",
        "..############..",
        ".##############.",
        ".###o######o###.",
        "###ooo####o#o###",
        "####o######o####",
        "################",
        "#####......#####",
        "####........####",
        ".##..........##.",
    ], colors: ["#": Theme.phosphor.accent, "o": Palette.tile])

    static let calendar = PixelIcon(rows: [
        "..##....##..",
        "############",
        "############",
        "#..........#",
        "#.##.##.##.#",
        "#..........#",
        "#.##.##.##.#",
        "#..........#",
        "#.##.##....#",
        "############",
    ], colors: ["#": Palette.pull])

    static let trophy = PixelIcon(rows: [
        "..########..",
        "############",
        "#.########.#",
        "#.########.#",
        ".##########.",
        "...######...",
        "....####....",
        ".....##.....",
        "....####....",
        "...######...",
    ], colors: ["#": Palette.gold])

    static let stopwatch = PixelIcon(rows: [
        "...####...",
        "....##....",
        "..######..",
        ".##....##.",
        "##..#...##",
        "#...#....#",
        "#...###..#",
        "##......##",
        ".##....##.",
        "..######..",
    ], colors: ["#": Theme.phosphor.accent])

    /// A piece of a contribution graph. GitHub's own mark is not used on purpose.
    static let graph = PixelIcon(rows: [
        "11.33.44",
        "11.33.44",
        "........",
        "33.44.22",
        "33.44.22",
        "........",
        "44.22.GG",
        "44.22.GG",
    ], colors: [
        "1": Theme.phosphor.cells[1], "2": Theme.phosphor.cells[2], "3": Theme.phosphor.cells[3],
        "4": Theme.phosphor.cells[4], "G": Palette.gold,
    ])
}
