#!/bin/bash
# Собирает dist/lanCast.app, dist/lanCast.dmg и dist/lanCast.tar.xz для установки командой (Apple Silicon + Intel, macOS 12+).
#   scripts/build.sh --app    только .app
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"; APP="$DIST/lanCast.app"; DMG="$DIST/lanCast.dmg"; TAR="$DIST/lanCast.tar.xz"
OLD="$DIST/DLNA.tar.xz" # та же программа под прежним именем: только такой архив ищут версии до 1.14
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

# Сервер собирается пару минут, поэтому заново — только если изменились его исходники, патчи или сам скрипт.
KEY="$(cd "$ROOT" && cat scripts/build-server.sh vendor/patches/* vendor/src/SHA256SUMS | shasum -a 256 | cut -d' ' -f1)"
if [ ! -x "$ROOT/vendor/out/minidlnad" ] || [ "$(cat "$ROOT/vendor/out/key" 2>/dev/null)" != "$KEY" ]; then
  echo "Собираю сервер, это пара минут…"
  "$ROOT/scripts/build-server.sh"
  echo "$KEY" > "$ROOT/vendor/out/key"
fi

rm -rf "$APP" "$DMG" "$TAR" "$OLD"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Licenses"
cp "$ROOT/app/Info.plist" "$APP/Contents/"
swift "$ROOT/scripts/make-icon.swift" "$ROOT/app/icon.svg" "$TMP/lanCast.iconset"
iconutil -c icns "$TMP/lanCast.iconset" -o "$APP/Contents/Resources/lanCast.icns"

swiftc -O -parse-as-library -target arm64-apple-macos12.0 -o "$TMP/arm64" "$ROOT"/app/*.swift & A=$!
swiftc -O -parse-as-library -target x86_64-apple-macos12.0 -o "$TMP/x86_64" "$ROOT"/app/*.swift & B=$!
wait $A; wait $B
lipo -create -output "$APP/Contents/MacOS/lanCast" "$TMP/arm64" "$TMP/x86_64"
cp "$ROOT/vendor/out/minidlnad" "$APP/Contents/MacOS/minidlnad"

# Лицензии вшитых библиотек: minidlna — GPLv2, поэтому рядом и адреса исходников с нашими патчами.
cp "$ROOT"/vendor/out/licenses/*.txt "$APP/Contents/Resources/Licenses/"
cp "$ROOT"/vendor/patches/*.patch "$ROOT/scripts/build-server.sh" "$APP/Contents/Resources/Licenses/"

codesign --force -s - "$APP/Contents/MacOS/minidlnad"
codesign --force -s - "$APP"
codesign --verify --deep --strict "$APP"
[ "${1:-}" = --app ] && { echo "Готово: $APP"; exit 0; }

COPYFILE_DISABLE=1 tar -cJf "$TAR" -C "$DIST" lanCast.app & T=$!
ditto "$APP" "$TMP/DLNA.app"
COPYFILE_DISABLE=1 tar -cJf "$OLD" -C "$TMP" DLNA.app & O=$!
DMGBUILD="$ROOT/.venv/bin/dmgbuild"
[ -x "$DMGBUILD" ] || { python3 -m venv "$ROOT/.venv"; "$ROOT/.venv/bin/pip" install -q dmgbuild; }
"$DMGBUILD" -s "$ROOT/scripts/dmg-settings.py" -D app="$APP" -D readme="$ROOT/app/Как установить.txt" \
  -D volicon="$APP/Contents/Resources/lanCast.icns" lanCast "$DMG"
hdiutil verify -quiet "$DMG"
wait $T; wait $O
echo "Готово: $DMG ($(du -h "$DMG" | cut -f1)), $TAR ($(du -h "$TAR" | cut -f1))"
