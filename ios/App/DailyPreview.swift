import GameCore
import SwiftUI

/// A wall with a paddle and a ball under it, so a glance says what kind of game this is.
/// It is only a drawing. It never starts a game, makes a sound or changes the board.
struct DailyPreview: View {
    let board: Board
    let isMoving: Bool

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isVisible = true
    @State private var isSavingPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    /// Room for the paddle, in bricks.
    private static let gap = 2.2
    /// Seconds from the paddle to the wall.
    private static let flight = 0.9

    private var runs: Bool { isMoving && isVisible && scenePhase == .active && !reduceMotion && !isSavingPower }

    var body: some View {
        let target = Self.target(of: board)
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !runs)) { timeline in
            // The still picture shows the ball on its way up.
            let time = runs ? timeline.date.timeIntervalSinceReferenceDate : Self.flight * 0.45
            Canvas { context, size in
                draw(in: context, pitch: size.width / CGFloat(board.columns), time: time, target: target)
            }
        }
        .aspectRatio(CGFloat(board.columns) / (CGFloat(Rules.rows) + Self.gap), contentMode: .fit)
        .onScrollVisibilityChange(threshold: 0.1) { isVisible = $0 }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            isSavingPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .accessibilityHidden(true)
    }

    private func draw(in context: GraphicsContext, pitch: CGFloat, time: Double, target: (row: Int, column: Int)) {
        WallPreview.draw(board, in: context, pitch: pitch)

        // One round is up and down. The next one goes back the other way.
        let round = time / (Self.flight * 2)
        let phase = round - round.rounded(.down)
        if runs, phase >= 0.5 {
            // The brick is gone right after the hit, then fades back in.
            let back = max(0, (phase - 0.85) / 0.15)
            WallPreview.fill(row: target.row, column: target.column, Palette.card, in: context, pitch: pitch)
            let color = Theme.phosphor.cells[0].mixed(with: Self.color(of: target, on: board), back)
            WallPreview.fill(row: target.row, column: target.column, phase < 0.54 ? .white : color, in: context, pitch: pitch)
        }

        let paddleY = (Double(Rules.rows) + Self.gap - 0.3) * pitch
        for step in (1...3).reversed() {
            let point = ball(at: time - Double(step) * 0.11, pitch: pitch, target: target)
            let side = pitch * (0.3 - Double(step) * 0.04)
            let square = CGRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side)
            context.fill(Path(square), with: .color(.white.opacity(0.75 - Double(step) * 0.18)))
        }
        let now = ball(at: time, pitch: pitch, target: target)
        let radius = pitch * 0.23
        context.fill(
            Path(ellipseIn: CGRect(x: now.x - radius, y: now.y - radius, width: radius * 2, height: radius * 2)),
            with: .color(.white)
        )
        let width = pitch * 3.2
        let x = min(max(now.x, width / 2), CGFloat(board.columns) * pitch - width / 2)
        let paddle = CGRect(x: x - width / 2, y: paddleY - pitch * 0.18, width: width, height: pitch * 0.36)
        context.fill(Path(roundedRect: paddle, cornerRadius: pitch * 0.18), with: .color(.white))
    }

    private func ball(at time: Double, pitch: CGFloat, target: (row: Int, column: Int)) -> CGPoint {
        let round = time / (Self.flight * 2)
        let phase = round - round.rounded(.down)
        let goesRight = Int(round.rounded(.down)).isMultiple(of: 2)
        let top = Double(target.row + 1) + 0.25
        let bottom = Double(Rules.rows) + Self.gap - 0.75
        let height = 1 - abs(phase * 2 - 1)
        let across = (phase - 0.5) * 2 * 1.3 * (goesRight ? 1 : -1)
        return CGPoint(
            x: (Double(target.column) + 0.5 + across) * pitch,
            y: (bottom + (top - bottom) * height) * pitch
        )
    }

    /// The brick nearest the middle of the lowest row that has one, so nothing is in the ball's way.
    private static func target(of board: Board) -> (row: Int, column: Int) {
        for (row, line) in board.rows.enumerated().reversed() {
            let bricks = line.enumerated().filter { "1234G".contains($0.element) }.map(\.offset)
            if let column = bricks.min(by: { abs($0 - board.columns / 2) < abs($1 - board.columns / 2) }) {
                return (row, column)
            }
        }
        return (Rules.rows - 1, board.columns / 2)
    }

    private static func color(of cell: (row: Int, column: Int), on board: Board) -> UIColor {
        let mark = Array(board.rows[cell.row])[cell.column]
        return mark == "G" ? Palette.gold : Theme.phosphor.cells[mark.wholeNumberValue ?? 0]
    }
}
