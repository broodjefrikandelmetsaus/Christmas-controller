#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ ! -f android/gradlew ]]; then
  echo "Generating a clean Flutter Android project..."
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT
  flutter create \
    --template app \
    --platforms android \
    --org nl.christmaspremium \
    --project-name christmas_premium_hue \
    "$TMP_DIR/project"
  mkdir -p android
  cp -a "$TMP_DIR/project/android/." android/
fi

PACKAGE_DIR="android/app/src/main/kotlin/nl/christmaspremium/christmas_premium_hue"
mkdir -p "$PACKAGE_DIR"
install -m 0644 platform/android/MainActivity.kt "$PACKAGE_DIR/MainActivity.kt"
install -m 0644 platform/android/HueEffectService.kt "$PACKAGE_DIR/HueEffectService.kt"

# Install the custom Christmas launcher icon.
ICON_DIR="android/app/src/main/res/drawable-nodpi"
mkdir -p "$ICON_DIR"
install -m 0644 platform/android/christmas_icon.jpg "$ICON_DIR/christmas_icon.jpg"

python3 - <<'PY'
from pathlib import Path

manifest = Path("android/app/src/main/AndroidManifest.xml")
text = manifest.read_text(encoding="utf-8")

permissions = [
    "android.permission.INTERNET",
    "android.permission.ACCESS_NETWORK_STATE",
    "android.permission.CHANGE_NETWORK_STATE",
    "android.permission.CHANGE_WIFI_STATE",
    "android.permission.FOREGROUND_SERVICE",
    "android.permission.FOREGROUND_SERVICE_CONNECTED_DEVICE",
    "android.permission.POST_NOTIFICATIONS",
]
for permission in permissions:
    marker = f'android:name="{permission}"'
    if marker not in text:
        text = text.replace(
            "<application",
            f'    <uses-permission android:name="{permission}" />\n    <application',
            1,
        )

service = """
        <service
            android:name=".HueEffectService"
            android:enabled="true"
            android:exported="false"
            android:stopWithTask="false"
            android:foregroundServiceType="connectedDevice" />
"""
if "HueEffectService" not in text:
    text = text.replace("</application>", service + "\n    </application>", 1)

text = text.replace('android:label="christmas_premium_hue"', 'android:label="Christmas Premium"')
text = text.replace('android:icon="@mipmap/ic_launcher"', 'android:icon="@drawable/christmas_icon"')
manifest.write_text(text, encoding="utf-8")
PY

echo "Android platform ready."
