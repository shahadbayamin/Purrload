import SwiftUI
import AppKit

struct SettingsView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        TabView {
            general.tabItem { Label(L("settings.general"), systemImage: "gearshape") }
            downloads.tabItem { Label(L("menu.downloads"), systemImage: "arrow.down.circle") }
            about.tabItem { Label(L("settings.about"), systemImage: "info.circle") }
        }
        .padding(20)
        .frame(width: 460, height: 420)
    }

    // MARK: General

    private var general: some View {
        Form {
            Section {
                HStack {
                    Text(settings.downloadsDirPath).lineLimit(1).truncationMode(.middle)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(L("settings.choose")) { chooseFolder() }
                }
            } header: { Text(L("settings.folder")) }

            Section {
                Picker(L("settings.theme"), selection: themeBinding) {
                    Text(L("theme.system")).tag(AppTheme.system)
                    Text(L("theme.light")).tag(AppTheme.light)
                    Text(L("theme.dark")).tag(AppTheme.dark)
                }
                Picker(L("settings.language"), selection: languageBinding) {
                    Text(L("lang.system")).tag(AppLanguage.system)
                    Text("English").tag(AppLanguage.en)
                    Text("العربية").tag(AppLanguage.ar)
                }
            } header: { Text(L("settings.appearance")) }

            Section {
                Toggle(L("settings.notifications"), isOn: $settings.notificationsEnabled)
                Toggle(L("settings.autostart"), isOn: $settings.autoStart)
                Toggle(L("settings.autoupdate"), isOn: $settings.autoUpdate)
            } header: { Text(L("settings.system")) }
        }
        .formStyle(.grouped)
    }

    // MARK: Downloads

    private var downloads: some View {
        Form {
            Section {
                Picker(L("settings.default_quality"), selection: qualityBinding) {
                    ForEach(Quality.allCases, id: \.self) { q in
                        Text(q.rawValue).tag(q)
                    }
                }
                Picker(L("settings.default_audio"), selection: audioBinding) {
                    Text("MP3").tag(AudioFormat.mp3)
                    Text("M4A").tag(AudioFormat.m4a)
                }
            } header: { Text(L("settings.defaults")) }

            Section {
                Stepper(value: $settings.maxConcurrent, in: 1...8) {
                    Text(L("settings.max_concurrent", settings.maxConcurrent))
                }
                .onChange(of: settings.maxConcurrent) { _, n in
                    Task { await DownloadManager.shared.setMaxConcurrent(n) }
                }
                Toggle(L("settings.warn_duplicates"), isOn: $settings.warnDuplicates)
                Toggle(L("settings.playlists"), isOn: $settings.downloadPlaylists)
            } header: { Text(L("settings.behavior")) }
        }
        .formStyle(.grouped)
    }

    // MARK: About

    private var about: some View {
        VStack(spacing: 12) {
            CatLogo(size: 64)
            Text("Purrload").font(.title2.bold())
            Text("v\(Constants.version)").foregroundStyle(.secondary)
            Text(L("about.tagline")).multilineTextAlignment(.center).font(.callout)
            Divider()
            Text(L("about.legal"))
                .font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    // MARK: Bindings

    private var themeBinding: Binding<AppTheme> {
        Binding(get: { settings.theme }, set: { settings.theme = $0 })
    }
    private var languageBinding: Binding<AppLanguage> {
        Binding(get: { settings.language }, set: {
            settings.language = $0
            LocalizationController.shared.setLanguage($0)
        })
    }
    private var qualityBinding: Binding<Quality> {
        Binding(get: { settings.defaultQuality }, set: { settings.defaultQuality = $0 })
    }
    private var audioBinding: Binding<AudioFormat> {
        Binding(get: { settings.defaultAudioFormat }, set: { settings.defaultAudioFormat = $0 })
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = settings.downloadsDir
        if panel.runModal() == .OK, let url = panel.url {
            settings.downloadsDirPath = url.path
        }
    }
}
