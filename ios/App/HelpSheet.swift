import GameCore
import SwiftUI

/// The rules on one page.
struct HelpSheet: View {
    let app: AppModel
    @Environment(\.dismiss) private var dismiss

    /// The same page as the Support URL on the App Store.
    private static let support = URL(string: "https://github.com/madhukoseke/contribrick/issues")!

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    bricks
                    rule("Aim and launch", "Slide anywhere to aim. Lift to launch.")
                    rule("Keep it in play", "Slide to move the paddle. Lift during play to slow down and pause.")
                    rule("Break bricks", "Brighter green bricks take more hits. Gold marks the busiest day.")
                    rule("Pull the ball back", "Collect four rest tiles to charge a pull. Flick down to use it.")
                    rule("Daily Challenge", "Your first launch starts the scored run. You can resume it, and replay for fun afterward.")
                    if app.graph.isAvailable {
                        rule("Your GitHub graph", "Connecting is optional. Your public activity creates the walls.")
                    }
                    Button("Try Practice") {
                        dismiss()
                        app.play(.firstWall)
                    }
                    .buttonStyle(MintButton())
                    .padding(.vertical, 8)
                    about
                }
                .padding(20)
                .frame(maxWidth: 440)
                .frame(maxWidth: .infinity)
            }
            .background(Color(Palette.card))
            .navigationTitle("How to play")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }

    /// Which build this is, for anyone reporting a problem.
    private var about: some View {
        VStack(spacing: 0) {
            Link(destination: Self.support) {
                Text("Report a problem")
                    .foregroundStyle(Color(Theme.phosphor.accent))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            Text("Version \(info("CFBundleShortVersionString")) (\(info("CFBundleVersion")))")
                .foregroundStyle(Color(Palette.soft))
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity)
    }

    private func info(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "?"
    }

    /// Every kind of tile, with the hits it takes.
    private var bricks: some View {
        HStack(alignment: .top, spacing: 0) {
            brick(Theme.phosphor.cells[0], "Rest")
            brick(Theme.phosphor.cells[1], "1 hit")
            brick(Theme.phosphor.cells[2], "1 hit")
            brick(Theme.phosphor.cells[3], "2 hits")
            brick(Theme.phosphor.cells[4], "3 hits")
            brick(Palette.gold, "4 hits")
        }
        .accessibilityHidden(true)
    }

    private func brick(_ color: UIColor, _ hits: String) -> some View {
        VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 7).fill(Color(color))
                .strokeBorder(.white.opacity(0.12))
                .frame(width: 36, height: 36)
            Text(hits).font(.caption).foregroundStyle(Color(Palette.soft))
                .lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity)
    }

    private func rule(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.pixel(16)).foregroundStyle(Color(Theme.phosphor.accent))
                .accessibilityAddTraits(.isHeader)
            Text(text).font(.callout).foregroundStyle(Color(Palette.text))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
