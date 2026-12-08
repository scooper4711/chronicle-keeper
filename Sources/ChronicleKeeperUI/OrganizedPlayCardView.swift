import ChronicleKeeperKit
import PDFKit
import SwiftUI

/// The player's Organized Play ID card, drawn from its trimmed PDF, as a card with rounded corners.
struct OrganizedPlayCardView: View {
    let pdf: Data
    @State private var picture: CardPicture?

    var body: some View {
        Group {
            if let picture {
                picture.image
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel(picture.description)
            } else {
                Color.white.aspectRatio(3.5 / 2, contentMode: .fit)
            }
        }
        .clipShape(.rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.black.opacity(0.15)) }
        .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
        .task(id: pdf) { picture = CardPicture(pdf: pdf) }
    }
}

/// The card's first page as a picture, with its text for VoiceOver.
private struct CardPicture {
    let image: Image
    let description: String

    /// Pixels a side, so the card stays sharp drawn large on a Retina screen.
    private static let size = CGSize(width: 1400, height: 800)

    init?(pdf: Data) {
        guard let page = PDFDocument(data: pdf)?.page(at: 0) else { return nil }
        let thumbnail = page.thumbnail(of: Self.size, for: .cropBox)
        #if os(macOS)
        image = Image(nsImage: thumbnail)
        #else
        image = Image(uiImage: thumbnail)
        #endif
        let text = (page.string ?? "").split(whereSeparator: \.isNewline).joined(separator: ", ")
        description = text.isEmpty ? "Your Organized Play ID card" : "Your Organized Play ID card: \(text)"
    }
}

/// The card on its own, as the toolbar's button shows it.
struct OrganizedPlayCardSheet: View {
    let pdf: Data
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            OrganizedPlayCardView(pdf: pdf)
                .frame(maxWidth: 560)
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle("Your \(title) Card")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 360)
        #endif
    }
}
