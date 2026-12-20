"""The common-word catalog the functions ship with (DECISIONS.md D69, D81).

`data/vocab_translations.json` holds 2,000 words translated by Monlam ahead
of time. The app bundles the same words (`catalog.json`), so a Gallery word
always gets the Tibetan and the sound the child sees on screen, whether or
not the catalog was uploaded to Firestore, and without calling Monlam.
"""

from __future__ import annotations

import json
from functools import lru_cache
from pathlib import Path

RESULTS = Path(__file__).resolve().parent / "data" / "vocab_translations.json"

# Methods that need a person to look at them.
REVIEW = {"monlam_llm", "dictionary_first", "dictionary_unpicked", "llm_pending", "none", "error",
          "melong_corrected"}

# A dictionary word with one meaning, or the meaning Melong picked from the
# dictionary's own (D36).
VERIFIED = {"dictionary", "dictionary_picked"}


def is_verified(r: dict) -> bool:
    return r.get("source") == "monlam_dictionary" and r.get("method") in VERIFIED and bool(r.get("tibetan"))


def vocab_doc(r: dict) -> dict:
    """The Firestore `vocab` doc for a translated word."""
    return {
        "english": r["english"].lower(),
        "tibetan": r["tibetan"],
        "phonetic": "",
        "category": r["category"],
        "source": r["source"],
        "verified": is_verified(r),
        "needsReview": r["method"] in REVIEW,
        "previousTibetan": r.get("previous_tibetan", ""),
        "dictionaryCandidates": r.get("candidates", []),
        "translatedBy": r["method"],
    }


@lru_cache(maxsize=1)
def _results() -> dict[str, dict]:
    return json.loads(RESULTS.read_text(encoding="utf-8")) if RESULTS.exists() else {}


def entry(word_id: str) -> dict | None:
    """The catalog's `vocab` doc for `word_id`, or None if it isn't one of
    our words or has no Tibetan."""
    r = _results().get(word_id)
    return vocab_doc(r) if r and r.get("tibetan") else None
