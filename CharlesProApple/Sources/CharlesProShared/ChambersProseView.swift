import SwiftUI

// MARK: - Chambers Editorial Prose Parser & Renderer
// Converts markdown-structured assistant replies into crisp legal stationery
// typography—Baskerville headings, clean indented lists, ruled blockquotes,
// and hairline dividers—so zero raw `#`, `---`, or code syntax appears on screen.

public enum ChambersProseBlock: Equatable, Sendable {
    case heading(level: Int, text: String)
    case paragraph(text: String)
    case bullet(text: String)
    case numbered(index: String, text: String)
    case quote(text: String)
    case divider
}

public enum ChambersProseParser {
    public static func parse(_ raw: String) -> [ChambersProseBlock] {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let lines = normalized.components(separatedBy: "\n")
        var blocks: [ChambersProseBlock] = []
        var paragraphBuffer: [String] = []
        var quoteBuffer: [String] = []
        var insideCodeFence = false

        func flushParagraph() {
            let joined = paragraphBuffer
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            if !joined.isEmpty {
                blocks.append(.paragraph(text: cleanInlineArtifacts(joined)))
            }
            paragraphBuffer.removeAll()
        }

        func flushQuote() {
            let joined = quoteBuffer
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            if !joined.isEmpty {
                blocks.append(.quote(text: cleanInlineArtifacts(joined)))
            }
            quoteBuffer.removeAll()
        }

        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)

            // Strip markdown code-fence lines rather than rendering terminal boxes
            if trimmed.hasPrefix("```") {
                flushParagraph()
                flushQuote()
                insideCodeFence.toggle()
                continue
            }

            if insideCodeFence {
                if !trimmed.isEmpty {
                    paragraphBuffer.append(trimmed)
                } else {
                    flushParagraph()
                }
                continue
            }

            if trimmed.isEmpty {
                flushParagraph()
                flushQuote()
                continue
            }

            if isHorizontalRule(trimmed) {
                flushParagraph()
                flushQuote()
                blocks.append(.divider)
                continue
            }

            if let heading = parseHeading(trimmed) {
                flushParagraph()
                flushQuote()
                blocks.append(.heading(level: heading.level, text: cleanInlineArtifacts(heading.text)))
                continue
            }

            if trimmed.hasPrefix(">") {
                flushParagraph()
                let quoteText = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
                if !quoteText.isEmpty {
                    quoteBuffer.append(quoteText)
                }
                continue
            }

            if let bullet = parseBullet(trimmed) {
                flushParagraph()
                flushQuote()
                blocks.append(.bullet(text: cleanInlineArtifacts(bullet)))
                continue
            }

            if let numbered = parseNumbered(trimmed) {
                flushParagraph()
                flushQuote()
                blocks.append(.numbered(index: numbered.index, text: cleanInlineArtifacts(numbered.text)))
                continue
            }

            flushQuote()
            paragraphBuffer.append(trimmed)
        }

        flushParagraph()
        flushQuote()
        return blocks
    }

    private static func isHorizontalRule(_ line: String) -> Bool {
        let stripped = line.replacingOccurrences(of: " ", with: "")
        guard stripped.count >= 3 else { return false }
        return stripped.allSatisfy { $0 == "-" }
            || stripped.allSatisfy { $0 == "*" }
            || stripped.allSatisfy { $0 == "_" }
    }

    private static func parseHeading(_ line: String) -> (level: Int, text: String)? {
        var hashes = 0
        for ch in line {
            if ch == "#" { hashes += 1 }
            else { break }
        }
        guard (1...6).contains(hashes) else { return nil }
        let remainder = line.dropFirst(hashes)
        guard remainder.first == " " else { return nil }
        let title = remainder.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return nil }
        return (hashes, title)
    }

    private static func parseBullet(_ line: String) -> String? {
        for prefix in ["- ", "* ", "• "] {
            if line.hasPrefix(prefix) {
                let rest = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                return rest.isEmpty ? nil : rest
            }
        }
        return nil
    }

    private static func parseNumbered(_ line: String) -> (index: String, text: String)? {
        guard let dotIdx = line.firstIndex(of: ".") else { return nil }
        let prefix = line[..<dotIdx]
        guard !prefix.isEmpty, prefix.count <= 3, prefix.allSatisfy(\.isNumber) else { return nil }
        let afterDot = line[line.index(after: dotIdx)...]
        guard afterDot.first == " " else { return nil }
        let text = afterDot.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return (String(prefix), text)
    }

    private static func cleanInlineArtifacts(_ text: String) -> String {
        // Replace markdown inline code backticks with clean curly/plain phrasing so nothing renders as code
        var cleaned = text
        while let open = cleaned.firstIndex(of: "`") {
            let afterOpen = cleaned.index(after: open)
            if let close = cleaned[afterOpen...].firstIndex(of: "`") {
                let inner = String(cleaned[afterOpen..<close])
                cleaned.replaceSubrange(open...close, with: inner)
            } else {
                cleaned.remove(at: open)
            }
        }
        return cleaned
    }
}

#if os(iOS) || os(macOS)
public struct ChambersProseView: View {
    @Environment(\.chambersBackdropStyle) private var backdropStyle
    public let text: String
    public var fontSizeOffset: CGFloat = 0

    public init(text: String, fontSizeOffset: CGFloat = 0) {
        self.text = text
        self.fontSizeOffset = fontSizeOffset
    }

    public var body: some View {
        let blocks = ChambersProseParser.parse(text)
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func blockView(_ block: ChambersProseBlock) -> some View {
        switch block {
        case .heading(let level, let headingText):
            Text(inlineAttributed(headingText))
                .font(level <= 2 ? ScholarType.sectionTitle : ScholarType.cardHeading)
                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                .padding(.top, 4)

        case .paragraph(let bodyText):
            Text(inlineAttributed(bodyText))
                .font(ScholarType.body)
                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                .lineSpacing(4)
                .textSelection(.enabled)

        case .bullet(let itemText):
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Circle()
                    .fill(backdropStyle.themeAccent.opacity(0.85))
                    .frame(width: 5, height: 5)
                    .offset(y: -2)
                Text(inlineAttributed(itemText))
                    .font(ScholarType.body)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .lineSpacing(3.5)
                    .textSelection(.enabled)
            }
            .padding(.leading, 4)

        case .numbered(let index, let itemText):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(index).")
                    .font(ScholarType.subhead.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(backdropStyle.themeAccent)
                    .frame(minWidth: 18, alignment: .trailing)
                Text(inlineAttributed(itemText))
                    .font(ScholarType.body)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .lineSpacing(3.5)
                    .textSelection(.enabled)
            }
            .padding(.leading, 2)

        case .quote(let quoteText):
            HStack(alignment: .top, spacing: 10) {
                Rectangle()
                    .fill(backdropStyle.themeAccent.opacity(0.75))
                    .frame(width: 2.5)
                Text(inlineAttributed(quoteText))
                    .font(ScholarType.quote)
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                    .lineSpacing(3.5)
                    .textSelection(.enabled)
            }
            .padding(.vertical, 3)

        case .divider:
            Divider()
                .overlay(ChambersEditorialTheme.hairline)
                .padding(.vertical, 2)
        }
    }

    private func inlineAttributed(_ raw: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        return (try? AttributedString(markdown: raw, options: options)) ?? AttributedString(raw)
    }
}
#endif
