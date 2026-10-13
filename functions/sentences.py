"""Example sentences for word activities (DECISIONS.md D64).

Rules, kept free of Firebase so they can be tested:
  - A sentence reaches a child only once a person has approved it
    (`approved: true`). Its Tibetan comes from the owner or a fluent
    speaker, never from a model.
  - Its audio comes only from Monlam TTS: no stub or other voice is ever
    stored for a sentence (D66).
"""

from __future__ import annotations

from typing import Callable


class NotFound(Exception):
    pass


class NotApproved(Exception):
    pass


class NoVoice(Exception):
    """Monlam isn't available (no key, quota out, service down)."""


def is_approved(doc: dict | None) -> bool:
    return bool(doc and doc.get("approved") is True and (doc.get("tibetan") or "").strip())


def audio_url(doc: dict | None, make_audio: Callable[[str], str], *, has_voice: bool) -> str:
    """The sentence's Monlam audio URL, generating it once. `make_audio`
    takes the Tibetan and returns the stored file's URL."""
    if doc is None:
        raise NotFound()
    if doc.get("audioUrl"):
        return doc["audioUrl"]
    if not is_approved(doc):
        raise NotApproved()
    if not has_voice:
        raise NoVoice()
    try:
        return make_audio(doc["tibetan"])
    except Exception as exc:  # noqa: BLE001 - e.g. quota expired; try again later
        raise NoVoice() from exc


def word_form(sentence: dict, vocab: dict[str, dict]) -> str:
    """The word as written in the sentence: its own `word`, or the word's
    catalog Tibetan."""
    return (sentence.get("word") or vocab.get(sentence.get("wordId", ""), {}).get("tibetan") or "").strip()


def validate(sentences: list[dict], vocab: dict[str, dict]) -> list[str]:
    """Problems with the seed file, one line each (empty means fine)."""
    problems = []
    seen = set()
    for s in sentences:
        sid = s.get("id", "")
        if not sid or sid in seen:
            problems.append(f"{sid or '(no id)'}: missing or repeated id")
        seen.add(sid)
        word = vocab.get(s.get("wordId", ""))
        if word is None:
            problems.append(f"{sid}: unknown wordId {s.get('wordId')!r}")
            continue
        if not s.get("english", "").strip():
            problems.append(f"{sid}: no English")
        tibetan = (s.get("tibetan") or "").strip()
        if s.get("approved") is True:
            if not tibetan:
                problems.append(f"{sid}: approved but has no Tibetan")
            if s.get("source") != "owner":
                problems.append(f"{sid}: approved sentences need source 'owner'")
            if not word.get("verified"):
                problems.append(f"{sid}: its word {s['wordId']!r} isn't verified")
            form = word_form(s, vocab)
            if tibetan and tibetan.count(form) != 1:
                problems.append(f"{sid}: the word {form!r} must appear exactly once")
        elif tibetan:
            # The seed file is bundled in the app, so drafts can't be in it.
            problems.append(f"{sid}: unapproved Tibetan can't go in the bundled file")
    return problems
