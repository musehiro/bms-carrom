# GodotGoogleSignIn — native Google sign-in (v7)

Tapping **Continue with Google** used to open the external Chrome
browser to pick a Gmail. This plugin makes it the other apps'
pattern instead: tap the Gmail icon → a small **in-app**
account-chooser window listing the device's Gmails right there →
tap one → OK/Continue → registered inside the app. No browser.

How: Android's Credential Manager bottom sheet (`GetGoogleIdOption`)
mints a Google ID token for the **Web OAuth client id** (the server
client id) and hands it to GDScript; the game exchanges it with
Supabase (`signInWithIdToken`, `grant_type=id_token`) — see
`scripts/google_signin.gd` + `scripts/accounts.gd`
(`begin_native_google_sign_in`).

## What must be in place before the native chooser can run

1. **The Web OAuth client id** — the ONE value this fix cannot invent.
   It is the **Web application** OAuth client id already configured in
   Supabase: **Supabase Dashboard → Authentication → Providers →
   Google → Client ID** (the same client whose secret is pasted there).
   Or in Google Cloud Console → APIs & Services → Credentials → the
   **Web application** client (NOT the Android client — an Android
   client has no secret and Supabase cannot use it; the chooser also
   needs the Web client id as its server client id).
   Put that value (it ends in `.apps.googleusercontent.com`) into
   `backend_config.json` → `google_client_id`. While it is empty the
   button falls back to the browser flow — the game still works, it
   just signs in the old way. No card is needed for any of this.
2. **The plugin enabled** — the merge worker adds
   `"res://addons/GodotGoogleSignIn/plugin.cfg"` to the `enabled` list in
   `project.godot` `[editor_plugins]` (the v7 worker does not edit
   `project.godot` itself). The `.aar` files below must exist first.
3. **Google provider enabled in Supabase** (already done — the
   browser flow uses it) + the consent screen published or the player
   added as a test user (see `docs/supabase-setup.md` §3.4).

## Building the .aar (needed before export)

```sh
bash addons/GodotGoogleSignIn/android/build_aar.sh
```

Needs JDK 17 + the Android SDK (`ANDROID_HOME`, or `~/Android/Sdk`).
Gradle 8.5 is downloaded once when no `gradle` is on PATH. Outputs:

- `bin/debug/GodotGoogleSignIn-debug.aar`
- `bin/release/GodotGoogleSignIn-release.aar`

Both are committed — the Godot Android export reads them from the
repo (see `export_plugin.gd`). Rebuild after any Java change.

## Files

- `android/src/main/java/org/musehiro/carrom/googlesignin/GodotGoogleSignIn.java`
  — the v2 plugin (`GodotPlugin`): `signIn(serverClientId)` +
  signals `signInSucceeded(idToken, email, displayName)`,
  `signInFailed(message)`, `signInCancelled()`.
  **Method registration (v10.1, do not drop):** Godot 4.3 only exposes
  a plugin method to GDScript when it carries `@UsedByGodot` or is
  listed in `getPluginMethods()` — the default list is empty. The
  Dec 3 phone bug was exactly this: no annotation, no list, so
  `has_method("signIn")` was false on the device and every Google tap
  silently fell back to the external browser. Both are set in the
  Java; keep at least one.
- `android/src/main/AndroidManifest.xml` — the v2 meta-data
  (`org.godotengine.plugin.v2.GodotGoogleSignIn`), same shape as the
  shipped GodotPlayGameServices `.aar`.
- `android/build.gradle` — library module: Godot 4.3 (`org.godotengine:godot:4.3.stable`,
  Maven Central) + Credential Manager 1.3.0 + googleid 1.1.1.
- `export_plugin.gd` — packages the `.aar` + the Maven dependencies
  into the APK on Android export.
- `plugin.cfg` — the editor plugin entry.

## What the plugin does NOT do

- It never signs the player out, never touches coins/XP/stats, and
  never writes to the database — it only returns an ID token. The
  profile claim/restore (last-write-wins) is shared with the browser
  path, so an existing account restores exactly the same way on
  either path.
- It never starts a browser and never opens a URL.
- On desktop/editor there is no plugin, so the browser flow is the
  only path there (unchanged).
