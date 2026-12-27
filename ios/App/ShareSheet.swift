import CoreTransferable
import GameCore
import SwiftUI

/// Shows the picture before it goes anywhere, with plain text as the other way to share.
struct ShareSheet: View {
    let day: Int
    let score: DailyScore

    @Environment(\.dismiss) private var dismiss
    @State private var picture: ResultPicture?
    @State private var hasCopied = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    ResultCard(day: day, score: score)
                        .clipShape(.rect(cornerRadius: 18))
                        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.14)) }
                        .accessibilityElement()
                        .accessibilityLabel("Picture of your result")
                        .accessibilityValue("\(stars), \(score.outcome), \(score.groupedPoints) points in \(score.clock)")
                    share
                    Button(hasCopied ? "Copied" : "Copy text") {
                        UIPasteboard.general.string = score.shareText(day: day)
                        hasCopied = true
                        AccessibilityNotification.Announcement("Copied").post()
                    }
                    .buttonStyle(ArcadeButton(isPrimary: false, isCompact: true))
                }
                .frame(maxWidth: ResultCard.size.width)
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color(Palette.card))
            .navigationTitle("Share result")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
        .task { picture = ResultPicture(day: day, score: score) }
    }

    @ViewBuilder private var share: some View {
        if let picture {
            ShareLink(
                item: picture, message: Text(verbatim: score.shareMessage(day: day)),
                preview: SharePreview("Contribrick Daily #\(day)", image: picture.image)
            ) { Text("Share") }
                .buttonStyle(MintButton())
        } else {
            // Only if the picture can't be made.
            ShareLink(item: score.shareText(day: day)) { Text("Share") }
                .buttonStyle(MintButton())
        }
    }

    private var stars: String { "\(score.stars) of 3 stars" }
}

/// The card as a file. It is made on this iPhone and only leaves it if the player shares it.
struct ResultPicture: Transferable {
    let png: Data
    let image: Image

    @MainActor init?(day: Int, score: DailyScore) {
        let renderer = ImageRenderer(content: ResultCard(day: day, score: score))
        renderer.scale = 3
        renderer.isOpaque = true
        guard let picture = renderer.uiImage, let png = picture.pngData() else { return nil }
        self.png = png
        image = Image(uiImage: picture)
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.png }
            .suggestedFileName("Contribrick.png")
    }
}
