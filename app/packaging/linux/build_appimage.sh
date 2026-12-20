#!/bin/bash
# Builds the Linux app as one file: build/SmolFlock-<processor>.AppImage
#
# Its name has no version, because an update takes the place of this file.
#
# Needs Flutter and the packages that `flutter doctor` asks for. Build on an old
# Linux, because the app does not start on one that is older than this.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
cd "$here/../.."

cpu=$(uname -m)
case $cpu in
  x86_64) folder=x64
    tool=ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0
    runtime=2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d ;;
  aarch64) folder=arm64
    tool=f0837e7448a0c1e4e650a93bb3e85802546e60654ef287576f46c71c126a9158
    runtime=00cbdfcf917cc6c0ff6d3347d59e0ca1f7f45a6df1a428a0d6d8a78664d87444 ;;
  *) echo "No build for $cpu" >&2; exit 1 ;;
esac
image=build/SmolFlock-$cpu.AppImage

flutter build linux --release

mkdir -p build/appimage-tools
fetch() { # url, file, checksum
  [[ -f $2 ]] || curl -fsSL "$1" -o "$2"
  echo "$3  $2" | sha256sum --check --quiet
}
page=https://github.com/AppImage
fetch "$page/appimagetool/releases/download/1.9.1/appimagetool-$cpu.AppImage" \
  build/appimage-tools/appimagetool "$tool"
fetch "$page/type2-runtime/releases/download/20251108/runtime-$cpu" \
  build/appimage-tools/runtime "$runtime"
chmod +x build/appimage-tools/appimagetool

id=io.github.zamansheikh.smolflock
dir=build/SmolFlock.AppDir
rm -rf "$dir" "$image"
mkdir -p "$dir/usr/share/icons/hicolor/512x512/apps" "$dir/usr/share/applications"
cp -R "build/linux/$folder/release/bundle" "$dir/app"
cp "$here/$id.desktop" "$dir/"
cp "$here/$id.desktop" "$dir/usr/share/applications/"
cp macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_512.png "$dir/$id.png"
cp "$dir/$id.png" "$dir/usr/share/icons/hicolor/512x512/apps/"
ln -s "$id.png" "$dir/.DirIcon"
ln -s app/smolflock "$dir/AppRun"

ARCH=$cpu build/appimage-tools/appimagetool --appimage-extract-and-run --no-appstream \
  --runtime-file build/appimage-tools/runtime "$dir" "$image"
echo "$image"
