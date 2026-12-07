import Foundation

/// Localized-string lookup that honors the in-app language override
/// (Settings → Language) in addition to the system language.
///
/// Usage: `L("menu.downloads")` or `L("dep.installing_ytdlp")`.
func L(_ key: String, _ args: CVarArg...) -> String {
    let bundle = LocalizationController.shared.bundle
    let format = bundle.localizedString(forKey: key, value: key, table: nil)
    return args.isEmpty ? format : String(format: format, arguments: args)
}

/// Resolves which `.lproj` bundle to use given the user's language preference.
final class LocalizationController: @unchecked Sendable {
    static let shared = LocalizationController()

    private(set) var bundle: Bundle = .module

    /// Call when the language setting changes.
    func setLanguage(_ language: AppLanguage) {
        guard let id = language.localeIdentifier,
              let path = Bundle.module.path(forResource: id, ofType: "lproj"),
              let langBundle = Bundle(path: path) else {
            bundle = .module      // fall back to system-resolved
            return
        }
        bundle = langBundle
    }
}
