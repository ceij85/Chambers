#!/usr/bin/env python3
"""Offline unit and end-to-end tests for Charles Pro (zero external dependencies)."""

from __future__ import annotations

import dataclasses
import tempfile
import unittest
from pathlib import Path

from charles_pro.engines import MLXLocalEngine, StructuredOfflineEngine
from charles_pro.importer import compute_sha256, import_source_file
from charles_pro.models import CitationClaim, CoursePolicyMode
from charles_pro.verifier import verify_analysis
from charles_pro.workflow import CharlesProWorkflow, PolicyViolationError

ROOT = Path(__file__).resolve().parents[1]
FIXTURE = ROOT / "fixtures" / "sample_tort_opinion.txt"


class TestCharlesProMilestone(unittest.TestCase):
    def test_end_to_end_seven_step_workflow_and_deferred_learning(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            store_dir = Path(tmp) / "sessions"
            wf = CharlesProWorkflow(store_dir=store_dir, engine=StructuredOfflineEngine())
            expected_sha = compute_sha256(FIXTURE)

            result = wf.run_do_and_teach(
                source_path=FIXTURE,
                course_name="1L Fall Torts",
                policy_mode=CoursePolicyMode.STUDY_ONLY,
                expected_sha256=expected_sha,
            )

            report = result["verification"]
            self.assertEqual(report.overall_status, "PASS_DETERMINISTIC_PENDING_HUMAN_REVIEW")
            self.assertTrue(report.source_pinned)
            self.assertGreaterEqual(report.citations_verified_count, 3)
            self.assertEqual(report.citations_verified_count, report.citations_total_count)
            self.assertGreaterEqual(len(report.human_review_queue), 3)

            # Epistemic separation: facts, inferences, uncertainties
            analysis = result["analysis"]
            self.assertTrue(analysis.verified_facts)
            self.assertTrue(analysis.inferences)
            self.assertTrue(analysis.uncertainties)

            # Deferred Learning persistence
            saved_records = wf.store.list_records()
            self.assertEqual(len(saved_records), 1)
            self.assertFalse(saved_records[0]["review_completed"])

            # Interactive Socratic Challenge across all generated questions
            pinned = result["pinned_source"]
            questions = result["teaching_session"].socratic_questions
            self.assertGreaterEqual(len(questions), 3)

            sample_answers = {
                "Q1_FACTS": "Plaintiff Clara Vance sued in court after a platform accident; the record leaves exact distance and dollar verdict unstated.",
                "Q2_RULE": "The court applied a relational duty standard and rule, whereas the dissent argued for a public policy proximate cause limit.",
                "Q3_HYPO": "Yes, clear prior notice changes the decisive fact under the controlling rule and standard.",
            }
            for q in questions:
                ev = wf.run_socratic_turn(
                    result["record_id"],
                    q.question_id,
                    sample_answers.get(q.question_id, "duty risk foreseeable"),
                    pinned,
                )
                self.assertEqual(ev["verdict"], "SOLID_FOUNDATION")
                self.assertTrue(ev["needs_human_review"])

            reloaded = wf.store.load(result["record_id"])
            self.assertTrue(reloaded.review_completed)
            self.assertEqual(len(reloaded.socratic_history), len(questions))

    def test_fail_closed_on_missing_or_tampered_source(self) -> None:
        pinned = import_source_file(FIXTURE)
        analysis = StructuredOfflineEngine().generate_case_analysis(pinned)

        missing_report = verify_analysis(analysis, None)
        self.assertEqual(missing_report.overall_status, "UNVERIFIED")
        self.assertFalse(missing_report.source_pinned)

        with self.assertRaises(ValueError) as ctx:
            import_source_file(FIXTURE, expected_sha256="0" * 64)
        self.assertIn("SOURCE_SHA256_MISMATCH", str(ctx.exception))

    def test_fail_closed_on_wrong_speaker_and_fabricated_quote(self) -> None:
        pinned = import_source_file(FIXTURE)
        base = StructuredOfflineEngine().generate_case_analysis(pinned)

        # Attribute Mercer's dissent quote to Majority / Ellis
        bad_speaker = dataclasses.replace(
            base,
            citations=[
                CitationClaim(
                    quote="Every actor owes a general duty to the public at large to refrain from unreasonable acts that threaten the safety of others.",
                    claimed_page=105,
                    claimed_section="MAJORITY_ELLIS",
                    claimed_speaker="Ellis",
                )
            ],
        )
        rep_speaker = verify_analysis(bad_speaker, pinned)
        self.assertEqual(rep_speaker.overall_status, "FAIL_WITH_UNVERIFIED_CLAIMS")
        self.assertEqual(rep_speaker.citations_verified_count, 0)
        self.assertIn("ATTRIBUTION_MISMATCH", rep_speaker.citation_results[0]["reason"])

        # Fabricated quote not in source
        bad_quote = dataclasses.replace(
            base,
            citations=[
                CitationClaim(
                    quote="The railroad strictly guaranteed passenger safety in all circumstances.",
                    claimed_page=104,
                    claimed_section="MAJORITY_ELLIS",
                    claimed_speaker="Ellis",
                )
            ],
        )
        rep_quote = verify_analysis(bad_quote, pinned)
        self.assertEqual(rep_quote.overall_status, "FAIL_WITH_UNVERIFIED_CLAIMS")
        self.assertEqual(rep_quote.citations_verified_count, 0)

    def test_catches_invented_external_citation_and_truncation(self) -> None:
        pinned = import_source_file(FIXTURE)
        base = StructuredOfflineEngine().generate_case_analysis(pinned)

        bad = dataclasses.replace(
            base,
            irac={
                **base.irac,
                "rule": base.irac["rule"] + " See also Fictional Case, 999 U.S. 777.",
                "application": "The attendant pushed the passenger, which caused...",
            },
            external_citations=["999 U.S. 777"],
        )
        rep = verify_analysis(bad, pinned)
        self.assertEqual(rep.overall_status, "FAIL")
        check_map = {c["check"]: c for c in rep.checks}
        self.assertFalse(check_map["no_invented_citations"]["passed"])
        self.assertFalse(check_map["irac_structure_and_truncation"]["passed"])

    def test_academic_integrity_strict_no_ai_lockout(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            wf = CharlesProWorkflow(store_dir=Path(tmp), engine=StructuredOfflineEngine())
            with self.assertRaises(PolicyViolationError) as ctx:
                wf.run_do_and_teach(
                    source_path=FIXTURE,
                    course_name="LARC I Graded Memo",
                    policy_mode=CoursePolicyMode.STRICT_NO_AI,
                )
            self.assertIn("POLICY_LOCKOUT", str(ctx.exception))

    def test_mlx_engine_points_read_only_to_charles_saturday_lab(self) -> None:
        engine = MLXLocalEngine(tier="30b-a3b")
        self.assertTrue(str(engine.model_path).startswith("/Users/cj/Documents/CharlesSaturdayLab/cache/huggingface"))
        self.assertTrue((engine.model_path / "config.json").exists())

    def test_illinois_reporter_and_external_citation_normalization(self) -> None:
        from charles_pro.engines import _normalize_external_citations

        pinned = import_source_file(FIXTURE)
        self.assertIn("312 Ill. App. 2d 101", pinned.allowed_citations)

        normalized = _normalize_external_citations(
            [
                {
                    "quote": "Vance v. Midland Rail Transit Co., 312 Ill. App. 2d 101 (2024).",
                    "claimed_page": "101",
                    "claimed_section": "REPORTER",
                    "claimed_speaker": "Reporter",
                }
            ]
        )
        self.assertEqual(normalized, ["312 Ill. App. 2d 101"])

        # Unrecognized/invented citations must still be preserved so verifier fails closed
        invented = _normalize_external_citations(["Made Up Authority 999"])
        self.assertEqual(invented, ["Made Up Authority 999"])

    def test_catches_majority_dissent_causation_conflation(self) -> None:
        """Replays the observed 30B-A3B failure mode attributing dissenting proximate cause to the majority."""
        pinned = import_source_file(FIXTURE)
        base = StructuredOfflineEngine().generate_case_analysis(pinned)
        conflated = dataclasses.replace(
            base,
            inferences=[
                "The majority inferred that proximate cause requires a direct, continuous sequence of events, which was lacking here."
            ],
        )
        rep = verify_analysis(conflated, pinned)
        self.assertEqual(rep.overall_status, "FAIL")
        check_map = {c["check"]: c for c in rep.checks}
        self.assertFalse(check_map["opinion_role_separation"]["passed"])
        self.assertTrue(
            any("OPINION_ROLE_CONFLATION" in f for f in check_map["opinion_role_separation"]["findings"])
        )

    def test_prompt_omits_passage_id_and_challenge_is_case_agnostic(self) -> None:
        warner = import_source_file(ROOT / "fixtures" / "warner_2020_order.txt")
        formatted = MLXLocalEngine._format_passages_for_prompt(warner)
        self.assertIn("[PAGE 7 | SECTION OPINION_BYRON | SPEAKER Byron]", formatted)
        self.assertNotIn("P008", formatted)

        analysis = StructuredOfflineEngine().generate_case_analysis(warner)
        teaching = StructuredOfflineEngine().generate_teaching_session(warner, analysis)
        all_prompts = " ".join(q.prompt for q in teaching.socratic_questions)
        self.assertNotIn("EXPLOSIVES", all_prompts)
        self.assertIn("warner_2020_order.txt", all_prompts)

    def test_extract_json_block_detects_unclosed_think_truncation(self) -> None:
        from charles_pro.engines import _extract_json_block

        with self.assertRaises(ValueError) as ctx:
            _extract_json_block("<think>still reasoning and hit token limit...")
        self.assertIn("truncated inside <think>", str(ctx.exception))

        parsed = _extract_json_block('<think>done</think>\n```json\n{"ok": true}\n```')
        self.assertEqual(parsed, {"ok": True})

    def test_loads_canonical_charles_system_prompt(self) -> None:
        from charles_pro.engines import load_charles_system_prompt

        prompt = load_charles_system_prompt()
        self.assertIn("Charles Edward Ingram Jr.", prompt)
        self.assertIn("Independent authority verification is required.", prompt)
        self.assertIn("Not determinable from the supplied source", prompt)

        engine = MLXLocalEngine(tier="30b-a3b")
        self.assertEqual(engine.system_prompt, prompt)

    def test_citation_repair_loop_fixes_bad_quotes_and_preserves_if_worse(self) -> None:
        class _RepairingMockEngine(StructuredOfflineEngine):
            name = "mock-repair-engine"

            def __init__(self, should_succeed: bool) -> None:
                self.should_succeed = should_succeed
                self.repair_called = False

            def generate_case_analysis(self, source):
                base = super().generate_case_analysis(source)
                # Deliberately corrupt first citation quote so initial gate fails
                bad_cites = list(base.citations)
                bad_cites[0] = dataclasses.replace(bad_cites[0], quote="Paraphrased quote not in source.")
                return dataclasses.replace(base, citations=bad_cites)

            def repair_citations(self, source, analysis, failed_findings):
                self.repair_called = True
                if not self.should_succeed:
                    return None
                return super().generate_case_analysis(source)

        with tempfile.TemporaryDirectory() as tmp:
            good_engine = _RepairingMockEngine(should_succeed=True)
            wf = CharlesProWorkflow(store_dir=Path(tmp) / "good", engine=good_engine)
            res = wf.run_do_and_teach(FIXTURE)
            self.assertTrue(good_engine.repair_called)
            self.assertEqual(res["verification"].overall_status, "PASS_DETERMINISTIC_PENDING_HUMAN_REVIEW")
            self.assertEqual(
                res["verification"].citations_verified_count,
                res["verification"].citations_total_count,
            )

            bad_engine = _RepairingMockEngine(should_succeed=False)
            wf2 = CharlesProWorkflow(store_dir=Path(tmp) / "bad", engine=bad_engine)
            res2 = wf2.run_do_and_teach(FIXTURE)
            self.assertTrue(bad_engine.repair_called)
            self.assertEqual(res2["verification"].overall_status, "FAIL_WITH_UNVERIFIED_CLAIMS")

    def test_verification_triggered_escalation_to_charles_pro(self) -> None:
        pinned = import_source_file(FIXTURE)
        base = StructuredOfflineEngine().generate_case_analysis(pinned)

        # 1. Passing run on 8b -> no escalation needed
        passing_8b = dataclasses.replace(base, engine_used="mlx-local:8b")
        rep_pass = verify_analysis(passing_8b, pinned)
        self.assertFalse(rep_pass.escalation_recommendation["recommended"])

        # 2. Unverified quote on 8b -> recommends Charles Pro (30b-a3b) proofreading
        bad_cite = [dataclasses.replace(base.citations[0], quote="Not in source text.")]
        failing_8b = dataclasses.replace(base, engine_used="mlx-local:8b", citations=bad_cite)
        rep_8b = verify_analysis(failing_8b, pinned)
        self.assertTrue(rep_8b.escalation_recommendation["recommended"])
        self.assertEqual(rep_8b.escalation_recommendation["target_engine"], "mlx-local:30b-a3b")

        # 3. Unverified quote already on 30b-a3b -> routes to human_review (no self-loop)
        failing_pro = dataclasses.replace(base, engine_used="mlx-local:30b-a3b", citations=bad_cite)
        rep_pro = verify_analysis(failing_pro, pinned)
        self.assertFalse(rep_pro.escalation_recommendation["recommended"])
        self.assertEqual(rep_pro.escalation_recommendation["target_engine"], "human_review")

    def test_direct_pdf_ingestion_and_verification(self) -> None:
        sample_pdf = ROOT.parent / "test_fixtures" / "Fictional_Motion_AcroForm_Test.pdf"
        self.assertTrue(sample_pdf.exists(), f"Missing PDF fixture: {sample_pdf}")
        with tempfile.TemporaryDirectory() as tmp:
            wf = CharlesProWorkflow(store_dir=Path(tmp), engine=StructuredOfflineEngine())
            res = wf.run_do_and_teach(sample_pdf, course_name="1L Civil Procedure", start_page=1, end_page=1)
            pinned = res["pinned_source"]
            self.assertEqual(pinned.passages[0].page, 1)
            self.assertEqual(pinned.passages[0].section, "PDF_PAGE")
            self.assertIn("CIRCUIT COURT", pinned.raw_text.upper())
            self.assertEqual(
                res["verification"].overall_status,
                "PASS_DETERMINISTIC_PENDING_HUMAN_REVIEW",
            )

    def test_strict_no_ai_blocks_socratic_and_ask_while_preserving_history_and_manual_notes(self) -> None:
        from charles_pro import cli

        with tempfile.TemporaryDirectory() as tmp:
            store_dir = Path(tmp) / "sessions"
            wf = CharlesProWorkflow(store_dir=store_dir, engine=StructuredOfflineEngine())
            res = wf.run_do_and_teach(
                source_path=FIXTURE,
                course_name="1L Torts",
                policy_mode=CoursePolicyMode.PERMITTED_WITH_DISCLOSURE,
            )
            record_id = res["record_id"]
            first_q = res["teaching_session"].socratic_questions[0]

            # Record one Socratic turn while study-permitted
            wf.run_socratic_turn(record_id, first_q.question_id, "Relational duty standard.", res["pinned_source"])
            before = wf.store.load(record_id)
            self.assertEqual(len(before.socratic_history), 1)

            # Switch record policy to STRICT_NO_AI via CLI
            rc_update = cli.main(["--store", str(store_dir), "--policy-record", record_id, "--policy", "STRICT_NO_AI"])
            self.assertEqual(rc_update, 0)

            # Socratic evaluation must fail closed and leave history intact
            with self.assertRaises(PolicyViolationError):
                wf.run_socratic_turn(record_id, first_q.question_id, "Second attempt.", res["pinned_source"])
            after = wf.store.load(record_id)
            self.assertEqual(after.socratic_history, before.socratic_history)

            # CLI --socratic-record and --ask (both case-associated and workspace STRICT_NO_AI) exit with code 3
            rc_socratic = cli.main([
                "--store", str(store_dir),
                "--socratic-record", record_id,
                "--question-id", first_q.question_id,
                "--answer", "Blocked attempt",
            ])
            self.assertEqual(rc_socratic, 3)

            rc_ask_case = cli.main([
                "--store", str(store_dir),
                "--ask", "Summarize the holding",
                "--context-record", record_id,
                "--policy", "STUDY_ONLY",
            ])
            self.assertEqual(rc_ask_case, 3)

            rc_ask_workspace = cli.main([
                "--store", str(store_dir),
                "--ask", "General tort question",
                "--policy", "STRICT_NO_AI",
            ])
            self.assertEqual(rc_ask_workspace, 3)

            # Manual notes MUST still succeed under STRICT_NO_AI
            rc_note = cli.main([
                "--store", str(store_dir),
                "--note-record", record_id,
                "--student-note", "Independent student reading note.",
            ])
            self.assertEqual(rc_note, 0)
            reloaded = wf.store.load(record_id)
            self.assertEqual(reloaded.student_notes, "Independent student reading note.")
            self.assertEqual(reloaded.socratic_history, before.socratic_history)


if __name__ == "__main__":
    unittest.main(verbosity=2)
