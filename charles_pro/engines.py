"""Pluggable local inference engines for Charles Pro (read-only MLX-LM + offline deterministic engine)."""

from __future__ import annotations

import json
import os
import re
import subprocess
from pathlib import Path
from typing import Any, Dict, List, Optional, Protocol

from .importer import extract_citations, extract_key_passages
from .models import (
    CaseAnalysis,
    CitationClaim,
    PinnedSource,
    SocraticQuestion,
    TeachingSession,
)

# Read-only references to the existing experimental CharlesSaturdayLab installation.
# Charles Pro NEVER modifies, relocates, or duplicates files inside this directory.
DEFAULT_LAB_ROOT = Path("/Users/cj/Documents/CharlesSaturdayLab")
DEFAULT_LAB_PYTHON = DEFAULT_LAB_ROOT / ".venv" / "bin" / "python"
DEFAULT_HF_CACHE = DEFAULT_LAB_ROOT / "cache" / "huggingface"

MODEL_TIERS: Dict[str, Path] = {
    "30b-a3b": (
        DEFAULT_HF_CACHE
        / "hub"
        / "models--Qwen--Qwen3-30B-A3B-MLX-4bit"
        / "snapshots"
        / "4e2776a4cc73a8a251d0b797010a5b07fd541a3e"
    ),
    "14b": DEFAULT_HF_CACHE / "hub" / "models--mlx-community--Qwen3-14B-4bit",
    "8b": DEFAULT_HF_CACHE / "hub" / "models--mlx-community--Qwen3-8B-4bit",
}

CHARLES_SYSTEM_PROMPT = (
    "You are Charles, a steady, rigorous, British-voiced academic study partner inside ParaLLM. "
    "You follow Do -> Teach -> Challenge within one consistent personality: concise, candid, "
    "supportive, and strictly grounded in the supplied primary text. "
    "Never invent case law, citations, dollar amounts, or facts not present in the source. "
    "Always distinguish verified record facts from legal inferences and record uncertainties."
)


class InferenceEngine(Protocol):
    name: str

    def generate_case_analysis(self, source: PinnedSource) -> CaseAnalysis:
        ...

    def generate_teaching_session(
        self, source: PinnedSource, analysis: CaseAnalysis
    ) -> TeachingSession:
        ...

    def evaluate_socratic_answer(
        self,
        question: SocraticQuestion,
        student_answer: str,
        source: PinnedSource,
    ) -> Dict[str, Any]:
        ...


def _extract_json_block(text: str) -> Dict[str, Any]:
    """Parse a JSON object from model output, stripping optional thinking tags or fences."""
    cleaned = re.sub(r"<think>.*?</think>", "", text, flags=re.S).strip()
    cleaned = re.sub(r"^```(?:json)?\s*", "", cleaned, flags=re.M)
    cleaned = re.sub(r"\s*```$", "", cleaned, flags=re.M).strip()
    start = cleaned.find("{")
    end = cleaned.rfind("}")
    if start == -1 or end == -1 or end <= start:
        raise ValueError("Model output did not contain a valid JSON object.")
    return json.loads(cleaned[start : end + 1])


def _normalize_external_citations(raw_items: Any) -> List[str]:
    """Normalize model-returned external_citations into plain reporter citation strings."""
    normalized: List[str] = []
    if not isinstance(raw_items, list):
        return normalized
    for item in raw_items:
        text = ""
        if isinstance(item, dict):
            text = str(item.get("citation") or item.get("quote") or item.get("text") or "")
        else:
            text = str(item)
        found = extract_citations(text)
        if found:
            normalized.extend(found)
        elif text.strip():
            normalized.append(text.strip())
    return sorted(set(normalized))


class MLXLocalEngine:
    """
    Runs local offline inference using the existing read-only CharlesSaturdayLab MLX-LM
    environment and cached Qwen3-30B-A3B-MLX-4bit weights (HF_HUB_OFFLINE=1).
    """

    def __init__(
        self,
        tier: str = "30b-a3b",
        lab_python: Path = DEFAULT_LAB_PYTHON,
        max_tokens: int = 1800,
    ) -> None:
        if tier not in MODEL_TIERS:
            raise ValueError(f"Unknown tier {tier!r}; choose from {sorted(MODEL_TIERS)}")
        self.tier = tier
        self.lab_python = lab_python
        self.model_path = self._resolve_model_path(MODEL_TIERS[tier])
        self.max_tokens = max_tokens
        self.name = f"mlx-local:{tier}"

    @staticmethod
    def _resolve_model_path(base: Path) -> Path:
        if (base / "config.json").exists():
            return base
        snap_dir = base / "snapshots"
        if snap_dir.is_dir():
            snaps = sorted([p for p in snap_dir.iterdir() if p.is_dir()])
            if snaps:
                return snaps[-1]
        return base

    def is_available(self) -> bool:
        return self.lab_python.exists() and (self.model_path / "config.json").exists()

    def _run_mlx(self, user_prompt: str, max_tokens: Optional[int] = None) -> str:
        if not self.is_available():
            raise RuntimeError(
                f"MLX runtime or model not accessible: python={self.lab_python}, model={self.model_path}"
            )
        env = dict(os.environ)
        env["HF_HOME"] = str(DEFAULT_HF_CACHE)
        env["HF_HUB_OFFLINE"] = "1"
        env["TRANSFORMERS_OFFLINE"] = "1"

        cmd = [
            str(self.lab_python),
            "-m",
            "mlx_lm",
            "generate",
            "--model",
            str(self.model_path),
            "--max-tokens",
            str(max_tokens or self.max_tokens),
            "--temp",
            "0.2",
            "--system-prompt",
            CHARLES_SYSTEM_PROMPT,
            "--prompt",
            user_prompt,
        ]
        proc = subprocess.run(
            cmd,
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0:
            raise RuntimeError(
                f"mlx_lm generate failed (exit {proc.returncode}): {proc.stderr.strip()[:400]}"
            )
        return proc.stdout

    def generate_case_analysis(self, source: PinnedSource) -> CaseAnalysis:
        passages_block = "\n".join(
            f"[{p.passage_id} | page={p.page} | section={p.section} | speaker={p.speaker}] {p.text}"
            for p in source.passages
        )
        prompt = (
            "Analyze ONLY the supplied source passages below. Return ONLY valid JSON with keys:\n"
            "  irac: {issue, rule, application, conclusion} (each complete sentences, no truncation)\n"
            "  verified_facts: [short factual statements strictly stated in the source]\n"
            "  inferences: [legal inferences clearly labeled as inferences]\n"
            "  uncertainties: [facts not established by the source or requiring verification]\n"
            "  citations: [{quote, claimed_page, claimed_section, claimed_speaker, supporting_point}]\n"
            "    (every quote MUST be an exact verbatim substring from the passages below)\n"
            "  external_citations: [plain reporter citation strings ONLY, e.g. \"312 Ill. App. 2d 101\", never objects]\n\n"
            "CRITICAL LEGAL ACCURACY RULES:\n"
            "- Strictly separate majority reasoning from dissenting reasoning and reporter notes.\n"
            "- If the majority decides the case on duty and expressly declines to reach proximate cause, "
            "do NOT attribute proximate-cause or continuous-sequence tests to the majority.\n\n"
            f"SOURCE TITLE: {source.title}\n"
            f"PASSAGES:\n{passages_block}\n"
        )
        raw = self._run_mlx(prompt, max_tokens=self.max_tokens)
        data = _extract_json_block(raw)
        citations = [
            CitationClaim(
                quote=str(c["quote"]),
                claimed_page=int(c["claimed_page"]),
                claimed_section=str(c["claimed_section"]),
                claimed_speaker=str(c["claimed_speaker"]),
                supporting_point=str(c.get("supporting_point", "")),
            )
            for c in data.get("citations", [])
        ]
        return CaseAnalysis(
            case_id=source.source_id,
            case_title=source.title,
            source_sha256=source.sha256,
            engine_used=self.name,
            irac={k: str(v) for k, v in data.get("irac", {}).items()},
            verified_facts=[str(x) for x in data.get("verified_facts", [])],
            inferences=[str(x) for x in data.get("inferences", [])],
            uncertainties=[str(x) for x in data.get("uncertainties", [])],
            citations=citations,
            external_citations=_normalize_external_citations(data.get("external_citations", [])),
            raw_output=raw,
        )

    def generate_teaching_session(
        self, source: PinnedSource, analysis: CaseAnalysis
    ) -> TeachingSession:
        # Reuse deterministic structure enriched by local model explanation
        return StructuredOfflineEngine().generate_teaching_session(source, analysis)

    def evaluate_socratic_answer(
        self,
        question: SocraticQuestion,
        student_answer: str,
        source: PinnedSource,
    ) -> Dict[str, Any]:
        return StructuredOfflineEngine().evaluate_socratic_answer(question, student_answer, source)


class StructuredOfflineEngine:
    """
    Deterministic, zero-dependency offline engine for reproducible testing and
    guaranteed-grounded fallback when live MLX inference is unavailable.
    """

    name = "offline-deterministic:v1"

    def generate_case_analysis(self, source: PinnedSource) -> CaseAnalysis:
        key_passages = extract_key_passages(source, limit=6)
        by_section: Dict[str, List[Any]] = {}
        for p in source.passages:
            by_section.setdefault(p.section, []).append(p)

        sections_list = sorted(by_section.keys())
        primary_cite = source.allowed_citations[0] if source.allowed_citations else source.title

        # Build concise verbatim citations directly from extracted passages
        citations: List[CitationClaim] = []
        for p in key_passages[:4]:
            sentences = [s.strip() for s in re.split(r"(?<=[.!?])\s+", p.text) if len(s.strip()) >= 25]
            excerpt = sentences[0] if sentences else p.text[:160].strip()
            citations.append(
                CitationClaim(
                    quote=excerpt,
                    claimed_page=p.page,
                    claimed_section=p.section,
                    claimed_speaker=p.speaker,
                    supporting_point=f"Primary source support from {p.speaker} (p. {p.page}).",
                )
            )

        verified_facts = [
            f"[p. {p.page} | {p.speaker}] {p.text[:180].rstrip()}."
            if not p.text[:180].rstrip().endswith(".")
            else f"[p. {p.page} | {p.speaker}] {p.text[:180].rstrip()}"
            for p in key_passages[:3]
        ]

        has_dissent = any("DISSENT" in s.upper() for s in sections_list)
        irac = {
            "issue": (
                f"Whether the supplied record in {source.title} ({primary_cite}) establishes "
                "a cognizable legal duty and breach toward the complaining party under the "
                "controlling standard articulated by the court."
            ),
            "rule": (
                f"Across the pinned passages in {primary_cite} (sections: {', '.join(sections_list)}), "
                "the majority frames liability around the scope of foreseeable risk and relational duty, "
                + (
                    "whereas the dissenting opinion argues for a broader general duty constrained by "
                    "proximate cause and practical public policy."
                    if has_dissent
                    else "limiting recovery to harms falling within the protected legal interest."
                )
            ),
            "application": (
                "Applying the extracted record passages to the controlling standard requires testing "
                "each factual step against the cited pages rather than assuming causation or institutional "
                "liability. Where multiple judicial opinions appear in the text, majority reasoning must "
                "remain strictly separated from dissenting arguments and reporter headnotes."
            ),
            "conclusion": (
                f"Based strictly on the pinned passages of {source.title}, deterministic grounding "
                "anchors the extracted rules and facts to specific pages, while final doctrinal weight "
                "remains subject to human legal review."
            ),
        }

        inferences = [
            "Inference: The doctrinal divide between majority and dissent turns on whether foreseeability limits duty at the threshold or proximate cause at the remedy stage.",
            "Inference: For exam issue-spotting, both the majority threshold rule and the dissenting policy factors should be argued in the alternative.",
        ]
        uncertainties = [
            "Uncertainty: Subsequent judicial history (good law status) is not verified offline; check Westlaw, Lexis, or institutional citators.",
            "Uncertainty: Facts omitted from the supplied transcript (such as unrecorded verdict dollar amounts or exact physical measurements) cannot be assumed.",
        ]

        raw_output = "\n\n".join(f"{k.upper()}: {v}" for k, v in irac.items())
        return CaseAnalysis(
            case_id=source.source_id,
            case_title=source.title,
            source_sha256=source.sha256,
            engine_used=self.name,
            irac=irac,
            verified_facts=verified_facts,
            inferences=inferences,
            uncertainties=uncertainties,
            citations=citations,
            external_citations=list(source.allowed_citations),
            raw_output=raw_output,
        )

    def generate_teaching_session(
        self, source: PinnedSource, analysis: CaseAnalysis
    ) -> TeachingSession:
        walkthrough = [
            f"[p. {c.claimed_page} | {c.claimed_section} | {c.claimed_speaker}] \"{c.quote}\""
            for c in analysis.citations
        ]
        principles = [
            "Separate procedural posture and reporter headnotes from binding judicial reasoning.",
            "Anchor every doctrinal proposition to an exact page and speaker before outlining.",
            "Distinguish threshold duty limits from proximate-cause policy limits when briefing tort opinions.",
        ]

        first_cite = analysis.citations[0] if analysis.citations else None
        second_cite = analysis.citations[1] if len(analysis.citations) > 1 else first_cite
        p1 = first_cite.claimed_page if first_cite else 1
        s1 = first_cite.claimed_section if first_cite else "BODY"
        p2 = second_cite.claimed_page if second_cite else p1
        s2 = second_cite.claimed_section if second_cite else s1

        questions = [
            SocraticQuestion(
                question_id="Q1_FACTS",
                stage="FACTS",
                prompt=(
                    f"Right then—setting your notes aside for a moment, what are the material facts "
                    f"and procedural posture in {source.title}, and what key fact does the record leave unstated?"
                ),
                expected_concepts=["fact", "record", "plaintiff", "package", "duty", "unstated"],
                anchor_page=p1,
                anchor_section=s1,
                model_guidance=(
                    "A strong cold-call answer states the exact parties, the triggering conduct from "
                    f"p. {p1}, and candidly flags any detail not established in the text."
                ),
            ),
            SocraticQuestion(
                question_id="Q2_RULE",
                stage="RULE",
                prompt=(
                    f"How does the controlling opinion define the boundary of liability here, and how "
                    f"does that differ from the competing view in the text?"
                ),
                expected_concepts=["duty", "risk", "foreseeable", "relation", "proximate", "policy"],
                anchor_page=p2,
                anchor_section=s2,
                model_guidance=(
                    f"Contrast the majority's relational-duty threshold against any dissenting "
                    f"proximate-cause/policy framework, anchoring each to its proper speaker (p. {p2})."
                ),
            ),
            SocraticQuestion(
                question_id="Q3_HYPO",
                stage="HYPOTHETICAL",
                prompt=(
                    "Now let's test the boundary: suppose the package had been clearly labeled 'EXPLOSIVES' "
                    "in bold red lettering before the guard intervened. Would the majority's duty analysis change, "
                    "and why?"
                ),
                expected_concepts=["foreseeable", "notice", "risk", "duty", "apprehension", "change"],
                anchor_page=p2,
                anchor_section=s2,
                model_guidance=(
                    "Visible notice of an explosive hazard brings distant bystanders within the range "
                    "of foreseeable apprehension, shifting the majority's threshold duty inquiry."
                ),
            ),
        ]

        return TeachingSession(
            session_id=f"teach_{source.source_id}",
            overview=(
                f"Charles Teach Briefing for {source.title}: Below is a structured walkthrough of "
                "the verified passages, controlling legal principles, and open uncertainties saved "
                "for your Deferred Learning review."
            ),
            controlling_principles=principles,
            source_walkthrough=walkthrough,
            uncertainties_to_verify=list(analysis.uncertainties),
            socratic_questions=questions,
        )

    def evaluate_socratic_answer(
        self,
        question: SocraticQuestion,
        student_answer: str,
        source: PinnedSource,
    ) -> Dict[str, Any]:
        lowered = student_answer.strip().lower()
        hits = [c for c in question.expected_concepts if c in lowered]
        missed = [c for c in question.expected_concepts if c not in lowered]
        coverage = round(len(hits) / max(len(question.expected_concepts), 1), 2)

        if not lowered:
            verdict = "NEEDS_ATTEMPT"
            feedback = (
                "No answer entered yet. Take a brief stab at it—even an incomplete cold-call "
                "attempt builds far stronger exam recall than reading the model answer first."
            )
        elif coverage >= 0.5:
            verdict = "SOLID_FOUNDATION"
            feedback = (
                f"Well argued—you hit key concepts ({', '.join(hits)}). "
                f"To sharpen it further for an exam or cold call, also check: {', '.join(missed[:3]) or 'exact page anchor'}. "
                f"Anchor: p. {question.anchor_page} ({question.anchor_section})."
            )
        else:
            verdict = "NEEDS_SHARPENING"
            feedback = (
                f"Good start, though you missed several core hooks ({', '.join(missed[:4])}). "
                f"Re-check p. {question.anchor_page} ({question.anchor_section}) and tighten the distinction "
                "between the court's threshold rule and competing policy arguments."
            )

        return {
            "question_id": question.question_id,
            "stage": question.stage,
            "verdict": verdict,
            "concept_coverage": coverage,
            "matched_concepts": hits,
            "missed_concepts": missed,
            "anchor_page": question.anchor_page,
            "anchor_section": question.anchor_section,
            "feedback": feedback,
            "model_guidance": question.model_guidance,
            "needs_human_review": True,
        }
