#!/bin/bash
# Buduje podpisany APK gry na Meta Quest. Wymaga: Node 18+, Javy 17+, ANDROID_HOME,
# KLUCZ_PLIK (plik klucza) i KLUCZ_HASLO (hasło do niego). WERSJA: numer, z każdym wydaniem większy.
set -euo pipefail
TU="$(cd "$(dirname "$0")" && pwd)"
: "${ANDROID_HOME:?}" "${KLUCZ_PLIK:?}" "${KLUCZ_HASLO:?}"
export KLUCZ_HASLO WERSJA="${WERSJA:-1}"
B="$TU/build"; rm -rf "$B"; mkdir -p "$B/narzedzie" "$B/projekt" "$HOME/.bubblewrap"

npm install --silent --no-audit --no-fund --prefix "$B/narzedzie" @meta-quest/bubblewrap-cli@1.24.1
# Bubblewrap pyta o te ścieżki przy pierwszym uruchomieniu; projekt i tak składa niżej Gradle.
[ -e "$HOME/.bubblewrap/config.json" ] || printf '{"jdkPath":"%s","androidSdkPath":"%s"}' "${JAVA_HOME:-/usr}" "$ANDROID_HOME" > "$HOME/.bubblewrap/config.json"

cd "$B/projekt"
node -e '
  const fs = require("fs"), m = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
  m.appVersionCode = Number(process.env.WERSJA); m.appVersion = process.env.WERSJA;
  fs.writeFileSync("twa-manifest.json", JSON.stringify(m, null, 2));' "$TU/twa-manifest.json"
"$B/narzedzie/node_modules/.bin/bubblewrap" update --skipVersionUpgrade

# Poprawki, które zaleca dokumentacja Meta: docelowy Android 34 i mavenCentral zamiast zamkniętego jcenter.
sed -i 's/jcenter()/mavenCentral()/' build.gradle
sed -i -E 's/compileSdkVersion [0-9]+/compileSdkVersion 36/; s/targetSdkVersion [0-9]+/targetSdkVersion 34/' app/build.gradle
grep -q 'targetSdkVersion 34' app/build.gradle

chmod +x gradlew
./gradlew --no-daemon -q assembleRelease
N="$ANDROID_HOME/build-tools/35.0.0"; APK="$TU/build/twierdza-pod-biurkiem-$WERSJA.apk"
"$N/zipalign" -p -f 4 app/build/outputs/apk/release/app-release-unsigned.apk "$B/projekt/wyrownany.apk"
"$N/apksigner" sign --ks "$KLUCZ_PLIK" --ks-key-alias android --ks-pass env:KLUCZ_HASLO --out "$APK" "$B/projekt/wyrownany.apk"
"$N/apksigner" verify --print-certs "$APK" | grep 'SHA-256'
"$N/aapt" dump badging "$APK" | grep -E '^package|sdkVersion|targetSdkVersion|^application-label:'
echo "GOTOWE: $APK"
