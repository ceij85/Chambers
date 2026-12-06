import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Chambers Optical Liquid Glass & Archival Paper Design System
// Shared across iOS, iPadOS, macOS, and watchOS.
// Typography: Baskerville (legible editorial legal headings & quotes) + Avenir Next (crisp UI & prose).
// Themes: Cobalt Skyline, Emerald Aurora, Amethyst Dusk, Dark Archival Paper, and Archival Paper.

public enum ChambersBackdropStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case cobaltSkyline = "Cobalt Skyline"
    case emeraldAurora = "Emerald Aurora"
    case amethystDusk = "Amethyst Dusk"
    case darkArchivalPaper = "Dark Archival Paper"
    case archivalPaper = "Archival Paper"

    public var id: String { rawValue }

    public var prefersLightAppearance: Bool {
        self == .archivalPaper
    }

    public var isPaperSurface: Bool {
        self == .archivalPaper || self == .darkArchivalPaper
    }

    public var themeAccent: Color {
        switch self {
        case .cobaltSkyline:
            return Color(red: 0.45, green: 0.78, blue: 1.00)
        case .emeraldAurora:
            return Color(red: 0.36, green: 0.88, blue: 0.72)
        case .amethystDusk:
            return Color(red: 0.80, green: 0.67, blue: 1.00)
        case .darkArchivalPaper:
            return Color(red: 0.86, green: 0.79, blue: 0.65)
        case .archivalPaper:
            return Color(red: 0.145, green: 0.255, blue: 0.450)
        }
    }

    public var descriptionText: String {
        switch self {
        case .cobaltSkyline:
            return "Luminous sapphire depth, glacier-cyan aurora ribbons, and high-refraction Liquid Glass."
        case .emeraldAurora:
            return "Deep oceanic teal and sea-glass jade layers engineered for vivid emerald Liquid Glass."
        case .amethystDusk:
            return "Velvet indigo, royal plum, and warm rose-amber horizon glow beneath optical crystal."
        case .darkArchivalPaper:
            return "Heavyweight charcoal-espresso cotton paper with fine fiber tooth and warm parchment ink."
        case .archivalPaper:
            return "Warm ivory cotton-rag stationery with subtle laid-paper texture and Oxford ink."
        }
    }

    public static func fromStored(_ raw: String) -> ChambersBackdropStyle {
        if let exact = ChambersBackdropStyle(rawValue: raw) {
            return exact
        }
        switch raw {
        case "Twilight Dusk": return .darkArchivalPaper
        case "Obsidian Glass", "Oxford Slate": return .amethystDusk
        case "Midnight Ink", "Emerald Chambers": return .emeraldAurora
        default: return .cobaltSkyline
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ChambersBackdropStyle.cobaltSkyline.rawValue
        self = Self.fromStored(raw)
    }
}

private struct ChambersBackdropEnvironmentKey: EnvironmentKey {
    static let defaultValue: ChambersBackdropStyle = .cobaltSkyline
}

public extension EnvironmentValues {
    var chambersBackdropStyle: ChambersBackdropStyle {
        get { self[ChambersBackdropEnvironmentKey.self] }
        set { self[ChambersBackdropEnvironmentKey.self] = newValue }
    }
}

public enum ScholarPalette {
    // Deep atmospheric base colors
    public static let canvasDeep = Color(red: 0.045, green: 0.060, blue: 0.095)
    public static let canvasMid = Color(red: 0.080, green: 0.110, blue: 0.175)
    public static let canvasGlowSlate = Color(red: 0.16, green: 0.35, blue: 0.68)
    public static let canvasGlowBrass = Color(red: 0.32, green: 0.56, blue: 0.88)
    public static let canvasGlowEmerald = Color(red: 0.14, green: 0.38, blue: 0.44)

    public static let surfaceOpaque = Color(red: 0.085, green: 0.105, blue: 0.145)
    public static let hairline = Color.white.opacity(0.18)
    public static let hairlineStrong = Color.white.opacity(0.32)

    // High-contrast matte-friendly ink tokens
    public static let inkPrimary = Color(red: 0.965, green: 0.962, blue: 0.948)
    public static let inkSecondary = Color(red: 0.820, green: 0.848, blue: 0.900)
    public static let inkMuted = Color(red: 0.630, green: 0.665, blue: 0.730)

    public static let editorialCanvasFill = Color.white.opacity(0.08)
    public static let editorialCanvasBorder = Color.white.opacity(0.20)

    // Refined cobalt/platinum tokens replacing brass-gold while preserving API compatibility
    public static let brass = Color(red: 0.46, green: 0.73, blue: 1.00)
    public static let brassSoft = Color(red: 0.46, green: 0.73, blue: 1.00).opacity(0.18)

    public static let verified = Color(red: 0.40, green: 0.81, blue: 0.64)
    public static let warning = Color(red: 0.945, green: 0.715, blue: 0.355)
    public static let danger = Color(red: 0.945, green: 0.445, blue: 0.445)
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
    public static let citation = Font.custom("Baskerville-SemiBold", size: 11.5, relativeTo: .caption2)
    public static let mono = Font.custom("AvenirNext-Medium", size: 11, relativeTo: .caption2).monospacedDigit()
    public static let monoBold = Font.custom("AvenirNext-DemiBold", size: 11, relativeTo: .caption2).monospacedDigit()
    #else
    public static let brandTitle = Font.custom("Baskerville-Bold", size: 24, relativeTo: .title2)
    public static let displayTitle = Font.custom("Baskerville-SemiBold", size: 26, relativeTo: .title2)
    public static let sectionTitle = Font.custom("Baskerville-SemiBold", size: 19, relativeTo: .title3)
    public static let cardHeading = Font.custom("Baskerville-SemiBold", size: 16, relativeTo: .headline)
    public static let quote = Font.custom("Baskerville", size: 15, relativeTo: .subheadline)
    public static let citation = Font.custom("Baskerville-SemiBold", size: 13, relativeTo: .caption)
    public static let body = Font.custom("AvenirNext-Regular", size: 15, relativeTo: .body)
    public static let bodyMedium = Font.custom("AvenirNext-Medium", size: 15, relativeTo: .body)
    public static let subhead = Font.custom("AvenirNext-Medium", size: 13.5, relativeTo: .subheadline)
    public static let caption = Font.custom("AvenirNext-Medium", size: 12, relativeTo: .caption)
    public static let eyebrow = Font.custom("AvenirNext-DemiBold", size: 11, relativeTo: .caption2)
    public static let mono = Font.custom("AvenirNext-Medium", size: 12.5, relativeTo: .caption).monospacedDigit()
    public static let monoBold = Font.custom("AvenirNext-DemiBold", size: 12.5, relativeTo: .caption).monospacedDigit()
    #endif
}

// MARK: - Dark Midnight-Navy Liquid Glass Chambers Emblem (Platinum/Gold Archival Mark)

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
                    Color(red: 0.04, green: 0.10, blue: 0.22),
                    Color(red: 0.02, green: 0.05, blue: 0.12),
                    Color(red: 0.01, green: 0.02, blue: 0.06)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [
                    Color(red: 0.26, green: 0.54, blue: 0.94).opacity(0.34),
                    .clear
                ],
                center: .top,
                startRadius: 2,
                endRadius: size * 0.80
            )

            Canvas { context, canvasSize in
                let w = canvasSize.width
                let h = canvasSize.height
                let strokeW = max(1.3, w * 0.038)
                let style = StrokeStyle(lineWidth: strokeW, lineCap: .round, lineJoin: .round)

                let highlightColor = Color(red: 0.96, green: 0.97, blue: 1.0)
                let rimColor = Color(red: 0.62, green: 0.80, blue: 1.0)

                var outerArch = Path()
                outerArch.addArc(
                    center: CGPoint(x: w * 0.50, y: h * 0.45),
                    radius: w * 0.26,
                    startAngle: .degrees(192),
                    endAngle: .degrees(348),
                    clockwise: false
                )
                context.stroke(outerArch, with: .linearGradient(
                    Gradient(colors: [highlightColor, rimColor]),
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
                context.stroke(innerArch, with: .color(rimColor.opacity(0.88)), style: StrokeStyle(lineWidth: strokeW * 0.78, lineCap: .round))

                var leftRib = Path()
                leftRib.move(to: CGPoint(x: w * 0.50, y: h * 0.27))
                leftRib.addQuadCurve(to: CGPoint(x: w * 0.40, y: h * 0.44), control: CGPoint(x: w * 0.42, y: h * 0.34))
                var rightRib = Path()
                rightRib.move(to: CGPoint(x: w * 0.50, y: h * 0.27))
                rightRib.addQuadCurve(to: CGPoint(x: w * 0.60, y: h * 0.44), control: CGPoint(x: w * 0.58, y: h * 0.34))
                context.stroke(leftRib, with: .color(rimColor.opacity(0.82)), style: StrokeStyle(lineWidth: strokeW * 0.72, lineCap: .round))
                context.stroke(rightRib, with: .color(rimColor.opacity(0.82)), style: StrokeStyle(lineWidth: strokeW * 0.72, lineCap: .round))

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
                    Gradient(colors: [highlightColor, Color(red: 0.58, green: 0.77, blue: 0.98)]),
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
                context.stroke(lines, with: .color(highlightColor.opacity(0.76)), style: StrokeStyle(lineWidth: strokeW * 0.65, lineCap: .round))
            }
            .shadow(color: Color(red: 0.46, green: 0.73, blue: 1.00).opacity(0.28), radius: size * 0.06)
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.44), Color(red: 0.58, green: 0.78, blue: 1.0).opacity(0.28), Color.white.opacity(0.10)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: max(1.0, size * 0.025)
            )
        )
        .shadow(color: .black.opacity(0.38), radius: size * 0.14, y: size * 0.07)
        .accessibilityLabel("Chambers Logo")
    }
}

public struct ChambersBrandHeader: View {
    @Environment(\.chambersBackdropStyle) private var backdropStyle
    public let large: Bool

    public init(large: Bool = false) {
        self.large = large
    }

    public var body: some View {
        HStack(spacing: large ? 16 : 12) {
            ChambersBrandEmblem(size: large ? 62 : 42)
            VStack(alignment: .leading, spacing: large ? 3 : 1) {
                Text("Chambers")
                    .font(large
                          ? Font.custom("Baskerville-Bold", size: 38, relativeTo: .largeTitle)
                          : Font.custom("Baskerville-Bold", size: 26, relativeTo: .title2))
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Text("Legal Study & Earl Grey")
                    .font(large ? ScholarType.subhead : ScholarType.caption)
                    .foregroundStyle(backdropStyle.themeAccent)
                    .lineLimit(1)
                ChambersBuildLabel()
            }
        }
    }
}

// MARK: - Procedural Tactile Paper Fiber Texture (Crisp on Matte Duo & Glossy Screens)

private struct ArchivalPaperFiberOverlay: View {
    let isDarkPaper: Bool

    var body: some View {
        Canvas { context, size in
            // Deterministic fine-tooth cotton grain (~44pt tile) with short micro-fibers
            let step: CGFloat = 22
            var seed: UInt64 = isDarkPaper ? 0x9E3779B97F4A7C15 : 0x6A09E667F3BCC909

            func nextFloat() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((seed >> 33) & 0xFFFF) / 65535.0
            }

            let dotLightColor = isDarkPaper ? Color(red: 0.92, green: 0.87, blue: 0.78).opacity(0.065) : Color(red: 0.36, green: 0.28, blue: 0.18).opacity(0.055)
            let dotWarmColor = isDarkPaper ? Color(red: 0.78, green: 0.72, blue: 0.62).opacity(0.05) : Color(red: 0.55, green: 0.43, blue: 0.28).opacity(0.048)
            let fiberColor = isDarkPaper ? Color(red: 0.94, green: 0.89, blue: 0.80).opacity(0.048) : Color(red: 0.34, green: 0.26, blue: 0.16).opacity(0.040)
            let laidLineColor = isDarkPaper ? Color.white.opacity(0.022) : Color(red: 0.44, green: 0.34, blue: 0.20).opacity(0.032)

            // Subtle horizontal laid-paper watermark lines
            var y: CGFloat = 14
            while y < size.height {
                var rule = Path()
                rule.move(to: CGPoint(x: 0, y: y))
                rule.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(rule, with: .color(laidLineColor), lineWidth: 0.5)
                y += 18
            }

            let cols = Int(ceil(size.width / step)) + 1
            let rows = Int(ceil(size.height / step)) + 1

            for r in 0..<rows {
                for c in 0..<cols {
                    let ox = (CGFloat(c) + nextFloat()) * step
                    let oy = (CGFloat(r) + nextFloat()) * step
                    let radius = 0.45 + nextFloat() * 0.55
                    let dotRect = CGRect(x: ox, y: oy, width: radius, height: radius)
                    context.fill(
                        Path(ellipseIn: dotRect),
                        with: .color(nextFloat() > 0.45 ? dotLightColor : dotWarmColor)
                    )

                    if nextFloat() > 0.62 {
                        let fx = ox + (nextFloat() - 0.5) * 8
                        let fy = oy + (nextFloat() - 0.5) * 8
                        let angle = nextFloat() * .pi
                        let len: CGFloat = 3.0 + nextFloat() * 4.5
                        var fiber = Path()
                        fiber.move(to: CGPoint(x: fx, y: fy))
                        fiber.addLine(to: CGPoint(x: fx + cos(angle) * len, y: fy + sin(angle) * len))
                        context.stroke(fiber, with: .color(fiberColor), lineWidth: 0.45)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Signature Optical Caustics (Refraction Geometry Behind Liquid Glass)

private struct SignatureOpticalCaustics: View {
    let accent: Color
    let isLight: Bool
    let intensity: Double

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height

            ZStack {
                // Architectural diagonal light plane so Clear Liquid Glass visibly bends & refracts luminance
                LinearGradient(
                    colors: [
                        .clear,
                        accent.opacity((isLight ? 0.14 : 0.24) * intensity),
                        Color.white.opacity((isLight ? 0.16 : 0.08) * intensity),
                        .clear
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(width: max(w, h) * 1.45, height: max(w, h) * 0.26)
                .rotationEffect(.degrees(-22))
                .position(x: w * 0.54, y: h * 0.34)
                .blur(radius: 38)

                // Secondary counter-plane creating a signature horizon refraction band
                LinearGradient(
                    colors: [
                        .clear,
                        accent.opacity((isLight ? 0.10 : 0.16) * intensity),
                        .clear
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: max(w, h) * 1.35, height: max(w, h) * 0.18)
                .rotationEffect(.degrees(14))
                .position(x: w * 0.42, y: h * 0.72)
                .blur(radius: 44)

                // Soft architectural horizon arc
                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity((isLight ? 0.28 : 0.14) * intensity),
                                accent.opacity((isLight ? 0.16 : 0.22) * intensity),
                                .clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottom
                        ),
                        lineWidth: 1.4
                    )
                    .frame(width: min(w, h) * 1.15, height: min(w, h) * 1.15)
                    .position(x: w * 0.82, y: h * 0.18)
                    .blur(radius: 2)
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Optical Atmospheric & Tactile Paper Backdrop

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
                // Heavyweight warm cotton-rag stationery with subtle parchment warmth & laid fiber grain
                LinearGradient(
                    colors: [
                        Color(red: 0.976, green: 0.957, blue: 0.916),
                        Color(red: 0.925, green: 0.894, blue: 0.836),
                        Color(red: 0.958, green: 0.937, blue: 0.892)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [Color(red: 1.00, green: 0.985, blue: 0.945).opacity(0.55), .clear],
                    center: .topLeading,
                    startRadius: 20,
                    endRadius: 680
                )
                ArchivalPaperFiberOverlay(isDarkPaper: false)
                RadialGradient(
                    colors: [Color.clear, Color(red: 0.38, green: 0.28, blue: 0.14).opacity(0.09)],
                    center: .center,
                    startRadius: 140,
                    endRadius: 900
                )

            case .darkArchivalPaper:
                // Heavyweight dark espresso-charcoal cotton stationery with warm parchment fiber tooth
                LinearGradient(
                    colors: [
                        Color(red: 0.084, green: 0.078, blue: 0.074),
                        Color(red: 0.124, green: 0.116, blue: 0.108),
                        Color(red: 0.070, green: 0.065, blue: 0.062)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if !reduceTransparency {
                    RadialGradient(
                        colors: [Color(red: 0.56, green: 0.45, blue: 0.30).opacity(0.18), .clear],
                        center: .topTrailing,
                        startRadius: 30,
                        endRadius: 680
                    )
                    RadialGradient(
                        colors: [Color(red: 0.82, green: 0.74, blue: 0.60).opacity(0.08), .clear],
                        center: .bottomLeading,
                        startRadius: 20,
                        endRadius: 620
                    )
                }
                ArchivalPaperFiberOverlay(isDarkPaper: true)

            case .cobaltSkyline:
                // Expressive royal sapphire, glacier cyan & deep ultramarine engineered for vivid Liquid Glass refraction
                LinearGradient(
                    colors: [
                        Color(red: 0.032, green: 0.098, blue: 0.310),
                        Color(red: 0.078, green: 0.250, blue: 0.620),
                        Color(red: 0.028, green: 0.075, blue: 0.230)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if !reduceTransparency {
                    RadialGradient(
                        colors: [Color(red: 0.20, green: 0.72, blue: 1.00).opacity(0.62), .clear],
                        center: .topTrailing,
                        startRadius: 20,
                        endRadius: 660
                    )
                    RadialGradient(
                        colors: [Color(red: 0.18, green: 0.42, blue: 0.96).opacity(0.54), .clear],
                        center: .bottomLeading,
                        startRadius: 30,
                        endRadius: 660
                    )
                    RadialGradient(
                        colors: [Color(red: 0.48, green: 0.84, blue: 1.00).opacity(0.24), .clear],
                        center: .center,
                        startRadius: 40,
                        endRadius: 520
                    )
                    SignatureOpticalCaustics(accent: style.themeAccent, isLight: false, intensity: 1.15)
                }

            case .emeraldAurora:
                // Vibrant oceanic teal, sea-glass jade & luminous mint depth for radiant Liquid Glass
                LinearGradient(
                    colors: [
                        Color(red: 0.018, green: 0.135, blue: 0.155),
                        Color(red: 0.045, green: 0.290, blue: 0.285),
                        Color(red: 0.016, green: 0.090, blue: 0.115)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if !reduceTransparency {
                    RadialGradient(
                        colors: [Color(red: 0.22, green: 0.86, blue: 0.68).opacity(0.54), .clear],
                        center: .topTrailing,
                        startRadius: 20,
                        endRadius: 660
                    )
                    RadialGradient(
                        colors: [Color(red: 0.12, green: 0.56, blue: 0.72).opacity(0.48), .clear],
                        center: .bottomLeading,
                        startRadius: 30,
                        endRadius: 640
                    )
                    RadialGradient(
                        colors: [Color(red: 0.48, green: 0.94, blue: 0.80).opacity(0.20), .clear],
                        center: .center,
                        startRadius: 40,
                        endRadius: 500
                    )
                    SignatureOpticalCaustics(accent: style.themeAccent, isLight: false, intensity: 1.10)
                }

            case .amethystDusk:
                // Expressive velvet indigo, royal plum & rose-amber twilight horizon beneath optical crystal
                LinearGradient(
                    colors: [
                        Color(red: 0.082, green: 0.048, blue: 0.215),
                        Color(red: 0.195, green: 0.095, blue: 0.355),
                        Color(red: 0.055, green: 0.032, blue: 0.145)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if !reduceTransparency {
                    RadialGradient(
                        colors: [Color(red: 0.72, green: 0.42, blue: 0.96).opacity(0.52), .clear],
                        center: .topTrailing,
                        startRadius: 20,
                        endRadius: 660
                    )
                    RadialGradient(
                        colors: [Color(red: 0.92, green: 0.46, blue: 0.58).opacity(0.34), .clear],
                        center: .bottomLeading,
                        startRadius: 30,
                        endRadius: 620
                    )
                    RadialGradient(
                        colors: [Color(red: 0.52, green: 0.62, blue: 1.00).opacity(0.24), .clear],
                        center: .center,
                        startRadius: 40,
                        endRadius: 520
                    )
                    SignatureOpticalCaustics(accent: style.themeAccent, isLight: false, intensity: 1.12)
                }
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Optical Liquid Glass Container & Interactive Action Helpers

public struct ChambersGlassContainer<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    public init(spacing: CGFloat = 10, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    public var body: some View {
        #if os(iOS) || os(macOS) || os(watchOS)
        if #available(iOS 26.0, macOS 26.0, watchOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

public struct ChambersGlassActionModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.chambersBackdropStyle) private var backdropStyle

    let prominent: Bool
    let tint: Color?
    let cornerRadius: CGFloat

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let activeTint = tint ?? backdropStyle.themeAccent
        let isLight = colorScheme == .light

        if reduceTransparency {
            content
                .background(
                    shape.fill(prominent ? activeTint : (isLight ? Color.white : ScholarPalette.surfaceOpaque))
                )
                .overlay(
                    shape.strokeBorder(
                        prominent ? activeTint : (isLight ? Color.black.opacity(0.14) : Color.white.opacity(0.22)),
                        lineWidth: 0.75
                    )
                )
        } else {
            #if os(iOS) || os(macOS) || os(watchOS)
            if #available(iOS 26.0, macOS 26.0, watchOS 26.0, *) {
                content
                    .glassEffect(
                        {
                            if prominent {
                                return .clear.tint(activeTint.opacity(isLight ? 0.68 : 0.44)).interactive()
                            } else if let tint {
                                return .clear.tint(tint.opacity(isLight ? 0.16 : 0.14)).interactive()
                            } else {
                                return .clear.interactive()
                            }
                        }(),
                        in: shape
                    )
                    .overlay(
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(prominent ? (isLight ? 0.72 : 0.50) : (isLight ? 0.60 : 0.38)),
                                    (prominent ? activeTint : (tint ?? Color.white)).opacity(prominent ? 0.22 : 0.10)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: prominent ? 0.85 : 0.6
                        )
                    )
            } else {
                fallbackButton(content: content, shape: shape, activeTint: activeTint, isLight: isLight)
            }
            #else
            fallbackButton(content: content, shape: shape, activeTint: activeTint, isLight: isLight)
            #endif
        }
    }

    @ViewBuilder
    private func fallbackButton(content: Content, shape: RoundedRectangle, activeTint: Color, isLight: Bool) -> some View {
        content
            .background(
                shape.fill(.ultraThinMaterial)
                    .overlay(
                        shape.fill(prominent ? activeTint.opacity(0.86) : (isLight ? Color.white.opacity(0.65) : Color.white.opacity(0.08)))
                    )
            )
            .overlay(
                shape.strokeBorder(
                    (prominent ? activeTint : Color.white).opacity(isLight ? 0.25 : 0.24),
                    lineWidth: 0.75
                )
            )
    }
}

public extension View {
    func chambersGlassAction(prominent: Bool = false, tint: Color? = nil, cornerRadius: CGFloat = 999) -> some View {
        modifier(ChambersGlassActionModifier(prominent: prominent, tint: tint, cornerRadius: cornerRadius))
    }

    func chambersGlassWell(cornerRadius: CGFloat = 12, tint: Color? = nil) -> some View {
        modifier(ChambersGlassWellModifier(cornerRadius: cornerRadius, tint: tint))
    }

    @ViewBuilder
    func chambersInteractiveScroll() -> some View {
        #if os(iOS)
        if #available(iOS 26.0, *) {
            self
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .scrollEdgeEffectStyle(.soft, for: .all)
        } else {
            self
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.interactively)
        }
        #elseif os(macOS)
        if #available(macOS 26.0, *) {
            self
                .scrollContentBackground(.hidden)
                .scrollEdgeEffectStyle(.soft, for: .all)
        } else {
            self.scrollContentBackground(.hidden)
        }
        #else
        self
        #endif
    }

    func chambersKeyboardDismissToolbar() -> some View {
        modifier(ChambersKeyboardDismissDockModifier())
    }
}

public func chambersDismissKeyboard() {
    #if canImport(UIKit) && os(iOS)
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    #endif
}

#if canImport(UIKit) && os(iOS)
@MainActor
private final class ChambersKeyboardObserver: ObservableObject {
    static let shared = ChambersKeyboardObserver()
    @Published var isKeyboardVisible: Bool = false

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillShowNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let height = (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect)?.height ?? 0
            Task { @MainActor in
                if height > 100 {
                    self?.isKeyboardVisible = true
                }
            }
        }
        NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillHideNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.isKeyboardVisible = false
            }
        }
    }
}
#endif

private struct ChambersKeyboardDismissDockModifier: ViewModifier {
    #if canImport(UIKit) && os(iOS)
    @ObservedObject private var keyboard = ChambersKeyboardObserver.shared
    #endif

    func body(content: Content) -> some View {
        #if canImport(UIKit) && os(iOS)
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if keyboard.isKeyboardVisible {
                HStack(spacing: 0) {
                    Spacer()
                    Button {
                        chambersDismissKeyboard()
                    } label: {
                        Image(systemName: "keyboard.chevron.compact.down")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 4)
                            .background(
                                UnevenRoundedRectangle(
                                    topLeadingRadius: 8,
                                    bottomLeadingRadius: 0,
                                    bottomTrailingRadius: 0,
                                    topTrailingRadius: 8,
                                    style: .continuous
                                )
                                .fill(.ultraThinMaterial)
                                .overlay(
                                    UnevenRoundedRectangle(
                                        topLeadingRadius: 8,
                                        bottomLeadingRadius: 0,
                                        bottomTrailingRadius: 0,
                                        topTrailingRadius: 8,
                                        style: .continuous
                                    )
                                    .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 0.5)
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Hide Keyboard")
                    Spacer()
                }
                .padding(.top, 2)
                .background(Color.clear)
                .transition(.opacity)
            }
        }
        #else
        content
        #endif
    }
}

// MARK: - Optical Glass Well Modifier (Translucent Nested Surfaces & Input Fields)

public struct ChambersGlassWellModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    let cornerRadius: CGFloat
    let tint: Color?

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isLight = colorScheme == .light

        if reduceTransparency {
            content
                .background(shape.fill(ChambersEditorialTheme.notesCanvasFill))
                .overlay(shape.strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 0.75))
        } else {
            #if os(iOS) || os(macOS) || os(watchOS)
            if #available(iOS 26.0, macOS 26.0, watchOS 26.0, *) {
                content
                    .glassEffect(
                        tint != nil
                            ? .clear.tint(tint!.opacity(isLight ? 0.08 : 0.07))
                            : .clear,
                        in: shape
                    )
                    .overlay(
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [
                                    (tint ?? Color.white).opacity(isLight ? 0.45 : 0.24),
                                    Color.white.opacity(isLight ? 0.14 : 0.06)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.6
                        )
                    )
            } else {
                content
                    .background(shape.fill(ChambersEditorialTheme.notesCanvasFill))
                    .overlay(shape.strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 0.75))
            }
            #else
            content
                .background(shape.fill(ChambersEditorialTheme.notesCanvasFill))
                .overlay(shape.strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 0.75))
            #endif
        }
    }
}

// MARK: - Cross-Platform Optical Liquid Glass Card

public struct ScholarCard<Content: View>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.chambersBackdropStyle) private var backdropStyle

    let accentBorder: Color?
    let padding: CGFloat
    let cornerRadius: CGFloat
    let interactive: Bool
    @ViewBuilder let content: () -> Content

    public init(
        accentBorder: Color? = nil,
        padding: CGFloat = 16,
        cornerRadius: CGFloat = 20,
        interactive: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.accentBorder = accentBorder
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.interactive = interactive
        self.content = content
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isLight = colorScheme == .light
        let isPaper = backdropStyle.isPaperSurface
        let borderColor = accentBorder?.opacity(isLight ? 0.50 : 0.44)
            ?? (isLight ? Color.black.opacity(0.11) : (contrast == .increased ? ScholarPalette.hairlineStrong : ScholarPalette.hairline))

        if reduceTransparency || contrast == .increased {
            content()
                .padding(padding)
                .background(shape.fill(isLight ? Color.white : (isPaper ? Color(red: 0.11, green: 0.118, blue: 0.138) : ScholarPalette.surfaceOpaque)))
                .overlay(shape.strokeBorder(borderColor, lineWidth: 0.9))
        } else {
            #if os(iOS) || os(macOS) || os(watchOS)
            if #available(iOS 26.0, macOS 26.0, watchOS 26.0, *) {
                // Pure Apple Clear Liquid Glass (crystalline transparency + top specular refraction + perimeter bevel)
                let glass: Glass = {
                    var base: Glass = {
                        if let accentBorder {
                            return .clear.tint(accentBorder.opacity(isLight ? 0.10 : 0.08))
                        }
                        if isPaper {
                            return isLight
                                ? .clear.tint(Color(red: 0.99, green: 0.97, blue: 0.91).opacity(0.45))
                                : .clear.tint(Color(red: 0.17, green: 0.155, blue: 0.145).opacity(0.34))
                        }
                        return .clear
                    }()
                    if interactive {
                        base = base.interactive()
                    }
                    return base
                }()

                content()
                    .padding(padding)
                    .glassEffect(glass, in: shape)
                    .overlay(
                        shape
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(isLight ? 0.18 : (isPaper ? 0.045 : 0.095)),
                                        Color.clear
                                    ],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                            .allowsHitTesting(false)
                    )
                    .overlay(
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [
                                    (accentBorder ?? (isPaper ? Color(red: 0.88, green: 0.82, blue: 0.70) : Color.white))
                                        .opacity(isLight ? 0.55 : (isPaper ? 0.28 : 0.54)),
                                    Color.white.opacity(isLight ? 0.16 : 0.10),
                                    (isLight ? Color.black : Color.white).opacity(0.05)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.75
                        )
                    )
                    .overlay(
                        shape.inset(by: 0.9)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(isLight ? 0.55 : (isPaper ? 0.16 : 0.26)),
                                        .clear
                                    ],
                                    startPoint: .top,
                                    endPoint: .center
                                ),
                                lineWidth: 0.5
                            )
                            .allowsHitTesting(false)
                    )
                    .shadow(
                        color: Color.black.opacity(isLight ? 0.07 : (isPaper ? 0.20 : 0.26)),
                        radius: 18,
                        x: 0,
                        y: 9
                    )
            } else {
                fallbackGlass(shape: shape, borderColor: borderColor, isLight: isLight, isPaper: isPaper)
            }
            #else
            fallbackGlass(shape: shape, borderColor: borderColor, isLight: isLight, isPaper: isPaper)
            #endif
        }
    }

    private func fallbackGlass(shape: RoundedRectangle, borderColor: Color, isLight: Bool, isPaper: Bool) -> some View {
        content()
            .padding(padding)
            .background(
                shape
                    .fill(.ultraThinMaterial)
                    .overlay(
                        shape.fill(
                            isLight
                                ? Color.white.opacity(0.74)
                                : (isPaper ? Color(red: 0.11, green: 0.12, blue: 0.14).opacity(0.56) : ScholarPalette.canvasMid.opacity(0.36))
                        )
                    )
            )
            .overlay(shape.strokeBorder(borderColor, lineWidth: 0.75))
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
            .font(monospaced ? ScholarType.caption.monospacedDigit() : ScholarType.caption)
            .foregroundStyle(tint)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background {
                #if os(iOS) || os(macOS) || os(watchOS)
                if #available(iOS 26.0, macOS 26.0, watchOS 26.0, *) {
                    Capsule()
                        .fill(.clear)
                        .glassEffect(.clear.tint(tint.opacity(0.12)), in: Capsule())
                        .overlay(Capsule().strokeBorder(tint.opacity(0.32), lineWidth: 0.55))
                } else {
                    Capsule()
                        .fill(tint.opacity(0.15))
                        .overlay(Capsule().strokeBorder(tint.opacity(0.30), lineWidth: 0.75))
                }
                #else
                Capsule()
                    .fill(tint.opacity(0.15))
                    .overlay(Capsule().strokeBorder(tint.opacity(0.30), lineWidth: 0.75))
                #endif
            }
    }
}

public struct ScholarEyebrow: View {
    @Environment(\.chambersBackdropStyle) private var backdropStyle
    let text: String

    public init(text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text.uppercased())
            .font(ScholarType.eyebrow)
            .tracking(1.1)
            .foregroundStyle(backdropStyle.themeAccent)
            .lineLimit(1)
    }
}
