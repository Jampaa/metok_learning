"""Yonten Cloud Functions (Python, 2nd gen, us-central1). Spec §8.

identify_object     callable: photo -> a word (see pipeline.py)
get_word_audio      callable: wordId -> URL of its Monlam audio in Storage
get_sentence_audio  callable: sentenceId -> URL of an approved sentence's
                    Monlam audio (see sentences.py)
lookup_word         callable: wordId (+ english, category) -> the word, from
                    the catalog or, if it has no Tibetan, from Monlam (D74)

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


class _LiveDeps:
    """Real services for pipeline.identify."""

    def __init__(self):
        self._monlam = MonlamClient(MONLAM_API_KEY.value) if MONLAM_API_KEY.value else None

    def vision(self, image):
        # Built only when there's a photo: the word-lookup functions don't
        # have the Gemini secret.
        return GeminiVision(GEMINI_API_KEY.value, GEMINI_MODEL.value,
                            GEMINI_FALLBACK_MODEL.value)(image)

    def get_vocab(self, word_id):
        snap = _db().collection("vocab").document(word_id).get()
        return snap.to_dict() if snap.exists else None

    def save_vocab(self, word_id, doc):
        _db().collection("vocab").document(word_id).set(doc, merge=True)

    def dictionary(self, english, category):
        return self._monlam.lookup(english, category) if self._monlam else None

    def llm_translate(self, english, category):
        # Owner's rule (D74): when the dictionary has nothing, Melong gives
        # its best everyday word rather than nothing.
        return self._monlam.translate(english, category, allow_unsure=False) if self._monlam else None

    def audio_for(self, word_id, tibetan):
        return ensure_audio(word_id, tibetan)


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

    The photo isn't stored here. The app keeps the child's photos itself
    (DECISIONS.md D37).
    """
    _require_auth(req)
    data = req.data if isinstance(req.data, dict) else {}
    try:
        image = base64.b64decode(data.get("image", ""), validate=True)
    except (binascii.Error, ValueError):
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT, "Bad image.")
    if not image or len(image) > MAX_IMAGE_BYTES:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT,
                                  "Image missing or too large.")
    try:
        return pipeline.identify(image, _LiveDeps(), now=lambda: firestore.SERVER_TIMESTAMP)
    except Exception:  # noqa: BLE001 - never show a child an error; the app says "let's try again"
        log.exception("identify_object failed")
        return {"status": "retry", "reason": "error"}


@https_fn.on_call(
    secrets=[MONLAM_API_KEY],
    timeout_sec=60,
    enforce_app_check=ENFORCE_APP_CHECK,
)
def get_word_audio(req: https_fn.CallableRequest) -> dict:
    """Input {"wordId", "english"?, "category"?}. Output {"audioUrl"},
    generating and caching it on first request. A word with no Tibetan in
    the catalog is looked up in Monlam first (D74)."""
    _require_auth(req)
    data = req.data if isinstance(req.data, dict) else {}
    word_id = str(data.get("wordId", "")).strip()
    if not word_id:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT, "wordId is required.")
    doc = _word(word_id, data)
    if doc.get("audioUrl"):
        return {"audioUrl": doc["audioUrl"]}
    if not pipeline.can_show(doc):
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.FAILED_PRECONDITION,
                                  "This word has no Tibetan yet.")
    try:
        return {"audioUrl": ensure_audio(word_id, doc["tibetan"])}
    except Exception:  # noqa: BLE001 - e.g. Monlam quota expired; try again later
        log.exception("get_word_audio failed for %s", word_id)
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.UNAVAILABLE,
                                  "Audio isn't ready yet.")


def _word(word_id: str, data: dict) -> dict:
    """The catalog doc, filled in from Monlam if it has no Tibetan yet."""
    english = str(data.get("english") or word_id.replace("-", " ")).strip()[:60]
    category = str(data.get("category") or "other").strip()[:40]
    try:
        return pipeline.ensure_word(pipeline.normalize_key(word_id), english, category, _LiveDeps(),
                                    now=lambda: firestore.SERVER_TIMESTAMP)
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
    """Input {"wordId", "english"?, "category"?}. Output {"word": {...}}
    shaped like identify_object's word. For a Gallery word the app has no
    Tibetan for: catalog first, then Monlam's dictionary, then Melong; the
    result is saved so each word costs Monlam once (D74)."""
    _require_auth(req)
    data = req.data if isinstance(req.data, dict) else {}
    word_id = str(data.get("wordId", "")).strip()
    if not word_id:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT, "wordId is required.")
    doc = _word(word_id, data)
    return {"word": pipeline.public_word(pipeline.normalize_key(word_id), doc, doc.get("audioUrl"))}


@https_fn.on_call(
    secrets=[MONLAM_API_KEY],
    timeout_sec=60,
    enforce_app_check=ENFORCE_APP_CHECK,
)
def get_sentence_audio(req: https_fn.CallableRequest) -> dict:
    """Input {"sentenceId"}. Output {"audioUrl"} for an approved sentence,
    generated once with Monlam TTS and cached at audio/sentences/{id}.wav.
    Never a stub or other voice: with no Monlam the app says "Sound is
    coming soon" (DECISIONS.md D66)."""
    _require_auth(req)
    sentence_id = str((req.data or {}).get("sentenceId", "")).strip()
    if not sentence_id:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT,
                                  "sentenceId is required.")
    snap = _db().collection("sentences").document(sentence_id).get()
    key = MONLAM_API_KEY.value

    def make(tibetan: str) -> str:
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
