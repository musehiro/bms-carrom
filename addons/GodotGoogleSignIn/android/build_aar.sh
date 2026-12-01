#!/bin/bash
# Build the GodotGoogleSignIn .aar files (debug + release) into
# addons/GodotGoogleSignIn/bin/ — the files the Godot Android export
# packages into the APK (see export_plugin.gd).
#
# Run from the repo root (or anywhere — it finds its own dir):
#   bash addons/GodotGoogleSignIn/android/build_aar.sh
#
# Needs: JDK 17 (java on PATH or JAVA_HOME) + the Android SDK
# (ANDROID_HOME or ANDROID_SDK_ROOT, or ~/Android/Sdk). Gradle is
# downloaded once (~130 MB, gradle-8.5) into android/.gradle-dist/
# when no `gradle` is on PATH. The first build also downloads the
# Android Gradle Plugin + the Credential Manager libraries from
# Google Maven / Maven Central, so it needs the network.
#
# Outputs:
#   bin/debug/GodotGoogleSignIn-debug.aar
#   bin/release/GodotGoogleSignIn-release.aar
# Both must be committed — the export reads them from the repo.
set -e
cd "$(dirname "$0")"

if [ -n "$JAVA_HOME" ] && [ -x "$JAVA_HOME/bin/java" ]; then
    JAVA="$JAVA_HOME/bin/java"
elif command -v java >/dev/null 2>&1; then
    JAVA="$(command -v java)"
else
    echo "ERROR: JDK 17 is required (java not on PATH, JAVA_HOME unset)." >&2
    exit 1
fi
"$JAVA" -version 2>&1 | head -1

if [ -z "$ANDROID_HOME" ]; then
    if [ -n "$ANDROID_SDK_ROOT" ]; then
        ANDROID_HOME="$ANDROID_SDK_ROOT"
    elif [ -d "$HOME/Android/Sdk" ]; then
        ANDROID_HOME="$HOME/Android/Sdk"
    else
        echo "ERROR: set ANDROID_HOME to the Android SDK (no SDK found)." >&2
        exit 1
    fi
fi
export ANDROID_HOME
echo "ANDROID_HOME=$ANDROID_HOME"

GRADLE_BIN=""
if command -v gradle >/dev/null 2>&1; then
    GRADLE_BIN="gradle"
else
    DIST_DIR=".gradle-dist"
    if [ ! -x "$DIST_DIR/gradle-8.5/bin/gradle" ]; then
        echo "Downloading Gradle 8.5..."
        mkdir -p "$DIST_DIR"
        curl -sL -o "$DIST_DIR/gradle-8.5-bin.zip" \
            https://services.gradle.org/distributions/gradle-8.5-bin.zip
        (cd "$DIST_DIR" && unzip -o -q gradle-8.5-bin.zip)
        rm -f "$DIST_DIR/gradle-8.5-bin.zip"
    fi
    GRADLE_BIN="$DIST_DIR/gradle-8.5/bin/gradle"
fi

"$GRADLE_BIN" assembleDebug assembleRelease

mkdir -p ../bin/debug ../bin/release
cp build/outputs/aar/googlesignin-debug.aar ../bin/debug/GodotGoogleSignIn-debug.aar
cp build/outputs/aar/googlesignin-release.aar ../bin/release/GodotGoogleSignIn-release.aar

echo "--- verifying ---"
for aar in ../bin/debug/GodotGoogleSignIn-debug.aar ../bin/release/GodotGoogleSignIn-release.aar; do
    echo "$aar:"
    unzip -l "$aar" | grep -E 'GodotGoogleSignIn|AndroidManifest.xml|classes.jar'
done
echo "OK: both .aar files built."
