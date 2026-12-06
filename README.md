# Chambers

**Chambers** is an open-source, multiplatform Apple legal study & research workspace (iPhone, iPad, macOS, and watchOS companion) built around an optical **Clear Liquid Glass** design system, source-grounded court opinion briefing, official Illinois & Federal **Court Forms**, searchable **ABA & Illinois ARDC Rules**, conversational **Earl Grey** AI assistance, adaptive LSAT practice, and quiet focus tools.

---

## Recent Updates (December 2026 — `v0.3.0`)

- **Illinois & Federal Court Forms Workspace (`CourtForms`)**:
  - Bundled a **582-entry searchable Illinois Court Forms Archive catalog** (`illinois_court_forms_catalog_v1.json`) spanning Circuit Court, Appellate Court, Supreme Court, Rules & General, and Standardized Forms.
  - Supports instant local reads when an external archive drive is attached, direct HTTPS PDF fetching without navigating web portals, **Web / Federal** capture (`uscourts.gov`), and **From Files** import.
  - Introspects fillable AcroForm widgets (`PDFKit`) in-memory and exports pristine, unmarked PDFs (`ShareLink`) alongside Earl Grey procedural Q&A and scenario analysis.
- **ABA Model Rules & Illinois ARDC Rules (`EthicsRules`)**:
  - Added a dedicated Home card and split/compact workspace bundling **55 structured rule entries** across ABA Model Rules (`Preamble & Scope`, `Rules 1.0–8.5`), Illinois Supreme Court **Article VIII** distinctions, **ARDC Article VII** Admission & Discipline, **IL S.Ct. Rule 711** student practice, and the Illinois Code of Judicial Conduct.
  - Supports multi-token keyword search, jurisdiction filtering, in-app live source browsing, Earl Grey handoff, and live update checks (`If-None-Match` / `If-Modified-Since` / normalized SHA-256 digests) against `americanbar.org`, `illinoiscourts.gov`, and `iardc.org`.
- **Expressive Chromatic Liquid Glass & Tactile Archival Paper Themes**:
  - Expanded theming to **Cobalt Skyline**, **Emerald Aurora**, **Amethyst Dusk**, **Dark Archival Paper**, and **Archival Paper**, pairing translucent Clear Liquid Glass refraction and unified prominent crystal action buttons with cotton/laid-paper stationery textures.
- **Conversational Earl Grey & Editorial Prose Rendering (`ChambersProseView`)**:
  - Replaced raw markdown blocks with structured legal typography (**Baskerville** headings/quotes + **Avenir Next** UI & prose) and streamlined action placement (**Pull Court Form** next to **Pull Public Case**).

---

## Capability List

| Area | Capabilities |
| :--- | :--- |
| **Case Desk & Opinions** | Read-only PDF import; zero-key **Harvard Case.law** citation pull & **Library of Congress U.S. Reports** lookup; built-in **Public Legal Browser** capture; speaker-attributed quote pinning (`Majority`, `Concurrence`, `Dissent`, `Facts`, `Procedural History`); step-by-step IRAC drafting; **Apple Pencil** (`PencilKit`) freehand scratchpad; case-specific Socratic drills. |
| **Court Forms** | Offline 582-form Illinois catalog search (filterable by court level, fillable status, and language); instant SSD / direct PDF load; Federal court web capture; live AcroForm text, checkbox, and choice widget editing; clean unmarked PDF export (`ShareLink`); Earl Grey procedural Q&A and issue-spotting scenarios. |
| **ABA & ARDC Ethics** | Instant offline keyword & citation search across 55 ABA Model Rules and Illinois ARDC / Article VIII rules; Illinois compliance distinctions (*In re Himmel*, mandatory IL Rule 1.6(c) disclosure, Rule 1.15 IOLTA, Rule 711); conditional HTTP live update checker against official portals; one-tap Ask Earl Grey comparison. |
| **Ask Earl Grey** | Persistent multi-turn legal research threads grounded in active Case Desk briefs, court forms, uploaded documents (PDF, DOCX/DOC, RTF, Markdown, plain text), and photos/schedules (including Apple Calendar `EventKit` export after review); streaming responses over private Tailscale HTTPS endpoints (`HP OMEN` or custom server) + `/parallm-voice` British audio playback with on-device fallback. |
| **LSAT Study Lab** | Offline **75-question** Logical Reasoning & Reading Comprehension pack; timed drill isolation; per-type mastery tracking; dynamic question generation when connected. |
| **Zen Studio** | Offline guided breathing protocols (`4-7-8 Calm`, `Physiological Sigh`, `Coherent 5-6`, `Box Breathing`) and focus timers with loop-closure notes. |
| **Academic Integrity Gate** | Per-record and workspace policy controls (`Study Only`, `Permitted with Disclosure`, and fail-closed `Strict No AI` offline mode). |
| **Design System** | Apple iOS 26+ / macOS 26+ Clear Liquid Glass (`GlassEffectContainer`, `.glassEffect(.clear)`, dual-bevel specular rim highlights) with reduced-transparency and pre-iOS 26 fallbacks across 5 selectable spaces. |

---

## Project Structure

- `CharlesProApple/` — Shared Swift package (`CharlesProShared`) containing UI, models, `CourtForms/`, `EthicsRules/`, `GuidedBrief/`, bundled JSON resources (`Resources/`), public reporter clients, Tailscale transport, and unit tests.
- `ChambersMobileBeta/` & `ChambersMobileBeta.xcodeproj` — iOS / iPadOS app target (`com.chambersstudylab.beta.ios`).
- `CharlesProMac/` — Native macOS Swift package target and workspace tests.
- `charles_pro/` & `tests/` — Python verification core.

## Validation

```sh
swift test --disable-sandbox --package-path CharlesProApple
swift test --disable-sandbox --package-path CharlesProMac
```

Latest verified results:
- `CharlesProApple`: **60 tests in 11 suites passed**
- `CharlesProMac`: **12 tests in 3 suites passed**
- `ChambersMobileBeta` (`Release`, `generic/platform=iOS`): **`** BUILD SUCCEEDED **`**

See [VERSIONING.md](VERSIONING.md) and [OMEN_QWEN4_BUILD_NOTES.md](OMEN_QWEN4_BUILD_NOTES.md) for release management and device notes.
