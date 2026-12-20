#!/bin/bash
# Builds the file for Google Play: build/SmolFlock-<version>-play.aab
#
# It differs from the APK in one way: it does not update itself, because Google does
# that and forbids anything else. Needs android/key.properties with the release key.
set -euo pipefail
cd "$(dirname "$0")/../.."

[[ -f android/key.properties ]] || { echo 'android/key.properties is missing' >&2; exit 1; }
version=$(sed -nE 's/^version: ([0-9.]+).*/\1/p' pubspec.yaml)
build=$(sed -nE 's/^version: .*\+([0-9]+)/\1/p' pubspec.yaml)
bundle=build/SmolFlock-$version-play.aab

# The same number as the APK, which Flutter makes larger by 2000.
SMOLFLOCK_STORE=1 flutter build appbundle --release --target-platform android-arm64 \
  --build-number $((2000 + build)) --dart-define=SMOLFLOCK_STORE=true
cp build/app/outputs/bundle/release/app-release.aab "$bundle"

manifest=$(find build/app/intermediates/merged_manifests/release -name AndroidManifest.xml | head -1)
if grep -qE 'REQUEST_INSTALL_PACKAGES|\.updates"' "$manifest"; then
  echo 'This build could still install updates, which Google forbids' >&2
  exit 1
fi
processors=$(unzip -Z1 "$bundle" | sed -nE 's|^base/lib/([^/]+)/.*|\1|p' | sort -u | xargs)
[[ $processors == arm64-v8a ]] ||
  { echo "It would crash on some of these phones: $processors" >&2; exit 1; }
expected=FD:B0:F9:9A:F0:9D:CA:EE:88:C4:22:A9:DF:F6:4C:05:B3:22:A9:9D:98:DB:E1:79:9A:73:0D:0E:3D:5F:1F:51
keytool -printcert -jarfile "$bundle" | grep -q "$expected" ||
  { echo 'Signed with the wrong key' >&2; exit 1; }
echo "$bundle"
