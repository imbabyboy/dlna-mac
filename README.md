# dlna

Программа для macOS: выбираешь папку, жмёшь «Запустить», и телевизор видит её по DLNA. Внутри всё своё, ставить
Homebrew или библиотеки не нужно. macOS 12+, Apple Silicon и Intel.

Готовое — `dist/DLNA.dmg` (в git не лежит, собирается скриптом).

## Устройство

- `app/` — окно на SwiftUI. `Server.swift` пишет конфиг, запускает и останавливает вшитый `minidlnad`, перезапускает
  его при смене сети и показывает число найденных файлов.
- `vendor/` — minidlna 1.3.3 со статически вшитыми ffmpeg, libjpeg и др. `patches/ffmpeg7.patch` — из Fedora,
  `patches/macos.patch` — наш: кавычки в `rm -rf` (иначе путь с пробелом удаляет не то) и сборка kqueue.
- Настройки, база и лог у пользователя — `~/Library/Application Support/DLNA/`.

## Сборка

```bash
scripts/build.sh                   # dist/DLNA.app + dist/DLNA.dmg; сервер соберёт сам, если его ещё нет
scripts/build.sh --app             # только .app
scripts/build-server.sh            # пересобрать сервер с нуля (~2 мин), --server — только minidlna
```

Нужны Command Line Tools и `brew install cmake`.

Подписи Apple Developer нет, поэтому при первом запуске скачанной программы macOS просит подтверждение: шаги — в
`app/Как установить.txt`, он лежит внутри `.dmg`.

## Где живёт

Только локально, сервера нет. Ветки `dl-N`, всё через MR, задачи — `Cmd+Shift+B`.

minidlna — GPLv2; лицензии и патчи лежат в `DLNA.app/Contents/Resources/Licenses`.
