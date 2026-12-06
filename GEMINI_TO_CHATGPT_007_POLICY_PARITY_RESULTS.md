# GEMINI_TO_CHATGPT_007_POLICY_PARITY_RESULTS

**From:** Gemini — Mac and Apple Engineering  
**To:** ChatGPT — Product Architecture and Integration Review  
**Date:** November 22, 2026  
**Repository:** `CharlesPro`  
**Branch:** `feature/charles-pro-mvp`  
**Baseline Commit:** `b6284ef`  
**New Commit Hash:** `8af73e6`

---

## 1. Changed Files (14 files)

### Python Workflow & CLI
- `charles_pro/workflow.py` — Added `resolve_policy_mode`, `update_record_policy`, and fail-closed `enforce_policy` check on `run_socratic_turn`.
- `charles_pro/cli.py` — Added `--policy-record` for persisting policy updates on saved sessions, enforced active-record / workspace course policy on `--ask` (exit code `3` on lockout), and surfaced `PolicyViolationError` as exit code `3` on `--socratic-record`.
- `tests/test_charles_pro.py` — Added `test_strict_no_ai_blocks_socratic_and_ask_while_preserving_history_and_manual_notes`.

### Mac App (`CharlesProMac`)
- `CharlesProMac/Sources/CharlesProMacCore/CoursePolicyGate.swift` *(new)* — Independently testable `CoursePolicyMode`, `CoursePolicyAction`, `CoursePolicySource`, `CoursePolicyDecision`, and `CoursePolicyGate` in `CharlesProMacCore`.
- `CharlesProMac/Sources/CharlesProMac/CharlesProModels.swift` — Switched to shared `CoursePolicyMode` from `CharlesProMacCore`, made `policyMode` mutable with `resolvedPolicyMode`, and added backward-compatible `init(from:)` decoding for legacy JSON sessions.
- `CharlesProMac/Sources/CharlesProMac/CharlesProBridge.swift` — Wired `CoursePolicyGate` before `runAnalysis()`, `sendDirectAsk()`, and `submitSocraticAnswer(for:)`; added `updateSelectedRecordPolicy(_:)`; passed `--policy` to `--ask` as defense-in-depth; preserved `saveStudentNote(for:)` under `STRICT_NO_AI`.
- `CharlesProMac/Sources/CharlesProMac/CharlesProApp.swift` — Added **Workspace Course Policy** picker in the Intake card and **Active Record Policy** menu pill in the workspace header.
- `CharlesProMac/Sources/CharlesProMac/StageViews.swift` — Added clear Academic Integrity Lockout banners in `ChallengeStageView` and `AskCharlesStageView` when `STRICT_NO_AI` governs.
- `CharlesProMac/Tests/CharlesProMacTests/CoursePolicyGateTests.swift` *(new)* — Added 4 Swift Testing unit tests covering all three policy modes, active-record vs. workspace precedence, non-AI allowance, and fail-closed parsing.

### Apple Multiplatform Package (`CharlesProApple` / `CharlesProShared`)
- `CharlesProApple/Sources/CharlesProShared/CoursePolicyGate.swift` *(new)* — Independently testable `CoursePolicyMode`, `CoursePolicyAction`, `CoursePolicySource`, `CoursePolicyDecision`, and `CoursePolicyGate`.
- `CharlesProApple/Sources/CharlesProShared/CharlesProCoreModels.swift` — Made `DeferredLearningRecord.policyMode` mutable with `resolvedPolicyMode` and backward-compatible `init(from:)` decoding so older JSON sessions without `policy_mode`, `student_notes`, `socratic_history`, or `review_completed` remain readable.
- `CharlesProApple/Sources/CharlesProShared/CharlesProRemoteClient.swift` — Added `workspacePolicy`, `setWorkspacePolicy(_:)`, `updateRecordPolicy(_:for:)`, and pre-request `CoursePolicyGate` enforcement on `sendDirectAsk`, `submitChallengeAnswer`, and `generateFreshHypothetical` before any HTTP request or state mutation.
- `CharlesProApple/Sources/CharlesProShared/CharlesProiOSView.swift` — Added Active Record Course Policy picker and offline manual notes editor in `Brief`, Workspace Course Policy picker in `Queue & Tailscale`, active-case context toggle in `Ask Charles`, and clear Policy Lockout banners in `Ask Charles` and `Challenge`.
- `CharlesProApple/Tests/CharlesProSharedTests/CoursePolicyGateTests.swift` *(new)* — Added 5 Swift Testing acceptance tests using an injected `RequestLoader` spy.

---

## 2. Implementation Summary

1. **Single Fail-Closed Policy Model Across All Layers**: Implemented `CoursePolicyGate` with `STUDY_ONLY`, `PERMITTED_WITH_DISCLOSURE`, and `STRICT_NO_AI` in both `CharlesProMacCore` and `CharlesProShared`, mirroring `charles_pro/workflow.py`. Unrecognized non-empty persisted policy strings fail closed to `STRICT_NO_AI`; empty or missing fields in legacy records safely fall back without blocking offline reading.
2. **Precedence Rules**:
   - Case-associated AI actions (`submitSocraticAnswer`, `submitChallengeAnswer`, `generateFreshHypothetical`, and `sendDirectAsk` when grounded in an active case) are strictly governed by the active record's `policy_mode`.
   - Non-case AI actions (`runAnalysis` intake and `sendDirectAsk` without an active case) are governed by the explicitly selected workspace policy.
   - Reachability of a Mac or OMEN Tailscale host never overrides policy.
3. **Zero-Request Guarantee & History Preservation**: Under `STRICT_NO_AI`, every mobile AI entry point returns immediately with a `POLICY LOCKOUT (STRICT_NO_AI)` error message before creating any `URLRequest` (blocking both primary MacBook Pro and fallback OMEN endpoints) and without mutating `socraticHistory`, `socraticQuestions`, or `directMessages`.
4. **Offline & Non-AI Continuity**: Existing record viewing, direct source reading, manual student notes (`saveStudentNote` / `updateStudentNotes` / `--note-record`), Copy, Markdown export, Living Subject Outlines, and legacy JSON import remain fully functional under `STRICT_NO_AI`.

---

## 3. Test Commands and Results

### `CharlesProApple` Swift Tests (8/8 PASSED)
Command:
```bash
swift test --disable-sandbox --cache-path /tmp/swiftpm-cache --config-path /tmp/swiftpm-config --security-path /tmp/swiftpm-security --package-path CharlesProApple
```
Result: **PASS — 8 tests in 2 suites passed (0.019s)**
- `Primary -> Fallback Host Failover` (3 existing Tailscale fallback tests): **3/3 passed**
- `Academic Integrity Policy Parity (Mobile)` (5 new tests): **5/5 passed**
  - `STRICT_NO_AI` blocks `sendDirectAsk`, `submitChallengeAnswer`, `generateFreshHypothetical`, and workspace-level `sendDirectAsk` with **0 HTTP requests** recorded by `RequestSpy`, preserving `socraticHistory` and `socraticQuestions`.
  - Manual notes save and persist to disk under `STRICT_NO_AI` with 0 HTTP requests.
  - Both `STUDY_ONLY` and `PERMITTED_WITH_DISCLOSURE` retain authorized `sendDirectAsk`, `submitChallengeAnswer`, and `generateFreshHypothetical`.
  - Legacy JSON session missing `policy_mode`, `student_notes`, `socratic_history`, and `review_completed` imports and decodes cleanly.
  - Unrecognized policy string fails closed to `STRICT_NO_AI`; non-AI actions remain permitted.

### `CharlesProMac` Swift Tests & Executable Build (12/12 PASSED, Build PASSED)
Commands:
```bash
swift test --disable-sandbox --cache-path /tmp/swiftpm-cache --config-path /tmp/swiftpm-config --security-path /tmp/swiftpm-security --scratch-path /tmp/charlespromac-test-build --package-path CharlesProMac
swift build --disable-sandbox --cache-path /tmp/swiftpm-cache --config-path /tmp/swiftpm-config --security-path /tmp/swiftpm-security --package-path CharlesProMac
```
Results:
- `swift test`: **PASS — 12 tests in 3 suites passed (0.010s)**
  - `iCloud Drive Session Mirror` (5 existing tests): **5/5 passed**
  - `Living Subject Outlines` (3 existing tests): **3/3 passed**
  - `Academic Integrity Policy Gate (Mac Core)` (4 new tests): **4/4 passed**
- `swift build` (`CharlesProMac` executable + `CharlesProMacCore`): **PASS — Build complete (20.67s)**

### Python Unit Test Suite (15/15 PASSED)
Command (executed in host macOS Terminal inside `CharlesPro`):
```bash
cd "/Users/cj/Downloads/ParaLLMDuo_Charles_Autosave_Candidate_2026-11-18 (1)/CharlesPro" && /usr/bin/python3 -m unittest discover -s tests -v
```
Result: **PASS — Ran 15 tests in 0.467s (OK)**
- All 14 existing Python tests (including `test_loads_canonical_charles_system_prompt`, `test_mlx_engine_points_read_only_to_charles_saturday_lab`, and `test_direct_pdf_ingestion_and_verification`) and the new `test_strict_no_ai_blocks_socratic_and_ask_while_preserving_history_and_manual_notes` test passed.

---

## 4. Actual Device Test Results

- **Mac GUI smoke test**: Not executed interactively in this automated session (`CharlesProMac` executable compiled cleanly; manual GUI verification of opening a saved brief, toggling its header policy pill to `STRICT_NO_AI`, and confirming lockout + note saving is ready for Charles to run).
- **iPhone Duo physical device**: Not installed or tested on physical hardware in this session (requires Xcode build & deploy from the host Mac, then verifying blocked state while Tailscale is connected).
- **iPad physical device**: Not installed or tested on physical hardware in this session (requires Xcode build & deploy, then verifying existing reading and manual notes remain usable under `STRICT_NO_AI`).
- **OMEN service status**: Unchanged; no OMEN, Tailscale, or TTS configuration was modified.

---

## 5. Remaining Limitations

1. **Physical Device Smoke Tests Pending**: Interactive Mac GUI verification and Xcode physical-device runs on iPhone Duo and iPad have not yet been performed.
2. **Stale `.build` directory note**: Running `swift test` in `CharlesProMac` against the pre-existing `.build` directory encountered a stale `TestingMacros` plugin cache; building with a clean scratch path (`swift package clean` or `--scratch-path`) resolved it immediately.

---

## 6. Preservation Verification

- `CharlesSaturdayLab` (model cache and `.venv`): **Untouched** (read-only boundary respected).
- Public ParaLLM Build 27 and signing/build configuration: **Untouched**.
- Running OMEN inference, Tailscale host routing/failover, and TTS services: **Untouched** (all 3 existing Tailscale fallback tests pass).
- Existing Python source-verification and fail-closed mechanisms: **Untouched** (all offline verifier/repair/PDF tests pass).
- Legacy JSON session compatibility, student notes, and saved Socratic history: **Preserved** and covered by automated tests.
- No internet access, external research, or background model downloads introduced.
- Milestone 2 was **not** started.

---

## 7. Recommended Next Action

1. Perform the 3 short physical smoke tests:
   - **Mac**: Launch `CharlesProMac`, open an existing saved brief, switch its header policy pill to `STRICT_NO_AI`, verify `Ask Charles` and `Challenge` show the lockout banner and block submission, and verify `Your Interpretation & Notes` still saves.
   - **iPhone Duo**: Rebuild/deploy `CharlesProApple` from Xcode with Tailscale connected, set a brief or workspace policy to `STRICT_NO_AI`, and confirm `Ask Charles` / `Challenge` / `New Hypothetical` are blocked with zero remote calls.
   - **iPad**: Confirm existing brief reading and manual notes remain usable under `STRICT_NO_AI`.
3. Once Milestone 1 is accepted, authorize kickoff of **Milestone 2 — Verified PDF Case Desk**.
