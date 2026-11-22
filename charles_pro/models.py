"""Core data models for Charles Pro (Do -> Teach -> Challenge + Deferred Learning)."""

from __future__ import annotations

import dataclasses
from enum import Enum
from typing import Any, Dict, List


class CoursePolicyMode(str, Enum):
    """Syllabus-governed academic integrity policy for a course or assignment."""

    STUDY_ONLY = "STUDY_ONLY"
    PERMITTED_WITH_DISCLOSURE = "PERMITTED_WITH_DISCLOSURE"
    STRICT_NO_AI = "STRICT_NO_AI"


@dataclasses.dataclass(frozen=True)
class SourcePassage:
    """A single page- and speaker-anchored passage extracted from a supplied source."""

    passage_id: str
    page: int
    section: str
    speaker: str
    text: str
    subsection: str = ""


@dataclasses.dataclass
class PinnedSource:
    """An immutable, hash-pinned academic text or judicial opinion."""

    source_id: str
    title: str
    source_path: str
    sha256: str
    passages: List[SourcePassage]
    allowed_citations: List[str]
    raw_text: str


@dataclasses.dataclass(frozen=True)
class CitationClaim:
    """A verbatim quotation anchored to a claimed page, section, and speaker."""

    quote: str
    claimed_page: int
    claimed_section: str
    claimed_speaker: str
    supporting_point: str = ""


@dataclasses.dataclass
class CaseAnalysis:
    """Structured case analysis separating verified facts, inferences, and uncertainties."""

    case_id: str
    case_title: str
    source_sha256: str
    engine_used: str
    irac: Dict[str, str]
    verified_facts: List[str]
    inferences: List[str]
    uncertainties: List[str]
    citations: List[CitationClaim]
    external_citations: List[str]
    raw_output: str


@dataclasses.dataclass
class VerificationReport:
    """Fail-closed deterministic verification report plus human-review queue."""

    overall_status: str
    source_pinned: bool
    citations_verified_count: int
    citations_total_count: int
    checks: List[Dict[str, Any]]
    citation_results: List[Dict[str, Any]]
    human_review_queue: List[Dict[str, Any]]
    escalation_recommendation: Dict[str, Any] = dataclasses.field(default_factory=dict)


@dataclasses.dataclass
class SocraticQuestion:
    """A single Socratic question or hypothetical anchored to a source passage."""

    question_id: str
    stage: str
    prompt: str
    expected_concepts: List[str]
    anchor_page: int
    anchor_section: str
    model_guidance: str


@dataclasses.dataclass
class TeachingSession:
    """Structured Teach artifact generated from a completed, verified analysis."""

    session_id: str
    overview: str
    controlling_principles: List[str]
    source_walkthrough: List[str]
    uncertainties_to_verify: List[str]
    socratic_questions: List[SocraticQuestion]


@dataclasses.dataclass
class DeferredLearningRecord:
    """Saved bundle linking DO output, verification status, TEACH notes, and CHALLENGE drills."""

    record_id: str
    created_at: str
    course_name: str
    policy_mode: str
    source_title: str
    source_sha256: str
    analysis: Dict[str, Any]
    verification: Dict[str, Any]
    teaching_session: Dict[str, Any]
    review_completed: bool = False
    socratic_history: List[Dict[str, Any]] = dataclasses.field(default_factory=list)
    student_notes: str = ""
