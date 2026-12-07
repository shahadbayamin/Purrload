import SwiftUI

/// A single download card: title, progress, speed/ETA, and contextual controls.
struct DownloadRow: View {
    @EnvironmentObject var app: AppState
    let download: Download
    var isHistory: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                stateIcon
                VStack(alignment: .leading, spacing: 2) {
                    Text(download.title).font(.callout.weight(.medium)).lineLimit(2)
                    Text(subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                qualityTag
            }

            if download.state == .downloading || download.state == .paused {
                ProgressView(value: download.progress)
                    .tint(Theme.accent)
                HStack {
                    Text(progressLine).font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(download.progress * 100))%").font(.caption2.monospacedDigit())
                }
            } else if download.state == .failed, let err = download.error {
                Text(err).font(.caption2).foregroundStyle(Theme.danger).lineLimit(2)
            }

            controls
        }
        .padding(10)
        .purrCard()
    }

    // MARK: Pieces

    private var stateIcon: some View {
        Group {
            switch download.state {
            case .downloading: Image(systemName: "arrow.down.circle.fill").foregroundStyle(Theme.accent)
            case .queued:      Image(systemName: "clock.fill").foregroundStyle(.secondary)
            case .paused:      Image(systemName: "pause.circle.fill").foregroundStyle(.orange)
            case .completed:   Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.success)
            case .failed:      Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.danger)
            case .canceled:    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
            }
        }
        .imageScale(.large)
    }

    private var qualityTag: some View {
        Text(download.quality.rawValue.uppercased())
            .font(.caption2.bold())
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Theme.accent.opacity(0.15), in: Capsule())
            .foregroundStyle(Theme.accent)
    }

    private var subtitle: String {
        if let host = URL(string: download.pageUrl ?? download.url)?.host { return host }
        return download.filename ?? ""
    }

    private var progressLine: String {
        var parts: [String] = []
        parts.append("\(Format.bytes(download.downloadedBytes)) / \(Format.bytes(download.totalBytes))")
        let speed = Format.speed(download.speedBytesPerSec)
        if !speed.isEmpty { parts.append(speed) }
        let eta = Format.eta(download.etaSeconds)
        if !eta.isEmpty { parts.append(L("row.eta", eta)) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var controls: some View {
        HStack(spacing: 16) {
            switch download.state {
            case .downloading, .queued:
                iconButton("pause.fill", L("action.pause")) { app.pause(download.id) }
            case .paused:
                iconButton("play.fill", L("action.resume")) { app.resume(download.id) }
            case .failed, .canceled:
                iconButton("arrow.clockwise", L("action.retry")) { app.retry(download.id) }
            case .completed:
                iconButton("folder", L("action.open_folder")) { app.reveal(download) }
            }
            // Delete is ALWAYS available — even while a download is in progress.
            Button { deleteRow() } label: {
                Image(systemName: "trash.fill")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(Theme.danger)
            .help(L("action.remove"))
            Spacer()
        }
        .font(.caption)
    }

    /// Fully remove the item (stops any running download, deletes the record).
    private func deleteRow() {
        app.remove(download.id)
    }

    private func iconButton(_ system: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: system).labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
        .help(label)
    }
}
