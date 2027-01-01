#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -z "${TESTBEK_SIGNING:-}" ]]; then
  echo "Signing not configured. Unsigned APK is available as a build artifact only."
  exit 0
fi
umask 077
TEMP="$(mktemp -d)"
trap 'rm -rf "$TEMP"' EXIT
export TEMP
python3 - <<'PY'
import base64, json, os, pathlib
key=json.loads(os.environ['TESTBEK_SIGNING'])
p=pathlib.Path(os.environ['TEMP'])
(p/'testbek.p12').write_bytes(base64.b64decode(key['keystore'],validate=True))
(p/'password').write_text(key['password']+'\n')
PY
unset TESTBEK_SIGNING
BT="${ANDROID_HOME}/build-tools/35.0.0"
"$BT/apksigner" sign --ks "$TEMP/testbek.p12" --ks-type PKCS12 --ks-key-alias testbek --ks-pass "file:$TEMP/password" --key-pass "file:$TEMP/password" --out android/out/Testbek.apk android/out/Testbek-unsigned.apk
"$BT/apksigner" verify --verbose android/out/Testbek.apk
python3 - <<'PY'
import xml.etree.ElementTree as ET,hashlib,json,pathlib,re
m=ET.parse('android/src/main/AndroidManifest.xml').getroot()
a='{http://schemas.android.com/apk/res/android}'
v=m.attrib[a+'versionName']; c=int(m.attrib[a+'versionCode'])
assert re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', v)
old=pathlib.Path('android/update.json')
if old.exists() and int(json.loads(old.read_text())['versionCode']) >= c:
    print('Published version is already current. Increase versionCode and versionName when releasing.')
    raise SystemExit(0)
pathlib.Path('android/out/update.json').write_text(json.dumps({'packageName':m.attrib['package'],'versionCode':c,'versionName':v,'sha256':hashlib.sha256(pathlib.Path('android/out/Testbek.apk').read_bytes()).hexdigest(),'downloadUrl':f'https://github.com/Sanjarbek7364/testbek-minus/releases/download/android-v{v}/Testbek.apk'},indent=2)+'\n')
PY
[[ -f android/out/update.json ]] || exit 0
VERSION=$(python3 -c 'import json;print(json.load(open("android/out/update.json"))["versionName"])')
TAG="android-v$VERSION"
if gh release view "$TAG" >/dev/null 2>&1; then
  echo "Release already exists; refusing to replace its signed APK."
  exit 1
fi
gh release create "$TAG" android/out/Testbek.apk --latest=false --target "$GITHUB_SHA" --title "Testbek Android $VERSION" --notes "Android APK. Verified update manifest and package signature."
cp android/out/update.json android/update.json
git config user.name 'github-actions[bot]'
git config user.email '41898282+github-actions[bot]@users.noreply.github.com'
git add android/update.json
git commit -m "Publish Testbek Android $VERSION update manifest"
git push origin HEAD:main
