import ChronicleKeeperAccount
import ChronicleKeeperKit
import ChronicleKeeperSkinUI
import PaintedSkins
import SwiftUI

/// The last refresh, a refresh in progress, or what went wrong.
///
/// Like the system's own bars, its text stops growing at the largest standard size, and a long press shows it larger
/// (the large content viewer). On a narrow screen it drops the "Demo account" label, then takes two lines, rather than
/// wrapping each item letter by letter (#85).
struct StatusBar: View {
    let store: CharacterStore
    let isDemo: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                StatusText(store: store)
                Spacer(minLength: 8)
                DemoControls(isDemo: isDemo, showsLabel: true)
            }
            HStack(spacing: 8) {
                StatusText(store: store)
                Spacer(minLength: 8)
                DemoControls(isDemo: isDemo, showsLabel: false)
            }
            VStack(alignment: .leading, spacing: 4) {
                StatusText(store: store)
                DemoControls(isDemo: isDemo, showsLabel: false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.caption)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .skinBar { $0.background(.bar) }
    }
}

/// The bar's account of reading paizo.com.
private struct StatusText: View {
    let store: CharacterStore

    var body: some View {
        HStack(spacing: 8) {
            if store.isRefreshing {
                RefreshProgressView(progress: store.refreshProgress)
                // What the calls wait on, when they do, so a slow paizo.com doesn't look like a hung app.
                Text(store.refreshProgress?.note ?? "Reading paizo.com…").lineLimit(1)
            } else if let error = store.errorMessage {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                // Never cut short: a site-change message ends with where to find an update.
                Text(error)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            } else if let count = store.boonDownload {
                ProgressView(value: Double(count.done), total: Double(max(count.total, 1)))
                    .frame(width: 120)
                    .accessibilityLabel("Downloading boons")
                Text(store.refreshProgress?.note ?? "Downloading boons: \(count.done) of \(count.total)").lineLimit(1)
            } else if let date = store.lastRefresh {
                Text("Read \(date, format: .relative(presentation: .named))").lineLimit(1)
            }
        }
        .accessibilityShowsLargeContentViewer()
    }
}

/// Leaving the demo, with a label that says it is the demo where there is room for one.
private struct DemoControls: View {
    let isDemo: Bool
    let showsLabel: Bool
    @Environment(AccountSession.self) private var session

    var body: some View {
        if isDemo {
            HStack(spacing: 8) {
                if showsLabel { Text("Demo account").quiet().lineLimit(1) }
                Button("Leave the Demo") { session.leaveDemo() }
                    .lineLimit(1)
                    .accessibilityShowsLargeContentViewer()
            }
        }
    }
}

/// A refresh's progress (R1.18): a bar that fills as paizo.com's answers come back, or a spinner before the first
/// request is known and for an account that reads nothing.
private struct RefreshProgressView: View {
    let progress: RefreshProgress?

    var body: some View {
        if let progress, progress.expected > 0 {
            ProgressView(value: progress.fraction)
                .frame(width: 120)
                .accessibilityLabel("Reading paizo.com")
                .accessibilityValue("\(progress.answered) of \(progress.expected) requests")
        } else {
            ProgressView().controlSize(.small)
        }
    }
}
