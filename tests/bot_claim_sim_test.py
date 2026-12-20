#!/usr/bin/env python3
"""Bot uniqueness simulation (user Dec 15 10:57).

Mirrors supabase/migrations/2026-12-15-bot-identity-claims.sql
semantics against SQLite: bot_claims.bot_index is PRIMARY KEY,
claim = INSERT ... ON CONFLICT DO NOTHING walking a shuffled
preference order, expired claims swept, -1 when all 40 busy.

Cases:
1. Two CONCURRENT claims racing for the same single free bot:
   exactly one wins it, the other gets no bot (-1).
2. Full pool: all 40 claimed -> next player gets -1 (no bot).
3. Release frees the identity for a later player.
4. Expired claim (crashed match) is swept and re-claimable.
"""
import sqlite3
import threading
import time

DB = "file:botclaim?mode=memory&cache=shared"


def connect():
    con = sqlite3.connect(DB, uri=True, timeout=10)
    con.execute("PRAGMA journal_mode=WAL")
    return con


def setup():
    con = connect()
    con.execute("DROP TABLE IF EXISTS bot_claims")
    con.execute(
        "CREATE TABLE bot_claims (bot_index INTEGER PRIMARY KEY "
        "CHECK (bot_index >= 0 AND bot_index < 40), holder TEXT NOT NULL, "
        "expires_at REAL NOT NULL)"
    )
    con.commit()
    return con


def claim(con, holder, order):
    now = time.time()
    row = con.execute(
        "SELECT bot_index FROM bot_claims WHERE holder=? AND expires_at>?",
        (holder, now),
    ).fetchone()
    if row:
        return row[0]
    con.execute("DELETE FROM bot_claims WHERE expires_at<=?", (now,))
    for idx in order:
        if idx < 0 or idx >= 40:
            continue
        cur = con.execute(
            "INSERT INTO bot_claims VALUES (?,?,?) ON CONFLICT(bot_index) DO NOTHING",
            (idx, holder, now + 45 * 60),
        )
        if cur.rowcount == 1:
            con.commit()
            return idx
    con.commit()
    return -1


def release(con, holder, idx):
    cur = con.execute(
        "DELETE FROM bot_claims WHERE bot_index=? AND holder=?", (idx, holder)
    )
    con.commit()
    return cur.rowcount == 1


fails = 0


def check(name, cond, detail=""):
    global fails
    print(("PASS" if cond else "FAIL"), name, detail)
    if not cond:
        fails += 1


# 1. Concurrent race for the same bot (only #7 free).
con = setup()
now = time.time()
for i in range(40):
    if i != 7:
        con.execute("INSERT INTO bot_claims VALUES (?,?,?)", (i, f"busy{i}", now + 2700))
con.commit()
results = {}


def racer(name):
    c = connect()
    results[name] = claim(c, name, [7])
    c.close()


threads = [threading.Thread(target=racer, args=(n,)) for n in ("alice", "bob")]
for t in threads:
    t.start()
for t in threads:
    t.join()
check("concurrent same-bot: exactly one winner",
      sorted(results.values()) == [-1, 7], str(results))

# 2. Full pool -> no bot.
con = setup()
for i in range(40):
    got = claim(con, f"player{i}", list(range(40)))
    assert got == i, (i, got)
check("full pool: 41st player gets no bot", claim(con, "late", list(range(40))) == -1)
check("full pool: all 40 distinct",
      con.execute("SELECT COUNT(DISTINCT bot_index) FROM bot_claims").fetchone()[0] == 40)

# 3. Release frees it for a later player.
check("release works", release(con, "player5", 5))
check("released bot claimable later", claim(con, "late", [5]) == 5)
check("other holder cannot release", not release(con, "player9", 5))

# 4. Expired claim swept (crashed match does not lock forever).
con.execute("UPDATE bot_claims SET expires_at=? WHERE bot_index=5", (time.time() - 1,))
con.commit()
check("expired claim re-claimable", claim(con, "newcomer", [5]) == 5)

# 5. Re-claim by same holder returns held identity (no double).
check("same holder re-claim stable", claim(con, "newcomer", [1, 2, 3]) == 5)

print("ALL PASS" if fails == 0 else f"{fails} FAILURES")
raise SystemExit(0 if fails == 0 else 1)
