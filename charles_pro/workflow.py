"""End-to-end Do -> Teach -> Challenge + Deferred Learning workflow orchestrator."""

from __future__ import annotations

import dataclasses
import datetime as dt
import json
from pathlib import Path
from typing import Any, Dict, List, Optional

from .engines import InferenceEngine, StructuredOfflineEngine
from .importer import extract_key_passages, import_source_file
from .models import (
    CoursePolicyMode,
    DeferredLearningRecord,
    PinnedSource,
    SocraticQuestion,
)
from .verifier import verify_analysis


class PolicyViolationError(PermissionError):
    """Raised when a requested AI action violates the course's syllabus AI policy."""


class DeferredLearningStore:
    """Local offline JSON store for saved analyses, source references, and learning sessions."""

    def __init__(self, directory: Path) -> None:
        self.directory = directory
        self.directory.mkdir(parents=True, exist_ok=True)

    def save(self, record: DeferredLearningRecord) -> Path:
        target = self.directory / f"{record.record_id}.json"
        payload = dataclasses.asdict(record)
        target.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        return target

    def load(self, record_id: str) -> DeferredLearningRecord:
        target = self.directory / f"{record_id}.json"
        if not target.exists():
            raise FileNotFoundError(f"Saved Deferred Learning record not found: {target}")
        data = json.loads(target.read_text(encoding="utf-8"))
        return DeferredLearningRecord(**data)

    def list_records(self) -> List[Dict[str, Any]]:
        items: List[Dict[str, Any]] = []
        for p in sorted(self.directory.glob("*.json")):
            try:
                data = json.loads(p.read_text(encoding="utf-8"))
                items.append(
                    {
                        "record_id": data["record_id"],
                        "course_name": data.get("course_name", ""),
                        "source_title": data.get("source_title", ""),
                        "policy_mode": data.get("policy_mode", ""),
                        "verification_status": data.get("verification", {}).get("overall_status", "UNVERIFIED"),
                        "review_completed": bool(data.get("review_completed", False)),
                        "created_at": data.get("created_at", ""),
                    }
                )
            except (KeyError, json.JSONDecodeError):
                continue
        return items


class CharlesProWorkflow:
    """
    Implements the complete 7-step first working milestone:
      1. Import judicial opinion or academic text (with syllabus policy gate).
      2. Extract relevant source passages.
      3. Produce detailed, source-grounded case analysis.
      4. Distinguish verified facts, inferences, and uncertainties + run fail-closed verification.
      5. Save analysis and source references locally (Deferred Learning foundation).
      6. Generate a Teach session explaining reasoning, principles, sources, and uncertainties.
      7. Conduct an interactive Challenge (Socratic review) and persist responses.
    """

    def __init__(
        self,
        store_dir: Path,
        engine: Optional[InferenceEngine] = None,
    ) -> None:
        self.store = DeferredLearningStore(store_dir)
        self.engine: InferenceEngine = engine or StructuredOfflineEngine()

    @staticmethod
    def enforce_policy(policy_mode: CoursePolicyMode, action: str) -> None:
        """Fail closed when a course/assignment forbids AI assistance."""
        if policy_mode == CoursePolicyMode.STRICT_NO_AI:
            raise PolicyViolationError(
                f"POLICY_LOCKOUT: Action {action!r} is blocked under {policy_mode.value}. "
                "This assignment requires independent student work without generative AI."
            )

    def run_do_and_teach(
        self,
        source_path: Path,
        course_name: str = "1L Torts",
        policy_mode: CoursePolicyMode = CoursePolicyMode.STUDY_ONLY,
        expected_sha256: Optional[str] = None,
        title: Optional[str] = None,
        start_page: Optional[int] = None,
        end_page: Optional[int] = None,
    ) -> Dict[str, Any]:
        """Execute Steps 1-6 and persist a Deferred Learning record."""
        self.enforce_policy(policy_mode, action="case_analysis_and_teaching")

        # Step 1: Import source (fail closed on missing/tampered file)
        pinned: PinnedSource = import_source_file(
            source_path,
            expected_sha256=expected_sha256,
            title=title,
            start_page=start_page,
            end_page=end_page,
        )

        # Step 2: Extract key passages across sections
        extracted_passages = extract_key_passages(pinned, limit=8)

        # Step 3 & 4: Generate source-grounded analysis & run fail-closed verification
        analysis = self.engine.generate_case_analysis(pinned)
        report = verify_analysis(analysis, pinned)

        # Optional 1-pass citation-repair loop (mirrors CaseLawSessionStore.swift):
        # Adopt repaired citations ONLY if verified count strictly improves without regressing.
        if (
            not report.overall_status.startswith("PASS")
            and report.citations_verified_count < report.citations_total_count
            and hasattr(self.engine, "repair_citations")
        ):
            failed_findings = [
                f
                for chk in report.checks
                if chk["check"] == "citation_page_section_speaker_gate"
                for f in chk.get("findings", [])
            ]
            if failed_findings:
                candidate = self.engine.repair_citations(pinned, analysis, failed_findings)
                if candidate is not None:
                    cand_report = verify_analysis(candidate, pinned)
                    if cand_report.citations_verified_count > report.citations_verified_count:
                        analysis = candidate
                        report = cand_report

        # Step 6: Generate Teach session (explaining analysis, principles, sources, uncertainties)
        teaching = self.engine.generate_teaching_session(pinned, analysis)

        # Step 5: Save analysis, verification receipt, and Deferred Learning session
        stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
        record_id = f"{pinned.source_id}_{stamp}"
        record = DeferredLearningRecord(
            record_id=record_id,
            created_at=dt.datetime.now(dt.timezone.utc).isoformat(),
            course_name=course_name,
            policy_mode=policy_mode.value,
            source_title=pinned.title,
            source_sha256=pinned.sha256,
            analysis=dataclasses.asdict(analysis),
            verification=dataclasses.asdict(report),
            teaching_session=dataclasses.asdict(teaching),
            review_completed=False,
            socratic_history=[],
        )
        saved_path = self.store.save(record)

        return {
            "record_id": record_id,
            "saved_path": str(saved_path),
            "pinned_source": pinned,
            "extracted_passages": extracted_passages,
            "analysis": analysis,
            "verification": report,
            "teaching_session": teaching,
            "record": record,
        }

    @staticmethod
    def resolve_policy_mode(raw_policy: Optional[str]) -> CoursePolicyMode:
        """Parse a persisted policy string, failing closed on unknown non-empty values."""
        if raw_policy is None:
            return CoursePolicyMode.STUDY_ONLY
        cleaned = raw_policy.strip().upper()
        if not cleaned:
            return CoursePolicyMode.STUDY_ONLY
        try:
            return CoursePolicyMode(cleaned)
        except ValueError:
            return CoursePolicyMode.STRICT_NO_AI

    def update_record_policy(self, record_id: str, policy_mode: CoursePolicyMode) -> DeferredLearningRecord:
        """Update and persist the course policy mode on an existing Deferred Learning record."""
        record = self.store.load(record_id)
        record.policy_mode = policy_mode.value
        self.store.save(record)
        return record

    def run_socratic_turn(
        self,
        record_id: str,
        question_id: str,
        student_answer: str,
        pinned_source: Optional[PinnedSource] = None,
    ) -> Dict[str, Any]:
        """Step 7: Evaluate a student's Socratic response and persist it to the Deferred Learning record."""
        record = self.store.load(record_id)
        active_policy = self.resolve_policy_mode(record.policy_mode)
        self.enforce_policy(active_policy, action="socratic_evaluation")

        questions = [
            SocraticQuestion(**q)
            for q in record.teaching_session.get("socratic_questions", [])
        ]
        target_q = next((q for q in questions if q.question_id == question_id), None)
        if target_q is None:
            raise KeyError(f"Question {question_id!r} not found in session {record_id!r}.")

        evaluation = self.engine.evaluate_socratic_answer(target_q, student_answer, pinned_source)
        entry = {
            "timestamp": dt.datetime.now(dt.timezone.utc).isoformat(),
            "question_id": question_id,
            "stage": target_q.stage,
            "student_answer": student_answer,
            "evaluation": evaluation,
        }
        record.socratic_history.append(entry)

        answered_ids = {h["question_id"] for h in record.socratic_history}
        all_ids = {q.question_id for q in questions}
        if all_ids and all_ids.issubset(answered_ids):
            record.review_completed = True

        self.store.save(record)
        return evaluation
