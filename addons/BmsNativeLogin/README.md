# BmsNativeLogin — fresh native login (Dec 17, 2026)

This addon **replaces the whole old login implementation**. The old
browser-redirect OAuth path (Supabase authorize URL in Chrome,
custom-scheme deep link, loopback listener, PKCE code exchange) and
the old `GodotGoogleSignIn` plugin are deleted. There is no browser
anywhere in login now.

## Google — bottom sheet (user spec, Dec 17 night)

Tap **Continue with Google** → Android Credential Manager bottom
sheet → tap an account → in. The Java uses `GetGoogleIdOption`
with `setServerClientId(<Web client id>)`,
`setFilterByAuthorizedAccounts(false)` (every device account, not
only previously authorised) and `setAutoSelectEnabled(false)`
(always pick). v13.0 phone test showed NO sheet with the
explicit-button option alone, so the bottom sheet is primary; if
it answers `NoCredentialException` without showing, the same tap
falls back once to `GetSignInWithGoogleOption` (explicit in-app
chooser) — a tap never dies silently. Failures show the real
exception type + message on screen (a console package/SHA-1 or
client-type mismatch lands there, not a generic message).

The ID token is minted for the **Web OAuth client id**
(`backend_config.json` → `google_client_id`, the same Web client
configured in Supabase Auth → Providers → Google) and exchanged with
Supabase `grant_type=id_token, provider=google`, with a nonce
(SHA-256 hex to Google, raw nonce to Supabase).

Google Cloud must also hold an **Android OAuth client** for package
`com.musehiro.carrom` + the signing certificate SHA-1 of the build
being installed. ONE persisted keystore signs BOTH the debug and
the release sideload builds, so the single SHA-1
`BB:C2:B0:42:FE:F5:7E:66:96:57:CC:76:42:9F:4D:4F:DF:79:79:08`
covers debug AND release (verified on the v13.0 APK cert); a
future Play build needs its own Android client with the Play App
Signing SHA-1 — one Android client per package+SHA-1 pair. The
`serverClientId` passed to Credential Manager is the **Web**
client id, never the Android client id.

## Facebook — native app login

Tap **Continue with Facebook** → Facebook Android SDK
`LoginManager`, `LoginBehavior.NATIVE_ONLY` (installed Facebook app
SSO; never a browser/custom tab) → access token → Supabase
`grant_type=id_token, provider=facebook, id_token=<access token>`
(the shape in Supabase's own native-Facebook docs).

Config (`backend_config.json`): `facebook_app_id` (Meta app
`1515571397309765`) + `facebook_client_token` (Meta dashboard →
Settings → Advanced → Security → Client token; not a secret, it
ships in the app). While the client token is empty the Facebook
button refuses honestly — the SDK is initialised manually on first
tap (auto-init provider removed in the plugin manifest), so missing
Facebook config can never break app startup.

Meta dashboard (Android platform): package `com.musehiro.carrom`,
class name `com.godot.game.GodotApp`, key hash
`u8KwQv71fmaWV8x2Qp9NT995eQg=` (base64 of the sideload signing
SHA-1 above; add the Play signing key hash before a Play release).
While the Meta app is in Development mode only app-role users
(admin/developer/tester) can log in; public players need the app
Live (public_profile + email are the standard login permissions).

## Building the .aar

```sh
bash addons/BmsNativeLogin/android/build_aar.sh
```

JDK 17 + Android SDK. Outputs `bin/debug/BmsNativeLogin-debug.aar`
and `bin/release/BmsNativeLogin-release.aar`, both committed; CI
rebuilds them from the tracked Java on every APK build.

Dependency pins (what this repo's compileSdk 34 / minSdk 21 build
can package): credentials 1.3.0, credentials-play-services-auth
1.3.0, googleid 1.1.1, facebook-login 17.0.2.

## What it never does

Never opens a browser or URL, never signs the player out, never
touches coins/XP/profile data. It only returns tokens; Accounts
owns the Supabase exchange and the profile claim/restore, so
existing accounts and saves are preserved exactly.
