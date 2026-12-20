# BMS Carrom — Supabase setup (accounts + friends + invites)

The game code (v7) talks to Supabase for accounts, friend search and
invites. The Supabase project itself must be created in the browser —
the agent cannot do this step (it needs a Supabase dashboard login).
**No card is needed at any step.** If any step asks for a card, stop.

## 1. Create the project (free tier)

1. Go to https://supabase.com/ and click **Start your project** (or
   Sign in if there is already an account).
2. Sign up / sign in with **bmsirimanna@gmail.com** (Google sign-in
   works, or email + password).
3. **New project** → name it `bms-carrom` → set a database password
   (write it down — it is only for the database, the game never needs
   it) → region **Singapore** (closest; Mumbai is the fallback) →
   **Create new project**. The free plan is the default — do NOT pick
   a paid plan.
4. Wait for the project to finish provisioning (a minute or two).

## 2. Run the schema

1. In the dashboard, open the **SQL Editor** (left sidebar).
2. Open `supabase/schema.sql` from this repo, copy its whole contents,
   paste them into a **New query**, and click **Run**.
3. It must report success (tables `profiles` + `invites`, function
   `search_players`, RLS policies, Realtime on `invites`). If an error
   mentions `auth.users`, the project is still provisioning — wait a
   minute and run it again.

## 2b. Run the v11 P2P schema (online matchmaking, no server)

1. In the dashboard SQL Editor, open a **New query** and paste the
   whole contents of `supabase/schema-p2p.sql`, then click **Run**.
2. It must report success. It creates `matchmaking_queue`, `matches`
   and `presence`, the `find_match` + `create_match_from_invites`
   RPCs, RLS policies, adds `matches` + `presence` to the Realtime
   publication, and adds `profiles.match_points`.
3. This is the step that activates v11 online play — without it, random
   matchmaking and lobby invites fail (the game reports a matchmaking
   error, never a crash). The old `schema.sql` tables (`profiles`,
   `invites`) must already exist (step 2 above).

## 3. Turn on the Auth methods the game uses

1. **Authentication → Providers → Email**: make sure Email is
   **enabled** (it is on by default). This is what sends the 6-digit
   login code to the player's Gmail. Leave "Confirm email" at its
   default — the game uses OTP sign-in, which is self-confirming.
   NOTE (v10, 2026-11-23): the default "Magic Link" email template
   contains ONLY a sign-in link and NO 6-digit code — but the game's
   OTP screen asks the player to type a 6-digit code, so players
   never see one. Edit **Authentication → Email Templates → Magic
   Link** and show the code big and clear alongside the link (the
   template variable is `{{.Token}}`; the link is
   `{{.ConfirmationURL}}`). Until then the code path still works —
   the player taps the link instead — but the code itself is
   invisible.
2. **Authentication → Providers → Anonymous sign-ins**: REQUIRED
   (v8.2) — turn it ON. Every player starts as an anonymous guest
   (Supabase anonymous sign-in at startup,
   `Accounts.ensure_anonymous_session`); Google is only ever LINKED
   to that guest afterwards. With the toggle off, the first launch
   fails with HTTP 422 `anonymous_provider_disabled` and the player
   is local-only until it is enabled. Also turn ON **"Enable Manual
   Linking"** (same Providers page) — the Google link flow
   (`link_identity:true`) needs it.
3. **Apply the name-claim migration**
   `supabase/migrations/2026-12-01-name-claim.sql` (unique
   `lower(display_name)` index + `claim_display_name` RPC). Run the
   display-name collision pre-check in the file's header FIRST — if
   two rows share a name ignoring case, rename the NEWER row (append
   ` 2`) before creating the index, or the migration fails.
3. **No Redirect URLs are needed.** (Dec 17, 2026 fresh native
   login: the old browser-redirect login — loopback listener,
   `com.musehiro.carrom://auth-callback` deep link, PKCE code
   exchange, OTP magic link — is DELETED. Nothing in the game
   returns through a browser, so no redirect allow-list entries
   are used. Old entries in the dashboard are harmless leftovers.)
4. **Google (native in-app chooser)** — **Authentication →
   Providers → Google**: enable it with the project's Web OAuth
   client (Google Cloud project `956452625463`; Web client ID
   `956452625463-j1sjlbkr7me6gpevv6c9bmonjbuuj01b.apps.googleusercontent.com`
   — the same ID in `backend_config.json` → `google_client_id`).
   Paste that client ID + its secret into Supabase. The game opens
   the Android Credential Manager account chooser in-app
   (`GetSignInWithGoogleOption`, plugin `addons/BmsNativeLogin/`)
   and exchanges the ID token with Supabase
   (`grant_type=id_token`, provider `google`, raw nonce; the
   chooser receives the SHA-256 hash of that nonce). For the
   chooser to work, Google Cloud must ALSO have an **Android**
   OAuth client for package `com.musehiro.carrom` with the signing
   SHA-1 `BB:C2:B0:42:FE:F5:7E:66:96:57:CC:76:42:9F:4D:4F:DF:79:79:08`
   (one Android client per package+SHA-1 pair — add another if the
   signing key ever changes, e.g. Play App Signing). The OAuth
   consent screen must be published to Production, or only listed
   test users can sign in.
5. **Facebook (native app login)** — **Authentication →
   Providers → Facebook**: enable it with Meta app
   `1515571397309765` (App ID + App Secret from Meta for
   Developers). The game uses the Facebook SDK native-app login
   only (`LoginBehavior.NATIVE_ONLY` — never a browser/Custom
   Tab; no Facebook app on the phone = an honest error pointing
   to Google/Guest) and exchanges the access token with Supabase
   (`grant_type=id_token`, provider `facebook`, `id_token` =
   access token). `backend_config.json` needs `facebook_app_id`
   (`1515571397309765`) AND `facebook_client_token` (Meta for
   Developers → the app → Settings → Advanced → Security →
   Client token; not a secret, it ships in the app). In the Meta
   app's Android platform settings: package `com.musehiro.carrom`,
   class name `com.godot.game.GodotApp`, key hash
   `u8KwQv71fmaWV8x2Qp9NT995eQg=`. The Meta app must be Live (or
   the player must hold an app role) for public players.
   While `facebook_client_token` is empty the Facebook button
   refuses with "not configured yet" — Google/Guest stay open.

## 4. Copy the keys into the game

1. **Settings → API**: copy the **Project URL**
   (looks like `https://abcdefghijklm.supabase.co`) and the **anon
   `public` key** (a long `eyJ…` token). The anon key is public-safe —
   row-level security protects the data, and the game never ships the
   `service_role` key. **Never copy the service_role key anywhere.**
2. Open `backend_config.json` in the repo and fill in
   `supabase_url` + `supabase_anon_key` + `google_client_id`
   (Web client ID, §3.4) + `facebook_app_id` /
   `facebook_client_token` (§3.5). See
   `backend_config.example.json` for the shape.
3. Push that change — the next build activates cloud accounts,
   friend search and invites. Nothing else in the code changes:
   the game already contains the full client.

## 5. Check it works

1. Install the new build, register with a name + Gmail, and watch the
   profile appear in the dashboard under **Table Editor → profiles**.
2. On a second phone, register a different name, search for the first
   name in FRIENDS, send an invite — it must arrive in the first
   phone's invite box within seconds (Realtime), and accepting must
   start a match (needs the game server up — AWS — or NEARBY).

## If anything asks for a card

Stop. Supabase's free tier needs no card, Google Cloud's OAuth client
needs no card, and the game needs neither. Report the exact step that
asked, and do not enter card details.

## What the game stores (privacy)

- Profiles: display name, Gmail (login + restore only, never shown to
  other players), coins, XP, match stats, owned boards/strikers.
- Friend search finds players by **display name only** — Gmail is
  never searchable or visible to other players.
- Invites: sender/recipient ids + names, mode (2p/4p), stake, status.
  No chat, no messages, no other personal data.
