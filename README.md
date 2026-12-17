// oneshot-port — RenderWare-style port of OneShot to PS2 / PS3 / X360 / Linux.
//
// Architecture:
//   core/            — platform-agnostic kernel. Owns data formats (gamedata),
//                      scene graph, tilemap logic, and abstract interfaces
//                      (Renderer / Audio / Input / Fs). No OS calls live here.
//   exporters/<tgt>/ — one exporter per hardware target. Each implements the
//                      core interfaces against real APIs and links a main().
//                      linux_sdl2 is the dev/reference target; ps2/ps3/x360
//                      are stubbed (cross-toolchains wired in later).
//   tools/           — data tooling (gamedata inspection/packing).
//
// Language: V (compiler bundled at v_linux/v, prebuilt `v` + `vnew`).
// Data: read game/gamedata directly (TMX maps, oneshot_*.json metadata, PNG).

#default_module_type := 'executable'

pub const (
	game_data_rel = 'game/gamedata'
)

## Сборка на Linux

Нужны оригинальные ресурсы OneShot: World Machine Edition: положите их в
`game/content/` и `game/gamedata/` рядом с этим README либо укажите
`GAME_DIR`. Оригинальные игровые файлы сборка не скачивает и не меняет.

```sh
make psp
make linux
# Если игра лежит отдельно:
make psp GAME_DIR="/путь к/game"
make linux GAME_DIR="/путь к/game"
```

- **PSP:** собирается Sprint через `exporters/psp-rust/build.sh`, с Rust-кодом
  рендера и V-скриптами игры. Итоговый CISO v1 на 32 МиБ:
  `exporters/psp-rust/dist/OneShot-Sprint-profile-forge-clut8-32mb.cso`.
  Скопируйте CSO в папку `ISO` на карте памяти. Другая папка вывода:
  `make psp PSP_OUTPUT=/path/to/output`.
- **Linux:** собирается нативный `./oneshot-linux` с SDL2 и OpenAL.
  Запускайте его из папки с `game/`. Если был задан внешний `GAME_DIR`,
  helper создаёт ссылку `game` только если на её месте ничего нет.

Первый запуск требует Интернет для недостающих инструментов, но не
`sudo`. В Linux x86-64 V закреплён на 0.5.2 и автоматически сохраняется в
`${XDG_CACHE_HOME:-$HOME/.cache}/vniko-psp`. Там же хранятся необходимые
для PSP PSPDEV, Rust nightly, maxcso и PSP-Forge. Установленные PSPDEV,
maxcso, FFmpeg и Pillow переиспользуются; можно задать `V`, `PSPDEV`,
`MAXCSO`, `FFMPEG`, `PYTHON`, `PSP_FORGE_CHECKOUT` или свой
`VNIKO_PSP_CACHE`.

Нужны базовые инструменты хоста (`make`, C/C++ компилятор, `pkg-config`,
`git`, `curl`, `unzip`, `tar`, `cmake`; для PSP также Python 3 с pip,
`patch` и заголовки zlib при сборке maxcso). Linux использует системные
SDL2, OpenAL, libsndfile, libarchive, libwebp и Boehm GC, если они уже
доступны через pkg-config. Иначе сборка скачивает закреплённые версии
и собирает их в кэше (`VNIKO_LINUX_CACHE` при необходимости). Системные
графические и звуковые драйверы не устанавливаются.
Linux-бинарник с локальными библиотеками использует их из папки кэша.

```sh
SDL_VIDEODRIVER=wayland ./oneshot-linux
HEADLESS=1 ./oneshot-linux
HEADLESS=1 ./oneshot-linux --map 12
make test-load test-linux
```

Запуск: заставка WALM → BIOS → рабочий стол.
Сплэш TWM занимает весь экран и раскрывает рабочий стол.
На новом профиле пройди обучение.
Открой OneShot двойным кликом.
Повтор обучения и упражнения с файлами — в папке «Помощь».
Заставка хранится в `game/content/intro/` (WebP и WAV).
Для сборки и запуска `ffmpeg` не нужен.
Титул и игра рисуются в окне OneShot в пропорциях 4:3.
Клавиша F разворачивает окно OneShot внутри TWM.
Режим масштабирования выбирается в настройках игры.
Выбери `Start`, подтверждай диалоги клавишей Enter и пройди ввод имени.
Стрелки — движение, Enter или Z — взаимодействие, S — инвентарь.
При наличии сохранения OneShot сразу открывает `INIT` для продолжения.

Свой профиль порт хранит в `$XDG_CONFIG_HOME/OneShotWME-port`
или `~/.config/OneShotWME-port`. Для чтения другого профиля:
`./oneshot-linux --save-dir /путь/к/OneShotWME`.
Этот режим не пишет в указанный каталог. Совместимость с сейвами
оригинального релиза ещё не проверена.

Игровой код находится в `core/gamescript/`, Linux-экспортёр — в `exporters/linux_sdl2/`.
Шрифты выбираются по языку из оригинальных XNB в `game/content/`.

`--map <id>` открывает карту напрямую для диагностики. В этом режиме
музыку можно выбрать вручную: `--music '30 Factory.ogg'`.
