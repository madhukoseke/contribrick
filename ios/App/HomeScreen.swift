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
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showsHelp = false

    /// App Review asks for this link inside the app. The page is `privacy.html` in this repository.
    private static let privacyPolicy = URL(string: "https://madhukoseke.github.io/contribrick/privacy.html")!

    var body: some View {
        let _ = scenePhase
        NavigationStack(path: $app.path) {
            GeometryReader { proxy in
                ScrollView {
                    TimelineView(.everyMinute) { _ in
                        content(now: .now)
                            // Text that may shrink to fit the width must not shrink to save height.
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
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
        .sheet(isPresented: $showsHelp) { HelpSheet(app: app) }
    }

    private func content(now: Date) -> some View {
        let today = DailyStore.today
        return VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text("Contribrick")
                    .font(.pixelDots(48))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundStyle(Color(Theme.phosphor.accent))
                    .accessibilityAddTraits(.isHeader)
                Text("Bounce the ball. Break the bricks.")
                    .font(.callout).foregroundStyle(Color(Palette.soft))
                    .multilineTextAlignment(.center)
            }
            if app.isNewPlayer {
                WelcomeCard(app: app)
                privacyLink
            } else {
                boards(today: today, now: now)
            }
        }
    }

    private func boards(today: Int, now: Date) -> some View {
        Group {
            TodayCard(app: app, today: today, now: now, isCovered: showsHelp || !app.path.isEmpty)
            if case .unfinished = app.daily.log.status(of: today - 1, today: today) {
                Button("Finish yesterday") { app.playDaily(today - 1) }
                    .buttonStyle(ArcadeButton(isPrimary: false, isCompact: true))
                    .padding(.bottom, 4)
            }
            if app.graph.isAvailable {
                GraphRow(app: app) { app.path.append(.graph) }
            }
            tiles
            links
        }
    }

    private var tiles: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button { app.play(.firstWall) } label: { UtilityLabel(title: "Practice", icon: .controller) }
            Button { app.path.append(.pastBoards) } label: { UtilityLabel(title: "Past boards", icon: .calendar) }
            Button { app.path.append(.scores) } label: { UtilityLabel(title: "My scores", icon: .trophy) }
        }
        .buttonStyle(PressedRow())
    }

    private var links: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 28))
        return layout {
            Button { showsHelp = true } label: { link("How to play") }
            privacyLink
        }
        .buttonStyle(.plain)
    }

    private var privacyLink: some View {
        Link(destination: Self.privacyPolicy) { link("Privacy policy") }
    }

    private func link(_ title: String) -> some View {
        Text(title)
            .font(.subheadline)
            .foregroundStyle(Color(Palette.soft))
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
    }
}

/// What someone sees right after installing: what this is, and one clear way in.
private struct WelcomeCard: View {
    let app: AppModel

    var body: some View {
        VStack(spacing: 18) {
            Text("Welcome!").font(.pixel(32)).foregroundStyle(Color(Palette.text))
                .accessibilityAddTraits(.isHeader)
            DailyPreview(board: .firstWall, isMoving: true)
            Text("Bricks are days of coding.\nBusy days are tougher.")
                .font(.callout)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color(Palette.soft))
            Button("Play") {
                app.finishWelcome()
                app.play(.firstWall, isIntro: true)
            }
            .buttonStyle(MintButton())
            Button("Skip intro") { app.finishWelcome() }
                .buttonStyle(ArcadeButton(isPrimary: false))
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color(Palette.card), in: .rect(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.08)) }
    }
}

private struct UtilityLabel: View {
    let title: String
    let icon: PixelIcon

    var body: some View {
        VStack(spacing: 8) {
            icon.frame(height: 28)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(Color(Palette.text))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(Color(Palette.tile), in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.08)) }
        .contentShape(.rect)
    }
}

/// Cards and tiles sink a little under the thumb.
struct PressedRow: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? 0.06 : 0)
            .offset(y: configuration.isPressed ? 2 : 0)
    }
}

extension DailyLog.Status {
    /// What tapping the day's button does, in words.
    var action: String {
        switch self {
        case .ready: "Play Daily Challenge"
        case .unfinished: "Resume Daily Challenge"
        case .scored, .open: "Play for fun"
        }
    }
}

private struct TodayCard: View {
    let app: AppModel
    let today: Int
    /// Passed in, so the countdown moves on every minute.
    let now: Date
    /// Another screen is on top, so nothing here should move.
    let isCovered: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let board = Daily.board(today)
        let status = app.daily.log.status(of: today, today: today)
        VStack(spacing: 14) {
            heading(board)
            switch status {
            case .scored(let score):
                DailyScoreView(score: score)
                DailyActions(app: app, day: today, score: score)
                caption("Next board in \(timeLeft)")
            case .unfinished:
                DailyPreview(board: board, isMoving: false)
                playButton("Resume", status)
                caption("Your scored run is saved.")
            case .ready, .open:
                DailyPreview(board: board, isMoving: !isCovered)
                playButton("Play", status)
                caption("Same board for everyone.\nYour first run is your score. Replay for fun.")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color(Palette.card), in: .rect(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.08)) }
    }

    private func heading(_ board: Board) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Daily Challenge")
                .font(.pixel(24)).lineLimit(1)
                .foregroundStyle(Color(Palette.text))
            Text(verbatim: "\(DailyStore.date(of: today)) · \(board.name)")
                .font(.subheadline)
                .foregroundStyle(Color(Palette.soft))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func playButton(_ title: String, _ status: DailyLog.Status) -> some View {
        Button { app.playDaily(DailyStore.today) } label: {
            HStack(spacing: 12) {
                Image(systemName: "play.fill").font(.system(size: 20))
                Text(title)
            }
        }
        .buttonStyle(MintButton())
        .accessibilityLabel(status.action)
    }

    private var timeLeft: String {
        let seconds = Daily.unixTime(of: today + 1) - now.timeIntervalSince1970
        return Duration.seconds(max(60, seconds)).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .multilineTextAlignment(.center)
            .foregroundStyle(Color(Palette.soft))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 4)
    }
}

/// The way to the player's own graph. It says where signing in stands.
struct GraphRow: View {
    let app: AppModel
    let open: () -> Void

    var body: some View {
        let text = app.graph.summary
        Button(action: open) {
            HStack(spacing: 14) {
                PixelIcon.graph.frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text(text.title)
                        .font(.headline).foregroundStyle(Color(Palette.text))
                    Text(text.detail)
                        .font(.subheadline).foregroundStyle(Color(Palette.soft))
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.headline)
                    .foregroundStyle(Color(Theme.phosphor.accent))
                    .accessibilityHidden(true)
            }
            .padding(16)
            .background(Color(Palette.card), in: .rect(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.16)) }
            .contentShape(.rect)
        }
        .buttonStyle(PressedRow())
        .accessibilityElement(children: .combine)
    }
}

private extension GraphStore {
    var summary: (title: String, detail: String) {
        let play = "Play your GitHub graph"
        switch step {
        case .askingForCode, .waiting: return (play, "Connecting to GitHub…")
        case .loading where years.isEmpty: return (play, "Loading your walls…")
        case .loading, .idle: break
        }
        guard years.isEmpty else {
            let name = login.map { "@\($0)" } ?? "Your walls"
            if !hasToken { return (play, "\(name) · Sign in to refresh") }
            if problem == .offline { return (play, "\(name) · Saved on this iPhone") }
            let count = years.reduce(0) { $0 + $1.walls.count }
            return (play, "\(name) · \(count) \(count == 1 ? "wall" : "walls")")
        }
        if problem != nil { return (play, "That didn’t work. Tap to try again.") }
        if login != nil { return ("No playable walls yet", "Try today’s challenge or Practice.") }
        return (play, hasToken ? "Tap to load your walls." : "Turn your contributions into bricks.")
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
                if today == 1 {
                    Text("Today’s board will be here tomorrow.")
                        .font(.subheadline).foregroundStyle(Color(Palette.soft)).padding(.top, 80)
                }
                LazyVGrid(columns: WallGrid.columns, spacing: 14) {
                    ForEach((1..<max(1, today)).reversed(), id: \.self) { day in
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
                Text("Resume").foregroundStyle(Color(Theme.phosphor.accent))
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
            Self.draw(board, in: context, pitch: size.width / CGFloat(board.columns))
        }
        .aspectRatio(CGFloat(board.columns) / CGFloat(Rules.rows), contentMode: .fit)
        .accessibilityHidden(true)
    }

    static func draw(_ board: Board, in context: GraphicsContext, pitch: CGFloat) {
        for (row, line) in board.rows.enumerated() {
            for (column, mark) in line.enumerated() {
                let color: UIColor? = switch mark {
                case "G": Palette.gold
                case ".": nil
                default: Theme.phosphor.cells[mark.wholeNumberValue ?? 0]
                }
                if let color { fill(row: row, column: column, color, in: context, pitch: pitch) }
            }
        }
    }

    static func fill(row: Int, column: Int, _ color: UIColor, in context: GraphicsContext, pitch: CGFloat) {
        let cell = CGRect(x: CGFloat(column) * pitch, y: CGFloat(row) * pitch, width: pitch, height: pitch)
            .insetBy(dx: pitch * 0.08, dy: pitch * 0.08)
        context.fill(Path(roundedRect: cell, cornerRadius: pitch * 0.18), with: .color(Color(color)))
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
            RunGraph(squares: score.graph, side: 22)
            Text("\(score.points.formatted()) in \(Duration.seconds(score.seconds).formatted(.time(pattern: .minuteSecond)))")
                .font(.pixel(24))
                .foregroundStyle(Color(Palette.text))
        }
    }
}

struct RunGraph: View {
    let squares: [RunSquare]
    let side: CGFloat

    var body: some View {
        // A run shorter than one row is centered.
        let columns = min(7, squares.count)
        Grid(horizontalSpacing: 5, verticalSpacing: 5) {
            ForEach(Array(stride(from: 0, to: squares.count, by: 7)), id: \.self) { start in
                GridRow {
                    ForEach(start..<start + columns, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 4)
                            .fill(index < squares.count ? Color(squares[index].color) : .clear)
                            .frame(width: side, height: side)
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
}

/// Share the scored try, or play the same wall again for fun.
struct DailyActions: View {
    let app: AppModel
    let day: Int
    let score: DailyScore
    @State private var isSharing = false

    var body: some View {
        VStack(spacing: 18) {
            Button("Share result") { isSharing = true }
                .buttonStyle(MintButton())
            Button("Play for fun") { app.play(.daily(day: day, isScored: false)) }
                .buttonStyle(ArcadeButton(isPrimary: false))
        }
        .frame(maxWidth: 360)
        .sheet(isPresented: $isSharing) { ShareSheet(day: day, score: score) }
        #if DEBUG
        // Launch with `-share` to open the picture. ios/screenshots.sh uses it.
        .onAppear { if ProcessInfo.processInfo.arguments.contains("-share") { isSharing = true } }
        #endif
    }
}

#Preview { RootView(app: .shared) }
