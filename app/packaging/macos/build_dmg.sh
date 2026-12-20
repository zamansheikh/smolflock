#!/bin/bash
# Builds the Mac app and puts it into a disk image: build/SmolFlock-<version>.dmg
#
# Without SIGN_IDENTITY the app is signed "ad hoc": it runs, but macOS asks people
# to confirm that they trust it. With a "Developer ID Application" certificate, set
#   SIGN_IDENTITY   its name
#   NOTARY_PROFILE  a profile made with `xcrun notarytool store-credentials`
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
cd "$here/../.."
version=$(sed -nE 's/^version: ([0-9.]+).*/\1/p' pubspec.yaml)
app=build/macos/Build/Products/Release/SmolFlock.app
dmg=build/SmolFlock-$version.dmg

flutter build macos --release

# Xcode adds an entitlement for debuggers when it signs locally, so sign again.
sign=(codesign --force --sign "${SIGN_IDENTITY:--}")
if [[ -n ${SIGN_IDENTITY:-} ]]; then
  sign+=(--options runtime --timestamp)
fi
# Sparkle has programs of its own inside, and they come first.
sparkle=$app/Contents/Frameworks/Sparkle.framework/Versions/B
for item in XPCServices/Installer.xpc XPCServices/Downloader.xpc Autoupdate Updater.app; do
  "${sign[@]}" --options runtime --preserve-metadata=entitlements "$sparkle/$item"
done
find "$app/Contents/Frameworks" -maxdepth 1 \( -name '*.framework' -o -name '*.dylib' \) \
  -print0 | while IFS= read -r -d '' item; do "${sign[@]}" "$item"; done
# Xcode would fill in the name of the app.
id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Contents/Info.plist")
sed "s/\$(PRODUCT_BUNDLE_IDENTIFIER)/$id/" macos/Runner/Release.entitlements \
  > build/mac.entitlements
"${sign[@]}" --entitlements build/mac.entitlements "$app"
codesign --verify --deep --strict "$app"

# dmgbuild draws the window without Finder, so this also works on a server.
python3 -m venv build/dmg-tools
build/dmg-tools/bin/pip install --quiet 'dmgbuild==2.0.0'
rm -f "$dmg"
build/dmg-tools/bin/dmgbuild -s "$here/dmg_settings.py" -D app="$app" -D here="$here" \
  "SmolFlock" "$dmg"

if [[ -n ${SIGN_IDENTITY:-} ]]; then
  codesign --sign "$SIGN_IDENTITY" --timestamp "$dmg"
  xcrun notarytool submit "$dmg" --keychain-profile "${NOTARY_PROFILE:?}" --wait
  xcrun stapler staple "$dmg"
fi
echo "$dmg"
