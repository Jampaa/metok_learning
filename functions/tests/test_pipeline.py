"""Pipeline rules, with every outside service faked (no network)."""

import pytest

import pipeline
from monlam import StubTts, extract_tibetan, is_clean
from pipeline import Vision


class Fake:
    def __init__(self, vision, vocab=None, dictionary=None, llm=None, catalog=None):
        self._vision = vision
        self.vocab = dict(vocab or {})
        self._dictionary = dictionary
        self._llm = llm
        self._catalog = dict(catalog or {})
        self.monlam_calls = 0

    def vision(self, image):
        return self._vision

    def get_vocab(self, wid):
        return self.vocab.get(wid)

    def catalog(self, wid):
        return self._catalog.get(wid)

    def save_vocab(self, wid, doc):
        self.vocab[wid] = doc

    def dictionary(self, english, category):
        self.monlam_calls += 1
        if isinstance(self._dictionary, Exception):
            raise self._dictionary
        return self._dictionary

    def llm_translate(self, english, category):
        return self._llm


NOW = lambda: "now"  # noqa: E731
APPLE = Vision("apple", "food", 0.93, True)


def run(fake):
    return pipeline.identify(b"jpeg", fake, now=NOW)


def test_low_confidence_retries():
    assert run(Fake(Vision("apple", "food", 0.4, True)))["status"] == "retry"


def test_not_kid_safe_retries_even_when_confident():
    r = run(Fake(Vision("knife", "kitchen", 0.99, False)))
    assert r == {"status": "retry", "reason": "not_kid_safe"}


def test_known_catalog_word_is_returned_and_not_rebuilt():
    fake = Fake(APPLE, vocab={"apple": {"english": "apple", "tibetan": "ཀུ་ཤུ", "verified": True, "audioUrl": "u"}},
                dictionary="SHOULD NOT BE CALLED")
    r = run(fake)
    assert r["status"] == "found"
    assert r["word"]["tibetan"] == "ཀུ་ཤུ"
    assert r["word"]["audioUrl"] == "u"


def test_new_word_from_dictionary_is_verified_and_shown_before_its_sound():
    fake = Fake(APPLE, dictionary="ཀུ་ཤུ")
    r = run(fake)
    assert r["word"] == {"id": "apple", "english": "apple", "tibetan": "ཀུ་ཤུ", "phonetic": "",
                         "verified": True, "audioUrl": None, "category": "food",
                         "needsReview": False}
    assert fake.vocab["apple"]["source"] == "monlam_dictionary"


def test_melong_word_is_shown_and_flagged():
    """Owner's rule (D74, revising D36): a Melong translation is shown,
    marked needsReview."""
    fake = Fake(APPLE, dictionary=None, llm="ཀུ་ཤུ")
    r = run(fake)
    assert r["status"] == "found"
    assert r["word"]["tibetan"] == "ཀུ་ཤུ"
    assert r["word"]["verified"] is True
    assert r["word"]["needsReview"] is True
    assert fake.vocab["apple"]["source"] == "monlam_llm"
    assert fake.vocab["apple"]["needsReview"] is True


def test_tibetan_from_anywhere_else_is_never_sent():
    fake = Fake(APPLE, vocab={"apple": {"english": "apple", "tibetan": "x", "source": "gemini"}})
    r = run(fake)
    assert r["word"]["tibetan"] == ""
    assert r["word"]["verified"] is False


SCANNED = {"english": "apple", "tibetan": "", "category": "fruits", "source": "none"}


def test_ensure_word_looks_up_monlam_once_and_saves():
    fake = Fake(APPLE, vocab={"apple": SCANNED}, dictionary="ཀུ་ཤུ")
    doc = pipeline.ensure_word("apple", fake, now=NOW)
    assert doc["tibetan"] == "ཀུ་ཤུ" and fake.vocab["apple"]["source"] == "monlam_dictionary"
    assert pipeline.ensure_word("apple", fake, now=NOW)["tibetan"] == "ཀུ་ཤུ"
    assert fake.monlam_calls == 1


def test_ensure_word_keeps_what_it_had_when_monlam_has_nothing():
    fake = Fake(APPLE, vocab={"thing": {"english": "thing", "tibetan": "", "category": "home"}})
    doc = pipeline.ensure_word("thing", fake, now=NOW)
    assert doc["tibetan"] == ""
    assert fake.vocab["thing"]["category"] == "home"


def test_a_client_cannot_add_a_word():
    """D81: only a scan or our catalog creates a word everyone shares."""
    fake = Fake(APPLE, dictionary="ཀུ་ཤུ")
    with pytest.raises(pipeline.UnknownWord):
        pipeline.ensure_word("something-rude", fake, now=NOW)
    assert fake.vocab == {} and fake.monlam_calls == 0


def test_catalog_word_is_used_before_monlam():
    ours = {"english": "apple", "tibetan": "ཀུ་ཤུ", "source": "monlam_dictionary", "verified": True}
    fake = Fake(APPLE, catalog={"apple": ours}, dictionary="SHOULD NOT BE CALLED")
    assert run(fake)["word"]["tibetan"] == "ཀུ་ཤུ"
    assert pipeline.ensure_word("apple", fake, now=NOW)["tibetan"] == "ཀུ་ཤུ"
    assert fake.monlam_calls == 0 and fake.vocab["apple"]["tibetan"] == "ཀུ་ཤུ"


def test_word_scanned_during_an_outage_is_looked_up_again():
    fake = Fake(APPLE, dictionary=RuntimeError("down"))
    assert run(fake)["word"]["tibetan"] == ""
    assert fake.vocab["apple"]["english"] == "apple"
    fake._dictionary = "ཀུ་ཤུ"  # Monlam is back
    assert run(fake)["word"]["tibetan"] == "ཀུ་ཤུ"


def test_dictionary_outage_falls_back_to_llm():
    fake = Fake(APPLE, dictionary=RuntimeError("down"), llm="ཀུ་ཤུ")
    r = run(fake)
    assert r["word"]["tibetan"] == "ཀུ་ཤུ" and r["word"]["needsReview"] is True


def test_unknown_word_still_counts_as_found_in_english():
    r = run(Fake(Vision("whisk", "kitchen", 0.9, True)))
    assert r["word"]["english"] == "whisk"
    assert r["word"]["tibetan"] == ""


def test_reviewed_flag_from_the_spec_also_counts_as_verified():
    fake = Fake(APPLE, vocab={"apple": {"english": "apple", "tibetan": "ཀུ་ཤུ", "reviewed": True}})
    assert run(fake)["word"]["verified"] is True


def test_normalize_key():
    assert pipeline.normalize_key("  Teddy  Bear ") == "teddy-bear"
    assert pipeline.normalize_key("!!!") == "thing"


def test_monlam_helpers():
    assert extract_tibetan("apple ཀུ་ཤུ fruit") == "ཀུ་ཤུ"
    assert is_clean("ཀུ་ཤུ apple")
    assert not is_clean("n. 1. ཀུ་ཤུ 2. ...")


def test_stub_tts_is_a_wav():
    assert StubTts().synthesize("ཀ")[:4] == b"RIFF"


def test_gemini_falls_back_only_when_busy(monkeypatch):
    from google.genai import errors
    import gemini_vision

    calls = []

    def fake_ask(self, model, image):
        calls.append(model)
        if model == "main":
            raise errors.ServerError(503, {"error": {"message": "busy", "status": "UNAVAILABLE"}}, None)
        return Vision("cup", "kitchen", 0.9, True)

    monkeypatch.setattr(gemini_vision.GeminiVision, "_ask", fake_ask)
    v = gemini_vision.GeminiVision("k", "main", "backup")
    assert v(b"x").english == "cup"
    assert calls == ["main", "backup"]


def test_gemini_does_not_fall_back_on_bad_request(monkeypatch):
    from google.genai import errors
    import gemini_vision
    import pytest

    def fake_ask(self, model, image):
        raise errors.ClientError(400, {"error": {"message": "bad", "status": "INVALID_ARGUMENT"}}, None)

    monkeypatch.setattr(gemini_vision.GeminiVision, "_ask", fake_ask)
    with pytest.raises(errors.ClientError):
        gemini_vision.GeminiVision("k", "main", "backup")(b"x")
