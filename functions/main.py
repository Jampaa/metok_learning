"""Yonten Cloud Functions (Python, 2nd gen, us-central1). Spec §8.

identify_object     callable: photo -> a word (see pipeline.py)
get_word_audio      callable: wordId -> URL of its Monlam audio in Storage
get_sentence_audio  callable: sentenceId -> URL of an approved sentence's
                    Monlam audio (see sentences.py)
lookup_word         callable: wordId -> the word, from the catalog or, if it
                    has no Tibetan, from Monlam (D74)

`vocab` is shared by every child, so the word functions take only an id and
never save text a client sends (D81). Scans and Monlam calls are counted
against daily limits (limits.py, D82).

Secrets (never in the app):
    firebase functions:secrets:set GEMINI_API_KEY
    firebase functions:secrets:set MONLAM_API_KEY
For the emulator, put them in functions/.secret.local (git-ignored).
"""

from __future__ import annotations

import base64
import binascii
import logging
import os

from firebase_admin import firestore, initialize_app, storage
from firebase_functions import https_fn, options, params

import catalog
import limits
import pipeline
import sentences
from audio_store import ensure_audio as _store_audio
from audio_store import ensure_sentence_audio
from gemini_vision import GeminiVision
from monlam import MonlamClient, MonlamTts, StubTts, TtsProvider

initialize_app()
log = logging.getLogger("yonten")

GEMINI_API_KEY = params.SecretParam("GEMINI_API_KEY")
MONLAM_API_KEY = params.SecretParam("MONLAM_API_KEY")
# One place to upgrade the model (spec §1). Checked against Google's model
# list on 2026-10-09: gemini-3.8-flash is available.
GEMINI_MODEL = params.StringParam("GEMINI_MODEL", default="gemini-3.8-flash")
# Used only when the main model is overloaded (spec §1's stable replacement).
GEMINI_FALLBACK_MODEL = params.StringParam("GEMINI_FALLBACK_MODEL", default="gemini-3.6-flash")
MONLAM_VOICE = params.StringParam("MONLAM_VOICE", default="lhasa_female")

# Daily limits (D82): for one account, and for everyone together.
SCANS_PER_DAY = params.IntParam("SCANS_PER_DAY", default=60)
SCANS_PER_DAY_ALL = params.IntParam("SCANS_PER_DAY_ALL", default=300)
MONLAM_PER_DAY = params.IntParam("MONLAM_PER_DAY", default=300)
MONLAM_PER_DAY_ALL = params.IntParam("MONLAM_PER_DAY_ALL", default=3000)

# App Check (spec §7, Phase 9). Set ENFORCE_APP_CHECK=true in functions/.env
# only after the app is built with APP_CHECK_SITE_KEY (docs/yonten-dev.md);
# enforcing first would block every call. Read at deploy time.
ENFORCE_APP_CHECK = os.environ.get("ENFORCE_APP_CHECK", "false").lower() == "true"

MAX_IMAGE_BYTES = 2 * 1024 * 1024

options.set_global_options(region="us-central1", max_instances=10)


def _db():
    return firestore.client()


def _tts() -> TtsProvider:
    key = MONLAM_API_KEY.value
    return MonlamTts(key, MONLAM_VOICE.value) if key else StubTts()


def ensure_audio(word_id: str, tibetan: str) -> str:
    """Generates the word's audio once and records its URL on the vocab doc.
    Never regenerated per playback."""
    return _store_audio(_db(), storage.bucket(), word_id, tibetan, _tts())


class MonlamLimit(RuntimeError):
    """Today's Monlam limit is reached. Handled like Monlam being down: the
    word keeps its English and is looked up again another day."""


def _spend_monlam(uid: str) -> None:
    limit = limits.Limit(MONLAM_PER_DAY.value, MONLAM_PER_DAY_ALL.value)
    if not limits.take(_db(), "monlam", uid, limit):
        raise MonlamLimit(f"daily Monlam limit reached ({uid})")


class _LiveDeps:
    """Real services for pipeline.identify, on behalf of one account."""

    def __init__(self, uid: str):
        self._uid = uid
        self._monlam = MonlamClient(MONLAM_API_KEY.value) if MONLAM_API_KEY.value else None

    def vision(self, image):
        # Built only when there's a photo: the word-lookup functions don't
        # have the Gemini secret.
        return GeminiVision(GEMINI_API_KEY.value, GEMINI_MODEL.value,
                            GEMINI_FALLBACK_MODEL.value)(image)

    def get_vocab(self, word_id):
        snap = _db().collection("vocab").document(word_id).get()
        return snap.to_dict() if snap.exists else None

    def catalog(self, word_id):
        return catalog.entry(word_id)

    def save_vocab(self, word_id, doc):
        _db().collection("vocab").document(word_id).set(doc, merge=True)

    def dictionary(self, english, category):
        if not self._monlam:
            return None
        _spend_monlam(self._uid)
        return self._monlam.lookup(english, category)

    def llm_translate(self, english, category):
        # Owner's rule (D74): when the dictionary has nothing, Melong gives
        # its best everyday word rather than nothing.
        if not self._monlam:
            return None
        _spend_monlam(self._uid)
        return self._monlam.translate(english, category, allow_unsure=False)


def _require_auth(req: https_fn.CallableRequest) -> str:
    if req.auth is None:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.UNAUTHENTICATED,
                                  "Please sign in first.")
    return req.auth.uid


@https_fn.on_call(
    secrets=[GEMINI_API_KEY, MONLAM_API_KEY],
    memory=options.MemoryOption.MB_512,
    timeout_sec=60,
    enforce_app_check=ENFORCE_APP_CHECK,
    # Callable from the app; the function itself requires a signed-in user.
    # Explicit because a failed first deploy left this one without it.
    invoker="public",
)
def identify_object(req: https_fn.CallableRequest) -> dict:
    """Input: {"image": base64 JPEG, at most 1024 px on its long side}.
    Output: {"status": "found", "word": {...}} or {"status": "retry", "reason"}.
    The reason is "limit" or "paused" when scanning is resting (D82).

    The photo isn't stored here. The app keeps the child's photos itself
    (DECISIONS.md D37).
    """
    uid = _require_auth(req)
    data = req.data if isinstance(req.data, dict) else {}
    try:
        image = base64.b64decode(data.get("image", ""), validate=True)
    except (binascii.Error, ValueError):
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT, "Bad image.")
    if not image or len(image) > MAX_IMAGE_BYTES:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT,
                                  "Image missing or too large.")
    try:
        # Counted before Gemini, so a refused scan costs nothing.
        resting = limits.refuse_scan(_db(), uid, limits.Limit(SCANS_PER_DAY.value, SCANS_PER_DAY_ALL.value))
        if resting:
            return {"status": "retry", "reason": resting}
        return pipeline.identify(image, _LiveDeps(uid), now=lambda: firestore.SERVER_TIMESTAMP)
    except Exception:  # noqa: BLE001 - never show a child an error; the app says "let's try again"
        log.exception("identify_object failed")
        return {"status": "retry", "reason": "error"}


@https_fn.on_call(
    secrets=[MONLAM_API_KEY],
    timeout_sec=60,
    enforce_app_check=ENFORCE_APP_CHECK,
)
def get_word_audio(req: https_fn.CallableRequest) -> dict:
    """Input {"wordId"}. Output {"audioUrl", "tibetan"}, generating and
    caching the sound on first request. `tibetan` is the word it says, so
    the app never plays it for a different spelling. A word with no Tibetan
    yet is looked up in Monlam first (D74)."""
    uid = _require_auth(req)
    word_id = _word_id(req)
    doc = _word(word_id, uid)
    if doc.get("audioUrl"):
        return {"audioUrl": doc["audioUrl"], "tibetan": doc.get("tibetan", "")}
    if not pipeline.can_show(doc):
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.FAILED_PRECONDITION,
                                  "This word has no Tibetan yet.")
    try:
        _spend_monlam(uid)
        return {"audioUrl": ensure_audio(word_id, doc["tibetan"]), "tibetan": doc["tibetan"]}
    except Exception:  # noqa: BLE001 - e.g. Monlam quota expired; try again later
        log.exception("get_word_audio failed for %s", word_id)
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.UNAVAILABLE,
                                  "Audio isn't ready yet.")


def _word_id(req: https_fn.CallableRequest) -> str:
    """The word asked for, always in its clean form, so it's safe in a
    document or file path (D81)."""
    data = req.data if isinstance(req.data, dict) else {}
    raw = str(data.get("wordId", "")).strip()
    if not raw:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT, "wordId is required.")
    return pipeline.normalize_key(raw)


def _word(word_id: str, uid: str) -> dict:
    """The word's doc, filled in from Monlam if it has no Tibetan yet.
    Only for words we already know: see pipeline.ensure_word."""
    try:
        return pipeline.ensure_word(word_id, _LiveDeps(uid), now=lambda: firestore.SERVER_TIMESTAMP)
    except pipeline.UnknownWord:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.NOT_FOUND, "Unknown word.")
    except Exception:  # noqa: BLE001 - Monlam down: fall back to what we have
        log.exception("Monlam lookup failed for %s", word_id)
        snap = _db().collection("vocab").document(word_id).get()
        return snap.to_dict() if snap.exists else {}


@https_fn.on_call(
    secrets=[MONLAM_API_KEY],
    timeout_sec=60,
    enforce_app_check=ENFORCE_APP_CHECK,
    invoker="public",
)
def lookup_word(req: https_fn.CallableRequest) -> dict:
    """Input {"wordId"}. Output {"word": {...}} shaped like
    identify_object's word. For a word the app has no Tibetan for: catalog
    first, then Monlam's dictionary, then Melong; the result is saved so
    each word costs Monlam once (D74)."""
    uid = _require_auth(req)
    word_id = _word_id(req)
    doc = _word(word_id, uid)
    return {"word": pipeline.public_word(word_id, doc, doc.get("audioUrl"))}


@https_fn.on_call(
    secrets=[MONLAM_API_KEY],
    timeout_sec=60,
    enforce_app_check=ENFORCE_APP_CHECK,
)
def get_sentence_audio(req: https_fn.CallableRequest) -> dict:
    """Input {"sentenceId"}. Output {"audioUrl"} for an approved sentence,
    generated once with Monlam TTS and cached under audio/sentences/.
    Never a stub or other voice: with no Monlam the app says "Sound is
    coming soon" (DECISIONS.md D66)."""
    uid = _require_auth(req)
    sentence_id = str((req.data or {}).get("sentenceId", "")).strip()
    if not sentence_id or "/" in sentence_id:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT,
                                  "sentenceId is required.")
    snap = _db().collection("sentences").document(sentence_id).get()
    key = MONLAM_API_KEY.value

    def make(tibetan: str) -> str:
        _spend_monlam(uid)
        return ensure_sentence_audio(_db(), storage.bucket(), sentence_id, tibetan,
                                     MonlamTts(key, MONLAM_VOICE.value))

    try:
        return {"audioUrl": sentences.audio_url(snap.to_dict() if snap.exists else None,
                                                make, has_voice=bool(key))}
    except sentences.NotFound:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.NOT_FOUND, "Unknown sentence.")
    except sentences.NotApproved:
        # Never speak a sentence a person hasn't approved.
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.FAILED_PRECONDITION,
                                  "This sentence hasn't been checked yet.")
    except sentences.NoVoice:
        log.exception("get_sentence_audio: no Monlam audio for %s", sentence_id)
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.UNAVAILABLE,
                                  "Audio isn't ready yet.")
