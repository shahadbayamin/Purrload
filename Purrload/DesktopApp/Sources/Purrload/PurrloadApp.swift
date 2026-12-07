import SwiftUI
import AppKit

@main
struct PurrloadApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState.shared
    @StateObject private var settings = SettingsStore.shared

    var body: some Scene {
        // Menu-bar-only (LSUIElement). The cat icon opens a popover.
        MenuBarExtra {
            MenuBarView()
                .environmentObject(appState)
                .environmentObject(settings)
                .frame(width: 380, height: 520)
                .preferredColorScheme(settings.theme.colorScheme)
                .environment(\.layoutDirection, settings.language.isRTL ? .rightToLeft : .leftToRight)
        } label: {
            // The Purrload cat (user artwork); falls back to an SF Symbol.
            if let img = NSImage.purrCatMenuBar {
                Image(nsImage: img).accessibilityLabel("Purrload")
            } else {
                Image(systemName: "cat.fill").accessibilityLabel("Purrload")
            }
        }
        .menuBarExtraStyle(.window)

        // Standalone Settings window (⌘,)
        Settings {
            SettingsView()
                .environmentObject(appState)
                .environmentObject(settings)
                .preferredColorScheme(settings.theme.colorScheme)
                .environment(\.layoutDirection, settings.language.isRTL ? .rightToLeft : .leftToRight)
                .frame(width: 460)
        }
    }
}

/// Handles process-level lifecycle and kicks off the engine + server.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        LocalizationController.shared.setLanguage(SettingsStore.shared.language)
        SettingsStore.shared.applyLoginItem()
        AppState.shared.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        LocalServer.shared.stop()
    }

    // Keep running when the last window closes — we're a background agent.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
