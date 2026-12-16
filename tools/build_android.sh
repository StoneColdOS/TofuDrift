#!/bin/sh
# Build a signed Android APK without the Android SDK (cloud workspace setup):
#   - Godot 4.8 Android templates in ~/.local/share/godot/export_templates/4.8.stable/
#   - editor setting export/android/android_sdk_path pointing at a stub SDK folder
#     (Godot only checks that platform-tools, build-tools/36.1.0, platforms/android-36 exist)
#   - unsigned release export, then v2-signed by tools/sign_apk.py with export/tofudrift_key.pem
set -e
GODOT=${GODOT:-godot}
mkdir -p export
"$GODOT" --headless --path . --export-release "Android" export/tofudrift-unsigned.apk
python3 -I tools/sign_apk.py export/tofudrift-unsigned.apk export/tofudrift.apk export/tofudrift_key.pem
rm export/tofudrift-unsigned.apk
