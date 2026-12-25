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

## Ветки и релизы

Ветки `dl-N`, всё через pull request, в VS Code задачи — `Cmd+Shift+B`.

Релиз собирается и публикуется с Mac автора: машин с macOS у GitHub часто не хватает. Меняете программу — поднимите версию в `app/Info.plist`, допишите раздел в [CHANGELOG.md](CHANGELOG.md) и запустите задачу «git commit and push»:

1. `scripts/release.sh build` собирает и проверяет программу. Не собралась — коммита не будет.
2. Коммит и пуш.
3. `scripts/release.sh publish` выкладывает её на [dlna.babushkin-jam.store](https://dlna.babushkin-jam.store) и создаёт [релиз](https://github.com/imbabyboy/dlna-mac/releases). С этой минуты у людей появляется кнопка «Обновить», мержа она не ждёт.

Релиз с таким номером уже есть — шаги 1 и 3 пропускаются. Хотите закоммитить программу без релиза — обычный `git commit`.

На GitHub:

- [Check](.github/workflows/check.yml) — синтаксис на каждом pull request.
- [Page](.github/workflows/page.yml) — страница и установщик при мерже в `main`, если они менялись.
- [Install](.github/workflows/install.yml) — после релиза ставит программу с сайта на чистые Mac. Релиз не задерживает.
- [Release](.github/workflows/release.yml) — запасной способ, вручную: тот же `scripts/release.sh` на машине GitHub.
