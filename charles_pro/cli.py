#!/usr/bin/env python3
"""Command-line interface for Charles Pro (Do -> Teach -> Challenge + Deferred Learning)."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import List, Optional

from .engines import MLXLocalEngine, StructuredOfflineEngine
from .importer import import_source_file
from .models import CoursePolicyMode, SocraticQuestion
from .workflow import CharlesProWorkflow, PolicyViolationError

DEFAULT_STORE = Path(__file__).resolve().parents[1] / "saved_sessions"


def _print_banner(title: str) -> None:
    print(f"\n=== {title} ===")


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="Charles Pro — Local Academic Assistant (Do -> Teach -> Challenge)"
    )
    parser.add_argument("--source", type=Path, help="Path to PDF, opinion transcript, or academic text (.pdf/.md/.txt)")
    parser.add_argument("--start-page", type=int, default=None, help="Optional first PDF page (1-indexed)")
    parser.add_argument("--end-page", type=int, default=None, help="Optional last PDF page (1-indexed)")
    parser.add_argument("--expected-sha256", type=str, default=None, help="Optional SHA-256 pin")
    parser.add_argument("--course", type=str, default="1L Torts", help="Course label")
    parser.add_argument(
        "--policy",
        choices=[m.value for m in CoursePolicyMode],
        default=CoursePolicyMode.STUDY_ONLY.value,
        help="Syllabus AI policy guardrail",
    )
    parser.add_argument(
        "--engine",
        choices=["offline", "mlx"],
        default="offline",
        help="Inference engine (offline deterministic or local CharlesSaturdayLab MLX-LM)",
    )
    parser.add_argument(
        "--tier",
        choices=["30b-a3b", "14b", "8b"],
        default="30b-a3b",
        help="MLX model tier inside CharlesSaturdayLab (read-only)",
    )
    parser.add_argument("--store", type=Path, default=DEFAULT_STORE, help="Saved session directory")
    parser.add_argument("--system-prompt-file", type=Path, default=None, help="Optional custom Charles system prompt file")
    parser.add_argument("--interactive", action="store_true", help="Run interactive Socratic review")
    parser.add_argument("--list-deferred", action="store_true", help="List saved Deferred Learning sessions")
    parser.add_argument("--socratic-record", type=str, default=None, help="Record ID for single-turn Socratic evaluation")
    parser.add_argument("--question-id", type=str, default=None, help="Question ID for single-turn Socratic evaluation")
    parser.add_argument("--answer", type=str, default=None, help="Student answer for single-turn Socratic evaluation")
    parser.add_argument("--ask", type=str, default=None, help="Direct task or question for Charles outside formal IRAC intake")
    parser.add_argument("--context-record", type=str, default=None, help="Optional saved record ID to ground --ask")
    parser.add_argument("--note-record", type=str, default=None, help="Saved record ID to attach student interpretation notes")
    parser.add_argument("--student-note", type=str, default=None, help="Student's own interpretation or reading notes")
    parser.add_argument("--policy-record", type=str, default=None, help="Saved record ID whose course policy mode should be updated using --policy")
    parser.add_argument("--json", action="store_true", help="Print machine-readable JSON summary")
    args = parser.parse_args(argv)

    engine = (
        MLXLocalEngine(tier=args.tier, system_prompt_path=args.system_prompt_file)
        if args.engine == "mlx"
        else StructuredOfflineEngine()
    )
    workflow = CharlesProWorkflow(store_dir=args.store, engine=engine)

    if args.list_deferred:
        records = workflow.store.list_records()
        print(json.dumps(records, indent=2))
        return 0

    if args.policy_record is not None:
        try:
            rec = workflow.update_record_policy(args.policy_record, CoursePolicyMode(args.policy))
            print(json.dumps({"record_id": rec.record_id, "policy_mode": rec.policy_mode, "updated": True}, indent=2))
            return 0
        except FileNotFoundError as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            return 2

    if args.note_record is not None:
        if args.student_note is None:
            parser.error("--note-record requires --student-note")
        try:
            rec = workflow.store.load(args.note_record)
            rec.student_notes = args.student_note
            saved = workflow.store.save(rec)
            print(json.dumps({"record_id": rec.record_id, "saved_path": str(saved), "saved": True}, indent=2))
            return 0
        except FileNotFoundError as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            return 2

    if args.ask is not None:
        ctx_title = None
        ctx_summary = None
        effective_policy = CoursePolicyMode(args.policy)
        if args.context_record:
            try:
                rec = workflow.store.load(args.context_record)
                effective_policy = workflow.resolve_policy_mode(rec.policy_mode)
                ctx_title = rec.source_title
                irac = rec.analysis.get("irac", {})
                ctx_summary = "\n".join(
                    f"{k.upper()}: {v}" for k, v in irac.items() if v
                )
            except FileNotFoundError:
                pass
        try:
            workflow.enforce_policy(effective_policy, action="direct_ask")
        except PolicyViolationError as exc:
            print(f"BLOCKED: {exc}", file=sys.stderr)
            return 3
        if hasattr(engine, "ask_direct"):
            reply = engine.ask_direct(args.ask, context_title=ctx_title, context_summary=ctx_summary)
        else:
            reply = (
                f"[Offline mode — switch Local Engine Gear to 30B-A3B Pro or 8B Duo for live local MLX answers.]\n\n"
                f"Request received: {args.ask}"
                + (f"\nActive case context: {ctx_title}" if ctx_title else "")
            )
        print(json.dumps({"engine": engine.name, "response": reply}, indent=2))
        return 0

    if args.socratic_record:
        if not args.question_id or args.answer is None:
            parser.error("--socratic-record requires --question-id and --answer")
        try:
            ev = workflow.run_socratic_turn(
                record_id=args.socratic_record,
                question_id=args.question_id,
                student_answer=args.answer,
                pinned_source=None,
            )
        except PolicyViolationError as exc:
            print(f"BLOCKED: {exc}", file=sys.stderr)
            return 3
        except (FileNotFoundError, KeyError) as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            return 2
        print(json.dumps(ev, indent=2))
        return 0

    if not args.source:
        parser.error("Provide --source <file>, --list-deferred, --socratic-record, or --ask")

    try:
        result = workflow.run_do_and_teach(
            source_path=args.source,
            course_name=args.course,
            policy_mode=CoursePolicyMode(args.policy),
            expected_sha256=args.expected_sha256,
            start_page=args.start_page,
            end_page=args.end_page,
        )
    except PolicyViolationError as exc:
        print(f"BLOCKED: {exc}", file=sys.stderr)
        return 3
    except (FileNotFoundError, ValueError, RuntimeError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2

    report = result["verification"]
    analysis = result["analysis"]
    teaching = result["teaching_session"]

    if args.json:
        out = {
            "record_id": result["record_id"],
            "saved_path": result["saved_path"],
            "engine": analysis.engine_used,
            "verification_status": report.overall_status,
            "citations_verified": f"{report.citations_verified_count}/{report.citations_total_count}",
            "human_review_items": len(report.human_review_queue),
        }
        print(json.dumps(out, indent=2))
    else:
        _print_banner(f"DO — Case Analysis ({analysis.engine_used})")
        print(f"Source: {analysis.case_title} (SHA-256: {analysis.source_sha256[:12]}...)")
        print(f"Verification Gate: {report.overall_status} ({report.citations_verified_count}/{report.citations_total_count} citations verified)")
        for chk in report.checks:
            if not chk["passed"]:
                print(f"  [!] {chk['check']} ({chk['status']}): {'; '.join(chk['findings'])}")
        esc = report.escalation_recommendation or {}
        if esc.get("recommended"):
            print(f"  [->] Escalation Suggested ({esc.get('target_engine')}): {esc.get('message')}")
        for key in ("facts", "issue", "rule", "application", "conclusion"):
            if key == "facts" and not analysis.irac.get(key):
                continue
            print(f"\n[{key.upper()}]\n{analysis.irac.get(key, '')}")

        _print_banner("Verified Facts vs. Inferences vs. Uncertainties")
        print("Verified Facts:")
        for item in analysis.verified_facts:
            print(f"  - {item}")
        print("Inferences:")
        for item in analysis.inferences:
            print(f"  - {item}")
        print("Uncertainties / Record Limits:")
        for item in analysis.uncertainties:
            print(f"  - {item}")

        _print_banner("NEEDS_REVIEW (Human Legal Judgment Required)")
        for hr in report.human_review_queue:
            print(f"  - {hr['review_id']} ({hr['area']}): {hr['prompt']}")

        _print_banner("TEACH — Deferred Learning Session Saved")
        print(f"Saved Record ID: {result['record_id']}")
        print(f"Saved Path: {result['saved_path']}")
        print(teaching.overview)
        for p in teaching.controlling_principles:
            print(f"  * {p}")

    if args.interactive:
        _print_banner("CHALLENGE — Interactive Socratic Review (Charles)")
        pinned = result["pinned_source"]
        for q in teaching.socratic_questions:
            print(f"\n[{q.stage}] {q.prompt}")
            try:
                ans = input("Your response (or 'skip'): ").strip()
            except EOFError:
                break
            if ans.lower() == "skip":
                continue
            ev = workflow.run_socratic_turn(result["record_id"], q.question_id, ans, pinned)
            print(f"Charles ({ev['verdict']}): {ev['feedback']}")
            print(f"Guidance: {ev['model_guidance']}")

    return 0 if report.overall_status.startswith("PASS") else 1


if __name__ == "__main__":
    sys.exit(main())
