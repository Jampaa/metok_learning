"""The scan pipeline (spec §8.1), with every outside service injected.

    photo -> Gemini (English name, confidence, kid_safe ONLY)
          -> vocab catalog (a word we already know, or one of our 2,000)
          -> Monlam dictionary (authoritative Tibetan, verified)
          -> Monlam LLM, Melong (last resort; shown, flagged for review)

The sound isn't made here: that takes Monlam about 2 s, so the app shows
the word first and then asks `get_word_audio` (D85).

Gemini is never asked for Tibetan (DECISIONS.md D2). Tibetan comes only
from Monlam: its dictionary (verified) or Melong (needsReview), which
the owner chose to show children (D74, revising D36).
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Callable, Protocol

MIN_CONFIDENCE = 0.6


@dataclass(frozen=True)
class Vision:
    english: str
    category: str
    confidence: float
    kid_safe: bool


class Deps(Protocol):
    def vision(self, image: bytes) -> Vision: ...
    def get_vocab(self, word_id: str) -> dict | None: ...
    def catalog(self, word_id: str) -> dict | None: ...
    def save_vocab(self, word_id: str, doc: dict) -> None: ...
    def dictionary(self, english: str, category: str) -> str | None: ...
    def llm_translate(self, english: str, category: str) -> str | None: ...


def normalize_key(english: str) -> str:
    """'Teddy  Bear' -> 'teddy-bear'. Safe as a Firestore doc id."""
    key = re.sub(r"[^a-z0-9]+", "-", english.strip().lower()).strip("-")
    return key[:60] or "thing"


def is_verified(doc: dict) -> bool:
    # Spec §7 calls the flag `reviewed`; this project uses `verified` (D3).
    return bool(doc.get("verified") or doc.get("reviewed"))


MONLAM_SOURCES = {"monlam_dictionary", "monlam_llm", "owner", "alphabet", "seed"}


def can_show(doc: dict) -> bool:
    """Whether a child may see this word's Tibetan (D74): it came from
    Monlam (dictionary or Melong), the owner, or the alphabet, or a person
    verified it. Never anything Gemini said."""
    if not (doc.get("tibetan") or "").strip():
        return False
    return is_verified(doc) or doc.get("source") in MONLAM_SOURCES


def public_word(word_id: str, doc: dict, audio_url: str | None) -> dict:
    """What the app receives. Tibetan from anywhere but Monlam, the owner
    or the alphabet is withheld here, on the server. `verified` tells the
    app it may show the Tibetan; `needsReview` marks a Melong word."""
    verified = can_show(doc)
    return {
        "id": word_id,
        "english": doc.get("english", word_id),
        "tibetan": doc.get("tibetan", "") if verified else "",
        "phonetic": doc.get("phonetic", "") if verified else "",
        "verified": verified,
        "audioUrl": audio_url if verified else None,
        "category": doc.get("category", "other"),
        "needsReview": verified and not is_verified(doc),
    }


def identify(image: bytes, deps: Deps, *, now: Callable[[], object],
             min_confidence: float = MIN_CONFIDENCE) -> dict:
    v = deps.vision(image)
    if not v.kid_safe:
        return {"status": "retry", "reason": "not_kid_safe"}
    if v.confidence < min_confidence or not v.english.strip():
        return {"status": "retry", "reason": "low_confidence"}

    word_id = normalize_key(v.english)
    doc = known_word(word_id, deps)
    if doc is None or not can_show(doc):
        # New, or saved without Tibetan while Monlam was down: ask again.
        doc = _look_up(word_id, v.english, v.category, doc, deps, now=now)

    return {"status": "found", "word": public_word(word_id, doc, doc.get("audioUrl"))}


class UnknownWord(LookupError):
    """Not a word anyone has scanned, nor one of our 2,000."""


def known_word(word_id: str, deps: Deps) -> dict | None:
    """The word's `vocab` doc, or the catalog's own entry (saved to `vocab`
    on first use) when Firestore has no Tibetan for it."""
    doc = deps.get_vocab(word_id)
    if doc and can_show(doc):
        return doc
    ours = deps.catalog(word_id)
    if ours is None:
        return doc
    merged = {**(doc or {}), **ours}
    deps.save_vocab(word_id, merged)
    return merged


def ensure_word(word_id: str, deps: Deps, *, now: Callable[[], object]) -> dict:
    """The doc for a word the app opened, looked up in Monlam (dictionary,
    then Melong) if it has no Tibetan yet (D74).

    Takes only an id. The word must already exist, from a scan or the
    catalog, and its English comes from there: `vocab` is shared by every
    child, so nothing a client sends may end up in it (D81)."""
    doc = known_word(word_id, deps)
    if doc is None:
        raise UnknownWord(word_id)
    if can_show(doc):
        return doc
    english = doc.get("english") or word_id.replace("-", " ")
    return _look_up(word_id, english, doc.get("category") or "other", doc, deps, now=now)


def _look_up(word_id: str, english: str, category: str, doc: dict | None, deps: Deps, *,
             now: Callable[[], object]) -> dict:
    fresh = build_entry(Vision(english, category, 1.0, True), deps, now=now)
    if not fresh["tibetan"] and doc is not None:
        return doc
    merged = {**(doc or {}), **fresh}
    deps.save_vocab(word_id, merged)
    return merged


def build_entry(v: Vision, deps: Deps, *, now: Callable[[], object]) -> dict:
    """A new `vocab` doc for a word nobody has scanned before."""
    english = v.english.strip().lower()
    tibetan, source = None, None
    try:
        tibetan = deps.dictionary(english, v.category)
        source = "monlam_dictionary" if tibetan else None
    except Exception:  # noqa: BLE001 - dictionary down: fall through to the LLM
        tibetan = None
    if not tibetan:
        try:
            tibetan = deps.llm_translate(english, v.category)
            source = "monlam_llm" if tibetan else None
        except Exception:  # noqa: BLE001
            tibetan = None
    return {
        "english": english,
        "tibetan": tibetan or "",
        "phonetic": "",
        # Monlam's dictionary is the authoritative source (docs/architecture.md).
        # A Melong translation is shown too (D74) but flagged for the owner.
        "verified": source == "monlam_dictionary",
        "needsReview": source != "monlam_dictionary",
        "source": source or "none",
        "category": v.category,
        "createdAt": now(),
    }
