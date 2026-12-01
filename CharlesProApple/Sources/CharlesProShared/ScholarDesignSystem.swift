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

// MARK: - Dark Midnight-Navy Liquid Glass Chambers Emblem (Gold Open Book + Classical Dome Arch)

public struct ChambersBrandEmblem: View {
    public let size: CGFloat

    public init(size: CGFloat = 44) {
        self.size = size
    }

    public var body: some View {
        let corner = size * 0.23
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)

        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.11, blue: 0.24),
                    Color(red: 0.02, green: 0.05, blue: 0.13),
                    Color(red: 0.01, green: 0.03, blue: 0.09)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [
                    Color(red: 0.18, green: 0.38, blue: 0.72).opacity(0.32),
                    .clear
                ],
                center: .top,
                startRadius: 2,
                endRadius: size * 0.78
            )

            Canvas { context, canvasSize in
                let w = canvasSize.width
                let h = canvasSize.height
                let strokeW = max(1.3, w * 0.038)
                let style = StrokeStyle(lineWidth: strokeW, lineCap: .round, lineJoin: .round)

                var outerArch = Path()
                outerArch.addArc(
                    center: CGPoint(x: w * 0.50, y: h * 0.45),
                    radius: w * 0.26,
                    startAngle: .degrees(192),
                    endAngle: .degrees(348),
                    clockwise: false
                )
                context.stroke(outerArch, with: .linearGradient(
                    Gradient(colors: [Color(red: 0.99, green: 0.89, blue: 0.56), Color(red: 0.82, green: 0.61, blue: 0.26)]),
                    startPoint: CGPoint(x: w * 0.5, y: h * 0.16),
                    endPoint: CGPoint(x: w * 0.5, y: h * 0.55)
                ), style: style)

                var innerArch = Path()
                innerArch.addArc(
                    center: CGPoint(x: w * 0.50, y: h * 0.46),
                    radius: w * 0.19,
                    startAngle: .degrees(198),
                    endAngle: .degrees(342),
                    clockwise: false
                )
                context.stroke(innerArch, with: .color(Color(red: 0.92, green: 0.74, blue: 0.40).opacity(0.92)), style: StrokeStyle(lineWidth: strokeW * 0.78, lineCap: .round))

                var leftRib = Path()
                leftRib.move(to: CGPoint(x: w * 0.50, y: h * 0.27))
                leftRib.addQuadCurve(to: CGPoint(x: w * 0.40, y: h * 0.44), control: CGPoint(x: w * 0.42, y: h * 0.34))
                var rightRib = Path()
                rightRib.move(to: CGPoint(x: w * 0.50, y: h * 0.27))
                rightRib.addQuadCurve(to: CGPoint(x: w * 0.60, y: h * 0.44), control: CGPoint(x: w * 0.58, y: h * 0.34))
                context.stroke(leftRib, with: .color(Color(red: 0.92, green: 0.74, blue: 0.40).opacity(0.88)), style: StrokeStyle(lineWidth: strokeW * 0.72, lineCap: .round))
                context.stroke(rightRib, with: .color(Color(red: 0.92, green: 0.74, blue: 0.40).opacity(0.88)), style: StrokeStyle(lineWidth: strokeW * 0.72, lineCap: .round))

                var book = Path()
                book.move(to: CGPoint(x: w * 0.50, y: h * 0.48))
                book.addQuadCurve(to: CGPoint(x: w * 0.22, y: h * 0.44), control: CGPoint(x: w * 0.36, y: h * 0.41))
                book.addLine(to: CGPoint(x: w * 0.22, y: h * 0.74))
                book.addQuadCurve(to: CGPoint(x: w * 0.50, y: h * 0.78), control: CGPoint(x: w * 0.36, y: h * 0.71))

                book.move(to: CGPoint(x: w * 0.50, y: h * 0.48))
                book.addQuadCurve(to: CGPoint(x: w * 0.78, y: h * 0.44), control: CGPoint(x: w * 0.64, y: h * 0.41))
                book.addLine(to: CGPoint(x: w * 0.78, y: h * 0.74))
                book.addQuadCurve(to: CGPoint(x: w * 0.50, y: h * 0.78), control: CGPoint(x: w * 0.64, y: h * 0.71))

                book.move(to: CGPoint(x: w * 0.50, y: h * 0.48))
                book.addLine(to: CGPoint(x: w * 0.50, y: h * 0.78))

                book.move(to: CGPoint(x: w * 0.18, y: h * 0.49))
                book.addLine(to: CGPoint(x: w * 0.18, y: h * 0.79))
                book.addQuadCurve(to: CGPoint(x: w * 0.50, y: h * 0.83), control: CGPoint(x: w * 0.34, y: h * 0.77))
                book.addQuadCurve(to: CGPoint(x: w * 0.82, y: h * 0.79), control: CGPoint(x: w * 0.66, y: h * 0.77))
                book.addLine(to: CGPoint(x: w * 0.82, y: h * 0.49))

                context.stroke(book, with: .linearGradient(
                    Gradient(colors: [Color(red: 0.99, green: 0.89, blue: 0.56), Color(red: 0.78, green: 0.57, blue: 0.24)]),
                    startPoint: CGPoint(x: w * 0.5, y: h * 0.42),
                    endPoint: CGPoint(x: w * 0.5, y: h * 0.84)
                ), style: style)

                var lines = Path()
                for row in 0..<3 {
                    let yOff = h * (0.53 + Double(row) * 0.065)
                    lines.move(to: CGPoint(x: w * 0.28, y: yOff))
                    lines.addLine(to: CGPoint(x: w * 0.44, y: yOff + h * 0.015))
                    lines.move(to: CGPoint(x: w * 0.56, y: yOff + h * 0.015))
                    lines.addLine(to: CGPoint(x: w * 0.72, y: yOff))
                }
                context.stroke(lines, with: .color(Color(red: 0.94, green: 0.78, blue: 0.44).opacity(0.82)), style: StrokeStyle(lineWidth: strokeW * 0.65, lineCap: .round))
            }
            .shadow(color: ScholarPalette.brass.opacity(0.30), radius: size * 0.06)
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.42), ScholarPalette.brass.opacity(0.32), Color.white.opacity(0.10)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: max(1.0, size * 0.025)
            )
        )
        .shadow(color: .black.opacity(0.42), radius: size * 0.14, y: size * 0.07)
        .accessibilityLabel("Chambers Logo")
    }
}

public struct ChambersBrandHeader: View {
    public let large: Bool

    public init(large: Bool = false) {
        self.large = large
    }

    public var body: some View {
        HStack(spacing: large ? 16 : 12) {
            ChambersBrandEmblem(size: large ? 64 : 44)
            VStack(alignment: .leading, spacing: large ? 3 : 1) {
                Text("Chambers")
                    .font(large
                          ? Font.custom("Baskerville-Bold", size: 40, relativeTo: .largeTitle)
                          : Font.custom("Baskerville-Bold", size: 28, relativeTo: .title2))
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Text("Legal Study & Earl Grey")
                    .font(large ? ScholarType.subhead : ScholarType.caption)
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
