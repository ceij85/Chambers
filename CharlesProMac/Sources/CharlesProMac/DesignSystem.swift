import SwiftUI

// MARK: - Unified Modern Scholar + Native Apple Liquid Glass Palette
// Single coherent visual language across the entire app:
// rich atmospheric slate-and-brass backdrop + genuine macOS 26+ Liquid Glass surfaces
// + one strict typography hierarchy. Zero random blue headers.

enum ScholarPalette {
    static let canvasDeep = Color(red: 0.05, green: 0.06, blue: 0.09)
    static let canvasMid = Color(red: 0.09, green: 0.11, blue: 0.15)
    static let canvasGlowSlate = Color(red: 0.20, green: 0.27, blue: 0.36)
    static let canvasGlowBrass = Color(red: 0.56, green: 0.42, blue: 0.22)
    static let canvasGlowEmerald = Color(red: 0.14, green: 0.30, blue: 0.28)

    static let surfaceOpaque = Color(red: 0.11, green: 0.13, blue: 0.17)
    static let hairline = Color.white.opacity(0.14)
    static let hairlineStrong = Color.white.opacity(0.26)

    static let inkPrimary = Color(red: 0.96, green: 0.95, blue: 0.92)
    static let inkSecondary = Color(red: 0.76, green: 0.78, blue: 0.82)
    static let inkMuted = Color(red: 0.56, green: 0.59, blue: 0.65)

    static let brass = Color(red: 0.86, green: 0.71, blue: 0.44)
    static let brassSoft = Color(red: 0.86, green: 0.71, blue: 0.44).opacity(0.18)

    static let verified = Color(red: 0.35, green: 0.78, blue: 0.56)
    static let warning = Color(red: 0.92, green: 0.70, blue: 0.34)
    static let danger = Color(red: 0.90, green: 0.40, blue: 0.40)
}

// MARK: - Centralized Typography Hierarchy
// Strictly three intentional roles across every view:
// 1. Serif (New York) for legal titles and section headings
// 2. Sans (SF Pro) for prose, controls, and navigation
// 3. Monospaced (SF Mono) strictly for citations, SHA-256, and page anchors

enum ScholarType {
    static let displayTitle = Font.system(size: 26, weight: .semibold, design: .serif)
    static let sectionTitle = Font.system(size: 18, weight: .semibold, design: .serif)
    static let cardHeading = Font.system(size: 15, weight: .semibold, design: .serif)

    static let body = Font.system(size: 13.5, weight: .regular, design: .default)
    static let bodyMedium = Font.system(size: 13.5, weight: .medium, design: .default)
    static let subhead = Font.system(size: 12, weight: .medium, design: .default)
    static let caption = Font.system(size: 11, weight: .medium, design: .default)
    static let eyebrow = Font.system(size: 10.5, weight: .semibold, design: .default)

    static let mono = Font.system(size: 11.5, weight: .regular, design: .monospaced)
    static let monoBold = Font.system(size: 11.5, weight: .semibold, design: .monospaced)
}

// MARK: - Atmospheric Backdrop (Engineered for Liquid Glass Refraction)

struct ScholarBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [ScholarPalette.canvasDeep, ScholarPalette.canvasMid],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if !reduceTransparency {
                RadialGradient(
                    colors: [ScholarPalette.canvasGlowBrass.opacity(0.34), .clear],
                    center: .topTrailing,
                    startRadius: 30,
                    endRadius: 620
                )
                RadialGradient(
                    colors: [ScholarPalette.canvasGlowSlate.opacity(0.42), .clear],
                    center: .bottomLeading,
                    startRadius: 40,
                    endRadius: 680
                )
                RadialGradient(
                    colors: [ScholarPalette.canvasGlowEmerald.opacity(0.24), .clear],
                    center: .center,
                    startRadius: 60,
                    endRadius: 540
                )
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Native Apple Liquid Glass Card (with Accessibility Fallbacks)

struct ScholarCard<Content: View>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    let accentBorder: Color?
    let padding: CGFloat
    @ViewBuilder let content: () -> Content

    init(
        accentBorder: Color? = nil,
        padding: CGFloat = 18,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.accentBorder = accentBorder
        self.padding = padding
        self.content = content
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let borderColor = accentBorder?.opacity(0.45)
            ?? (contrast == .increased ? ScholarPalette.hairlineStrong : ScholarPalette.hairline)

        if reduceTransparency || contrast == .increased {
            content()
                .padding(padding)
                .background(shape.fill(ScholarPalette.surfaceOpaque))
                .overlay(shape.strokeBorder(borderColor, lineWidth: 1))
        } else if #available(macOS 26.0, *) {
            content()
                .padding(padding)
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
                                (accentBorder ?? Color.white).opacity(0.34),
                                Color.white.opacity(0.06)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
                )
        } else {
            content()
                .padding(padding)
                .background(
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay(shape.fill(ScholarPalette.canvasMid.opacity(0.42)))
                )
                .overlay(shape.strokeBorder(borderColor, lineWidth: 1))
                .shadow(color: .black.opacity(0.24), radius: 14, x: 0, y: 8)
        }
    }
}

// MARK: - Interactive Liquid Glass Pill & Button Modifier

struct LiquidGlassButtonModifier: ViewModifier {
    let tint: Color?
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26.0, *) {
            content
                .glassEffect(
                    tint != nil
                        ? .regular.tint(tint!.opacity(0.24)).interactive()
                        : .regular.interactive(),
                    in: shape
                )
        } else {
            content
                .background(
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay(shape.fill((tint ?? ScholarPalette.surfaceOpaque).opacity(0.28)))
                )
                .overlay(shape.strokeBorder(ScholarPalette.hairline, lineWidth: 1))
        }
    }
}

extension View {
    func scholarGlassInteractive(tint: Color? = nil, cornerRadius: CGFloat = 12) -> some View {
        modifier(LiquidGlassButtonModifier(tint: tint, cornerRadius: cornerRadius))
    }
}

// MARK: - Status Pill & Section Eyebrow

struct ScholarPill: View {
    let text: String
    let tint: Color
    var monospaced: Bool = false

    var body: some View {
        Text(text)
            .font(monospaced ? ScholarType.monoBold : ScholarType.caption)
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background {
                if #available(macOS 26.0, *) {
                    Capsule()
                        .fill(.clear)
                        .glassEffect(.regular.tint(tint.opacity(0.18)), in: Capsule())
                } else {
                    Capsule()
                        .fill(tint.opacity(0.14))
                        .overlay(Capsule().strokeBorder(tint.opacity(0.32), lineWidth: 1))
                }
            }
    }
}

struct ScholarEyebrow: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(ScholarType.eyebrow)
            .tracking(1.1)
            .foregroundStyle(ScholarPalette.brass)
    }
}
