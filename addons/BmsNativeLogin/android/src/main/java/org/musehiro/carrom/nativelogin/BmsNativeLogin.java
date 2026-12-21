package org.musehiro.carrom.nativelogin;

import android.app.Activity;
import android.content.Intent;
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
import androidx.credentials.exceptions.GetCredentialInterruptedException;
import androidx.credentials.exceptions.GetCredentialProviderConfigurationException;
import androidx.credentials.exceptions.GetCredentialUnknownException;
import androidx.credentials.exceptions.GetCredentialUnsupportedException;
import androidx.credentials.exceptions.NoCredentialException;

import com.facebook.CallbackManager;
import com.facebook.FacebookCallback;
import com.facebook.FacebookException;
import com.facebook.FacebookSdk;
import com.facebook.login.LoginBehavior;
import com.facebook.login.LoginManager;
import com.facebook.login.LoginResult;
import com.google.android.libraries.identity.googleid.GetGoogleIdOption;
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption;
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.concurrent.Executor;

/**
 * BMS Carrom native login (Dec 17, 2026 — fresh rebuild).
 *
 * This plugin REPLACES the whole old login implementation. There is
 * no browser anywhere in it: no authorize URL, no Chrome, no custom
 * tab, no deep-link return, no loopback listener.
 *
 * Google: the user's bottom-sheet spec (Dec 17 night, v13.0 phone
 * test showed NO sheet with the explicit-button option alone) —
 * Credential Manager with GetGoogleIdOption: serverClientId = the
 * Web OAuth client id, filterByAuthorizedAccounts=false (every
 * device Google account is offered, not only previously authorised
 * ones), autoSelectEnabled=false (the player always picks), hashed
 * nonce set. If the bottom sheet answers NoCredentialException
 * without showing (no eligible account for that option), the SAME
 * tap falls back once to GetSignInWithGoogleOption, the explicit
 * in-app chooser dialog, so a tap can never die silently with no
 * UI. The plugin returns a Google ID token minted for the Web
 * OAuth client id; GDScript exchanges it with Supabase
 * (grant_type=id_token, provider=google). Console side (exact):
 * Android OAuth client package com.musehiro.carrom + signing SHA-1
 * BB:C2:B0:42:FE:F5:7E:66:96:57:CC:76:42:9F:4D:4F:DF:79:79:08
 * (the ONE persisted keystore signs BOTH debug and release
 * sideload builds, so that single SHA-1 covers both; a Play build
 * later needs its own Android client with the Play signing SHA-1)
 * and serverClientId = the Web client id, never the Android one.
 *
 * Facebook: the Facebook Android SDK LoginManager in NATIVE_ONLY
 * behaviour — login happens in the installed Facebook app (SSO),
 * never in a browser/custom tab. It returns a Facebook access
 * token; GDScript exchanges it with Supabase
 * (grant_type=id_token, provider=facebook, id_token=<access token>,
 * the shape Supabase's own native-Facebook docs use). The SDK is
 * initialised manually on the first Facebook tap (the library's
 * auto-init provider is removed in this plugin's manifest), so a
 * missing Facebook client token can never break app startup — the
 * GDScript side refuses the tap honestly until it is configured.
 *
 * GDScript side (scripts/native_login.gd):
 *   googleSignIn(serverClientId, hashedNonce)
 *     -> googleSucceeded(idToken, email, displayName)
 *     -> googleFailed(message) / googleCancelled()
 *   cancelGoogle()
 *   facebookSignIn(appId, clientToken)
 *     -> facebookSucceeded(accessToken, facebookUserId)
 *     -> facebookFailed(message) / facebookCancelled()
 *   cancelFacebook()  (drops the pending result; the Facebook app
 *                      sheet itself cannot be dismissed by us)
 */
public class BmsNativeLogin extends GodotPlugin {

    private static final String TAG = "BmsNativeLogin";
    // A chooser that never answers must fail loudly and free the
    // button, not hang. 120 s matches the GDScript outer wait.
    private static final long GOOGLE_WATCHDOG_MS = 120000L;

    private final Handler uiHandler = new Handler(Looper.getMainLooper());
    // Dec 18 Google-timeout fix (Gemini checklist): Credential
    // Manager callbacks MUST land on the main thread. The old
    // single-thread background executor emitted Godot signals off
    // the main thread, so a picked account could hang the spinner
    // forever with no result and no error reaching GDScript.
    private final Executor callbackExecutor = uiHandler::post;

    private boolean googleInFlight = false;
    private int googleGeneration = 0;
    private CancellationSignal googleCancellation = null;

    private boolean facebookInFlight = false;
    private int facebookGeneration = 0;
    private CallbackManager facebookCallbackManager = null;
    private boolean facebookSdkReady = false;

    public BmsNativeLogin(Godot godot) {
        super(godot);
        // Dec 18: if the singleton ever fails to load on a phone,
        // logcat (tag BmsNativeLogin) proves whether this
        // constructor ran at all.
        Log.d(TAG, "BmsNativeLogin plugin constructed");
    }

    @NonNull
    @Override
    public String getPluginName() {
        return "BmsNativeLogin";
    }

    @NonNull
    @Override
    public Set<SignalInfo> getPluginSignals() {
        Set<SignalInfo> signals = new HashSet<>();
        signals.add(new SignalInfo("googleSucceeded", String.class, String.class, String.class));
        signals.add(new SignalInfo("googleFailed", String.class));
        signals.add(new SignalInfo("googleCancelled"));
        signals.add(new SignalInfo("facebookSucceeded", String.class, String.class));
        signals.add(new SignalInfo("facebookFailed", String.class));
        signals.add(new SignalInfo("facebookCancelled"));
        return signals;
    }

    /**
     * Godot 4.3 only exposes a plugin method to GDScript when it is
     * annotated {@link UsedByGodot} or listed here — the default
     * list is empty (the Dec 3 phone bug: methods invisible, every
     * tap silently fell back to the browser). Both are set on
     * purpose; never remove both.
     */
    @NonNull
    @Override
    public List<String> getPluginMethods() {
        return Arrays.asList("googleSignIn", "cancelGoogle",
                "facebookSignIn", "cancelFacebook");
    }

    // ------------------------------------------------------------ Google

    /**
     * Show the in-app Google account chooser for an explicit button
     * tap. {@code hashedNonce} is the SHA-256 hex of the raw nonce
     * GDScript will send to Supabase (Supabase hashes the raw nonce
     * and compares it with the ID token's nonce claim).
     */
    @UsedByGodot
    public void googleSignIn(final String serverClientId, final String hashedNonce) {
        final Activity activity = getActivity();
        if (activity == null) {
            Log.d(TAG, "BMS_AUTH google result=fail code=no_activity");
            uiHandler.post(() -> emitSignal("googleFailed",
                    "Google sign-in is not available (no activity)."));
            return;
        }
        if (serverClientId == null || serverClientId.isEmpty()) {
            Log.d(TAG, "BMS_AUTH google result=fail code=no_web_client_id");
            uiHandler.post(() -> emitSignal("googleFailed",
                    "Google sign-in is not configured yet (no Web client ID)."));
            return;
        }
        try {
            activity.runOnUiThread(() -> {
                try {
                    googleSignInOnUiThread(activity, serverClientId, hashedNonce);
                } catch (Throwable e) {
                    // Dec 21 Gmail-exit fix: an Error (OOM, missing
                    // class) here used to kill the whole game the
                    // moment the sheet opened. Fail as a signal.
                    googleInFlight = false;
                    Log.d(TAG, "BMS_AUTH google result=fail code=throwable exception="
                            + e.getClass().getSimpleName());
                    emitSignal("googleFailed",
                            "Google sign-in could not start. Please try again, or play as a guest.");
                }
            });
        } catch (Throwable e) {
            emitSignal("googleFailed",
                    "Google sign-in could not start. Please try again, or play as a guest.");
        }
    }

    /** Dismiss a Google chooser that is still showing (CANCEL/RETRY). */
    @UsedByGodot
    public void cancelGoogle() {
        final Activity activity = getActivity();
        if (activity == null) {
            return;
        }
        activity.runOnUiThread(() -> {
            if (!googleInFlight) {
                return;
            }
            Log.d(TAG, "cancelGoogle generation=" + googleGeneration);
            if (googleCancellation != null) {
                googleCancellation.cancel();
            }
        });
    }

    private void googleSignInOnUiThread(Activity activity, String serverClientId, String hashedNonce) {
        if (googleInFlight) {
            emitSignal("googleFailed", "Google sign-in is already in progress.");
            return;
        }
        googleInFlight = true;
        final int generation = ++googleGeneration;
        Log.d(TAG, "BMS_AUTH google start generation=" + generation);
        uiHandler.postDelayed(() -> {
            if (generation == googleGeneration && googleInFlight) {
                googleInFlight = false;
                googleGeneration++;
                Log.d(TAG, "BMS_AUTH google result=fail code=watchdog_timeout generation=" + generation);
                emitSignal("googleFailed",
                        "Google sign-in timed out — the account chooser did not respond. Please try again, or play as a guest.");
            }
        }, GOOGLE_WATCHDOG_MS);

        // Bottom sheet first (user spec, exact): Web client id as
        // serverClientId, all device accounts, no auto-select.
        GetGoogleIdOption.Builder optionBuilder = new GetGoogleIdOption.Builder()
                .setServerClientId(serverClientId)
                .setFilterByAuthorizedAccounts(false)
                .setAutoSelectEnabled(false);
        if (hashedNonce != null && !hashedNonce.isEmpty()) {
            optionBuilder.setNonce(hashedNonce);
        }
        GetCredentialRequest request = new GetCredentialRequest.Builder()
                .addCredentialOption(optionBuilder.build())
                .build();
        Log.d(TAG, "google bottom sheet requesting generation=" + generation
                + " package=" + activity.getPackageName());
        requestGoogleCredential(activity, request, generation, serverClientId, hashedNonce, true);
    }

    private void requestGoogleCredential(Activity activity, GetCredentialRequest request,
            final int generation, final String serverClientId, final String hashedNonce,
            final boolean bottomSheet) {
        CredentialManager credentialManager = CredentialManager.create(activity);
        googleCancellation = new CancellationSignal();
        try {
            credentialManager.getCredentialAsync(activity, request, googleCancellation,
                    callbackExecutor,
                    new CredentialManagerCallback<GetCredentialResponse, GetCredentialException>() {
                        @Override
                        public void onResult(GetCredentialResponse response) {
                            if (generation != googleGeneration) {
                                Log.d(TAG, "google onResult dropped: stale generation=" + generation);
                                return;
                            }
                            googleInFlight = false;
                            Log.d(TAG, "BMS_AUTH google credential_returned generation=" + generation);
                            try {
                                handleGoogleCredential(response.getCredential());
                            } catch (Throwable e) {
                                Log.d(TAG, "BMS_AUTH google result=fail code=throwable exception="
                                        + e.getClass().getSimpleName());
                                emitSignal("googleFailed",
                                        "Google sign-in returned an unreadable result. Please try again, or play as a guest.");
                            }
                        }

                        @Override
                        public void onError(GetCredentialException e) {
                            if (generation != googleGeneration) {
                                Log.d(TAG, "google onError dropped: stale generation=" + generation);
                                return;
                            }
                            Log.d(TAG, "BMS_AUTH google result=fail generation=" + generation
                                    + " bottomSheet=" + bottomSheet
                                    + " exception=" + e.getClass().getSimpleName()
                                    + " type=" + e.getType()
                                    + " message=" + e.getMessage());
                            // Bottom sheet showed nothing and found no
                            // eligible account: same tap, explicit
                            // chooser dialog, so the player always
                            // gets a picker (or a real error below).
                            if (bottomSheet && e instanceof NoCredentialException) {
                                uiHandler.post(() -> {
                                    if (generation != googleGeneration || !googleInFlight) {
                                        return;
                                    }
                                    Log.d(TAG, "google bottom sheet no credential;"
                                            + " explicit chooser fallback generation=" + generation);
                                    GetSignInWithGoogleOption.Builder fallback =
                                            new GetSignInWithGoogleOption.Builder(serverClientId);
                                    if (hashedNonce != null && !hashedNonce.isEmpty()) {
                                        fallback.setNonce(hashedNonce);
                                    }
                                    GetCredentialRequest fallbackRequest =
                                            new GetCredentialRequest.Builder()
                                                    .addCredentialOption(fallback.build())
                                                    .build();
                                    requestGoogleCredential(activity, fallbackRequest,
                                            generation, serverClientId, hashedNonce, false);
                                });
                                return;
                            }
                            googleInFlight = false;
                            try {
                                emitGoogleError(e);
                            } catch (Throwable ignored) {
                                emitSignal("googleFailed",
                                        "Google sign-in failed. Please try again, or play as a guest.");
                            }
                        }
                    });
        } catch (Throwable e) {
            googleInFlight = false;
            Log.d(TAG, "getCredentialAsync threw generation=" + generation
                    + " exception=" + e.getClass().getSimpleName() + " message=" + e.getMessage());
            emitSignal("googleFailed",
                    "Google sign-in could not start (" + e.getClass().getSimpleName()
                            + "). Please try again, or play as a guest.");
        }
    }

    private void emitGoogleError(GetCredentialException e) {
        if (e instanceof GetCredentialCancellationException) {
            emitSignal("googleCancelled");
        } else if (e instanceof NoCredentialException) {
            emitSignal("googleFailed",
                    "No Google account on this device. Add a Google account in Settings, then try again — or play as a guest.");
        } else if (e instanceof GetCredentialInterruptedException) {
            emitSignal("googleFailed",
                    "Google sign-in was interrupted. Please tap Continue with Google again.");
        } else if (e instanceof GetCredentialProviderConfigurationException
                || e instanceof GetCredentialUnsupportedException) {
            emitSignal("googleFailed",
                    "Google sign-in is not available on this device (Google Play services). Please update Google Play services, or play as a guest.");
        } else if (e instanceof GetCredentialUnknownException) {
            // Unknown is where a console mismatch lands (Android
            // OAuth client package/SHA-1, or a non-Web server client
            // id): show the real type+message, never a bare generic,
            // so the phone itself reports what to fix.
            emitSignal("googleFailed", "Google sign-in failed (" + detail(e)
                    + "). Please try again, or play as a guest.");
        } else {
            emitSignal("googleFailed", "Google sign-in failed (" + detail(e)
                    + "). Please try again, or play as a guest.");
        }
    }

    private static String detail(GetCredentialException e) {
        String msg = e.getMessage();
        return e.getClass().getSimpleName()
                + (msg != null && !msg.isEmpty() ? ": " + msg : "");
    }

    private void handleGoogleCredential(Credential credential) {
        if (credential instanceof CustomCredential
                && GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL.equals(credential.getType())) {
            try {
                GoogleIdTokenCredential googleCredential =
                        GoogleIdTokenCredential.createFrom(((CustomCredential) credential).getData());
                String idToken = googleCredential.getIdToken();
                if (idToken == null || idToken.isEmpty()) {
                    emitSignal("googleFailed", "Google sign-in did not return an ID token.");
                    return;
                }
                String email = googleCredential.getId() != null ? googleCredential.getId() : "";
                String displayName = googleCredential.getDisplayName() != null
                        ? googleCredential.getDisplayName() : "";
                Log.d(TAG, "BMS_AUTH google result=ok token_present=true");
            emitSignal("googleSucceeded", idToken, email, displayName);
            } catch (RuntimeException e) {
                Log.d(TAG, "Google ID token parse failed: " + e.getMessage());
                emitSignal("googleFailed", "Google sign-in returned an unreadable token. Please try again.");
            }
        } else {
            emitSignal("googleFailed", "Google sign-in returned an unexpected credential.");
        }
    }

    // ---------------------------------------------------------- Facebook

    /**
     * Native Facebook login via the installed Facebook app only
     * (LoginBehavior.NATIVE_ONLY — never a browser/custom tab).
     * {@code appId} / {@code clientToken} come from
     * backend_config.json at runtime; the SDK is initialised here,
     * on first use, never at app startup.
     */
    @UsedByGodot
    public void facebookSignIn(final String appId, final String clientToken) {
        final Activity activity = getActivity();
        if (activity == null) {
            emitSignal("facebookFailed", "Facebook sign-in is not available (no activity).");
            return;
        }
        if (appId == null || appId.isEmpty() || clientToken == null || clientToken.isEmpty()) {
            emitSignal("facebookFailed", "Facebook sign-in is not configured yet. Please use Google or play as a guest.");
            return;
        }
        try {
            activity.runOnUiThread(() -> facebookSignInOnUiThread(activity, appId, clientToken));
        } catch (Throwable e) {
            emitSignal("facebookFailed",
                    "Facebook sign-in could not start. Please try again, or use Google.");
        }
    }

    /**
     * Drop a pending Facebook result (CANCEL/RETRY in GDScript). The
     * Facebook app sheet cannot be dismissed by us; the generation
     * guard makes its late answer a no-op.
     */
    @UsedByGodot
    public void cancelFacebook() {
        facebookGeneration++;
        facebookInFlight = false;
    }

    private void facebookSignInOnUiThread(Activity activity, String appId, String clientToken) {
        if (facebookInFlight) {
            emitSignal("facebookFailed", "Facebook sign-in is already in progress.");
            return;
        }
        try {
            if (!facebookSdkReady) {
                FacebookSdk.setApplicationId(appId);
                FacebookSdk.setClientToken(clientToken);
                FacebookSdk.setAutoLogAppEventsEnabled(false);
                FacebookSdk.setAdvertiserIDCollectionEnabled(false);
                FacebookSdk.sdkInitialize(activity.getApplicationContext());
                facebookSdkReady = true;
            }
            facebookCallbackManager = CallbackManager.Factory.create();
            final int generation = ++facebookGeneration;
            facebookInFlight = true;
            LoginManager loginManager = LoginManager.getInstance();
            loginManager.setLoginBehavior(LoginBehavior.NATIVE_ONLY);
            loginManager.registerCallback(facebookCallbackManager,
                    new FacebookCallback<LoginResult>() {
                        @Override
                        public void onSuccess(LoginResult result) {
                            if (generation != facebookGeneration) {
                                return;
                            }
                            facebookInFlight = false;
                            if (result == null || result.getAccessToken() == null
                                    || result.getAccessToken().getToken() == null
                                    || result.getAccessToken().getToken().isEmpty()) {
                                emitSignal("facebookFailed",
                                        "Facebook sign-in did not return an access token.");
                                return;
                            }
                            String userId = result.getAccessToken().getUserId() != null
                                    ? result.getAccessToken().getUserId() : "";
                            emitSignal("facebookSucceeded",
                                    result.getAccessToken().getToken(), userId);
                        }

                        @Override
                        public void onCancel() {
                            if (generation != facebookGeneration) {
                                return;
                            }
                            facebookInFlight = false;
                            emitSignal("facebookCancelled");
                        }

                        @Override
                        public void onError(FacebookException error) {
                            if (generation != facebookGeneration) {
                                return;
                            }
                            facebookInFlight = false;
                            String msg = error != null ? error.getMessage() : null;
                            Log.d(TAG, "facebook onError generation=" + generation
                                    + " message=" + msg);
                            emitSignal("facebookFailed", friendlyFacebookError(msg));
                        }
                    });
            Log.d(TAG, "facebookSignIn entry generation=" + generation);
            loginManager.logIn(activity, Arrays.asList("public_profile", "email"));
        } catch (Throwable e) {
            facebookInFlight = false;
            Log.d(TAG, "facebookSignIn threw exception=" + e.getClass().getSimpleName()
                    + " message=" + e.getMessage());
            emitSignal("facebookFailed",
                    "Facebook sign-in could not start (" + e.getClass().getSimpleName()
                            + "). Please try again, or use Google.");
        }
    }

    private String friendlyFacebookError(String msg) {
        if (msg == null || msg.isEmpty()) {
            return "Facebook sign-in failed. Please try again.";
        }
        String lower = msg.toLowerCase();
        if (lower.contains("not installed") || lower.contains("no facebook app")
                || lower.contains("facebook app is not")) {
            return "Facebook sign-in needs the Facebook app installed on this phone. Please install it, or use Google.";
        }
        return msg;
    }

    /**
     * GodotPlugin lifecycle hook: the Facebook SDK answers through
     * the activity result. Forward it to the CallbackManager.
     */
    @Override
    public void onMainActivityResult(int requestCode, int resultCode, Intent data) {
        super.onMainActivityResult(requestCode, resultCode, data);
        if (facebookCallbackManager != null) {
            try {
                facebookCallbackManager.onActivityResult(requestCode, resultCode, data);
            } catch (Throwable e) {
                Log.d(TAG, "facebook onActivityResult threw exception="
                        + e.getClass().getSimpleName());
                if (facebookInFlight) {
                    facebookInFlight = false;
                    emitSignal("facebookFailed",
                            "Facebook sign-in failed. Please try again, or use Google.");
                }
            }
        }
    }
}
