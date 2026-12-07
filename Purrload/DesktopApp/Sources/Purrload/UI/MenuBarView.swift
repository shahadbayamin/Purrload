import SwiftUI
import AppKit

/// The main popover shown from the menu-bar cat icon.
struct MenuBarView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var settings: SettingsStore
    @State private var tab: Tab = .downloads

    enum Tab: Hashable { case downloads, history }

    var body: some View {
        VStack(spacing: 0) {
            header
            dependencyBanner
            Picker("", selection: $tab) {
                Text(L("menu.downloads")).tag(Tab.downloads)
                Text(L("menu.history")).tag(Tab.history)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            Group {
                switch tab {
                case .downloads: DownloadsView()
                case .history:   HistoryView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
            footer
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            CatLogo(size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text("Purrload").font(.headline)
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(app.serverRunning ? Theme.success : .secondary)
            }
            Spacer()
            if app.activeCount > 0 {
                Text("\(app.activeCount)")
                    .font(.caption.bold())
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Theme.accent, in: Capsule())
                    .foregroundStyle(.white)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    private var statusText: String {
        app.serverRunning ? L("status.ready") : L("status.starting")
    }

    @ViewBuilder
    private var dependencyBanner: some View {
        switch app.dependencyStatus {
        case .installing(let step):
            banner(icon: "arrow.down.circle", text: step, tint: Theme.accent, spin: true)
        case .failed(let message):
            banner(icon: "exclamationmark.triangle.fill", text: message, tint: Theme.danger, spin: false)
        default:
            EmptyView()
        }
    }

    private func banner(icon: String, text: String, tint: Color, spin: Bool) -> some View {
        HStack(spacing: 8) {
            if spin { ProgressView().controlSize(.small) }
            else { Image(systemName: icon).foregroundStyle(tint) }
            Text(text).font(.caption).lineLimit(2)
            Spacer()
        }
        .padding(8)
        .background(tint.opacity(0.12))
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    private var footer: some View {
        HStack {
            SettingsLink {
                Label(L("menu.settings"), systemImage: "gearshape")
            }
            .buttonStyle(.plain)
            Spacer()
            Button {
                app.reveal(Download.placeholderForFolder())
            } label: {
                Label(L("menu.open_folder"), systemImage: "folder")
            }
            .buttonStyle(.plain)
            Spacer()
            Button {
                NSApp.terminate(nil)
            } label: {
                Label(L("menu.quit"), systemImage: "power")
            }
            .buttonStyle(.plain)
        }
        .font(.caption)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

/// The Purrload cat mark. Uses the bundled artwork (the user's image) when
/// available, falling back to an SF Symbol.
struct CatLogo: View {
    var size: CGFloat = 32
    var body: some View {
        Group {
            if let img = NSImage.purrCat {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                ZStack {
                    Circle().fill(Theme.accent.opacity(0.18))
                    Image(systemName: "cat.fill")
                        .resizable().scaledToFit()
                        .padding(size * 0.18)
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .frame(width: size, height: size)
    }
}

extension Download {
    /// Sentinel used by "Open folder" to reveal the downloads directory.
    static func placeholderForFolder() -> Download {
        var d = Download(request: DownloadRequest(url: "", quality: .best))
        d.filePath = nil
        return d
    }
}
