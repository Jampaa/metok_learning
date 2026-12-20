"""Monlam AI: dictionary, chat (sense-check / last-resort translation) and
text-to-speech. Ported from backend/app/services/monlam_*.py and made
synchronous for Cloud Functions. All endpoints use the `X-API-Key` header.

Why the dictionary needs a sense-check (from the legacy backend's testing):
the top /search result is often the wrong sense of a household noun (pen ->
animal enclosure, table -> spreadsheet, notebook -> laptop). So we fetch the
exact-word candidates, drop garbled multi-sense entries, and when there's
more than one, let Monlam's own LLM pick between the dictionary's entries.
The LLM never invents the word on this path.
"""

from __future__ import annotations

import io
import json
import logging
import os
import re
import wave
from concurrent.futures import ThreadPoolExecutor
from typing import Protocol

import httpx

log = logging.getLogger(__name__)

BASE = "https://api-v1.monlamai.studio/api/v1"
DICT_URL = f"{BASE}/dictionary"
CHAT_URL = f"{BASE}/ai/chat"
TTS_URL = f"{BASE}/text-to-speech/stream"
# Monlam's chat model. Monlam retires old ones with a 404 that names the
# replacement: "melong-2.5" went by 2026-12-21 (D80). Override with
# MONLAM_CHAT_MODEL.
CHAT_MODEL = os.environ.get("MONLAM_CHAT_MODEL", "melong-2.8")
MAX_CANDIDATES = 6

_TIBETAN_RUN = re.compile(r"[ༀ-࿿][ༀ-࿿\s]*")
_MULTI_SENSE = re.compile(r"\d\s*\.|^\s*(n|v|adj|adv|pl|v\.i|v\.t)\.\s", re.IGNORECASE)


def extract_tibetan(text: str) -> str:
    m = _TIBETAN_RUN.search(text or "")
    return m.group().strip() if m else ""


def is_clean(explanation: str) -> bool:
    return not _MULTI_SENSE.search(explanation or "")


class MonlamClient:
    def __init__(self, api_key: str, timeout: float = 30.0):
        self._headers = {"X-API-Key": api_key}
        self._timeout = timeout

    # ---------- chat ----------

    def _chat(self, prompt: str) -> str:
        r = httpx.post(CHAT_URL, headers=self._headers, timeout=self._timeout, json={
            "model_name": CHAT_MODEL,
            "messages": [{"role": "user", "content": prompt}],
            "temperature": 0.2,
        })
        _raise_for_quota(r)
        r.raise_for_status()
        return _chat_text(r.json())

    def pick_best(self, english: str, category: str, candidates: list[dict]) -> str | None:
        """Lets Monlam's LLM choose between the dictionary's own entries for
        a word with several meanings. Returns the chosen headword, or None.
        The caller checks it is one of the candidates: the LLM never
        invents the word on this path."""
        numbered = "\n".join(f"{i + 1}. {c.get('explanation', '')}" for i, c in enumerate(candidates))
        prompt = (
            f"For a children's picture dictionary, we need the everyday Tibetan word for the English "
            f"'{english}' (category: {category}). These Tibetan dictionary entries matched '{english}':\n"
            f"{numbered}\n\nSome are unrelated meanings or long definitions. Pick the single entry "
            f"that means '{english}' as an everyday {category} word, and give its main Tibetan word. "
            'Respond with ONLY JSON: {"tibetan": "<Tibetan script only, no English>"}'
        )
        try:
            return headword(_answer(self._chat(prompt))) or None
        except MelongUnavailable:
            raise
        except (httpx.HTTPError, ValueError, TypeError, KeyError) as exc:
            log.warning("Monlam sense-check failed for %r: %s", english, exc)
            return None

    def translate(self, english: str, category: str, *, allow_unsure: bool = True) -> str | None:
        """Last resort when the dictionary has no entry: Monlam's LLM
        (Melong) translates it. Stored with source "monlam_llm" and listed
        in the review report."""
        prompt = (
            f"What is the standard, commonly used Tibetan word for the English word "
            f"'{english}' (a {category} word, for young children)? "
            'Respond with ONLY JSON: {"tibetan": "<Tibetan script only>"}.'
            + (' If you are not confident, respond with {"tibetan": null} instead of guessing.'
               if allow_unsure else ' Give your best everyday word.')
        )
        try:
            value = _answer(self._chat(prompt))
            return headword(value) if value else None
        except MelongUnavailable:
            raise
        except (httpx.HTTPError, ValueError, TypeError, KeyError) as exc:
            log.warning("Monlam translate failed for %r: %s", english, exc)
            return None

    # ---------- dictionary ----------

    def _entries(self, client: httpx.Client, english: str) -> list[dict]:
        """Every dictionary entry whose English is exactly `english`."""
        r = client.get(f"{DICT_URL}/suggestions", params={"pair": "en-bo", "q": english})
        _raise_for_quota(r)
        suggestions = r.json().get("data", {}).get("suggestions", []) if r.status_code == 200 else []
        ids = [s["word_id"] for s in suggestions
               if s.get("word", "").strip().lower() == english.lower()][:MAX_CANDIDATES]
        if not ids:
            r = client.get(f"{DICT_URL}/search", params={"pair": "en-bo", "q": english})
            _raise_for_quota(r)
            r.raise_for_status()
            return [x["data"] for x in r.json().get("data", {}).get("results", [])
                    if x.get("data", {}).get("word", "").strip().lower() == english.lower()]

        def entry(word_id: int) -> dict | None:
            e = client.get(f"{DICT_URL}/entry", params={"pair": "en-bo", "id": word_id})
            _raise_for_quota(e)
            return e.json().get("data") if e.status_code == 200 else None

        with ThreadPoolExecutor(max_workers=4) as pool:
            return [e for e in pool.map(entry, ids) if e]

    def lookup_detail(self, english: str, category: str) -> dict:
        """Dictionary lookup with the working shown:
        {"tibetan", "method", "candidates"}. method is "dictionary" (one
        meaning), "dictionary_picked" (Melong chose between the
        dictionary's meanings), "dictionary_first" (Melong's pick wasn't a
        candidate, so the first meaning was used; worth a review),
        "dictionary_unpicked" (Melong was down; first meaning for now) or
        "none".
        Raises httpx.HTTPError if the dictionary is unreachable, and
        QuotaError when Monlam refuses (quota or key)."""
        with httpx.Client(headers=self._headers, timeout=self._timeout) as client:
            entries = self._entries(client, english.strip())
        heads = []
        for e in entries:
            h = headword(e.get("explanation", ""))
            if h and h not in heads:
                heads.append(h)
        if not heads:
            return {"tibetan": None, "method": "none", "candidates": []}
        if len(heads) == 1:
            return {"tibetan": heads[0], "method": "dictionary", "candidates": heads}
        try:
            picked = self.pick_best(english, category, entries)
        except MelongUnavailable:
            # Keep the dictionary's first meaning for now; pick later.
            return {"tibetan": heads[0], "method": "dictionary_unpicked", "candidates": heads}
        if picked in heads:
            return {"tibetan": picked, "method": "dictionary_picked", "candidates": heads}
        return {"tibetan": heads[0], "method": "dictionary_first", "candidates": heads}

    def lookup(self, english: str, category: str) -> str | None:
        """Tibetan for `english` from Monlam's dictionary, or None if the
        dictionary has no entry."""
        return self.lookup_detail(english, category)["tibetan"]


class MelongUnavailable(RuntimeError):
    """Monlam's chat model didn't answer (service down), as opposed to
    answering that it isn't sure."""


def _chat_text(body: dict) -> str:
    """The model's text from a chat reply. Monlam has used a plain
    {"response": "..."} and a billing wrapper around the provider's reply."""
    if isinstance(body.get("response"), str):
        return body["response"]
    request = body.get("service_request") or {}
    payload = body.get("response_payload")
    if request.get("status") == "failed" or payload is None:
        raise MelongUnavailable(f"Melong failed (request {request.get('id', '?')})")
    if isinstance(payload, str):
        return payload
    if isinstance(payload.get("response"), str):
        return payload["response"]
    choices = payload.get("choices") or []
    if choices:
        return choices[0].get("message", {}).get("content", "")
    raise MelongUnavailable("Melong reply had no text")


def _json_in(text: str) -> dict:
    """The JSON object in a model reply, even with text or code fences
    around it."""
    start, end = text.find("{"), text.rfind("}")
    return json.loads(text[start:end + 1]) if 0 <= start < end else {}


def last_json(text: str, key: str) -> dict:
    """The last complete JSON object in a reply that has [key]. Melong
    sometimes corrects itself mid-reply ("Wait, that's not right") and
    sends several answers; the last one is its final answer."""
    decoder, found, i = json.JSONDecoder(), {}, 0
    while (i := text.find("{", i)) >= 0:
        try:
            obj, end = decoder.raw_decode(text, i)
        except ValueError:
            i += 1
            continue
        if isinstance(obj, dict) and key in obj:
            found = obj
        i = end
    return found


def _answer(text: str) -> str:
    """The Tibetan the model gave: the "tibetan" field of its (last) JSON
    answer, or the reply itself when it answered with just the word. ""
    for null."""
    data = last_json(text, "tibetan")
    if "tibetan" in data:
        return data["tibetan"] if isinstance(data["tibetan"], str) else ""
    return text if "{" not in text else ""


class QuotaError(RuntimeError):
    """Monlam refused the request: quota used up (402) or bad key (401)."""


def _raise_for_quota(r: httpx.Response) -> None:
    if r.status_code in (401, 402, 403):
        raise QuotaError(f"Monlam {r.status_code}: {r.text[:120]}")


_LATIN_PREFIX = re.compile(r"^(?:\s*(?:[A-Za-z]{1,6}\.|\d+\.|[A-Za-z]+\.\s*[A-Za-z]+\.)\s*)+")
_HEAD = re.compile(r"[\u0F00-\u0FFF]+?(?=[།༎=\s]|$)")


_MARKERS = re.compile(r"[\u0F40-\u0F6C]\u0F7F")  # ཀཿ ཁཿ: list markers, like "a." "b."
_BRACKETS = re.compile(r"\([^)]*\)")


def headword(text: str) -> str:
    """The main Tibetan word of a dictionary explanation or an LLM answer:
    'n. ཀུ་ཤུ།' -> 'ཀུ་ཤུ', 'xx. ཀྲེ་ཀྲི་དོམ་ཕྲུག = ...' -> 'ཀྲེ་ཀྲི་དོམ་ཕྲུག',
    'དཀར་ཡོལ། cup; chinaware' -> 'དཀར་ཡོལ'. Synonyms after the first
    word are dropped."""
    text = _BRACKETS.sub(" ", _MARKERS.sub(" ", text or ""))
    text = _LATIN_PREFIX.sub("", text.strip())
    start = re.search(r"[\u0F40-\u0FBC]", text)
    if not start:
        return ""
    m = _HEAD.match(text, start.start())
    return m.group().rstrip("་").strip() if m else ""


# ---------- text-to-speech ----------

class TtsProvider(Protocol):
    """Swappable so the endpoint or vendor can change (spec §8.2)."""

    content_type: str
    extension: str

    def synthesize(self, tibetan: str) -> bytes: ...


class MonlamTts:
    content_type = "audio/wav"
    extension = "wav"

    def __init__(self, api_key: str, voice: str = "lhasa_female"):
        self._headers = {"X-API-Key": api_key}
        self._voice = voice

    def synthesize(self, tibetan: str) -> bytes:
        r = httpx.post(TTS_URL, headers=self._headers, timeout=45.0, json={
            "text": tibetan, "voice_name": self._voice, "is_async": False,
        })
        r.raise_for_status()
        if "audio" not in r.headers.get("content-type", ""):
            raise RuntimeError(f"Monlam TTS returned {r.headers.get('content-type')}")
        return r.content


class StubTts:
    """Placeholder clip (0.4 s of silence) for when no Monlam key is set,
    e.g. a fresh emulator. Lets the whole flow run end to end."""

    placeholder = True  # silent on purpose, so it isn't cleaned
    content_type = "audio/wav"
    extension = "wav"

    def synthesize(self, tibetan: str) -> bytes:
        buf = io.BytesIO()
        with wave.open(buf, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(16000)
            w.writeframes(b"\x00\x00" * 6400)
        return buf.getvalue()
