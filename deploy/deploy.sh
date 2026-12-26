#!/bin/bash
# Выкладывает страницу, установщик и архив программы на lancast.babushkin-jam.store.
#   deploy/deploy.sh          всё; архив берётся из dist/, поэтому сначала scripts/build.sh
#   deploy/deploy.sh --page   только страница и установщик
# Куда выкладывать — DEPLOY_HOST (адрес для ssh) в окружении или в файле .env, в git его нет.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -n "${DEPLOY_HOST:-}" ] || { [ ! -f .env ] || . ./.env; }
: "${DEPLOY_HOST:?не задан: адрес сервера для ssh, в окружении или в .env}"
bash -n site/mac
send() { rsync -az --no-o --no-g --chmod=Du=rwx,Dgo=rx,Fu=rw,Fgo=r "$@" "$DEPLOY_HOST:/var/www/lancast/"; }
PAGE=(site/index.html site/mac app/icon.svg)
[ "${1:-}" = --page ] && { send "${PAGE[@]}"; echo "Страница выложена: https://lancast.babushkin-jam.store"; exit 0; }

[ -f dist/lanCast.tar.xz ] || { echo "Нет dist/lanCast.tar.xz, сначала scripts/build.sh"; exit 1; }
send "${PAGE[@]}" dist/lanCast.tar.xz
want=$(shasum -a 256 dist/lanCast.tar.xz | cut -d' ' -f1)
got=$(curl -fsSL https://lancast.babushkin-jam.store/lanCast.tar.xz | shasum -a 256 | cut -d' ' -f1)
[ "$want" = "$got" ] && echo "Выложено: https://lancast.babushkin-jam.store" || { echo "На сайте не тот архив"; exit 1; }
