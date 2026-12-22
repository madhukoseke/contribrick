import GameCore
import SpriteKit
import SwiftUI

/// The make-or-break check for SpriteKit: a full wall, 12 balls, 600 particles and the CRT
/// look, for 20 seconds. Start the app with `-speedtest` on a real iPhone and keep dragging.
/// The simulator's numbers mean nothing here.
struct SpeedTestScreen: View {
    @State private var test = SpeedTest()
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            let layout = FieldLayout(size: proxy.size, safeArea: .init(top: 60, leading: 0, bottom: 34, trailing: 0))
            ZStack {
                SpeedTestField(test: test, layout: layout)
                Text(test.report)
                    .font(.system(size: 17, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(16)
                    .background(.black.opacity(0.75), in: .rect(cornerRadius: 12))
                    .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
        .statusBarHidden()
        .preferredColorScheme(.dark)
    }
}

private struct SpeedTestField: UIViewRepresentable {
    let test: SpeedTest
    let layout: FieldLayout

    func makeUIView(context: Context) -> SKView {
        let view = SpeedTestView()
        view.test = test
        view.ignoresSiblingOrder = true
        view.preferredFramesPerSecond = 120
        let scene = FieldScene()
        scene.isStressed = true
        scene.nextFrame = { [test] in test.frame(at: $0) }
        scene.apply(layout, displayScale: context.environment.displayScale)
        view.presentScene(scene)
        return view
    }

    func updateUIView(_ view: SKView, context: Context) {
        (view.scene as? FieldScene)?.apply(layout, displayScale: context.environment.displayScale)
    }
}

private final class SpeedTestView: SKView {
    weak var test: SpeedTest?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if let screen = window?.windowScene?.screen { test?.maxRate = screen.maximumFramesPerSecond }
    }
}

@Observable
final class SpeedTest {
    static let warmUp = 2.0
    static let length = 20.0

    private(set) var report = "Speed test\nKeep dragging…"
    @ObservationIgnored var maxRate = 60

    @ObservationIgnored private var game = SpeedTest.newGame(seed: 1)
    @ObservationIgnored private var player = Autoplayer(style: .aims, seed: 1)
    @ObservationIgnored private var gameNumber = 0
    @ObservationIgnored private var startTime: TimeInterval?
    @ObservationIgnored private var lastTime: TimeInterval = 0
    @ObservationIgnored private var backlog = 0.0
    @ObservationIgnored private var gaps: [Double] = []
    @ObservationIgnored private var isDone = false

    private static func newGame(seed: UInt32) -> Game {
        let rows = Array(repeating: String(repeating: "4", count: 14), count: 7)
        guard let board = try? Board(id: "speed", name: "Speed test", rows: rows) else {
            fatalError("The speed test board is broken")
        }
        return Game(board: board, seed: seed)
    }

    func frame(at time: TimeInterval) -> Frame {
        let start = startTime ?? time
        if startTime == nil { startTime = time; lastTime = time }
        let gap = time - lastTime
        lastTime = time
        if time - start > Self.warmUp, !isDone, gap > 0 { gaps.append(gap) }
        if time - start > Self.warmUp + Self.length, !isDone { finish() }

        backlog += min(gap, 0.1)
        while backlog >= Rules.step {
            backlog -= Rules.step
            for input in player.inputs(for: game) { game.apply(input) }
            game.step()
        }
        // Keep the load constant: always twelve balls and a mostly full wall.
        if game.balls.count < Rules.maxBalls, !game.balls.isEmpty { game.give(.multiball, x: 360) }
        if game.isFinished || game.bricksLeft < 60 {
            gameNumber += 1
            game = Self.newGame(seed: UInt32(gameNumber + 1))
        }
        return Frame(game: game, blend: min(1, backlog / Rules.step), events: game.takeEvents(),
                     gameNumber: gameNumber, isRunning: true)
    }

    private func finish() {
        isDone = true
        let sorted = gaps.sorted()
        guard !sorted.isEmpty else { return }
        let average = Double(gaps.count) / gaps.reduce(0, +)
        let slowest = sorted.suffix(max(1, sorted.count / 100))
        let low = Double(slowest.count) / slowest.reduce(0, +)
        let late = gaps.count { $0 > 1.5 / Double(maxRate) }
        let passed = average >= Double(maxRate) * 0.98 && Double(late) / Double(gaps.count) < 0.01
        report = """
        \(passed ? "PASS" : "FAIL")  target \(maxRate) fps
        average  \(average.formatted(.number.precision(.fractionLength(1)))) fps
        1% low   \(low.formatted(.number.precision(.fractionLength(1)))) fps
        late     \(late) of \(gaps.count) frames
        worst    \((sorted.last! * 1000).formatted(.number.precision(.fractionLength(1)))) ms
        """
        print("SPEEDTEST", report.replacingOccurrences(of: "\n", with: " | "))
    }
}
