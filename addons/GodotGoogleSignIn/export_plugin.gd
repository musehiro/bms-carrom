@tool
extends EditorPlugin

## GodotGoogleSignIn — native Google sign-in (v7).
## Editor side: registers the Android export plugin, which packages
## the prebuilt .aar (addons/GodotGoogleSignIn/bin/) + the Credential
## Manager Maven dependencies into the APK. The .aar is built by
## addons/GodotGoogleSignIn/android/build_aar.sh — it MUST exist before
## export (see addons/GodotGoogleSignIn/README.md). No export options:
## the Web client id comes from backend_config.json at runtime, not
## from the export. No autoload: scripts/google_signin.gd talks to
## the Engine singleton directly (owned by Accounts).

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
	var _plugin_name = &"GodotGoogleSignIn"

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
		])

	func _get_name():
		return _plugin_name
