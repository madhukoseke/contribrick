import GameCore
import SwiftUI

/// The best games on this device. Only ever your own, never compared with anyone else's.
struct ScoresScreen: View {
    let app: AppModel

    var body: some View {
        let top = app.scores.scores.top
        ScrollView {
            if top.isEmpty {
                Text("No scores yet.\nA wall is waiting.")
                    .font(.pixel(16)).lineSpacing(5)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(Palette.muted))
                    .padding(.top, 80)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(top.enumerated()), id: \.offset) { index, entry in
                        row(place: index + 1, entry)
                        if index < top.count - 1 { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }
                    }
                }
                .padding(.horizontal, 16)
                .background(.white.opacity(0.04), in: .rect(cornerRadius: 12))
                .padding(20)
            }
        }
        .frame(maxWidth: .infinity)
        .background(Color(Palette.glass))
        .navigationTitle("My scores")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Daily scores are saved as "Daily #26", and the date says more. The practice wall was called
    /// "First wall" in version 1.0, and saved scores still say so.
    private func name(of entry: HighScores.Entry) -> String {
        if entry.wall == Board.firstWall.id { return "Practice" }
        guard entry.wall.hasPrefix("daily-"), let day = Int(entry.wall.dropFirst(6)) else { return entry.name }
        return "Daily, \(DailyStore.date(of: day))"
    }

    private func row(place: Int, _ entry: HighScores.Entry) -> some View {
        let isFirst = place == 1
        return HStack(spacing: 12) {
            Text("\(place)")
                .foregroundStyle(Color(isFirst ? Palette.gold : Palette.muted))
                .frame(width: 32, alignment: .leading)
            Text(name(of: entry)).lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(Color(Palette.text))
            Spacer()
            Text(entry.points, format: .number).foregroundStyle(Color(isFirst ? Palette.gold : Palette.text))
        }
        .font(.pixel(isFirst ? 24 : 16))
        .padding(.vertical, isFirst ? 20 : 16)
        .accessibilityElement(children: .combine)
    }
}
