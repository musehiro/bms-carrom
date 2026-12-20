#!/usr/bin/env python3
"""Restore the arm64 WebRTC GDExtension library into a universal APK.

Why: with BOTH armeabi-v7a and arm64-v8a enabled (Dec 19 2026, for
32-bit phones like Redmi A3), Godot 4.3's GDExtension export plugin
reports "No suitable library found" for webrtc_native (upstream ships
android arm64/x86_64 only, no arm32) and drops the library for ALL
architectures. That would silently downgrade 64-bit phones from P2P
WebRTC to the relay transport.

Fix: after the Godot export, inject
lib/arm64-v8a/libwebrtc_native.android.template_release.arm64.so
(stored, uncompressed), zipalign -p (page-align native libs, needed
because extractNativeLibs=false), and re-sign with the SAME keystore
the export preset uses, so the APK still installs as an update.

32-bit phones simply have no WebRTC library: the extension fails to
load, NetClient.webrtc_available() is false, and online play uses the
existing Supabase Broadcast relay transport (net_client.gd v7 relay).

Usage: inject_arm64_webrtc.py <apk>   (rewrites the apk in place)
The keystore password is read from export_presets.cfg at runtime and
passed to apksigner via environment, never printed or stored.
"""
import os
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIB_SRC = ROOT / "addons/webrtc_native/lib/libwebrtc_native.android.template_release.arm64.so"
LIB_DST = "lib/arm64-v8a/libwebrtc_native.android.template_release.arm64.so"
BUILD_TOOLS = Path.home() / "workspace/android-sdk/build-tools/36.0.0"


def preset_value(text, key):
    m = re.search(rf'^{re.escape(key)}="([^"]*)"', text, re.M)
    return m.group(1) if m else None


def main():
    apk = Path(sys.argv[1]).resolve()
    assert LIB_SRC.is_file(), f"missing {LIB_SRC}"
    with zipfile.ZipFile(apk) as z:
        names = z.namelist()
        assert "lib/armeabi-v7a/libgodot_android.so" in names, "no 32-bit godot lib"
        assert "lib/arm64-v8a/libgodot_android.so" in names, "no 64-bit godot lib"
        if LIB_DST in names:
            print("webrtc arm64 lib already present, nothing to do")
            return

    preset = (ROOT / "export_presets.cfg").read_text()
    password = preset_value(preset, "keystore/debug_password")
    assert password, "keystore password not found in export_presets.cfg"
    keystore = Path.home() / "workspace/carrom-prep/carrom-v81-debug.keystore"
    assert keystore.is_file(), f"missing {keystore}"

    unsigned = apk.with_suffix(".unsigned.apk")
    aligned = apk.with_suffix(".aligned.apk")
    with zipfile.ZipFile(apk) as zin, zipfile.ZipFile(unsigned, "w") as zout:
        for item in zin.infolist():
            if item.filename.startswith("META-INF/") and item.filename.rsplit(".", 1)[-1] in (
                "SF", "RSA", "DSA", "EC", "MF",
            ):
                continue  # old signature, apksigner re-adds
            data = zin.read(item.filename)
            info = zipfile.ZipInfo(item.filename, date_time=item.date_time)
            info.compress_type = item.compress_type
            info.external_attr = item.external_attr
            zout.writestr(info, data)
        info = zipfile.ZipInfo(LIB_DST, date_time=(1981, 1, 1, 1, 1, 0))
        info.compress_type = zipfile.ZIP_STORED
        zout.writestr(info, LIB_SRC.read_bytes())

    subprocess.run(
        [str(BUILD_TOOLS / "zipalign"), "-p", "-f", "4", str(unsigned), str(aligned)],
        check=True,
    )
    env = dict(os.environ, CARROM_KS_PASS=password)
    subprocess.run(
        [
            str(BUILD_TOOLS / "apksigner"), "sign",
            "--ks", str(keystore),
            "--ks-key-alias", "androiddebugkey",
            "--ks-pass", "env:CARROM_KS_PASS",
            "--key-pass", "env:CARROM_KS_PASS",
            "--out", str(apk), str(aligned),
        ],
        check=True, env=env,
    )
    unsigned.unlink()
    aligned.unlink()
    print(f"injected {LIB_DST} ({LIB_SRC.stat().st_size} bytes), re-signed {apk.name}")


if __name__ == "__main__":
    main()
