"""Write short example sentences for the common words with Monlam's Melong.

    data/vocab_translations.json   each word's Tibetan (translate_vocab.py)
    data/word_context.tsv          which meaning of the English word we mean
    data/sentences_generated.json  results (resumable)

For each word with Tibetan, Melong gets the English word, its meaning and
our Tibetan word. It checks that the Tibetan fits that meaning (suggesting
a better word if not), and writes two very short sentences for young
children, each with an English translation. Gemini is not involved.

Checks before a sentence is kept: the word appears exactly once, the
sentence is short and Tibetan-only, and it has an English translation.
A failed word is retried once with the problem explained.

Where Melong says our Tibetan isn't the everyday word, its word replaces
ours in data/vocab_translations.json (old word kept, flagged for review).
Nothing here is shown to a child yet (DECISIONS.md D70).

Usage (from the repo root):
  functions/venv/bin/python -I functions/generate_sentences.py --only basketball,boots,apple
  functions/venv/bin/python -I functions/generate_sentences.py --limit 50
  functions/venv/bin/python -I functions/generate_sentences.py          # all; re-run to resume
"""

from __future__ import annotations

import argparse
import csv
import json
import re
import sys
import threading
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
from pathlib import Path

import httpx

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from monlam import MelongUnavailable, MonlamClient, QuotaError, headword, last_json  # noqa: E402
from translate_vocab import load_results, monlam_key, save_results  # noqa: E402

DATA = HERE / "data"
CONTEXT = DATA / "word_context.tsv"
OUT = DATA / "sentences_generated.json"

MAX_LETTERS = 40  # characters: picture-book sentences, 2 to 5 words
TIBETAN_ONLY = re.compile(r"^[ༀ-࿿\s]+$")


def prompt_for(w: dict, problem: str = "") -> str:
    retry = f"\nYour last answer had a problem: {problem}. Please fix it.\n" if problem else ""
    return (
        "You write for small Tibetan children (4 to 6 years old) who are just learning words.\n"
        f"English word: '{w['english']}' (meaning: {w['context']}).\n"
        f"Tibetan word: {w['tibetan']}\n\n"
        f"1. Is {w['tibetan']} the everyday Tibetan word a child would use for '{w['english']}' "
        "with this meaning? If not, give the correct everyday word.\n"
        "2. Write 2 VERY simple Tibetan sentences, 2 to 5 words each, like a first picture book. "
        "Examples of the style (in English): 'I like apples.' 'Let's eat an apple.' 'This is water.' "
        "'I see a dog.' 'The ball is red.' No long sentences, no hard words, no stories. "
        f"Each sentence contains the word {w['tibetan']} exactly once (or your correct word, if you "
        "gave one). Tibetan script only in the sentences. Give a simple English translation of each.\n"
        f"{retry}"
        'Respond with ONLY JSON: {"fits": true or false, "better_word": "<Tibetan or empty>", '
        '"sentences": [{"tibetan": "...", "english": "..."}, {"tibetan": "...", "english": "..."}]}'
    )


def last_answer(text: str) -> dict:
    """Melong's final JSON answer (it sometimes corrects itself mid-reply)."""
    return last_json(text, "sentences")


# Dictionary forms of verbs and describing words end in a suffix that
# sentences drop or change: རྒྱུག་པ (run) -> ང་རྒྱུག, སྐྱིད་པ -> སྐྱིད་པོ.
_SUFFIXES = ("པ", "བ", "པོ", "བོ", "མོ")


def stem(word: str) -> str:
    """The word without a final པ/བ/པོ/བོ/མོ syllable, if it has more than
    one syllable; otherwise the word itself."""
    parts = word.strip("་ ").split("་")
    if len(parts) > 1 and parts[-1] in _SUFFIXES:
        return "་".join(parts[:-1])
    return word.strip("་ ")


def uses_once(sentence: str, word: str) -> bool:
    """The sentence uses the word (or its stem) exactly once."""
    return sentence.count(word) == 1 or sentence.count(stem(word)) == 1


def problems(sentences: list[dict], word: str, avoid: str = "") -> list[str]:
    """What's wrong with the sentences; empty means keep them. [avoid] is
    a Tibetan word that turned out wrong and mustn't appear."""
    out = []
    if len(sentences) < 2:
        out.append("give exactly 2 sentences")
    for s in sentences[:2]:
        bo, en = (s.get("tibetan") or "").strip(), (s.get("english") or "").strip()
        if not en:
            out.append("every sentence needs an English translation")
        if not TIBETAN_ONLY.match(bo):
            out.append("use only Tibetan script in the Tibetan sentence")
        if not uses_once(bo, word):
            out.append(f"each sentence must contain {word} exactly once")
        if len(bo) > MAX_LETTERS:
            out.append("make the sentences much shorter: 2 to 5 words")
        if avoid and stem(avoid) != stem(word) and avoid not in word and avoid in bo:
            out.append(f"don't use {avoid}; it doesn't mean this")
    return sorted(set(out))


def generate(client: MonlamClient, w: dict) -> dict:
    problem = ""
    for attempt in range(2):
        try:
            data = last_answer(client._chat(prompt_for(w, problem)))
        except (ValueError, httpx.HTTPError):
            data = {}
        better = headword(str(data.get("better_word") or ""))
        fits = data.get("fits") is not False or not better or stem(better) == stem(w["tibetan"])
        word = w["tibetan"] if fits else better
        sentences = [
            {"tibetan": (s.get("tibetan") or "").strip(), "english": (s.get("english") or "").strip()}
            for s in (data.get("sentences") or []) if isinstance(s, dict)
        ][:2]
        found = problems(sentences, word, avoid="" if fits else w["tibetan"])
        if not found:
            return {**w, "status": "ok" if fits else "corrected", "fits": fits,
                    "better_word": "" if fits else better, "word_used": word, "sentences": sentences}
        problem = "; ".join(found)
    return {**w, "status": "failed", "fits": fits, "better_word": "" if fits else better,
            "word_used": word, "sentences": sentences, "problem": problem}


def apply_corrections(results: dict) -> int:
    """Where Melong gave a better word, it replaces ours in the catalog
    (data/vocab_translations.json). The old word is kept in
    `previous_tibetan`, and the word is flagged for the owner's review."""
    vocab = load_results()
    changed = 0
    for r in results.values():
        v = vocab.get(r["id"])
        if r["status"] != "corrected" or not v or not r.get("better_word"):
            continue
        if v.get("tibetan") == r["better_word"]:
            continue
        v.setdefault("previous_tibetan", v.get("tibetan", ""))
        v.setdefault("previous_method", v.get("method", ""))
        v.update(tibetan=r["better_word"], source="monlam_llm", method="melong_corrected")
        changed += 1
    if changed:
        save_results(vocab)
    return changed


def words_to_do() -> list[dict]:
    ctx = {r["id"]: r["context"] for r in csv.DictReader(CONTEXT.open(encoding="utf-8"), delimiter="\t")}
    return [
        {"id": r["id"], "english": r["english"], "category": r["category"],
         "tibetan": catalog_word(r), "context": ctx.get(r["id"], r["category"])}
        for r in sorted(load_results().values(), key=lambda r: (r["category"], r["english"].lower()))
        if r.get("tibetan")
    ]


def catalog_word(r: dict) -> str:
    """The word as it was when its sentences were written: a corrected word
    is written against the word Melong replaced."""
    return r.get("previous_tibetan") or r["tibetan"]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--only", help="comma-separated English words")
    parser.add_argument("--limit", type=int)
    parser.add_argument("--workers", type=int, default=4)
    parser.add_argument("--redo-failed", action="store_true")
    args = parser.parse_args()

    client = MonlamClient(monlam_key(), timeout=60)
    results = json.loads(OUT.read_text(encoding="utf-8")) if OUT.exists() else {}
    todo = words_to_do()
    if args.only:
        wanted = {x.strip().lower() for x in args.only.split(",")}
        todo = [w for w in todo if w["english"].lower() in wanted]
    else:
        todo = [w for w in todo if w["id"] not in results
                or (args.redo_failed and results[w["id"]]["status"] == "failed")]
    if args.limit:
        todo = todo[:args.limit]
    print(f"{len(todo)} words to write sentences for")

    lock, stop, done = threading.Lock(), threading.Event(), 0

    def work(w):
        return None if stop.is_set() else generate(client, w)

    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        futures = [pool.submit(work, w) for w in todo]
        for fut in as_completed(futures):
            try:
                r = fut.result()
            except (QuotaError, MelongUnavailable) as exc:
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
                    OUT.write_text(json.dumps(results, ensure_ascii=False, indent=1), encoding="utf-8")
            first = r["sentences"][0]["tibetan"] if r["sentences"] else "-"
            print(f"  {done:4d}/{len(todo)} {r['english'][:18]:18s} {r['status']:10s} {first}")
    OUT.write_text(json.dumps(results, ensure_ascii=False, indent=1), encoding="utf-8")
    by = {}
    for r in results.values():
        by[r["status"]] = by.get(r["status"], 0) + 1
    print(f"\n{len(results)} words with sentences so far: " + ", ".join(f"{k} {v}" for k, v in sorted(by.items())))
    print(f"Catalog: {apply_corrections(results)} words replaced by Melong's better word")


if __name__ == "__main__":
    main()
