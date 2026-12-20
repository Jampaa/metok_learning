"""Daily limits and the shipped catalog (no network, no Firestore)."""

from datetime import datetime, timezone

import catalog
import limits
from limits import Limit


def test_room_until_either_limit_is_reached():
    limit = Limit(per_account=60, everyone=300)
    assert limits.has_room(0, 0, limit)
    assert limits.has_room(59, 299, limit)
    assert not limits.has_room(60, 100, limit)
    assert not limits.has_room(0, 300, limit)  # new guest accounts don't get around it


def test_the_day_changes_at_midnight_in_india():
    assert limits.day_key(datetime(2026, 12, 21, 18, 29, tzinfo=timezone.utc)) == "2026-12-21"
    assert limits.day_key(datetime(2026, 12, 21, 18, 30, tzinfo=timezone.utc)) == "2026-12-22"


class Snap:
    def __init__(self, data):
        self._data = data
        self.exists = data is not None

    def to_dict(self):
        return self._data


class ConfigDb:
    def __init__(self, data):
        self._data = data

    def collection(self, _):
        return self

    def document(self, _):
        return self

    def get(self):
        return Snap(self._data)


def test_pause_switch():
    assert limits.scanning_on(ConfigDb(None))
    assert limits.scanning_on(ConfigDb({}))
    assert not limits.scanning_on(ConfigDb({"scanningOn": False}))
    # Paused wins before anything is counted.
    assert limits.refuse_scan(ConfigDb({"scanningOn": False}), "u", Limit(1, 1)) == limits.PAUSED


def test_catalog_entry_matches_what_the_app_shows():
    import json

    app = json.loads((catalog.RESULTS.parents[2] / "yonten/assets/data/catalog.json").read_text(encoding="utf-8"))
    for w in app["words"]:
        ours = catalog.entry(w["id"])
        assert ours and ours["tibetan"] == w["tibetan"], w["id"]
        assert ours["needsReview"] == w["needsReview"], w["id"]
    assert catalog.entry("not-a-word") is None
