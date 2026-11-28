import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Chambers Oxford Editorial + Luminous Liquid Glass Design System
// Shared across iOS, iPadOS, macOS, and watchOS.
// Typography: Baskerville (legible editorial legal headings & quotes) + Avenir Next (crisp UI & prose).
// Themes: Luminous Cobalt Skyline, Twilight Dusk, Emerald Chambers, Oxford Slate, and Archival Paper.

public enum ChambersBackdropStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case cobaltSkyline = "Cobalt Skyline"
    case twilightDusk = "Twilight Dusk"
    case emeraldChambers = "Emerald Chambers"
    case oxfordSlate = "Oxford Slate"
    case archivalPaper = "Archival Paper"

    public var id: String { rawValue }

    public var prefersLightAppearance: Bool {
        self == .archivalPaper
    }
}

public enum ScholarPalette {
    // Deep atmospheric base colors
    public static let canvasDeep = Color(red: 0.05, green: 0.07, blue: 0.13)
    public static let canvasMid = Color(red: 0.09, green: 0.13, blue: 0.22)
    public static let canvasGlowSlate = Color(red: 0.18, green: 0.34, blue: 0.62)
    public static let canvasGlowBrass = Color(red: 0.66, green: 0.49, blue: 0.24)
    public static let canvasGlowEmerald = Color(red: 0.12, green: 0.42, blue: 0.38)

    public static let surfaceOpaque = Color(red: 0.10, green: 0.14, blue: 0.22)
    public static let hairline = Color.white.opacity(0.20)
    public static let hairlineStrong = Color.white.opacity(0.36)

    // High-contrast ink tokens over luminous Liquid Glass backdrops
    public static let inkPrimary = Color(red: 0.99, green: 0.985, blue: 0.97)
    public static let inkSecondary = Color(red: 0.87, green: 0.90, blue: 0.95)
    public static let inkMuted = Color(red: 0.70, green: 0.75, blue: 0.83)

    public static let editorialCanvasFill = Color.white.opacity(0.10)
    public static let editorialCanvasBorder = Color.white.opacity(0.24)

    public static let brass = Color(red: 0.92, green: 0.77, blue: 0.48)
    public static let brassSoft = Color(red: 0.92, green: 0.77, blue: 0.48).opacity(0.22)

    public static let verified = Color(red: 0.38, green: 0.85, blue: 0.61)
    public static let warning = Color(red: 0.96, green: 0.75, blue: 0.36)
    public static let danger = Color(red: 0.94, green: 0.44, blue: 0.44)
}

// MARK: - Oxford Editorial Typography Hierarchy (Legible Non-Cursive Baskerville + Avenir Next)

public enum ScholarType {
    #if os(watchOS)
    public static let displayTitle = Font.custom("Baskerville-SemiBold", size: 18, relativeTo: .headline)
    public static let sectionTitle = Font.custom("Baskerville-SemiBold", size: 15, relativeTo: .subheadline)
    public static let cardHeading = Font.custom("Baskerville-SemiBold", size: 13.5, relativeTo: .subheadline)
    public static let quote = Font.custom("Baskerville", size: 13, relativeTo: .footnote)
    public static let body = Font.custom("AvenirNext-Regular", size: 12.5, relativeTo: .body)
    public static let bodyMedium = Font.custom("AvenirNext-Medium", size: 12.5, relativeTo: .body)
    public static let subhead = Font.custom("AvenirNext-Medium", size: 11.5, relativeTo: .footnote)
    public static let caption = Font.custom("AvenirNext-Medium", size: 10.5, relativeTo: .caption2)
    public static let eyebrow = Font.custom("AvenirNext-DemiBold", size: 9.5, relativeTo: .caption2)
    public static let mono = Font.system(size: 10.5, weight: .regular, design: .monospaced)
    public static let monoBold = Font.system(size: 10.5, weight: .semibold, design: .monospaced)
    #else
    public static let brandTitle = Font.custom("Baskerville-Bold", size: 24, relativeTo: .title2)
    public static let displayTitle = Font.custom("Baskerville-SemiBold", size: 26, relativeTo: .title2)
    public static let sectionTitle = Font.custom("Baskerville-SemiBold", size: 19, relativeTo: .title3)
    public static let cardHeading = Font.custom("Baskerville-SemiBold", size: 16, relativeTo: .headline)
    public static let quote = Font.custom("Baskerville", size: 15, relativeTo: .subheadline)
    public static let body = Font.custom("AvenirNext-Regular", size: 15, relativeTo: .body)
    public static let bodyMedium = Font.custom("AvenirNext-Medium", size: 15, relativeTo: .body)
    public static let subhead = Font.custom("AvenirNext-Medium", size: 13.5, relativeTo: .subheadline)
    public static let caption = Font.custom("AvenirNext-Medium", size: 12, relativeTo: .caption)
    public static let eyebrow = Font.custom("AvenirNext-DemiBold", size: 11, relativeTo: .caption2)
    public static let mono = Font.system(size: 12, weight: .regular, design: .monospaced)
    public static let monoBold = Font.system(size: 12, weight: .semibold, design: .monospaced)
    #endif
}

// MARK: - Dark Liquid Glass Chambers Emblem & Pronounced Brand Header

public struct ChambersBrandEmblem: View {
    public let size: CGFloat

    public init(size: CGFloat = 34) {
        self.size = size
    }

    public var body: some View {
        let corner = size * 0.26
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.10, blue: 0.16),
                    Color(red: 0.03, green: 0.05, blue: 0.09)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [
                    ScholarPalette.brass.opacity(0.32),
                    Color(red: 0.16, green: 0.42, blue: 0.82).opacity(0.22),
                    .clear
                ],
                center: .topLeading,
                startRadius: 2,
                endRadius: size * 0.95
            )
            Text("C")
                .font(.custom("Baskerville-Bold", size: size * 0.60))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(red: 0.99, green: 0.96, blue: 0.88), ScholarPalette.brass],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: .black.opacity(0.55), radius: 2, y: 1)
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.45), ScholarPalette.brass.opacity(0.35), Color.white.opacity(0.08)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.1
            )
        )
        .shadow(color: .black.opacity(0.38), radius: 6, y: 3)
    }
}

public struct ChambersBrandHeader: View {
    public init() {}

    public var body: some View {
        HStack(spacing: 11) {
            ChambersBrandEmblem(size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text("Chambers")
                    .font(ScholarType.brandTitle)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Text("Legal Study & Sterling")
                    .font(ScholarType.caption)
                    .foregroundStyle(ChambersEditorialTheme.accent)
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - Luminous Atmospheric Backdrop (Restored Vibrant Themes)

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
                        Color(red: 0.980, green: 0.968, blue: 0.942),
                        Color(red: 0.942, green: 0.922, blue: 0.884)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            case .cobaltSkyline:
                // Restored luminous royal/cobalt sapphire gradient
                LinearGradient(
                    colors: [
                        Color(red: 0.06, green: 0.14, blue: 0.34),
                        Color(red: 0.10, green: 0.24, blue: 0.50),
                        Color(red: 0.05, green: 0.12, blue: 0.28)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if !reduceTransparency {
                    RadialGradient(
                        colors: [Color(red: 0.26, green: 0.56, blue: 0.96).opacity(0.46), .clear],
                        center: .topTrailing,
                        startRadius: 20,
                        endRadius: 620
                    )
                    RadialGradient(
                        colors: [Color(red: 0.18, green: 0.44, blue: 0.84).opacity(0.36), .clear],
                        center: .bottomLeading,
                        startRadius: 30,
                        endRadius: 600
                    )
                    RadialGradient(
                        colors: [ScholarPalette.canvasGlowBrass.opacity(0.22), .clear],
                        center: .bottomTrailing,
                        startRadius: 40,
                        endRadius: 520
                    )
                }
            case .twilightDusk:
                LinearGradient(
                    colors: [
                        Color(red: 0.11, green: 0.09, blue: 0.24),
                        Color(red: 0.20, green: 0.14, blue: 0.34),
                        Color(red: 0.09, green: 0.08, blue: 0.19)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if !reduceTransparency {
                    RadialGradient(
                        colors: [Color(red: 0.66, green: 0.40, blue: 0.62).opacity(0.42), .clear],
                        center: .topTrailing,
                        startRadius: 20,
                        endRadius: 580
                    )
                    RadialGradient(
                        colors: [ScholarPalette.canvasGlowBrass.opacity(0.30), .clear],
                        center: .bottomLeading,
                        startRadius: 30,
                        endRadius: 580
                    )
                }
            case .emeraldChambers:
                LinearGradient(
                    colors: [
                        Color(red: 0.04, green: 0.15, blue: 0.16),
                        Color(red: 0.07, green: 0.25, blue: 0.24),
                        Color(red: 0.04, green: 0.12, blue: 0.14)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if !reduceTransparency {
                    RadialGradient(
                        colors: [Color(red: 0.16, green: 0.56, blue: 0.48).opacity(0.40), .clear],
                        center: .topTrailing,
                        startRadius: 20,
                        endRadius: 600
                    )
                    RadialGradient(
                        colors: [ScholarPalette.canvasGlowBrass.opacity(0.26), .clear],
                        center: .bottomLeading,
                        startRadius: 30,
                        endRadius: 560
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
                        colors: [ScholarPalette.canvasGlowBrass.opacity(0.30), .clear],
                        center: .topTrailing,
                        startRadius: 20,
                        endRadius: 560
                    )
                    RadialGradient(
                        colors: [ScholarPalette.canvasGlowSlate.opacity(0.42), .clear],
                        center: .bottomLeading,
                        startRadius: 30,
                        endRadius: 600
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
                                ? Color.white.opacity(0.70)
                                : ScholarPalette.canvasDeep.opacity(0.30)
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
                                    (accentBorder ?? (isLight ? Color.black : Color.white)).opacity(isLight ? 0.22 : 0.36),
                                    (isLight ? Color.black : Color.white).opacity(0.08)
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
                                : ScholarPalette.canvasMid.opacity(0.46)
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
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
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
            .lineLimit(1)
    }
}
