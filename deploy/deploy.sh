#!/bin/bash
# Выкладывает страницу, установщик и архив программы на dlna.babushkin-jam.store (netgrid).
# Архив берётся из dist/, поэтому сначала scripts/build.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f dist/DLNA.tar.xz ] || { echo "Нет dist/DLNA.tar.xz, сначала scripts/build.sh"; exit 1; }
bash -n site/mac
rsync -az --no-o --no-g --chmod=Du=rwx,Dgo=rx,Fu=rw,Fgo=r site/index.html site/mac app/icon.svg dist/DLNA.tar.xz vps-netgrid:/var/www/dlna/
want=$(shasum -a 256 dist/DLNA.tar.xz | cut -d' ' -f1)
# --resolve: у Mac в кеше может не быть свежей DNS-записи.
got=$(curl -fsSL --resolve dlna.babushkin-jam.store:443:141.11.197.134 https://dlna.babushkin-jam.store/DLNA.tar.xz | shasum -a 256 | cut -d' ' -f1)
[ "$want" = "$got" ] && echo "Выложено: https://dlna.babushkin-jam.store" || { echo "На сайте не тот архив"; exit 1; }
