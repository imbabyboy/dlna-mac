#!/bin/bash
# Релиз с этого Mac, без машин GitHub. Запускает задача VS Code «git commit and push»:
#   scripts/release.sh build    — до коммита, после git add: сборка и проверка. Упало — коммита не будет.
#   scripts/release.sh publish  — после пуша: сайт и релиз v<версия> на GitHub из собранных файлов.
# Номер релиза — CFBundleShortVersionString в app/Info.plist. Релиз с таким номером уже есть — оба шага ничего
# не делают, поэтому правки документации коммитятся без сборки.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(plutil -extract CFBundleShortVersionString raw app/Info.plist)
TAG="v$VERSION"
STAMP=dist/release.tree # из какого дерева файлов собрано: публикуем только то, что закоммичено

fail() { echo "✗ $1" >&2; exit 1; }
clean() { [ -z "$(git ls-files -mo --exclude-standard)" ]; }

gh auth status >/dev/null 2>&1 || fail "gh не вошёл в GitHub или нет сети: gh auth status"
notes=$(awk -v h="## $VERSION" '$0==h{f=1;next} /^## /{f=0} f' CHANGELOG.md)

if gh release view "$TAG" >/dev/null 2>&1; then
  echo "Релиз $TAG уже есть, пропускаю. Нужен новый — поднимите версию в app/Info.plist."
  exit 0
fi

case "${1:-}" in
  build)
    clean || fail "есть изменения вне индекса, сначала git add"
    [ -n "$notes" ] || fail "в CHANGELOG.md нет раздела «## ${VERSION}»"
    rm -f "$STAMP"
    tree=$(git write-tree)
    scripts/build.sh

    # Проверяем то, что скачают люди: распаковываем архив и запускаем сервер на обеих архитектурах.
    t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
    tar -xf dist/DLNA.tar.xz -C "$t"
    codesign --verify --deep --strict "$t/DLNA.app" || fail "подпись в архиве"
    [ "$(plutil -extract CFBundleShortVersionString raw "$t/DLNA.app/Contents/Info.plist")" = "$VERSION" ] || fail "в архиве не $VERSION"
    for b in DLNA minidlnad; do
      lipo "$t/DLNA.app/Contents/MacOS/$b" -verify_arch arm64 x86_64 || fail "$b не для обеих архитектур"
    done
    for a in arm64 x86_64; do
      arch -$a /usr/bin/true 2>/dev/null || { echo "  $a здесь не запустить, пропускаю"; continue; }
      arch -$a "$t/DLNA.app/Contents/MacOS/minidlnad" -V | grep -q '^Version' || fail "сервер не запускается на $a"
    done

    clean || fail "файлы изменились во время сборки, запустите ещё раз"
    echo "$tree" > "$STAMP"
    echo "✓ $TAG собран и проверен"
    ;;
  publish)
    [ -f "$STAMP" ] || fail "нет готовой сборки: scripts/release.sh build"
    [ "$(cat "$STAMP")" = "$(git rev-parse 'HEAD^{tree}')" ] || fail "собрано не из этого коммита: scripts/release.sh build"
    sha=$(git rev-parse HEAD)
    gh api "repos/{owner}/{repo}/commits/$sha" --silent 2>/dev/null || fail "коммита нет на GitHub, сначала git push"
    # Сначала сайт: если он не выложится, релиза не будет и шаг можно просто повторить.
    deploy/deploy.sh || fail "сайт не обновился, релиза нет. Повторить: scripts/release.sh publish"
    printf '%s\n\nУстановка или обновление командой:\n\n```sh\ncurl -fsSL https://dlna.babushkin-jam.store/mac | bash\n```\n' "$notes" > dist/release-notes.md
    gh release create "$TAG" dist/DLNA.dmg dist/DLNA.tar.xz --target "$sha" --title "DLNA $TAG" --notes-file dist/release-notes.md --latest
    ;;
  *)
    fail "scripts/release.sh build | publish"
    ;;
esac
