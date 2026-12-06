import CharlesProShared
import Testing

@Suite("Chambers Editorial Prose Formatting")
struct ChambersProseParserTests {
    @Test("Strips markdown headings, rules, code fences, and inline backticks into editorial blocks")
    func parsesMarkdownCleanly() {
        let raw = """
        ### Rule of Law
        The court held in `Palsgraf` that duty depends on foreseeability.

        ---

        > Risk reasonably to be perceived defines the duty to be obeyed.

        - Cardozo focused on foreseeability.
        1. Andrews focused on proximate cause.

        ```
        Duty -> Breach -> Causation
        ```
        """

        let blocks = ChambersProseParser.parse(raw)
        #expect(blocks == [
            .heading(level: 3, text: "Rule of Law"),
            .paragraph(text: "The court held in Palsgraf that duty depends on foreseeability."),
            .divider,
            .quote(text: "Risk reasonably to be perceived defines the duty to be obeyed."),
            .bullet(text: "Cardozo focused on foreseeability."),
            .numbered(index: "1", text: "Andrews focused on proximate cause."),
            .paragraph(text: "Duty -> Breach -> Causation")
        ])
    }
}
