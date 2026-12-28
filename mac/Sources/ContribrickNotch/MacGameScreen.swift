import GameCore
import SwiftUI

struct MacGameScreen: View {
    let session: MacSession
    let state: PanelState
    let close: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let layout = FieldLayout(
                size: proxy.size, safeArea: EdgeInsets(top: state.topInset, leading: 0, bottom: 0, trailing: 0)
            )
            ZStack(alignment: .topLeading) {
                MacFieldView(session: session, layout: layout, isOpen: state.isOpen)
                // Joins the panel to the notch.
                LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: state.topInset + 12)
                    .allowsHitTesting(false)
                HUD(session: session)
                    .frame(width: layout.field.width, height: FieldLayout.hudHeight)
                    .offset(x: layout.field.minX, y: layout.field.minY - FieldLayout.hudHeight)
                if session.stage == .playing, session.isWaitingToLaunch {
                    LaunchHint(session: session)
                        .frame(width: layout.field.width, height: 200, alignment: .bottom)
                        .offset(x: layout.field.minX, y: layout.field.minY + layout.field.height * 0.8 - 200)
                        .allowsHitTesting(false)
                }
                switch session.stage {
                case .playing: EmptyView()
                case .paused: PausedOverlay(session: session, close: close)
                case .finished:
                    if let result = session.result { ResultOverlay(session: session, result: result, close: close) }
                }
                Text(keys)
                    .font(.pixel(16))
                    .foregroundStyle(Color(Palette.muted))
                    .frame(width: proxy.size.width, height: FieldLayout.thumbZone)
                    .offset(y: proxy.size.height - FieldLayout.thumbZone)
                    .allowsHitTesting(false)
            }
        }
        .background(Color(Palette.glass))
        .environment(\.colorScheme, .dark)
    }

    private var keys: String {
        switch session.stage {
        case .playing: session.hasLaunched ? "Space pull   Esc pause" : "Esc close"
        case .paused: "Space carry on   Esc close"
        case .finished: "Space play again   Esc close"
        }
    }
}

private struct HUD: View {
    let session: MacSession

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.score, format: .number)
                        .font(.pixelDots(24))
                        .foregroundStyle(Color(Theme.phosphor.accent.lighter(0.4)))
                    Text(session.multiplier > 1 ? "×\(session.multiplier) combo" : "Score")
                        .font(.pixel(16))
                        .foregroundStyle(Color(session.multiplier > 1 ? Palette.gold : Palette.muted))
                }
                .accessibilityElement(children: .combine)
                Spacer()
                HStack(spacing: 5) {
                    ForEach(0..<min(session.lives, Rules.maxLives), id: \.self) { _ in
                        Circle().fill(Color(Palette.rose)).frame(width: 9, height: 9)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(session.lives == 1 ? "Last ball" : "\(session.lives) balls left")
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
        .allowsHitTesting(false)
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

private struct LaunchHint: View {
    let session: MacSession

    var body: some View {
        VStack(spacing: 16) {
            if !session.hasLaunched {
                Text("Today's board\n\(session.boardName)").foregroundStyle(Color(Theme.phosphor.accent))
            }
            Text("Click to launch")
            if !session.hasLaunched {
                Text("Just for fun. Nothing is saved.").font(.pixel(16)).foregroundStyle(Color(Palette.muted))
            }
        }
        .font(.pixel(24))
        .lineSpacing(6)
        .multilineTextAlignment(.center)
        .foregroundStyle(Color(Palette.text))
        .shadow(color: .black, radius: 6)
    }
}

private struct PausedOverlay: View {
    let session: MacSession
    let close: () -> Void

    var body: some View {
        // Clicks beside the buttons reach the field, which carries on.
        Color.black.opacity(0.6)
            .allowsHitTesting(false)
            .overlay {
                VStack(spacing: 24) {
                    Text("Paused").font(.pixelDots(48)).foregroundStyle(Color(Theme.phosphor.accent))
                    Text("Click to carry on").font(.pixel(24)).foregroundStyle(Color(Palette.text))
                    VStack(spacing: 16) {
                        Button("Start over") { session.restart() }
                        Button("Close", action: close)
                    }
                    .buttonStyle(NotchButtonStyle(isPrimary: false))
                }
            }
    }
}

private struct ResultOverlay: View {
    let session: MacSession
    let result: Game.Result
    let close: () -> Void

    private var won: Bool { result.stars > 0 }

    var body: some View {
        VStack(spacing: 18) {
            Text(won ? "Merged!" : "Game over")
                .font(.pixelDots(48))
                .foregroundStyle(Color(won ? Theme.phosphor.accent : Palette.rose))
            if won {
                HStack(spacing: 14) {
                    ForEach(1...3, id: \.self) { star in
                        Text("★").font(.pixel(48))
                            .foregroundStyle(Color(star <= result.stars ? Palette.gold : .hex(0x2a3342)))
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("\(result.stars) of 3 stars")
            } else {
                Text("\(session.bricksLeft) \(session.bricksLeft == 1 ? "brick" : "bricks") to go")
                    .font(.pixel(24)).foregroundStyle(Color(Palette.text))
            }
            Text("\(result.total.formatted()) points").font(.pixel(24)).foregroundStyle(Color(Palette.text))
            Text(session.isNewBest ? "Your best so far" : "Best \(session.best.formatted())")
                .font(.pixel(16))
                .foregroundStyle(Color(session.isNewBest ? Palette.gold : Palette.muted))
            Button("One more go") { session.restart() }
                .buttonStyle(NotchButtonStyle(isPrimary: true))
                .padding(.top, 8)
            Button("Close", action: close)
                .buttonStyle(NotchButtonStyle(isPrimary: false))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.78))
        // A click meant for the ball must not land on the field behind this.
        .contentShape(.rect)
    }
}

private struct NotchButtonStyle: ButtonStyle {
    let isPrimary: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.pixel(24))
            .lineLimit(1)
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Color(UIColor.hex(isPrimary ? 0x14805a : 0x1d2632)), in: .rect(cornerRadius: 10))
            .contentShape(.rect)
            .offset(y: configuration.isPressed ? 4 : 0)
            .background(Color(UIColor.hex(isPrimary ? 0x0a4632 : 0x0d131b)), in: .rect(cornerRadius: 10).offset(y: 5))
    }
}
