# Разработка

## Устройство

- `app/` — программа на SwiftUI, без Xcode-проекта.
  - `DLNAApp.swift` — панель в строке меню, отдельное окно, булавка, главное меню.
  - `StatusIcon.swift` — значок в строке меню.
  - `TVShape.swift` — чертёж и цвета телевизора, общие для панели, строки меню и иконки программы (`icon.svg` повторяет те же числа).
  - `Server.swift` — пишет конфиг, запускает и останавливает вшитый `minidlnad`, перезапускает его при смене сети, считает файлы.
  - `Updater.swift` — проверка релизов GitHub и установка новой версии по кнопке. Кнопка появится только при новом номере версии.
  - `ContentView.swift` — содержимое панели и окна.
  - `TVIcon.swift` — живая иконка телевизора. В покое должна совпадать с эталонами `docs/tv-icon-off.png` и `docs/tv-icon-on.png`.
- `vendor/` — minidlna 1.3.3 со статически вшитыми FFmpeg, libjpeg и другими библиотеками. Исходники скрипт скачивает с официальных адресов и сверяет с `SHA256SUMS`.
  - `patches/ffmpeg7.patch` — из Fedora, поддержка FFmpeg 7.
  - `patches/macos.patch` — наш: кавычки в `rm -rf` (иначе путь с пробелом удаляет не то), сборка kqueue, режим `-S` и общий порт обнаружения (`SO_REUSEPORT`).
- `site/` — страница и установщик `/mac`, `deploy/` — nginx и выкладка.

Настройки, база и журнал сервера у пользователя — в `~/Library/Application Support/DLNA/`.

## Сборка

Нужны Command Line Tools (`xcode-select --install`) и `brew install cmake`.

```sh
scripts/build.sh                   # dist/DLNA.app, DLNA.dmg и DLNA.tar.xz
scripts/build.sh --app             # только .app
scripts/build-server.sh            # пересобрать сервер с нуля, около 2 минут
scripts/build-server.sh --server   # только minidlna, библиотеки уже собраны
```

Первый `build.sh` сам соберёт сервер, если его ещё нет.

## Ветки и выкладка

Ветки `dl-N`, всё через pull request, в VS Code задачи — `Cmd+Shift+B`. Мерж в `main` запускает [Deploy](.github/workflows/deploy.yml): GitHub собирает программу на macOS, выкладывает её на [dlna.babushkin-jam.store](https://dlna.babushkin-jam.store) и обновляет релиз с номером из `app/Info.plist`. Меняете программу — поднимите версию там же и допишите [CHANGELOG.md](CHANGELOG.md).

Руками то же самое: `scripts/build.sh && deploy/deploy.sh`.
