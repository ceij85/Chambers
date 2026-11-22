import SwiftUI

// MARK: - Unified Modern Scholar Palette
// Single coherent visual language across the entire app:
// deep slate atmosphere, translucent frosted cards, warm brass accent,
// and restrained semantic status indicators. No random blue headers.

enum ScholarPalette {
    static let canvasDeep = Color(red: 0.06, green: 0.07, blue: 0.09)
    static let canvasMid = Color(red: 0.09, green: 0.11, blue: 0.14)
    static let canvasGlowSlate = Color(red: 0.16, green: 0.21, blue: 0.27)
    static let canvasGlowBrass = Color(red: 0.48, green: 0.37, blue: 0.20)

    static let surfaceOpaque = Color(red: 0.11, green: 0.13, blue: 0.16)
    static let surfaceElevated = Color(red: 0.14, green: 0.16, blue: 0.20)
    static let hairline = Color.white.opacity(0.11)
    static let hairlineStrong = Color.white.opacity(0.22)

    static let inkPrimary = Color(red: 0.95, green: 0.94, blue: 0.91)
    static let inkSecondary = Color(red: 0.72, green: 0.74, blue: 0.78)
    static let inkMuted = Color(red: 0.53, green: 0.56, blue: 0.62)

    static let brass = Color(red: 0.84, green: 0.69, blue: 0.42)
    static let brassSoft = Color(red: 0.84, green: 0.69, blue: 0.42).opacity(0.16)

    static let verified = Color(red: 0.34, green: 0.76, blue: 0.54)
    static let warning = Color(red: 0.90, green: 0.68, blue: 0.32)
    static let danger = Color(red: 0.88, green: 0.38, blue: 0.38)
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

// MARK: - Atmospheric Backdrop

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
                    colors: [ScholarPalette.canvasGlowBrass.opacity(0.22), .clear],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: 560
                )
                RadialGradient(
                    colors: [ScholarPalette.canvasGlowSlate.opacity(0.32), .clear],
                    center: .bottomLeading,
                    startRadius: 40,
                    endRadius: 620
                )
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Frosted Translucent Scholar Card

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
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let borderColor = accentBorder?.opacity(0.45)
            ?? (contrast == .increased ? ScholarPalette.hairlineStrong : ScholarPalette.hairline)

        content()
            .padding(padding)
            .background {
                if reduceTransparency || contrast == .increased {
                    shape.fill(ScholarPalette.surfaceOpaque)
                } else {
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay(shape.fill(ScholarPalette.canvasMid.opacity(0.52)))
                }
            }
            .overlay(
                shape.strokeBorder(borderColor, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.24), radius: 14, x: 0, y: 8)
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
            .background(
                Capsule()
                    .fill(tint.opacity(0.14))
                    .overlay(Capsule().strokeBorder(tint.opacity(0.32), lineWidth: 1))
            )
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
