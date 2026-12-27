import GameCore
import GitHubGraph
import SwiftUI

/// The player's own contribution graph, one wall for each quarter.
struct GraphScreen: View {
    let app: AppModel
    @Environment(\.scenePhase) private var scenePhase

    private var store: GraphStore { app.graph }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 24) {
                    if let problem = store.problem { note(problem.message, color: Palette.rose) }
                    content
                }
                .padding(20)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: isShowingWalls ? .top : .center)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color(Palette.glass))
        .navigationTitle(store.login.map { "@\($0)" } ?? "Your GitHub graph")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if store.login != nil || store.hasToken {
                Menu("More", systemImage: "ellipsis") {
                    if store.hasToken {
                        Button("Refresh", systemImage: "arrow.clockwise") { store.refresh(now: true) }
                    }
                    Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                        store.signOut()
                    }
                }
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { store.refresh() }
        }
    }

    private var isShowingWalls: Bool {
        guard case .waiting = store.step else { return !store.years.isEmpty }
        return false
    }

    @ViewBuilder private var content: some View {
        switch store.step {
        case .waiting(let code): codeCard(code)
        case .askingForCode, .loading:
            if store.years.isEmpty { busy } else { walls }
        case .idle:
            if store.login == nil && !store.hasToken {
                signInCard
            } else {
                if !store.hasToken { signInAgain }
                if !store.years.isEmpty {
                    walls
                } else if store.login != nil {
                    note("Not enough green for a wall yet. The daily board is always there.")
                } else {
                    Button("Try again") { store.refresh(now: true) }.buttonStyle(ArcadeButton(isPrimary: true))
                }
            }
        }
    }

    private var signInCard: some View {
        VStack(spacing: 24) {
            Text("Play your GitHub graph")
                .font(.pixel(32)).lineLimit(1).minimumScaleFactor(0.5)
                .foregroundStyle(Color(Palette.text))
                .accessibilityAddTraits(.isHeader)
            note("Sign in with GitHub to turn your public contributions into playable walls. Busier days make tougher bricks.")
            Button("Sign in") { store.signIn() }.buttonStyle(ArcadeButton(isPrimary: true))
            note("Contribrick can only read what GitHub shows publicly. It can't change anything.")
        }
    }

    private var signInAgain: some View {
        VStack(spacing: 18) {
            if store.problem == nil { note("Sign in again to update your walls.") }
            Button("Sign in") { store.signIn() }.buttonStyle(ArcadeButton(isPrimary: false))
        }
    }

    private func codeCard(_ code: GitHubClient.SignInCode) -> some View {
        VStack(spacing: 24) {
            VStack(spacing: 12) {
                note("Your code")
                Text(code.text)
                    .font(.pixel(40)).lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle(Color(Palette.gold))
                    .accessibilityLabel(code.text.map(String.init).joined(separator: " "))
            }
            Button("Open GitHub") { store.openGitHub() }.buttonStyle(ArcadeButton(isPrimary: true))
            note("This copies the code. Paste it on GitHub and approve Contribrick, and your walls will load.")
            Button("Cancel") { store.cancel() }.buttonStyle(ArcadeButton(isPrimary: false))
        }
    }

    private var busy: some View {
        VStack(spacing: 18) {
            ProgressView().controlSize(.large)
            note(store.step == .loading ? "Reading your graph" : "Asking GitHub for a code")
        }
    }

    private var walls: some View {
        LazyVGrid(columns: WallGrid.columns, alignment: .leading, spacing: 14) {
            ForEach(store.years) { year in
                Section {
                    ForEach(year.walls) { wall in
                        Button { app.play(.graph(wall)) } label: {
                            WallTile(board: wall) {
                                let best = app.scores.scores.best(on: wall.id)
                                if best > 0 {
                                    Text(best, format: .number).foregroundStyle(Color(Palette.gold))
                                } else {
                                    Text("Play").foregroundStyle(Color(Theme.phosphor.accent))
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text(String(year.id))
                        .font(.pixel(24))
                        .foregroundStyle(Color(Palette.text))
                        .padding(.top, 8)
                        .accessibilityAddTraits(.isHeader)
                }
            }
        }
    }

    private func note(_ text: String, color: UIColor = Palette.muted) -> some View {
        Text(text)
            .font(.pixel(16)).lineSpacing(5)
            .multilineTextAlignment(.center)
            .foregroundStyle(Color(color))
    }
}

private extension GitHubClient.Problem {
    var message: String {
        switch self {
        case .offline: "No connection. Try again when you're online."
        case .codeExpired: "That code ran out. Sign in again for a new one."
        case .declined: "GitHub says the sign-in was declined."
        case .signedOut: "GitHub signed you out. Sign in again to update your walls."
        case .busy: "GitHub is busy. Try again in a minute."
        case .unexpected: "GitHub sent something unexpected. Try again later."
        }
    }
}
