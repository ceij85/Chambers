import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Chambers Oxford Editorial Theme (Adaptive Light & Dark Mode)
// Baskerville (editorial legal headings & verbatim quotes) + Avenir Next (crisp UI & body prose).
// High-contrast ink tokens over colored Liquid Glass backdrops and a clean translucent notes canvas.

public enum ChambersEditorialTheme {

    // MARK: Adaptive Color Tokens (High-Contrast Ink)

    public static let paperCanvas = Color.adaptive(
        light: (0.976, 0.965, 0.941), // #F9F6F0 Warm Archival Paper
        dark:  (0.067, 0.082, 0.118)  // #11151E Deep Oxford Night
    )

    public static let paperElevated = Color.adaptive(
        light: (1.000, 1.000, 1.000), // #FFFFFF
        dark:  (0.110, 0.133, 0.184)  // #1C222F
    )

    public static let paperSubtle = Color.adaptive(
        light: (0.941, 0.922, 0.886), // #F0EBE2
        dark:  (0.145, 0.173, 0.235)  // #252C3C
    )

    /// Clean translucent editorial canvas for notes & step editors (never a solid black box).
    public static let notesCanvasFill = Color.adaptive(
        light: (1.000, 1.000, 1.000, 0.84),
        dark:  (1.000, 1.000, 1.000, 0.09)
    )

    public static let notesCanvasBorder = Color.adaptive(
        light: (0.110, 0.106, 0.098, 0.16),
        dark:  (1.000, 1.000, 1.000, 0.22)
    )

    /// Sharper ink tokens for razor-clear legibility over colored Liquid Glass backdrops.
    public static let inkPrimary = Color.adaptive(
        light: (0.075, 0.075, 0.078), // #131314 Crisp Charcoal
        dark:  (0.984, 0.976, 0.957)  // #FBF9F4 Warm Ivory
    )

    public static let inkSecondary = Color.adaptive(
        light: (0.247, 0.239, 0.227), // #3F3D3A High-contrast secondary
        dark:  (0.835, 0.851, 0.886)  // #D5D9E2 Crisp cool silver
    )

    public static let inkTertiary = Color.adaptive(
        light: (0.420, 0.404, 0.384), // #6B6762
        dark:  (0.659, 0.690, 0.753)  // #A8B0C0
    )

    public static let accent = Color.adaptive(
        light: (0.451, 0.294, 0.133), // #734B22 Burnished Oxford Brass
        dark:  (0.910, 0.761, 0.471)  // #E8C278 Luminous Brass
    )

    public static let verified = Color.adaptive(
        light: (0.110, 0.384, 0.247), // #1C623F
        dark:  (0.380, 0.843, 0.600)  // #61D799
    )

    public static let caution = Color.adaptive(
        light: (0.620, 0.329, 0.075), // #9E5413
        dark:  (0.961, 0.741, 0.361)  // #F5BD5C
    )

    public static let danger = Color.adaptive(
        light: (0.710, 0.165, 0.165), // #B52A2A
        dark:  (0.941, 0.439, 0.439)  // #F07070
    )

    public static let hairline = Color.adaptive(
        light: (0.075, 0.075, 0.078, 0.13),
        dark:  (0.984, 0.976, 0.957, 0.18)
    )

    // MARK: Oxford Editorial Typography (Baskerville + Avenir Next, Dynamic Type Compatible)

    public static let caseTitleFont = Font.custom("Baskerville-SemiBold", size: 24, relativeTo: .title2)
    public static let stepHeadingFont = Font.custom("Baskerville-SemiBold", size: 20, relativeTo: .title3)
    public static let quoteFont = Font.custom("Baskerville-Italic", size: 15, relativeTo: .subheadline)
    public static let proseFont = Font.custom("AvenirNext-Regular", size: 15.5, relativeTo: .body)
    public static let proseMediumFont = Font.custom("AvenirNext-Medium", size: 15.5, relativeTo: .body)
    public static let promptFont = Font.custom("AvenirNext-Regular", size: 14.5, relativeTo: .subheadline)
    public static let captionFont = Font.custom("AvenirNext-Medium", size: 12.5, relativeTo: .caption)
    public static let pinMonoFont = Font.system(.caption, design: .monospaced).weight(.semibold)

    public static let readableMaxWidth: CGFloat = 680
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
