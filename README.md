# dlna

Программа для macOS: выбираешь папку, жмёшь «Запустить», и телевизор видит её по DLNA. Внутри всё своё, ставить
Homebrew или библиотеки не нужно. macOS 12+, Apple Silicon и Intel.

Установка (или обновление) одной командой:

```bash
curl -fsSL https://dlna.babushkin-jam.store/mac | bash
```

Файлом — `dist/DLNA.dmg` (в git не лежит, собирается скриптом).

## Устройство

- `app/` — значок в строке меню (серый кружок, с зелёной точкой — трансляция включена) и панель на SwiftUI. `Server.swift` пишет конфиг, запускает и останавливает вшитый `minidlnad`, перезапускает
  его при смене сети и показывает число найденных файлов.
- `app/TVIcon.swift` — живая иконка телевизора: качается под курсором, по клику включает и выключает. В покое должна
  совпадать с эталоном `docs/tv-icon-off.png` и `docs/tv-icon-on.png`.
- `vendor/` — minidlna 1.3.3 со статически вшитыми ffmpeg, libjpeg и др. `patches/ffmpeg7.patch` — из Fedora,
  `patches/macos.patch` — наш: кавычки в `rm -rf` (иначе путь с пробелом удаляет не то), сборка kqueue и общий порт обнаружения (`SO_REUSEPORT`).
- Настройки, база и лог у пользователя — `~/Library/Application Support/DLNA/`.

## Сборка

```bash
scripts/build.sh                   # .app, .dmg и .tar.xz в dist/; сервер соберёт сам, если его ещё нет
scripts/build.sh --app             # только .app
scripts/build-server.sh            # пересобрать сервер с нуля (~2 мин), --server — только minidlna
```

Нужны Command Line Tools и `brew install cmake`.

Подписи Apple Developer нет. При установке командой это не мешает: `curl` не ставит метку карантина. А скачанный `.dmg`
при первом запуске просит подтверждение: шаги — в `app/Как установить.txt`, он лежит внутри `.dmg`.

## Где живёт

https://dlna.babushkin-jam.store — страница, установщик `/mac` и архив. Сервер netgrid, `/var/www/dlna`, nginx —
`deploy/nginx-dlna.conf`. Мерж в `main` → GitHub Actions (`.github/workflows/deploy.yml`) собирает программу на macOS и
выкладывает. Руками то же самое: `scripts/build.sh && deploy/deploy.sh`.

Ветки `dl-N`, всё через MR, задачи — `Cmd+Shift+B`.

minidlna — GPLv2; лицензии и патчи лежат в `DLNA.app/Contents/Resources/Licenses`.
