class_name AdsConfig
extends RefCounted

## AdMob configuration — TEST IDs ONLY.
## Real unit IDs come from Nana (she holds the AdMob account).
## Never put a real ID here without her supplying it.

const APP_ID := "ca-app-pub-3940256099942544~3347511713"
const REWARDED_UNIT_ID := "ca-app-pub-3940256099942544/5224354917"
const INTERSTITIAL_UNIT_ID := "ca-app-pub-3940256099942544/1033173712"
# v10 ads: NO banner unit ID — there are no banner ads anywhere in the
# game (policy, from the reference study §4: rewarded behind a clear
# value + interstitials only after a match, never a banner). The old
# home banner was removed with the v10 real-ads wiring.
# Ad volume (0.0–1.0, passed to MobileAds.set_app_volume): the game's
# own sound effects play at 0 dB (full volume), so ads at 1.0 play at
# game volume — never louder than the game. Never raise above 1.0.
const AD_VOLUME := 1.0

# Policy (design doc section 6.8): interstitial ONLY on the match-result
# screen, only after every 3rd match, skippable after 5s, never mid-game.
const INTERSTITIAL_EVERY_N_MATCHES := 3
# Rewarded: the ad ladder in Save (1st +150, 2nd +200, 3rd +250, 4th +300,
# 5th+ +400; capped at 2,500 coins/day). REWARDED_COINS is the tier-1
# amount, kept for reference; the payout always comes from Save.
const REWARDED_COINS := 150
const AIM_ASSIST_ADS_NEEDED := 2
const AIM_ASSIST_COINS_PRICE := 2000
const AIM_ASSIST_DURATION_SEC := 3600
const AIM_ASSIST_MAX_BANKED_SEC := 3 * 3600
