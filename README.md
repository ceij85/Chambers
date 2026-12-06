# Chambers

**Chambers** is a multiplatform Apple legal study workspace (iPhone, iPad, and macOS) built around an optical **Clear Liquid Glass** design system, source-grounded court opinion briefing, conversational legal-assistant preparation (**Earl Grey**), adaptive LSAT practice, and quiet focus tools.

## Highlights

- **Signature Optical Liquid Glass Architecture**:
  - Clear Liquid Glass cards, floating consultation surfaces, and interactive glass controls over atmospheric horizon caustics and cotton-paper textures across five themes: *Cobalt Skyline*, *Dark Archival Paper*, *Archival Paper*, *Obsidian Glass*, and *Midnight Ink*.
  - Editorial typography pairing **Baskerville** and **Avenir Next** with a custom block-level prose renderer (`ChambersProseView`) that formats structured explanations as clean legal stationery rather than raw markdown.
- **Case Desk & Read-Only Opinion Reader**:
  - Import local court opinion PDFs or pull decisions directly from zero-key public archives (**Harvard Case.law**, **Library of Congress U.S. Reports**, and the built-in **Public Legal Browser**).
  - Pin verbatim passages with speaker attribution (`Majority`, `Concurrence`, `Dissent`, `Facts`, `Procedural History`) and page links, draft step-by-step IRAC briefs, write freehand with **Apple Pencil** (`PencilKit`), and practice case-specific **Socratic Drills**.
- **Ask Earl Grey (Conversational Legal Assistant)**:
  - Grounded in your open Case Desk brief, uploaded readings (PDF, Word, RTF, Markdown, text), or schedule/diagram images.
  - Supports live streaming replies, collapsible reasoning notes, persistent multi-turn threads, and private British-voiced audio playback (`/parallm-voice` with on-device voice fallback) over private Tailscale HTTPS endpoints.
- **LSAT Study Lab & Zen Studio**:
  - 75-question offline Logical Reasoning & Reading Comprehension starter bank, timed drills, mastery tracking, and dynamic question generation.
  - Guided breathing protocols (`4-7-8 Calm`, `Physiological Sigh`, `Coherent 5-6`, `Box Breathing`) and low-friction focus timers with loop-closure notes.
- **Academic Integrity Policy Gate**:
  - Per-case and workspace-level policy enforcement (`Study Only`, `Permitted with Disclosure`, and fail-closed `Strict No AI` offline mode).

## Project Structure

- `CharlesProApple/` — Shared Swift package (`CharlesProShared`) powering iOS, iPadOS, macOS, and watchOS UI, models, public legal lookup, transport, and tests.
- `ChambersMobileBeta/` & `ChambersMobileBeta.xcodeproj` — iOS / iPadOS app target (`Chambers`).
- `CharlesProMac/` — Native macOS Swift package target with academic intake and Earl Grey Workspace.
- `charles_pro/` & `tests/` — Python CLI and verification core.

## Validation

```sh
swift test --disable-sandbox --package-path CharlesProApple
swift test --disable-sandbox --package-path CharlesProMac
```

See [VERSIONING.md](VERSIONING.md) and [OMEN_QWEN4_BUILD_NOTES.md](OMEN_QWEN4_BUILD_NOTES.md) for release management and device verification notes.
