@tool
extends EditorPlugin

## BmsNativeLogin — fresh native login (Dec 17, 2026).
## Editor side: registers the Android export plugin, which packages
## the prebuilt .aar (addons/BmsNativeLogin/bin/) + the Credential
## Manager / Facebook Login Maven dependencies into the APK, and
## injects the Facebook app-id meta-data (read from
## backend_config.json at export time, so the value lives in ONE
## place). The Facebook client token is injected the same way when
## configured; the SDK itself is initialised manually at runtime
## (see the Java), never at app startup. No autoload:
## scripts/native_login.gd talks to the Engine singleton directly
## (owned by Accounts).

var _export_plugin: AndroidExportPlugin

func _enter_tree() -> void:
	_add_plugin()

func _exit_tree() -> void:
	_remove_plugin()

func _add_plugin() -> void:
	_export_plugin = AndroidExportPlugin.new()
	add_export_plugin(_export_plugin)

func _remove_plugin() -> void:
	remove_export_plugin(_export_plugin)
	_export_plugin = null

class AndroidExportPlugin extends EditorExportPlugin:
	var _plugin_name = &"BmsNativeLogin"

	func _supports_platform(platform):
		if platform is EditorExportPlatformAndroid:
			return true
		return false

	func _get_android_libraries(platform, debug):
		if debug:
			return PackedStringArray([_plugin_name + "/bin/debug/" + _plugin_name + "-debug.aar"])
		else:
			return PackedStringArray([_plugin_name + "/bin/release/" + _plugin_name + "-release.aar"])

	func _get_android_dependencies(platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
		if not _supports_platform(platform):
			return PackedStringArray()
		return PackedStringArray([
			"androidx.credentials:credentials:1.3.0",
			"androidx.credentials:credentials-play-services-auth:1.3.0",
			"com.google.android.libraries.identity.googleid:googleid:1.1.1",
			"com.facebook.android:facebook-login:17.0.2",
		])

	## Facebook app id (+ client token when configured) as manifest
	## meta-data, from backend_config.json. The leading "\ " keeps
	## the numeric app id a string in the merged manifest.
	func _get_android_manifest_application_element_contents(platform: EditorExportPlatform, debug: bool) -> String:
		if not _supports_platform(platform):
			return ""
		var cfg := _read_backend_config()
		var app_id := String(cfg.get("facebook_app_id", "")).strip_edges()
		if app_id == "":
			return ""
		var contents := "<meta-data android:name=\"com.facebook.sdk.ApplicationId\" android:value=\"\\ %s\" />" % app_id
		var client_token := String(cfg.get("facebook_client_token", "")).strip_edges()
		if client_token != "":
			contents += "\n<meta-data android:name=\"com.facebook.sdk.ClientToken\" android:value=\"%s\" />" % client_token
		return contents

	func _read_backend_config() -> Dictionary:
		var path := "res://backend_config.json"
		if not FileAccess.file_exists(path):
			return {}
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		return parsed if parsed is Dictionary else {}

	func _get_name():
		return _plugin_name
