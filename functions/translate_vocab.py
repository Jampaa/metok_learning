"""Translate the common-word list with Monlam and load it into `vocab`.

    data/common_words.tsv          2,000 English words with a category (input)
    data/vocab_translations.json   results so far (resumable; one entry per word)
    data/review_report.tsv         words for the owner to check (Melong
                                   translations and doubtful dictionary picks)

For each word (functions/monlam.py, MonlamClient.lookup_detail):
  1. Monlam dictionary. One meaning: use it. Several: Melong picks one of
     the dictionary's own entries.
  2. No dictionary entry: Melong translates it (source "monlam_llm"),
     and it goes in the review report.

Gemini is never involved: Tibetan comes only from Monlam. No audio is
made here; get_word_audio makes it the first time a word is played (or
run seed_vocab-style pre-generation later), so the quota goes on words.

Usage (from the repo root):
  functions/venv/bin/python -I functions/translate_vocab.py --limit 20     # try a few
  functions/venv/bin/python -I functions/translate_vocab.py                # all (resumes)
  functions/venv/bin/python -I functions/translate_vocab.py --report       # rewrite the report
  functions/venv/bin/python -I functions/translate_vocab.py --upload --project tashi-learn
      (needs functions/service-account.json, git-ignored, or GOOGLE_APPLICATION_CREDENTIALS)
  functions/venv/bin/python -I functions/translate_vocab.py --upload --emulator

Upload never overwrites a word the owner set (source "owner") or an
existing audioUrl.
"""

from __future__ import annotations

import argparse
import csv
import json
import os
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
from pathlib import Path

import httpx

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from monlam import MelongUnavailable, MonlamClient, QuotaError  # noqa: E402
from pipeline import normalize_key  # noqa: E402

DATA = HERE / "data"
WORDS = DATA / "common_words.tsv"
RESULTS = DATA / "vocab_translations.json"
REPORT = DATA / "review_report.tsv"
# Firebase Admin key for --upload (git-ignored). GOOGLE_APPLICATION_CREDENTIALS
# also works.
SERVICE_ACCOUNT = HERE / "service-account.json"

# Methods that need a person to look at them.
REVIEW = {"monlam_llm", "dictionary_first", "dictionary_unpicked", "llm_pending", "none", "error"}

# Methods to redo on the next run (Melong was down, or Monlam unreachable).
RETRY = {"dictionary_unpicked", "llm_pending", "error", "none"}


def load_words() -> list[dict]:
    with WORDS.open(encoding="utf-8") as f:
        rows = list(csv.DictReader(f, delimiter="\t"))
    seen, out = set(), []
    for r in rows:
        wid = normalize_key(r["english"])
        if wid in seen:
            continue
        seen.add(wid)
        out.append({"id": wid, "english": r["english"].strip(), "category": r["category"].strip()})
    return out


def load_results() -> dict:
    return json.loads(RESULTS.read_text(encoding="utf-8")) if RESULTS.exists() else {}


def save_results(results: dict) -> None:
    tmp = RESULTS.with_suffix(".tmp")
    tmp.write_text(json.dumps(results, ensure_ascii=False, indent=1, sort_keys=True), encoding="utf-8")
    tmp.replace(RESULTS)


def translate_one(client: MonlamClient, w: dict) -> dict:
    detail = None
    for attempt in range(3):
        try:
            detail = client.lookup_detail(w["english"], w["category"])
            break
        except QuotaError:
            raise
        except (httpx.HTTPError, ValueError) as exc:
            if attempt == 2:
                return {**w, "tibetan": "", "source": "error", "method": "error",
                        "candidates": [], "note": str(exc)[:120]}
            time.sleep(2 * (attempt + 1))
    result = {**w, "candidates": detail["candidates"], "method": detail["method"]}
    if detail["tibetan"]:
        return {**result, "tibetan": detail["tibetan"], "source": "monlam_dictionary"}
    try:
        # Owner's rule (D74): Melong's best everyday word, flagged for review.
        llm = client.translate(w["english"], w["category"], allow_unsure=False)
    except MelongUnavailable:
        return {**result, "tibetan": "", "source": "none", "method": "llm_pending"}
    if llm:
        return {**result, "tibetan": llm, "source": "monlam_llm", "method": "monlam_llm"}
    return {**result, "tibetan": "", "source": "none", "method": "none"}


def run_translate(limit: int | None, workers: int) -> None:
    key = monlam_key()
    if not key:
        sys.exit("No MONLAM_API_KEY (environment or functions/.secret.local).")
    client = MonlamClient(key)
    words = load_words()
    results = load_results()
    todo = [w for w in words if w["id"] not in results or results[w["id"]].get("method") in RETRY]
    if limit:
        todo = todo[:limit]
    print(f"{len(words)} words, {len(results)} translated before, {len(todo)} to do now")
    lock = threading.Lock()
    stop = threading.Event()
    done = 0

    def work(w):
        if stop.is_set():
            return None
        return translate_one(client, w)

    with ThreadPoolExecutor(max_workers=workers) as pool:
        futures = {pool.submit(work, w): w for w in todo}
        for fut in as_completed(futures):
            try:
                r = fut.result()
            except QuotaError as exc:
                if not stop.is_set():
                    print(f"\nStopped: {exc}. Progress is saved; run again to resume.")
                stop.set()
                continue
            if r is None:
                continue
            r["at"] = datetime.now(timezone.utc).isoformat(timespec="seconds")
            with lock:
                results[r["id"]] = r
                done += 1
                if done % 10 == 0:
                    save_results(results)
            print(f"  {done:4d}/{len(todo)} {r['english'][:22]:22s} {r['tibetan'] or '-':16s} {r['method']}")
    save_results(results)
    write_report(results)
    summarize(results, len(words))


def summarize(results: dict, total: int) -> None:
    by = {}
    for r in results.values():
        by[r["method"]] = by.get(r["method"], 0) + 1
    print(f"\n{len(results)}/{total} words translated: " + ", ".join(f"{k} {v}" for k, v in sorted(by.items())))
    print(f"Results: {RESULTS.relative_to(HERE.parent)}  Review: {REPORT.relative_to(HERE.parent)}")


def write_report(results: dict) -> None:
    rows = sorted((r for r in results.values() if r["method"] in REVIEW),
                  key=lambda r: (r["method"], r["category"], r["english"]))
    with REPORT.open("w", encoding="utf-8", newline="") as f:
        w = csv.writer(f, delimiter="\t")
        w.writerow(["id", "english", "category", "tibetan", "source", "why", "dictionary candidates"])
        why = {
            "monlam_llm": "No dictionary entry; translated by Melong",
            "dictionary_first": "Several meanings; Melong's pick wasn't one of them, first meaning used",
            "none": "No dictionary entry and Melong wasn't confident",
            "dictionary_unpicked": "Several meanings; Melong was down, first meaning kept for now",
            "llm_pending": "No dictionary entry; waiting for Melong (it was down)",
            "error": "Monlam unreachable; run again",
        }
        for r in rows:
            w.writerow([r["id"], r["english"], r["category"], r["tibetan"], r["source"],
                        why[r["method"]], " / ".join(r.get("candidates", []))])
    print(f"Review report: {len(rows)} words")


# Tibetan a child may see under the current rule (D36): a dictionary word
# with one meaning, or the meaning Melong picked from the dictionary's own.
VERIFIED = {"dictionary", "dictionary_picked"}


def is_verified(r: dict) -> bool:
    return r.get("source") == "monlam_dictionary" and r.get("method") in VERIFIED and bool(r.get("tibetan"))


CATALOG = HERE.parent / "yonten" / "assets" / "data" / "catalog.json"


def export_catalog() -> None:
    """The app's offline copy of the catalog (Gallery, word pages). All of
    Monlam's Tibetan ships (dictionary and Melong, D74); `verified` here
    means the app may show it, and `needsReview` marks Melong words."""
    order = []
    for w in load_words():
        if w["category"] not in order:
            order.append(w["category"])
    words = []
    for r in sorted(load_results().values(), key=lambda r: (order.index(r["category"]), r["english"].lower())):
        show = bool(r.get("tibetan")) and r.get("source") in ("monlam_dictionary", "monlam_llm")
        words.append({"id": r["id"], "english": r["english"], "category": r["category"],
                      "tibetan": r["tibetan"] if show else "", "verified": show,
                      "needsReview": show and not is_verified(r)})
    CATALOG.write_text(json.dumps({
        "_comment": "Generated by functions/translate_vocab.py --export-catalog from "
                    "functions/data/vocab_translations.json (D73, D74). Tibetan from Monlam only.",
        "categories": [{"id": c, "label": c[:1].upper() + c[1:]} for c in order],
        "words": words,
    }, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"Wrote {CATALOG.relative_to(HERE.parent)}: {len(words)} words, "
          f"{sum(w['verified'] for w in words)} with Tibetan "
          f"({sum(w['needsReview'] for w in words)} from Melong), {len(order)} categories")


def vocab_doc(r: dict) -> dict:
    return {
        "english": r["english"].lower(),
        "tibetan": r["tibetan"],
        "phonetic": "",
        "category": r["category"],
        "source": r["source"],
        # Dictionary words are verified (D36). Melong translations are
        # stored, flagged for review; whether children see them is the
        # verification rule's call (DECISIONS.md D69).
        "verified": is_verified(r),
        "needsReview": r["method"] in REVIEW or r["method"] == "melong_corrected",
        "previousTibetan": r.get("previous_tibetan", ""),
        "dictionaryCandidates": r.get("candidates", []),
        "translatedBy": r["method"],
    }


def run_upload(project: str, emulator: bool) -> None:
    import firebase_admin
    from firebase_admin import firestore

    from seed_vocab import EmulatorCredential

    if emulator:
        os.environ["FIRESTORE_EMULATOR_HOST"] = "127.0.0.1:8085"
        cred = EmulatorCredential()
    elif SERVICE_ACCOUNT.exists() and not os.environ.get("GOOGLE_APPLICATION_CREDENTIALS"):
        from firebase_admin import credentials
        cred = credentials.Certificate(str(SERVICE_ACCOUNT))
    else:
        cred = None
    app = firebase_admin.initialize_app(cred, {"projectId": project})
    db = firestore.client(app)
    results = load_results()
    col = db.collection("vocab")
    existing = {d.id: d.to_dict() for d in col.stream()}
    batch, n, kept = db.batch(), 0, 0
    for wid, r in sorted(results.items()):
        if not r.get("tibetan"):
            continue
        old = existing.get(wid) or {}
        if old.get("source") == "owner":
            kept += 1
            continue
        doc = vocab_doc(r)
        if old.get("audioUrl") and old.get("tibetan") == doc["tibetan"]:
            doc["audioUrl"] = old["audioUrl"]
        doc["updatedAt"] = firestore.SERVER_TIMESTAMP
        batch.set(col.document(wid), doc, merge=True)
        n += 1
        if n % 400 == 0:
            batch.commit()
            batch = db.batch()
    batch.commit()
    print(f"Uploaded {n} words to vocab ({kept} owner-set words left as they are).")


def monlam_key() -> str:
    key = os.environ.get("MONLAM_API_KEY", "")
    secrets = HERE / ".secret.local"
    if not key and secrets.exists():
        for line in secrets.read_text().splitlines():
            if line.startswith("MONLAM_API_KEY="):
                key = line.split("=", 1)[1].strip().strip('"')
    return key


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--limit", type=int, help="translate at most this many (for a trial)")
    parser.add_argument("--workers", type=int, default=4)
    parser.add_argument("--report", action="store_true", help="rewrite the review report and stop")
    parser.add_argument("--export-catalog", action="store_true",
                        help="write yonten/assets/data/catalog.json (the app's offline copy)")
    parser.add_argument("--upload", action="store_true", help="write the results to Firestore `vocab`")
    parser.add_argument("--project", default="tashi-learn")
    parser.add_argument("--emulator", action="store_true")
    args = parser.parse_args()
    if args.export_catalog:
        export_catalog()
    elif args.report:
        results = load_results()
        write_report(results)
        summarize(results, len(load_words()))
    elif args.upload:
        run_upload(args.project, args.emulator)
    else:
        run_translate(args.limit, args.workers)


if __name__ == "__main__":
    main()
