package org.musehiro.carrom.googlesignin;

import android.app.Activity;
import android.os.CancellationSignal;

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

    private final Executor callbackExecutor = Executors.newSingleThreadExecutor();
    private boolean signInInFlight = false;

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
     * Show the native in-app Google account chooser and mint a Google
     * ID token for the given Web OAuth client id (the server client
     * id). Answers on signInSucceeded(idToken, email, displayName),
     * signInFailed(message) or signInCancelled(). A second call while
     * one is in flight fails fast instead of stacking choosers.
     */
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

    private void signInOnUiThread(Activity activity, String serverClientId) {
        if (signInInFlight) {
            emitSignal("signInFailed", "Google sign-in is already in progress.");
            return;
        }
        signInInFlight = true;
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
        CancellationSignal cancellationSignal = new CancellationSignal();
        // NOTE: the Java callback API is getCredentialAsync (credentials
        // 1.3.0) -- getCredential is the Kotlin suspend function only.
        // The Activity is passed as the Context; Credential Manager
        // launches the chooser UI from it.
        credentialManager.getCredentialAsync(activity, request, cancellationSignal, callbackExecutor,
                new CredentialManagerCallback<GetCredentialResponse, GetCredentialException>() {
                    @Override
                    public void onResult(GetCredentialResponse response) {
                        signInInFlight = false;
                        handleCredential(response.getCredential());
                    }

                    @Override
                    public void onError(GetCredentialException e) {
                        signInInFlight = false;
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
