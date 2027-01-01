#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 android/prepare_assets.py
node --check android/generated-check.mjs
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
: "${SDK:?Android SDK is required}"
BT="$SDK/build-tools/35.0.0"
PLATFORM="$SDK/platforms/android-35/android.jar"
test -f "$PLATFORM"; test -x "$BT/aapt2"; test -x "$BT/d8"
rm -rf android/out
mkdir -p android/out/{generated,classes,dex}
"$BT/aapt2" compile --dir android/src/main/res -o android/out/res.zip
"$BT/aapt2" link -o android/out/base.apk -I "$PLATFORM" --manifest android/src/main/AndroidManifest.xml --java android/out/generated -A android/src/main/assets android/out/res.zip
find android/src/main/java android/out/generated -name '*.java' -print > android/out/sources.txt
javac -encoding UTF-8 -source 8 -target 8 -classpath "$PLATFORM" -d android/out/classes @android/out/sources.txt
find android/out/classes -name '*.class' -print > android/out/classfiles.txt
"$BT/d8" --min-api 24 --lib "$PLATFORM" --output android/out/dex @android/out/classfiles.txt
cp android/out/base.apk android/out/unaligned.apk
(cd android/out/dex && zip -q -j ../unaligned.apk classes*.dex)
"$BT/zipalign" -f -p 4 android/out/unaligned.apk android/out/Testbek-unsigned.apk
"$BT/zipalign" -c -p 4 android/out/Testbek-unsigned.apk
"$BT/aapt2" dump badging android/out/Testbek-unsigned.apk > android/out/badging.txt
head -12 android/out/badging.txt
