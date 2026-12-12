class_name AdsConfig
extends RefCounted

## AdMob configuration — TEST IDs ONLY.
## Real unit IDs come from Nana (she holds the AdMob account).
## Never put a real ID here without her supplying it.

const APP_ID := "ca-app-pub-3940256099942544~3347511713"
const REWARDED_UNIT_ID := "ca-app-pub-3940256099942544/5224354917"
const INTERSTITIAL_UNIT_ID := "ca-app-pub-3940256099942544/1033173712"
# v10.1 match banner (user 2026-12-03: "put a small ad there, like an
# ad bar, the way the small ad used to come before"): the Google TEST
# banner unit ID, shown ONLY in the match screen's bottom ad bar
# (Ads.show_match_banner) — NEVER on the home screen (show_home_banner
# stays a no-op) and never over the board. TEST ONLY: the real AdMob
# account is not approved and a second account must never be created,
# so no real ID goes here — a real ID comes from Nana only, once the
# account is approved. 320x50 BANNER (AdSize.BANNER).
const BANNER_UNIT_ID := "ca-app-pub-3940256099942544/6300978111"
# Ad volume (0.0–1.0, passed to MobileAds.set_app_volume): the game's
# own sound effects play at 0 dB (full volume), so ads at 1.0 play at
# game volume — never louder than the game. Never raise above 1.0.
const AD_VOLUME := 1.0

# Policy (design doc section 6.8): interstitial ONLY on the match-result
# screen, only after every 3rd match, skippable after 5s, never mid-game.
const INTERSTITIAL_EVERY_N_MATCHES := 3
# Rewarded: the ad ladder in Save (v10.8 x100: 1st +15,000, 2nd +20,000,
# 3rd +25,000, 4th +30,000, 5th+ +40,000; capped at 250,000 coins/day).
# REWARDED_COINS is the tier-1
# amount, kept for reference; the payout always comes from Save.
const REWARDED_COINS := 15000
const AIM_ASSIST_ADS_NEEDED := 2
const AIM_ASSIST_COINS_PRICE := 200000
const AIM_ASSIST_DURATION_SEC := 3600
const AIM_ASSIST_MAX_BANKED_SEC := 3 * 3600
