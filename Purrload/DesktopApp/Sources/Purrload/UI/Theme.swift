import SwiftUI
import AppKit

extension NSImage {
    /// The Purrload cat logo bundled with the app (the user's artwork).
    static let purrCat: NSImage? = {
        guard let url = Bundle.module.url(forResource: "PurrloadCat", withExtension: "png"),
              let img = NSImage(contentsOf: url) else { return nil }
        return img
    }()

    /// A menu-bar-sized (18pt) copy of the cat, rendered in color.
    static let purrCatMenuBar: NSImage? = {
        guard let base = purrCat else { return nil }
        let side: CGFloat = 18
        let img = NSImage(size: NSSize(width: side, height: side))
        img.lockFocus()
        base.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        img.unlockFocus()
        img.isTemplate = false   // keep the ginger colors
        return img
    }()
}

/// Cat-themed palette and shared view helpers.
enum Theme {
    // Warm "ginger cat" accent used across the UI + branding.
    static let accent = Color(red: 0.96, green: 0.55, blue: 0.16)      // #F58C29
    static let accentSoft = Color(red: 0.99, green: 0.78, blue: 0.55)
    static let success = Color(red: 0.30, green: 0.78, blue: 0.47)
    static let danger  = Color(red: 0.90, green: 0.32, blue: 0.30)

    static let cornerRadius: CGFloat = 12
}

extension Color {
    static let purrAccent = Theme.accent
}

/// Frosted card background matching macOS materials.
struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Theme.cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadius)
                    .strokeBorder(Color.primary.opacity(0.06))
            )
    }
}

extension View {
    func purrCard() -> some View { modifier(CardBackground()) }
}

/// Human-readable byte + speed + duration formatting.
enum Format {
    static func bytes(_ n: Int64?) -> String {
        guard let n, n > 0 else { return "—" }
        return ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
    }
    static func speed(_ bytesPerSec: Double) -> String {
        guard bytesPerSec > 0 else { return "" }
        return ByteCountFormatter.string(fromByteCount: Int64(bytesPerSec), countStyle: .file) + "/s"
    }
    static func eta(_ seconds: Int?) -> String {
        guard let s = seconds, s > 0 else { return "" }
        let f = DateComponentsFormatter()
        f.allowedUnits = s >= 3600 ? [.hour, .minute, .second] : [.minute, .second]
        f.unitsStyle = .abbreviated
        return f.string(from: TimeInterval(s)) ?? ""
    }
    static func duration(_ seconds: Int?) -> String {
        guard let s = seconds, s > 0 else { return "" }
        let f = DateComponentsFormatter()
        f.allowedUnits = [.hour, .minute, .second]
        f.unitsStyle = .positional
        f.zeroFormattingBehavior = .pad
        return f.string(from: TimeInterval(s)) ?? ""
    }
}
