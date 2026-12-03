package org.musehiro.carrom.googlesignin;

import android.app.Activity;
import android.os.CancellationSignal;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;

import androidx.annotation.NonNull;
import androidx.credentials.Credential;
import androidx.credentials.CredentialManager;
import androidx.credentials.CredentialManagerCallback;
import androidx.credentials.CustomCredential;
import androidx.credentials.GetCredentialRequest;
import androidx.credentials.GetCredentialResponse;
import androidx.credentials.exceptions.GetCredentialCancellationException;
import androidx.credentials.exceptions.GetCredentialException;
import androidx.credentials.exceptions.NoCredentialException;

import com.google.android.libraries.identity.googleid.GetGoogleIdOption;
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.util.HashSet;
import java.util.Set;
import java.util.concurrent.Executor;
import java.util.concurrent.Executors;

/**
 * Native Google sign-in for BMS Carrom (Godot 4.3 Android plugin, v2).
 *
 * The OTHER apps' pattern: tap the Gmail icon -> a small IN-APP
 * account-chooser window listing the device's Gmails right there ->
 * tap one -> OK/Continue -> registered inside the app. No browser.
 *
 * That chooser is Android's Credential Manager bottom sheet
 * (GetGoogleIdOption). This plugin shows it, mints a Google ID token
 * for the Web OAuth client id (the server client id -- NOT an Android
 * client id) and hands it back to GDScript on its signals; the game
 * then exchanges the token with Supabase (signInWithIdToken, see
 * scripts/google_signin.gd + scripts/accounts.gd).
 *
 * GDScript side (scripts/google_signin.gd):
 *   var plugin = Engine.get_singleton("GodotGoogleSignIn")
 *   plugin.signInSucceeded.connect(...)  # (idToken, email, displayName)
 *   plugin.signInFailed.connect(...)     # (message)
 *   plugin.signInCancelled.connect(...)  # ()
 *   plugin.signIn(serverClientId)
 *
 * The server client id comes from backend_config.json google_client_id
 * at runtime -- the SAME Web OAuth client already configured in
 * Supabase Auth -> Providers -> Google. A token minted for any other
 * client id fails the Supabase exchange, so the id must match the
 * dashboard exactly (see addons/GodotGoogleSignIn/README.md).
 */
public class GodotGoogleSignIn extends GodotPlugin {

    private static final String TAG = "GodotGoogleSignIn";
    // v8.1 watchdog: Credential Manager's getCredentialAsync() can
    // never call back (no Play Services / stalled chooser) — without
    // this the game stares at "Signing in with Google..." until the
    // GDScript 120 s timeout, and signInInFlight stays true so the
    // next tap fails instantly with "already in progress". If neither
    // callback arrives within WATCHDOG_MS, fail loudly and reset.
    // v9: 60 s, not 20 s — the chooser is a modal bottom sheet and
    // the player may legitimately take a while to pick (or use "Add
    // account"); a 20 s kill fired while the player was still
    // choosing, contradicting the GDScript 120 s wait and its
    // "the chooser can take a moment" message at 20 s. 60 s still
    // bounds a dead chooser well inside the 120 s outer timeout and
    // lines up with the UI's 60 s recovery message.
    private static final long WATCHDOG_MS = 60000L;

    private final Executor callbackExecutor = Executors.newSingleThreadExecutor();
    private final Handler uiHandler = new Handler(Looper.getMainLooper());
    private boolean signInInFlight = false;
    private int signInGeneration = 0;
    // v9: the live request's cancellation — cancelSignIn() cancels
    // it, which dismisses the chooser and answers onError with a
    // cancellation instead of leaving the sheet open after the
    // game already gave up (CANCEL / RETRY in GDScript).
    private CancellationSignal cancellationSignal = null;

    public GodotGoogleSignIn(Godot godot) {
        super(godot);
    }

    @NonNull
    @Override
    public String getPluginName() {
        return "GodotGoogleSignIn";
    }

    @NonNull
    @Override
    public Set<SignalInfo> getPluginSignals() {
        Set<SignalInfo> signals = new HashSet<>();
        signals.add(new SignalInfo("signInSucceeded", String.class, String.class, String.class));
        signals.add(new SignalInfo("signInFailed", String.class));
        signals.add(new SignalInfo("signInCancelled"));
        return signals;
    }

    /**
     * v10.1 — METHOD REGISTRATION (the Dec 3 phone bug): Godot 4.3's
     * GodotPlugin only exposes a method to GDScript when it is
     * annotated {@link UsedByGodot} or listed in
     * {@link #getPluginMethods()} — the default list is EMPTY, so
     * before this fix NEITHER signIn nor cancelSignIn was ever
     * registered. On the phone Engine.has_singleton() was true and
     * the signals existed, but plugin.has_method("signIn") was false,
     * so scripts/google_signin.gd read the chooser as unavailable and
     * every Google tap fell back to the external browser (which then
     * showed a blank Supabase authorize page). Both registration
     * paths are set here on purpose: the annotation is the 4.3 way,
     * the list is the backward-compatible one — if either is dropped
     * in a later edit, the other still registers the methods. NEVER
     * remove both.
     */
    @NonNull
    @Override
    public java.util.List<String> getPluginMethods() {
        java.util.List<String> methods = new java.util.ArrayList<>();
        methods.add("signIn");
        methods.add("cancelSignIn");
        return methods;
    }

    /**
     * Show the native in-app Google account chooser and mint a Google
     * ID token for the given Web OAuth client id (the server client
     * id). Answers on signInSucceeded(idToken, email, displayName),
     * signInFailed(message) or signInCancelled(). A second call while
     * one is in flight fails fast instead of stacking choosers.
     * v10.1: @UsedByGodot (see getPluginMethods above) — without it
     * this method is invisible to GDScript and the chooser never runs.
     */
    @UsedByGodot
    public void signIn(final String serverClientId) {
        final Activity activity = getActivity();
        if (activity == null) {
            emitSignal("signInFailed", "Google sign-in is not available (no activity).");
            return;
        }
        if (serverClientId == null || serverClientId.isEmpty()) {
            emitSignal("signInFailed", "Google sign-in is not configured yet (no Web client ID).");
            return;
        }
        // The Credential Manager launches the chooser UI from the
        // activity, so the request must start on the UI thread --
        // Godot calls plugin methods on its own thread.
        activity.runOnUiThread(new Runnable() {
            @Override
            public void run() {
                signInOnUiThread(activity, serverClientId);
            }
        });
    }

    /**
     * Dismiss a chooser that is still showing (v9 — the CANCEL /
     * RETRY path in GDScript). Cancelling the request's signal makes
     * Credential Manager answer onError with a cancellation, which
     * the GDScript wrapper drops (it already disconnected) instead
     * of leaving the sheet open after the game gave up. No-op when
     * no sign-in is in flight. The GDScript wrapper guards this call
     * with has_method, so an older .aar without it simply skips it.
     * v10.1: @UsedByGodot (see getPluginMethods above) — without it
     * this method is invisible to GDScript and CANCEL cannot dismiss
     * the chooser.
     */
    @UsedByGodot
    public void cancelSignIn() {
        final Activity activity = getActivity();
        if (activity == null) {
            return;
        }
        activity.runOnUiThread(new Runnable() {
            @Override
            public void run() {
                if (!signInInFlight) {
                    return;
                }
                Log.d(TAG, "cancelSignIn generation=" + signInGeneration);
                if (cancellationSignal != null) {
                    cancellationSignal.cancel();
                }
            }
        });
    }

    private void signInOnUiThread(Activity activity, String serverClientId) {
        if (signInInFlight) {
            Log.d(TAG, "signIn refused: already in progress");
            emitSignal("signInFailed", "Google sign-in is already in progress.");
            return;
        }
        signInInFlight = true;
        final int generation = ++signInGeneration;
        Log.d(TAG, "signIn entry generation=" + generation);
        // v8.1 watchdog: if neither Credential Manager callback
        // arrives in time, the chooser is dead — fail loudly AND
        // reset signInInFlight so the next tap can try again (the
        // browser fallback, or a fresh chooser). The generation guard
        // makes a late watchdog a no-op once a newer sign-in started.
        // v9: the watchdog ALSO bumps the generation when it fires,
        // so a callback that arrives after the watchdog (the player
        // finally tapping an account) is dropped by the generation
        // check in onResult/onError instead of emitting a second
        // signal after the failure.
        uiHandler.postDelayed(new Runnable() {
            @Override
            public void run() {
                if (generation == signInGeneration && signInInFlight) {
                    signInInFlight = false;
                    signInGeneration++;
                    Log.d(TAG, "watchdog fired generation=" + generation + ": no callback in " + WATCHDOG_MS + "ms");
                    emitSignal("signInFailed", "Google sign-in timed out — the account chooser did not respond. Please try again, or use Gmail + code instead.");
                }
            }
        }, WATCHDOG_MS);
        GetGoogleIdOption googleIdOption = new GetGoogleIdOption.Builder()
                // Show ALL device accounts (plus "Add account"), not
                // only accounts this app has used before -- the player
                // picks any of their Gmails, exactly like the other
                // apps. Auto-select is off so the chooser always
                // shows (the player must pick an account).
                .setFilterByAuthorizedAccounts(false)
                .setServerClientId(serverClientId)
                .setAutoSelectEnabled(false)
                .build();
        GetCredentialRequest request = new GetCredentialRequest.Builder()
                .addCredentialOption(googleIdOption)
                .build();
        CredentialManager credentialManager = CredentialManager.create(activity);
        // v9: kept as a field so cancelSignIn() can dismiss the
        // chooser; a fresh signal per request (a cancelled one can
        // never be reused).
        cancellationSignal = new CancellationSignal();
        // NOTE: the Java callback API is getCredentialAsync (credentials
        // 1.3.0) -- getCredential is the Kotlin suspend function only.
        // The Activity is passed as the Context; Credential Manager
        // launches the chooser UI from it.
        // v8.1: a synchronous throw here used to escape with no
        // callback at all (silent hang + stuck in-flight flag) — catch
        // it, reset, and fail loudly instead.
        try {
            credentialManager.getCredentialAsync(activity, request, cancellationSignal, callbackExecutor,
                    new CredentialManagerCallback<GetCredentialResponse, GetCredentialException>() {
                        @Override
                        public void onResult(GetCredentialResponse response) {
                            // v9: a callback for a generation the
                            // watchdog already failed (or a newer
                            // sign-in replaced) is stale — drop it
                            // instead of emitting a second signal.
                            if (generation != signInGeneration) {
                                Log.d(TAG, "onResult dropped: stale generation=" + generation);
                                return;
                            }
                            signInInFlight = false;
                            Log.d(TAG, "onResult generation=" + generation);
                            handleCredential(response.getCredential());
                        }

                        @Override
                        public void onError(GetCredentialException e) {
                            // v9: same stale-generation drop as
                            // onResult (a cancel issued after the
                            // watchdog fired must not re-emit).
                            if (generation != signInGeneration) {
                                Log.d(TAG, "onError dropped: stale generation=" + generation);
                                return;
                            }
                            signInInFlight = false;
                            Log.d(TAG, "onError generation=" + generation + " exception=" + e.getClass().getSimpleName() + " message=" + e.getMessage());
                            if (e instanceof GetCredentialCancellationException) {
                                emitSignal("signInCancelled");
                            } else if (e instanceof NoCredentialException) {
                                emitSignal("signInFailed", "No Google account on this device. Add a Google account in Settings, then try again.");
                            } else {
                                String msg = e.getMessage();
                                emitSignal("signInFailed", msg != null && !msg.isEmpty() ? msg : "Google sign-in failed.");
                            }
                        }
                    });
        } catch (Exception e) {
            signInInFlight = false;
            Log.d(TAG, "getCredentialAsync threw generation=" + generation + " exception=" + e.getClass().getSimpleName() + " message=" + e.getMessage());
            emitSignal("signInFailed", "Google sign-in could not start (" + e.getClass().getSimpleName() + "). Please try again, or use Gmail + code instead.");
        }
    }

    private void handleCredential(Credential credential) {
        if (credential instanceof CustomCredential
                && GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL.equals(credential.getType())) {
            GoogleIdTokenCredential googleCredential =
                    GoogleIdTokenCredential.createFrom(((CustomCredential) credential).getData());
            String idToken = googleCredential.getIdToken();
            if (idToken == null || idToken.isEmpty()) {
                emitSignal("signInFailed", "Google sign-in did not return an ID token.");
                return;
            }
            String email = googleCredential.getId() != null ? googleCredential.getId() : "";
            String displayName = googleCredential.getDisplayName() != null ? googleCredential.getDisplayName() : "";
            emitSignal("signInSucceeded", idToken, email, displayName);
        } else {
            emitSignal("signInFailed", "Google sign-in returned an unexpected credential.");
        }
    }
}
