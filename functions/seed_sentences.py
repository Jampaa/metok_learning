"""Seed the `sentences` collection and pre-generate Monlam audio (D64).

Source: yonten/assets/data/sentences_seed.json, which the app also bundles
as its offline fallback. The file is checked first (sentences.validate):
every approved sentence needs the owner's Tibetan (`source: "owner"`), a
verified word, and that word exactly once; drafts with Tibetan can't be in
the bundled file.

Audio is made only with real Monlam TTS, for approved sentences. With no
key or no quota, sentences are still written and audio is made later by
the get_sentence_audio callable.

Usage (from the repo root):
  functions/venv/bin/python -I functions/seed_sentences.py --dry-run
  functions/venv/bin/python -I functions/seed_sentences.py --emulator
  GOOGLE_APPLICATION_CREDENTIALS=key.json \\
      functions/venv/bin/python -I functions/seed_sentences.py --project tashi-learn
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sentences  # noqa: E402

REPO = Path(__file__).resolve().parent.parent
SEED = REPO / "yonten" / "assets" / "data" / "sentences_seed.json"
VOCAB = REPO / "yonten" / "assets" / "data" / "vocab_seed.json"

FIELDS = ("wordId", "english", "tibetan", "approved", "source", "word")


def load() -> tuple[list[dict], dict[str, dict]]:
    items = json.loads(SEED.read_text(encoding="utf-8"))["sentences"]
    vocab = {v["id"]: v for v in json.loads(VOCAB.read_text(encoding="utf-8"))["vocab"]}
    return items, vocab


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--project", default="tashi-learn")
    parser.add_argument("--bucket", default="tashi-learn.firebasestorage.app")
    parser.add_argument("--emulator", action="store_true")
    parser.add_argument("--no-audio", action="store_true")
    parser.add_argument("--dry-run", action="store_true", help="check the file and stop")
    args = parser.parse_args()

    items, vocab = load()
    problems = sentences.validate(items, vocab)
    for p in problems:
        print(f"  problem: {p}")
    if problems:
        sys.exit(1)
    approved = sum(1 for s in items if s.get("approved") is True)
    print(f"{len(items)} sentences, {approved} approved")
    if args.dry_run:
        return

    import firebase_admin
    from firebase_admin import firestore, storage

    from audio_store import ensure_sentence_audio
    from monlam import MonlamTts
    from seed_vocab import EmulatorCredential, monlam_key

    if args.emulator:
        os.environ["FIRESTORE_EMULATOR_HOST"] = "127.0.0.1:8085"
        os.environ["FIREBASE_STORAGE_EMULATOR_HOST"] = "127.0.0.1:9199"
        os.environ["STORAGE_EMULATOR_HOST"] = "http://127.0.0.1:9199"
        cred = EmulatorCredential()
    else:
        cred = None
    app = firebase_admin.initialize_app(cred, {"projectId": args.project, "storageBucket": args.bucket})
    db = firestore.client(app)
    bucket = storage.bucket(app=app)
    key = monlam_key()
    print(f"Monlam: {'on' if key else 'off (no key: no audio yet)'}")

    for s in items:
        doc = {k: s[k] for k in FIELDS if k in s}
        doc["approved"] = s.get("approved") is True
        db.collection("sentences").document(s["id"]).set(doc, merge=True)
        note = ""
        if doc["approved"] and key and not args.no_audio:
            try:
                ensure_sentence_audio(db, bucket, s["id"], doc["tibetan"], MonlamTts(key))
                note = " + audio"
            except Exception as exc:  # noqa: BLE001 - audio can be generated later
                note = f" (no audio yet: {str(exc)[:60]})"
        print(f"  {s['id']:16s} approved={doc['approved']}{note}")


if __name__ == "__main__":
    main()
