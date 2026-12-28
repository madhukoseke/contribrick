import GameCore
import SwiftUI

struct GameScreen: View {
    let session: GameSession
    let app: AppModel

    var body: some View {
        GeometryReader { proxy in
            let safeArea = proxy.safeAreaInsets
            let layout = FieldLayout(
                size: CGSize(
                    width: proxy.size.width + safeArea.leading + safeArea.trailing,
                    height: proxy.size.height + safeArea.top + safeArea.bottom
                ),
                safeArea: safeArea
            )
            ZStack(alignment: .topLeading) {
                FieldView(session: session, layout: layout)
                HUD(session: session, app: app)
                    .frame(width: layout.field.width, height: FieldLayout.hudHeight)
                    .offset(x: layout.field.minX, y: layout.field.minY - FieldLayout.hudHeight)
                Hint(session: session)
                    // Grows upward, so a title never pushes the hint onto the paddle.
                    .frame(width: layout.field.width, height: 240, alignment: .bottom)
                    .offset(x: layout.field.minX, y: layout.field.minY + layout.field.height * 0.78 - 240)
                    .allowsHitTesting(false)
                if session.stage == .paused {
                    PausedOverlay(session: session, app: app).transition(.opacity.animation(.easeOut(duration: 0.15)))
                }
                if session.stage == .finished, let result = session.result {
                    Group {
                        if session.isIntro {
                            IntroResultOverlay(session: session, app: app, result: result)
                        } else {
                            ResultOverlay(session: session, app: app, result: result)
                        }
                    }
                    .transition(.opacity.animation(.easeOut(duration: 0.25)))
                }
            }
            .ignoresSafeArea()
        }
        .background(Color(Palette.glass))
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .bottom)
        .onChange(of: session.stage) { _, stage in
            switch stage {
            case .playing: break
            case .paused: AccessibilityNotification.Announcement("Paused").post()
            case .finished: AccessibilityNotification.ScreenChanged().post()
            }
        }
        .onChange(of: session.lives) { old, new in
            if new < old, new > 0 { AccessibilityNotification.Announcement("Ball lost. \(new) left").post() }
        }
    }
}

// MARK: - Score bar

private struct HUD: View {
    let session: GameSession
    let app: AppModel

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .center) {
                if session.isIntro, !session.hasLaunched {
                    // A new player should see the way out. The score is still zero.
                    Button { app.goHome() } label: {
                        Text("Home").font(.pixel(16)).foregroundStyle(Color(Palette.text))
                            .padding(.horizontal, 12)
                            .frame(minWidth: 44, minHeight: 44)
                            .background(Color(Palette.tile), in: .rect(cornerRadius: 10))
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                } else {
                    score
                }
                Spacer()
                HStack(spacing: 5) {
                    ForEach(0..<min(session.lives, Rules.maxLives), id: \.self) { _ in
                        Circle().fill(Color(Palette.rose)).frame(width: 9, height: 9)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(session.lives == 1 ? "Last ball" : "\(session.lives) balls left")
                Button { session.pause() } label: {
                    HStack(spacing: 4) {
                        ForEach(0..<2, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 1.5).frame(width: 5, height: 16)
                        }
                    }
                    .foregroundStyle(Color(Palette.text))
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
                }
                .accessibilityLabel("Pause")
            }
            .overlay { PullMeter(pulls: session.pulls) }
            GeometryReader { bar in
                Capsule().fill(.white.opacity(0.07))
                Capsule().fill(Color(Theme.phosphor.accent)).frame(width: bar.size.width * session.progress)
            }
            .frame(height: 3)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
    }

    private var score: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(session.score, format: .number)
                .font(.pixelDots(24))
                .foregroundStyle(Color(Theme.phosphor.accent.lighter(0.4)))
            Text(session.multiplier > 1 ? "×\(session.multiplier) combo" : "Score")
                .font(.pixel(16))
                .foregroundStyle(Color(session.multiplier > 1 ? Palette.gold : Palette.muted))
        }
        .accessibilityElement(children: .combine)
    }
}

/// Up to three pulls. Rest days fill it.
private struct PullMeter: View {
    let pulls: Double

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 4) {
                ForEach(0..<Int(Rules.maxPulls), id: \.self) { index in
                    let fill = min(max(pulls - Double(index), 0), 1)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(.white.opacity(0.09))
                        .overlay(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color(Palette.pull).opacity(fill >= 1 ? 1 : 0.45))
                                .frame(width: 22 * fill)
                        }
                        .frame(width: 22, height: 9)
                }
            }
            Text("Pull").font(.pixel(16)).foregroundStyle(Color(pulls >= 1 ? Palette.pull : Palette.muted))
        }
        .accessibilityElement()
        .accessibilityLabel(Int(pulls) == 1 ? "1 pull ready" : "\(Int(pulls)) pulls ready")
    }
}

private struct Hint: View {
    let session: GameSession

    var body: some View {
        Group {
            if session.stage == .playing, session.isWaitingToLaunch {
                VStack(spacing: 22) {
                    if !session.hasLaunched, let title = session.title {
                        Text(title).foregroundStyle(Color(Theme.phosphor.accent))
                    }
                    Text("Slide to aim\nLift to launch")
                    if !session.hasLaunched, let note {
                        Text(note).font(.pixel(16)).foregroundStyle(Color(Palette.muted))
                    }
                }
            } else if session.stage == .playing, session.showsSteerHint {
                Text("Slide to move\nthe paddle")
            } else if session.stage == .playing, session.showsPullHint {
                Text("Flick down\nto pull the ball back")
            }
        }
        .font(.pixel(24))
        .lineSpacing(6)
        .multilineTextAlignment(.center)
        .foregroundStyle(Color(Palette.text))
        .shadow(color: .black, radius: 6)
    }

    private var note: String? {
        if session.isScored { return "Your scored run starts\nwhen you launch" }
        return session.isIntro ? "Your daily try is safe" : nil
    }
}

// MARK: - Overlays

private struct PausedOverlay: View {
    let session: GameSession
    let app: AppModel

    var body: some View {
        // Touches fall through to the field, so resuming and steering are one motion.
        Color.black.opacity(0.55)
            .allowsHitTesting(false)
            .overlay {
                VStack(spacing: 28) {
                    Text("Paused").font(.pixelDots(48)).foregroundStyle(Color(Theme.phosphor.accent))
                    // Kept away from the bottom, where a thumb lands to resume.
                    VStack(spacing: 18) {
                        if !session.isScored {
                            Button("Start over") { session.restart() }
                        }
                        Button("Home") { app.goHome() }
                    }
                    .buttonStyle(ArcadeButton(isPrimary: false))
                    if session.isScored {
                        Text(session.hasLaunched ? "Your try is saved" : "Your try has not started").font(.pixel(16)).foregroundStyle(Color(Palette.muted))
                    }
                }
            }
            .overlay(alignment: .bottom) {
                Text("Touch and hold here\nto keep playing")
                    .font(.pixel(24)).lineSpacing(6)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(Palette.text))
                    .padding(.bottom, 64)
                    .allowsHitTesting(false)
            }
    }
}

private struct ResultOverlay: View {
    let session: GameSession
    let app: AppModel
    let result: Game.Result

    var body: some View {
        VStack(spacing: 18) {
            Text(result.stars > 0 ? "Merged!" : "Game over")
                .font(.pixelDots(48))
                .foregroundStyle(Color(result.stars > 0 ? Theme.phosphor.accent : Palette.rose))
            if case .daily(let day, _) = session.challenge, let score = session.dailyScore {
                Text(DailyStore.title(of: day)).font(.pixel(24)).foregroundStyle(Color(Palette.muted))
                DailyScoreView(score: score) { session.starAppeared($0) }
                DailyActions(app: app, day: day, score: score).padding(.top, 8)
            } else {
                points
                Button(session.challenge == .firstWall ? "Practice again" : "One more go") { session.restart() }
                    .buttonStyle(ArcadeButton(isPrimary: true))
                    .padding(.top, 8)
            }
            if case .graph = session.challenge {
                Button("Your walls") { app.goHome(to: .graph) }
                    .buttonStyle(ArcadeButton(isPrimary: false))
            }
            Button("Home") { app.goHome() }
                .buttonStyle(ArcadeButton(isPrimary: false))
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.72))
        .accessibilityAddTraits(.isModal)
    }

    private var bestText: String {
        if session.place == 1 { return "New high score!" }
        return session.isNewBest ? "New best!" : "Best \(session.best.formatted())"
    }

    @ViewBuilder private var points: some View {
        let won = result.stars > 0
        Group {
            if won {
                StarRow(stars: result.stars) { session.starAppeared($0) }
            }
            if !won {
                Text("\(session.bricksLeft) \(session.bricksLeft == 1 ? "brick" : "bricks") to go")
                    .font(.pixel(32))
                    .foregroundStyle(Color(Palette.text))
            }
            VStack(spacing: 10) {
                if won { row("Bricks", result.score) }
                if result.clearBonus > 0 { row("Cleared", result.clearBonus) }
                if result.perfectBonus > 0 { row("Flawless", result.perfectBonus) }
                if result.comboBonus > 0 { row("Best combo", result.comboBonus) }
                if won { Rectangle().fill(.white.opacity(0.15)).frame(height: 1) }
                row(won ? "Total" : "Score", result.total, isTotal: true)
            }
            .frame(maxWidth: 300)
            Text(bestText)
                .font(.pixel(24))
                .foregroundStyle(Color(session.isNewBest ? Palette.gold : Palette.muted))
        }
    }

    private func row(_ title: String, _ points: Int, isTotal: Bool = false) -> some View {
        HStack {
            Text(title).foregroundStyle(Color(isTotal ? Palette.text : Palette.muted))
            Spacer()
            Text(points, format: .number).foregroundStyle(Color(Palette.text))
        }
        .font(.pixel(24))
        .accessibilityElement(children: .combine)
    }
}

/// Shown once, after the very first game: how it went, and the two things worth coming back for.
private struct IntroResultOverlay: View {
    let session: GameSession
    let app: AppModel
    let result: Game.Result

    private var won: Bool { result.stars > 0 }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 28) {
                    outcome
                    choices
                    VStack(spacing: 16) {
                        Button("Practice again") { session.restart() }
                        Button("Home") { app.goHome() }
                    }
                    .buttonStyle(ArcadeButton(isPrimary: false, isCompact: true))
                }
                .padding(24)
                .frame(maxWidth: 440)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        // The game screen draws under the status bar and the home indicator. This must not.
        .safeAreaPadding(.vertical, 44)
        .background(.black.opacity(0.8))
        .accessibilityAddTraits(.isModal)
    }

    private var outcome: some View {
        VStack(spacing: 14) {
            Text(won ? "Wall cleared!" : "Practice over")
                .font(.pixelDots(40)).lineLimit(1).minimumScaleFactor(0.5)
                .foregroundStyle(Color(won ? Theme.phosphor.accent : Palette.text))
                .accessibilityAddTraits(.isHeader)
            if won {
                StarRow(stars: result.stars) { session.starAppeared($0) }
            } else {
                Text("\(session.bricksLeft) \(session.bricksLeft == 1 ? "brick" : "bricks") to go")
                    .font(.pixel(24)).foregroundStyle(Color(Palette.text))
            }
            Text("\(result.total.formatted()) points").font(.pixel(24)).foregroundStyle(Color(Palette.text))
            if session.isNewBest {
                Text(session.place == 1 ? "New high score!" : "New best!")
                    .font(.pixel(16)).foregroundStyle(Color(Palette.gold))
            }
        }
    }

    private var choices: some View {
        let today = DailyStore.today
        return VStack(spacing: 14) {
            Text("What do you want to play next?")
                .font(.headline).foregroundStyle(Color(Palette.text))
                .multilineTextAlignment(.center)
            Button { app.playDaily(DailyStore.today) } label: {
                Text("Daily Challenge")
            }
            .buttonStyle(MintButton())
            .accessibilityLabel(app.daily.log.status(of: today, today: today).action)
            caption("One scored run a day. No sign-in needed.")
            if app.graph.isAvailable {
                GraphRow(app: app) { app.goHome(to: .graph) }.padding(.top, 8)
            }
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(Color(Palette.soft)).multilineTextAlignment(.center)
    }
}

/// The stars land one at a time.
struct StarRow: View {
    let stars: Int
    let onAppear: (Int) -> Void
    @State private var shown = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 14) {
            ForEach(1...3, id: \.self) { star in
                Text("★").font(.pixel(48))
                    .foregroundStyle(Color(star <= shown ? Palette.gold : .hex(0x2a3342)))
                    .scaleEffect(star <= shown || reduceMotion ? 1 : 0.8)
            }
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0.6), value: shown)
        .accessibilityElement()
        .accessibilityLabel("\(stars) of 3 stars")
        .task {
            for star in 0..<stars {
                guard (try? await Task.sleep(for: .milliseconds(star == 0 ? 350 : 260))) != nil else { return }
                shown = star + 1
                onAppear(shown)
            }
        }
    }
}

struct ArcadeButton: ButtonStyle {
    let isPrimary: Bool
    /// Fills the space it gets, so small buttons can sit side by side.
    var isCompact = false

    func makeBody(configuration: Configuration) -> some View {
        let face = isPrimary ? Color(UIColor.hex(0x14805a)) : Color(UIColor.hex(0x1d2632))
        let edge = isPrimary ? Color(UIColor.hex(0x0a4632)) : Color(UIColor.hex(0x0d131b))
        configuration.label
            .font(.pixel(isCompact ? 16 : isPrimary ? 32 : 24))
            .lineLimit(1)
            .foregroundStyle(.white)
            .padding(.horizontal, isCompact ? 8 : 28)
            .padding(.vertical, isPrimary ? 18 : 14)
            .frame(maxWidth: isCompact ? .infinity : nil)
            .background(face, in: .rect(cornerRadius: 10))
            .offset(y: configuration.isPressed ? 4 : 0)
            .background(edge, in: .rect(cornerRadius: 10).offset(y: 5))
    }
}


/// The one thing to do next. Dark on mint, so nothing else on the screen looks like it.
struct MintButton: ButtonStyle {
    @Environment(\.dynamicTypeSize) private var typeSize

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.pixel(typeSize.isAccessibilitySize ? 32 : 24))
            .lineLimit(1).minimumScaleFactor(0.5)
            .foregroundStyle(Color(Palette.glass))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Color(Theme.phosphor.accent), in: .rect(cornerRadius: 12))
            .contentShape(.rect)
            .offset(y: configuration.isPressed ? 3 : 0)
            .background(Color(Theme.phosphor.cells[2]), in: .rect(cornerRadius: 12).offset(y: 5))
    }
}
