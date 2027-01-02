import ChronicleKeeperAccount
import ChronicleKeeperKit
import PDFKit
import SwiftUI

/// The player's Organized Play ID card, drawn from its trimmed PDF, as a card with rounded corners. Clicking or
/// tapping it copies the player's number, and a note on the card says so.
struct OrganizedPlayCardView: View {
    let pdf: Data
    @State private var picture: CardPicture?
    @State private var copiedID: String?
    @State private var hideNote: Task<Void, Never>?

    var body: some View {
        Group {
            // A card with no number to copy is only a picture: a disabled button would draw it pale.
            if picture?.playerID != nil {
                Button(action: copyID) { card }
                    .buttonStyle(.plain)
                    .help("Click to copy your Organized Play ID")
                    .accessibilityHint("Copies your Organized Play ID")
            } else {
                card
            }
        }
        .overlay(alignment: .bottom) { note }
        .task(id: pdf) { picture = CardPicture(pdf: pdf) }
    }

    private var card: some View {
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
    }

    @ViewBuilder private var note: some View {
        if let copiedID {
            // A stack, not a Label: the empty page's ContentUnavailableView styles labels as a large icon over a title.
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("Copied your ID, \(copiedID)")
            }
            .font(.callout.weight(.medium))
            .foregroundStyle(.primary)
            .fixedSize()
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.regularMaterial, in: .rect(cornerRadius: 6))
                .padding(.bottom, 10)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
                .accessibilityHidden(true)
        }
    }

    private func copyID() {
        guard let text = picture?.text,
              let id = OrganizedPlayCardText.copyPlayerID(in: text, to: SystemPasteboard.text) else { return }
        withAnimation { copiedID = id }
        AccessibilityNotification.Announcement("Copied your Organized Play ID, \(id)").post()
        hideNote?.cancel()
        hideNote = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation { copiedID = nil }
        }
    }
}

/// The card's first page as a picture, with its text for VoiceOver and for the player's number.
private struct CardPicture {
    let image: Image
    let text: String
    let description: String
    var playerID: String? { OrganizedPlayCardText.playerID(in: text) }

    /// Pixels a side, so the card stays sharp drawn large on a Retina screen.
    private static let size = CGSize(width: 1400, height: 800)

    init?(pdf: Data) {
        guard let document = PDFDocument(data: pdf), let page = document.page(at: 0) else { return nil }
        // A page only refers to its document, which has to stay while the page is drawn (#254).
        defer { withExtendedLifetime(document) { /* Nothing more to do with it. */ } }
        let thumbnail = page.thumbnail(of: Self.size, for: .cropBox)
        #if os(macOS)
        image = Image(nsImage: thumbnail)
        #else
        image = Image(uiImage: thumbnail)
        #endif
        text = page.string ?? ""
        let lines = text.split(whereSeparator: \.isNewline).joined(separator: ", ")
        description = lines.isEmpty ? "Your Organized Play ID card" : "Your Organized Play ID card: \(lines)"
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
