import SwiftUI

// MARK: - Signature Optical Liquid Glass Design System (Native macOS Chambers)
// Matches the shared iOS/iPadOS Chambers visual language:
// Cobalt Skyline optical depth + architectural light caustics + Baskerville & Avenir Next +
// Clear Liquid Glass with dual-bevel specular refraction and floating crystal elevation.

enum ScholarPalette {
    static let canvasDeep = Color(red: 0.045, green: 0.125, blue: 0.330)
    static let canvasMid = Color(red: 0.095, green: 0.255, blue: 0.560)
    static let canvasGlowSlate = Color(red: 0.16, green: 0.44, blue: 0.88)
    static let canvasGlowBrass = Color(red: 0.28, green: 0.60, blue: 1.00)
    static let canvasGlowEmerald = Color(red: 0.46, green: 0.72, blue: 1.00)

    static let surfaceOpaque = Color(red: 0.085, green: 0.105, blue: 0.145)
    static let hairline = Color.white.opacity(0.18)
    static let hairlineStrong = Color.white.opacity(0.32)

    static let inkPrimary = Color(red: 0.965, green: 0.962, blue: 0.948)
    static let inkSecondary = Color(red: 0.820, green: 0.848, blue: 0.900)
    static let inkMuted = Color(red: 0.630, green: 0.665, blue: 0.730)

    static let brass = Color(red: 0.46, green: 0.73, blue: 1.00)
    static let brassSoft = Color(red: 0.46, green: 0.73, blue: 1.00).opacity(0.18)

    static let verified = Color(red: 0.40, green: 0.81, blue: 0.64)
    static let warning = Color(red: 0.945, green: 0.715, blue: 0.355)
    static let danger = Color(red: 0.945, green: 0.445, blue: 0.445)
}

enum ScholarType {
    static let displayTitle = Font.custom("Baskerville-SemiBold", size: 26, relativeTo: .title2)
    static let sectionTitle = Font.custom("Baskerville-SemiBold", size: 19, relativeTo: .title3)
    static let cardHeading = Font.custom("Baskerville-SemiBold", size: 16, relativeTo: .headline)

    static let body = Font.custom("AvenirNext-Regular", size: 14.5, relativeTo: .body)
    static let bodyMedium = Font.custom("AvenirNext-Medium", size: 14.5, relativeTo: .body)
    static let subhead = Font.custom("AvenirNext-Medium", size: 13, relativeTo: .subheadline)
    static let caption = Font.custom("AvenirNext-Medium", size: 12, relativeTo: .caption)
    static let eyebrow = Font.custom("AvenirNext-DemiBold", size: 11, relativeTo: .caption2)

    static let mono = Font.custom("AvenirNext-Medium", size: 12, relativeTo: .caption).monospacedDigit()
    static let monoBold = Font.custom("AvenirNext-DemiBold", size: 12, relativeTo: .caption).monospacedDigit()
}

// MARK: - Signature Optical Backdrop (Engineered for Clear Liquid Glass Refraction)

struct ScholarBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    ScholarPalette.canvasDeep,
                    ScholarPalette.canvasMid,
                    Color(red: 0.035, green: 0.095, blue: 0.245)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if !reduceTransparency {
                RadialGradient(
                    colors: [ScholarPalette.canvasGlowBrass.opacity(0.54), .clear],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: 680
                )
                RadialGradient(
                    colors: [ScholarPalette.canvasGlowSlate.opacity(0.44), .clear],
                    center: .bottomLeading,
                    startRadius: 30,
                    endRadius: 660
                )
                RadialGradient(
                    colors: [ScholarPalette.canvasGlowEmerald.opacity(0.20), .clear],
                    center: .center,
                    startRadius: 40,
                    endRadius: 520
                )
                GeometryReader { proxy in
                    let w = proxy.size.width
                    let h = proxy.size.height
                    ZStack {
                        LinearGradient(
                            colors: [
                                .clear,
                                ScholarPalette.brass.opacity(0.24),
                                Color.white.opacity(0.08),
                                .clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .frame(width: max(w, h) * 1.45, height: max(w, h) * 0.26)
                        .rotationEffect(.degrees(-22))
                        .position(x: w * 0.54, y: h * 0.34)
                        .blur(radius: 38)

                        Circle()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.14),
                                        ScholarPalette.brass.opacity(0.22),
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
        .ignoresSafeArea()
    }
}

// MARK: - Native Apple Clear Liquid Glass Card (Double-Bevel Crystal + Fallbacks)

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
                        ? .clear.tint(accentBorder!.opacity(0.06))
                        : .clear,
                    in: shape
                )
                .overlay(
                    shape
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.095), Color.clear],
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
                                (accentBorder ?? Color.white).opacity(0.54),
                                Color.white.opacity(0.12),
                                Color.white.opacity(0.05)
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
                                colors: [Color.white.opacity(0.24), .clear],
                                startPoint: .top,
                                endPoint: .center
                            ),
                            lineWidth: 0.5
                        )
                        .allowsHitTesting(false)
                )
                .shadow(color: Color.black.opacity(0.26), radius: 18, x: 0, y: 9)
        } else {
            content()
                .padding(padding)
                .background(
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay(shape.fill(ScholarPalette.canvasMid.opacity(0.36)))
                )
                .overlay(shape.strokeBorder(borderColor, lineWidth: 0.75))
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
                        ? .clear.tint(tint!.opacity(0.34)).interactive()
                        : .clear.interactive(),
                    in: shape
                )
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.45), (tint ?? Color.white).opacity(0.10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.65
                    )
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
            .font(monospaced ? ScholarType.caption.monospacedDigit() : ScholarType.caption)
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background {
                if #available(macOS 26.0, *) {
                    Capsule()
                        .fill(.clear)
                        .glassEffect(.clear.tint(tint.opacity(0.14)), in: Capsule())
                        .overlay(Capsule().strokeBorder(tint.opacity(0.32), lineWidth: 0.55))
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
