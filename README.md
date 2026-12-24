<p align="center">
  <img src="app/icon.svg" width="128" alt="Иконка DLNA: серый телевизор с зелёной кнопкой «плей» на тёмном фоне">
</p>

<h1 align="center">DLNA для Mac</h1>

<p align="center">
  Фильмы с Mac на телевизоре по домашней сети.<br>
  Выбрали папку, и телевизор её видит.
</p>

<p align="center">
  <a href="#установка"><img src="https://img.shields.io/badge/%D0%A3%D1%81%D1%82%D0%B0%D0%BD%D0%BE%D0%B2%D0%B8%D1%82%D1%8C-2f5be0?style=for-the-badge&logo=apple&logoColor=white" alt="Установить"></a>
  <a href="https://github.com/imbabyboy/dlna-mac/releases/latest/download/DLNA.dmg"><img src="https://img.shields.io/badge/%D0%A1%D0%BA%D0%B0%D1%87%D0%B0%D1%82%D1%8C%20.dmg-3f9b35?style=for-the-badge&logo=github&logoColor=white" alt="Скачать .dmg"></a>
</p>

<p align="center">
  <a href="https://dlna.babushkin-jam.store">Сайт</a> ·
  <a href="#установка">Установка</a> ·
  <a href="#как-пользоваться">Как пользоваться</a> ·
  <a href="#если-телевизор-не-видит-mac">Если телевизор не видит Mac</a> ·
  <a href="CHANGELOG.md">Изменения</a> ·
  <a href="https://github.com/imbabyboy/dlna-mac/issues">Сообщить о проблеме</a>
</p>

<p align="center">
  <a href="https://github.com/imbabyboy/dlna-mac/releases"><img src="https://img.shields.io/github/v/release/imbabyboy/dlna-mac?label=release&color=2f5be0" alt="Последний релиз"></a>
  <a href="https://github.com/imbabyboy/dlna-mac/actions/workflows/deploy.yml"><img src="https://github.com/imbabyboy/dlna-mac/actions/workflows/deploy.yml/badge.svg?branch=main" alt="Статус сборки"></a>
  <a href="#что-нужно"><img src="https://img.shields.io/badge/macOS-12%2B-000000?logo=apple&logoColor=white" alt="macOS 12 и новее"></a>
  <a href="#что-нужно"><img src="https://img.shields.io/badge/Apple%20Silicon-Intel-555555" alt="Apple Silicon и Intel"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="Лицензия MIT"></a>
</p>

<p align="center">
  <img src="docs/banner.png" width="820" alt="DLNA для Mac: иконка программы и панель с работающей трансляцией">
</p>

Маленькая программа в строке меню или в отдельном окне. Внутри уже есть всё, что нужно: сервер [MiniDLNA](https://sourceforge.net/projects/minidlna/) и его библиотеки. Ставить Homebrew, править конфиги и открывать Терминал ради запуска не придётся.

## Установка

Откройте Терминал (`⌘ + пробел` → «Терминал»), вставьте команду и нажмите Enter:

```sh
curl -fsSL https://dlna.babushkin-jam.store/mac | bash
```

Программа скачается, встанет в «Программы» и откроется. Пароль и другие программы не нужны. Та же команда обновляет её до последней версии, выбранная папка сохраняется.

<details>
<summary><b>Через .dmg, без Терминала</b></summary>

<br>

1. Скачайте [DLNA.dmg](https://github.com/imbabyboy/dlna-mac/releases/latest/download/DLNA.dmg) и перетащите DLNA в «Программы».
2. Откройте программу. macOS скажет, что не может её проверить: у программы нет платной подписи Apple. Нажмите «Готово».
3. Системные настройки → «Конфиденциальность и безопасность» → внизу «Всё равно открыть».

При установке командой этого шага нет.

</details>

## Как пользоваться

<p align="center">
  <img src="docs/demo.gif" width="450" alt="Клик по иконке телевизора включает трансляцию: иконка подпрыгивает и зеленеет, в ней и в значке в строке меню появляется зелёный «плей»">
</p>

1. Нажмите на телевизор в строке меню и выберите папку с фильмами.
2. Если macOS спросит про локальную сеть, разрешите.
3. На телевизоре откройте список источников или медиаплеер и выберите свой Mac.

Дальше включать и выключать можно кнопкой или прямо по телевизору в панели.

| Телевизор в строке меню | Что это значит |
| --- | --- |
| Только рамка | трансляция выключена |
| Залитый, с зелёным «плеем» | трансляция включена |

### Строка меню или окно

Булавка в правом верхнем углу решает, где живёт программа:

- **Нажата, жёлтая** — панель под значком в строке меню, в Dock программы нет.
- **Отжата** — отдельное окно, которое можно двигать, и иконка в Dock. Окно открывается там, где стояло в прошлый раз.

Если закрыть окно или панель, трансляция продолжится. Закрыть программу совсем: «Завершить».

## Что умеет

- **Видео, музыка и фото** из выбранной папки и всех вложенных.
- **Новые файлы появляются сами**, перезапускать ничего не нужно.
- **Не засыпает посреди фильма.** Пока трансляция включена, Mac не уходит в сон сам. Если закрыть крышку, уснёт.
- **Переживает смену Wi-Fi.** Программа замечает новую сеть и перезапускает сервер.
- **Подсказывает, что не так:** нет сети, недоступна папка, macOS не дала доступ, мешает другой DLNA-сервер.

## Если телевизор не видит Mac

- Телевизор и Mac должны быть в одной сети. Гостевой Wi-Fi обычно отделён от основного.
- Системные настройки → «Конфиденциальность и безопасность» → «Локальная сеть»: DLNA должна быть включена.
- Если включён брандмауэр macOS, разрешите входящие подключения для DLNA.
- VPN на Mac может мешать, попробуйте выключить.
- Файл виден, но не играет? Сервер отдаёт его как есть, без перекодирования, поэтому формат должен поддерживать сам телевизор.

Не помогло? [Откройте issue](https://github.com/imbabyboy/dlna-mac/issues/new) и приложите журнал `~/Library/Application Support/DLNA/minidlna.log`.

## Приватность

Программа работает только в вашей домашней сети: без аккаунтов, аналитики и отправки данных наружу. Пока трансляция включена, выбранную папку может открыть любое устройство в этой сети, пароля в DLNA нет. В чужих и общественных сетях трансляцию лучше не включать.

## Что нужно

- macOS 12 или новее, Apple Silicon или Intel
- Телевизор, приставка или плеер с поддержкой DLNA: так умеет большинство Smart TV

## Разработка

```sh
git clone https://github.com/imbabyboy/dlna-mac.git && cd dlna-mac
brew install cmake
scripts/build.sh        # → dist/DLNA.app и dist/DLNA.dmg
```

Устройство проекта, сборка сервера и выкладка описаны в [CONTRIBUTING.md](CONTRIBUTING.md).

## Лицензия

Код программы — [MIT](LICENSE). Внутри собранной программы работает MiniDLNA под GPL-2.0, тексты лицензий всех библиотек, наши патчи и скрипт сборки лежат в `DLNA.app/Contents/Resources/Licenses`.
