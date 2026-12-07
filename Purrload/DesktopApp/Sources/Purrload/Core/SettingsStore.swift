import Foundation
import SwiftUI
import ServiceManagement

enum AppTheme: String, Codable, CaseIterable {
    case system, light, dark

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum AppLanguage: String, Codable, CaseIterable {
    case system, en, ar

    var localeIdentifier: String? {
        switch self {
        case .system: return nil
        case .en: return "en"
        case .ar: return "ar"
        }
    }
    var isRTL: Bool { self == .ar }
}

/// User settings, persisted in `UserDefaults`. Observable so the UI updates.
@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    @AppStorage("downloadsDir") var downloadsDirPath: String = Constants.defaultDownloadsDir.path
    @AppStorage("defaultQuality") private var defaultQualityRaw: String = Quality.best.rawValue
    @AppStorage("defaultAudioFormat") private var defaultAudioRaw: String = AudioFormat.m4a.rawValue
    @AppStorage("theme") private var themeRaw: String = AppTheme.system.rawValue
    @AppStorage("language") private var languageRaw: String = AppLanguage.system.rawValue
    @AppStorage("notificationsEnabled") var notificationsEnabled: Bool = true
    @AppStorage("autoStart") var autoStart: Bool = false {
        didSet { applyLoginItem() }
    }
    @AppStorage("autoUpdate") var autoUpdate: Bool = true
    @AppStorage("maxConcurrent") var maxConcurrent: Int = Constants.defaultMaxConcurrent
    @AppStorage("downloadPlaylists") var downloadPlaylists: Bool = false
    @AppStorage("warnDuplicates") var warnDuplicates: Bool = true

    var defaultQuality: Quality {
        get { Quality(rawValue: defaultQualityRaw) ?? .best }
        set { defaultQualityRaw = newValue.rawValue; objectWillChange.send() }
    }
    var defaultAudioFormat: AudioFormat {
        get { AudioFormat(rawValue: defaultAudioRaw) ?? .m4a }
        set { defaultAudioRaw = newValue.rawValue; objectWillChange.send() }
    }
    var theme: AppTheme {
        get { AppTheme(rawValue: themeRaw) ?? .system }
        set { themeRaw = newValue.rawValue; objectWillChange.send() }
    }
    var language: AppLanguage {
        get { AppLanguage(rawValue: languageRaw) ?? .system }
        set { languageRaw = newValue.rawValue; objectWillChange.send() }
    }

    var downloadsDir: URL {
        URL(fileURLWithPath: downloadsDirPath, isDirectory: true)
    }

    private init() {}

    /// Register/unregister the app as a macOS login item (auto-start).
    func applyLoginItem() {
        if #available(macOS 13.0, *) {
            do {
                if autoStart {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                NSLog("Purrload: login item update failed: \(error)")
            }
        }
    }
}
