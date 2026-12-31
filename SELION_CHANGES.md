# Руководство по архитектуре и изменениям Selion (Selion Fork Guide)

> **Назначение документа**: Этот файл содержит полное описание всех доработок, архитектурных решений, отличий от оригинального Serpantinum и инвариантов Selion.
> **Для ИИ-ассистента и разработчика**: При каждом обновлении апстрима (`upstream/master`) или внесении новых функций сверяйтесь с этим чеклистом, чтобы гарантировать целостность райза.

---

## 1. Репозитории и ветки

- **Upstream (Оригинал)**: `https://github.com/ilyamiro/Serpantinum.git` (remote: `upstream`)
- **Origin (Selion)**: `git@github.com:Nathant16/Selion-dots.git` (remote: `origin`)
- **Ветка `master`**: Основной исходный код райза Selion, конфиги, скрипты и QML-интерфейс.
- **Ветка `wallpapers`**: Автономная ветка без истории родительских коммитов (orphan/isolated branch), содержащая коллекцию 143 обоев высокого качества (UHD/QHD/FHD, ~584 МБ). Это сделано для того, чтобы не раздувать историю коммитов `master` тяжелыми бинарными файлами.

---

## 2. Полный реестр изменений Selion (Отличия от Serpantinum)

### 2.1. Ребрендинг и метаданные
- **Авторство и брендинг**: Serpantinum переименован в Selion (`@Nathant`).
- **Ссылки на проект**: Заменены на `https://github.com/Nathant16/Selion-dots` и Telegram `https://t.me/Nathant16`.
- **Файлы ребрендинга**:
  - `src/quickshell/guide/AboutTab.qml`: Карточка проекта, имя, ссылки, баннер.
  - `src/quickshell/guide/WelcomeTab.qml`: Расчёт длины заголовка сделан динамическим (`Math.max(1, title.length - "Selion".length)`), чтобы заголовок не обрезался на длинных строках локализации.
  - `src/quickshell/guide/theme/ThemePresetsSection.qml`: Удалены привязки к соцсетям оригинального автора.
  - `install/modules/ui.sh`: ASCII-логотип SELION при установке.

### 2.2. Система обоев (Wallpapers Architecture)
1. **Локация обоев**:
   - Обои Selion устанавливаются в подпапку: `~/Pictures/Wallpapers/Selion/`.
   - Пользовательские обои могут лежать в `~/Pictures/Wallpapers/` или в любых других вложенных папках (`~/Pictures/Wallpapers/Anime/`, `~/Pictures/Wallpapers/Nature/` и т.д.).
2. **Безопасная очистка старых обоев (Legacy Cleanup)**:
   - В `install/modules/deploy.sh` функция `install_wallpapers()` клонирует/синхронизирует ветку `wallpapers` только в `~/Pictures/Wallpapers/Selion/`.
   - При обновлении скрипт находит и безопасно удаляет старые файлы обоев Serpantinum (`1.png`..`17.png` из оригинального репозитория `ilyamiro/shell-wallpapers`) из корня `~/Pictures/Wallpapers/`, не затрагивая пользовательские изображения.
   - Фиксируется маркер `~/.local/state/serpantinum/legacy_wallpapers_cleaned`.
3. **Рекурсивное индексирование обоев**:
   - Скрипт `src/scripts/wallpaper/recursive_index.py`: рекурсивно обходит директорию `~/Pictures/Wallpapers` со всеми подпапками, обёртывая `serpantinum-core wallpaper index` для каждой папки и формируя относительные пути вида `Selion/1.png`, `Folder/pic.jpg`.
   - Возвращает единый JSON с относительными путями `fileName`, полными `filePath`, `fileUrl` и временной меткой `mtime` (для вкладки недавно добавленных).
4. **Параметр «Отображать обои Selion» (`showSelionWallpapers`)**:
   - Добавлен ключ `"showSelionWallpapers": true` в `config/serpantinum/settings.json`.
   - Компонент `ShowSelionRow.qml` в `src/quickshell/guide/wallpaper/`, зарегистрирован в `qmldir`.
   - Интегрирован в `WallpaperTab.qml` и `WallpaperTabState.qml`.
   - При отключении опции обои из папки `Selion/` мгновенно скрываются из выбора в `WallpaperPicker.qml` и исключаются из случайного перемешивания в `Wallpaper.qml`.
5. **Скрипты первого запуска и генерации миниатюр**:
   - `src/scripts/qs_manager.sh`: генерация превью теперь рекурсивная (`find -type f` с поддержкой поддиректорий) и учитывает флаг `showSelionWallpapers`.
   - `src/scripts/first_launch.sh`: случайный выбор первых обоев рекурсивно ищет файлы во всех подпапках, отдавая предпочтение `Selion/1.png` при первом старте.

### 2.3. Аппаратные фиксы и интеграция
1. **Профили энергопотребления (Power Profiles)**:
   - Двусторонняя реактивная синхронизация выбранного профиля питания между боковой панелью (`SystemPanel.qml`), `Shell.qml` и настройками (`PowerTab.qml`) без D-Bus гонок.
   - Единый детектор `hardware_profile()` (`desktop` vs `laptop`): агрессивные ноутбучные оптимизации (ASPM, PCI/USB PM, VM/NMI watchdog, автояркость, герцовка панели) жёстко заблокированы на десктопах; для ноутбуков добавлена фильтрация опасных PCI-классов (`0x0600`, `0x0604`, `0x03xx`, `0x0108`, `0x0106`, `0x0c03`), защита дочерних USB HID и откат по runtime-снимку.
   - Минимальные права в `sudoers` (`только /usr/local/bin/apply-power-profile.sh`) и атомарная блокируемая запись `settings.json` (`flock` + `.bak`) в `config.sh`, `monitor_manager.py` и `Config.qml`.
   - Адаптивный селектор частоты процессора под текущее железо.
2. **Определение дисплеев и DDC-яркость (Display Detection & Brightness)**:
   - `src/quickshell/guide/display/DisplayMainState.qml`: добавлена функция `loadFallbackScreens()`. Если детектор мониторов возвращает пустой список или работает под нестандартным Wayland-композитором, настройки не падают с пустым экраном, а считывают свойства экранов напрямую из `Quickshell.screens`.
   - `Brightness.qml` / `SystemPanel.qml` / `OsdController.qml` / `Draggable.qml`: сериализована запись DDC-яркости через одиночный `Process` с коалесценцией значений, фоновое чтение яркости при открытии `SystemPanel` переведено в тихий режим (`refresh(true)` без всплытия OSD), добавлен сброс `isDragging` по `onCanceled`.
3. **Сканер отпечатков пальцев (Polkit & Fingerprint)**:
   - В диалоге аутентификации Polkit добавлено визуальное ожидание сканирования пальца, когда задействован PAM-модуль `fprintd`.
4. **Шрифты и Wayland-порталы захвата экрана (Fonts & XDG Desktop Portals)**:
   - Установщик (`deps.sh`, `tui.py`, `pm/*.sh`) ставит `noto-fonts`, `noto-fonts-cjk`, `noto-fonts-emoji`, `ttf-dejavu`, `ttf-liberation`, `ttf-jetbrains-mono`, системные символы Nerd Font (`ttf-nerd-fonts-symbols-mono` / bundled `SymbolsNerdFontMono-Regular.ttf`), а `deploy.sh` разворачивает `66-selion-fallbacks.conf` и обновлённый `75-twemoji.conf` с сохранением fallback на `Noto Color Emoji`.
   - `compositor_portal_packages()` подключает ScreenCast-порталы под выбранные композиторы (`xdg-desktop-portal-hyprland`, `xdg-desktop-portal-gnome`, `xdg-desktop-portal-wlr` + `slurp`), а `ski.sh` прописывает per-compositor `*-portals.conf`, не перекрывая ScreenCast общим `portals.conf`.
5. **Аппаратный/программный курсор на Nouveau и гибридных GPU (`gpu-env.lua`, `gpu_env.py`)**:
   - Исправлен приоритет определения `hybrid-amd-nouveau` и фильтрация `GPU_SETUP=unknown` в `gpu-env.lua` и `gpu_env.py`.
   - Для всех `nouveau`-профилей включается программный курсор без подмешивания проприетарных NVIDIA env-переменных: в Hyprland (`no_hardware_cursors = true`, `use_cpu_buffer = 2`), Sway/Mango/Umbriel (`WLR_NO_HARDWARE_CURSORS=1`), Niri (`debug { disable-cursor-plane }`), DriftWM (`disable_hardware_cursor = true` в `[backend]`) и Umbriel (`hardware_cursor = false` через `gpu-env-auto.toml`).
6. **Заметки и QuickActions (`Notes.qml`, `NotesFace.qml`, `Floating.qml`)**:
   - Убраны условные конфликтующие `anchors.left`/`anchors.right` в связке с `width:` у `mainListView`, `editorCard` и `reminderPicker` (переведено на явный `x:`), чтобы переключение краёв `Floating` в свёрнутом виде не разрушало привязку ширины к `-8px`; добавлен clamp положительных размеров `contentLoader` / `orientedRoot`, ограничена ширина `emptyCol` (`width: parent.width`) для корректного переноса заглушки, и скрыт `reminderDrawerClip` при закрытом пикере на верхнем/нижнем краях.
7. **Пробуждение после сна и гибернации (`service.sh`, `sleep_common.sh`, `suspend.sh`, `hibernate.sh`, `clamshell.sh`, `Idle.qml`, `Compositor.qml`, `Lock.qml`, `LockScreen.qml`, `general.lua`)**:
   - Для проприетарного драйвера NVIDIA в `service.sh` автоматически включаются `nvidia-{suspend,hibernate,resume,suspend-then-hibernate}.service` (без `--now`), записывается `/etc/modprobe.d/99-selion-nvidia.conf` (`NVreg_PreserveVideoMemoryAllocations=1`, `nvidia_drm modeset=1 fbdev=1`) и при необходимости drop-in `SYSTEMD_SLEEP_FREEZE_USER_SESSIONS=false` (для `nouveau`/AMD/Intel эти файлы удаляются).
   - `suspend.sh`, `hibernate.sh`, `clamshell.sh` и `Idle.qml` используют статическую блокировку (`--sleep` / `--static`) до сна без запуска `grim`/шейдера интро, принудительно освобождают PAM/fprintd (`--sleep` / `--pause-auth`, `sleepPaused`) даже при уже заблокированном экране и выполняют синхронное + поэтапное восстановление DPMS и мониторов (`wakeDisplays`, `ensure-active`, `wakeRefresh`) после пробуждения; в `compositors/hyprland/default/general.lua` включены `mouse_move_enables_dpms = true` и `key_press_enables_dpms = true`.
8. **OCR-языки, QML-манифесты уведомлений, `rtkit` и верхняя панель (`ocr_langs.sh`, `notifications/{weather,battery}/qmldir`, `GuidePopup.qml`, `bar/*`, `deps.sh`)**:
   - `ocr_langs.sh` обнаруживает системные `.traineddata` (и подключает их через симлинки в `ocr_use_user_data()`), обходит rate-limit `api.github.com` 403 через web HTML (`OCR_WEB_URL`) и 120-язычный каталог `OCR_BUNDLED_CODES` (`OCR_MODELS_URL`), а `ScreenshotTab.qml` корректно отображает `Installed` без `0.0 MB`.
   - Восстановлены `qmldir` для `notifications/weather` и `notifications/battery`, исправлены `Weather.qml`/`Battery.qml`, `AppTheming.qml`, приоритет вкладок верхнего уровня в `GuidePopup.qml:resolveIndices()`, `Festive` и `MarqueeText` на верхней панели (`BarChristmasUnder`/`BarChristmasOver`, `BarModule` clip, `BatFace` подложка, `VisFace`, `ChristmasFace`, `FestivePillDecor`), аккуратный новогодний декор в `CalendarPopup.qml` (`CalendarChristmasUnder`/`CalendarChristmasOver`, шапка на часах, золотая 3D-орбита, снежинки и контролы секции погоды без перекрытия текста), fallback расширений обоев в `WallpaperEngine.qml` и пакет `rtkit` во всех бэкендах.
9. **Единая скорость курсора и `flat`-профиль во всех WM (`compositors/*`, `0002-sync-pointer-speed.sh`)**:
   - Для `sway`, `niri`, `mango`, `umbriel` и `driftwm` настроены секции мыши (`input type:pointer`, `mouse`, `mouse_accel_*`, `[input.mouse]`) и явная нулевая скорость для тачпадов с профилем `flat` и ускорением `0`/`0.0` (как эталон в Hyprland: `sensitivity = 0`, `accel_profile = "flat"`), чтобы внешние мыши не оставались на дефолтном `adaptive`-ускорении libinput.
   - Добавлена идемпотентная миграция `src/scripts/update/migrations/0002-sync-pointer-speed.sh` (`# scope: user`) с резервным копированием (`backup_file`) и сохранением пользовательских переопределений.

### 2.4. Локализация (26 языков)
- **Канонический эталон**: `src/assets/languages/en.json`.
- **Все 26 локалей**: `ar, az, bg, bn, de, en, es, fa, fr, hi, hr, hy, id, it, ja, ko, nl, pl, pt, ru, sr, tr, ua, vi, zh, zh_tw`.
- **Правила строгого паритета**:
  - В каждом языковом файле содержится **ровно 100% совпадающий набор ключей** в идентичном иерархическом порядке.
  - Удалены устаревшие неиспользуемые ключи (dead keys): `guide.autostart.*`, `guide.weather.quiet.*`, `widgets.presets.*.desc`.
  - Все новые ключи Selion (`guide.theme.wallpaper.show_selion.*`) и добавленные ключи апстрима (`guide.display.lockscreen.prompt_backdrop.*`) полноценно переведены на все языки без английских заглушек.

---

## 3. Инструкция: Как интегрировать обновления оригинального Serpantinum

При выходе новых коммитов в оригинале `ilyamiro/Serpantinum`:

### Шаг 1. Получение изменений
```bash
git fetch upstream
git log --oneline master..upstream/master
```

### Шаг 2. Слияние
```bash
git merge upstream/master
```

### Шаг 3. Разрешение типичных конфликтов
1. **`packaging/aur/*`**:
   Если апстрим обновил файлы в `packaging/aur/` (которые удалены в Selion), удалите их:
   ```bash
   git rm -f packaging/aur/serpantinum/PKGBUILD packaging/aur/serpantinum-git/PKGBUILD
   ```
2. **`src/quickshell/guide/wallpaper/WallpaperTab.qml`**:
   Убедитесь, что `ShowSelionRow` остаётся включённым сразу под `WallpaperDirRow`:
   ```qml
   WallpaperDirRow { id: wallpaperDirRow; tab: wallpaperTabRoot }

   ShowSelionRow { tab: wallpaperTabRoot }

   Loader {
       Layout.fillWidth: true
       active: wallpaperTabRoot.deferredStage >= 1
       sourceComponent: TransitionModeRow { tab: wallpaperTabRoot }
   }
   ```
3. **`src/quickshell/guide/display/DisplayMainState.qml`**, **`DisplayMonitorCard.qml`**, **`Compositor.qml`**, **`Idle.qml`**, **`monitor_manager.py`**:
   - Сохраняйте `loadFallbackScreens()`, автовосстановление `ensure-active` (`bin/serpantinumd` + `Compositor.qml` при `_screenCount === 0`) без ложного срабатывания во время DPMS-сна, а также фоновую синхронизацию `Compositor.runMonitorSync()` (`monitor_manager.py repair --apply`) при старте (`1200ms`), подключении дисплеев и после пробуждения/гибернации (`Idle.qml` `dpmsWakeRetryTimer`, этапы `1800ms`/`4000ms`) с блокировкой `suppressMonitorSyncUntil()` во время UI-операций.
   - Сохраняйте приоритет сохранённых режимов над временным live fallback в `apply_layout_*` / `apply_hyprland` / `set-power` (`_resolve_layout_item_spec`) и передачу только `{ name, x, y }` в `applyMonitorLayout()`, декларативные `Binding` у `resDropdown`/`rateDropdown`, валидацию `resolution@rate` (`resolveRateForResolution` / `_resolve_mode_for_monitor`), смежную бесшовную раскладку без перекрытий и «мёртвых зазоров» между экранами (`_boxes_overlap` / `_boxes_touch` / `_attach_to_placed` в `monitor_manager.py` и `resolveNonOverlappingPosition` / `_findContiguousPosition` / `_shiftFlushSiblingsForResize` в `DisplayMainState.qml`), 4 знака после запятой для fractional scale и одиночный вызов `hl.monitor({ ... }); return "ok"`.
4. **`install/modules/deploy.sh`** и **`src/scripts/update/migrations/0001-repair-monitor-layout.sh`**:
   - Никогда не перезаписывайте пользовательские конфиги мониторов (`default/monitors.lua`, `default/monitors`, `default/monitors.kdl`, `default/monitors.conf`, `config/monitors.toml` и блоки `[[outputs]]` в `driftwm/config.toml`) при обновлении (`current`, `legacy` и не-reinstall прогонах).
   - После каждого обновления не-reinstall прогоны `deploy_package` и пользовательская миграция `0001-repair-monitor-layout.sh` выполняют `monitor_manager.py repair [--apply]` для исправления перекрывающихся экранов и синхронизации активных режимов.
5. **`src/assets/languages/*.json`**:
   Если апстрим добавил новые ключи (например, в `en.json`), запустите валидатор ключей (см. раздел 4). Убедитесь, что новые ключи добавлены во все 26 файлов локализации, а ключи удалённых подсистем (`whatsnew.*`, мёртвые ключи) исключены.
6. **Исключения и пограничные импорты при слиянии (включая `v2.8.1`–`v2.8.3+` / `9d846198`)**:
   - Удаляйте/не принимайте обратно апстримные деревья `packaging/`, `services/presets-worker/`, `docs/telemetry.md`, `src/quickshell/whatsnew/`, `WhatsNew.qml`, `compositors/sway/configDir/output`, а также вызовы `CommunityPresets` в `PluginManager.qml`/`WelcomeTab.qml` и `DailyPing` в `GeneralTab.qml`.
   - Сохраняйте `import Quickshell` в `src/quickshell/bar/BarLayout.qml` (для `ScriptModel`) и `import "../../"` в `src/quickshell/guide/wellbeing/WellbeingDailyView.qml`, а также безопасный fallback `liveFileReader.onLoadFailed` в `WellbeingState.qml` (не выставлять `loadFailed = true` при отсутствии `focustime_state.json`, если работает `runStatsPoller()`). Защищено тестом `test_v283_upstream_merge_invariants` в `install/tests/bar_modules_qml_test.py`.

---

## 4. Чеклист проверки целостности райза (Прогонять перед каждым релизом!)

Выполните следующие тесты в терминале:

```bash
# 1. Проверка синтаксиса всех Bash-скриптов
find . -name "*.sh" -exec bash -n {} +

# 2. Проверка синтаксиса всех Python-скриптов
find . -name "*.py" -exec python3 -m py_compile {} +

# 3. Проверка паритета всех 26 файлов локализации
python3 -c '
import json, glob
en = json.load(open("src/assets/languages/en.json"))
def get_k(d, p=""):
    k = set()
    for key, val in d.items():
        np = f"{p}.{key}" if p else key
        if isinstance(val, dict): k.update(get_k(val, np))
        else: k.add(np)
    return k
ek = get_k(en)
errs = []
for f in sorted(glob.glob("src/assets/languages/*.json")):
    k = get_k(json.load(open(f)))
    if ek != k:
        errs.append(f"{f}: missing {len(ek-k)}, extra {len(k-ek)}")
if errs:
    print("ОШИБКИ ЛОКАЛИЗАЦИИ:\n" + "\n".join(errs))
    exit(1)
else:
    print(f"Все 26 языков идентичны! Всего ключей: {len(ek)}")
'

# 4. Проверка QML-компонентов Selion
/usr/lib/qt6/bin/qmllint src/quickshell/guide/display/DisplayMainState.qml src/quickshell/guide/display/DisplayMainTab.qml src/quickshell/guide/display/DisplayMonitorCard.qml src/quickshell/singletons/system/Compositor.qml src/quickshell/guide/wallpaper/ShowSelionRow.qml src/quickshell/guide/wallpaper/WallpaperTabState.qml

# 5. Полный прогон автотестов Selion (мониторы, инсталлятор, self-update, QML)
python3 -m unittest discover -s install/tests -p '*_test.py' -v
python3 -m unittest discover -s install/tests/update -p 'test_*.py' -v
for s in install/tests/*_test.sh; do bash "$s"; done
```

Если все 5 шагов прошли без ошибок — райз полностью стабилен и готов к сборке/релизу.
