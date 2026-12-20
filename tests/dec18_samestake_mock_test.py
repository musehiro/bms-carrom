#!/usr/bin/env python3
"""Dec 18 FINAL same-stake rule — mock mirror of SQL v7
(2026-12-18-same-stake-final-v7.sql, includes v6 high-stake):
different stakes never pair (any amount, 2p/4p/invite), same
stake pairs, high stake still refuses small-level/free-disc."""
import os, sys
from datetime import datetime, timezone
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mock_supabase as mock
PASS=FAIL=0
def check(name, ok, detail=""):
    global PASS, FAIL
    if ok: PASS+=1; print("PASS:", name)
    else: FAIL+=1; print("FAIL:", name, detail)
def reset():
    mock.STATE.queue.clear(); mock.STATE.matches.clear()
    mock.STATE.profiles.clear(); mock.STATE.invites.clear()
def queue(pid, level, stake, mode="2p", disc="striker10"):
    mock.STATE.profiles[pid]={"id":pid,"coins":10_000_000,
        "xp":(level-1)*500,"owned_strikers":[disc],"equipped_striker":disc}
    mock.STATE.queue[pid]={"id":pid,"display_name":pid,"level":level,
        "table":2,"stake":stake,"mode":mode,
        "created_at":datetime.now(timezone.utc).isoformat()}

for a_stake,b_stake in [(100,250),(999,1000),(5000,15000),(0,100)]:
    reset(); queue("a",5,a_stake); queue("b",5,b_stake)
    check(f"different stakes {a_stake} vs {b_stake} refused",
          mock.find_match_impl("2p",False,"a").get("matched") is False
          and mock.find_match_impl("2p",False,"b").get("matched") is False)
reset(); queue("a",5,250); queue("b",7,250)
r=mock.find_match_impl("2p",False,"a")
check("same stake 250 pairs, both carry 250", r.get("matched") is True
      and all(p["stake"]==250 for p in r["players"]), str(r))
reset(); queue("a",20,15000,disc="striker10"); queue("b",45,15000,disc="striker20")
check("high same stake qualified pairs",
      mock.find_match_impl("2p",False,"a").get("matched") is True)
reset(); queue("a",3,15000,disc="striker01"); queue("b",38,15000,disc="striker15")
check("high same stake small/free refused",
      mock.find_match_impl("2p",False,"a").get("matched") is False)
reset()
for i,st in enumerate((10000,10000,10000,5000)):
    queue(f"p{i}",25,st,mode="4p",disc="striker13")
check("4p one different stake refused",
      mock.find_match_impl("4p",False,"p0").get("matched") is False)
# invite: different stake row refused, same stake forms
def invite(stake_b):
    reset()
    for pid in ("a","b"):
        mock.STATE.profiles[pid]={"id":pid,"coins":10_000_000,"xp":24*500,
            "owned_strikers":["striker13"],"equipped_striker":"striker13"}
    mock.STATE.invites.append({"group_id":"g1","from_id":"a","from_name":"a",
        "to_id":"b","to_name":"b","mode":"2p","stake":stake_b,
        "status":"accepted","created_at":datetime.now(timezone.utc).isoformat()})
    # inviter stake is the row stake in this schema; simulate a
    # tampered second row via a 4p group below for the refusal.
    return mock.create_match_from_invites_impl("g1")
r=invite(5000)
check("invite same stake forms, both 5000", r.get("ok") is True
      and all(p["stake"]==5000 for p in r["players"]), str(r))
reset()
for pid in ("a","b","c"):
    mock.STATE.profiles[pid]={"id":pid,"coins":10_000_000,"xp":24*500,
        "owned_strikers":["striker13"],"equipped_striker":"striker13"}
now=datetime.now(timezone.utc).isoformat()
mock.STATE.invites.append({"group_id":"g2","from_id":"a","from_name":"a",
    "to_id":"b","to_name":"b","mode":"4p","stake":5000,"status":"accepted","created_at":now})
mock.STATE.invites.append({"group_id":"g2","from_id":"a","from_name":"a",
    "to_id":"c","to_name":"c","mode":"4p","stake":9000,"status":"accepted","created_at":now})
r=mock.create_match_from_invites_impl("g2")
check("invite different stake refused", r.get("ok") is False
      and "Different stake" in r.get("error",""), str(r))
print(f"RESULT dec18_samestake_mock {PASS}/{PASS+FAIL}")
sys.exit(0 if FAIL==0 else 1)
