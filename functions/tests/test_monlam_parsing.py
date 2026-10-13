"""Parsing Monlam's dictionary and chat replies (no network)."""

import pytest

from monlam import MelongUnavailable, _answer, _chat_text, _json_in, headword


@pytest.mark.parametrize("text, word", [
    ("n. ཀུ་ཤུ།", "ཀུ་ཤུ"),
    ("དཀར་ཡོལ། cup; chinaware", "དཀར་ཡོལ"),
    ("xx. ཀྲེ་ཀྲི་དོམ་ཕྲུག = གསོབ་བརྒྱངས་པའི་དོམ་གཟུགས", "ཀྲེ་ཀྲི་དོམ་ཕྲུག"),
    ("n. 1. ཅོག་ཙེ། མདུན་ཅོག 2. དགུ་ཟླ།", "ཅོག་ཙེ"),
    ("math. edu. དགུ་མཐའ། རེའུ་མིག", "དགུ་མཐའ"),
    ("n. ཀཿ གྲི། ཁཿ གྲི་ཆུང་།", "གྲི"),  # list markers aren't words
    ("n. (ལྕགས་རིགས་ཀྱི།) ཁོག་ལྡིར།", "ཁོག་ལྡིར"),  # nor are notes in brackets
    ("ལྕགས་སྙུག = སྙུག་རྩེ", "ལྕགས་སྙུག"),
    ("apple ཀུ་ཤུ fruit", "ཀུ་ཤུ"),
    ("no Tibetan here", ""),
    ("", ""),
])
def test_headword(text, word):
    assert headword(text) == word


def test_chat_reply_formats():
    assert _chat_text({"response": '{"tibetan": "x"}'}) == '{"tibetan": "x"}'
    assert _chat_text({"service_request": {"status": "completed"},
                       "response_payload": {"choices": [{"message": {"content": "hi"}}]}}) == "hi"
    assert _chat_text({"service_request": {"status": "completed"},
                       "response_payload": {"response": "hi"}}) == "hi"


def test_failed_chat_is_melong_unavailable_not_a_blank_answer():
    with pytest.raises(MelongUnavailable):
        _chat_text({"service_request": {"id": "1", "status": "failed"}, "response_payload": None})


def test_json_in_tolerates_fences():
    assert _json_in('```json\n{"tibetan": "ཆུ"}\n```') == {"tibetan": "ཆུ"}
    assert _json_in("nothing") == {}


def test_answer_accepts_json_or_a_bare_word():
    assert _answer('{"tibetan": "ཟས་ཐུར།"}') == "ཟས་ཐུར།"
    assert _answer("ཟས་ཐུར།") == "ཟས་ཐུར།"
    assert _answer('{"tibetan": null}') == ""
    assert _answer('{"other": 1}') == ""


def test_last_answer_takes_melongs_final_correction():
    from generate_sentences import last_answer, problems
    text = ('{"fits": false, "sentences": [{"tibetan": "a"}]} Wait, wrong.\n'
            '```json\n{"fits": false, "better_word": "x", "sentences": [{"tibetan": "b", "english": "B"}]}\n```')
    assert last_answer(text)["better_word"] == "x"
    assert last_answer("no json") == {}
    # A sentence must use the word once, in Tibetan script, with English.
    assert problems([{"tibetan": "ང་ལ་ཆུ་དགོས།", "english": "I need water."}] * 2, "ཆུ") == []
    assert problems([{"tibetan": "ང་ལ་དགོས།", "english": ""}] * 2, "ཆུ") == [
        "each sentence must contain ཆུ exactly once", "every sentence needs an English translation"]


def test_verbs_match_by_stem():
    from generate_sentences import stem, uses_once
    assert stem("རྒྱུག་པ") == "རྒྱུག"
    assert stem("སྐྱིད་པ") == "སྐྱིད"
    assert stem("ཀུ་ཤུ") == "ཀུ་ཤུ"
    assert stem("ཆུ") == "ཆུ"
    assert uses_once("ང་རྒྱུག་གི་ཡོད།", "རྒྱུག་པ")
    assert uses_once("ང་སྐྱིད་པོ་ཡོད།", "སྐྱིད་པ")
    assert not uses_once("ང་ལ་དགོས།", "ཆུ")


def test_answer_takes_melongs_last_word_after_a_correction():
    text = ('{"tibetan": "པགས་པ་བཤུ་བྱེད།" }\n\nWait, that\'s not quite right...\n\n'
            '{"tibetan": "ཀུ་ཤུ།" }  is still the best.')
    assert _answer(text) == "ཀུ་ཤུ།"
