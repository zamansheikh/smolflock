#!/bin/bash
# Starts the AppImage on a screen that nobody sees, and takes a picture of it. Also
# checks that this Linux has everything llama.cpp needs.
set -euo pipefail
cd "$(dirname "$0")/../.."
if ldd build/SmolFlock.AppDir/app/lib/lib{llama,llamadart,ggml-base}.so | grep 'not found'; then
  exit 1
fi
image=$(ls "$PWD"/build/SmolFlock-*.AppImage)
Xvfb :99 -screen 0 1080x760x24 &
screen=$!
export DISPLAY=:99
sleep 2
"$image" &
app=$!
sleep 15
import -window root build/linux.png
kill -0 "$app" || { echo 'The app has stopped' >&2; exit 1; }
# An empty screen has one color.
colors=$(identify -format '%k' build/linux.png)
kill "$app" "$screen"
echo "The picture has $colors colors."
((colors > 100))
