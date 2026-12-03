# Carrom v10.1 look pass — segment-by-segment checklist vs the reference video

Reference: `~/workspace/carrom-prep/reference/screen-video-study-2026-12-03.md` §1
(source `screen-20261202-211327.mp4`, 22 min 11 s) and the key frames under
`~/workspace/carrom-prep/reference/key/`. Method: walk the video start to end;
for every segment check BOTH (a) the FEATURES in the video are in our build
and (b) the LOOK matches. Our renders: `~/workspace/carrom-prep/v101-renders/lookpass/`
(plus the workers' renders in `../home/`, `../launch/`, `../match/`, `../windows/`).

Verdicts: MATCH = feature + look both present. PARTIAL = present with a
deliberate difference or a noted gap. GAP = missing (honest, not faked).
"Deliberate" = the user's own standing decision or study §7 DO NOT COPY.

| # | Video segment | What the video shows | What our build shows | Verdict |
|---|---|---|---|---|
| 1 | 00:00–00:12 Login | Google account chooser + login wall: FB / Guest / Google Play buttons, language grid, MINICLIP logo (k_5, k_40) | No login wall — deliberate (user decision; study §7: no-registration entry, straight to home). Our entry screen keeps the login screen's look: logo, language grid, benefit heading, 3 chunky buttons, legal line (`entry.png` vs k_5; fix (g) centres the stack) | DELIBERATE DIFFERENCE — no account wall |
| 2 | 00:43–01:10 Splash / "Connecting…" | Logo centre, spinner + "Connecting…", rotating tip line, MINICLIP logo | `loading-720x1280.png`: BMS CARROM logo + crown, "LOADING GAME", progress bar, "Starting…" + rotating tip line | MATCH (own branding) |
| 3 | 01:10–01:20 Home (first-run) | Top bar (avatar, gear, mail, gem + coin pills), 3 tiles, logo + arrow at Play Disc Pool, 3 mode buttons with tilted board art, SPIN + chest, 5-tab nav (k_70, k_679) | `home.png`: top bar, 4 tiles (Free Rewards / Free Coins / Leaderboards / Lucky Shot), BMS logo, mode buttons with tilted board art, SPIN + chest, 5-tab nav | MATCH (richer: extra tile, BMS PASS banner, more modes) |
| 4 | 01:20–01:35 Tutorial | Empty board, "Drag the slider to select where you want to place the striker", "Drag to position", one striker on the baseline, wooden slider (k_80) | Same texts verbatim (`scripts/match.gd` ~4013–4044), same board/slider | MATCH (text verified in code; no fresh tutorial render taken — it shows on first match only) |
| 5 | 01:35–01:50 VS (Disc Pool 1v1) | Deep red, stage badge, Bm VS Lakshmi, tip + "Disc Pool" (k_100) | `vs.png`: big 440×150 badge, blue avatars with gold initials, VS row, tip, mode label | MATCH (fix (i)) |
| 6 | 01:50–07:50 Disc Pool 1v1 match | Top bar avatars + pocketed counts + pot 400, mid-brown board, black pockets, slider, glowing chat + menu buttons, rule tooltips, dotted aim + arrow, "Slow Connection" toast (k_260, k_470) | `midmatch-discpool.png`, `quickchat.png`: same structure; tooltips verbatim; aim line + arrow; toast pill top-centre | MATCH. Noted difference: the video's slow-connection toast sits at the bottom; ours is a top-centre pill (behaviour-adjacent, not changed) |
| 7 | 07:50–08:05 Coin Rewards | Orange ribbon, 400 + 120 bonus, bar 30/50/75/100/75/50/30, "%" pointer, green Collect + AD (k_472) | `coin-rewards.png`: plain numbers, one continuous bar, "%" only under the landed 100, Collect + AD | MATCH (fix (d)). Minor: ours is an opaque window panel; the video's floats over the dimmed board with no window chrome |
| 8 | 08:05–09:20 Township playable interstitial | Third-party playable ad, 30 s countdown badge bottom-left, NO close X (k_490, k_520, k_550) | No real interstitial serves in this build (W7 owns ad wiring). Coin Rewards Collect calls `Ads.show_rewarded` (wired; placeholder in this build) | GAP — no real ad serves yet (W7 scope). The creative itself must never be copied (§7); our interstitials must always show a clear close/skip |
| 9 | 09:31–09:50 Win flow | Winner screen (badge, "Winner" above winner avatar, add-friend badge on opponent), coins 5,100, Victory Chest popup, rewards row 400 + 300 + chest, "Updating Game" modal (k_571) | `winner.png`: "★ WINNER ★", name tag over winner avatar, "Winner" caption, add-friend badge, rewards; chest via the chests screen | MATCH (fixes (m), (p)). No "Updating Game" modal — transient loading state, not a screen |
| 10 | 10:00–10:10 Victory Chests | Gold title, big Bronze chest card, "Up to 40", "x2 - 5 Pieces", "Unlocking takes: 10s", Start Unlocking, 4 slots (k_602) | `chests.png`: trapezoid-lid chest, one-line notice, empty slots as faint gold outlines | MATCH (fix (j)) |
| 11 | 10:10–10:20 Stage select | DELHI LOUNGE / LONDON PARK cards, entry fee, rules | `stage-select.png`: rounded-rect tile cards, art inside the arc | MATCH (fix (a)) |
| 12 | 10:20–11:10 Equipment | Header, Collection Power banner, tabs, sort bar, 3-col grid of rarity cards with big striker art, Force/Aim/Time bars, USING tab, "Find it in chests!" (k_620, k_670) | `equipment.png`: grid with code-drawn thumbnails, USING, stat bars | MATCH (fixes (f), (k)). Striker names/art are our own — never the video's Blaze/Astro/Pulse names |
| 13 | 11:10–11:19 Shop | Orange ribbons, 3-col GRID of chest cards with gem prices, LKR 600 Collectors Chest, Gems section with "x2 1st Purchase" badges, bottom tabs (k_672) | `shop.png`: ROWS (not a grid) of boards/strikers for coins, with thumbnails + USING | PARTIAL — layout differs (rows vs grid); content differs (ours sells boards/strikers for coins; video sells chests/gems/LKR). Deliberate: coins-only economy, no gems (pinned by v9 suite), free-only (no real-money offers). The grid-vs-rows look difference is a gap for the coordinator — a structural redesign, not a look-pass fix |
| 14 | 11:19–11:30 Home again → Profile | Avatar, flag, name/ID/rank, gold progress bar 68/100, star, tabs, equipment cards, stats (Games Won 1/1, Win Rate 100%, streaks, Total Winnings 400), "Ads are Currently Active!" banner (k_684) | `profile.png`: square avatar, progress bar, tabs, striker/board cards, stats | MATCH (fix (l)). Notes: our render shows "Games Won: 7 out of 6 / Win Rate: 117%" from ambient test save data, not a look defect; no "Ads are Currently Active!" banner (no real ads yet — W7) |
| 15 | 11:30–11:50 Stage cards + "Not enough Coins?" | PARIS card (entry 200), gold popup "Not enough Coins? — Get 300% more! One time only." 20,000 → 60,000, GET button; TOKYO RAMPAGE 2v2 card (entry 4,000) | `not-enough-coins.png` (windows worker render): entry cost vs balance, "100 more", WATCH AD / DAILY BONUS / CLOSE, AD LADDER behind | MATCH on structure (shortfall popup + action). Offer differs deliberately: free ad/daily-bonus coins, no real-money 300% offer (free-only rule) |
| 16 | 12:00–12:20 2v2 VS | TOKYO PALACE badge, "Your Team" / "Opponents" panels, big VS, pot 7 500, "Disc Pool", invite line, green Start Match, back + chat buttons (k_720) | `vs-2v2.png`: badge, YOUR TEAM / OPPONENTS headers (fix (t)), VS, pot, tip, colour line (fix (t)), BACK | MATCH except: no "Start Match" button (ours auto-starts after the found animation — deliberate flow difference) and no chat button on the VS screen |
| 17 | 12:20–15:20 Disc Pool 2v2 match | 4 avatars + pot 7 500, team scores, classic-style board on DEEP RED background, toasts, aim line, quick-chat "Thanks!" / "welcome" (k_900, k_925, k_935, k_945) | `match-2v2.png`: 4-player HUD (names + PARTNER/OPP tags + scores + dots + pot pill + colour line), board on WOOD background, quick-chat with the same one-tap lines | MATCH after fixes (r), (s) — pot pill clear of the turn pill, names unclipped. Differences: (a) our 2v2 background is wood, the video's is deep red (stage/mode background variation — ours uses one wood backdrop); (b) our 4p panel lists the three OTHER players — your own name is not in the panel (design decision, see notes); (c) the 4p turn pill floats over the board's top frame (board is viewport-centred; the 4p HUD band is taller than the space above it — reads as a deliberate overlay, playfield clear) |
| 18 | 15:21–15:51 DramaGood video ad | Third-party video ad, skip arrow, Install Now, progress bar | No real video ads (W7) | GAP — same as #8; creative must never be copied (§7) |
| 19 | 15:51–16:10 2v2 result + stage select | "Winner" badges on the opponents, result screen, DELHI LOUNGE card (k_980 is the home frame at 16:20) | Winner screen handles 4p results (same panel, team variants in `_show_premium_win`) | MATCH on structure (no fresh 4p-result render taken — the 2p `winner.png` covers the layout) |
| 20 | 16:20–16:30 Home (later state) | Level 2, gems 40, coins 1,500, Lucky Shot "Free Shot Ready", CARROM PASS banner "13d 08h", Play Event locked Lvl 5, Events badge 9 (k_980) | `home.png`: BMS PASS purple banner ("Reward ready to claim! · 28 days left"), Lucky Shot "Free Shot Ready", WORLD TOUR mode, Leaderboards tile | MATCH — BMS PASS is our Carrom Pass (own name/art). No level-locked Play Event button (WORLD TOUR is our event mode); no Events nav tab by design, the count lives on the Free Rewards tile |
| 21 | 16:30–16:40 VS (Classic 1v1) | PARIS badge, Bm vs Carlos Saenz, tip, "Carrom" label | `vs.png` layout with the mode label switched to Carrom for classic | MATCH |
| 22 | 16:40–21:49 Classic 1v1 match | Centre-ring setup, red queen, cover-the-queen tooltips, chat/emoji menu (16:50), gold glow ring on the active striker, aim line + arrow (k_1010, k_1160) | `midmatch-classic.png`, `quickchat.png`: centre ring + queen, the same three queen tooltips verbatim (`scripts/match.gd` ~1295–1323), quick-chat with the same 6 one-tap lines, glow striker, aim line | MATCH (fix (c) for the toast/panel overlap) |
| 23 | 21:49–21:58 Coin Rewards #2 | Same popup, 400 + 200 (k_1310) | `coin-rewards.png` | MATCH |
| 24 | 21:58–22:11 EzCash video ad | Third-party "make money" ad — cash stacks, "Rs 15,000" payment screenshot (k_1322, k_1328) | No real video ads | GAP — same as #8/#18; this ad style is explicitly banned by §7 ("make money" ads — do not run or imitate) |

## Gaps found BY this walk (fixed in this pass)

- **(r) 4p match HUD — turn pill covered the pot pill.** The 4p panel holds 3 name
  rows + dots + pot pill, so its content runs to ~y237, past the old 196 turn
  line. The 4p band (turn pill / timer / assist chip) now rides 48 px lower
  (244–304); the board top is ~y310, so it fits. `scripts/match.gd`
  (`_build_hud` + `_ensure_opp_rows` reset). Render: `match-2v2.png` vs k_900.
- **(s) 4p match HUD — opponent name clipped.** An EXPAND_FILL spacer split the
  free width 50/50 with the expanding name, so "Saniya (OPP)" read "Saniya (O".
  Spacers removed from all four 4p name rows (native + conversion rebuild);
  the name takes all free space, long names ellipsis. `scripts/match.gd`.
  Render: `match-2v2.png` vs k_900.
- **(t) VS 2v2 — colour line clipped + no team headers.** The 4p announce line
  (~50 chars, text pinned by v8.4 tests) ran ~760 px at 26 px and clipped at
  both edges; it now shrinks to 22 px for long lines only (2p stays 26).
  "YOUR TEAM" / "OPPONENTS" headers added, 4p only. `scripts/vs_pairing.gd`.
  Render: `vs-2v2.png` vs k_720.

## Honest list — what does NOT match (and why)

- Real ads (segments 8, 18, 24): no interstitial / video ad serves in this
  build — W7 owns the real banner/ad wiring. The ad creatives themselves must
  never be copied (§7), and the "make money" ad style is banned outright.
- Shop layout (segment 13): rows vs the video's 3-column grid; content is
  boards/strikers for coins, not chests/gems/LKR (coins-only economy, no gems,
  free-only). Needs a coordinator decision — structural redesign, not a look fix.
- 4p HUD: your own name is not in the top panel (it lists the three other
  players with PARTNER/OPP tags; your info is the coins + "YOU ARE ● WHITE"
  line). 2p shows both names. Adding a 4th row would make the panel taller —
  the exact problem fix (r) solved — so this stays a design difference.
- 4p turn pill floats over the board's top frame (see segment 17c).
- No "Start Match" button on the 2v2 VS (segment 16): ours auto-starts.
- Video's slow-connection toast sits at the bottom; ours is a top-centre pill.
- Coin Rewards is an opaque window panel in ours; the video's floats over the
  dimmed board with no window chrome.
- Stake-picker resize skipped (variable content); match HUD top panel is
  deliberately richer than the video's bare top bar; VS screen's big empty
  middle-lower area is normal per the video.
- Audio was NOT verified in this pass (visual only): the video has game
  music/SFX, a win fanfare, and much louder ad audio. Needs a listening check
  on the phone.
- What still needs the user's phone test: real-device rendering of all changed
  screens (esp. the 2v2 HUD/VS), the wheel spin feel mid-spin (labels
  counter-rotate to stay upright), the quick-chat/toast interaction in a live
  online match, and the entry screen centring on a real phone.
