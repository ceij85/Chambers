import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Chambers Oxford Editorial + Adaptive Liquid Glass Design System
// Shared across iOS, iPadOS, macOS, and watchOS.
// Typography: Baskerville (editorial legal headings & quotes) + Avenir Next (crisp UI & prose).
// Contrast: High-legibility adaptive ink tokens + translucent editorial notes canvas.

public enum ChambersBackdropStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case cobaltSkyline = "Cobalt Skyline"
    case twilightDusk = "Twilight Dusk"
    case oxfordSlate = "Oxford Slate"
    case archivalPaper = "Archival Paper"

    public var id: String { rawValue }

    public var prefersLightAppearance: Bool {
        self == .archivalPaper
    }
}

public enum ScholarPalette {
    // Deep atmospheric base colors (Dark / Liquid Glass)
    public static let canvasDeep = Color(red: 0.04, green: 0.06, blue: 0.11)
    public static let canvasMid = Color(red: 0.08, green: 0.11, blue: 0.18)
    public static let canvasGlowSlate = Color(red: 0.16, green: 0.28, blue: 0.48)
    public static let canvasGlowBrass = Color(red: 0.62, green: 0.46, blue: 0.24)
    public static let canvasGlowEmerald = Color(red: 0.14, green: 0.34, blue: 0.32)

    public static let surfaceOpaque = Color(red: 0.10, green: 0.13, blue: 0.19)
    public static let hairline = Color.white.opacity(0.18)
    public static let hairlineStrong = Color.white.opacity(0.32)

    // Sharper, high-contrast ink tokens over colored Liquid Glass backdrops
    public static let inkPrimary = Color(red: 0.99, green: 0.985, blue: 0.97)
    public static let inkSecondary = Color(red: 0.85, green: 0.87, blue: 0.91)
    public static let inkMuted = Color(red: 0.68, green: 0.72, blue: 0.79)

    // Translucent editorial canvas for notes/editors (replaces harsh solid black box)
    public static let editorialCanvasFill = Color.white.opacity(0.09)
    public static let editorialCanvasBorder = Color.white.opacity(0.24)

    public static let brass = Color(red: 0.91, green: 0.76, blue: 0.47)
    public static let brassSoft = Color(red: 0.91, green: 0.76, blue: 0.47).opacity(0.20)

    public static let verified = Color(red: 0.38, green: 0.84, blue: 0.60)
    public static let warning = Color(red: 0.96, green: 0.74, blue: 0.36)
    public static let danger = Color(red: 0.94, green: 0.44, blue: 0.44)
}

// MARK: - Oxford Editorial Typography Hierarchy
// Baskerville (Supreme Court / Oxford legal press serif) for headings & verbatim quotes;
// Avenir Next (crisp geometric humanist sans) for UI controls & readable body prose.

public enum ScholarType {
    #if os(watchOS)
    public static let displayTitle = Font.custom("Baskerville-SemiBold", size: 18, relativeTo: .headline)
    public static let sectionTitle = Font.custom("Baskerville-SemiBold", size: 15, relativeTo: .subheadline)
    public static let cardHeading = Font.custom("Baskerville-SemiBold", size: 13.5, relativeTo: .subheadline)
    public static let quote = Font.custom("Baskerville-Italic", size: 12.5, relativeTo: .footnote)
    public static let body = Font.custom("AvenirNext-Regular", size: 12.5, relativeTo: .body)
    public static let bodyMedium = Font.custom("AvenirNext-Medium", size: 12.5, relativeTo: .body)
    public static let subhead = Font.custom("AvenirNext-Medium", size: 11.5, relativeTo: .footnote)
    public static let caption = Font.custom("AvenirNext-Medium", size: 10.5, relativeTo: .caption2)
    public static let eyebrow = Font.custom("AvenirNext-DemiBold", size: 9.5, relativeTo: .caption2)
    public static let mono = Font.system(size: 10.5, weight: .regular, design: .monospaced)
    public static let monoBold = Font.system(size: 10.5, weight: .semibold, design: .monospaced)
    #else
    public static let displayTitle = Font.custom("Baskerville-SemiBold", size: 26, relativeTo: .title2)
    public static let sectionTitle = Font.custom("Baskerville-SemiBold", size: 19, relativeTo: .title3)
    public static let cardHeading = Font.custom("Baskerville-SemiBold", size: 16, relativeTo: .headline)
    public static let quote = Font.custom("Baskerville-Italic", size: 14.5, relativeTo: .subheadline)
    public static let body = Font.custom("AvenirNext-Regular", size: 15, relativeTo: .body)
    public static let bodyMedium = Font.custom("AvenirNext-Medium", size: 15, relativeTo: .body)
    public static let subhead = Font.custom("AvenirNext-Medium", size: 13.5, relativeTo: .subheadline)
    public static let caption = Font.custom("AvenirNext-Medium", size: 12, relativeTo: .caption)
    public static let eyebrow = Font.custom("AvenirNext-DemiBold", size: 11, relativeTo: .caption2)
    public static let mono = Font.system(size: 12, weight: .regular, design: .monospaced)
    public static let monoBold = Font.system(size: 12, weight: .semibold, design: .monospaced)
    #endif
}

// MARK: - Atmospheric Backdrop (Adaptive Styles)

public struct ScholarBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    public let style: ChambersBackdropStyle

    public init(style: ChambersBackdropStyle = .cobaltSkyline) {
        self.style = style
    }

    public var body: some View {
        ZStack {
            switch style {
            case .archivalPaper:
                LinearGradient(
                    colors: [
                        Color(red: 0.975, green: 0.962, blue: 0.935),
                        Color(red: 0.945, green: 0.928, blue: 0.892)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            case .cobaltSkyline:
                LinearGradient(
                    colors: [
                        Color(red: 0.04, green: 0.08, blue: 0.18),
                        Color(red: 0.07, green: 0.14, blue: 0.28)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if !reduceTransparency {
                    RadialGradient(
                        colors: [Color(red: 0.22, green: 0.44, blue: 0.78).opacity(0.36), .clear],
                        center: .topTrailing,
                        startRadius: 20,
                        endRadius: 560
                    )
                    RadialGradient(
                        colors: [ScholarPalette.canvasGlowBrass.opacity(0.24), .clear],
                        center: .bottomLeading,
                        startRadius: 30,
                        endRadius: 580
                    )
                }
            case .twilightDusk:
                LinearGradient(
                    colors: [
                        Color(red: 0.07, green: 0.06, blue: 0.14),
                        Color(red: 0.13, green: 0.10, blue: 0.20)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if !reduceTransparency {
                    RadialGradient(
                        colors: [Color(red: 0.54, green: 0.36, blue: 0.52).opacity(0.32), .clear],
                        center: .topTrailing,
                        startRadius: 20,
                        endRadius: 540
                    )
                    RadialGradient(
                        colors: [ScholarPalette.canvasGlowBrass.opacity(0.26), .clear],
                        center: .bottomLeading,
                        startRadius: 30,
                        endRadius: 580
                    )
                }
            case .oxfordSlate:
                LinearGradient(
                    colors: [ScholarPalette.canvasDeep, ScholarPalette.canvasMid],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if !reduceTransparency {
                    RadialGradient(
                        colors: [ScholarPalette.canvasGlowBrass.opacity(0.28), .clear],
                        center: .topTrailing,
                        startRadius: 20,
                        endRadius: 560
                    )
                    RadialGradient(
                        colors: [ScholarPalette.canvasGlowSlate.opacity(0.36), .clear],
                        center: .bottomLeading,
                        startRadius: 30,
                        endRadius: 600
                    )
                    RadialGradient(
                        colors: [ScholarPalette.canvasGlowEmerald.opacity(0.20), .clear],
                        center: .center,
                        startRadius: 40,
                        endRadius: 500
                    )
                }
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Cross-Platform Liquid Glass Card (High-Contrast Ink Scrim)

public struct ScholarCard<Content: View>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme

    let accentBorder: Color?
    let padding: CGFloat
    @ViewBuilder let content: () -> Content

    public init(
        accentBorder: Color? = nil,
        padding: CGFloat = 16,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.accentBorder = accentBorder
        self.padding = padding
        self.content = content
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let isLight = colorScheme == .light
        let borderColor = accentBorder?.opacity(isLight ? 0.55 : 0.48)
            ?? (isLight ? Color.black.opacity(0.12) : (contrast == .increased ? ScholarPalette.hairlineStrong : ScholarPalette.hairline))

        if reduceTransparency || contrast == .increased {
            content()
                .padding(padding)
                .background(shape.fill(isLight ? Color.white : ScholarPalette.surfaceOpaque))
                .overlay(shape.strokeBorder(borderColor, lineWidth: 1))
        } else {
            #if os(iOS) || os(macOS) || os(watchOS)
            if #available(iOS 26.0, macOS 26.0, watchOS 26.0, *) {
                content()
                    .padding(padding)
                    .background(
                        shape.fill(
                            isLight
                                ? Color.white.opacity(0.68)
                                : ScholarPalette.canvasDeep.opacity(0.34)
                        )
                    )
                    .glassEffect(
                        accentBorder != nil
                            ? .regular.tint(accentBorder!.opacity(0.10))
                            : .regular,
                        in: shape
                    )
                    .overlay(
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [
                                    (accentBorder ?? (isLight ? Color.black : Color.white)).opacity(isLight ? 0.22 : 0.34),
                                    (isLight ? Color.black : Color.white).opacity(0.06)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.9
                        )
                    )
            } else {
                fallbackGlass(shape: shape, borderColor: borderColor, isLight: isLight)
            }
            #else
            fallbackGlass(shape: shape, borderColor: borderColor, isLight: isLight)
            #endif
        }
    }

    private func fallbackGlass(shape: RoundedRectangle, borderColor: Color, isLight: Bool) -> some View {
        content()
            .padding(padding)
            .background(
                shape
                    .fill(.ultraThinMaterial)
                    .overlay(
                        shape.fill(
                            isLight
                                ? Color.white.opacity(0.72)
                                : ScholarPalette.canvasMid.opacity(0.52)
                        )
                    )
            )
            .overlay(shape.strokeBorder(borderColor, lineWidth: 1))
    }
}

public struct ScholarPill: View {
    let text: String
    let tint: Color
    var monospaced: Bool = false

    public init(text: String, tint: Color, monospaced: Bool = false) {
        self.text = text
        self.tint = tint
        self.monospaced = monospaced
    }

    public var body: some View {
        Text(text)
            .font(monospaced ? ScholarType.monoBold : ScholarType.caption)
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(tint.opacity(0.18))
                    .overlay(Capsule().strokeBorder(tint.opacity(0.38), lineWidth: 1))
            )
    }
}

public struct ScholarEyebrow: View {
    let text: String

    public init(text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text.uppercased())
            .font(ScholarType.eyebrow)
            .tracking(1.1)
            .foregroundStyle(ChambersEditorialTheme.accent)
    }
}
