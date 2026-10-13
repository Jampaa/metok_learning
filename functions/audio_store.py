"""Monlam audio in Cloud Storage, generated once and only played back after
that (spec §8.2).

Shared by main.py (on demand) and the seed scripts (pre-generation).
Words live at audio/{wordId}.{ext}, sentences at audio/sentences/{id}.{ext}.
"""

from __future__ import annotations

import os
from urllib.parse import quote

from monlam import TtsProvider


def public_url(bucket_name: str, path: str) -> str:
    """Download URL. `audio/**` is publicly readable in storage.rules, so no
    token is needed. Points at the Storage emulator when it's running."""
    host = os.environ.get("FIREBASE_STORAGE_EMULATOR_HOST")
    base = f"http://{host}" if host else "https://firebasestorage.googleapis.com"
    return f"{base}/v0/b/{bucket_name}/o/{quote(path, safe='')}?alt=media"


def _store(bucket, path: str, tibetan: str, tts: TtsProvider) -> str:
    blob = bucket.blob(path)
    blob.cache_control = "public, max-age=31536000"
    blob.upload_from_string(tts.synthesize(tibetan), content_type=tts.content_type)
    return public_url(bucket.name, path)


def ensure_audio(db, bucket, word_id: str, tibetan: str, tts: TtsProvider) -> str:
    """Synthesizes `tibetan`, stores it at audio/{wordId}.{ext}, records the
    URL on vocab/{wordId} and returns it."""
    url = _store(bucket, f"audio/{word_id}.{tts.extension}", tibetan, tts)
    db.collection("vocab").document(word_id).set({"audioUrl": url}, merge=True)
    return url


def ensure_sentence_audio(db, bucket, sentence_id: str, tibetan: str, tts: TtsProvider) -> str:
    """Same for an approved sentence: audio/sentences/{id}.{ext}, URL on
    sentences/{id}."""
    url = _store(bucket, f"audio/sentences/{sentence_id}.{tts.extension}", tibetan, tts)
    db.collection("sentences").document(sentence_id).set({"audioUrl": url}, merge=True)
    return url
