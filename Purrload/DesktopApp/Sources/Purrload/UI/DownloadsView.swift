import SwiftUI

struct DownloadsView: View {
    @EnvironmentObject var app: AppState

    private var active: [Download] {
        app.downloads.filter { $0.state != .completed }
    }

    var body: some View {
        if active.isEmpty {
            EmptyState(icon: "arrow.down.circle",
                       title: L("empty.no_downloads"),
                       subtitle: L("empty.no_downloads_hint"))
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(active) { d in
                        DownloadRow(download: d)
                    }
                }
                .padding(12)
            }
        }
    }
}

struct HistoryView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(spacing: 0) {
            if app.history.isEmpty {
                EmptyState(icon: "clock.arrow.circlepath",
                           title: L("empty.no_history"),
                           subtitle: L("empty.no_history_hint"))
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(app.history) { d in
                            DownloadRow(download: d, isHistory: true)
                        }
                    }
                    .padding(12)
                }
                HStack {
                    Spacer()
                    Button(role: .destructive) { app.clearHistory() } label: {
                        Label(L("history.clear"), systemImage: "trash")
                    }
                    .buttonStyle(.plain).font(.caption)
                }
                .padding(.horizontal, 14).padding(.vertical, 6)
            }
        }
    }
}

struct EmptyState: View {
    let icon: String
    let title: String
    let subtitle: String
    var body: some View {
        VStack(spacing: 10) {
            CatLogo(size: 54).opacity(0.6)
            Image(systemName: icon).font(.title2).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}
