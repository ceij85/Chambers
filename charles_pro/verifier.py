"""Fail-closed deterministic citation and structure verifier for Charles Pro."""

from __future__ import annotations

import re
from typing import Any, Dict, List, Optional

from .importer import extract_citations, normalize_text
from .models import CaseAnalysis, PinnedSource, VerificationReport

REQUIRED_IRAC_KEYS = ("issue", "rule", "application", "conclusion")


def _canon_cite(cite: str) -> str:
    return re.sub(r"\s+", "", normalize_text(cite).lower())


def build_escalation_recommendation(
    overall_status: str,
    checks: List[Dict[str, Any]],
    engine_used: str,
) -> Dict[str, Any]:
    """Deterministically recommend Charles Pro (30B-A3B) proofreading only when verification finds unverified/failed items on a lighter engine."""
    failed_items = [
        f"{chk['check']}: {'; '.join(chk.get('findings', []))}"
        for chk in checks
        if not chk.get("passed", False)
    ]
    if overall_status.startswith("PASS") or not failed_items:
        return {
            "recommended": False,
            "target_engine": None,
            "reasons": [],
            "message": "All deterministic checks passed; no Charles Pro proofreading escalation needed.",
        }

    is_already_pro = "30b-a3b" in (engine_used or "").lower()
    if is_already_pro:
        return {
            "recommended": False,
            "target_engine": "human_review",
            "reasons": failed_items,
            "message": (
                "Already running on Charles Pro (30b-a3b). Review the flagged unverified items "
                "directly against the pinned source pages rather than escalating to another model."
            ),
        }

    return {
        "recommended": True,
        "target_engine": "mlx-local:30b-a3b",
        "reasons": failed_items,
        "message": (
            f"Unverified or failed items detected on {engine_used}. "
            "Recommend queueing this session for Charles Pro (30b-a3b) on your MacBook Pro to proofread and re-verify."
        ),
    }


def verify_analysis(
    analysis: CaseAnalysis,
    pinned_source: Optional[PinnedSource],
) -> VerificationReport:
    """
    Deterministically verify an analysis against a pinned source.
    Fails closed (UNVERIFIED) when the source is missing or SHA-256 mismatches.
    Never claims substantive legal accuracy is proven; always emits NEEDS_REVIEW items.
    """
    if pinned_source is None or not pinned_source.passages:
        return VerificationReport(
            overall_status="UNVERIFIED",
            source_pinned=False,
            citations_verified_count=0,
            citations_total_count=len(analysis.citations),
            checks=[
                {
                    "check": "source_pinning",
                    "passed": False,
                    "status": "UNVERIFIED",
                    "findings": ["FAIL_CLOSED: Pinned source is missing or empty."],
                }
            ],
            citation_results=[
                {
                    "index": idx,
                    "quote": c.quote,
                    "status": "UNVERIFIED",
                    "reason": "Missing pinned source.",
                }
                for idx, c in enumerate(analysis.citations, start=1)
            ],
            human_review_queue=[],
        )

    if analysis.source_sha256 != pinned_source.sha256:
        return VerificationReport(
            overall_status="UNVERIFIED",
            source_pinned=False,
            citations_verified_count=0,
            citations_total_count=len(analysis.citations),
            checks=[
                {
                    "check": "source_sha256_match",
                    "passed": False,
                    "status": "UNVERIFIED",
                    "findings": [
                        f"FAIL_CLOSED: Analysis SHA-256 ({analysis.source_sha256}) "
                        f"does not match pinned source ({pinned_source.sha256})."
                    ],
                }
            ],
            citation_results=[],
            human_review_queue=[],
        )

    checks: List[Dict[str, Any]] = [
        {
            "check": "source_pinning",
            "passed": True,
            "status": "PASS",
            "findings": [
                f"Pinned {pinned_source.title} (sha256={pinned_source.sha256[:12]}..., "
                f"passages={len(pinned_source.passages)})."
            ],
        }
    ]

    # 1. Structure, epistemic separation, and truncation check
    struct_findings: List[str] = []
    for key in REQUIRED_IRAC_KEYS:
        val = (analysis.irac.get(key) or "").strip()
        if len(val) < 20:
            struct_findings.append(f"MISSING_OR_SHORT_SECTION: '{key}' has fewer than 20 characters.")
        elif val.endswith("...") or val.endswith("\u2026") or val[-1] not in ".!?\"')":
            struct_findings.append(f"TRUNCATED_SECTION: '{key}' appears cut off mid-sentence.")
    if not analysis.verified_facts:
        struct_findings.append("MISSING_VERIFIED_FACTS: Analysis must list source-grounded facts.")
    if not analysis.uncertainties:
        struct_findings.append("MISSING_UNCERTAINTIES: Analysis must state record limits or uncertainties.")
    checks.append(
        {
            "check": "irac_structure_and_truncation",
            "passed": not struct_findings,
            "status": "PASS" if not struct_findings else "FAIL",
            "findings": struct_findings,
        }
    )

    # 2. Fail-closed citation, page, section, and speaker verification
    cite_findings: List[str] = []
    cite_results: List[Dict[str, Any]] = []
    verified_count = 0

    if not analysis.citations:
        cite_findings.append("NO_CITATIONS: Zero citations supplied; cannot verify grounding.")
    for idx, claim in enumerate(analysis.citations, start=1):
        norm_q = normalize_text(claim.quote)
        matched = [p for p in pinned_source.passages if norm_q and norm_q in normalize_text(p.text)]
        if not matched:
            cite_results.append(
                {
                    "index": idx,
                    "quote": claim.quote,
                    "claimed_page": claim.claimed_page,
                    "claimed_section": claim.claimed_section,
                    "claimed_speaker": claim.claimed_speaker,
                    "status": "UNVERIFIED",
                    "reason": "Quote not found verbatim in pinned source.",
                }
            )
            cite_findings.append(f"CITATION_{idx}_NOT_FOUND: {claim.quote[:60]!r}")
            continue

        exact_hit = any(
            p.page == claim.claimed_page
            and p.section.upper() == claim.claimed_section.upper()
            and p.speaker.lower() == claim.claimed_speaker.lower()
            for p in matched
        )
        matched_pages = sorted({p.page for p in matched})
        matched_sections = sorted({p.section for p in matched})
        matched_speakers = sorted({p.speaker for p in matched})

        if exact_hit:
            verified_count += 1
            cite_results.append(
                {
                    "index": idx,
                    "quote": claim.quote,
                    "claimed_page": claim.claimed_page,
                    "claimed_section": claim.claimed_section,
                    "claimed_speaker": claim.claimed_speaker,
                    "matched_pages": matched_pages,
                    "matched_sections": matched_sections,
                    "matched_speakers": matched_speakers,
                    "status": "VERIFIED",
                    "reason": "Exact quote, page, section, and speaker verified.",
                }
            )
        else:
            reason_parts = []
            if claim.claimed_page not in matched_pages:
                reason_parts.append(f"page {claim.claimed_page} != {matched_pages}")
            if claim.claimed_section.upper() not in {s.upper() for s in matched_sections}:
                reason_parts.append(f"section {claim.claimed_section} != {matched_sections}")
            if claim.claimed_speaker.lower() not in {s.lower() for s in matched_speakers}:
                reason_parts.append(f"speaker {claim.claimed_speaker} != {matched_speakers}")
            reason = "ATTRIBUTION_MISMATCH: " + "; ".join(reason_parts)
            cite_results.append(
                {
                    "index": idx,
                    "quote": claim.quote,
                    "claimed_page": claim.claimed_page,
                    "claimed_section": claim.claimed_section,
                    "claimed_speaker": claim.claimed_speaker,
                    "matched_pages": matched_pages,
                    "matched_sections": matched_sections,
                    "matched_speakers": matched_speakers,
                    "status": "UNVERIFIED",
                    "reason": reason,
                }
            )
            cite_findings.append(f"CITATION_{idx}_{reason}")

    checks.append(
        {
            "check": "citation_page_section_speaker_gate",
            "passed": not cite_findings and verified_count == len(analysis.citations) and verified_count > 0,
            "status": "PASS" if (not cite_findings and verified_count > 0) else "UNVERIFIED",
            "findings": cite_findings,
        }
    )

    # 3. External / invented citation check
    ext_findings: List[str] = []
    allowed_canon = {_canon_cite(c) for c in pinned_source.allowed_citations}
    raw_norm_lower = normalize_text(pinned_source.raw_text).lower()
    title_norm_lower = normalize_text(pinned_source.title).lower()
    for cite in analysis.external_citations:
        cite_norm = normalize_text(cite).lower()
        in_allowed = _canon_cite(cite) in allowed_canon
        in_source_text = bool(cite_norm) and (cite_norm in raw_norm_lower or cite_norm in title_norm_lower)
        if not in_allowed and not in_source_text:
            ext_findings.append(f"INVENTED_EXTERNAL_CITATION: {cite!r} not in pinned source.")
    prose_blob = " ".join(analysis.irac.values())
    for found in extract_citations(prose_blob):
        found_norm = normalize_text(found).lower()
        if _canon_cite(found) not in allowed_canon and found_norm not in raw_norm_lower and found_norm not in title_norm_lower:
            ext_findings.append(f"INVENTED_PROSE_CITATION: {found!r} not in pinned source.")
    checks.append(
        {
            "check": "no_invented_citations",
            "passed": not ext_findings,
            "status": "PASS" if not ext_findings else "FAIL",
            "findings": ext_findings,
        }
    )

    # 3b. Majority/Dissent opinion-role separation check (multi-opinion sources)
    role_findings: List[str] = []
    majority_text = " ".join(
        p.text.lower() for p in pinned_source.passages if p.section.upper().startswith("MAJORITY")
    )
    dissent_text = " ".join(
        p.text.lower() for p in pinned_source.passages if p.section.upper().startswith("DISSENT")
    )
    if majority_text and dissent_text:
        majority_declines_causation = (
            "need not decide" in majority_text
            or "foreign to the case" in majority_text
            or "without deciding" in majority_text
        )
        dissent_uses_proximate = "proximate cause" in dissent_text
        if majority_declines_causation and dissent_uses_proximate:
            combined_claims = " ".join(
                list(analysis.irac.values()) + list(analysis.inferences)
            ).lower()
            conflation_patterns = [
                r"the\s+majority\s+(?:inferred|held|concluded|ruled)\s+that\s+proximate\s+cause",
                r"majority\s+(?:relied\s+on|applied|decided\s+the\s+case\s+on)\s+proximate\s+cause",
            ]
            for pat in conflation_patterns:
                if re.search(pat, combined_claims):
                    role_findings.append(
                        "OPINION_ROLE_CONFLATION: Analysis attributes proximate-cause reasoning "
                        "to the majority, even though the pinned majority opinion expressly "
                        "declined to decide causation and proximate cause appears in the dissent."
                    )
                    break
    checks.append(
        {
            "check": "opinion_role_separation",
            "passed": not role_findings,
            "status": "PASS" if not role_findings else "FAIL",
            "findings": role_findings,
        }
    )

    # 4. Human-review queue (substantive legal reasoning always requires human judgment)
    human_review_queue = [
        {
            "review_id": "NEEDS_REVIEW_01",
            "area": "Substantive Legal Reasoning & Causation/Duty Boundaries",
            "prompt": (
                "Deterministic verification confirmed quote text, page, section, and speaker only. "
                "Verify that the Rule and Application accurately distinguish majority holding, "
                "dissenting reasoning, and institutional liability limits."
            ),
        },
        {
            "review_id": "NEEDS_REVIEW_02",
            "area": "Inferences vs. Verified Record Facts",
            "prompt": (
                "Review the listed inferences and uncertainties to ensure no unstated facts "
                "(such as unrecorded damages or exact distances) were assumed."
            ),
        },
        {
            "review_id": "NEEDS_REVIEW_03",
            "area": "Subsequent History & Good Law",
            "prompt": (
                "Local offline verification does not run Shepard's or KeyCite. Confirm current "
                "validity in Westlaw, Lexis, or institutional research tools before relying on precedent."
            ),
        },
    ]

    all_passed = all(c["passed"] for c in checks)
    any_unverified = any(c["status"] == "UNVERIFIED" for c in checks) or any(
        r["status"] == "UNVERIFIED" for r in cite_results
    )
    if all_passed:
        overall = "PASS_DETERMINISTIC_PENDING_HUMAN_REVIEW"
    elif any_unverified:
        overall = "FAIL_WITH_UNVERIFIED_CLAIMS"
    else:
        overall = "FAIL"

    escalation = build_escalation_recommendation(overall, checks, analysis.engine_used)
    return VerificationReport(
        overall_status=overall,
        source_pinned=True,
        citations_verified_count=verified_count,
        citations_total_count=len(analysis.citations),
        checks=checks,
        citation_results=cite_results,
        human_review_queue=human_review_queue,
        escalation_recommendation=escalation,
    )
