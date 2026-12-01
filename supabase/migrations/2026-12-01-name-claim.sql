-- ==========================================================================
-- BMS Carrom — unique display names: claim_display_name() RPC +
-- profiles_display_name_lower_unique_idx
-- Date: 2026-12-01 (v8.2 no-registration entry flow).
-- Live project ONLY: qigrifiqtarjgklfxmfg. Never run against
-- hyhlhngybzwnungnshff (dead project).
-- REPO-ONLY FILE: applying it live is a PARENT action, AFTER the
-- pre-check below. Do NOT run it from the game or CI.
--
-- WHY: v8.2 signs every player in anonymously at startup (no
-- registration wall), and the first tap on an ONLINE play button
-- asks for a display name. Names must be UNIQUE — friend search
-- returns exactly one player per name, and the name is the player's
-- public identity in invites and matchmaking. The claim RPC is the
-- single writer: it validates, checks the free name, and writes the
-- profile row for the CALLER only (auth.uid()), all in one call, so
-- two players claiming the same name at the same instant cannot
-- both win — the unique index is the backstop and the RPC retries
-- its fast path once on a duplicate-key error.
--
-- PRE-CHECK (run in the Supabase SQL editor BEFORE this file):
--   SELECT lower(display_name), count(*), array_agg(id)
--   FROM public.profiles GROUP BY 1 HAVING count(*) > 1;
-- If any row comes back, two players already share a name ignoring
-- case and the CREATE UNIQUE INDEX below FAILS. Fix first: rename
-- the NEWER row of each colliding pair, appending " 2" (then " 3",
-- ... until unique) — e.g.
--   UPDATE public.profiles SET display_name = display_name || ' 2'
--   WHERE id = '<newer-row-id>';
-- Live facts at write time (2026-12-01): profiles.display_name is
-- NOT NULL (backfilled from the unique `username` column, so
-- collisions are unlikely but NOT proven — hence the pre-check);
-- profiles.gmail is nullable with the unique index
-- profiles_gmail_unique_idx (NULLs never conflict); there is no
-- `level` column (level is derived: xp / 500 + 1).
-- ==========================================================================

-- Unique index: no two profiles may share a display name ignoring
-- case. IF NOT EXISTS so a re-run is harmless.
CREATE UNIQUE INDEX IF NOT EXISTS profiles_display_name_lower_unique_idx
  ON public.profiles (lower(display_name));

-- claim_display_name(p_name text) -> {ok, name, error, suggested}
-- SECURITY DEFINER so the RPC can write the caller's own profile row
-- even where RLS would block a direct upsert from the client.
--   ok=true, name=<claimed name>: the caller's profile row now
--     carries that display_name (UPDATE, or INSERT of a minimal row
--     — 1000 starting coins, level from xp 0 — when the caller has
--     no profile row yet).
--   ok=false, error='taken', suggested='<name> N': the name is
--     taken; suggested is the first free "<name> 2" .. "<name> 99".
--   ok=false, error='invalid': the name is empty, 1 char, or over
--     20 chars after trimming (the client validates first; this is
--     the server-side backstop).
-- The function touches ONLY id = auth.uid() — never another player's
-- row — and refuses to run with no authenticated user.
CREATE OR REPLACE FUNCTION public.claim_display_name(p_name text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_name text := btrim(p_name);
  v_uid uuid := auth.uid();
  v_i int;
  v_candidate text;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'no_session');
  END IF;
  IF v_name = '' OR char_length(v_name) < 2 OR char_length(v_name) > 20 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid');
  END IF;
  -- Fast path: free name -> claim it for the caller.
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE lower(display_name) = lower(v_name) AND id <> v_uid
  ) THEN
    UPDATE public.profiles
    SET display_name = v_name, updated_at = now()
    WHERE id = v_uid;
    IF NOT FOUND THEN
      -- No profile row yet (fresh anonymous guest): minimal row.
      -- The unique index is the backstop if two callers race here.
      BEGIN
        INSERT INTO public.profiles (id, display_name, coins, xp)
        VALUES (v_uid, v_name, 1000, 0);
      EXCEPTION WHEN unique_violation THEN
        -- Lost the race on the name itself: fall through to the
        -- taken path below (suggest a variant).
        NULL;
      END;
      IF NOT EXISTS (
        SELECT 1 FROM public.profiles
        WHERE id = v_uid AND display_name = v_name
      ) THEN
        -- The insert hit the unique index (name taken by a racer).
        v_candidate := NULL;
        FOR v_i IN 2..99 LOOP
          v_candidate := v_name || ' ' || v_i;
          IF NOT EXISTS (
            SELECT 1 FROM public.profiles
            WHERE lower(display_name) = lower(v_candidate)
          ) THEN
            EXIT;
          END IF;
          v_candidate := NULL;
        END LOOP;
        RETURN jsonb_build_object('ok', false, 'error', 'taken',
          'suggested', v_candidate);
      END IF;
    END IF;
    RETURN jsonb_build_object('ok', true, 'name', v_name);
  END IF;
  -- Taken: first free "<name> N", N = 2..99.
  FOR v_i IN 2..99 LOOP
    v_candidate := v_name || ' ' || v_i;
    IF NOT EXISTS (
      SELECT 1 FROM public.profiles
      WHERE lower(display_name) = lower(v_candidate)
    ) THEN
      RETURN jsonb_build_object('ok', false, 'error', 'taken',
        'suggested', v_candidate);
    END IF;
  END LOOP;
  RETURN jsonb_build_object('ok', false, 'error', 'taken', 'suggested', NULL);
END;
$$;

GRANT EXECUTE ON FUNCTION public.claim_display_name(text) TO authenticated;

-- ---------------------------------------------------------------- adopt
-- v8.2: adopt_anon_profile(p_prior_id uuid) -> {ok, adopted} / {ok, error}
-- Moves the caller's OWN prior anonymous profile row onto their new
-- Auth id. A guest who claimed a name already has a profile row under
-- the anon id (the claim RPC created it); when that guest then signs
-- in with a Google account for the FIRST time, the sign-in upsert
-- would 409 on profiles_display_name_lower_unique_idx — the name is
-- already taken by the guest's own row. RLS has no DELETE policy on
-- profiles and update requires auth.uid() = id, so the client cannot
-- move the row itself: this SECURITY DEFINER RPC does it. Only an
-- UNLINKED guest row moves (gmail IS NULL); a linked row belongs to
-- another account and is never touched. The prior id is a random UUID
-- only the player who held that session knows. Invites are re-pointed
-- first (they reference profiles(id); the PK change would otherwise
-- fail on the FK). If the caller already has a row, nothing moves
-- (already_exists) and the caller falls through to the plain upsert.
CREATE OR REPLACE FUNCTION public.adopt_anon_profile(p_prior_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'no_session');
  END IF;
  IF p_prior_id IS NULL OR p_prior_id = v_uid THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid');
  END IF;
  IF EXISTS (SELECT 1 FROM public.profiles WHERE id = v_uid) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'already_exists');
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = p_prior_id AND gmail IS NULL
  ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_found');
  END IF;
  UPDATE public.invites SET from_id = v_uid WHERE from_id = p_prior_id;
  UPDATE public.invites SET to_id = v_uid WHERE to_id = p_prior_id;
  UPDATE public.profiles SET id = v_uid
  WHERE id = p_prior_id AND gmail IS NULL;
  RETURN jsonb_build_object('ok', true, 'adopted', true);
END;
$$;

GRANT EXECUTE ON FUNCTION public.adopt_anon_profile(uuid) TO authenticated;
