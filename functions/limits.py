"""Daily limits, so nobody can use up the Gemini or Monlam credit
(DECISIONS.md D82).

Two things are counted per day (India time), for each account and for
everyone together:
  scans   photos sent to Gemini
  monlam  Monlam calls started by the app (lookups and new sounds)

The total for everyone is what protects the budget: guest accounts are free
to make, so a per-account limit alone can be walked around. Counts live in
`usage/{day}` and `usage/{day}/accounts/{uid}`, and the on/off switch for
scanning in `system/config.scanningOn`. Clients can't read or write either.
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timedelta, timezone

INDIA = timezone(timedelta(hours=5, minutes=30))

# Reasons sent to the app, which shows "Yonten needs a rest".
LIMIT = "limit"
PAUSED = "paused"


@dataclass(frozen=True)
class Limit:
    per_account: int
    everyone: int


def day_key(now: datetime | None = None) -> str:
    return (now or datetime.now(timezone.utc)).astimezone(INDIA).date().isoformat()


def has_room(used_by_account: int, used_by_everyone: int, limit: Limit) -> bool:
    return used_by_account < limit.per_account and used_by_everyone < limit.everyone


def _count(snap, kind: str) -> int:
    return int((snap.to_dict() or {}).get(kind, 0)) if snap.exists else 0


def take(db, kind: str, uid: str, limit: Limit, *, now: datetime | None = None) -> bool:
    """Counts one use of `kind`. False, and nothing counted, when the
    account or everyone together has reached today's limit. A transaction,
    so requests at the same moment can't slip past the limit."""
    from google.cloud.firestore import transactional

    day = db.collection("usage").document(day_key(now))
    account = day.collection("accounts").document(uid)

    @transactional
    def run(tx) -> bool:
        everyone = _count(day.get(transaction=tx), kind)
        mine = _count(account.get(transaction=tx), kind)
        if not has_room(mine, everyone, limit):
            return False
        tx.set(day, {kind: everyone + 1}, merge=True)
        tx.set(account, {kind: mine + 1}, merge=True)
        return True

    return run(db.transaction())


def scanning_on(db) -> bool:
    """The admin's pause switch. On unless it was switched off."""
    snap = db.collection("system").document("config").get()
    return not snap.exists or (snap.to_dict() or {}).get("scanningOn", True) is not False


def refuse_scan(db, uid: str, limit: Limit) -> str | None:
    """Why this scan can't go ahead (PAUSED or LIMIT), or None after
    counting it. Called before Gemini, so a refused scan costs nothing."""
    if not scanning_on(db):
        return PAUSED
    return None if take(db, "scans", uid, limit) else LIMIT
