#!/bin/bash
# Сборка и релиз.
#   scripts/release.sh build  — собрать и проверить, ничего не публикуя.
#   scripts/release.sh        — из свежего main: выложить на сайт и создать релиз v<версия>. Готовая сборка этого же
#                               кода берётся как есть, иначе программа соберётся заново.
# Номер релиза — CFBundleShortVersionString в app/Info.plist. Релиз с таким номером уже есть — ничего не делает.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(plutil -extract CFBundleShortVersionString raw app/Info.plist)
TAG="v$VERSION"
STAMP=dist/release.tree # из какого дерева файлов собрано: публикуем только то, что лежит в main

fail() { echo "✗ $1" >&2; exit 1; }
clean() { [ -z "$(git ls-files -mo --exclude-standard)" ]; }

gh auth status >/dev/null 2>&1 || fail "gh не вошёл в GitHub или нет сети: gh auth status"
notes=$(awk -v h="## $VERSION" '$0==h{f=1;next} /^## /{f=0} f' CHANGELOG.md)

if gh release view "$TAG" >/dev/null 2>&1; then
  echo "Релиз $TAG уже есть, пропускаю. Нужен новый — поднимите версию в app/Info.plist."
  exit 0
fi

build() {
  clean || fail "есть изменения вне индекса, сначала git add"
  [ -n "$notes" ] || fail "в CHANGELOG.md нет раздела «## ${VERSION}»"
  rm -f "$STAMP"
  local tree a b
  tree=$(git write-tree)
  scripts/build.sh

  # Проверяем то, что скачают люди: распаковываем архив и запускаем сервер на обеих архитектурах.
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  tar -xf dist/lanCast.tar.xz -C "$T"
  codesign --verify --deep --strict "$T/lanCast.app" || fail "подпись в архиве"
  [ "$(plutil -extract CFBundleShortVersionString raw "$T/lanCast.app/Contents/Info.plist")" = "$VERSION" ] || fail "в архиве не $VERSION"
  # Старые версии возьмут DLNA.tar.xz и проверят в нём имя, подпись и идентификатор.
  tar -xf dist/DLNA.tar.xz -C "$T"
  diff -r "$T/lanCast.app" "$T/DLNA.app" || fail "DLNA.tar.xz отличается от lanCast.tar.xz"
  codesign --verify --deep --strict "$T/DLNA.app" || fail "подпись в DLNA.tar.xz"
  [ "$(plutil -extract CFBundleIdentifier raw "$T/DLNA.app/Contents/Info.plist")" = store.babushkin-jam.dlna ] || fail "сменился идентификатор: старые версии не обновятся"
  for b in lanCast minidlnad; do
    lipo "$T/lanCast.app/Contents/MacOS/$b" -verify_arch arm64 x86_64 || fail "$b не для обеих архитектур"
  done
  for a in arm64 x86_64; do
    arch -$a /usr/bin/true 2>/dev/null || { echo "  $a здесь не запустить, пропускаю"; continue; }
    arch -$a "$T/lanCast.app/Contents/MacOS/minidlnad" -V | grep -q '^Version' || fail "сервер не запускается на $a"
  done

  clean || fail "файлы изменились во время сборки, запустите ещё раз"
  echo "$tree" > "$STAMP"
  echo "✓ $TAG собран и проверен"
}

publish() {
  local sha; sha=$(git rev-parse HEAD)
  git fetch -q origin main
  [ "$sha" = "$(git rev-parse FETCH_HEAD)" ] || fail "релиз выходит только из свежего main: git switch main && git pull"
  git diff --quiet HEAD && clean || fail "есть незакоммиченные изменения"
  [ "$(cat "$STAMP" 2>/dev/null)" = "$(git rev-parse 'HEAD^{tree}')" ] || build
  # Сначала сайт: если он не выложится, релиза не будет и команду можно просто повторить.
  deploy/deploy.sh || fail "сайт не обновился, релиза нет. Повторить: scripts/release.sh"
  printf '%s\n\nУстановка или обновление командой:\n\n```sh\ncurl -fsSL https://lancast.babushkin-jam.store/mac | bash\n```\n' "$notes" > dist/release-notes.md
  gh release create "$TAG" dist/lanCast.dmg dist/lanCast.tar.xz dist/DLNA.tar.xz --target "$sha" --title "lanCast $TAG" --notes-file dist/release-notes.md --latest
}

case "${1:-}" in
  build) build ;;
  "") publish ;;
  *) fail "scripts/release.sh [build]" ;;
esac
