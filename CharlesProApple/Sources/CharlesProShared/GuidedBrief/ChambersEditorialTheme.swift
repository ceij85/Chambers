import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Chambers Editorial & Optical Paper Theme (Adaptive Light & Dark Mode)
// Baskerville (legible editorial legal headings & quotes) + Avenir Next (crisp UI & prose).
// Restraint-first palette inspired by classic legal typography & Apple native Liquid Glass:
// Crisp ink hierarchy, precision hairline rules, and coherent sapphire-cobalt accents.

public enum ChambersEditorialTheme {

    // MARK: Adaptive Color Tokens (High-Contrast Ink + Optical Paper & Glass Surfaces)

    /// Minimal clear scrim so backdrop depth and paper texture refract cleanly through Clear Liquid Glass.
    public static let workspaceScrim = Color.adaptive(
        light: (0.976, 0.969, 0.949, 0.16),
        dark:  (0.045, 0.055, 0.075, 0.10)
    )

    public static let paperCanvas = Color.adaptive(
        light: (0.973, 0.961, 0.933),
        dark:  (0.067, 0.075, 0.090)
    )

    public static let paperElevated = Color.adaptive(
        light: (1.000, 0.996, 0.988, 0.54),
        dark:  (1.000, 1.000, 1.000, 0.065)
    )

    public static let paperSubtle = Color.adaptive(
        light: (0.933, 0.918, 0.882, 0.42),
        dark:  (1.000, 1.000, 1.000, 0.05)
    )

    /// Whisper-thin clear surface for nested rows and input wells inside Clear Glass cards.
    public static let notesCanvasFill = Color.adaptive(
        light: (1.000, 0.996, 0.988, 0.46),
        dark:  (1.000, 1.000, 1.000, 0.045)
    )

    public static let notesCanvasBorder = Color.adaptive(
        light: (0.090, 0.095, 0.110, 0.13),
        dark:  (1.000, 1.000, 1.000, 0.18)
    )

    /// High-acuity matte-friendly ink tokens for sharp contrast on matte and OLED displays.
    public static let inkPrimary = Color.adaptive(
        light: (0.078, 0.082, 0.098),
        dark:  (0.965, 0.962, 0.948)
    )

    public static let inkSecondary = Color.adaptive(
        light: (0.255, 0.267, 0.298),
        dark:  (0.815, 0.842, 0.892)
    )

    public static let inkTertiary = Color.adaptive(
        light: (0.430, 0.440, 0.470),
        dark:  (0.630, 0.665, 0.730)
    )

    /// Signature Oxford Cobalt accent (clean, intellectual, and cohesive with Cobalt Skyline & Paper themes).
    public static let accent = Color.adaptive(
        light: (0.114, 0.306, 0.569),
        dark:  (0.459, 0.725, 1.000)
    )

    /// Restrained verification sage used strictly for citation-verification & completion confirmation.
    public static let verified = Color.adaptive(
        light: (0.110, 0.431, 0.302),
        dark:  (0.400, 0.812, 0.635)
    )

    public static let caution = Color.adaptive(
        light: (0.640, 0.360, 0.080),
        dark:  (0.945, 0.715, 0.355)
    )

    public static let danger = Color.adaptive(
        light: (0.710, 0.165, 0.165),
        dark:  (0.945, 0.445, 0.445)
    )

    public static let hairline = Color.adaptive(
        light: (0.078, 0.082, 0.098, 0.13),
        dark:  (1.000, 1.000, 1.000, 0.17)
    )

    // MARK: Oxford Editorial Typography (Legible Baskerville + Avenir Next)

    public static let caseTitleFont = Font.custom("Baskerville-SemiBold", size: 24, relativeTo: .title2)
    public static let stepHeadingFont = Font.custom("Baskerville-SemiBold", size: 20, relativeTo: .title3)
    public static let quoteFont = Font.custom("Baskerville", size: 15.5, relativeTo: .subheadline)
    public static let citationFont = Font.custom("Baskerville-SemiBold", size: 13, relativeTo: .caption)
    public static let proseFont = Font.custom("AvenirNext-Regular", size: 15.5, relativeTo: .body)
    public static let proseMediumFont = Font.custom("AvenirNext-Medium", size: 15.5, relativeTo: .body)
    public static let promptFont = Font.custom("AvenirNext-Regular", size: 14.5, relativeTo: .subheadline)
    public static let captionFont = Font.custom("AvenirNext-Medium", size: 12.5, relativeTo: .caption)
    public static let pinMonoFont = Font.custom("AvenirNext-DemiBold", size: 12, relativeTo: .caption).monospacedDigit()

    public static let readableMaxWidth: CGFloat = 780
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
