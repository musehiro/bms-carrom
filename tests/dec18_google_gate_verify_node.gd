extends Node

## Dec 18, 2026 Google gate verify (v13.1 phone screenshot 6456:
## red "GOOGLE SIGN-IN IS NOT AVAILABLE RIGHT NOW" before any
## sheet). Desktop proof only — the real bottom sheet can only be
## proven on Buddhika's phone in the next APK.
## Run: xvfb-run godot --resolution 720x1640 --path . \
##   res://tests/dec18_google_gate_verify.tscn

var _passed := 0
var _failed := 0

class BrokenPlugin:
	extends RefCounted
	signal googleSucceeded(id_token: String, email: String, display_name: String)
	signal googleFailed(message: String)
	signal googleCancelled
	# cancelGoogle deliberately missing.

class GoodPlugin:
	extends RefCounted
	signal googleSucceeded(id_token: String, email: String, display_name: String)
	signal googleFailed(message: String)
	signal googleCancelled
	signal facebookSucceeded(access_token: String, facebook_user_id: String)
	signal facebookFailed(message: String)
	signal facebookCancelled
	func googleSignIn(_id: String, _nonce: String) -> void:
		googleSucceeded.emit("tok", "a@b.c", "A")
	func cancelGoogle() -> void:
		pass
	func facebookSignIn(_app: String, _tok: String) -> void:
		facebookSucceeded.emit("ftok", "fb1")
	func cancelFacebook() -> void:
		pass

func _check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("PASS: ", name)
	else:
		_failed += 1
		print("FAIL: ", name, (" — " + detail if detail != "" else ""))

func _ready() -> void:
	_run()

func _run() -> void:
	var wrapper = load("res://scripts/native_login.gd").new()
	add_child(wrapper)
	# Desktop, no plugin: exact reason, not a bare generic.
	_check("gate: unavailable with no plugin", not wrapper.google_available())
	_check("gate: exact reason on desktop",
		wrapper.google_unavailable_reason() == "not an Android build",
		wrapper.google_unavailable_reason())
	# Broken mock: exact missing piece named.
	wrapper.set_test_plugin(BrokenPlugin.new())
	_check("gate: broken mock unavailable", not wrapper.google_available())
	_check("gate: broken mock names missing method",
		wrapper.google_unavailable_reason() == "missing method: googleSignIn",
		wrapper.google_unavailable_reason())
	# Good mock: available, sign-in resolves through name-based
	# connect + plugin.call (the JNISingleton-safe path).
	wrapper.set_test_plugin(GoodPlugin.new())
	_check("gate: good mock available", wrapper.google_available(),
		wrapper.google_unavailable_reason())
	var res: Dictionary = await wrapper.google_sign_in(
		"956452625463-j1sjlbkr7me6gpevv6c9bmonjbuuj01b.apps.googleusercontent.com",
		"hashed-nonce")
	_check("gate: good mock sign-in ok", bool(res.get("ok", false)), str(res))
	wrapper.set_test_plugin(null)

	# Source gates: the real-plugin path must NOT false-negative on
	# JNISingleton introspection, and the red text must carry the
	# exact reason. No browser OAuth anywhere.
	var native_src := FileAccess.get_file_as_string("res://scripts/native_login.gd")
	_check("gate: no has_method on real plugin",
		not native_src.contains("_get_plugin().has_method")
		and not native_src.contains("\tplugin.has_method")
		and not native_src.contains(" plugin.has_method"))
	_check("gate: no signal property access on plugin",
		not native_src.contains("plugin.googleSucceeded")
		and not native_src.contains("plugin.facebookSucceeded"))
	_check("gate: singleton-existence gate for real plugin",
		native_src.contains("BmsNativeLogin plugin not loaded (singleton missing)"))
	_check("gate: name-based connect + call",
		native_src.contains("plugin.connect(sig, cb)")
		and native_src.contains("plugin.call(\"googleSignIn\""))
	var accounts_src := FileAccess.get_file_as_string("res://scripts/accounts.gd")
	_check("gate: accounts propagates exact reason",
		accounts_src.contains("_native.google_unavailable_reason()"))
	_check("gate: red text carries exact reason",
		accounts_src.contains(
			"Google sign-in is not available right now (%s)"))
	_check("gate: no browser OAuth",
		not native_src.contains("shell_open")
		and not accounts_src.contains("shell_open"))
	var rules := FileAccess.get_file_as_string(
		"res://addons/BmsNativeLogin/android/consumer-rules.pro")
	_check("gate: R8 keep rules for plugin + UsedByGodot",
		rules.contains("-keep class org.musehiro.carrom.nativelogin.BmsNativeLogin")
		and rules.contains("UsedByGodot"))
	var java_src := FileAccess.get_file_as_string(
		"res://addons/BmsNativeLogin/android/src/main/java/org/musehiro/carrom/nativelogin/BmsNativeLogin.java")
	_check("gate: bottom sheet spec intact",
		java_src.contains("setFilterByAuthorizedAccounts(false)")
		and java_src.contains("setAutoSelectEnabled(false)")
		and java_src.contains("GetSignInWithGoogleOption"))
	_check("gate: plugin construction logged",
		java_src.contains("BmsNativeLogin plugin constructed"))

	print("dec18_google_gate: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)
