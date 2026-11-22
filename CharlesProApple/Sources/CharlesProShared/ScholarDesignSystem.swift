import SwiftUI

// MARK: - Unified Modern Scholar + Native Apple Liquid Glass Palette
// Shared across macOS, iPhone (iOS), iPad (iPadOS), and Apple Watch (watchOS).
// One coherent visual language: deep slate atmosphere, warm brass accent,
// native Liquid Glass on OS 26+ with frosted fallback, and one typography system.

public enum ScholarPalette {
    public static let canvasDeep = Color(red: 0.05, green: 0.06, blue: 0.09)
    public static let canvasMid = Color(red: 0.09, green: 0.11, blue: 0.15)
    public static let canvasGlowSlate = Color(red: 0.20, green: 0.27, blue: 0.36)
    public static let canvasGlowBrass = Color(red: 0.56, green: 0.42, blue: 0.22)
    public static let canvasGlowEmerald = Color(red: 0.14, green: 0.30, blue: 0.28)

    public static let surfaceOpaque = Color(red: 0.11, green: 0.13, blue: 0.17)
    public static let hairline = Color.white.opacity(0.14)
    public static let hairlineStrong = Color.white.opacity(0.26)

    public static let inkPrimary = Color(red: 0.96, green: 0.95, blue: 0.92)
    public static let inkSecondary = Color(red: 0.76, green: 0.78, blue: 0.82)
    public static let inkMuted = Color(red: 0.56, green: 0.59, blue: 0.65)

    public static let brass = Color(red: 0.86, green: 0.71, blue: 0.44)
    public static let brassSoft = Color(red: 0.86, green: 0.71, blue: 0.44).opacity(0.18)

    public static let verified = Color(red: 0.35, green: 0.78, blue: 0.56)
    public static let warning = Color(red: 0.92, green: 0.70, blue: 0.34)
    public static let danger = Color(red: 0.90, green: 0.40, blue: 0.40)
}

// MARK: - Unified Cross-Platform Typography Hierarchy

public enum ScholarType {
    #if os(watchOS)
    public static let displayTitle = Font.system(size: 18, weight: .semibold, design: .serif)
    public static let sectionTitle = Font.system(size: 15, weight: .semibold, design: .serif)
    public static let cardHeading = Font.system(size: 13.5, weight: .semibold, design: .serif)
    public static let body = Font.system(size: 12.5, weight: .regular, design: .default)
    public static let bodyMedium = Font.system(size: 12.5, weight: .medium, design: .default)
    public static let subhead = Font.system(size: 11.5, weight: .medium, design: .default)
    public static let caption = Font.system(size: 10, weight: .medium, design: .default)
    public static let eyebrow = Font.system(size: 9.5, weight: .semibold, design: .default)
    public static let mono = Font.system(size: 10.5, weight: .regular, design: .monospaced)
    public static let monoBold = Font.system(size: 10.5, weight: .semibold, design: .monospaced)
    #else
    public static let displayTitle = Font.system(size: 25, weight: .semibold, design: .serif)
    public static let sectionTitle = Font.system(size: 18, weight: .semibold, design: .serif)
    public static let cardHeading = Font.system(size: 15, weight: .semibold, design: .serif)
    public static let body = Font.system(size: 14, weight: .regular, design: .default)
    public static let bodyMedium = Font.system(size: 14, weight: .medium, design: .default)
    public static let subhead = Font.system(size: 12.5, weight: .medium, design: .default)
    public static let caption = Font.system(size: 11.5, weight: .medium, design: .default)
    public static let eyebrow = Font.system(size: 10.5, weight: .semibold, design: .default)
    public static let mono = Font.system(size: 11.5, weight: .regular, design: .monospaced)
    public static let monoBold = Font.system(size: 11.5, weight: .semibold, design: .monospaced)
    #endif
}

// MARK: - Atmospheric Backdrop

public struct ScholarBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public init() {}

    public var body: some View {
        ZStack {
            LinearGradient(
                colors: [ScholarPalette.canvasDeep, ScholarPalette.canvasMid],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if !reduceTransparency {
                RadialGradient(
                    colors: [ScholarPalette.canvasGlowBrass.opacity(0.32), .clear],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: 560
                )
                RadialGradient(
                    colors: [ScholarPalette.canvasGlowSlate.opacity(0.40), .clear],
                    center: .bottomLeading,
                    startRadius: 30,
                    endRadius: 600
                )
                RadialGradient(
                    colors: [ScholarPalette.canvasGlowEmerald.opacity(0.22), .clear],
                    center: .center,
                    startRadius: 40,
                    endRadius: 500
                )
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Cross-Platform Liquid Glass Card

public struct ScholarCard<Content: View>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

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
        let borderColor = accentBorder?.opacity(0.45)
            ?? (contrast == .increased ? ScholarPalette.hairlineStrong : ScholarPalette.hairline)

        if reduceTransparency || contrast == .increased {
            content()
                .padding(padding)
                .background(shape.fill(ScholarPalette.surfaceOpaque))
                .overlay(shape.strokeBorder(borderColor, lineWidth: 1))
        } else {
            #if os(iOS) || os(macOS) || os(watchOS)
            if #available(iOS 26.0, macOS 26.0, watchOS 26.0, *) {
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
                                    (accentBorder ?? Color.white).opacity(0.32),
                                    Color.white.opacity(0.06)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.9
                        )
                    )
            } else {
                fallbackGlass(shape: shape, borderColor: borderColor)
            }
            #else
            fallbackGlass(shape: shape, borderColor: borderColor)
            #endif
        }
    }

    private func fallbackGlass(shape: RoundedRectangle, borderColor: Color) -> some View {
        content()
            .padding(padding)
            .background(
                shape
                    .fill(.ultraThinMaterial)
                    .overlay(shape.fill(ScholarPalette.canvasMid.opacity(0.42)))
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
                    .fill(tint.opacity(0.15))
                    .overlay(Capsule().strokeBorder(tint.opacity(0.32), lineWidth: 1))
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
            .foregroundStyle(ScholarPalette.brass)
    }
}
