# Charles Pro — First Controlled Implementation Increment (`v0.1.0-mvp`)

## Overview
Charles Pro is an isolated, MacBook Pro-optimized academic workflow layer designed to complement the free, open-source **ParaLLM** platform without modifying stable ParaLLM builds, the HP OMEN deployment, or `~/Documents/CharlesSaturdayLab`.

## Implemented 7-Step Milestone (**Do → Teach → Challenge** + **Deferred Learning**)
1. **Import & Pin Source (`charles_pro/importer.py`)**: Imports reviewed reporter Markdown (`## 162 N.E. ...`), `[p. N]` tagged transcripts, or plain academic text with SHA-256 verification and fail-closed error handling.
2. **Extract Passages (`extract_key_passages`)**: Round-robin passage extraction across sections and speakers (Reporter, Majority, Dissent).
3. **Source-Grounded Case Analysis (`charles_pro/engines.py`)**: Pluggable local backend supporting:
   - `MLXLocalEngine` — read-only invocation of `/Users/cj/Documents/CharlesSaturdayLab/.venv/bin/python -m mlx_lm.generate` against cached `Qwen3-30B-A3B-MLX-4bit` (`HF_HUB_OFFLINE=1`, zero downloads/copies), with `14b` and `8b` battery-safe tiers.
   - `StructuredOfflineEngine` — deterministic, zero-dependency offline engine for reproducible testing and sandboxed environments.
4. **Epistemic Separation & Fail-Closed Verification (`charles_pro/verifier.py`)**: Explicitly separates `verified_facts`, `inferences`, and `uncertainties`; verifies every quoted passage against exact page, section, and speaker; blocks invented external citations and truncated outputs; and always emits `NEEDS_REVIEW` human-judgment items.
5. **Save Analysis & Source References (`DeferredLearningStore`)**: Persists complete JSON records in `saved_sessions/` (gitignored).
6. **Generate Teach Session (`generate_teaching_session`)**: Produces controlling legal principles, page-anchored source walkthroughs, and open uncertainties saved as a **Deferred Learning** session.
7. **Interactive Socratic Challenge (`run_socratic_turn` / `cli.py --interactive`)**: Runs stage-by-stage cold-call and hypothetical questioning grounded in the pinned source and saves responses back to the Deferred Learning record.

## Academic Integrity Guardrails
Every run requires a `CoursePolicyMode` (`STUDY_ONLY`, `PERMITTED_WITH_DISCLOSURE`, or `STRICT_NO_AI`). `STRICT_NO_AI` raises `PolicyViolationError` (CLI exit code `3`) before any analysis runs.

## Running on Your MacBook Pro

### 1. Run Automated Offline Tests (Zero External Dependencies)
```bash
cd "/Users/cj/Downloads/ParaLLMDuo_Charles_Autosave_Candidate_2026-11-18 (1)/CharlesPro"
python3 -m unittest discover -s tests -v
```

### 2. Run Live Offline `Qwen3-30B-A3B-MLX-4bit` Workflow in Terminal
```bash
cd "/Users/cj/Downloads/ParaLLMDuo_Charles_Autosave_Candidate_2026-11-18 (1)/CharlesPro"
bash run_charles_pro_live.command
# Or pass your own verified transcript (e.g., Palsgraf_Charles_verified.md) and optional tier (30b-a3b | 14b | 8b):
bash run_charles_pro_live.command /path/to/Palsgraf_Charles_verified.md 30b-a3b
```

## Exact Rollback Procedure
Because `CharlesPro/` is completely isolated in its own subdirectory and git repository (`feature/charles-pro-mvp`), rollback leaves zero traces in ParaLLM, Build 27, OMEN, or `CharlesSaturdayLab`:
1. **Git branch rollback (keep workspace skeleton):**
   ```bash
   cd "/Users/cj/Downloads/ParaLLMDuo_Charles_Autosave_Candidate_2026-11-18 (1)/CharlesPro"
   git checkout main
   git branch -D feature/charles-pro-mvp
   ```
2. **Complete removal:** Delete the single directory `/Users/cj/Downloads/ParaLLMDuo_Charles_Autosave_Candidate_2026-11-18 (1)/CharlesPro`.
3. Verify existing ParaLLM preservation suite still passes:
   ```bash
   python3 -m unittest "/Users/cj/Downloads/ParaLLMDuo_Charles_Autosave_Candidate_2026-11-18 (1)/QA_Tests/test_preserved_core.py" -v
   ```
