#!/usr/bin/env python3
"""Dec 18 CORRECTED high-stake rule — mock find_match mirror test.

Mirrors supabase/migrations/
2026-12-18-find-match-high-stake-big-level-paid-disc.sql (v6,
superseding the same-day any-level v5) through
tests/mock_supabase.py find_match_impl:
  * stake >= 1000 (high stake): BOTH sides must qualify — profile
    level >= 20 (xp/500+1) AND an owned paid disc equipped
    (striker02..20 / legacy paid; free classic/striker01 never).
    Among qualified players there is no level window.
  * stake < 1000: +-2 window, +-4 widened, far levels refuse,
    discs not judged
  * p_strict (SAME LEVEL): same level only; at high stake both
    sides must also qualify
  * unequal stakes never pair, high or not
Run: python3 tests/dec18_highstake_mock_test.py
"""
import os
import sys
from datetime import datetime, timezone

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mock_supabase as mock

PASS = 0
FAIL = 0


def check(name, ok, detail=""):
    global PASS, FAIL
    if ok:
        PASS += 1
        print("PASS:", name)
    else:
        FAIL += 1
        print("FAIL:", name, detail)


def reset():
    mock.STATE.queue.clear()
    mock.STATE.matches.clear()
    mock.STATE.profiles.clear()


def queue(pid, level, stake, mode="2p", table=2, disc="striker10",
          owned=None, xp_level=None):
    if owned is None:
        owned = [disc]
    mock.STATE.profiles[pid] = {
        "id": pid, "coins": 10_000_000,
        "xp": ((xp_level if xp_level is not None else level) - 1) * 500,
        "owned_strikers": owned, "equipped_striker": disc,
    }
    mock.STATE.queue[pid] = {
        "id": pid, "display_name": pid, "level": level, "table": table,
        "stake": stake, "mode": mode,
        "created_at": datetime.now(timezone.utc).isoformat(),
    }


for stake in (1000, 5000, 80000, 300000):
    reset()
    queue("a", 20, stake, disc="striker10")
    queue("b", 45, stake, disc="striker20")
    res = mock.find_match_impl("2p", False, "a")
    check(f"high stake {stake}: qualified Lv20 pairs qualified Lv45",
          res.get("matched") is True
          and sorted(p["level"] for p in res["players"]) == [20, 45]
          and sorted(p["striker"] for p in res["players"])
          == ["striker10", "striker20"], str(res))

reset()
queue("a", 3, 15000, disc="striker01")
queue("b", 38, 15000, disc="striker15")
check("high stake: Lv3 free vs Lv38 paid refuses (a calls)",
      mock.find_match_impl("2p", False, "a").get("matched") is False)
check("high stake: Lv3 free vs Lv38 paid refuses (b calls)",
      mock.find_match_impl("2p", False, "b").get("matched") is False
      and len(mock.STATE.queue) == 2)

reset()
queue("a", 30, 5000, disc="striker01")
queue("b", 30, 5000, disc="striker15")
check("high stake: Lv30 with free disc refuses",
      mock.find_match_impl("2p", False, "a").get("matched") is False)
reset()
queue("a", 30, 5000, disc="classic")
queue("b", 30, 5000, disc="diamond")
check("high stake: Lv30 classic vs Lv30 diamond refuses",
      mock.find_match_impl("2p", False, "a").get("matched") is False)

reset()
queue("a", 30, 5000, disc="striker15", owned=["striker01"])
queue("b", 30, 5000, disc="striker15")
check("high stake: equipped-but-not-owned paid disc refuses",
      mock.find_match_impl("2p", False, "a").get("matched") is False)

reset()
queue("a", 40, 5000, disc="striker15", xp_level=3)
queue("b", 40, 5000, disc="striker15")
check("high stake: claimed Lv40 / profile Lv3 refuses",
      mock.find_match_impl("2p", False, "a").get("matched") is False)

reset()
queue("a", 25, 5000, disc="golden")
queue("b", 21, 5000, disc="ivory")
check("high stake: legacy paid discs qualify",
      mock.find_match_impl("2p", False, "a").get("matched") is True)

reset()
for i, lv in enumerate((20, 25, 30, 45)):
    queue(f"p{i}", lv, 10000, mode="4p", disc=f"striker{10 + i}")
res = mock.find_match_impl("4p", False, "p0")
check("high stake 4p: qualified 20/25/30/45 form one match",
      res.get("matched") is True and len(res["players"]) == 4, str(res))
reset()
for i, lv in enumerate((20, 25, 30, 10)):
    queue(f"p{i}", lv, 10000, mode="4p", disc=f"striker{10 + i}")
check("high stake 4p: one Lv10 seat refuses the room",
      mock.find_match_impl("4p", False, "p0").get("matched") is False)

reset()
queue("a", 1, 999, table=1, disc="striker01")
queue("b", 10, 999, table=1, disc="striker01")
check("stake 999: Lv1 vs Lv10 refuses",
      mock.find_match_impl("2p", False, "a").get("matched") is False)
check("stake 999 widened: Lv1 vs Lv10 pairs (Dec30 same stake any level)",
      mock.find_match_impl("2p", True, "a").get("matched") is True)
reset()
queue("a", 5, 500, table=1, disc="striker01")
queue("b", 7, 500, table=1, disc="striker01")
check("stake 500: Lv5 vs Lv7 free discs pair inside +-2",
      mock.find_match_impl("2p", False, "a").get("matched") is True)

reset()
queue("a", 25, 50000, disc="striker12")
queue("b", 29, 50000, disc="striker12")
check("strict high stake: Lv25 vs Lv29 refuses",
      mock.find_match_impl("2p", False, "a", strict=True).get("matched") is False)
reset()
queue("a", 25, 50000, disc="striker12")
queue("b", 25, 50000, disc="striker14")
check("strict high stake: qualified Lv25 vs Lv25 pairs",
      mock.find_match_impl("2p", False, "a", strict=True).get("matched") is True)
reset()
queue("a", 5, 50000, disc="striker12")
queue("b", 5, 50000, disc="striker12")
check("strict high stake: Lv5 vs Lv5 refuses (not big level)",
      mock.find_match_impl("2p", False, "a", strict=True).get("matched") is False)
reset()
queue("a", 5, 500, table=1, disc="striker01")
queue("b", 5, 500, table=1, disc="striker01")
check("strict small stake: Lv5 vs Lv5 pairs",
      mock.find_match_impl("2p", False, "a", strict=True).get("matched") is True)

reset()
queue("a", 30, 5000, disc="striker15")
queue("b", 40, 6000, disc="striker15")
check("high stake unequal stakes never pair",
      mock.find_match_impl("2p", False, "a").get("matched") is False
      and len(mock.STATE.queue) == 2)

print(f"RESULT pass={PASS} fail={FAIL}")
sys.exit(1 if FAIL else 0)
