#!/bin/bash
# Build the BmsNativeLogin .aar files (debug + release) into
# addons/BmsNativeLogin/bin/ — the files the Godot Android export
# packages into the APK (see export_plugin.gd). Both must be
# committed; CI rebuilds them from the tracked Java every run.
#
# Needs JDK 17 + the Android SDK (ANDROID_HOME / ANDROID_SDK_ROOT /
# ~/Android/Sdk). Gradle 8.5 is downloaded once into
# android/.gradle-dist/ when no gradle is on PATH.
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

"$GRADLE_BIN" --no-daemon assembleDebug assembleRelease

mkdir -p ../bin/debug ../bin/release
cp build/outputs/aar/bmsnativelogin-debug.aar ../bin/debug/BmsNativeLogin-debug.aar
cp build/outputs/aar/bmsnativelogin-release.aar ../bin/release/BmsNativeLogin-release.aar


# AGP 8 strips the manifest package attribute (namespace replaces it),
# but the Godot 4.3 export template's manifest merger still requires
# 'package' in library AAR manifests (v13.0 export failed without it).
# Re-inject it into both AARs after every build.
python3 - <<'PYEOF'
import zipfile, shutil
for aar in ['../bin/debug/BmsNativeLogin-debug.aar','../bin/release/BmsNativeLogin-release.aar']:
    zin=zipfile.ZipFile(aar); items={n:zin.read(n) for n in zin.namelist()}; zin.close()
    m=items['AndroidManifest.xml'].decode()
    if 'package=' not in m:
        m=m.replace('<manifest xmlns:android=', '<manifest package="org.musehiro.carrom.nativelogin"\n    xmlns:android=',1)
        items['AndroidManifest.xml']=m.encode()
        tmp=aar+'.tmp'
        with zipfile.ZipFile(tmp,'w',zipfile.ZIP_DEFLATED) as z:
            for n,d in items.items(): z.writestr(n,d)
        shutil.move(tmp,aar)
    print(aar, 'manifest package ok')
PYEOF

echo "--- verifying ---"
for aar in ../bin/debug/BmsNativeLogin-debug.aar ../bin/release/BmsNativeLogin-release.aar; do
    echo "$aar:"
    unzip -l "$aar" | grep -E 'classes.jar|AndroidManifest.xml'
done
echo "OK: both .aar files built."
