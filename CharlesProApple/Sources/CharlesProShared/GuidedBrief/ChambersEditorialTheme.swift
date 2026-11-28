import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Chambers Oxford Editorial Theme (Adaptive Light & Dark Mode)
// Baskerville (legible non-cursive legal headings & quotes) + Avenir Next (crisp UI & body prose).
// Translucent workspace surfaces let the user's chosen Liquid Glass backdrop shine through cleanly.

public enum ChambersEditorialTheme {

    // MARK: Adaptive Color Tokens (High-Contrast Ink + Translucent Surfaces)

    /// Subtle translucent scrim over the active ScholarBackdrop (never buries the theme color).
    public static let workspaceScrim = Color.adaptive(
        light: (0.985, 0.978, 0.962, 0.64),
        dark:  (0.050, 0.080, 0.160, 0.36)
    )

    public static let paperCanvas = Color.adaptive(
        light: (0.976, 0.965, 0.941),
        dark:  (0.067, 0.082, 0.118)
    )

    public static let paperElevated = Color.adaptive(
        light: (1.000, 1.000, 1.000, 0.88),
        dark:  (0.075, 0.110, 0.200, 0.58)
    )

    public static let paperSubtle = Color.adaptive(
        light: (0.941, 0.922, 0.886, 0.85),
        dark:  (1.000, 1.000, 1.000, 0.12)
    )

    /// Clean translucent editorial canvas for notes & step editors (never a solid black box).
    public static let notesCanvasFill = Color.adaptive(
        light: (1.000, 1.000, 1.000, 0.86),
        dark:  (1.000, 1.000, 1.000, 0.10)
    )

    public static let notesCanvasBorder = Color.adaptive(
        light: (0.110, 0.106, 0.098, 0.16),
        dark:  (1.000, 1.000, 1.000, 0.24)
    )

    /// Sharper ink tokens for razor-clear legibility over luminous Liquid Glass backdrops.
    public static let inkPrimary = Color.adaptive(
        light: (0.075, 0.075, 0.078),
        dark:  (0.988, 0.982, 0.965)
    )

    public static let inkSecondary = Color.adaptive(
        light: (0.247, 0.239, 0.227),
        dark:  (0.865, 0.890, 0.940)
    )

    public static let inkTertiary = Color.adaptive(
        light: (0.420, 0.404, 0.384),
        dark:  (0.700, 0.745, 0.825)
    )

    public static let accent = Color.adaptive(
        light: (0.451, 0.294, 0.133),
        dark:  (0.925, 0.775, 0.485)
    )

    public static let verified = Color.adaptive(
        light: (0.110, 0.384, 0.247),
        dark:  (0.380, 0.850, 0.610)
    )

    public static let caution = Color.adaptive(
        light: (0.620, 0.329, 0.075),
        dark:  (0.965, 0.750, 0.365)
    )

    public static let danger = Color.adaptive(
        light: (0.710, 0.165, 0.165),
        dark:  (0.945, 0.445, 0.445)
    )

    public static let hairline = Color.adaptive(
        light: (0.075, 0.075, 0.078, 0.14),
        dark:  (1.000, 1.000, 1.000, 0.20)
    )

    // MARK: Oxford Editorial Typography (Legible Baskerville + Avenir Next, Zero Hard-to-Read Cursive)

    public static let caseTitleFont = Font.custom("Baskerville-SemiBold", size: 24, relativeTo: .title2)
    public static let stepHeadingFont = Font.custom("Baskerville-SemiBold", size: 20, relativeTo: .title3)
    public static let quoteFont = Font.custom("Baskerville", size: 15.5, relativeTo: .subheadline)
    public static let proseFont = Font.custom("AvenirNext-Regular", size: 15.5, relativeTo: .body)
    public static let proseMediumFont = Font.custom("AvenirNext-Medium", size: 15.5, relativeTo: .body)
    public static let promptFont = Font.custom("AvenirNext-Regular", size: 14.5, relativeTo: .subheadline)
    public static let captionFont = Font.custom("AvenirNext-Medium", size: 12.5, relativeTo: .caption)
    public static let pinMonoFont = Font.system(.caption, design: .monospaced).weight(.semibold)

    public static let readableMaxWidth: CGFloat = 720
}

private extension Color {
    static func adaptive(
        light: (Double, Double, Double, Double),
        dark: (Double, Double, Double, Double)
    ) -> Color {
        #if canImport(UIKit)
        return Color(UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: c.3)
        })
        #elseif canImport(AppKit)
        return Color(NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let c = isDark ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: c.3)
        })
        #else
        return Color(red: light.0, green: light.1, blue: light.2, opacity: light.3)
        #endif
    }

    static func adaptive(
        light: (Double, Double, Double),
        dark: (Double, Double, Double)
    ) -> Color {
        adaptive(
            light: (light.0, light.1, light.2, 1.0),
            dark: (dark.0, dark.1, dark.2, 1.0)
        )
    }
}
