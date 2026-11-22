"""Fail-closed importer and passage extractor for judicial opinions and academic texts."""

from __future__ import annotations

import hashlib
import json
import re
import subprocess
import unicodedata
from pathlib import Path
from typing import Dict, List, Optional

from .models import PinnedSource, SourcePassage

_QUOTE_MAP = str.maketrans(
    {
        "\u2018": "'",
        "\u2019": "'",
        "\u201c": '"',
        "\u201d": '"',
        "\u2013": "-",
        "\u2014": "--",
    }
)

CITATION_RE = re.compile(
    r"\b(?:\d+\s+(?:N\.?\s*Y\.?(?:\s*S\.?|\s*2d|\s*3d)?|U\.?\s*S\.?|"
    r"S\.?\s*Ct\.?|F\.?(?:\s*2d|\s*3d|\s*4th)?|F\.?\s*Supp\.?(?:\s*2d|\s*3d)?|"
    r"F\.?\s*R\.?\s*D\.?|Fed\.?\s*App['’]?x\.?|"
    r"N\.?\s*E\.?(?:\s*2d)?|A\.?\s*L\.?\s*R\.?|App\.?\s*Div\.?|"
    r"Ill\.?(?:\s*App\.?)?(?:\s*2d|\s*3d)?)\s+\d+|"
    r"\d{4}\s+(?:U\.S\.\s+Dist\.\s+LEXIS|WL)\s+\d+)\b"
)

_SECTION_BANNER_RE = re.compile(
    r"^===\s*SECTION:\s*([A-Za-z0-9_]+)\s*\|\s*SPEAKER:\s*([A-Za-z0-9_.\- ]+?)\s*===$"
)
_PAGE_TAG_RE = re.compile(r"\[(?:PDF\s+)?p\.\s*(\d+)\]", re.I)
_MD_REPORTER_PAGE_RE = re.compile(
    r"^##\s+\d+\s+[A-Za-z.]+\s+(\d+)\s*[^\w\n]\s*scan\s+page\s+(\d+)$", re.I
)
_MD_OPINION_HEADING_RE = re.compile(
    r"^###\s+([A-Za-z]+)\s*[^\w\n]\s*(opinion of the court|dissent|concurrence)$", re.I
)
_REPORTER_SUBHEADINGS = {
    "caption and editorial headnotes",
    "reporter's vote summary, procedural history and counsel",
    "vote and reported judgment",
}


def normalize_text(text: str) -> str:
    """Normalize Unicode punctuation and whitespace without altering wording."""
    cleaned = unicodedata.normalize("NFC", text).translate(_QUOTE_MAP)
    return re.sub(r"\s+", " ", cleaned).strip()


def extract_citations(text: str) -> List[str]:
    """Extract legal reporter citations appearing verbatim in text."""
    return sorted({normalize_text(m.group(0)) for m in CITATION_RE.finditer(text)})


def compute_sha256(path: Path) -> str:
    """Return lowercase SHA-256 hex digest of a file's raw bytes."""
    return hashlib.sha256(path.read_bytes()).hexdigest().lower()


_STAR_PAGE_RE = re.compile(r"\[\*{1,3}\d+\]")
_HEADNOTE_BADGE_RE = re.compile(r"\bHN\d+\s*\[[^\]]*\]\s*-?")
_PAGE_OF_RE = re.compile(r"\bPage\s+\d+\s+of\s+\d+\b", re.I)
_OPINION_MARKER_RE = re.compile(
    r"\b(Opinion|Dissent|Concurrence)\s+by:\s*([A-Za-z]+)\b", re.I
)


def clean_legal_pdf_text(text: str) -> str:
    """Deterministically strip LexisNexis/Westlaw formatting noise without altering judicial prose."""
    cleaned = _STAR_PAGE_RE.sub(" ", text)
    cleaned = _HEADNOTE_BADGE_RE.sub(" ", cleaned)
    cleaned = _PAGE_OF_RE.sub(" ", cleaned)
    cleaned = re.sub(r"\bEnd of Document\b", " ", cleaned, flags=re.I)
    cleaned = normalize_text(cleaned)
    # Deduplicate double-embedded PDF text layers (scanned OCR layer + clean digital layer).
    if len(cleaned) > 800:
        half = len(cleaned) // 2
        for offset in (80, 220, 420, 700):
            if offset + 35 >= half:
                break
            probe = cleaned[offset : offset + 35]
            search_start = max(int(len(cleaned) * 0.42), offset + 60)
            hit = cleaned.find(probe, search_start)
            if hit != -1:
                split_at = max(0, hit - offset)
                if int(len(cleaned) * 0.38) <= split_at <= int(len(cleaned) * 0.62):
                    first_layer = cleaned[:split_at].strip()
                    second_layer = cleaned[split_at:].strip()
                    cleaned = second_layer if len(second_layer) >= int(len(first_layer) * 0.75) else first_layer
                    break
    return cleaned


def _extract_pdf_passages(
    path: Path,
    start_page: Optional[int] = None,
    end_page: Optional[int] = None,
) -> tuple[List[SourcePassage], str]:
    """Extract, deterministically clean, and split page-anchored text from a PDF using macOS PDFKit."""
    helper = Path(__file__).resolve().parent / "pdf_extract.swift"
    if not helper.exists():
        raise RuntimeError(f"PDF extractor script not found: {helper}")
    cmd = ["/usr/bin/swift", str(helper), str(path)]
    if start_page is not None:
        cmd.append(str(start_page))
        if end_page is not None:
            cmd.append(str(end_page))
    elif end_page is not None:
        cmd.extend(["1", str(end_page)])

    proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
    if proc.returncode != 0:
        raise ValueError(
            f"PDF extraction failed (exit {proc.returncode}): {proc.stderr.strip()[:300]}"
        )
    payload = json.loads(proc.stdout)
    pages_data = payload.get("pages", [])
    unreadable = payload.get("unreadable_pages", [])
    if not pages_data:
        raise ValueError(
            "This PDF has no selectable text in the requested page range. "
            "A searchable/OCR'd PDF is required (failing closed)."
        )

    cleaned_pages: List[tuple[int, str]] = []
    for item in pages_data:
        pg = int(item["page"])
        cleaned = clean_legal_pdf_text(str(item["text"]))
        if cleaned:
            cleaned_pages.append((pg, cleaned))

    # If the PDF contains an explicit judicial "Opinion by:" header, skip pre-opinion
    # LexisNexis editorial summaries, headnotes, and counsel string-cites.
    has_opinion_header = any(
        re.search(r"\bOpinion\s+by:\s*[A-Za-z]+\b", txt, re.I)
        for _, txt in cleaned_pages
    )

    passages: List[SourcePassage] = []
    chunks: List[str] = []
    if unreadable:
        chunks.append(
            f"NO SELECTABLE TEXT in PDF pages {', '.join(str(p) for p in unreadable)}. "
            "Treat source as partial."
        )

    current_section = "REPORTER" if has_opinion_header else "PDF_PAGE"
    current_speaker = "Reporter" if has_opinion_header else "Document"
    in_judicial_opinion = not has_opinion_header
    seg_idx = 0

    for pg, txt in cleaned_pages:
        matches = list(_OPINION_MARKER_RE.finditer(txt))
        if not matches:
            if in_judicial_opinion:
                seg_idx += 1
                passages.append(
                    SourcePassage(
                        passage_id=f"PDF-p{pg}-s{seg_idx}",
                        page=pg,
                        section=current_section,
                        speaker=current_speaker,
                        text=txt,
                        subsection=f"PDF page {pg}",
                    )
                )
                chunks.append(f"[PDF p. {pg} | {current_section} | {current_speaker}]\n{txt}")
            continue

        # Split mid-page at Opinion by / Dissent by / Concurrence by boundaries
        cursor = 0
        for m in matches:
            before = txt[cursor : m.start()].strip()
            if before and in_judicial_opinion:
                seg_idx += 1
                passages.append(
                    SourcePassage(
                        passage_id=f"PDF-p{pg}-s{seg_idx}",
                        page=pg,
                        section=current_section,
                        speaker=current_speaker,
                        text=before,
                        subsection=f"PDF page {pg}",
                    )
                )
                chunks.append(f"[PDF p. {pg} | {current_section} | {current_speaker}]\n{before}")

            role = m.group(1).lower()
            judge = m.group(2).title()
            prefix = "MAJORITY" if role == "opinion" else role.upper()
            current_section = f"{prefix}_{judge.upper()}"
            current_speaker = judge
            in_judicial_opinion = True
            cursor = m.start()

        tail = txt[cursor:].strip()
        if tail and in_judicial_opinion:
            seg_idx += 1
            passages.append(
                SourcePassage(
                    passage_id=f"PDF-p{pg}-s{seg_idx}",
                    page=pg,
                    section=current_section,
                    speaker=current_speaker,
                    text=tail,
                    subsection=f"PDF page {pg}",
                )
            )
            chunks.append(f"[PDF p. {pg} | {current_section} | {current_speaker}]\n{tail}")

    return passages, "\n\n".join(chunks)


def import_source_file(
    path: Path,
    expected_sha256: Optional[str] = None,
    title: Optional[str] = None,
    start_page: Optional[int] = None,
    end_page: Optional[int] = None,
) -> PinnedSource:
    """Import a PDF, judicial opinion transcript, or academic text; fail closed on missing/tampered input."""
    if not path.exists() or not path.is_file():
        raise FileNotFoundError(f"Source file not found: {path}")

    raw_bytes = path.read_bytes()
    if not raw_bytes.strip():
        raise ValueError(f"Source file is empty: {path}")

    actual_sha = hashlib.sha256(raw_bytes).hexdigest().lower()
    if expected_sha256 is not None and actual_sha != expected_sha256.strip().lower():
        raise ValueError(
            f"SOURCE_SHA256_MISMATCH: expected {expected_sha256.strip().lower()}, got {actual_sha}"
        )

    if path.suffix.lower() == ".pdf":
        passages, raw_text = _extract_pdf_passages(path, start_page=start_page, end_page=end_page)
    else:
        raw_text = raw_bytes.decode("utf-8-sig")
        passages = parse_passages(raw_text)

    if not passages:
        raise ValueError("No readable passages could be extracted from the supplied source.")

    resolved_title = title or path.name
    allowed_cites = sorted(set(extract_citations(raw_text)) | set(extract_citations(resolved_title)))

    return PinnedSource(
        source_id=path.stem,
        title=resolved_title,
        source_path=str(path.resolve()),
        sha256=actual_sha,
        passages=passages,
        allowed_citations=allowed_cites,
        raw_text=raw_text,
    )


def parse_passages(raw_text: str) -> List[SourcePassage]:
    """Parse reviewed reporter Markdown, structured [p. N] text, or plain academic text."""
    if any(_MD_REPORTER_PAGE_RE.fullmatch(line.strip()) for line in raw_text.splitlines()):
        return _parse_reporter_markdown(raw_text)
    if _SECTION_BANNER_RE.search(raw_text) or _PAGE_TAG_RE.search(raw_text):
        return _parse_tagged_transcript(raw_text)
    return _parse_plain_academic_text(raw_text)


def _parse_reporter_markdown(raw_text: str) -> List[SourcePassage]:
    passages: List[SourcePassage] = []
    current_page: Optional[int] = None
    current_section: Optional[str] = None
    current_speaker: Optional[str] = None
    current_sub = ""
    idx = 0

    for block in re.split(r"(?:\r?\n){2,}", raw_text):
        p = block.strip()
        if not p:
            continue
        m_page = _MD_REPORTER_PAGE_RE.fullmatch(p)
        if m_page:
            current_page = int(m_page.group(1))
            current_section = None
            current_speaker = None
            current_sub = ""
            continue
        m_op = _MD_OPINION_HEADING_RE.fullmatch(p)
        if m_op:
            judge = m_op.group(1).title()
            role = m_op.group(2).lower()
            prefix = "MAJORITY" if "opinion" in role else role.upper()
            current_section = f"{prefix}_{judge.upper()}"
            current_speaker = judge
            current_sub = f"{judge} ({role})"
            continue
        if p.startswith("### "):
            norm_h = normalize_text(p[4:]).lower()
            if norm_h in _REPORTER_SUBHEADINGS:
                current_section = "REPORTER"
                current_speaker = "Reporter"
                current_sub = normalize_text(p[4:])
                continue
        if current_page is not None and current_section and current_speaker:
            idx += 1
            passages.append(
                SourcePassage(
                    passage_id=f"P{idx:03d}-p{current_page}",
                    page=current_page,
                    section=current_section,
                    speaker=current_speaker,
                    text=normalize_text(p),
                    subsection=current_sub,
                )
            )
    return passages


def _parse_tagged_transcript(raw_text: str) -> List[SourcePassage]:
    passages: List[SourcePassage] = []
    section = "BODY"
    speaker = "Court"
    page = 1
    buf: List[str] = []
    idx = 0

    def flush() -> None:
        nonlocal buf, idx
        joined = normalize_text(" ".join(buf))
        if joined:
            idx += 1
            passages.append(
                SourcePassage(
                    passage_id=f"P{idx:03d}-p{page}",
                    page=page,
                    section=section,
                    speaker=speaker,
                    text=joined,
                )
            )
        buf = []

    for line in raw_text.splitlines():
        stripped = line.strip()
        if not stripped:
            continue
        m_sec = _SECTION_BANNER_RE.match(stripped)
        if m_sec:
            flush()
            section = m_sec.group(1).strip()
            speaker = m_sec.group(2).strip()
            continue
        parts = _PAGE_TAG_RE.split(stripped)
        if len(parts) == 1:
            buf.append(stripped)
        else:
            if parts[0].strip():
                buf.append(parts[0].strip())
            for i in range(1, len(parts), 2):
                flush()
                page = int(parts[i])
                following = parts[i + 1].strip() if i + 1 < len(parts) else ""
                if following:
                    buf.append(following)
    flush()
    return passages


def _parse_plain_academic_text(raw_text: str) -> List[SourcePassage]:
    passages: List[SourcePassage] = []
    for i, block in enumerate(re.split(r"(?:\r?\n){2,}", raw_text), start=1):
        cleaned = normalize_text(block)
        if cleaned:
            passages.append(
                SourcePassage(
                    passage_id=f"P{i:03d}-p1",
                    page=1,
                    section="ACADEMIC_TEXT",
                    speaker="Author",
                    text=cleaned,
                )
            )
    return passages


def extract_key_passages(source: PinnedSource, limit: int = 8) -> List[SourcePassage]:
    """Deterministically select representative passages across all sections/speakers."""
    selected: List[SourcePassage] = []
    seen_ids = set()
    by_section: Dict[str, List[SourcePassage]] = {}
    for p in source.passages:
        by_section.setdefault(p.section, []).append(p)

    depth = 0
    while len(selected) < limit:
        added_this_round = False
        for sec_passages in by_section.values():
            if depth < len(sec_passages):
                cand = sec_passages[depth]
                if cand.passage_id not in seen_ids:
                    selected.append(cand)
                    seen_ids.add(cand.passage_id)
                    added_this_round = True
                    if len(selected) >= limit:
                        break
        if not added_this_round:
            break
        depth += 1
    return selected
