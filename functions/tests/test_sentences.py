"""Sentence rules (D64, D66): approval, Monlam-only audio, seed checks."""

import json
from pathlib import Path

import pytest

import sentences

APPLE = {"id": "apple", "english": "apple", "tibetan": "ཀུ་ཤུ", "verified": True, "source": "owner"}
DOOR = {"id": "door", "english": "door", "tibetan": "སྒོ", "verified": False}
VOCAB = {"apple": APPLE, "door": DOOR}

# Test fixtures, not Tibetan sentences: the verified word in Latin filler.
OK = {"id": "apple-1", "wordId": "apple", "english": "x", "tibetan": "AA ཀུ་ཤུ BB",
      "approved": True, "source": "owner"}


def make_audio(calls):
    def make(tibetan):
        calls.append(tibetan)
        return "https://a/s.wav"
    return make


def test_cached_audio_is_returned_without_generating():
    calls = []
    assert sentences.audio_url({**OK, "audioUrl": "u"}, make_audio(calls), has_voice=True) == "u"
    assert calls == []


def test_approved_sentence_gets_monlam_audio_once():
    calls = []
    assert sentences.audio_url(OK, make_audio(calls), has_voice=True) == "https://a/s.wav"
    assert calls == ["AA ཀུ་ཤུ BB"]


@pytest.mark.parametrize("doc", [
    {**OK, "approved": False},
    {**OK, "approved": "true"},
    {**OK, "tibetan": "  "},
])
def test_unapproved_sentence_is_never_spoken(doc):
    calls = []
    with pytest.raises(sentences.NotApproved):
        sentences.audio_url(doc, make_audio(calls), has_voice=True)
    assert calls == []


def test_missing_sentence():
    with pytest.raises(sentences.NotFound):
        sentences.audio_url(None, make_audio([]), has_voice=True)


def test_no_monlam_means_no_audio_never_a_stub():
    calls = []
    with pytest.raises(sentences.NoVoice):
        sentences.audio_url(OK, make_audio(calls), has_voice=False)
    assert calls == []


def test_monlam_failure_is_no_voice():
    def boom(tibetan):
        raise RuntimeError("quota")
    with pytest.raises(sentences.NoVoice):
        sentences.audio_url(OK, boom, has_voice=True)


def test_validate_accepts_a_good_file():
    assert sentences.validate([OK, {"id": "d", "wordId": "apple", "english": "x", "approved": False}], VOCAB) == []


@pytest.mark.parametrize("bad, problem", [
    ({**OK, "source": "gemini"}, "source 'owner'"),
    ({**OK, "tibetan": ""}, "no Tibetan"),
    ({**OK, "wordId": "door"}, "isn't verified"),
    ({**OK, "wordId": "cat"}, "unknown wordId"),
    ({**OK, "tibetan": "AA BB"}, "exactly once"),
    ({**OK, "tibetan": "ཀུ་ཤུ ཀུ་ཤུ"}, "exactly once"),
    ({**OK, "approved": False}, "unapproved Tibetan"),
    ({**OK, "english": ""}, "no English"),
])
def test_validate_catches_problems(bad, problem):
    assert any(problem in p for p in sentences.validate([bad], VOCAB))


def test_word_form_can_differ_from_the_dictionary():
    s = {**OK, "tibetan": "AA ཀུ་ཤུའི BB", "word": "ཀུ་ཤུའི"}
    assert sentences.validate([s], VOCAB) == []


def test_the_bundled_seed_file_is_valid():
    root = Path(__file__).resolve().parents[2] / "yonten" / "assets" / "data"
    items = json.loads((root / "sentences_seed.json").read_text(encoding="utf-8"))["sentences"]
    vocab = {v["id"]: v for v in json.loads((root / "vocab_seed.json").read_text(encoding="utf-8"))["vocab"]}
    assert sentences.validate(items, vocab) == []
