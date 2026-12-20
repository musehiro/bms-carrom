# Consumer ProGuard/R8 rules for BmsNativeLogin (Dec 18, 2026 —
# Gemini consult for the v13.1 red "not available"): if a future
# release build ever enables minify, R8 must never strip/rename
# the plugin class, its Godot constructor, or the @UsedByGodot
# methods GDScript calls by exact name, and must keep the
# annotation itself (Godot discovers methods through it).
-keep class org.musehiro.carrom.nativelogin.BmsNativeLogin {
    public <init>(org.godotengine.godot.Godot);
    @org.godotengine.godot.plugin.UsedByGodot *;
    public java.lang.String getPluginName();
    public java.util.List getPluginMethods();
    public java.util.Set getPluginSignals();
}
-keepattributes *Annotation*
