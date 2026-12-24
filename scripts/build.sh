#!/bin/bash
# Собирает dist/DLNA.app, dist/DLNA.dmg и dist/DLNA.tar.xz для установки командой (Apple Silicon + Intel, macOS 12+).
#   scripts/build.sh --app   только .app, без DMG
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"; APP="$DIST/DLNA.app"; DMG="$DIST/DLNA.dmg"; TAR="$DIST/DLNA.tar.xz"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

[ -x "$ROOT/vendor/out/minidlnad" ] || "$ROOT/scripts/build-server.sh"

rm -rf "$APP" "$DMG" "$TAR"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Licenses"
cp "$ROOT/app/Info.plist" "$APP/Contents/"
swift "$ROOT/scripts/make-icon.swift" "$ROOT/app/icon.svg" "$TMP/DLNA.iconset"
iconutil -c icns "$TMP/DLNA.iconset" -o "$APP/Contents/Resources/DLNA.icns"

swiftc -O -parse-as-library -target arm64-apple-macos12.0 -o "$TMP/arm64" "$ROOT"/app/*.swift & A=$!
swiftc -O -parse-as-library -target x86_64-apple-macos12.0 -o "$TMP/x86_64" "$ROOT"/app/*.swift & B=$!
wait $A; wait $B
lipo -create -output "$APP/Contents/MacOS/DLNA" "$TMP/arm64" "$TMP/x86_64"
cp "$ROOT/vendor/out/minidlnad" "$APP/Contents/MacOS/minidlnad"

# Лицензии вшитых библиотек: minidlna — GPLv2, поэтому рядом и адреса исходников с нашими патчами.
for f in minidlna/COPYING ffmpeg/COPYING.LGPLv2.1 jpeg/LICENSE.md exif/COPYING id3tag/COPYING ogg/COPYING vorbis/COPYING flac/COPYING.Xiph; do
  cp "$ROOT/vendor/work/arm64/$f" "$APP/Contents/Resources/Licenses/${f%%/*}.txt"
done
cp "$ROOT"/vendor/patches/*.patch "$ROOT/scripts/build-server.sh" "$APP/Contents/Resources/Licenses/"

codesign --force -s - "$APP/Contents/MacOS/minidlnad"
codesign --force -s - "$APP"
codesign --verify --deep --strict "$APP"
[ "${1:-}" = --app ] && { echo "Готово: $APP"; exit 0; }

COPYFILE_DISABLE=1 tar -cJf "$TAR" -C "$DIST" DLNA.app & T=$!
DMGBUILD="$ROOT/.venv/bin/dmgbuild"
[ -x "$DMGBUILD" ] || { python3 -m venv "$ROOT/.venv"; "$ROOT/.venv/bin/pip" install -q dmgbuild; }
"$DMGBUILD" -s "$ROOT/scripts/dmg-settings.py" -D app="$APP" -D readme="$ROOT/app/Как установить.txt" \
  -D volicon="$APP/Contents/Resources/DLNA.icns" DLNA "$DMG"
hdiutil verify -quiet "$DMG"
wait $T
echo "Готово: $DMG ($(du -h "$DMG" | cut -f1)), $TAR ($(du -h "$TAR" | cut -f1))"
