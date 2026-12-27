import GameCore
import SwiftUI

struct RootView: View {
    let app: AppModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Color(Palette.glass).ignoresSafeArea()
            if let session = app.session {
                GameScreen(session: session, app: app)
                    .id(ObjectIdentifier(session))
                    .transition(.opacity)
            } else {
                HomeScreen(app: app).transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: app.session == nil)
        .preferredColorScheme(.dark)
        .tint(Color(Theme.phosphor.accent))
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { app.becameActive() } else { app.becameInactive() }
        }
    }
}

// MARK: - Home

private struct HomeScreen: View {
    @Bindable var app: AppModel
    /// Coming back to the app the next morning has to show the new day at once.
    @Environment(\.scenePhase) private var scenePhase

    /// App Review asks for this link inside the app. The page is `privacy.html` in this repository.
    private static let privacyPolicy = URL(string: "https://madhukoseke.github.io/contribrick/privacy.html")!

    var body: some View {
        let _ = scenePhase
        NavigationStack(path: $app.path) {
            GeometryReader { proxy in
                ScrollView {
                    TimelineView(.everyMinute) { _ in
                        content(now: .now)
                    }
                    .padding(24)
                    .frame(maxWidth: 440)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .background(Color(Palette.glass))
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .pastBoards: PastBoards(app: app)
                case .graph: GraphScreen(app: app)
                case .scores: ScoresScreen(app: app)
                }
            }
        }
    }

    private func content(now: Date) -> some View {
        let today = DailyStore.today
        return VStack(spacing: 28) {
            VStack(spacing: 8) {
                Text("Contribrick")
                    .font(.pixelDots(48))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundStyle(Color(Theme.phosphor.accent))
                    .accessibilityAddTraits(.isHeader)
                Text("Build more. Play more.").font(.pixel(16)).foregroundStyle(Color(Palette.muted))
            }
            if app.isNewPlayer {
                WelcomeCard(app: app)
            } else {
                boards(today: today, now: now)
            }
            Link(destination: Self.privacyPolicy) {
                Text("Privacy policy")
                    .font(.pixel(16)).underline()
                    .foregroundStyle(Color(Palette.muted))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
        }
    }

    private func boards(today: Int, now: Date) -> some View {
        Group {
            TodayCard(app: app, today: today, now: now)
            if case .unfinished = app.daily.log.status(of: today - 1, today: today) {
                Button("Finish yesterday") { app.playDaily(today - 1) }
                    .buttonStyle(ArcadeButton(isPrimary: false))
            }
            Grid(horizontalSpacing: 14, verticalSpacing: 18) {
                GridRow {
                    if app.graph.isAvailable {
                        NavigationLink("Your graph", value: Route.graph)
                    }
                    NavigationLink("High scores", value: Route.scores)
                        .gridCellColumns(app.graph.isAvailable ? 1 : 2)
                }
                GridRow {
                    if today > 1 {
                        NavigationLink("Past boards", value: Route.pastBoards)
                    }
                    Button("First wall") { app.play(.firstWall) }
                        .gridCellColumns(today > 1 ? 1 : 2)
                }
            }
            .buttonStyle(ArcadeButton(isPrimary: false, isCompact: true))
        }
    }
}

/// What someone sees right after installing: what this is, and one clear way in.
private struct WelcomeCard: View {
    let app: AppModel

    var body: some View {
        VStack(spacing: 18) {
            Text("Welcome!").font(.pixel(32)).foregroundStyle(Color(Palette.text))
                .accessibilityAddTraits(.isHeader)
            WallPreview(board: .firstWall)
            Text("Bricks are days of coding.\nBusy days are tougher.")
                .font(.pixel(16)).lineSpacing(5)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color(Palette.muted))
            Button("Play") {
                app.finishWelcome()
                app.play(.firstWall)
            }
            .buttonStyle(ArcadeButton(isPrimary: true))
            Button("Skip intro") { app.finishWelcome() }
                .buttonStyle(ArcadeButton(isPrimary: false))
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(.white.opacity(0.04), in: .rect(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.08)) }
    }
}

private struct TodayCard: View {
    let app: AppModel
    let today: Int
    /// Passed in, so the countdown moves on every minute.
    let now: Date

    var body: some View {
        let board = Daily.board(today)
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("Today's board").font(.pixel(16)).foregroundStyle(Color(Palette.muted))
                Text(board.name)
                    .font(.pixel(32)).lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle(Color(Palette.text))
            }
            .accessibilityElement(children: .combine)
            WallPreview(board: board)
            switch app.daily.log.status(of: today, today: today) {
            case .scored(let score):
                DailyScoreView(score: score)
                DailyActions(app: app, day: today, score: score)
                Text("Next board in \(timeLeft)").font(.pixel(16)).foregroundStyle(Color(Palette.muted))
            case .unfinished:
                Button("Carry on") { app.playDaily(today) }.buttonStyle(ArcadeButton(isPrimary: true))
                caption("Your scored try is waiting")
            case .ready, .open:
                Button("Play") { app.playDaily(today) }.buttonStyle(ArcadeButton(isPrimary: true))
                caption("Same wall for everyone.\nYour first try is the one that counts.")
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(.white.opacity(0.04), in: .rect(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.08)) }
    }

    private var timeLeft: String {
        let seconds = Daily.unixTime(of: today + 1) - now.timeIntervalSince1970
        return Duration.seconds(max(60, seconds)).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.pixel(16)).lineSpacing(5)
            .multilineTextAlignment(.center)
            .foregroundStyle(Color(Palette.muted))
    }
}

// MARK: - Past boards

/// Older walls, open for fun. It never points out days that were not played.
private struct PastBoards: View {
    let app: AppModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let _ = scenePhase
        ScrollView {
            TimelineView(.everyMinute) { _ in
                let today = DailyStore.today
                LazyVGrid(columns: WallGrid.columns, spacing: 14) {
                    ForEach((1..<max(2, today)).reversed(), id: \.self) { day in
                        Button { app.playDaily(day) } label: { tile(day: day, today: today) }
                            .buttonStyle(.plain)
                    }
                }
            }
            .padding(20)
        }
        .background(Color(Palette.glass))
        .navigationTitle("Past boards")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tile(day: Int, today: Int) -> some View {
        WallTile(board: Daily.board(day), number: DailyStore.date(of: day)) {
            switch app.daily.log.status(of: day, today: today) {
            case .scored(let score):
                Text(score.points, format: .number).foregroundStyle(Color(Palette.gold))
            case .unfinished:
                Text("Carry on").foregroundStyle(Color(Theme.phosphor.accent))
            case .ready, .open:
                let best = app.daily.log.best(on: day)
                if best > 0 { Text(best, format: .number).foregroundStyle(Color(Palette.text)) }
            }
        }
    }
}

// MARK: - Shared pieces

/// A wall to pick from a list: its picture, its name, and how it went.
struct WallTile<Status: View>: View {
    let board: Board
    var number: String?
    @ViewBuilder let status: Status

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            WallPreview(board: board)
            Text(board.name)
                .font(.pixel(16)).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(Color(Palette.text))
            HStack {
                if let number {
                    Text(number).foregroundStyle(Color(Palette.muted))
                    Spacer()
                }
                status
            }
            .font(.pixel(16))
        }
        .padding(12)
        .background(.white.opacity(0.04), in: .rect(cornerRadius: 12))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

enum WallGrid {
    static let columns = [GridItem(.adaptive(minimum: 150), spacing: 14)]
}

/// A small picture of a wall.
struct WallPreview: View {
    let board: Board

    var body: some View {
        Canvas { context, size in
            let pitch = size.width / CGFloat(board.columns)
            for (row, line) in board.rows.enumerated() {
                for (column, mark) in line.enumerated() {
                    let color: UIColor? = switch mark {
                    case "G": Palette.gold
                    case ".": nil
                    default: Theme.phosphor.cells[mark.wholeNumberValue ?? 0]
                    }
                    guard let color else { continue }
                    let cell = CGRect(x: CGFloat(column) * pitch, y: CGFloat(row) * pitch, width: pitch, height: pitch)
                        .insetBy(dx: pitch * 0.08, dy: pitch * 0.08)
                    context.fill(Path(roundedRect: cell, cornerRadius: pitch * 0.18), with: .color(Color(color)))
                }
            }
        }
        .aspectRatio(CGFloat(board.columns) / CGFloat(Rules.rows), contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// A scored try: stars, points, time, and the run drawn like a contribution graph.
struct DailyScoreView: View {
    let score: DailyScore
    /// Set right after the game, when the stars land one at a time.
    var starLanded: ((Int) -> Void)?

    var body: some View {
        VStack(spacing: 14) {
            if score.stars == 0 {
                Text("\(score.bricksLeft) \(score.bricksLeft == 1 ? "brick" : "bricks") to go")
                    .font(.pixel(32)).lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle(Color(Palette.text))
            } else if let starLanded {
                StarRow(stars: score.stars, onAppear: starLanded)
            } else {
                Text(String(repeating: "★", count: score.stars))
                    .font(.pixel(32))
                    .foregroundStyle(Color(Palette.gold))
                    .accessibilityLabel("\(score.stars) of 3 stars")
            }
            RunGraph(squares: score.graph)
            Text("\(score.points.formatted()) in \(Duration.seconds(score.seconds).formatted(.time(pattern: .minuteSecond)))")
                .font(.pixel(24))
                .foregroundStyle(Color(Palette.text))
        }
    }
}

private struct RunGraph: View {
    let squares: [RunSquare]

    var body: some View {
        // A run shorter than one row is centered.
        let columns = min(7, squares.count)
        Grid(horizontalSpacing: 5, verticalSpacing: 5) {
            ForEach(Array(stride(from: 0, to: squares.count, by: 7)), id: \.self) { start in
                GridRow {
                    ForEach(start..<start + columns, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 4)
                            .fill(index < squares.count ? Color(color(squares[index])) : .clear)
                            .frame(width: 22, height: 22)
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("How the run went")
        .accessibilityValue(summary)
    }

    private var summary: String {
        let names = squares.map { square in
            switch square {
            case .quiet: "quiet"
            case .bricks: "bricks"
            case .lost: "ball lost"
            case .best: "best day"
            case .merged: "merged"
            }
        }
        return names.joined(separator: ", ")
    }

    private func color(_ square: RunSquare) -> UIColor {
        switch square {
        case .quiet: .hex(0x232d38)
        case .bricks: Theme.phosphor.cells[3]
        case .lost: Palette.rose
        case .best: Palette.gold
        case .merged: .hex(0xa78bfa)
        }
    }
}

/// Share the scored try, or play the same wall again for fun.
struct DailyActions: View {
    let app: AppModel
    let day: Int
    let score: DailyScore

    var body: some View {
        VStack(spacing: 18) {
            ShareLink(item: score.shareText(day: day)) { Text("Share") }
                .buttonStyle(ArcadeButton(isPrimary: true))
            Button("Play for fun") { app.play(.daily(day: day, isScored: false)) }
                .buttonStyle(ArcadeButton(isPrimary: false))
        }
    }
}

#Preview { RootView(app: .shared) }
