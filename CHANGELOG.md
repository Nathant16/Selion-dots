### 2.9.1.72

- **Merge Upstream `v2.8.1`, `v2.8.2`, `v2.8.3`, and Post-2.8.3 (`9d846198`) & Harden Selion Integration**:
  - **Plugin Platform Upgrades (`PluginManager.qml`, `PluginTabHost.qml`, `PluginCards.qml`, `PluginTabs.qml`, `PluginsTab.qml`, `sdk/*`, `bin/serpantinumd`, `bin/serpantinum`)**:
    - Integrated plugin settings tabs (`settingsTabs`), per-page settings cards (`settingsCards`), shell window additions (`PluginWindowAdditions`, `PluginWindowBarAdditions`), plugin OSD triggers (`PluginOsd`), running jobs, notification action buttons, brightness/shell-state/program-list APIs, live shell icon overrides, and multi-crash safe-mode protection (`plugins_may_crash()` + `update_unproven()` in `bin/serpantinumd` while preserving Selion's bounded `daemon_proc_matches_scope`, `monitor_manager.py`, and `serpantinum-core start` watchdog loop).
    - Integrated the 2-column `PluginsTab.qml` redesign (remembered selection, header filter/update controls, disabled-plugin styling) and `BarLayout.qml` dynamic `ScriptModel { values: BarModuleRegistry.pluginIds }` preservation when reloading plugins.
  - **Settings & UI Features (`SettingsWindow.qml`, `GuidePopup.qml`, `GuideContent.qml`, `GuideSidebar.qml`, `GeneralBehaviorSection.qml`, `ScreenshotTab.qml`, `network/*`)**:
    - Integrated optional standalone settings window (`general.settingsSeparateWindow` / `SettingsWindow.qml`, dynamically switchable without closing settings), popup monitor-edge clamping, `quickactionsFreeFullscreenEdges` toggle, `ScreenshotTab` dated subfolders (`screenshotSubfolder`) inside Selion's `Flickable` OCR/device view, plain-text SSID/device rendering and overflow pruning (`>30` networks) in `NetworkPopup`/`NetworkCoreLayer`, and Shift+Tab keyboard navigation fixes.
    - Updated dependency pins to upstream baselines (`serpantinum-core 0.13.5` in `nix/core.nix` and `Ski 0.7.18` in `install/requirements.json`).
  - **Selion Forks, Exclusions & Runtime Bugfixes Caught During Merge Verification**:
    - Excluded upstream `packaging/`, `services/presets-worker/`, `docs/telemetry.md`, `WhatsNew.qml`, `src/quickshell/whatsnew/`, `DailyPing`, and `compositors/sway/configDir/output`; removed auto-merged `CommunityPresets` references from `PluginManager.qml` and `WelcomeTab.qml`; kept Selion's multi-compositor configs, `PowerTab`/`FingerprintTab`, `OnScreenDisplayTab` note reminder duration, `AboutTab`/`SettingsWindow` `"Selion"` branding, `Update.qml` festive update notifications, and `AppMatcher.iconSourceSize(...)` + `WellbeingState.runStatsPoller()` enhancements.
    - Fixed upstream `src/quickshell/bar/BarLayout.qml` missing `import Quickshell` (needed by `ScriptModel`) caught by `qmllint`.
    - Fixed `src/quickshell/guide/wellbeing/WellbeingDailyView.qml` missing `import "../../"` after auto-merge (`ReferenceError: ThemeBackend/I18n is not defined`) caught in live headless Sway + Quickshell execution.
    - Fixed `src/quickshell/guide/wellbeing/WellbeingState.qml` `liveFileReader.onLoadFailed` spuriously setting `loadFailed = true` (`"Could not load screen time data"`) on missing `focustime_state.json` when `statsPoller` had already loaded cleanly; now falls back to `runStatsPoller()` only when live state was previously active.
    - Synchronized all 26 language files (`src/assets/languages/*.json`) with identical key ordering (`2,669` keys per file), excluding `whatsnew.*` and dead upstream keys, and added `test_v283_upstream_merge_invariants` to `install/tests/bar_modules_qml_test.py`.

### 2.9.1.71

- **Fix Plugin Error Caused by 4-Part Selion Version (`PluginUtil.js`, `PluginManager.qml`, `bin/serpantinum`)**:
  - Normalized Selion's 4-part version strings (`2.9.1.x`) to valid SemVer (`2.9.1+x`) via `PluginUtil.semverVersion()` in `PluginManager.qml` and `cli_core_semver()` in `bin/serpantinum` before passing `--serpantinum-version` to `serpantinum-core plugins` (which previously failed on `.` after patch with `bad --serpantinum-version` and flooded the Plugins tab and CLI with usage errors).
  - Added regression coverage in `install/tests/bar_modules_qml_test.py`.

### 2.9.1.70

- **Fix Missing/Truncated System Information in About Tab (`MarqueeText.qml`, `SystemInfo.qml`, `AboutTab.qml`)**:
  - Removed the duplicate horizontal offset (`marqueeContainer.x = alignedX`) in `src/quickshell/reusables/display/MarqueeText.qml`, where right-aligned values inside `AboutTab` were shifted right both on `marqueeContainer` and on `mainText` (`horizontalAlignment: Text.AlignRight`), pushing short fields completely past `root.width` and clipping mid-length strings like `NVIDIA ...` down to `N`.
  - Updated `src/quickshell/singletons/info/SystemInfo.qml` to invoke `df -P -B1 /` (preventing line wrapping on long root device paths), validate finite/non-NaN numeric parses, and fall back to `getent passwd` for the user login shell when `$SHELL` is unset.
  - Wired `AboutTab.qml` to register/unregister `SystemInfo.registerUptime()` while visible so uptime refreshes live, and added `test_marquee_text_and_system_info_invariants` to `install/tests/bar_modules_qml_test.py`.

### 2.9.1.69

- **Merge Upstream `v2.8.0` (`96d9f04f`) & Preserve Selion Architecture**:
  - Integrated upstream plugin platform (`src/quickshell/plugins/*`, `src/quickshell/guide/plugins/*`, `src/quickshell/sdk/*`, `src/plugins/_template/*`, `bin/serpantinum plugin ...`, `git` dependency, and `serpantinum-core 0.13.1` / `Ski 0.7.15` pins) while keeping Selion free of `CommunityPresets`, `WhatsNew`, `ReleaseNotes`, `services/presets-worker`, and `packaging/aur`.
  - Integrated upstream privacy indicator (`PrivacyFace.qml`, `Privacy.qml`, `camera_watch.py`), built-in screenshot overlay annotations (replacing external `satty`), recording `--fps` / `--quality` options, Qt 6.12 JSON list fixes, `SysData` desktop/battery detection in lock screen layout, `apptheme.py` ANSI palette fallbacks, and detached `systemd-run --user --scope` session teardown.
  - Preserved all Selion invariants and recent fixes: `CalendarPopup.qml` weather card, orbital, Notes, and Christmas decor; 6-compositor management (`hyprland`, `driftwm`, `niri`, `sway`, `mango`, `umbriel`); `PowerTab`/`FingerprintTab`/`CollapsibleSection`/`DriftCanvasMap`/`daemon_resolve_main_qml`; nightly gamma schedule controls (`DisplayMonitorCard.qml`, `Gamma.qml`); atomic lock/backup config helpers (`config.sh`, `Config.qml`, `NoteReminders`); and 100% 26-locale translation parity (`2,629` keys per file).

### 2.9.1.68

- **Fix Screenshot & IPC `MAIN_QML` Resolving `bar/Bar.qml` Before `Shell.qml` (`daemon_lock.sh`, `bin/serpantinum`, `bin/serpantinumd`)**:
  - Extracted shared `daemon_resolve_main_qml()` helper in `src/scripts/daemon_lock.sh` that always resolves `quickshell/Shell.qml` (via direct file check, then `find -name Shell.qml`, falling back to `Bar.qml` only when `Shell.qml` is absent) while keeping versioned tree paths intact.
  - Replaced duplicate `find ... \( -name Shell.qml -o -name Bar.qml \) | head -n 1` lookups in `bin/serpantinum` and `bin/serpantinumd`, which picked `quickshell/bar/Bar.qml` before `Shell.qml` depending on directory entry order and broke `serpantinum screenshot`, `settings`, and other IPC callers.
  - Added regression coverage in `install/tests/daemon_singleton_test.sh` verifying `serpantinum screenshot` and `settings` always pass `Shell.qml` rather than `bar/Bar.qml`.

### 2.9.1.67

- **Fix Power Tab Rapid-Switch Races & Collapsible Layout Glitches (`PowerTab.qml`, `CollapsibleSection.qml`)**:
  - Replaced single unqueued `cmdProc` invocations in `src/quickshell/guide/PowerTab.qml` with a coalesced serialized command queue (`enqueueCmd` / `startNextCmd`) so rapid clicks across profile, frequency, brightness, refresh rate, optimization toggles, and charge limits never drop commands or kill active `battery` processes.
  - Added a `mutationSeq` / `statusFetchSeq` guard in `refresh()` and `statusProc` so stale `battery json` snapshots (or `PowerProfiles.onProfileChanged` echoes while commands are queued/running) cannot revert optimistic UI state or snap collapsible sections back and forth.
  - Stabilized the optimizations `Repeater` via `sameOptSchema()` + `optStates`/`optRevision`, switched controls (`Dropdown`, `Switch`, `Toggle`, `NumberSelector`) to QML `Binding` blocks so imperative clicks don't break state bindings, removed `saverBriSelector`'s feedback-loop `onValueChanged` handler, and closed open child dropdown popups when the Power Saver section collapses.
  - Updated `src/quickshell/reusables/guide/CollapsibleSection.qml` with `property bool allowed: true` and explicit `Layout.preferredHeight` / `Layout.minimumHeight` / `Layout.maximumHeight` bindings (removing the `visible:` override on `saverSection`) so `ColumnLayout` height transitions stay consistent without ghost spacing.

### 2.9.1.66

- **Fix AUR Source Rebuild for Broken Compositor Binaries (`install/modules/deps.sh`, `install/modules/pm/pacman.sh`)**:
  - Updated `pm_install_pkg()` to skip `pacman -Si` when given an explicit repo/AUR target (`aur/driftwm`, `aur/umbriel`), preventing `[nathant-aur]/driftwm-bin` (`Provides: driftwm`) from shadowing source builds.
  - Updated `ensure_compositor_runtime()` to target `aur/driftwm` / `aur/umbriel` and remove stale compatibility symlinks (`/usr/share/wayland-sessions/driftwm.desktop`, `/usr/share/xdg-desktop-portal/driftwm-portals.conf`) left behind by `driftwm-bin` before installing the source-built package.

### 2.9.1.65

- **Fix Empty Settings Tabs (`PowerTab.qml`, `FingerprintTab.qml`, `reusables/qmldir`)**:
  - Declared `CollapsibleSection 1.0 guide/CollapsibleSection.qml` (and `ImagePickerVideo 1.0 inputs/ImagePickerVideo.qml`) in `src/quickshell/reusables/qmldir`, resolving the `CollapsibleSection is not a type` error that prevented the Power and Fingerprint settings tabs from loading.
  - Added `test_reusables_qmldir_declares_all_subcomponents` in `install/tests/bar_modules_qml_test.py` and increased the `qmllint` timeout for slower CPUs.
- **Eliminate Startup Duplicate `IpcHandler` Warnings (`DriftCanvasMap.qml`)**:
  - Removed redundant relative singleton imports (`../singletons/system` and `../singletons/theme`) in `src/quickshell/driftwm/DriftCanvasMap.qml` so `Matugen`, `ThemeBackend`, and `Wallpaper` singletons are instantiated once via the root `qs` module without duplicate `IpcHandler` registrations.
- **Fix Battery Charge Threshold Helper & Unprivileged Reporting (`apply-power-profile.sh`, `battery`)**:
  - Updated `apply_bat_threshold()` in `src/scripts/system/apply-power-profile.sh` to accept `realpath`-resolved `/sys/devices/*/power_supply/*/charge_*` sysfs targets in addition to `/sys/class/power_supply/*` paths.
  - Tightened `set_limit()` and CLI exit handling in `src/scripts/system/battery` (`w1 and w2`, sysfs readback verification, and non-zero exit code on failure) so failed writes never report `✔` or persist unapplied limits.
- **Fix Quickshell IPC Symlink Resolution & Screenshot Help (`bin/serpantinum`, `screenshot.sh`)**:
  - Resolved `MAIN_QML`/`SHELL_QML` via `realpath` before invoking `quickshell -p ... ipc` (and exported `MAIN_QML` prior to script dispatch in `bin/serpantinum`), plus added `-h`/`--help` support to `src/scripts/screenshot.sh`.
- **Installer Translations, Compositor Self-Healing & Test Determinism**:
  - Added `installer.wallpapers.installing`, `installer.deps.additional_installing`, `installer.power.hibernation_setup`, and `installer.power.nvidia_sleep_setup` across all `26` locale files (`src/assets/languages/*.json`).
  - Added `ensure_compositor_runtime()` in `install/modules/deps.sh` to detect missing shared libraries (e.g., `driftwm-bin` linked against `libdisplay-info.so.3`) and rebuild from AUR, and stabilized `gpu_env_test.py`, `test_installer_integration.py`, `gov_alerts_i18n_test.py`, and `note_reminders_test.py`.

### 2.9.1.64

- **Fix SystemPanel Load Failure on Power/System Bar Button (`SystemPanelSliders.qml`, `bar_modules_qml_test.py`)**:
  - Removed duplicate `visible: Brightness.available` binding left by the `2.9.1.63` merge alongside Selion's `visible: panel.brightnessSupported` on the brightness slider row in `src/quickshell/syspanel/SystemPanelSliders.qml`, which triggered QML's `Property value set multiple times` error and prevented `SystemPanel` (and clicking the bar power / battery button in `BatFace.qml`) from opening.
  - Audited all `606` QML files across `src/quickshell/` (zero other duplicate property bindings or syntax errors) and strengthened `install/tests/bar_modules_qml_test.py` to fail on `[duplicate-property-binding]`, `[missing-component]`, and `[compiler]` `qmllint` diagnostics.

### 2.9.1.63

- **Upstream Merge (`3820641e..v2.7.4`, `1ef8f80b`) & Selion Adaptations**:
  - **Core, Audio & Dependencies (`install/modules/*`, `install/requirements.json`, `nix/*`, `bin/serpantinumd`, `install/install.sh`, `install/modules/step_runner.sh`)**: Integrated `serpantinum-core 0.12.0`, `serpantinum-audio 0.4.2`, and `Ski 0.7.12` updates; adopted upstream `start_audio_engine` / `power.sh` / `cli_help.sh` and `serpantinumd` clean-stop (`mark_clean_stop`, `stopped_by_signal`, `--exit-code`) alongside Selion's crash-restart watchdog, `setup_hibernation`, compatibility symlinks, and `deploy.sh` `write_keyboard_layout` + monitor layout preservation.
  - **CLI Timers, Notifications, Lockscreen & Performance (`FocusTimer.qml`, `bin/serpantinum`, `NotificationManager.qml`, `Lock.qml`, `LockLayoutStore.qml`, `ActionsFace.qml`, `InfoFace.qml`, `festive_bulbs.frag*`, `WorkspacesFace.qml`, `AboutTab.qml`)**: Merged upstream `timer`/`stopwatch`/`pomodoro` CLI commands and translated `--help`, `mako`/`dunst` D-Bus handover + 150-item notification history cap, NVIDIA-safe `festive_bulbs` shader, hidden bar animation gating, lock freeze cleanup / portrait scaling (preserving Selion's `lockForSleep()`, `sleepPaused`, and `fingerprintSupported: false`), `x`/`y` workspace/focus positioning, TB disk scaling, and argv-safe command invocations (keeping Selion's `Compositor.qml` `return "ok"`, `CalendarPopup.qml` weather & festive UI, `Gamma.qml` time-schedule fades, `DisplayMainState.qml` monitor layout manager, `Updater.qml`/`FirstLaunch.qml` `preload: true` fix, and `RecordingState.qml` `recDirReady`/IPC fix).
  - **Locales & Fork Exclusions (`src/assets/languages/*.json`, `packaging/aur/`, `CommunityPresets*`, `WhatsNew*`)**: Merged upstream `+cli.help`/`osd`/`guide` localization additions (`2387` keys across all `26` languages in 100% parity, including native translations for the `dd1ae50d` installer UI/OS checks) while keeping `CommunityPresets`, `WhatsNew`, `ReleaseNotes`, `packaging/aur/`, and `whats_new.sh` excluded.
- **Cross-WM Pointer Speed & Acceleration Parity (`compositors/*`, `0002-sync-pointer-speed.sh`)**:
  - Synchronized cursor speed and acceleration profile across `sway`, `niri`, `mango`, `umbriel`, and `driftwm` to match Hyprland (`sensitivity = 0`, `accel_profile = "flat"` / libinput `FLAT` + `0.0`) for both mice and touchpads (`input type:pointer` / `mouse` / `mouse_accel_*` / `[input.mouse]` plus explicit touchpad speed `0`/`0.0`).
  - Added idempotent user migration `src/scripts/update/migrations/0002-sync-pointer-speed.sh` (with `backup_file` support and custom override preservation) and regression test `install/tests/pointer_speed_sync_test.py`.

### 2.9.1.62

- **Fix Screen Recording Bar Indicator & Timer (`InfoFace.qml`, `RecordingState.qml`, `caching.sh`, `screenshot.sh`)**:
  - Fixed a silent watcher failure where `RecordingState` bound `recPidView.path` to `rec_pid` before `Caching.getRunDir("recording")` created `/run/user/$UID/serpantinum/recording`, preventing `FileView` (`watchChanges`) from detecting recordings started or stopped later in the session.
  - Pre-create `recording` runtime cache in `src/scripts/caching.sh` (`qs_ensure_cache "recording"`).
  - Wait for `recDirProc` (`mkdir -p`) via `recDirReady` before binding `recPidView.path` / `watchChanges` in `RecordingState.qml`, serialize overlapping `recCheckProc` checks with `_checkPending`, pass directory paths as positional args (`$1`), and expose `IpcHandler` target `"recording"` (`refresh()`).
  - Notify Quickshell via `notify_recording_state` (`ipc call recording refresh`) in `src/scripts/screenshot.sh` on recording start/stop and stale PID cleanup, and allow `InfoFace.qml` startup reveal when `barWindow` is absent or ready.
- **Harden Cross-Distro Installer Compatibility (Gentoo, Void, Fedora, Arch)**:
  - Aligned Gentoo/Portage Qt6 and minimal 23.0/systemd profile USE flags, keywords, license entries, GURU/optional package mappings, and `--update --changed-use --noreplace --backtrack=50` stage3 upgrades.
  - Fixed Void, Fedora (`dnf`), and Arch package mappings, compositor availability filtering in the installer TUI, and glibc x86_64 checks.
- **Update Telemetry Domain**:
  - Updated telemetry domain from `nathant.space` to `nathant.net` in `install/modules/telemetry.sh`.

### 2.9.1.61

- **Fix Lazy `FileView` Activation Confirmation & First Launch Checks (`Updater.qml`, `FirstLaunch.qml`)**:
  - Fixed a silent regression from upstream `de647faf` where `FileView` elements (`activationFileView`, `lastCheckFileView`, `doneMarkerView`) had `preload: false` and relied on `.reload()` to trigger `onLoaded` / `onLoadFailed`. In Quickshell 0.3.2, calling `.reload()` on an unloaded `FileView` with `preload: false` never emits `onLoaded` or `onLoadFailed`, which prevented `Updater` from running `engine.py confirm` after 20s (risking automatic rollback after 2 restarts) or scheduling periodic update checks, and blocked `FirstLaunch` marker detection on fresh installs.
  - Switched these `FileView` helpers to `preload: true` with an initially empty `path: ""` assigned on trigger (`_loadLazyFileView` in `Updater.qml` and `startupDelayTimer` in `FirstLaunch.qml`) so startup remains lazy while reliably emitting `onLoaded`/`onLoadFailed`.

### 2.9.1.60

- **Upstream Merge (`9033d035..3820641e`, Upstream `v2.7.3`) & Selion Adaptations**:
  - **Focus Prism Style, Bar Dock Reorder & BlueZ Pairing Agent (`FocusFace.qml`, `BarModuleRegistry.qml`, `BarModulesTab.qml`, `BarDockCard.qml`, `BarDockAppsEditor.qml`, `Shell.qml`, `Bluetooth.qml`, `NotificationManager.qml`)**: Integrated upstream's `prism` style for the bar Focus module, drag-to-reorder bar dock app editor, and in-shell BlueZ pairing agent + Bluetooth notifications while keeping Selion's localized notification matching (`_typeAppNames`), `OsdController.hasBtAdapter` visibility rules, and `BtFace.qml` `btWatchActive` (`hasBtAdapter && moduleActive`).
  - **Shell Performance & Lazy UI Loaders (`GuidePopup.qml`, `CalendarPopup.qml`, `Launcher.qml`, `Music*.qml`, `SystemPanel.qml`, `Wallpaper*.qml`, `ImageFaceBase.qml`, `NotesFace.qml`, `Config.qml`, `I18n.qml`, `Compositor.qml`, `WidgetLoader.qml`, `WindowTracker.qml`, `WellbeingState.qml`)**: Adopted upstream lazy `Loader`s, debounced `Config.scheduleWrite` / `flushOnExit`, unified `PanelWindow` desktop widget host (`WidgetLoader.qml`), GPU rounded-image shaders (`rounded_image.frag.qsb`, `rounded_mask.frag.qsb`), `Lyrics.qml` CJK word-spacing + `serpantinum-core lyrics` pipeline (porting Selion's fullwidth CJK/credit normalization directly into `Lyrics.qml`), and `GovAlertsLib.js` bilingual CAP translation clustering while keeping Selion's 6-compositor monitor sync/wake recovery (`Compositor.qml`), `CalendarPopup.qml` 3D orbital/Notes/Christmas UI, `showSelionWallpapers`, `AppTheming.ensureFresh()`, `Gamma.qml` time-schedule fades, and `2.9.1.56`–`2.9.1.59` fixes (`0xEFC5`, `sysmonStats`, `sleep_common.sh`, `SysData.sleepPaused`, `serpantinumd` watchdog, `"FALLBACK"` guards).
  - **Installer, Updater, Locales & Exclusions (`install/*`, `bin/serpantinum*`, `src/scripts/*`, `src/assets/languages/*.json`, `SELION_CHANGES.md`)**: Merged `Ski 0.7.11` / `serpantinum-core 0.11.1` requirement updates, `QS_LOG_RULES` filtering, NetworkManager conflict guard (`service.sh`), symlink-preserving compositor deploys (`deploy.sh` keeping multi-compositor monitor preservation), `wttr_fallback.py` integration (`weather.sh`), and upstream locale additions (`26` languages including `bn.json`) while keeping `CommunityPresets`, `WhatsNew`, `ReleaseNotes`, `services/presets-worker/`, `packaging/aur/`, and `.github/workflows/deploy-site.yml` excluded.

### 2.9.1.59

- **Sleep, Watchdog, and Screen Fallback Resilience (`sleep_common.sh`, `SysData.qml`, `Lock.qml`, `Idle.qml`, `bin/serpantinumd`, `WallpaperEngine.qml`, `LockScreen.qml`)**:
  - **Pre-Sleep Safeguards (`sleep_common.sh`)**: Added cross-distro detection of stale NVIDIA kernel modules vs updated on-disk driver/firmware (`serpantinum_nvidia_driver_mismatch`) to abort `suspend`/`hibernate` with a critical notification before triggering GPU flip timeouts, added unresponsive network/FUSE mount (`fuse.sshfs`, `fuse.rclone`, `cifs`, `nfs`, etc.) pre-sleep checks without false positives on `gvfs`/`portal` or live mounts, and restored lock auth (`lock --reauth`) whenever sleep fails or aborts.
  - **SysData Sleep Gating (`SysData.qml`, `Lock.qml`, `Idle.qml`)**: Added `SysData.sleepPaused` driven by sleep/wake/unlock lifecycle hooks so `serpantinum-core watch sysinfo` and `watch history` pause before suspend and do not block kernel freezer in `statfs` over disconnecting network FUSE mounts.
  - **Bounded UI Crash Watchdog (`bin/serpantinumd`)**: Relaunches `quickshell` after unexpected crashes while keeping manual `serpantinum stop`, session-end exit checks, and the 30-second update rollback guard intact, bounded by a configurable crash-loop retry budget (`SERPANTINUM_CRASH_MAX_RETRIES`).
  - **FALLBACK & Dangling Screen Guards (`WallpaperEngine.qml`, `LockScreen.qml`, `Lock.qml`, `Idle.qml`)**: Eliminated unsafe `barWindow.screen.name` accesses during monitor removal and filtered transient `"FALLBACK"` virtual outputs from wallpaper state files, snapshot lookups, and idle inhibitor windows.
  - **Tests**: Expanded `install/tests/sleep_wake_test.sh`, `install/tests/daemon_singleton_test.sh`, and `install/tests/bar_modules_qml_test.py` (`qmllint` and invariants) covering all new guards.

### 2.9.1.58

- **Firefox App Theming Fix (`firefox/serpantinum.css`, `firefox/app.json`, `apptheme.py`, `AppTheming.qml`)**:
  - Updated `src/assets/matugen/apps/firefox/serpantinum.css` with modern Firefox (161+) design-system color tokens (`--toolbox-background-color`, `--toolbar-background-color`, `--tab-background-color-selected`, `--panel-background-color`, `--urlbar-background-color`, `--urlbarview-*`), `panel, menupopup` overrides, and `background-image: none` guards while keeping legacy variables (`--toolbox-bgcolor`, `--toolbar-bgcolor`, etc.) for older forks.
  - Added `$HOME/.var/app/org.mozilla.firefox/config/mozilla/firefox/*/prefs.js` discovery to `firefox/app.json`.
  - Fixed `apptheme.py` (`is_app_applied_on_disk` + `fresh` hash check) so newly created Firefox profiles appearing after an earlier theme apply are reported accurately as unapplied and populated on the next `apply` without `--force`.
  - Updated `AppTheming.qml` and `Shell.qml` (`AppTheming.ensureFresh()`) to refresh after shell startup and automatically apply pending theme files for newly created profiles when detected.
  - Added regression test suite `install/tests/firefox_theme_test.py` and `qmllint` coverage for `AppTheming.qml`.

### 2.9.1.57

- **Bar SysMon Stat Filtering (`BarModuleRegistry.qml`, `SysMonFace.qml`, `BarModulesSettings.qml`)**:
  - Centralized `sysmonStats` normalization (`sysmonStatIds`, `normalizeSysmonStatList`, `sysmonStatsFromSettings`) in `BarModuleRegistry.qml` and wired both `SysMonFace.qml` and `BarModulesSettings.qml` to filter out unsupported metric IDs (such as leftover `gpu` / `vram` keys from presets or test configs) instead of rendering blank circles in the bar.
  - Added regression assertions and `qmllint` coverage in `install/tests/bar_modules_qml_test.py` for `BarModuleRegistry.qml` and `BarModulesSettings.qml`.

### 2.9.1.56

- **RAM Icon Glyph Fix (`SystemUsage.qml`, `SysMonFace.qml`, `UsageFaceBase.qml`, `UsageFaceCircleBase.qml`, `WidgetRegistry.qml`, `BarSysmonCard.qml`)**:
  - Replaced missing NerdFont glyph `\uF538` in QuickActions `SystemUsage.qml` (rendered as a missing-glyph rectangle) and inconsistent glyphs (`0xF035C` / `󰘚`) across bar SysMon indicators, bar configuration chips, and desktop RAM widgets with `U+EFC5` (``), verified present in `SymbolsNerdFontMono-Regular.ttf`.
  - Added regression assertions and expanded `qmllint` coverage in `install/tests/bar_modules_qml_test.py` across all six RAM indicator files.

### 2.9.1.55

- **Upstream Merge (`b96832f1..9033d035`, Upstream `v2.7.2`) & Selion Adaptations**:
  - **Bar Dock Module (`BarDockFace.qml`, `BarDockButton.qml`, `BarDockCard.qml`, `BarDockAppPicker.qml`, `BarModuleRegistry.qml`, `BarModulesSettings.qml`, `BarModulesTab.qml`, `Bar.qml`, `DockWindow*.qml`, `DockAppMenu*.qml`)**: Integrated upstream's pinned/running application dock module for the bar with shared `AppMatcher.iconSourceSize` + `mipmap: true` sharp icons, `DockAppMenuController` source isolation (`"dock"` vs `"bardock"`), and preserved `BarModulesTab.qml`'s Bluetooth adapter visibility guard (`isModuleChipVisible`) alongside `applyPendingTarget()` deep linking.
  - **Video Desktop Widget (`WidgetRegistry.qml`, `VideoFace*.qml`, `ImagePicker.qml`, `RedactorImagePickerHost.qml`)**: Added the `video` desktop widget (`rect`, `rounded`, `round` variants, muted toggle, `QtMultimedia` playback) and video file picker mode (`qt6-multimedia`).
  - **Exclusions & Parity (`SELION_CHANGES.md`, `src/assets/languages/*.json`)**: Kept `CommunityPresets.qml`, `WhatsNew.qml`, `whatsnew/ReleaseNotes.qml`, and `services/presets-worker/` excluded, and merged new `dock` and `video` localization strings across all 25 locale files (`2221` keys in 100% parity).

### 2.9.1.54

- **Crisp App Icons Across Shell & Settings (`AppMatcher.qml`, `Launcher.qml`, `DockItemButton.qml`, `DockTab.qml`, `DockAppMenu.qml`, `SearchableListPicker.qml`, `Wellbeing*.qml`, `Default.qml`, `NotificationBox.qml`, `Polkit.qml`, `TrayFace.qml`)**:
  - Added `AppMatcher.iconSourceSize(logicalSize, dpr)` (supersampling `≥ 64 px` at `4×` below `32 px` and `2×` above, capped at `256 px`) so `image://icon/...` theme lookups no longer pick `16×16` bitmaps for `20–30 px` UI slots (such as `zen-browser` or `com.ayugram.desktop`), and enabled `mipmap: true` (`smooth: true`) uniformly across Launcher (list & grid), Dock, DockAppMenu, SearchableListPicker, Wellbeing views, Notification popups/center, Polkit, and themed Tray icons.
- **Settings About OS Icon (`AboutTab.qml`, `SystemInfo.qml`, `bar_modules_qml_test.py`)**:
  - Added `SystemInfo.osId` / `SystemInfo.osIdLike` parsing from `/etc/os-release` and `AboutTab.resolveOsIcon()` replacing the misaligned fallback Unicode glyph `"⛁"` with crisp Nerd Font distro logos (`󰣇` on Arch/derivatives, `󱄅` NixOS, `󰣛` Fedora, `󰣚` Debian, `` Ubuntu, `󰣭` Mint, `󰣨` Gentoo, `` Manjaro, `` openSUSE, `` Alpine, `` Void, and `󰌽` fallback).

### 2.9.1.53

- **Widget Redactor QML Import Crash Fix (`RedactorWorkspace.qml`, `bar_modules_qml_test.py`)**:
  - Restored `import QtQuick.Layouts` and `import "../../reusables"` in `src/quickshell/widgets/redactor/RedactorWorkspace.qml` (dropped during the `2.9.1.51` merge conflict resolution), fixing Quickshell startup failure `WallpaperLayerProvider is not a type` / `WallpaperBlur is not a type`.
  - Added full-tree `qmllint` import and syntax validation (`test_qmllint_all_quickshell_files_no_missing_imports`) covering every `.qml` file under `src/quickshell/` alongside explicit coverage for `RedactorWorkspace.qml`, `WallpaperBlur.qml`, and `WallpaperLayerProvider.qml`.

### 2.9.1.52

- **Versioned Self-Update Path Isolation & Grouped Notification Type Routing (`bin/serpantinum`, `bin/serpantinumd`, `activation.py`, `NotificationBox.qml`, `daemon_singleton_test.sh`, `test_activation_migrations.py`, `bar_modules_qml_test.py`)**:
  - Cleared stale `QS_DIR`, `MAIN_QML`, `I18N_DIR`, and `SERPANTINUM_DIR` environment variables pointing into previous `versions/` directories inside `activation.py` (`apply_update`), `bin/serpantinumd` (`versions/` entry check and `exec_current_daemon`), and `bin/serpantinum` (`versions/` entry check), fixing a bug where self-update restarts kept launching the previous version's `Shell.qml` (so QML updates such as the `2.9.1.50` `Update.qml` notification icon fix did not take effect until a fresh session).
  - Forwarded `icon`, `iconPath`, and `appIcon` in `NotificationBox.qml`'s grouped notification `NotificationManager.resolveType(...)` lookup so grouped notifications match custom templates identically to popups and single cards.
  - Extended `daemon_singleton_test.sh` (Test 8), `test_activation_migrations.py`, and `bar_modules_qml_test.py` with regression tests covering stale `QS_DIR`/`I18N_DIR`/`MAIN_QML` isolation across versioned upgrades and grouped notification icon routing.

### 2.9.1.51

- **Upstream Merge (`838617d5..b96832f1`) & Selion Integrations**:
  - **Shared Wallpaper Blur Layer, Animations & Gallery Performance (`WallpaperLayerProvider.qml`, `WallpaperBlur.qml`, `WallpaperGalleryStyle.qml`, `MaterialDigitGrid.qml`, `UsageFaceGraphBase.qml`, `SystemUsageGraph.qml`, `Widget*`)**: Added upstream shared `WallpaperLayerProvider`, scaled Material clock digit cut-outs cleanly, paused invisible graph frame animations, throttled Christmas widget animations, and fixed wallpaper gallery zero-height init lag while preserving Selion's `showSelionWallpapers` architecture.
  - **Widget Redactor, Lyrics Sizing & UI Polish (`RedactorWorkspace.qml`, `RedactorWindow.qml`, `WidgetProxy.qml`, `CanvasGeometry.js`, `DesktopMenuController.qml`, `MusicFaceLyrics*.qml`, `AppIssuePopup.qml`, `ClickButton.qml`, `BarLayout.qml`)**: Integrated shared `SelectionFrame` and `EditorChrome` in `RedactorWorkspace`, percent font-size control on lyrics widgets across all 25 locales (`2213` keys in parity), wheel passthrough on `ClickButton`, and `AppIssuePopup` styling while keeping `ThemeBackend._flushColorQueue()` and `DesktopMenuController` safety guards intact.
  - **Weather, Location, Web Image Fallback & Ski `0.7.6` (`weather.sh`, `location.sh`, `location_manual.sh`, `Location.qml`, `get_bing_links.py`, `search_worker.py`, `GeneralPresetsTab.qml`, `install/requirements.json`, `deploy_local.py`)**: Merged `curl_meteo` public-host fallback alongside debug logging, localized city resolution, Bing wallpaper search fallback with broken-image filtering, staged preset application (`runStaged` in `GeneralPresetsTab.qml` without reintroducing excluded `CommunityPresets`/`services/presets-worker`/`packaging/aur`), and bumped `Ski` requirement to `0.7.6`.

### 2.9.1.50

- **Update Notification Icon Rendering & Localized Routing (`Update.qml`, `Default.qml`, `NotificationManager.qml`, `NotificationBox.qml`, `bar_modules_qml_test.py`)**:
  - Removed the nested circular container inside `Update.qml`'s `iconArea` that clashed with `Notification.qml`'s rounded-square/cookie icon frame, switched `"󰚰"` (`Update.qml`, `NotificationBox.qml`) and `"󰋽"` (`Default.qml`, `NotificationBox.qml`) from `ThemeBackend.fontFamily` to `ThemeBackend.iconFont` (`SymbolsNerdFontMono`) with `TextMetrics.tightBoundingRect` optical centering, and added error/warning icon variants (`󰀨` / `󰀪`).
  - Updated `NotificationManager.qml` (`_typeAppNames`, `resolveType`) to match localized updater, screenshot, and weather notification `appName` strings (via `I18n.t(...)`) plus `software-update-available` / `update-kind-` icon hints across all notification popups and grouped history items.

### 2.9.1.49

- **Post-Hibernate Monitor Sync, Contiguous 2D Gap/Stack Prevention & Layout Mode Preservation (`monitor_manager.py`, `Compositor.qml`, `Idle.qml`, `DisplayMainState.qml`, `monitor_layout_test.py`, `bar_modules_qml_test.py`)**:
  - Updated `apply_layout_*` across all 6 compositors (`hyprland`, `sway`, `niri`, `mango`, `driftwm`, `umbriel`), `apply_hyprland`, and `set-power` in `monitor_manager.py` (via shared `_resolve_layout_item_spec`) plus `DisplayMainState.qml` (`applyMonitorLayout` / `applyMonitorPower`) to stop overwriting saved compositor configs and `settings.json` with transient live fallback modes (such as `1920x1080@120` over a saved `2560x1440@165`) when only monitor positions or power states change.
  - Added startup (`1200ms`), output hotplug (`monitoradded` / `screenCount` delta), and post-wake/post-hibernate (`Idle.qml` `dpmsWakeRetryTimer` stages at `1800ms`/`4000ms`) debounced `Compositor.runMonitorSync()` calls running `monitor_manager.py repair --apply` (with `suppressMonitorSyncUntil()` UI locks), restoring saved QHD/HiDPI modes after GPU/DisplayPort link training settles and un-stacking `(0, 0)` wake collisions.
  - Replaced pure overlap-only checks in `_resolve_overlaps_in_entries`, `_resolve_non_overlapping_pos`, `resolveNonOverlappingPosition`, and `_shiftFlushSiblingsForResize` with edge-adjacency geometry (`_boxes_overlap`, `_boxes_touch`, `_attach_to_placed` / `_findContiguousPosition`) so monitors neither overlap nor drift apart with uncrossable cursor gaps or diagonal corner-only contacts, while preserving valid left/right/vertical/L-shaped layouts and keeping live fallbacks flush without erasing saved higher resolutions.

### 2.9.1.48

- **Automatic Monitor Layout Repair on Updates & Multi-Path Upgrade Hardening (`monitor_manager.py`, `0001-repair-monitor-layout.sh`, `deploy.sh`, `DisplayMainState.qml`, `SELION_CHANGES.md`, `monitor_layout_test.py`, `test_installer_integration.py`, `bar_modules_qml_test.py`)**:
  - Added `monitor_manager.py repair [--apply]` and the tracked user migration `src/scripts/update/migrations/0001-repair-monitor-layout.sh` (`# scope: user`) so updating automatically repairs previously corrupted overlapping monitor coordinates (such as `DP-1` and `DP-2` both stuck at `(0, 0)`) across `settings.json` and all 6 compositor config files (`hypr`, `sway`, `niri`, `mango`, `driftwm`, `umbriel`), and re-applies saved valid resolution/rate/position to the live compositor when hardware/wake fallbacks drifted.
  - Added `XDG_DATA_HOME/serpantinum/current/src/scripts/system` to `monitor_manager.py`'s `sys.path` so `/usr/local/bin/serpantinum-monitor` imports `monitors_detector` under versioned `current/` installs, and updated `_shiftFlushSiblingsForResize` in `DisplayMainState.qml` to shift overlapping active siblings cleanly when a monitor's resolution or scale increases.
  - Extended `install/modules/deploy.sh` (`deploy_package`) to preserve Umbriel `config/monitors.toml` alongside Hyprland/Sway/Niri/Mango/DriftWM monitor configs across both `current` updates and `legacy` / non-reinstall runs, run `monitor_manager.py repair` automatically, and documented display/installer invariants in `SELION_CHANGES.md`.

### 2.9.1.47

- **Display Resolution, Refresh Rate & Multi-Monitor Fixes (`monitor_manager.py`, `DisplayMainState.qml`, `DisplayMonitorCard.qml`, `Compositor.qml`, `deploy.sh`, `monitor_layout_test.py`, `bar_modules_qml_test.py`, `test_installer_integration.py`)**:
  - Preserved persisted compositor monitor configs (`default/monitors.lua`, `default/monitors`, `default/monitors.kdl`, `default/monitors.conf`, and `driftwm/config.toml` `[[outputs]]` blocks) across `install/modules/deploy.sh` updates so updates never reset monitor resolutions, refresh rates, scales, or layouts back to `preferred` / `auto`.
  - Fixed Hyprland double modesets in `_run_hyprctl_monitor` (`monitor_manager.py`) and `Compositor.qml` (`hl.monitor(...); return "ok"` before keyword fallback), preserved live `(x, y)` coordinates when resolution/scale changes omit `--x`/`--y`, and fixed `_resolve_recovery_params()` to read `monitors_detector`'s `"modes"` and `"resolutions_map"` keys.
  - Added mode/refresh-rate validation (`_resolve_mode_for_monitor` & `resolveRateForResolution`) and declarative `Binding` items for `resDropdown`/`rateDropdown` in `DisplayMonitorCard.qml` (preventing `Dropdown` clicks from breaking QML index bindings or sending unsupported `resolution@framerate` combinations like `1920x1080@165`), synced `currentFramerate` to live active monitor output, fixed 4-decimal `1/120` fractional scale precision in `normalizeScaleFactor()`, guarded `set-power` / `applyMonitorPower` against overlapping `(0, 0)` monitor stacking, and removed concurrent `Config.setSetting` overwrites racing `monitor_manager.py`.

### 2.9.1.46

- **Upstream Merge (`v2.7.0..v2.7.1`, `838617d5`) & Self-Update Integration**: Merged upstream Serpantinum updates while keeping Selion architecture, exclusions, and multi-compositor support intact:
  - **Self-Update Engine & Versioned Deploy Layout (`src/scripts/update/*`, `install/release_manifest.py`, `.github/workflows/release-manifest.yml`, `bin/serpantinum`, `bin/serpantinumd`, `install/*`, `Updater.qml`, `AboutTab.qml`, `GeneralTab.qml`, `GeneralBehaviorSection.qml`)**: Integrated upstream content-addressed `versions/` tree deployment, `serpantinum update` CLI (`check`, `status`, `rollback`), crash-guard rollback in `serpantinumd`, and in-shell automatic update staging + progress/restart controls (`autoUpdate`). Adapted `src/scripts/update/versions.py` (`W.X.Y.Z` + `X.Y.Z` version parsing), `net.py` / `cli.py` / `deploy_local.py` (`Nathant16/Selion-dots` endpoints + loopback proxy bypass for local tests), and `install/release_manifest.py` (fetching daemon releases from `ilyamiro/serpantinum-{core,audio,gamma}` while building manifests for `Nathant16/Selion-dots`).
  - **Bar, Widgets, Lockscreen & Wallpaper Updates**: Added the `wellbeing` desktop widget and bar module (with `pill`, `text`, `circle`, and `wave` styles + ring thickness), `microphone` bar module (`mauve` default accent) & `wave`/custom accent color picker (`bar` module cards), `media` mini bar style + cover music widget + seekbar/visualizer refinements, `uptime` and expanded `calendar` (`month` variant, week numbers, weather-hour weekday tiles, localized wind unit while keeping Selion's 3D weather orbit) + `weather` desktop widgets, wellbeing/calendar/uptime/cover Christmas accents, Pixel-style overlapping `MaterialDigitGrid` clock digits, single-line `MarqueeText` truncation, shader-based rounded clipboard image rows, `WallpaperPicker.qml` + `qs_manager.sh` thumbnail-cache removal (preserving `showSelionWallpapers` / `recursive_index.py`), lockscreen editor duplicate/bg-opacity/arrow nudging, and widget background-only opacity + duplicate action.
  - **Fork Exclusions & Regressions Prevented**: Kept upstream `CommunityPresets`, `WhatsNew`, `ReleaseNotes`, `services/presets-worker/`, `docs/telemetry.md`, `preset_url.sh`, `whats_new.sh`, `src/scripts/updater.py`, and `DailyPing` startup removed; pointed installer telemetry URL (`telemetry.sh`) at `nathant.net`; preserved 6-compositor sync (`Hyprland`, `Sway`, `Niri`, `MangoWC`, `DriftWM`, `Umbriel`), `nouveau` cursor & font fallback rules, and 100% key parity across all 25 locale files (`2212` keys).

### 2.9.1.45

- **Top Bar Bluetooth / Wi-Fi / Volume Pill Width Sync on Sleep/Wake (`BtFace.qml`, `WifiFace.qml`, `VolFace.qml`, `bar_modules_qml_test.py`)**:
  - Fixed the Bluetooth bar pill (`btPill`) rendering squished and clipped on the left after suspend/wake or rapid adapter/device transitions: enabled `useImplicitPillLength` (`!root.isVertical` for `BtFace`/`WifiFace`, `!root.isVertical && !root.isCircleStyle` for `VolFace`) so `BarModule` tracks the pill's true `implicitWidth`, and removed the competing inner `480ms` `Behavior on width` that could freeze mid-animation when `BarModule` hid on transient `Bluetooth.defaultAdapter === null`.
  - Added `onHasBtAdapterChanged`, `onVisibleChanged`, and a `250ms` `wakeSettleTimer` in `BtFace.qml` so Bluetooth adapter/device state re-syncs cleanly after resume.
  - Added `test_pill_faces_no_competing_inner_width_anim` and `qmllint` coverage for `BtFace.qml`, `WifiFace.qml`, and `VolFace.qml` in `install/tests/bar_modules_qml_test.py`.

### 2.9.1.44

- **Calendar & Weather Panel Christmas Accents (`CalendarPopup.qml`, `bar_modules_qml_test.py`)**:
  - Restored and adapted panel-level festive decorations (`CalendarChristmasUnder`, `CalendarChristmasOver`, subtle twinkling stars, ambient snow, bottom drift, top pine garland, central clock `SantaHat`, golden dashed orbit, and `FestivePillDecor` on highlighted hour/day pills) inside Selion's custom `CalendarPopup.qml` alongside the 3D weather orbit and reminder day dots.
  - Added understated Christmas styling across the weather panel (`weatherContainer`): icy `CalendarControlChristmasGlow` and holly accents on day-navigation buttons, gentle floating `FestiveSnowflake` and starlight accents tucked cleanly clear of the temperature readout beside the city/condition block, festive ruby framing on the selected forecast day, and subtle frosted hover glows on the 4 weather metric tiles (`Wind`, `Humid`, `Rain`, `Feels`).

### 2.9.1.43

- **Settings / Screenshot OCR Language Discovery & Offline Fallback (`ocr_langs.sh`, `ScreenshotTab.qml`, `ocr_langs_test.py`)**:
  - Added system tessdata detection (`ocr_system_dirs()`, `ocr_system_langs()`, scanning `/usr/share/tessdata`, `/usr/share/tesseract-ocr/*/tessdata`, `/usr/local/share/tessdata`) and symlink integration in `ocr_use_user_data()` so system language packages such as `afr`/`eng` work directly without duplicate downloads; added `system` and `removable` metadata flags so `ScreenshotTab.qml` hides `0.0 MB` sizes and shows `"Installed"` for non-removable system/base packs.
  - Added tiered fallback in `ocr_refresh_available()` from `OCR_API_URL` to GitHub repository HTML (`OCR_WEB_URL`) and HEAD-verified 120-code `OCR_BUNDLED_CODES` (`OCR_MODELS_URL/eng.traineddata`) when `api.github.com` returns `403` rate limits, falling back immediately to installed languages when offline instead of hanging on `"Loading languages..."`.
- **Notifications, Settings Routing & QML Runtime Fixes (`notifications/{weather,battery}/qmldir`, `Weather.qml`, `Battery.qml`, `GuidePopup.qml`, `AppTheming.qml`)**:
  - Added missing `qmldir` manifests to `src/quickshell/notifications/weather` and `src/quickshell/notifications/battery` so `WeatherIllustration` and `BatteryIllustration` resolve cleanly under Quickshell's `qs:@/qs/` VFS in notification popups and Settings previews.
  - Replaced unguarded `parent.parent.radius` and unqualified `s(...)` calls in `Weather.qml` and `Battery.qml` with `cardContainer` checks and `faceRoot.s(...)`, fixed `AppTheming.qml` `busy`/`listing` startup boolean coercion, and updated `GuidePopup.qml` `resolveIndices()` to match all top-level tab keys before subtabs (fixing `settings.sh open screenshot` jumping to `Notifications -> Styles -> Screenshot`).
- **Top Bar Christmas Style Adaptation & Face Polish (`BarChristmasUnder.qml`, `BarChristmasOver.qml`, `bar/qmldir`, `BarLayout.qml`, `BarModule.qml`, `BarPillFaceBase.qml`, `MarqueeText.qml`, `FestivePillDecor.qml`, `BatFace.qml`, `ChristmasFace.qml`, `WeatherFace.qml`, `ChristmasGiftsFace.qml`, `MediaFace.qml`, `MediaChristmasDecor.qml`, `ActionsFace.qml`, `VisFace.qml`, `bar_modules_qml_test.py`)**:
  - Added bar-level frosted aurora starlight and edge rim chrome (`BarChristmasUnder`, `BarChristmasOver`) gated on `Festive.decorations`, unlocked steady-state `BarModule` clipping after startup cascade animations, added `s(5)` group spacing in compact un-pilled Christmas groups so `sysmon` baubles clear neighboring pills, added missing `import "../"` (`Festive`) in `BarPillFaceBase.qml`, and added `TextMetrics` + `Text.ElideRight` in `MarqueeText.qml`.
  - Adapted top-bar module geometry for 40px top bars: repositioned compact `SantaHat` anchors cleanly below the screen top edge in `FestivePillDecor`, `MediaFace`, `WeatherFace`, `ActionsFace`, and `timedate/ChristmasFace` (fixing `face.isCompact` and lowering `Drift`), vertically centered `ChristmasGiftsFace`, added `leftInset` to `MediaChristmasDecor` so the garland clears the album hat, added high-contrast frosted capsules under `BatFace` text/icon over candy stripes, and added frosted bar tinting + sparkles to `VisFace`.
- **Sleep Fingerprint Pre-Release, Wallpaper Upgrade Fallback & `rtkit` (`Lock.qml`, `lock.sh`, `Idle.qml`, `sleep_common.sh`, `WallpaperEngine.qml`, `deps.sh`, `tui.py`, `pm/{dnf,void,portage}.sh`, `sleep_wake_test.sh`)**:
  - Added `--sleep` (`activateForSleep` -> `lockForSleep()`) and `--pause-auth` (`pauseAuth` -> `pauseAuthForSleep()`) with `sleepPaused` guards so pre-sleep paths always abort active `fpPam`/`pam` sessions before USB suspend even when already locked (preventing `fprintd` `ReleaseDevice` error `-4`), then re-arm authentication after wake.
  - Added stem extension fallback (`png jpg jpeg webp bmp mp4 mkv mov webm`) in `WallpaperEngine.qml` `restorePoller` when wallpaper format upgrades change file extensions across versions.
  - Added `rtkit` (`sys-auth/rtkit` on Gentoo) to `REQUIRED_PKGS`, `DEFAULT_REQUIRED_PKGS`, and PM maps to support PipeWire/WirePlumber real-time scheduling cleanly.

### 2.9.1.42

- **Settings / Bar -> Modules (`BarSysmonCard.qml`, `bar_modules_qml_test.py`)**:
  - Restored the missing `import QtQuick.Layouts` in `src/quickshell/guide/bar/modules/BarSysmonCard.qml` (dropped upstream when `Layout.alignment` was added to `lineThicknessSelector`), which prevented `BarModulesTab.qml` from compiling its inline `BarSysmonCard` slot and left the Settings -> Bar -> Modules tab completely blank.
  - Added `install/tests/bar_modules_qml_test.py` to verify all `BarModuleRegistry` face files exist, `QtQuick.Layouts` imports match `Layout` usage across `src/quickshell/guide/bar`, and `qmllint` reports zero `[unresolved-type]` errors.

### 2.9.1.41

- **System / Fix Black Screen After Suspend & Hibernate Wake (`service.sh`, `sleep_common.sh`, `suspend.sh`, `hibernate.sh`, `clamshell.sh`, `Idle.qml`, `Compositor.qml`, `Lock.qml`, `LockScreen.qml`, `general.lua`, `sleep_wake_test.sh`)**:
  - **NVIDIA Sleep/Hibernate Services & Modprobe Setup** (`install/modules/service.sh`): Added idempotent `setup_nvidia_power_management()` (executed during both `setup_services()` and `setup_hibernation()` strictly when proprietary `nvidia` is detected, while cleaning Selion-managed configs if switched to `nouveau` or non-NVIDIA): enables `nvidia-suspend.service`, `nvidia-hibernate.service`, `nvidia-resume.service`, and `nvidia-suspend-then-hibernate.service` without `--now`, installs `/etc/modprobe.d/99-selion-nvidia.conf` (`NVreg_PreserveVideoMemoryAllocations=1`, `NVreg_TemporaryFilePath=/var/tmp` when disk-backed `/var/tmp` has >= 4 GiB free, and `nvidia_drm modeset=1 fbdev=1`), installs `xorg-x11-drv-nvidia-power` on Fedora when `xorg-x11-drv-nvidia` is present, and adds `SYSTEMD_SLEEP_FREEZE_USER_SESSIONS=false` drop-ins when not already provided by the distro.
  - **Unconditional Staged DPMS & Monitor Wake Recovery** (`Idle.qml`, `Compositor.qml`, `general.lua`): Updated `Idle.qml` `handleSystemWake()` / `restoreDpmsAfterWake()` to always run DPMS wake recovery even when `idle.enabled` is false or sleep was triggered manually (with staged retries at `700ms`, `1800ms`, `4000ms` plus `Compositor.runEnsureActiveMonitor()` fallback for delayed DisplayPort/HDMI link training), added `IpcHandler.wake()`, updated `Compositor.wakeDisplays()` on Hyprland to check `dpmsStatus == false` before issuing a single `hl.dsp.dpms({ action = "on" })` (preventing spurious double-toggle/DRM flip stalls on already-active NVIDIA CRTCs), enabled `misc.mouse_move_enables_dpms = true` and `misc.key_press_enables_dpms = true` in `compositors/hyprland/default/general.lua`, and removed the unsafe `hyprctl repl` call from `resetCompositorIdle()`.
  - **Pre-Sleep Static Lock & Synchronous Wake Recovery** (`sleep_common.sh`, `suspend.sh`, `hibernate.sh`, `clamshell.sh`, `Lock.qml`, `LockScreen.qml`): Switched `suspend.sh`, `hibernate.sh`, `clamshell.sh` standalone sleep, and `Idle.qml`'s suspend action to shared static `--static` locking before sleep (`serpantinum_pre_sleep_lock`, eliminating mid-suspend `grim` captures and shader intros) followed by synchronous post-wake `--reauth` + `idle wake` IPC + `ensure-active` recovery (`serpantinum_post_wake_recover`), added `Lock.qml` `wakeRefresh()` + `lockSentinelFallbackTimer` (`rootLock.secure` fallback when displays are already DPMS-off), reset lockscreen reveal/opacity properties on `resumeRevision`, and added isolated offline regression coverage in `install/tests/sleep_wake_test.sh`.

### 2.9.1.40

- **Upstream Merge (`v2.6.0..v2.6.4`, `48667565`)**: Merged upstream Serpantinum updates while keeping Selion customizations and fork policy intact:
  - **Built-in Clipboard History (`serpantinum-core 0.9.0`) & `cliphist` Cleanup**: Dropped `cliphist` from `REQUIRED_PKGS`, `DEFAULT_REQUIRED_PKGS`, `pm/dnf.sh`, `install/tui.py`, documentation, and all shipped compositor autostarts (`hyprland`, `sway`, `niri`, `mango`, `driftwm`, `umbriel`), and extended `src/scripts/migrate_cliphist.sh` across Selion `default/` and `driftwm` paths so upgrades remove old `wl-paste ... cliphist store` lines and stop running watchers automatically without forcing package uninstallation.
  - **UI & Feature Additions**: Integrated upstream notification styles (`Classic`, `Material`, `Christmas`) and custom empty notification image picker, opt-in seasonal `christmasDecorations` toggle (disabled by default across shell windows, bar pills/faces, user widget, quick actions, and lockscreen) with bar face auto-restore while keeping `applyEffectsToWindows`, `mic` bar module and module accent color controls, launcher Grid layout (`layout`, `grid_size`, `grid_names`), wallpaper picker styles (`classic`, `grid`, `gallery`) + Wallhaven search, local `christmas.json` & lockscreen preset support, and `serpantinumd --vulkan`.
  - **Fork Exclusions & Preserved Architecture**: Excluded upstream online Community Presets (`serpantinum.dev` / `presets-worker` / `serpantinum://preset/` / Share export / Community tab & banner), `WhatsNew` popup, `DailyPing` / telemetry UI, `packaging/aur`, Ko-fi links, and upstream `shell-wallpapers` archive downloader; kept Selion's 3D weather orbit in `CalendarPopup.qml` (`--ours` + `NoteReminders` day dots), recursive `showSelionWallpapers` indexing & `wallpapers` branch, hardware-gated system toggles, `Notes.qml` width/edge-transition fixes, `nouveau` cursor & font fallback rules, and 25-locale key parity.
- **Display / Single-Monitor & All-Disabled-Monitors Fail-Safe Recovery** (`monitor_manager.py`, `monitors_detector.py`, `bin/serpantinumd`, `Compositor.qml`, `DisplayMainState.qml`, `monitor_layout_test.py`):
  - Added `monitor_manager.py ensure-active` and startup/live recovery so if secondary monitors were disabled in Settings and the previously active monitor was unplugged (either before reboot or live while logged in), or all remaining physically connected outputs are disabled, a connected output (prioritizing internal laptop panels `eDP-`/`LVDS-`/`DSI-`, then origin `(0, 0)` / natural connector order, cross-checked against `/sys/class/drm/card*-*/status`) is automatically re-enabled at `(0, 0)` with validated/preferred mode across all 6 compositors (`Hyprland`, `Sway`, `Niri`, `MangoWC`, `DriftWM`, `Umbriel`) and persisted to both compositor config and `settings.json` without interfering with idle DPMS blanking.
  - Wired `ensure-active --wait 1.5` into `bin/serpantinumd` before launching Quickshell (immediate exit when an active monitor already exists) plus zero-screen debounce, `Hyprland.rawEvent` output listeners, and `zeroScreensWatchdog` (active only while `_screenCount === 0`) in `Compositor.qml` with Settings resync in `DisplayMainState.qml`.
  - Fixed `monitors_detector.py` handling of empty `umbriel outputs --json` lists when all Umbriel outputs are disabled and DRM fallback `powerEnabled` status, fixed `apply_power_driftwm()` to persist enabled state/position to `driftwm/config.toml` before `reload-config`, and added fail-safe recovery unit tests in `install/tests/monitor_layout_test.py`.

### 2.9.1.39

- **Notes & QuickActions / Fix Collapsed List Width & Left-Edge Clipping Over Time** (`Notes.qml`, `NotesFace.qml`, `Floating.qml`, `note_reminders_test.py`):
  - Replaced mutually-exclusive conditional `anchors.left`/`anchors.right` bindings combined with explicit `width:` on `mainListView`, `editorCard`, and `reminderPicker` in `Notes.qml` with explicit `x:` alignment, preventing Qt6 `QQuickAnchors` from permanently stripping `width` bindings to `-8px` when `Floating` cycles `activeEdge` while collapsed.
  - Clamped `contentLoader` geometry (`Math.max(0, ...)`) in `Floating.qml` and `orientedRoot` in `Notes.qml` so warming lazy tabs while collapsed never feeds negative dimensions into child layouts.
  - Bounded `emptyCol` width (`width: parent.width` inside `Math.max(0, parent.width - s(40))`) in `Notes.qml` and `NotesFace.qml` so empty-state text wraps cleanly inside the panel, and gated `reminderDrawerClip` on `bottom`/`top` edges behind `sideDrawerReveal` when `reminderPickerOpen` is closed.
  - Added a Qt6 `qml6` edge-cycling regression test (`test_notes_edge_transitions_preserve_width_and_empty_wrapping`) in `install/tests/note_reminders_test.py`.

### 2.9.1.38

- **GPU / Fix Blinking & Disappearing Cursor on `nouveau` Across All Compositors** (`gpu-env.lua`, `general.lua`, `gpu_env.py`, `umbriel/config.toml`, `umbriel/gpu-env-auto.toml`, `gpu_env_test.py`):
  - Fixed unreachable `hybrid-amd-nouveau` detection branch (evaluated `has_amd` before `has_nouveau`) and ignored `GPU_SETUP=unknown` env overrides in both `compositors/hyprland/default/gpu-env.lua` and `src/scripts/system/gpu_env.py`.
  - Enabled software cursors for `nouveau-only`, `hybrid-intel-nouveau`, and `hybrid-amd-nouveau` (without injecting proprietary NVIDIA environment variables): set `_G.SELION_GPU_NO_HW_CURSOR = true` in `gpu-env.lua` with `use_cpu_buffer = 2` in `general.lua` for Hyprland, and set `no_hardware_cursors = True` + `WLR_NO_HARDWARE_CURSORS=1` in `gpu_env.py`.
  - Extended `apply_gpu_env()` to enforce software cursors natively across non-wlroots / Wayland compositors alongside Sway (`environment.d`) and MangoWC (`gpu-env-auto.conf`): Niri (`debug { disable-cursor-plane }` in `gpu-env-auto.kdl`), DriftWM (`[backend] disable_hardware_cursor = true` in `driftwm/config.toml`), and Umbriel (`[input.cursor] hardware_cursor = false` in `gpu-env-auto.toml`), verified with real compositor config validators, Lua runtime checks, and expanded unit tests in `install/tests/gpu_env_test.py`.

### 2.9.1.37

- **Fonts / Technical & Window Symbols Fallback (`⎯`, `❐`, `⤬`), Coding Monospace Mapping & Stale Rule Cleanup** (`59-selion-fallbacks.conf`, `deploy.sh`, `dnf.sh`, `fonts_install_test.py`):
  - Added `Noto Sans Symbols 2`, `Noto Sans Math`, and `Noto Sans Symbols` to `59-selion-fallbacks.conf` across `sans-serif`, `system-ui`, `serif`, and `monospace`, mapped coding families (`Adwaita Mono`, `JetBrains Mono`, `JetBrainsMono Nerd Font`, `Iosevka Nerd Font`) to `monospace` before `60-latin.conf`, and bound base/regional/symbol fallback lists strongly so `DejaVu` `lang=en` and `FreeMono` `spacing=mono` do not shadow `Noto Sans Math` (`⎯` `U+23AF`, `⤬` `U+292C`), `Noto Sans Symbols 2` (`❐` `U+2750`), or regional scripts (`Noto Sans Arabic`).
  - Fixed `deploy.sh` fontconfig deployment to also remove stale `66-selion-fallbacks.conf` inside `$TARGET_BASE/src/assets/fontconfig` before linking system-wide rules.
  - Added Fedora Noto symbol/math packages (`google-noto-sans-symbols-fonts`, `google-noto-sans-symbols-2-fonts|google-noto-sans-symbols2-fonts`, `google-noto-sans-math-fonts`) to `pm/dnf.sh` and live `fc-match` regression assertions in `fonts_install_test.py`.

### 2.9.1.36

- **Installer / Fix `set -e` Step 11 Failure, GitHub API 403 Fallback & Arabic Font Priority** (`ski.sh`, `deps.sh`, `audio.sh`, `gamma.sh`, `core.sh`, `dnf.sh`, `void.sh`, `deploy.sh`, `59-selion-fallbacks.conf`):
  - Fixed `_ski_upsert_portal_kv()` and `ski_set_dock_entry()` in `ski.sh` returning exit status `1` on existing portal keys or empty dock rewrites under `step_runner.sh`'s `set -e` (`Step 11: Initialize settings and services`).
  - Added shared `github_latest_release_json()` in `deps.sh` (used across `ski.sh`, `audio.sh`, `gamma.sh`, `core.sh`, `dnf.sh`, `void.sh`) that transparently falls back from `api.github.com` `403` rate limits to `github.com/<repo>/releases/latest` + `expanded_assets/<tag>`.
  - Moved `selion-fallbacks.conf` priority from `66-` to `59-` (before `60-latin.conf`, cleaning stale `66-selion-fallbacks.conf` in `deploy.sh`) so `Noto Sans Arabic` takes precedence over `DejaVu Sans` for `sans-serif:lang=ar`.

### 2.9.1.35

- **Fonts / Multi-Script, CJK, Nerd Symbols & Emoji Fallback** (`deps.sh`, `tui.py`, `pacman.sh`, `dnf.sh`, `void.sh`, `portage.sh`, `deploy.sh`, `66-selion-fallbacks.conf`, `75-twemoji.conf`, `fonts_install_test.py`):
  - Added core cross-distro font packages (`noto-fonts`, `noto-fonts-cjk`, `noto-fonts-emoji`, `ttf-dejavu`, `ttf-liberation`, `ttf-jetbrains-mono`) across `REQUIRED_PKGS`, `DEFAULT_REQUIRED_PKGS`, and all four package manager backends (`pacman`, `dnf`, `xbps`, `portage`), plus Arch `ttf-nerd-fonts-symbols-mono`, Fedora script subpackages (`arabic`, `armenian`, `devanagari`, `hebrew`, `thai`, `georgian`, `mono`), Void `JetBrainsMono` Nerd Font release install, and Gentoo `media-fonts/symbols-nerd-font`.
  - Eliminated tofu boxes (`□`) in Settings -> Language (`한국어`, `日本語`, `简体中文`, `繁體中文`), broken Arabic/Persian `FreeMono` fallbacks, and blank regional flag/emoji rendering by adding `66-selion-fallbacks.conf`, preserving `Noto Color Emoji` fallback behind `Twitter Color Emoji` in `75-twemoji.conf`, and deploying bundled `SymbolsNerdFontMono-Regular.ttf` system-wide in `install_fonts()`.
- **Portals / Wayland ScreenCast & Window Picker Support** (`deps.sh`, `ui.sh`, `tui.py`, `dnf.sh`, `void.sh`, `portage.sh`, `ski.sh`, `portals_install_test.py`):
  - Added explicit `xdg-desktop-portal` plus automatic per-compositor ScreenCast backends via `compositor_portal_packages()` (`xdg-desktop-portal-hyprland` for Hyprland, `xdg-desktop-portal-gnome` for Niri, `xdg-desktop-portal-wlr` + `slurp` for Sway/MangoWC/DriftWM) across `deps.sh`, `ui.sh`, `tui.py`, and all PM backends.
  - Fixed `ski_set_portal_preference()` in `ski.sh` to write `default=gtk` in `portals.conf` and per-compositor `*-portals.conf` files so enabling `ski` as `FileChooser` never shadows compositor `ScreenCast` routing.

### 2.9.1.34

- **Display / Brightness DDC Serialization & OSD Fixes** (`Brightness.qml`, `SystemPanel.qml`, `OsdController.qml`, `Draggable.qml`, `brightness_osd_test.py`):
  - Serialized `serpantinum-core brightness set` calls through a single `Process` (`setProc`) with `_pendingPercent` coalescing instead of spawning overlapping `Quickshell.execDetached` DDC writes every `120ms`, and guarded `watcher`/`refreshProc` against stale intermediate readbacks while a write is active.
  - Added silent refresh support (`Brightness.refresh(true)` and `suppressNextOsd`) so opening `SystemPanel` or polling DDC brightness every 10s syncs the slider quietly without popping up the brightness OSD.
  - Added `onCanceled` drag reset in `Draggable.qml` so canceled pointer grabs release `isDragging` and notify `dragFinished()` cleanly.
  - Added static QML and `qmllint` regression checks (`install/tests/brightness_osd_test.py`).

### 2.9.1.33

- **Power Management / Fix Desktop Freeze on `power-saver`** (`apply-power-profile.sh`, `battery`, `PowerTab.qml`, `SystemPanel.qml`, `Shell.qml`, `serpantinumd`, `99-serpantinum-power`, `deploy.sh`):
  - Added unified `hardware_profile()` detection (`laptop` vs `desktop`, checking `BAT*`/`macsmc-battery`/`scope != Device`, DMI `chassis_type`, and `/proc/acpi/button/lid`) in both `battery` and `apply-power-profile.sh`.
  - Strictly blocked laptop-only power optimizations (PCIe ASPM `powersupersave`, PCI runtime PM `auto`, USB autosuspend, `vm.laptop_mode`, `vm.dirty_writeback_centisecs`, `nmi_watchdog=0`, audio/Wi-Fi/Bluetooth power saving, `ryzenadj` 10W cap, backlight fading, and refresh rate downclocking) on desktop hardware and desktop monitors.
  - Changed aggressive laptop defaults (`bus_device_pm`, `storage_kernel_pm`, `bluetooth_sleep`) to `false` opt-in, added unsafe PCI device class/downstream-child/`d3cold_allowed=0` exclusions and child `*/bInterfaceClass` USB HID protection, added runtime pre-saver state snapshot/restore + `flock` serialization, and restricted DriftWM background shader toggling to `[background]` only when saver disabled it.
  - Tightened `/etc/sudoers.d/99-serpantinum-power` exclusively to `/usr/local/bin/apply-power-profile.sh` with `visudo -cf` validation in `deploy.sh`, and removed redundant D-Bus race in `SystemPanel.qml`/`Shell.qml`.
- **Config / Atomic `settings.json` Locking & Backup Recovery** (`config.sh`, `caching.sh`, `monitor_manager.py`, `Config.qml`, `install/modules/config.sh`):
  - Added shared `flock` (`settings.json.lock`), atomic temp+rename writes, automatic `.bak` backup/recovery across shell, Python, and Quickshell writers, and fixed `Config.qml` `Component.onDestruction` not to overwrite `settings.json` before `dataReady` or when idle.
- **Wallpapers / Updated Collection (143 Wallpapers)** (`wallpapers` branch, `README.md`, `SELION_CHANGES.md`):
  - Added 13 new curated wallpapers processed through `wallpapers.sh` (downscaled >4K, lossless optimized, renumbered 1..143) and updated the rice wallpaper catalog (`README.md`).
- **Tests** (`power_profile_test.py`, `settings_atomic_test.py`, `deploy.sh`):
  - Added fake-sysfs desktop/laptop power regression tests and multi-writer `settings.json` concurrency/recovery tests, plus explicit executable permissions for `battery` across differential updates.

### 2.9.1.32

- **Notes & Reminders / Scheduled Alerts & Popout Notifications** (`NoteReminders.qml`, `NoteReminderPicker.qml`, `NoteReminderPopup.qml`, `Notes.qml`, `NotesFace.qml`, `NotesFormat.js`):
  - Implemented persistent scheduled note reminders with interactive datetime picker, automatic timer monitoring, and rich native notification popups.
  - Clicking a reminder notification focuses the time dashboard and opens the associated note in read/preview mode.
  - Fixed control bar selection button flicker and opacity transitions when opening date filter.
  - Added subtle dimming styling for adjacent-month dates in calendar picker dropdowns.
- **Alerts / Government Warnings Localization** (`GovAlerts.qml`, `GovAlertsLib.js`, language JSON files):
  - Added full multi-language localization for national security and weather alerts across 27 supported languages with verified translation fallbacks.
- **GPU Driver Detection / Nouveau & NVK Open Stack Support** (`install/modules/pm/pacman.sh`, `gpu_env_test.py`):
  - Added automatic detection for active `nouveau` kernel module in Arch Linux installer module.
  - Dynamically provisions open-source `vulkan-nouveau` and `lib32-vulkan-nouveau` (NVK) when running on Nouveau, avoiding proprietary `nvidia-utils` collisions.
- **Bluetooth / Device Type Icon Matching** (`BtDeviceIcons.js`, `BtFace.qml`):
  - Enhanced peripheral icon detection across Bluetooth audio and input devices.

### 2.9.1.31

- **Screenshot / Fix QR Scan Toolbar Icon** (`ScreenshotOverlay.qml`):
  - Replaced the unbundled CJK character `"⿻"` (`U+2FFB`) on the QR scan toolbar button with the Nerd Font `md-qrcode_scan` glyph `"󰐳"` (`U+F0433`) present in `SymbolsNerdFontMono-Regular.ttf`, preventing fallback rendering as an unrecognized symbol.

### 2.9.1.30

- **UI / Restore Smooth Vector Text Rendering** (`Shell.qml`, `Runner.qml`, `ClockFaceLockscreen.qml`):
  - Removed the global `NativeTextRendering` pragma introduced in `v2.9.1.29`, which rasterized fonts at `1x` pixel grids and made text jagged/aliased across scaled Lockscreen and translucent UI panels.
  - Preserved all non-text sharpness improvements from `v2.9.1.29` (integer bar/tray pixel snapping, `1:1` DPR icon and `BoundedImage` decoding without `mipmap` blur, and native-resolution scaled Lockscreen images/masks).

### 2.9.1.29

- **UI / Global Text & Icon Crispness** (`Shell.qml`, `Runner.qml`, `ClockFaceLockscreen.qml`, `BarLayout.qml`, `BarModule.qml`, `TrayFace.qml`, `Launcher.qml`, `Default.qml`, `NotificationBox.qml`, `Polkit.qml`, `AvatarPreview.qml`, `MusicCover.qml`, `BoundedImage.qml`):
  - Enabled Quickshell `NativeTextRendering` in `Shell.qml` and `Runner.qml` so UI text and icon glyphs across the shell render grid-snapped via native FreeType hinting instead of soft SDF atlases, while keeping `Text.QtRendering` on large scaled numerals in `ClockFaceLockscreen`.
  - Rounded bar module coordinates and group container bounds cleanly to integer pixels (`BarLayout.qml`, `BarModule.qml`) and switched compact `TrayFace` icon size from `15` to `14` to eliminate subpixel horizontal/vertical smear on tray icons and bar text.
  - Changed `BoundedImage` `decodeStep` from `128` to `1` for exact `1:1` DPR decoding, and removed `mipmap: true` plus forced minimum/oversampled sizes (`48`/`64` and `* 2`) from notification icons (`Default`, `NotificationBox`), launcher icons (`Launcher`), `Polkit`, `AvatarPreview`, and `MusicCover`.
- **Lockscreen / Native-Resolution Scaled Images & Masks** (`LockDashboard.qml`, `LockClock.qml`, `LockLayoutView.qml`, `LockAvatarElement.qml`, `ImageBox.qml`, `ImageFaceBase.qml`):
  - Propagated `LockDashboard`/`LockClock` `fit` scaling (`renderScale`) into `LockLayoutView`, `LockAvatarElement`, `ImageBox`, and `ImageFaceBase` so `BoundedImage` decoding, offscreen `MultiEffect` source layers, and rounded/circle masks render at full native display resolution (`2560x1440` instead of upscaling `1920x1080` FBO textures by `1.3333x`).

### 2.9.1.28

- **UI / Image Sharpness & Crisp Tray Icons** (`BoundedImage.qml`, `TrayFace.qml`, `TrayBase.qml`, `DockAppMenu.qml`, `DockTab.qml`, `SearchableListPicker.qml`, `Wellbeing*.qml`, `MediaFace.qml`, `MusicFace.qml`, `MusicFaceRound.qml`):
  - Restored `BoundedImage` default `mipmap: false` and restricted the `1.8x` `PreserveAspectCrop` decode headroom to explicit `mipmap: true` callers so avatars, cards, and UI images remain sharp without trilinear blur, while keeping `mipmap: true` explicitly on playing-track covers (`MediaFace`, `MusicFace`, `MusicFaceRound`).
  - Removed `mipmap: true` and the fractional `1.15x` decode/FBO scaling from `TrayFace` so panel tray icons map pixel-accurately at `1x` and HiDPI scale factors.
  - Removed unnecessary `mipmap: true` from `1:1` DPR-matched UI/menu icons across tray popouts, dock app menu, dock settings, searchable list pickers, and Wellbeing views, matching `sourceSize` to inner padded dimensions.
- **Lockscreen & Image Widgets / Pixel Art Mode** (`BoundedImage.qml`, `ImageFaceBase.qml`, `ImageBox.qml`, `LockAvatarElement.qml`, `WidgetRegistry.qml`, `LockElementRegistry.qml`, locale files):
  - When `smooth: false`, `BoundedImage` now resets `sourceSize` to native pixel dimensions (`Qt.size(0, 0)`) and disables `antialiasing`/`mipmap` for both static and animated images.
  - Added a `pixelArt` (`Pixel art`) toggle in the redactor settings for `"image"` widgets (desktop & lockscreen `widget:image`) and lockscreen `"avatar"` elements, disabling bilinear/mipmap filtering across `BoundedImage` and `MultiEffect` while keeping smooth rounded mask edges intact.

### 2.9.1.27

- **Display & Settings UI / Natural Alphabetical Monitor Ordering** (`monitors_detector.py`, `Compositor.qml`, `DisplayMainState.qml`, `DisplayWidgetsState.qml`, `MonitorSelector.qml`, `BarModulesSettings.qml`):
  - Added shared natural case-insensitive monitor sorting (`monitor_sort_key` / `sort_monitors` in Python; `Compositor.compareMonitorNames` / `Compositor.sortMonitors` in QML) so outputs always appear in predictable alphabetical and numeric order (`DP-1`, `DP-2`, `DP-10`, `eDP-1`, `HDMI-A-1`, `HDMI-A-2`, ...) regardless of compositor IPC or DRM probe order.
  - Applied consistently across **Settings → Display** (cards, 2D stage fallback ordering, and DRM connector fallback), **Settings → Display → Desktop Widgets**, **Settings → Bar → Placement**, **Settings → Bar → Modules → Workspaces**, and the shared `MonitorSelector` (including Wallpaper Picker).
  - Added unit tests in `install/tests/monitor_layout_test.py` covering natural alphabetical ordering across connector types, unsorted compositor/DRM outputs, and shared QML sort helper usage.

### 2.9.1.26

- **Theming / Ski Config Preservation** (`sync_compositor_theme.py`, `migrate.sh`):
  - Switched Ski `~/.config/ski/settings.json` opacity synchronization to `_config_home()`, `_apptheme_lock`, and `_atomic_write_if_changed`, and skipped writing altogether when `opacity` already matches `ski_opacity` so Selion updates and theme syncs no longer truncate `settings.json` under `ski`'s live `inotify` watcher.
  - Added `ski` to `backup_managed_configs` so `~/.config/ski` is backed up alongside other managed configs during updates.
  - Added `install/tests/ski_theme_sync_test.py` covering concurrent syncs with continuous reader checks, idempotent no-op writes, `XDG_CONFIG_HOME`, and malformed JSON safety.

### 2.9.1.25

- **Display / Contiguous Snapping & Stationary Guides** (`DisplayMainTab.qml`):
  - Enforced contiguous monitor touching on release: if a monitor is dropped detached in empty space or overlapping, it smoothly glides (`320ms OutQuint`) to flush-touch the nearest edge of its closest neighbor (maintaining at least a usable cursor bridge across shared edges, including multi-monitor 3+ cluster connectivity).
  - Fixed snap guide lines jumping/flying across the canvas (`0` reset + `Behavior on x/y` slide): guide lines now preserve their aligned edge coordinate and extent during fade-out and appear/disappear strictly in place between the aligned displays.

### 2.9.1.24

- **Display / Smooth Dragging**: Fixed display tiles jumping during 2D drag (`DisplayMainTab.qml`, `monitors_detector.py`):
  - Moved drag tracking to a fixed `stageCanvas`-space `MouseArea` (`stageDragArea`) so hover/drag scale animations and tile movement never feed back into `mapToItem` pointer deltas.
  - Tightened magnetic snapping threshold (`~6px` visual tolerance with proximity filtering for flush edges) and committed `applyMonitorLayout` before ending drag mode to prevent single-frame snapback flicker.
  - Preserved saved coordinates for disabled Hyprland monitors across reloads.

### 2.9.1.23

- **Display / 2D Diagram**: Removed the redundant `ON` / `OFF` pill badge from 2D monitor tiles (`DisplayMainTab.qml`), keeping clean centered coordinates while disabled monitors remain clearly indicated by their muted fill and neutral gray frame.

### 2.9.1.22

- **Display / Animations, Monitor Power Toggle & Disabled State**:
  - Updated **2D Displays Arrangement** (`DisplayMainTab.qml`) and monitor cards (`DisplayMonitorCard.qml`) to match Serpantinum's native animation language (`OutQuint` spatial glides, hover/press/release tactile `GlassFill` + `scale` micro-bounce, `OutExpo` release flash, smooth `InOutCubic` collapsible wrappers, and fading snap guides).
  - Fixed **Enable this monitor** (`DisplayMainState.qml`, `Compositor.qml`, `monitor_manager.py`, `monitors_detector.py`) across all 6 Wayland compositors with `set-power`: added `hyprctl eval 'hl.monitor(...)'` support for Hyprland `0.57+` (preserving `(x, y)` coordinates across disable/enable transitions), fixed Mango `wlr-randr --off/--on` / `disable_monitor` / `disable:1` rules, fixed Umbriel disabled output recovery and `enabled = false` TOML persistence, preserved disabled monitor dimensions across Hyprland/Sway/Niri/wlr-randr, and prevented disabling the sole remaining active screen.
  - Added clear neutral gray frame styling (`OFF` badge and muted tile styling) for disabled monitors on the 2D diagram and smoothly collapsed all settings rows below **Enable this monitor** when powered off.

### 2.9.1.21

- **Display / 2D Arrangement & Multi-WM Positioning**:
  - Replaced equal-size side-by-side display tiles in **Settings → Display** with an interactive proportional 2D stage (`DisplayMainTab.qml`, `DisplayMainState.qml`):
    - Each display tile renders proportionally to its true logical dimensions (`width / scale × height / scale`, swapping axes automatically on `90°`/`270°` rotation) under a shared viewport scale.
    - Enabled drag-and-drop 2D repositioning with magnetic edge/center snapping guides, non-overlapping collision push-out, origin `(0, 0)` normalization, and serialized IPC queueing across live applies.
    - Changing scale or resolution/orientation preserves flush sibling monitor placement and coordinates cleanly.
  - Added full 2D position (`x`, `y`, `transform`) detection in `monitors_detector.py` and atomic `set-layout` + coordinate-preserving `set` persistence across all 6 Wayland compositors in `monitor_manager.py`: **Hyprland** (`monitors.lua`), **Sway** (`monitors`), **Niri** (`monitors.kdl`), **Mango** (`monitors.conf`), **DriftWM** (`config.toml`), and **Umbriel** (`monitors.toml`).
  - Hardened live compositor disambiguation against stale sockets left behind after session switches and prioritized full compositor output lists (including virtual outputs) on Umbriel.
  - Added localized drag hint string across all 25 language files (`guide.display.layout_drag_hint`) and unit tests in `install/tests/monitor_layout_test.py`.

### 2.9.1.20

- **Display / Blue Light Schedule**: Added symmetric 10-second smooth mired fade-out back to `6500 K` (followed by clean `reset`) when leaving scheduled night hours or switching into schedule mode during daytime, preserving live on-screen Kelvin continuity if a transition is interrupted mid-fade (`Gamma.qml`).

### 2.9.1.19

- **Display / Settings UI**: Grouped **Automated schedule** and its expandable **Active hours** range slider inside a unified `SettingsBlob` card (matching Weather's Quiet hours layout with a seamless divider and unified glass background).

### 2.9.1.18

- **Display / Blue Light Schedule**: Replaced solar sunset/sunrise calculation with an interactive 1-hour `TimeRangeSlider` (`22:00 – 05:00` default) under **Automated schedule** and kept the **Color temperature** slider visible to configure the target nighttime strength:
  - Effects remain disabled (`reset` / `6500 K`) outside the chosen active hours, and moving the temperature slider during daytime updates the stored schedule target without lighting up the screen.
  - Entering the scheduled window (or enabling schedule inside active hours) smoothly animates color temperature in mireds over 10 seconds to the slider's target Kelvin via `Gamma.qml`, while dragging the slider inside active hours updates live immediately.
  - Updated Settings Display labels across all 25 language files (`src/assets/languages/*.json`).

### 2.9.1.17

- **UI / Rounded Masks**: Fixed square corner regression introduced in `2.9.1.16` by updating `maskThresholdMin` from `0.0` to `0.5` (`maskSpreadAtMin: 1.0`) across all 14 `MultiEffect` rounded mask sites (`MediaFace`, `MusicCover`, `MusicPopup`, `ImageBox`, `MusicFace`, `MusicFaceRound`, `MusicFaceLyrics`, `Screenshot`, `LockBackgroundPreview`, `AvatarPreview`, `SettingsPresetCard`, `WidgetPresetCard`, `FingerprintEnrollPopup`, `WallpaperPicker`), preserving full anti-aliased corner curvature without stair-stepping while keeping mipmapped thumbnails sharp.

### 2.9.1.16

- **UI / Rendering & Anti-Aliasing**: Fixed pixelated small album art thumbnails, jagged rounded mask corners, and blurry HiDPI icons:
  - Enabled trilinear `mipmap` filtering in `BoundedImage.qml` (up to `2048px`) and ensured aspect-cropped small previews decode with sufficient vertical/horizontal headroom for `16:9` artwork.
  - Enabled continuous alpha smoothing on `MultiEffect` rounded masks (`maskThresholdMin: 0.0`, `maskSpreadAtMin: 1.0`, `antialiasing: true`, `layer.smooth: true`) across `MediaFace`, `MusicCover`, `ImageBox`, `MusicFace*`, `Screenshot`, `MusicPopup`, `LockBackgroundPreview`, `AvatarPreview`, `SettingsPresetCard`, `WidgetPresetCard`, `WallpaperPicker`, and `FingerprintEnrollPopup` (including HiDPI `layer.textureSize` scaling on bar/cover thumbnails and missing `layer.enabled: true` on `Screenshot.qml`).
  - Added `Screen.devicePixelRatio`-scaled `sourceSize`, `smooth: true`, and `mipmap: true` on tray, menu, launcher, notification, and wellbeing icons (`TrayFace`, `TrayBase`, `DockAppMenu`, `Launcher`, `Default`, `NotificationBox`, `WellbeingHeader`, `WellbeingMetric`).
- **Diagnostics & Stability Cleanup**:
  - Resolved `PowerTab` `hasPowerSaverOptions` binding loop, `Weather` singleton `Item.data` property conflict (`Singleton` default `children`), `SideMusicPopout` inverted center anchor axes, missing `printErrors: false` on optional `FileView` caches (`Launcher`, `ScreenshotOverlay`, `RedactorWorkspace`), `Wallpaper.wallpaperDir` `~/`/`file://` expansion, `Connectivity` guards when Wi-Fi/BT hardware is absent, and Python `ResourceWarning` on detached reload commands in `apptheme.py`.
  - Resolved all fixable `qmllint` warnings across QML components (330 unused imports, 108 block-scoped `var`s, 58 `id-shadows-member`, real `Quick.layout-positioning` items, `duplicate-property-binding`, `Quick.property-changes-parsed`, `Quick.anchor-combinations`, `signal-handler-parameters`, `incompatible-type`, `confusing-expression-statement`, `multiline-strings`).

### 2.9.1.15

- **Upstream Merge (`a60765c0..a26b3411`)**: Merged upstream Serpantinum architecture updates, including `ShellRouter`, `ShellOverlayWindow`, `HostedPanel`, `SurfaceRegistry`, `Compositor`, `Connectivity`, `Brightness`, `WallpaperCarousel`, liquid glass morph workspaces, lazy-loaded overlays, async app-icon fallback badges, and localized calendar month/weekday formatting:
  - **DriftWM & Compositor Unification**: Wired `driftwm` into `Compositor.qml` (`detectedName` + socket/process fallback probe, workspace state/focus, `wlopm` DPMS, `wlr-randr` output toggle, and `DriftState` layout switching with `hyprctl switchxkblayout all next`), preserving the `v2.9.1.14` `DriftState`/`KeyboardLayout` EN/RU layout fix and decoupled `Scaler.uiScale`.
  - **Dashboard & Scaling Integration**: Adapted the 3D orbital `CalendarPopup` to `Dashboard` (`vertical` sidebar layout, per-corner radii, and `backgroundColor`) and applied `Scaler.s()` scaling to `SurfaceRegistry.barThickness` and `barInset`.
  - **Fork Exclusions & Feature Preservation**: Stripped upstream `DailyPing`/`GeneralTelemetrySection` telemetry and `packaging/aur`; unified recursive `showSelionWallpapers`-aware listing across `WallpaperPicker`, `Wallpaper.shuffle`, and `WallpaperCarousel`; kept `SystemInfo` backlight and `fprintd` hardware probing, `Polkit` fingerprint prompt, hardware-adaptive UI hiding across Settings/SystemPanel/OSD/Lockscreen, `applyEffectsToWindows`, `Nathant16/Selion-dots` updater/telemetry routes, and full 25-locale parity.

### 2.9.1.14

- **DriftWM / Keyboard Layout Sync**: Fixed inverted EN/RU layout indicator on the bar under `driftwm`:
  - Connected `onKeyboardLayoutChanged()` for `DriftState` in `KeyboardLayout.qml` (matching Niri and Sway).
  - Updated `DriftState.handleDriftState` to commit `keyboardLayout` before `shortKeyboardLayout` and `keyboardReady`, preventing `onShortKeyboardLayoutChanged` from reading the previous layout during switches.

### 2.9.1.13

- **Theming / Telegram & AyuGram**: Restored built-in `telegram` app preset (`Telegram / AyuGram`) with detection for `AyuGram` / `AyuGramDesktop`, `telegram-desktop`, `64gram-desktop`, `kotatogram-desktop`, and `materialgram`, generating `serpantinum.tdesktop-palette` for both `$XDG_CONFIG_HOME/telegram-desktop/themes/` and client data folders (`$XDG_DATA_HOME/AyuGramDesktop/themes/`, `$XDG_DATA_HOME/TelegramDesktop/themes/`).

### 2.9.1.12

- **Lyrics / NetEase Credits Cleanup**: Automatically filtered NetEase CJK metadata header lines (`作词 : ...`, `作曲 : ...`, `编曲 : ...`, etc.) in `LyricsMatch.js` (`normalizeLyricsList`), removing `▯▯ : Artist` credit lines cleanly without needing CJK fallback fonts.

### 2.9.1.11

- **Lyrics / Fullwidth Punctuation Fix**: Normalized fullwidth ASCII characters (`\uFF01`–`\uFF5E`, `\u3000`, `【】`, e.g. NetEase `（Word）` -> `(Word)`) in `LyricsMatch.js` and `Lyrics.qml` (`applyLyrics`) and avoided spurious inner spaces after opening brackets in word-by-word active lines, eliminating missing-glyph boxes (`▯`) on systems without CJK fallback fonts.

### 2.9.1.10

- **Theming / Spotify (Spicetify)**: Restored built-in `spicetify` app theme support (`Spotify (Spicetify)` in Settings -> Theme -> Themed apps):
  - Added `~/.spicetify` to `EXTRA_BIN_DIRS` in `apptheme.py` so user-local Spicetify installs are detected automatically.
  - Renders `Themes/Serpantinum/color.ini` and `Themes/Serpantinum/user.css` and cleanly toggles `[Setting]` (`current_theme`, `color_scheme`, `inject_css`, `replace_colors`) in `spicetify/config-xpui.ini` with full restore on disable.
  - Safely runs `spicetify apply -q -n` only when `[Backup]` exists and `spotify_path/Apps` is writable by the user — never touching system `/opt/spotify`, `~/.config/spotify`, or custom launcher wrappers, and never interrupting or auto-launching Spotify.

### 2.9.1.9

- **Updater / Sudo Prompt Fix**:
  - Scrubbed leaked installer environment variables (`SUDO_PROMPT`, `SERP_FAILED_PKGS_FILE`, `PROJECT_ROOT`, `MODULES_DIR`, version/state variables) when restarting `serpantinumd` (`daemons.sh`, `bin/serpantinumd`), in `AboutTab.qml`, and at the entry of `install/install.sh`, preventing raw `[serpantinum-sudo] ` prompts from leaking into desktop shells and updater terminals.
  - Updated `bootstrap_installer_deps` in `install/modules/deps.sh` to verify unresolved `PM_BOOTSTRAP_TOOLS` entries (such as `pciutils`, `fontconfig`, `base-devel`) via `pm_missing_pkgs` instead of relying solely on `command -v`, avoiding unnecessary `sudo` prompts before the TUI launches on updates while still preparing repos inside `install_dependencies`.

### 2.9.1.8

- **Theming / Antigravity IDE Support**: Added built-in `antigravity` app theme definition in `src/assets/matugen/apps/antigravity/` (`Antigravity` under `editors` in Settings -> Theme -> Themed apps), targeting both `$XDG_CONFIG_HOME/Antigravity IDE/User/settings.json` (`antigravity-ide`) and `$XDG_CONFIG_HOME/Antigravity/User/settings.json` (`antigravity`) with full Material palette + chat panel (`chat.*`, `inlineChat*`) color customizations.

### 2.9.1.7

- **Display / Fullscreen Stabilization (All Compositors)**: Eliminated screen blanking, flicker, and washed-out colors when maximizing or fullscreening Electron/Chromium apps (`antigravity-ide`), browsers, or media players on HDR/VRR-capable monitors:
  - **Hyprland**: Disabled automatic fullscreen HDR mode switching (`cm_auto_hdr = 0`), DisplayPort content-type OSD switching (`send_content_type = false`), hardware KMS CTM bypass (`non_shader_cm = 0`), and `direct_scanout = 0` under `render`, while preserving desktop sRGB color management and setting `__GL_VRR_ALLOWED = "0"` for proprietary NVIDIA.
  - **Niri**: Added `debug { disable-direct-scanout; keep-max-bpc-unchanged }` in `default/general.kdl`.
  - **Sway**: Enforced `adaptive_sync off`, `render_bit_depth 8`, and `allow_tearing no` in `default/monitors` and `monitor_manager.py`, plus `WLR_SCENE_DISABLE_DIRECT_SCANOUT=1` via `environment.d/20-wlroots-display.conf`.
  - **Mango**: Disabled `allow_tearing=0` in `default/general.conf` and added `env=WLR_SCENE_DISABLE_DIRECT_SCANOUT,1` in `default/gpu-env.conf`.
  - **Umbriel**: Configured `[output."*"]` (`direct_scanout = false`, `hdr = "off"`, `vrr = "disabled"`, `bit_depth = 8`, `tearing = false`) in `config.toml` and `monitor_manager.py`, plus `WLR_SCENE_DISABLE_DIRECT_SCANOUT = "1"`.
  - **DriftWM**: Added `[backend] disable_direct_scanout = true` in `config.toml`.

### 2.9.1.6

- fix(installer,ipc): clear `SERPANTINUM_INSTALLER`, `SERPANTINUM_DIR`, `MAIN_QML`, `QS_DIR`, `I18N_DIR`, and `QS_*_DIR` overrides in `restart_serpantinumd_if_running()` (`install/modules/daemons.sh`), `bin/serpantinumd`, and `bin/serpantinum` (and preserve explicit `MAIN_QML`/`QS_DIR` in `src/scripts/caching.sh`), so updating live never leaves `quickshell` running from `~/.cache/serpantinum-installer/src/quickshell/Shell.qml` and breaking `serpantinum` IPC keybindings
- feat(kitty,deploy): extract shared `has_laptop_battery()`, `has_lid_or_laptop_chassis()`, and `is_laptop_hardware()` helpers in `install/modules/deploy.sh`, automatically scaling default Kitty `font_size` to `12.0` on desktop PCs (one-time migration from `15.0` guarded by `kitty_desktop_scale_migrated` so custom edits are preserved) while keeping `15.0` on laptops
- test: verify desktop vs laptop Kitty scale rules in `install/tests/kitty_theme_sync_test.py` and verify installer-env sanitization plus full sandbox teardown across `WAYLAND_DISPLAY` switches in `install/tests/daemon_singleton_test.sh`

### 2.9.1.5

- fix(fingerprint): probe real `fprintd` hardware via D-Bus (`net.reactivated.Fprint.Manager.GetDevices`) / `LC_ALL=C fprintd-list` in `SystemInfo.qml` instead of `serpantinum-core system fingerprint` (which only checks `/etc/pam.d` setup written unconditionally by `deploy.sh`), and deduplicate `DisplayLockscreenState.qml` and `LockLayoutStore.qml` probes onto `SystemInfo.probeFingerprint()` so desktop PCs reliably hide fingerprint UI even when `serpantinum-core` is installed
- fix(session,exit): refactor `src/scripts/system/exit.sh` to trigger compositor shutdown (`uwsm stop`, `hyprshutdown`, `hl.dsp.exit()` / `exit`, `niri msg`, `swaymsg`, `mmsg`, `driftwm`, `umbriel`), stop user systemd targets non-blockingly, and poll cleanly for both the compositor and parent wrapper (`start-hyprland` / `niri-session`) instead of killing `sddm-helper` after `0.2s` via `loginctl terminate-session` (fixing SDDM `ERROR_INTERNAL "Process crashed"` black screen after logout)
- fix(theming,kitty): add shared `apptheme.lock` + atomic writes to `sync_compositor_theme.py` (fixing a concurrent write race with `apptheme.py` / `Matugen.qml` that could truncate `~/.config/kitty/kitty.conf`), keep `apptheme.py` from skipping missing `integrate` lines (`include themes/serpantinum.conf`) when the palette cache matches, trigger initial `Matugen.generate` in `WallpaperEngine.qml` when generated palette/app theme state files are missing, and re-apply Kitty theming cleanly in `deploy.sh`
- fix(daemon,session): move `serpantinumd` PID/lock files to `$XDG_RUNTIME_DIR/serpantinum` via shared `src/scripts/daemon_lock.sh`, never unlink the `flock` lockfile in `serpantinumd`/`serpantinum`/`exit.sh`/`poweroff.sh`/`reboot.sh` (preventing concurrent hotkey races and aborted exits from breaking `flock` and spawning multiple Quickshell bars), deduplicate stray legacy `serpantinumd`/`quickshell` instances on start/stop, close FD `9` on child daemons, and automatically restart running `serpantinumd` on update finalization
- test: add mocked session-teardown test `install/tests/exit_test.sh`, singleton lock & multi-bar regression test `install/tests/daemon_singleton_test.sh`, Kitty concurrent theme-sync test `install/tests/kitty_theme_sync_test.py`, and refine `install/tests/gpu_env_test.py` imports via `importlib`

### 2.9.1.4

- feat(hardware,ui): automatically hide hardware-dependent controls when absent — hide the `Fingerprints` tab and its search/navigation entries cleanly in `GuidePopup.qml`/`GuideSidebar.qml` when no scanner exists (fixing fallback probe false-positives and search-cache race), hide `Auto Lower Brightness` without a battery/backlight and collapse empty `Power Saver` sections in `PowerTab.qml`, hide `Dim Screen` in `IdleTab.qml` and the brightness slider in `SystemPanelSliders.qml` without brightness hardware, hide missing Wi-Fi/Bluetooth/Airplane toggles in `SystemPanelQuickActions.qml`, switch `BtFace.qml` and `BarModulesTab.qml`/`BarGeneralState.qml`/`BarBatteryCard.qml` from desktop heuristic to real `Bluetooth.defaultAdapter`/battery capability checks, and hide unavailable `battery`/`fingerprint` items in `WidgetPicker.qml` and `LockRedactor`
- feat(gpu,compositors): implement adaptive cross-WM GPU auto-detection (`nvidia-only`, `hybrid-intel-nvidia`, `hybrid-amd-nvidia`, `amd-only`, `intel-only`, `hybrid-amd-intel`, `nouveau`) via `compositors/hyprland/default/gpu-env.lua` (fixing `cursor.no_hardware_cursors` load order in `default/general.lua` and `NVD_BACKEND` conditional VA-API detection) and `src/scripts/system/gpu_env.py` syncing Niri, Mango (`gpu-env.conf` + `gpu-env-auto.conf`), Sway (`environment.d` + user env propagation), Umbriel (`[environment]`), and DriftWM (`[env]`) cleanly on deploy and `serpantinumd start`
- fix(installer): deploy laptop-only `51-battery-threshold.rules` and `99-serpantinum-clamshell.conf` in `deploy.sh` only when a battery or lid/laptop chassis exists, and fix `get_gpu_vulkan_pkgs()` in `install/modules/pm/pacman.sh` to install drivers/Vulkan for all GPUs on hybrid systems plus `libva-nvidia-driver` for NVIDIA

### 2.9.1.3

- feat(display): redesign per-monitor `Display Scale (WM)` in `DisplayMonitorCard.qml` using a `32px` rounded `NumberSelector` (`50%`–`300%`, `±5%` steps, wheel/hold support, and double-click direct `%` input) aligned with adjacent controls, remove the false integer-only lock on Mango (verified fractional scaling live), and round `%` labels cleanly in `DisplayMainTab.qml` and monitor card headers
- fix(display): stabilize `DisplayMonitorCard` delegate identity (`monitorNames` + `monitorsByName`) in `DisplayMainState.qml` so cards are not destroyed mid-interaction, replace `Quickshell.execDetached` races with queued `Process` (`monitorApplyProc`) + `scaleLockClearTimer`/`scaleSettled` convergence, prefer live compositor `scale` over stale `settings.json`, react to screen/config reloads, and adapt `Hyprland` stepping to resolution-valid `n/120` fractions
- fix(compositors,session): fix `Compositor.qml` so stale `/run/user/$UID/driftwm` or `hypr` directories never spoof the active WM; sort `WAYLAND_DISPLAY` sockets in `monitor_manager.py` and `monitors_detector.py` by active `.lock` and newest `mtime` across SDDM compositor switches; avoid redundant mode resets and preserve `@refresh` when applying scale-only updates

### 2.9.1.2

- feat(scaling): separate WM per-monitor `Display Scale (WM)` in Display settings from independent `Quickshell UI Scale` (`general.uiScale`) in General settings, and wire `Scaler.s()` + `Main.qml` / `WindowRegistry.js` so top bar, widgets, launcher and Settings scale crisply without double-scaling under compositor scaling (with integer scale mode & hint for Mango)
- fix(display): rewrite `apply_hyprland`, `apply_sway`, `apply_niri`, `apply_mango`, and `apply_umbriel` in `monitor_manager.py` to update only the target `--name` output while preserving multi-monitor setups; fix Mango `monitor_rule=` syntax and persist Umbriel outputs in `~/.config/umbriel/config/monitors.toml`
- fix(compositors): remove hardcoded `output "eDP-1"` from `compositors/niri/default/monitors.kdl`, bind Niri `Alt+Return` to `fullscreen-window`, and unify `flat`/`clickfinger` touchpad & Wayland env defaults across Sway, DriftWM, Niri, and Umbriel
- feat(umbriel): complete Umbriel integration with `[environment]`, `config/windowrules.toml`, `userprefs.toml` + `workflows/` (`default`, `gaming`, `powersaver`), `config/monitors.toml` optional include, full Matugen/theme/blur/opacity sync in `sync_compositor_theme.py`, Fish `logout` helper support, and `README.md` documentation
- fix(hyprland,session): use `hyprctl switchxkblayout all next` in `KeyboardLayout.qml` so panel layout switching works on non-`main` laptop/USB keyboards, fix `serpantinumd` / `Compositor.qml` / `exit.sh` / `monitors_detector.py` / `clamshell.sh` / `battery` to avoid stale socket/env leaks across WMs, and display active compositor name in `AboutTab.qml`

### 2.9.1.1

- fix(updater): bump version to `2.9.1.1` so `2.9.1` installations pick up the post-tag Umbriel/Links fixes, trigger `Updater.checkUpdate()` on entering the About tab, increase network timeout to 12s, and only record `last_check` on successful checks

### 2.9.1

- feat(umbriel): unify Umbriel configuration and integration with Selion standards (unified shortcuts `Mod+A/I/V/W/B/R/L/Shift+M`, app launch hotkeys, `Alt+Return` fullscreen, `Mod+Space` floating, `Windows-11M-Dark` 32px cursor & environment, `us,ru` default keyboard layout with `configure_keyboard_layout()` support, `UMBRIEL_SOCKET` detection in `serpantinumd`, `PacmanFace` occupancy sync, and `corner_radius` sync in `sync_compositor_theme.py`)
- feat(compositors): open task manager (`btop`) via `Ctrl+Shift+Esc` and `Ctrl+Alt+Del` as a standard window (`kitty -e btop`) across Hyprland, DriftWM, Sway, Niri, Mango, and Umbriel (removed `btop` floating/`pinned_to_screen` overrides and added Umbriel keybinds)
- style(kitty): adjust default `kitty` font size from `16.0` to `15.0` in `config/kitty/kitty.conf` and migrate `13`/`16` configs during updates in `deploy.sh`
- refactor(installer): remove the "Support the creator" and Ko-fi donation block from `install/tui.py` and keep only GitHub and Telegram in the Links card

### 2.9.0

- feat(upstream): merge upstream Serpantinum v2.5.3, v2.5.4 and latest commits (interactive Python TUI installer, launcher Windows tab, screen color picker overlay, Morph & Trace workspace styles, Pill time style, Ambient media & Graph sysmon styles, Snake widget, per-monitor bar display toggle, per-urgency notification timeouts, Niri blurred overview backdrop, Gentoo Portage backend, and multi-locale updates)
- feat(installer): adapt `install/tui.py` and `step_runner.sh` with full Selion integration (DriftWM support, Additional Packages catalog, Keyboard Layout & Shortcut selection, Fast mirrors & Chaotic-AUR toggle, hibernation setup, and non-interactive mode)
- style(kitty): increase default terminal font scale from 13.0 to 16.0 in `config/kitty/kitty.conf` and `deploy.sh`
- fix(driftwm,niri): fix `KeyboardLayout.qml` DriftWM subscription/switching branches and add Niri `wallpaper-overview` layer-rule to `compositors/niri/default/windowrules.kdl`
- chore: merge all 23 locale JSONs preserving Selion translations and branding alongside upstream keys

### 2.8.0

- feat(upstream): merge upstream Serpantinum v2.5.2 (Umbriel compositor, wallpaper transitions, installer uninstall, package-manager fixes, Croatian/Serbian translations)
- feat(umbriel): integrate Umbriel across installer, compositor detection, workspaces, focus/window tracking, display settings, session exit, documentation and package mappings
- feat(installer): add uninstall option that removes the shell and helper daemons, resets themed apps, Qt and SDDM, and keeps compositor configs and wallpapers
- feat(wallpaper): add fluid wave, blinds, clock, iris, hex grid and ink bleed transitions; tune antialiasing and add hex grid size setting
- feat(i18n): merge upstream locale keys and Serbian/Croatian translations with Selion translations; add uninstall strings for all locales
- chore: preserve Selion branding, CalendarPopup 3D weather orbit, DriftWM and Mango integrations during the upstream merge

### 2.7.9

- fix(cursor): ensure 32px cursor size (`Windows-11M-Dark`) across systemd user sessions, DriftWM process environment, and display managers via `~/.config/environment.d/10-cursor.conf`, `systemctl --user import-environment`, and SDDM configuration

### 2.7.8

- fix(sway): add `--to-code` to all keybindings to ensure full layout resilience (bindings remain active when switched to Russian/Cyrillic keyboard layouts)
- fix(sway): improve `sway-autotiling` daemon with live tree inspection, parent layout comparison, and complete window lifecycle event handling (`focus`, `close`, `move`, `floating`, `fullscreen`) to eliminate desynchronization
- feat(keybindings): unify universal session exit hotkey `Super+Shift+M` (`serpantinum exit`) across Hyprland, Sway, Niri, DriftWM, and Mango

### 2.7.7

- fix(sway): eliminate conflicting `$mod+B` and `$mod+V` bindings to prevent Swaynag error banner

### 2.7.6

- feat(sway): enable automatic dwindle tiling (Hyprland-like alternating dynamic splits) via native Python autotiling daemon
- style(cursors): increase default cursor size to 32px (1:1 native theme resolution) across all 5 compositors, GTK, SDDM, and theming sync

### 2.7.5

- fix(session): fix logout in Mango and multi-compositor sessions by eliminating false-positive Hyprland signature matches and ensuring reliable socket resolution
- fix(mango): add `Super+Shift+M` logout keybinding in Mango and improve Fish shell logout helper

### 2.7.4

- style(cursors): increase default cursor size from 24 to 28 across all 5 compositors, GTK, SDDM, and theming sync

### 2.7.3

- feat(docs): unify common keybindings into master guide (`compositors/README.md`), eliminate redundant tables, remove all emojis, and detail unique mechanics for each compositor
- feat(installer): include GNOME Loupe (`loupe`) in core base packages and set as default image viewer MIME handler
- fix(driftwm): clean up keybindings (remove non-functional fit/fill/center, fix `Super+Home` and add `Super+~`, map real directional grow/shrink resize to `Super+Shift+Arrows`)
- fix(driftwm): configure canvas viewport panning via `Super+Left`/`Alt+Left`/`Middle` mouse buttons and fine-tune zoom & navigation speed
- perf(touchpad): configure Synaptics touchpad high-speed RMI4/SMBus driver mode (`psmouse.synaptics_intertouch=1`) to eliminate gesture latency and packet drops

### 2.7.2

- feat(installer): auto-detect all installed compositors during updates and automatically check their selection checkboxes
- feat(cursors): integrate complete Windows 11M Dark cursor theme across all 5 Window Managers (DriftWM, Hyprland, Sway, Niri, Mango), SDDM, GTK, Flatpak, and X11
- feat(cursors): draw pixel-perfect missing cursors (Grabbing, ZoomIn, ZoomOut, Copy, Alias, ContextMenu, Cell, VerticalText, ColResize, RowResize) matching theme palette and shadows
- fix(weather): fully localize weather alerts and government warning notifications across all 23 language files and normalize CAP alert language tags
- feat(telemetry): route diagnostic telemetry to personal server endpoint in YAML format

### 2.7.1

- fix(driftwm): disable `resize_on_border` to prevent sticky resize cursor on empty canvas, add `mod+right` resize binding
- fix(compositors): fix DriftWM window rules schema (`pinned_to_screen`) and Sway autostart syntax
- fix(daemon): improve session switching across Wayland displays and add fallback Mango socket auto-detection in `serpantinumd`
- fix(fish): add native session logout handlers for Niri and Mango
- fix(wallpaper): remove redundant `~/Pictures/Wallpaper` symlink and eliminate duplicate default wallpaper files
- fix(updater): add cache busting to GitHub raw version checks

### 2.7.0

- feat(display): persist monitor resolutions, modes and scaling dynamically across all 5 compositors (DriftWM, Hyprland, Sway, Niri, Mango) via `monitor_manager.py` (`serpantinum-monitor`)
- feat(display): prevent display resolution from reverting back to 1080p, integrate optimistic mode updates and multi-backend DRM detection
- feat(display): align UI scale slider design, position and percent-based UX (50%-250%, step 5%) to match Element Opacity slider
- feat(theming): synchronize element opacity and blur live to Kitty terminal, Ski file manager, and window compositors
- feat(bar): hide workspaces module and its settings card automatically when running under DriftWM
- feat(calendar): restore 3D orbital weather clock with revolving hourly weather strip, radial tilt and mouse wheel scroll
- feat(power): set default target brightness for battery saver mode to 60% across battery daemon and power profile handler
- feat(installer): add "Games" (Steam, GameMode, MangoHud, PortProton, Prism Launcher) and "Office" (ONLYOFFICE, LibreOffice, WordCraft, GridCraft, DeckCraft) package categories
- refactor(installer): remove emojis from category names and clear default package selections so nothing is selected by default
- fix(sddm): ensure autologin configuration is cleared during install/update so standard SDDM login screen with password is always displayed
- refactor(settings): remove obsolete keybindings and autostart tabs and clean up associated code
- fix(i18n): unify location auto_detect key and complete 100% translation coverage across all 23 locales

### 2.6.2

- feat(upstream): merge upstream Serpantinum v2.5.1 updates:
  - SurfaceField unified surface union architecture & liquid glass joined fillets
  - Reworked calendar & attached bar dashboard with spring reveal, hourly forecast & sun arc
  - Modularized widget redactor (`widgets/redactor`) with desk clock and system monitor presets
  - Light/dark mode theme switch with static preset mode detection and color-scheme sync
  - Import/export presets via native file picker dialog
  - Notes panel lag reduction with large note sets and optimized weather polling intervals
- feat(compositors): full modular configuration across all 5 WMs (Hyprland, Sway, Niri, Mango, DriftWM)
- feat(theming): adaptive window border color and 12px rounding synchronization across all 5 WMs in real-time
- feat(keys): unified keybindings across all compositors (floating window, restart shell, terminal, etc.)
- feat(installer): categorized additional packages (Development, Social Media) and automatic Bluetooth stack setup

### 2.6.1

- feat(shell): default to customized Fish shell with dynamic Selion prompt, color sync and session logout helper
- feat(fastfetch): add customized Fastfetch theme with 7-level smooth gradient Arch logo and Serpantinum palette sync
- feat(terminal): update Kitty config to use JetBrainsMono Nerd Font and launch Fish shell by default
- feat(prompt): add Serpantinum-styled Starship prompt configuration (`starship.toml`)
- feat(theming): add `serpantinum_theme_sync.py` to synchronize Fish syntax and Fastfetch colors dynamically on theme changes
- feat(installer): add fish, starship, bat, eza, zoxide and nerd font to dependencies and deploy missing configs on update

### 2.6.0

- feat(wallpapers): switch wallpaper pack to Selion `wallpapers` branch (130 curated UHD/QHD/FHD wallpapers, 508M) synced inside `~/Pictures/Wallpapers/Selion`
- feat(installer): safely remove legacy `ilyamiro/shell-wallpapers` files from `~/Pictures/Wallpapers` on upgrade while preserving custom user wallpapers
- feat(wallpaper): add recursive wallpaper indexing (`recursive_index.py`), recursive shuffle/thumbnails/first-launch selection, and subfolder collision-free lookup
- feat(settings): add "Show Selion wallpapers" toggle (`showSelionWallpapers`) in `Theme / Wallpapers`
- feat(i18n): align all 23 locale JSONs to a canonical 1,644-key set, translate all missing/English UI strings, and remove 48 obsolete keys
- feat(upstream): integrate upstream Serpantinum updates (pin serpantinum-core 0.6.0, settings tab caching & progressive loading, lockscreen prompt background option)
- docs: add SELION_CHANGES.md architecture and regression verification checklist

### 2.5.1

- feat: rebrand shell to Selion (@Nathant)
- feat(contacts): replace repository links with Nathant16/Selion-dots and add Telegram contact (https://t.me/Nathant16)
- feat(installer): updated SELION banner, cleanup legacy social links (Twitter, Reddit, Ko-fi)
- fix(welcome): dynamically calculate title length in WelcomeTab instead of hardcoding length 11
- feat(power): bidirectional side panel power profile sync, 5s smooth brightness fade, hardware-adaptive CPU frequency selector
- feat(polkit): show fingerprint scan waiting prompt while PAM fprintd is active
- feat(upstream-2.5.1): merged upstream 2.5.1 features including liquid glass fillets, surface fields, attached dashboard, and light/dark mode switch

### 2.5.0

- feat(weather): replace quiet hours selectors with a draggable time range slider in its own group
- style(weather): redraw cloud, sun, bolt, rain, wind, fog and waves and pin the warning shield position
- feat: add weather and government warning notifications with illustrated cards and a Weather settings tab
- fix(network): decode wifi security by enum so open and OWE networks skip the password prompt
- fix(media): blur album art in QML and keep the largest cover for each track
- perf: load wallpaper picker on demand, cap visualizer updates and bound paused searches
- feat: new widgets: Timer, Stopwatch, Pomodoro for desktop. Adaptation of the quickactions
- docs(readme): add subreddit invite above installation
- chore(aur): bundle Ski 0.6.3

### 2.4.3

- fix(wallpaper): wait for the frozen frame capture to finish before starting an interrupting transition
- style(wallpaper): give transition previews a 16:9 aspect ratio
- fix(wallpaper): declare tint on transition mask shaders to silence missing property warnings
- style(wallpaper): lay transition previews out in a three-column grid like the bar style cards
- feat(wallpaper): add paint transition that grows the new wallpaper in from cell colonies
- feat: quit serpantinum-core, -audio and -gamma when serpantinumd stops, and leave gamma running through installer updates
- feat(installer): restart running core and gamma daemons after updating them, with one helper shared with audio
- Revert "feat: restart serpantinum-core, -audio and -gamma daemons left running from an older install"
- feat: restart serpantinum-core, -audio and -gamma daemons left running from an older install
- feat(wallpaper): index wallpapers with serpantinum-core and drop indexer.py
- feat(network): read addresses, Wi-Fi frequency and connectivity from serpantinum-core instead of polling nmcli, ip and iw
- chore: pin serpantinum-core 0.5.0 and drop iw
- feat(visualizer): read the spectrum from serpantinum-audio instead of cava
- feat(quickactions): add floating open, close and toggle IPC
- chore(deps): drop pavucontrol, bluez-utils, and git and unzip as runtime dependencies
- fix(updater): pass notification text as arguments so the shell never expands it
- chore: pin serpantinum-core 0.4.1 and drop libnotify
- fix(i18n): suggest serpantinum-core notify in idle command examples
- refactor(notifications): send notifications with serpantinum-core notify instead of notify-send
- chore(deps): drop inotify-tools
- refactor(recording): watch the recording pid file with FileView instead of inotifywait
- refactor(quickactions): remove unused dock quick action
- chore(deps): drop unused packages and python/qt websockets
- fix(guide): keep drag chip lists consistent when shown ids are a Qt sequence or settings reload mid-drag
- feat(wallpaper): add recently applied/recently added switch to the recent tab
- style(switch): add horizontal padding so option text doesn't hug the edges
- refactor(wallpaper): use larger font icons for filter tabs and a circular arrow for recently applied
- fix(tray): keep menu fillets on the straight bar edge and fill the bar's rounded end when the menu overhangs it
- feat(tray): glide the menu between tray icons instead of jumping
- feat(tray): animate submenu open/close and slide a single panel between sibling submenus
- fix(tray): collapse redundant menu separators and pixel-align submenus to remove the seam
- fix(tray): keep attached submenus inside their parent's side and detach ones that don't fit
- fix(lock): start password auth immediately after resume and queue early enter presses (#564)
- fix(fillets): stop toggling ear visibility so the blur mask no longer randomly renders empty on reopen
- fix(launcher): offset attached launcher by the solid bar's edge margin so it no longer overlaps the bar
- refactor: list monitors with serpantinum-core monitors and remove the monitors_detect script and its cli entry
- chore: pin serpantinum-core 0.3.0
- refactor: rename the blue light filter command, script and qml singleton to gamma
- refactor: remove the unused current_focus script and its cli entry, docs and translations
- docs: group the package pages under components with one page per package
- docs: add serpantinum-gamma pages and name the docs sections after their packages
- docs: add serpantinum-core pages and link them from the sidebar and install table

### 2.4.2

- chore: pin serpantinum-core 0.2.0 and drop brightnessctl and python-jeepney dependencies
- feat: move launcher ranking, file search and the hibernate and fingerprint checks to serpantinum-core
- feat: track screen time and read wellbeing stats through serpantinum-core instead of the Python focus daemon
- feat: replace the Python idle helper with serpantinum-core watch idle
- feat: read and set brightness through serpantinum-core and drop brightness.sh
- feat: read Sway, Niri and Mango state from serpantinum-core instead of compositor CLI processes
- chore: bump serpantinum-gamma to 0.7.0
- fix: update serpantinum-core to 0.1.2 for event-driven lock detection and the Hyprland LED check
- feat: read system usage, keyboard locks and clipboard history from serpantinum-core
- feat(guide): animate search view, add section labels, faint highlights and upfront search indexing
- revert(guide): restore original settings tab spacing and row styling
- refactor(guide): tidy settings layout and sidebar, fix search ids for non-Latin titles
- fix(i18n): show the fallback string when a translation key is missing
- docs: trim marketing phrasing and padding in the README and docs
- fix(quickactions): keep calculator dropdowns inside the panel by bounding their height
- fix(guide): drop uninstalled dock apps when applying settings presets
- fix(guide): show widget rotation correctly in preset previews
- fix(guide): keep preset widget previews in their saved theme without flicker
- fix(guide): restore widgets when applying settings presets and preview them live
- feat(guide): preview settings presets with captured bar and dock
- chore(aur): bundle Ski 0.6.2
- feat(guide): add settings presets tab to save and apply full setups
- feat(reusables): add shader-animated checkbox
- chore(aur): bundle Ski 0.6.1
- fix(wallpaper): shuffle from the configured wallpaper directory

### 2.4.1

- chore: remove qylock license and credit
- fix(wallpaper): freeze the current frame when a transition is interrupted
- feat(guide): add wallpapers tab with configurable wallpaper transitions
- fix(dropdown): open upward and reverse the list when there is no room below
- fix(bar): avoid implicitWidth binding loop in menu face
- chore(aur): bundle Ski 0.6.0
- refactor(compositor): add CompositorStateBase for shared workspace index state
- refactor(reusables): add SubscriptionGate and replace hand-rolled subscription bookkeeping
- refactor(bar): add BarFaceBase and migrate bat, bt, kb, vol and wifi faces
- feat(bar): add shuffle wallpaper button to the menu module
- feat(guide): add reusable drag chip editor for menu buttons and sysmon stats
- feat(bar): add night light and caffeine toggles to the menu module
- fix(lock): mirror password input across all monitors
- fix(inputs): keep bound error state in password input
- fix(wallpaper): guard search cleanup against empty paths (#460)
- feat: add favorites tab and star toggle to the wallpaper picker
- fix: install matugen 4.x from upstream release on Fedora
- refactor: extract collapsible section and revealable row from dock tab
- refactor: extract shared usage face base components
- refactor: share screen-toggle and hover-menu logic across widget controllers
- feat: add a show distances toggle for the widget redactor and fix sentence case in widget settings
- feat: add widget distance labels, spacing and resize snapping, and arrow key nudging to the widget redactor

### 2.4.0

- fix: listen to Compositor.name changes instead of the removed isSway handlers
- refactor: report unknown compositors instead of falling back to Hyprland
- refactor: replace the compositor flags with Compositor.name comparisons
- refactor: detect the compositor in one Compositor singleton
- feat(workspaces): add optional per-monitor workspace numbering on Hyprland
- fix(dock): hide over hyprland special workspaces and check fullscreen per monitor (#542)
- fix(weather): show 0.0 instead of -0.0 for temperatures that round to zero (#541)
- chore: bump serpantinum-gamma to 0.6.0
- refactor(theme): move telegram and obs into .backup
- refactor(theme): move discord and steam into .backup
- fix(zen): set the background variables on the element Zen paints the sidebar with
- refactor(theme): move zed, tilix, xfce terminal, fcitx5 and spicetify into .backup
- refactor(theme): move app themes that could not be verified into .backup
- docs(audio): split the audio engine page and document excluded voice chat apps
- fix(audio): update serpantinum-audio to 0.3.1 to keep voice chat apps off the engine
- fix(theme): restore the original JSON bytes on undo
- fix(theme): remove the padding blank line added before a block on undo
- fix(theme): remove ini config files created by app theming when switching off
- fix(lsd): point color.theme at the generated file so lsd loads it
- fix(wofi): import the theme by absolute path so GTK can resolve it
- fix(spotify-player): use a valid color name for the playing track
- refactor(bluelight): drive serpantinum-gamma through its own CLI instead of busctl
- feat(bluelight): replace wl-gammarelay-rs with serpantinum-gamma
- fix(weather): retranslate cached forecast on language change without refetching
- feat(theme): add 42 themed apps and json, each and lines_from integrations
- feat(theme): pick themed apps from a searchable popup instead of a dropdown
- refactor(theme): drop custom app creation, show app theming issues in a popup
- feat(theme): app theming for GTK, Qt, terminals and other apps without overwriting their configs
- chore: remove unused matugen_reload script
- feat(sddm): redesign theme with Material clock, lock-style password input, dark mode and animated theme toggle
- chore: drop Qt5 and qt5compat dependencies, port SDDM theme to MultiEffect
- feat(screenshot): choose the screenshot save directory in settings
- flake.lock update

### 2.3.4

- fix: quote-safe wallpaper apply command and load saved draw palettes
- fix: silence missing-file warnings from new FileViews and skip preloading write-only ones
- fix(widgets): refresh the open redactor when a preset is applied
- perf: replace shell-based file reads and writes with FileView
- fix(screenshot): only require the tools the chosen mode uses (#538)
- perf(screenshot): drop shell spawns for file removal and QR result read
- perf(niri): rely on the event stream's initial state instead of polling on subscribe
- perf(wellbeing): skip unchanged live data, slow per-app polling and roll over at midnight
- refactor(cli): move lock-redactor from launch to a top-level command
- refactor(cli): remove the launch widgetredactor runner mode
- refactor(settings): call shell singletons directly instead of spawning quickshell ipc
- refactor(settings): remove the separate settings window
- feat(idle): log screensaver inhibitors and simulated activity to the journal
- fix(niri): clear stale focus when an opened window takes focus
- perf(bar): track focus and keyboard layout in-process and drop kb_wait.sh
- perf(wellbeing): drive focus tracking from compositor events and cut disk syncs
- fix(msg): keep msg toggle autohide working as a deprecated alias
- refactor(msg): group notifications clear, network airplane and bar autohide under parents
- refactor(cli): group info, set and trigger commands under logical parents
- refactor(cli): fold info dock-autohide into info dock
- refactor(cli): fold info caffeine into info idle
- feat(cli): add serpantinum info idle to print idle system status
- feat(idle): add idle status IPC call reporting gate and action state
- feat(workspaces): track the active workspace per monitor on Hyprland and Sway
- perf(sway): share one IPC event stream through a SwayState singleton
- fix(website): link Arch card to the distro list in docs instead of the overflowing popout
- docs(nix): install Ski alongside the package when skipping the system module
- fix(notifications): keep live notification after popup closes so center actions invoke
- fix(install): deploy an up-to-date version.txt so updates stop reporting a stale version
- perf: drop redundant polling, duplicate reads and shell-spawned file writes
- chore(aur): bundle Ski 0.5.1
- fix(settings): toggle embedded settings from the desktop menu and system panel
- fix(settings): toggle embedded settings from the bar and user widget buttons
- fix(idle): keep idle locking active in performance mode
- feat(install): remember SDDM and wallpaper preferences between runs
- chore(aur): bundle Ski 0.5.0
- feat(bar): add option to hide the media widget when nothing is playing
- chore(aur): bundle Ski 0.4.8
- fix(network): clear stuck connect state when the popup closes
- feat(lock): reveal the wallpaper behind curvier, layered intro waves
- chore: update flake.lock
- fix(nix): keep the saved version in sync with the installed package so updates show the new version
- chore: bump bundled Ski to 0.4.6 in the AUR packages and flake lock
- chore: bump bundled serpantinum-audio to 0.3.0
- fix(install): fall back to a full system upgrade when Quickshell can't be upgraded alone on Void
- fix(install): parse lowercase Quickshell versions and upgrade Fedora installs from the COPR
- fix(music): size device and source pills from the popup width so they no longer collapse to ellipses
- chore: update flake.lock
- chore: bump bundled Ski to 0.4.5 in the AUR packages

### 2.3.3

- feat(widgets): remember the last picker category, thicken the dock and strengthen the redactor dim
- refactor(widgets): remove search from the widget picker
- fix(music): bound device and source pills so long device names stay inside the popup
- feat(widgets): cycle picker groups with tab and arrows and fit the drawer to its widgets
- style(widgets): open widget categories as a drawer merged into the picker dock
- style(widgets): redesign the widget picker with live previews and a flatter dock
- perf(lock): load the lock backdrop before image widgets
- fix(widgets): polish the widget picker layout, search and category placement
- feat(widgets): group the redactor widget picker into categories with search
- feat(widgets): add text widget
- fix(audio): ignore the serpantinum-audio output stream when detecting active playback
- fix(lock): don't auto-repeat characters in the password field (#513)
- chore: bump bundled Ski to 0.4.3 in the AUR packages and flake lock
- fix(audio): use the real default output now that serpantinum-audio 0.2.0 routes streams instead of taking the default
- chore: bump bundled Ski to 0.4.1 in the AUR packages and flake lock
- fix(network): connect after pairing once the pairing link drops (#514)

### 2.3.2

- fix(media): restore the test tone paths so the audio test plays through serpantinum-audio
- docs: describe the narrower EasyEffects handover and how to turn EasyEffects off
- fix(audio): limit the EasyEffects handover to what Serpantinum set up and notify once instead of killing it on every start
- fix(nix): put serpantinum-audio on PATH alongside the shell binaries
- feat(media): show the dynamic EQ as a labelled button with a toggle and let Toggle take a track size
- feat(audio): replace EasyEffects with the serpantinum-audio engine and add a dynamic EQ toggle
- docs: document the serpantinum-audio engine and drop EasyEffects from the guides
- feat(install): add Void Linux support with an xbps backend
- chore: bump bundled Ski to 0.4.0 in the AUR packages
- fix(bluelight): anchor wl-gammarelay-rs process match and guard SERPANTINUM_DIR under nounset
- fix(bluelight): prevent unbound variable in caching.sh under nounset and fix process matching (#510)
- chore: bump bundled Ski to 0.3.0 in the AUR packages
- chore: update flake.lock
- fix(network): raise lightning beam cap to 16 so a third Bluetooth device gets its beams
- chore: bump bundled Ski to 0.2.2 in the AUR packages
- fix(glass): defer backdrop resolve until the fill is completed to stop binding loop warnings
- fix(bar): install the glass backdrop binding after creation to stop binding loop warnings
- fix(quickactions): stop the floating peek bar from sticking after the edge trigger hands off

### 2.3.1

- fix(installer): stop caching.sh from creating the version marker so fresh installs aren't detected as updates
- fix(sidemusic): use flat corner radii and glass fillets to stop translucent corner overlap
- feat: bundle the Ski file manager as the default file manager, file picker and dock app
- fix(clipboard): stop the clipboard watcher from being orphaned when the shell dies
- fix(dock): keep the dock surface fullscreen so edit mode no longer jumps
- fix(dock): restore drag and drop target highlights as fills
- fix(quickactions): register the floating edge trigger type
- perf(quickactions): map the floating overlay only while it is shown and use thin edge triggers at rest
- perf(dock): shrink the dock surface to an edge strip outside edit mode
- perf(bar): share one recording directory watcher across screens
- perf: share one keyboard layout watcher between bar and lock
- perf: pause notification, notes and material clock tickers while hidden
- perf(wellbeing): watch the limit event file instead of polling it every 2 seconds
- perf(clipboard): block on stdin instead of polling to guard the wl-paste watcher
- perf(launcher): load the emoji table on first emoji search
- perf(settings): release background tabs after the guide stays closed for 10 minutes
- perf(wallpaper): create the picker preview player only when a video is previewed
- perf: decode album art, screenshot notifications and settings previews at display size
- perf(widgets): decode desktop image widgets at display size
- perf(quickactions): load modules on first reveal instead of at startup
- perf(bar): load only the active layout and enabled module faces
- fix(quickactions): restore pin button border
- perf(wallpaper): keep video wallpaper decoding off the NVIDIA GPU (CPU, or iGPU via VAAPI on hybrids) (#500)
- fix(bar): clear wifi device when no wifi adapter remains
- fix(bar): clear ethernet device when no wired device remains
- style(bar): drop comment from wired device selection
- fix(bar): show ethernet when a virtual wired NIC is also present (#499)
- fix(launcher): localize settings entry and match desktop keywords
- fix(brightness): skip invalid displays when detecting the DDC bus
- chore: add qylock GPL-3.0 license
- chore: update flake.lock
- style(clipboard): use a faint tint for the selected entry
- chore: ignore the audio binary
- fix(settings): restore the sidebar highlight morph and tint the selected clipboard image
- style: remove borders from the shell
- style: unify animation durations to 150, 250 and 400 ms
- fix(osd): keep lock and airplane toggles inline with titles in the in-process settings
- fix(lyrics): compute next boundary from position so seeking back no longer freezes lyrics
- fix(main): ignore repeated close requests so the window can't get stuck open but undrawn
- fix(dock): launch pinned apps whose desktop_id ends with .desktop (#490)
- fix(volume): highlight the active output and input by node name
- fix(dropdown): keep glass hover lens under the cursor while scrolling
- fix(lyrics): stop stale cache reads and play/pause from restarting the lyrics search
- fix(matugen): stop regenerating the fastfetch config so user edits persist
- fix(quickactions): keep calculator dropdown open while hovering its list (#484)
- fix(bar): make the battery fill fully transparent in liquid glass
- fix(launcher): drop the duplicate built-in settings entry in favor of the settings app
- Revert "fix(settings): always open the separate window from the application launcher entry"
- fix(settings): always open the separate window from the application launcher entry
- feat(settings): add an option to open settings as a separate window, restoring the in-shell panel with lazy tab loading and its entrance animation by default
- fix(keybinds): toggle settings with super+h again
- fix(lock): stop the wallpaper blur from glowing through card borders
- fix(lock): retry fingerprint auth after waking from sleep instead of disabling it
- fix(installer): keep updating when the quickshell upgrade fails and avoid removing the installed package first
- fix(wellbeing): stop the header from stretching over the tab
- fix(wellbeing): show the today button beside the date so the arrows stay fixed
- fix(wellbeing): smooth app overview transition and collapse the today button space
- fix(keybinds): open the settings window with super+h instead of toggling it
- fix(wellbeing): reset hourly bars on app or date change and move day arrows toward the edges
- fix(settings): focus the settings window through foreign toplevel and add mango support
- fix(settings): open the settings window instead of toggling it from the bar, user face, desktop menu and system panel
- fix(wellbeing): stop daily usage bars jumping from the top when opening an app overview

### 2.3.0

- feat(wellbeing): add app picker dialog, localized limit notifications and app limit overlay
- feat(wellbeing): translate limit strings and use delete buttons for app rows
- style(wellbeing): make the limit overlay more minimal
- fix(settings): keep the standalone settings window at full opacity without blur or glass
- fix(lock): center the default lock screen layout when no fingerprint reader is available
- fix(settings): disable blur and liquid glass in the standalone settings window
- fix(settings): make the window transparent and call the OSD test through a reachable IPC function
- fix(installer): upgrade quickshell older than 0.3.0 during install and update
- fix(osd): ignore phantom Caps/Num Lock LED changes on Hyprland
- Merge PR #477: Ukrainian About button shows the translator's fork
- Merge PR #476: Ukrainian dates shown in English
- Merge PR #474: smart ranking for .desktop ids and launch stats race
- fix(i18n): Ukrainian About button shows the translator's fork
- fix(i18n): Ukrainian dates shown in English
- fix(launcher): lock launch stats while logging so parallel writes don't wipe them
- refactor: add reusable CloseButton and use it for close buttons
- fix(settings): escape no longer closes the standalone settings window
- feat(dock): pin Kitty and Files by default on first install
- fix(launcher): match focus time for desktop ids ending in .desktop
- fix(first-launch): open the settings window on the welcome tab
- fix(settings): restore the welcome tab
- style(settings): make sidebar tab and subtab icon badges opaque
- fix(settings): suppress the quickshell reload popup in the settings process
- fix(settings): tab and shift+tab switch tabs again
- perf(settings): freeze hidden tab size so only the visible page relayouts on resize
- fix(settings): let page content stretch to the full window width
- fix(settings): make the sidebar highlight width follow the sidebar instantly on resize
- perf(settings): overlay search without relayout, lighter results, fast sliding highlight, drop page title
- style(settings): align the search input with the sidebar header and drop its inner icon
- refactor(settings): restore nested subtabs and grouped search, search icon beside the title, faster highlight
- feat(settings): flat sidebar, header search and subpage tabs, full keyboard navigation, calmer visuals
- perf(settings): load the image picker video preview only when a video is selected
- perf(settings): load every tab synchronously at startup in the standalone settings process
- fix(settings): tint the about logo through colorization so it renders without the mask layer
- perf(settings): preload tabs asynchronously and sooner in the standalone settings process
- fix(pickers): size file pickers to the window and restore the round hidden-files toggle handle
- fix(settings): apply widget presets via layout file and keep the widgets tab in sync with the live shell
- feat(settings): rework the wellbeing tab with a limits page, metric cards and a redesigned week heatmap
- refactor(settings): drive expand animations from state progress instead of animating layout height
- fix(settings): disable height animations while the window is being resized so rows keep up
- style(settings): tint the expanded tab icon instead of showing a chevron in the collapsed sidebar
- fix(settings): remove sidebar tooltips and reposition the collapsed expand chevron with state-aware color
- fix(settings): unique tab icons, centered collapsed sidebar icons and grouped subtabs in compact mode
- fix(settings): animate the sidebar collapse smoothly instead of snapping
- fix(settings): make the settings window freely resizable with a compact sidebar and stacked rows on narrow widths
- feat(settings): run settings as a standalone window and rename guide to settings with a deprecated alias
- feat(packaging): add serpantinum settings desktop entry and icon to nix, aur and installer
- feat(i18n): add OCR language warning translations
- feat(screenshot): warn when OCR text may be in an uninstalled language
- perf(guide): virtualize OCR language list and keep its order stable
- feat(i18n): add screenshot tab and OCR language translations
- feat(guide): add screenshot tab with OCR language manager
- feat(screenshot): download OCR language models on demand
- chore: add tesseract dependency for screenshot OCR
- feat(i18n): add OCR notification translations
- feat(screenshot): add OCR with automatic language detection
- feat(i18n): add translations for notes widget, converter and web search
- feat(widgets): add read-only notes widget that opens the notes quick action
- feat(calculator): add currency and unit converter with daily cached rates
- feat(launcher): add ? web search with selectable provider
- style(bar): darken layout drag boxes and align titles
- fix(syspanel): use settings as the only caffeine state
- docs: add cli overview and keybinding examples
- refactor(cli): group commands under info, set and trigger
- docs: document new cli commands
- feat(cli): add dnd, notif, bar, idle, caffeine, dock, sfx and firstlaunch commands
- feat(cli): add wallpaper and theme commands
- feat(cli): add config, lang, monitors and check-updates commands
- feat(cli): add power, launcher, clipboard, guide, calendar and redactor commands
- fix(bluelight): make auto schedule independent of the manual strength
- feat(cli): add restart command and translations
- fix(bluelight): wait for gammarelay outputs on startup, per-monitor auto loops, faster sunset blend
- fix(ui): use theme fonts and colors in reusables, expose ThemeBackend.primary, align guide margins
- fix(i18n): localize relative time strings and copy settings button
- fix(installer): skip qt5ct/qt6ct mkdir when it fails because the path already exists
- chore: update flake.lock
- perf(guide): pause lock screen preview video while its tab is hidden
- fix(network,installer): delay bluetooth connect after scan stop and stop enabling pipewire globally (#468)
- fix(password): rename reserved word char property to glyph (#321)
- fix(lyrics): extend search timeout to 10s and keep late results from being dropped
- style(redactor): use theme border radius for toggles, sliders and nav buttons
- feat(widgets): move lyrics toggle and circle thickness to the second control row
- feat(lyrics): add toggle to hide the no lyrics text in simple lyrics widget
- docs: add late fixes to 2.2.14 changelog
- feat(picker): preview videos in the image picker
- fix(lock): show resize cursors in the lock editor and keep short element side handles

### 2.2.14

- feat(picker): preview videos in the image picker
- fix(lock): show resize cursors in the lock editor and keep short element side handles
- feat(lock): add orbit and liquid fingerprint looks, success shader, and block fingerprint after max attempts
- feat(clock): redraw stretched clock digits as translucent vector glyphs
- feat(lock): add fingerprint looks and a show text toggle in the lock editor
- feat(clock): redesign digital and lockscreen clocks and add stretched clock variant
- feat(lock): show the custom lock background, including video, in the lock screen editor
- feat(lock): allow deleting the lock clock
- feat(lock): use widget clock variants for the lock clock and add lockscreen clock widget
- fix(lock): restore button look for keyboard and battery lock widgets
- fix(calculator): type = to evaluate, repeat on equals, invalid paste error, copy and top/bottom sizing
- style(calculator): use smaller key corner radius
- fix(input): stop aligned text sliding in when the field resizes
- fix(clipboard): grab search focus once on open to avoid repeated clipboard read timeouts
- feat(quickactions): add calculator with normal and advanced modes, history and translations
- fix(guide): load lock background preview reliably and play video wallpapers live
- style(bar): use Google Sans Flex in the material time face
- feat(clock): render the material widget clock with Google Sans Flex
- fix(lock): render wallpaper blur in desktop widgets on the lock screen
- perf(glass): build wallpaper blur internals only while the blur is active
- fix(i18n): translate the dock background setting in all languages
- perf(guide): load theme preset tiles asynchronously
- perf(guide): load widget preset wallpapers and faces asynchronously at preview size
- perf(glass): create the liquid glass shader item only while the fill is active
- perf(guide): pause background tab preload during open and close animations
- fix(lock): track scaled face size so the battery matches its redactor size
- fix(draw): cap undo at 100 steps without dropping history so undo no longer erases older strokes
- feat(widgets): add undo and redo to the widget redactor
- feat(lock): add undo and redo to the lock screen redactor
- feat(lock): use bar battery and keyboard faces as lock widgets with a new battery button style
- feat(lock): refit default panel layout and migrate untouched legacy panels
- feat(widgets): allow smaller weather card and flatter music widget
- style(guide): tighten spacing in display settings groups and widget cards
- fix(lock): enable hover on redactor drag areas so resize cursors show
- fix(guide): hide fingerprint attempts setting when fingerprint is unavailable
- fix(lock): hold wallpaper back until the curtain cascade covers the frozen screenshot
- feat(lock): add lock screen background selector with follow wallpaper and custom image or video
- feat(lock): add lock screen redactor and render the lock screen from its saved layout
- feat(lock): add lock screen settings tab with attempt limits and fingerprint toggle
- fix(lyrics): ignore stale position readings and guard seeks to stop jumps to the start
- fix(media): pass player id to art_fetch.sh from the music popup
- fix(quickactions): only switch tabs on scroll over the sidebar (#461)

### 2.2.13

- perf(glass): skip geometry recompute when nothing moved
- fix(glass): fade lens distortion on large glass panels
- fix(clipboard): stop wl-paste watcher when quickshell exits
- feat(theme): allow element opacity down to 0
- chore: ignore .omc
- perf(glass): replace per-frame ancestor-tracking bindings with imperative refresh
- fix(glass): reduce blur behind liquid glass
- feat(glass): add fresnel, inner lens and sharper dispersion and drop flat fills
- perf(daemon): speed up stop and kill and exit cleanly on ctrl+c
- refactor(guide): split theme, display, general and notifications tabs into components
- refactor(guide): split digital wellbeing tab into view components
- refactor(guide): split bar tabs into general and modules components
- perf(guide): preload all tabs on startup and keep preloading while hidden
- refactor(bar,network): rename root window ids to avoid shadowing child properties
- refactor(media): split music popup into audio, equalizer, lyrics and player state components
- refactor(lock): split lock screen into surface, dashboard, wings, clock and backdrop components
- refactor(dock): split dock into window, container, app button and picker components
- refactor(guide): extract shared GuideTab component and extend it from every tab
- refactor(guide): split bar modules tab into shared module card, preview and style card components
- fix(bar): guard group background bindings against destroyed wrapper in modular style
- perf(calendar): drive clock pulse and midnight rebuild from the shared datetime singleton
- perf(timer): tick fast only while stopwatch is visible and skip unchanged exports
- perf: drive 16ms decay and reveal timers with frame animations
- fix(launcher): do not attach to the bar in modular style
- fix(launcher): keep glass hover lens under the cursor while scrolling
- fix(bar): keep group glass bindings reactive so grouped modules render liquid glass in modular style
- fix(syspanel): use transparent liquid fill for battery box in glass mode
- fix(glass): disable blur passes and unbind mask source when unused to silence texture provider warning
- fix(launcher): round card size and corner radius to avoid subpixel fillet mismatch
- fix(fillets): keep ear blur enabled once the radius has been non-zero
- fix(glass): pad wallpaper blur and mask corners in a shader to remove edge artifacts in blur mode
- fix: guard pills face and volume popup delegates against undefined parent during teardown
- fix(fillets): stop double-premultiplying corner cutout color below full opacity
- fix(volume): adapt list items and wave orb to liquid glass
- fix(bar): widen active workspace pill in guide preview
- fix(glass): adapt media face thumb to liquid glass when not playing
- perf(glass): cut blur taps in flat glass interiors and cull off-screen previews in bar modules tab
- fix(switch): avoid dark pulse on selected tab when glass activates
- fix(glass): stop glass surfaces and icons flashing when created
- fix(glass): align glass fill sampling with backdrop orientation so transitions follow on rotated sidebar edges
- fix(glass): tone down rainbow fringe at rest and let it follow motion
- fix(guide): load tabs synchronously again
- fix(switch): track repeater item creation so the selected highlight shows in async loaded tabs
- perf(guide): stagger async tab preload, cache search haystacks and avoid relayout when closing search
- feat(glass): add shared GlassLens and sliding hover, lift and ripple effects across inputs, launcher, sidebar, dock, tray and notifications
- fix(bar): drop glass rim on fill bar and its corner fillets
- fix(launcher): keep attaching to the bar when the bar is translucent
- docs: document wake event in idle helper
- fix(lock): restart fingerprint auth after resuming from sleep (#455)
- fix(dropdown): route delegate glass bindings through ListView.view so the first item gets liquid glass on hover
- fix(glass): render fill bar outer corners and edge fillets as liquid glass
- feat(glass): derive draggable glass type from accent color and reduce tint
- fix(lock): apply element opacity to lock screen usage and network cards
- fix(guide): collapse dock settings and blobs fully to zero height
- fix(glass): keep liquid glass from sampling off-screen wallpaper and show quickactions handle pill in glass mode
- fix(glass): render attached corner fillets as liquid glass across dock, launcher, tray, osd, clipboard and sidebar
- fix(guide): restore glass osd preview card and use glass draggable slider
- feat(guide): adapt screen selector and osd/notification previews to liquid glass
- fix(launcher): render selected item as frosted glass without tint in liquid glass
- fix(media): render playback buttons as full liquid glass with shadow
- fix(wellbeing): guard chart bindings against teardown and whiten time difference text in liquid glass
- feat(wellbeing): adapt month and week heatmaps to liquid glass
- feat(wellbeing): render progress bars and bar charts as liquid glass with white text
- feat(wellbeing): adapt cards and app rows to liquid glass
- perf(guide): load tabs lazily and skip inactive glass bindings
- feat(glass): add edge warp, diffraction fringe and motion-driven zoom to liquid glass
- chore(i18n): add element opacity and wallpaper blur translations
- chore(i18n): add menu module translations
- feat(bar): add launcher button and style options to menu module
- feat(network): adapt power button and core layer to liquid glass
- fix: adapt notifications and lock panel to wallpaper blur mode
- fix: anchor liquid fill scale to the button's left edge
- fix(lock): adapt notification buttons, network speed and power button to liquid glass
- feat(tray): add liquid glass hover to tray menu items
- feat(dock): adapt app picker to liquid glass
- fix: clamp fill button background alpha to avoid invalid setAlphaF values in liquid glass
- feat: readable liquid glass with adaptive darkening, white text and accent glass network nodes
- fix(launcher): render the glass selection outside the scrolling list so scroll and selection stay in sync
- feat: use liquid fill shader for hold buttons in liquid glass
- style: darken liquid glass surfaces
- fix(launcher): draw the selection highlight behind item text outside liquid glass

### 2.2.12

- feat: improve liquid glass
- fix: clamp dock input mask so it no longer blocks bar elements on the same edge
- fix(glass): stop standalone backdrops nesting widget previews and glass the music popup fills
- feat(draggable): render the filled track as accent tinted liquid glass
- fix(glass): remove picker, music popup borders, restyle calendar dates and keep corner radii stable
- feat(glass): adapt widgets, popups and fill button to readable liquid glass
- fix(network): restore the clear glass core orb and rely on text outline for contrast
- fix(network): improve text contrast on glass and load a fresh clipped beam shader
- fix(launcher): render the selection as clear glass so selected text stays readable
- feat(theme): render the fill button fill as liquid glass with a dedicated shader
- fix(bar): break the bar module visibility binding loop
- fix(calendar): guard hourly forecast delegates against torn-down window
- fix(launcher): use a neutral liquid glass selection highlight
- fix(network): cut lightning beams inside the core orb in the beam shader
- fix(network): drive the beam cutout mask from each core orb directly
- fix(network): clip lightning beams at the core orb boundaries
- fix(network): remove white fill behind the glass core orb
- fix(quickactions): guard notes selection binding during teardown
- fix(guide): guard display monitor card bindings against undefined settings
- fix(guide): guard search result selection against torn-down popup
- fix(guide): render display monitor cards as liquid glass
- fix(guide): remove clipped glass shadow around the search icon
- fix(guide): make keyboard-selected search results visible in liquid glass
- fix(launcher): keep selected item text readable in liquid glass
- fix(launcher): keep rounded corners when wallpaper blur is enabled
- fix(theme): render nested settings rows and dock and widget cards as liquid glass
- feat(theme): adapt widget redactor controls to liquid glass and make the network orb clear glass
- fix(theme): remove dark base overlay from liquid glass surfaces and restore calendar hourly cards
- feat(theme): morph liquid glass surfaces around the cursor
- feat(theme): adapt launcher, dock and tray menus to liquid glass and lighten glass surfaces
- feat(theme): add liquid glass material with refracting shader across surfaces, controls, bar, lock and guide
- refactor(music): remove floating background blobs from popup
- feat(theme): adapt widgets, quickactions, menus, music, wallpaper picker and dock to wallpaper blur and element opacity
- fix(popups): remove border from calendar, network and volume popups
- feat(theme): add blurred wallpaper background behind transparent surfaces

### 2.2.11

- fix(osd): lay out lock and airplane toggles in a horizontal row
- refactor(slider): remove keyboard control from draggable
- fix(settings): add bottom padding to expanded settings group
- feat(theme): add global element opacity setting and dock background toggle
- fix(audio): guard mpris and lyrics bindings against undefined values
- style(music): stretch audio rows to the tab switcher width
- feat(music): restyle audio tab controls with settings rows, new balance slider and entrance animation
- chore(media): remove explanatory comments from equalizer script
- Add native channel balance controls to the Music popup (#421)
- feat(guide): group related settings rows into blobs across guide tabs
- feat(bar): add adjustable bar thickness setting with module scaling
- refactor(bar): merge side module and face variants into single orientation-aware files
- feat(telemetry): withhold os and compositor when disabled, send arch and session when enabled
- fix(widgets): clear stretch flags when a widget is moved or resized
- perf(datetime): recompute minute-level strings only when the minute changes
- perf(wallpaper): enable transition mask layers only during transitions
- perf(idle): merge screensaver inhibit and sleep lock into one helper process
- perf(screenshot): load overlay lazily on first use
- perf(main): bind input mask to final target geometry
- refactor(main): remove unused getWidgetGeometry ipc handlers
- perf(clock): compute lumen clock glow once per tick
- perf(audio): watch stream changes instead of polling every 500 ms
- perf(lyrics): poll slowly and publish position only on line or word boundaries
- perf(marquee): scroll text through a shader
- fix(screenshot): crop frozen frame instead of recapturing live screen
- feat(music): add bars and continuous switch to round music face
- feat(visualizer): add ring wave shader for continuous circular mode
- fix(music): remove gap between paused cover and bars in round face
- feat(inputs): repeat number selector step while arrow is held
- refactor(widgets): use number selector for usage circle thickness
- feat(widgets): add circle variant to battery widget
- chore: update flake.lock
- fix(bar): sync fill outer corners with bar width/height transitions
- fix(audio): avoid undefined assignments in pipewire tracker and active stream
- fix: make seek bar wave visible at the start of a track
- refactor: use wavy seek bar in side music popout
- feat(bar): add center by edges option and rounded edge-attached fill bar length
- feat: highlight bash, ini, json, lua and nix code blocks on the website
- style: fit docs tables to their content width
- docs: condense Arch distribution list into a single paragraph
- chore: remove tests directory
- fix(sddm): prefer weston over kwin_wayland to keep SDDM's default greeter
- refactor(sddm): localize greeter backend messages and drop comments
- fix(sddm): install weston only when no compositor or Xorg is available
- fix(sddm): look up greeter binaries where SDDM can run them
- refactor(installer): share the SDDM package list with the package overview
- fix(sddm): keep the installer running when setup_sddm resolves x11 or no backend
- fix(sddm): validate display backend before modifying system configuration
- fix(sddm): configure explicit compositor command for wayland and safe fallbacks
- chore: remove generated .SRCINFO files
- docs: replace AUR install with build from source on Arch
- fix: make AUR packages replace quickshell-git with quickshell
- fix: stop AUR packages from conflicting with quickshell-git
- docs: add AUR installation guide with manual setup steps
- feat: add AUR packages and skip update checks for packaged installs
- fix: guard pipewire node list against undefined during reload
- fix: keep paused player active instead of switching to idle source
- fix: keep dock app menu background opaque when dock opacity changes
- fix: apply brightness while dragging sliders
- feat: lock session before system sleep without screenshot (#435)
- fix: use opaque favicon background
- feat: add right click to close notifications setting

### 2.2.10

- docs: mention fedora and mango support in readme
- feat: add mango compositor support
- feat(website): add mango to supported compositors
- feat(mango): hide ui scale setting in display tab
- feat(focus): support sway in focus daemon
- feat(installer): add terra repository for mangowm on fedora
- fix(mango): adapt config and docs to mango 0.18 option names
- docs: add mango compositor guide
- feat(installer): add mango compositor option
- feat(mango): support display settings and idle dpms
- feat(mango): support focus tracking and monitor scripts
- feat(mango): support keyboard layout in bar and lock
- feat(mango): track tags and windows through mmsg
- feat(mango): add mango compositor config
- feat(website): add custom 404 page
- fix(lock): compare FullyCharged against battery state
- feat(lock): add dedicated serpantinum pam service
- fix(lock): fall back to fprintd-verify when pam stack lacks fprintd
- refactor(lock): use native pam for fingerprint and password
- feat(bar): add media width slider and duration/author switch
- feat(lock): add native fingerprint unlock with animated indicator
- fix(bar): resolve implicitWidth binding loop in side media face
- fix(bar): align icons and tighten gaps in text-only faces
- Merge PR #438: add maximize toggle on Mod+Alt+F for hyprland and niri
- Merge PR #355: use I18n for the lock screen feels-like label
- Merge PR #356: use I18n for the full weather widget feels-like label
- perf(theme): spread color updates across frames to avoid wallpaper transition stutter
- feat(screenshot): show live pipewire levels on read-only sliders for gpu-screen-recorder
- fix(screenshot): treat zero volume as muted for wf-recorder audio
- feat(keybinds): add maximize toggle on Mod+Alt+F (hyprland, niri)
- Merge PR #436: treat a comma as the decimal separator in the launcher calculator
- style(launcher): drop comments from decimal comma normalizer
- fix(launcher): treat a comma as the decimal separator in the calculator
- fix(docs): use bracket title syntax for the Home Manager note admonition
- docs: rename NixOS pages to Flake input and Home Manager and note shared options
- chore: update 2.2.9 changelog
- docs: add Fedora to the site and split installation and NixOS pages
- fix(install): install adwaita cursor theme for the fedora sddm greeter
- revert: set SDDM cursor theme on every distribution
- fix: set SDDM cursor theme on every distribution

### 2.2.9

- fix(install): install adwaita cursor theme for the fedora sddm greeter
- docs: add Fedora to the site and split installation and NixOS pages
- chore: ignore python cache directories
- perf(theme): build theme tiles progressively on first open
- perf(theme): scan fonts with a single fc-scan call
- perf: drop redundant clock and notification timers
- perf(bar): render pacman face with a shader instead of canvas
- perf(calendar): draw orbit ellipse with a shader instead of canvas
- fix(website): overlay focused navbar search on mobile
- feat(install): port fedora fixes to the dnf backend
- fix(website): collapse navbar search into icon button on mobile
- feat(install): add fedora dnf backend
- chore: update .gitignore
- chore: flake update
- refactor(install): abstract package management behind pm backend
- fix(bar): resolve media face implicit height binding loop and undefined marquee state
- docs(configure): document missing theme, display, dock, bar and idle options
- refactor(bar): remove legacy side bar setting fallbacks
- feat(nix): add missing bar, dock, location and inputs settings options
- fix(bar): show the default media icon instead of live album art in the preview
- fix(bar): give media faces an explicit size in the guide preview
- feat(bar): add media module settings for duration, icon and controls
- fix(guide): use sentence case for bar module labels
- style(site): solid navbar, softer search highlights in dark mode and no gap after search
- style(site): reorder navbar, tighten search spacing, soften support button and move shortcut hint into placeholder
- style(site): material-style previous and next buttons in docs
- feat(site): move search to the right and add Ko-fi support button
- style(site): move search left, docs and changelog right and polish the footer
- refactor(site): drop feature cards and swap hero docs button for a surface-colored GitHub link
- revert(site): restore the star history bar chart
- feat(site): add local search to the navbar
- refactor(site): move navbar link color into theme variables
- feat(site): replace template features with real feature cards and add documentation button to hero
- fix(site): add real social preview card
- style(site): style docs sidebar, toc, code blocks, tables and pagination and add edit links
- fix(site): larger mobile navbar targets, changelog in drawer and compact footer grid
- perf(site): lighter mobile background, tighter mobile hero and reduced-motion support
- feat(site): touch-friendly area chart for star history with cached GitHub stats
- fix(site): tap-to-expand Arch distro list on touch devices
- fix(site): larger mobile carousel with overlay arrows, bigger dots, pause on interaction and scoped keys
- chore(site): remove leftover markdown-page template
- fix(site): set homepage title and description and add favicon set for search
- chore(site): add robots.txt with sitemap reference
- feat(network): add captive portal sign-in action to wifi info view
- feat(site): add cloudflare web analytics
- fix(shaders): avoid array constructors in the wipe and logo wave shaders (GLES) (#432)
- perf(site): lazy load previews and keep carousel arrows always visible
- perf(site): convert preview images to webp
- fix(site): show logo only on mobile and hide changelog link outside desktop
- feat(site): add documentation navbar link and hide changelog on mobile
- fix(site): remove getting started link from navbar
- fix(site): adapt navbar and pages for mobile with icon-only GitHub link
- feat(site): add docs website with Pages deploy and short install URL
- feat(cli): fall back to scripts/system for command lookup
- feat(install): install Adwaita icons and configure Qt icon theme
- fix(tray): resolve menu icons and hide unresolved ones
- fix(shaders): exact wave stroke distance and narrower usage thickness range
- fix(shaders): clamp wave amplitude, cycles and stroke on small circular gauges
- fix(widgets): match usage face icons to registry
- feat(widgets): add circle variant with style and thickness settings to usage faces
- feat(reusables): add SystemUsageCircle gauge
- feat(shaders): add smooth circular wave gauge shader with solid track
- feat(widgets): replace variant switch with dropdown in redactor
- feat(bar): link iconbutton opacity to bar opacity and remove unused BarSideModulesTab
- refactor: split GuidePopup into sidebar, search results and content components
- refactor: split SystemPanel into sliders, quick actions and power actions components
- refactor: split NetworkPopup into core, card and controls components
- fix(osd): remove iconoffsetx from all iconbuttons
- fix(dock): fix nonexisting window change signals
- feat: add localization for dock running applications settings
- feat: implement multi-GPU detection and reusable MarqueeText component
- fix: add physical battery presence check in sysnotif
- fix(kitty): add remember_window_size no to deal with maximized kitty issue after kitty 0.49.0 update
- fix: resolve isAdded binding loop in dock application picker
- Fixed mismatched keys in theme creator (#427)
- fix: move pinned open applications from running section to pinned dock items

### 2.2.8

- fix: disable cursor warping in hyprland settings and simplify window focus dispatch
- fix: preserve cursor position when focusing window on hyprland
- fix: support hyprland lua dispatcher syntax for dock and app menu window focus
- style: accelerate desktop menu and dock app menu animations
- style: animate desktop menu from click point with snappy spring transition
- style: speed up dock app menu opening and closing animations
- feat: add hover scale effects to unpinned dock items and refine menu transitions
- Merge branch 'feat/dock-running-apps'
- refactor: redesign dock app menu with reusable buttons and edge-safe placement
- fix: resolve dock runningInfo binding loop and support immediate app switching in menu
- fix: resolve dock window focus TypeError, binding loop and click interception
- fix: dock app menu animations, app switching, and niri window focus
- fix: resolve dock autohide with popouts, spacing calculations, and edge overlap
- feat: implement running applications tracking and window switching in dock
- feat(i18n): add Bulgarian translation
- fix(quickactions): invert tab and arrow navigation on top edge in floating panel
- fix(filepicker): replace the filepicker's checkmark button with a Done clickbutton
- perf(sysdata): decrease live network sampling frequency to 3s
- feat(sysdata): show live network speed instead of manual scan (#422)

### 2.2.7

- feat(i18n): register new languages in guide and detect Traditional Chinese locales
- feat(i18n): add Hindi translation
- feat(i18n): add Persian translation
- feat(i18n): add Dutch translation
- feat(i18n): add Indonesian translation
- feat(i18n): add Turkish translation
- feat(i18n): add Polish translation
- feat(i18n): add Traditional Chinese translation
- feat(i18n): add Simplified Chinese translation
- feat(i18n): add Japanese translation
- fix(dock): eliminate hover gaps between apps and allow unclipped hover scaling
- feat(i18n): add French translation and language option in guide
- feat(lyrics): add free scrolling, click-to-seek, and word-scoped dragging
- perf(wallpaper): selectively preload picker in main and optimize filter lifecycle
- feat: add Arabic translation and full RTL layout support
- style: make floating panel background fully opaque
- fix: correct tab name orientation when floating panel is at bottom
- fix(audio): resolve cava watchdog deadlock, process signals and stream filtering
- fix: optimize cava lifecycle with pipewire stream detection and resolve binding loop
- perf(niri): share one event-stream between workspaces, dock and keyboard modules (#419)
- fix(screenshot): explicitly grab keyboard focus when overlay is activated
- fix(floating): switch keyboard focus to on-demand to prevent starving exclusive overlays
- fix(input): hide typing pop animation overlay on text removal in multiline input
- perf(music): watch the equalizer state file instead of polling equalizer.sh (#418)
- perf(sysdata): keep fetcher state on tmpfs instead of ~/.cache (#417)
- feat(osd): add value readout for volume and brightness sliders
- fix(clipboard): prevent image preview flicker during expansion animation
- feat: add reverse exit animations for all window registry components
- chore: flake update
- fix(screenshot): toggle audio mute on right click instead of closing overlay
- feat: default idle actions to media inhibit and increase expanded header spacing
- feat(screenshot): toggle audio sliders on click and merge audio tracks into single stream
- fix(guide): prevent wallpaper preview flicker in matugen theme card
- fix(notes): fix invalid anchors on header drag area
- fix(notes): select content input on first click anywhere in bottom area
- fix(quickactions): release keyboard focus in collapsed state and avoid forcing focus

### 2.2.6

- fix(bar): stop the battery wave when no charge is flowing (#416)
- feat(quickactions): add pinned notes sections and wrap note editor in card
- fix(sysnotif): prevent reload and duplicate full battery notifications
- fix(quickactions): manage keyboard focus and shortcut isolation during input editing
- feat(i18n): add translations for notes pinning and selection
- feat(inputs): add releaseFocus method to Input component
- fix: align topbar modules dynamically next to system panel edge
- feat: enhance notes expanding animations and floating quickaction tab pills
- fix(widgets): resolve ReferenceError when removing widget in WidgetRedactor
- fix: correct filled content box height in SystemUsageCard
- fix(audio): resolve binding loops in audio device and stream cache
- fix(audio): tag and filter out serpantinum sfx streams from volume stream list
- fix(workspaces): fix active and occupied state tracking on niri dynamic workspaces
- fix(bar): show all running timers in info faces simultaneously
- feat(bar): add text style for battery module
- feat(bar): add style and icon toggle settings for keyboard module
- fix(main): prevent monitor scale from double scaling popup dimensions
- fix(clock): use mod() in lumen dial shader to fix GLSL ES memory leak
- feat(bar): add style and visibility settings for network, bluetooth, and volume modules
- perf(guide): optimize popup loading, tab transitions, and background initialization
- perf(sysdata): stream system stats from one long-running fetcher (#414)
- perf(lock): eliminate redundant clock timer and bind directly to DateTime
- fix(lock): keep lockscreen clock synchronized and updating

### 2.2.5-1

- fix: ensure i18n translation readiness before notification dispatch
- fix: resolve missing isCharging property and wave animation scope in battery faces
- fix: manage popup visibility lifecycle to eliminate background render loops
- perf: replace bar battery pill 2D canvas with FluidWave shader
- perf: eliminate redundant shell process forks on startup and settings reload
- fix: remove redundant pause logic on volume wave animation
- perf: pause volume wave animation and unpause on hover
- fix: eliminate lumen clock periodic stall with continuous sweep tracking
- perf: pause system usage and battery waves in idle and animate on value change
- perf: throttle keyboard lock polling fallback and fix watcher path
- perf: eliminate sys_fetcher blocking sleep and optimize sensor parsing
- perf: implement lazy instantiation on first open for popup widgets
- perf: optimize lumen clock with smooth sweep animation and visibility guard
- refactor: replace Shape corners with corner_cutout shader in SideMusicPopout
- refactor: replace figure-stacked Shape corners with corner_cutout shader across popouts and overlays

### 2.2.5

- fix(bar): preserve module text opacity when adjusting bar opacity
- fix(musicpopup): remove the unused offsetY for the music play button
- perf(wallpaper): replace CPU mask geometry transitions with shader math
- fix(idle): serve org.freedesktop.ScreenSaver so games can keep the screen from locking (#409)
- fix(kb): stop restarting a running waiter to break the respawn loop (fixes #411) (#412)
- fix(qml): remove invalid method calls in SystemPanel and ThemeTab
- perf: replace canvas animations with compiled shaders
- perf(music): draw the wavy seek bar with a shader (#410)
- perf(widgets): draw the selection outline with a shader (#408)
- fix(draw): resolve canvas image export and clipboard copy (fixes #406)
- perf: eliminate wallpaper animation lag during on-the-fly matugen generation
- fix(sysnotif): deduplicate battery notifications and eliminate redundant startup check
- perf(music): draw the cover ring visualizers with the shared bars shader (#400)
- perf(visualizer): draw bar, music and lock visualizers with the shared shaders (#399)
- docs: add contributors wall to credits in README
- fix(widgets): use int helpers for min/max/clamp in visualizer shaders (NVIDIA) (#398)
- perf(widgets): draw the visualizer widgets with shaders (#396)
- fix(install): change the telegram channel link
- fix(music): prevent assigning undefined to currentLivePosition double
- fix(focus): ignore unfocused window title events in sway (fixing the same issue for Sway as in #390)
- perf(focus): eliminate reload lag and optimize active window tracking
- perf(bar): skip visualizer level processing in hidden or unused modes (#395)
- fix(wallpaper): persist search state in cache json instead of QSettings serpantinum.conf
- fix(inputs): persist password reveal via Config singleton
- fix(widgets): properly remove deleted widgets from model and tear down faces
- fix(inputs): restore persistent reveal state with explicit settings location
- fix(lock): fix non-bindable transform warning and use onVisibleChanged on surface
- fix(widgets): subscribe music visualizer faces to Cava only once (#393)
- fix(sysnotif): ensure i18n is ready when sysnotif dispatches battery check notifications on laptops
- fix(focus): track WindowOpenedOrChanged events for focused windows in niri
- fix(nix): fix version.txt file not being deleted
- fix(wallpaper): add ffmpeg fallback to convert WebP images to JPEG in ddg_search
- fix(wellbeing): prevent invalid image request when selectedAppIcon is empty
- fix(guide/display): guard wallpaper source and monitor name in SavePresetPopup
- fix(caching): initialize state files and symlink version.txt to prevent FileView read errors
- fix(bar/vis): guard barWindow connections in Vis face to avoid assigning JS object to QObject
- fix(screenshot): call text() in audioPrefsFile onLoaded handler
- fix(bar/sysmon): prevent undefined assignment to boolean property in SysMon face
- fix(launcher): remove invalid onCountChanged handler in DesktopEntries connections
- fix(settings): replace uninitialized QSettings with QtObject and regular properties
- fix(widgets): use QtObject in WidgetSync to avoid duplicate signal overrides
- perf(focus): deduplicate title change events and bound tmpfs log growth
- perf(wellbeing): use zero-fork lockfile check and cache config mtime
- perf(datetime): optimize clock timer and decouple date string re-evaluations
- perf(clipboard): optimize image memory with bounded size and lazy loading
- fix(install): add lsp-plugins-lv2 so the easyeffects equalizer works (#388)
- fix(lyrics): fix word spacing for non-Latin characters in karaoke mode (#387)
- fix(weather): show offline instead of a stale forecast when updates keep failing (#386)
- perf(osd): keep lock LED files open in the kb_locks polling fallback (#384)
- fix(imagebox): don't play GIFs while hidden (#382)
- fix(notifications): instantiate SysNotif so battery notifications work (#379)
- fix(bluetooth): track async adapter initialization in NetworkPopup and SystemPanel (#376)
- fix(lyrics): support compound artist-title formats and audio extensions in lyrics search (#375)
- fix(main): hide popup stage after the close animation (#371)
- perf(media): optimize marquee in MediaFace and stop when not playing
- fix(guide): keep bar module previews inactive while hidden (#369)
- perf(lock): eliminate high-frequency timers, remove 60fps animations, and optimize focus retention
- fix(bar): subscribe sysmon to SysData only once (#366)
- fix(media): constrain WavySeekBar mouse area height to prevent accidental seeking
- fix(syspanel): use ThemeBackend.iconFont and refine action icon sizes
- fix(bar): the bat face widgets not adapting to a desktop variant
- style(systemusagecard): return wave animations
- feat(bar): add battery module styles and visibility settings
- fix(i18n): proofread German translation (capitalization, spelling, terminology) (#360)
- feat(launcher): use itemCount setting to configure emoji view rows
- feat(launcher): add emoji picker with navigatable grid
- style(media): reduce the blur for art thumbnails in the musicpopup
- fix(widgets): fix misaligned buttons
- feat(bar): add configurable settings for the sysmon face module

### 2.2.4

- feat(bar): add configurable visualizer widget
- fix(bar): fix spacing and overlay of grouped modules in sidebar
- chore: remove a comment
- style: change the theme icon in the desktopmenu
- refactor: migrate bar modules to face-based BarModule with central registry
- fix: fix the icon alignment in the sidetopwidget
- fix: fix icon alignment for widgets
- fix: add a global iconfont to fix icon discrepancy
- refactor: reorginize widget faces into specific folders
- perf/fix: fixes #350, redisign of the sysmon widget
- perf: remove a continous wave animation from the system usage card to improve performance. Animate only on change
- fix: scale wallpaper and lock screen sourceSize by devicePixelRatio (#351)
- chore: update the lockfile
- feat: add a lockscreen icon button to the desktop menu when clicked on desktop
- chore: remove a console log of the search indexes in the guidepopup
- fix: remove duplication by ensuring DEduplication in the setting row in the search bar in the guide popup
- fix/feat: fix a misalignment of the corner, fixes #349, add an animation for the hidden -> collapsed state for the floating bar, add animation for moving across the same side of the screen on cursor position change
- style: add a shadow to the seek bar handle
- style: improve the wavy seek bar style by decreasing the peaks and smoothing out the curves
- fix: fix the alignment drift in the music face widget and make sure all of the elements are equally spaced out for readability and style
- fix: whenever Input would loose focus, launcher and clipboard would loose arrow and mouse control. Add focus regaining mechanism and fix the input.qml
- fix: prevent lyrics view from a long scroll animation on creation
- style: improve the visuals of the wavyseekbar in the musicpopup and musicface widget
- perf: optimize the current focus script
- style: change the highlight selection in the redactor a sine-wave shape
- feat: make widgets on the desktop have a selection highlight when using the desktopmenu to select them
- style: add hover and click effects for batwidget and sidebatwidget
- fix: fix redundant flag in the equalizer
- feat: add osd and notifications into the search
- fix: fix themetab elements collapsing into a column
- fix: fix equalizer not executing
- fix: #348. Remove the wave animation from the battery to prevent power drain
- feat: add the idle tab to the search
- style: add a shadow to the clock minimal widget
- fix: force focus on the input when the search is open in the settings
- fix: fixes #346 when input takes focus
- feat: add barmodulestab modules to the search
- i18n: add missing translation for the search in the guidepopup

### 2.2.3

- feat: add arrow navigation to the guidepopup search
- fix: don't unregister setting rows from other tabs
- fix: add a themetab non setting row settings into the search in the guidepopup
- fix: add translations for the search
- fix: fix the icon on the about tab
- fix: improve the search bar
- fix: add a nothing is playing string to the musicface lyrics simple
- fix: fix the issue with the numberanimation paused property not being set when not running
- Merge remote-tracking branch 'origin/master'
- feat(i18n): fall back to the system language when none is set (#343)
- feat: add search for settings in the guide popup, implement settingsgroups in bargeneraltab, docktab

### 2.2.2

- fix: ensure easyeffects isn't dying with the ssystem restart
- fix: update the missing properties in the widgetsync
- chore: update qmldir file
- perf: replace the hardcoded lyrics with a lyricsview in the musicpopup
- feat: add support for custom propertes to the widget redactor
- feat: new face lyrics simple widget for music, with configurable size and layout
- fix: make sure lyrics don't stale and update properly on lyrics change
- fix: make input.qml lose focus when clicked outside
- refactor: separate the wavy seek bar and the lyrics view into reusables
- fix: make the hashes for song previews unique to prevent different players to cache wrong thumbnails to a song
- fix(equalizer): write the preset where EasyEffects 8 reads it, atomically (#338)
- perf: optimize the canvas animation in the musicpopup
- style: make sure the handle doesn't faint in the musicpopup

### 2.2.1

- feat: add a on-hover caffein duration in the systempanel
- feat: add lyrics singleton, add lyrics to the music popup, rework the progress bar style
- fix: fix the path for refactor of the notificationbox
- fix: fix a path bug after the refactor of notificationbox
- chore: change file permittions after a merge
- feat: add option to hide empty workspace indicators (#333)
- refactor: replace all hardcoded settings in the guide popup tabs with the settingsrow reusable
- refactor: separate all reusables into folders for proper structure, add a new settingsrow reusable
- fix: fix a typo in the math for widget redactor
- style: remove the border from the github face widget

### 2.2.0

- fix: add a debounce timer for a reload action in the desktopmenu
- feat: add a redactor opening script
- fix: replace the widget redactor ipc calls with a script call
- feat: add a desktop menu popup to get activated on a right click on desktop and widgets for quick access to functionality
- fix: make sure widgetredactor doesn't talk over ipc calls with the loader but uses widgetsync singleton instead
- style: redesign the pacman face for the workspaceswidget
- feat: make the widget redactor a separate scope window to activate on an ipc call to speed up and improve the redactor
- feat: add a new github face widget
- fix: fixes #328
- fix: improve the readability of the lyrics
- style: add lyrics caching to the lyrics widget
- style: improve the animations and the visuals of the lyrics widget
- fix: remove the black background box that reduced performance from the lockscreen
- style: instead of truncating a lyric, move it to the next line in the music lyric widget
- style: make the font size of lyrics change with widget scale
- style: increase the dimming in the clockview in the lockscreen

### 2.1.10

- fix: switch the power performance profile position in the systempanel with the power saver profile for a more logical positioning from left to right
- feat: add support for local lrc files for a lyrics widget
- feat: add a new lyrics widget
- chore: update flake.lock
- fix: add all of the new missing setting fields into the settings-options.nix
- style: improve the blur effect on the lockscreen and decrease the dimming
- fix: remove the stutter of the second circle on the  clock widget material analog style
- style: change the dropdown glyph animation with the one similar to the flipicon animation
- feat: make the clock face material analog widget have a second morphing indicator circle
- style: remove the border for switch
- style: change the settings iconbutton for a flipicon for expandable actions, restyle the coloring of input fields, remove the icon for custom idle actions, increase the width of the custom action name input field
- style: remove the border for numberselector
- fix: wrap the osd tab settings text so long translations don't overflow (#310)
- added the Ukrainian language option (#315)
- chore: update flake.lock
- fix: make batteryface inner wave fill correctly follow the themebackend border radius

### 2.1.9

- feat: add a file browser in the launcher to open files with the default application configured for it
- fix: rework the way the switch options sizes change on the length of the text inside. Removed premature size change
- feat: add a new Lumen material-analog clock widget variant
- fix: restyle numbers 8, 5 and 9 in the material clock style
- style: improve the numbers look for the clock material
- feat: add material analog and material clock styles to widgets
- style: make the switch option expand its width when the size doesn't fit
- fix: make the wallpaper loading asynchronious to optimize the lockscreen
- fix: make sure lock doesn't have a delay on startup due to screen variables being empty
- fix: remove sidebar settings to keep it all on bar settings
- fix: make autohide timeout not apply to smart-autohide on workspace changed hiding state
- fix: remove the border for the input

### 2.1.8

- feat: add time-setting styling, move the time string setting into modules, merge the modules and sidemodules subtabs under the bar tab
- fix: increase the ddc timeout for monitors. Fixes #305
- style: add a border outline to the input.qml to improve visibility
- feat: add a smart-hide feature for the dock, hide on active workspaces
- fix: remove the border on the centered launcher
- fix: resolve a binding loop of a workspacecount property
- fix: launcher animation desynchronization
- style: change the hover cursor for workspaceswidget to pointing hand cursor
- fix: fix workspaces not working due to a hyprland lua error
- fix: remove a reupdate animation for workspacewidget on changing to workspaces out of the visible workspacecount, make it smooth
- fix: don't prevent qs manager from switching workspaces when the workspace count is low, and allow workspacewidgets to extend beyond the configured amount - the workspacecount is now purely visual

### 2.1.7

- feat: add module settings tab, introduce workspace widget styling
- fix: don't pacman -Syyu on updates or reinstalls, only on migration or fresh installs
- style: change the default iconbutton accentcolor
- style: recolor the delete button for a more minimal look
- fix: fix launcher selection computing its own position which resulted in data-desync
- chore: update the lockfile
- fix: force a fade animation if the transition animation is interrupted
- fix: remove full screen expand button for all widgets except for the visualizer
- feat: add a swipe and a diagonal swipe animation to the wallpaperengine
- style: animation of the sidepanel to slide out from the sides
- style: improve the search animation in the launcher after removing it
- fix: a bug with launcher selected element being incorrectly changing the text color and improve animations for the launcher
- style: remove opacity changes for the viniette in the wallpaper engine animations
- style: improve the search animation in the launcher
- feat: add a width limit for bar's focus widget to prevent overflowing
- fix: fix the bug with the launcher items being offset wrongly during search, clipboard image attirbute fixes
- refactor: remove logging in the widgetsync
- fix: follow bigdatacloud's redirect when reverse-geocoding manual location (#288)
- nix: update flake.lock
- fix: improve scrolling animation for the launcher and the clipboard and make them smooth without wrong y-animation
- style: move the dock applications list to the top
- feat: add 4 more wallpaper changing animations
- animations: improve the entrance animation for the networkpopup
- animations: add tab entrance animation for the guidepopup
- fix: fix an offset bug for widget presets and fix the media widget preset

### 2.1.6

- fix: make sure the bar doesn't stay moved to the side on-logout
- feat: add widget presets, add custom widget presets, add 3 default presets
- refactor: split the usage widget into 4 separate widgets and remove the network widget
- style: make the border radius of the systemusagecards clamped
- style: change the background color of the themeeditor to match the guidepopup
- feat: make the settings window in main.qml freely draggable on the screen
- fix: make sure config.qml prevents staggering writes but emits the settingsloaded signal correctly
- fix: Dock elements having no animation when isSameSideAsBar was true
- fix: unblock orbit view refreshes and handle locked-state/update sync issues
- fix: prevent orbit repeater crash on bluetooth connect/disconnect. fixes #251 (#286)
- fix: make config writes atomic and prevent file corruption
- feat: add a dock setting that allows to place on top or below application windows
- fix: make numlock, capslock state detection work on niri and sway. remove unnecessary timers
- fix: dock animating through a whole screen on workspace change
- docs: move a pull request template into another folder
- style: make sure the lockbox around passwordinput is always seen on the lockscreen
- style: offset the icon glyph in welcometab iconbutton in guidepopup by 1px to center it
- fix: config breaking and now allowing writes for the configuration
- fix: make sure sddm isn't reinstalled on updates
- style: remove border for themes, move the + button for theme creation next to the search field, make sure theme names don't get truncated

### 2.1.5

- feat: 2 new widgets, a battery widget and a system usage widget
- style: reduce transparency
- refactor: make the systemusage liquid fill box a reusable
- feat: add a vertical slider for dropdown reusable
- style: make tab icons in settings be iconbuttons instead of plain icons
- feat: add a test notification button in the notification tab
- fix: osd not showing up in vertical mode
- i18n: add Azerbaijani language support to avoid merge conflict with #268
- fix: make brightness watcher a singleton to stop leaking inotifywait processes (#274)
- i18n: full portugese translation
- i18n: add Portuguese (pt) translation, part 1 (core UI + selector registration) (#270)
- fix: wifi widgets being off at startup after suspend
- style: add container boxes to notification and display tab, make the progress sliders in the wellbeing tab thicker and increase the size of the time box on the right
- fix: Config file tmp race conditions and add a file-write debounce
- fix: make bluetooth widgets in the bar not fall back to enabled state when device is connected at shell startup
- fix: make the systemusage dick tracker display a whole disk and not only one partition. Solves #269
- feat: add exclusion mode toggle to the dock
- feat: add scale effect to the dock
- fix: make Lock have an on-demand network scanning button
- style: two minor changes
- feat: add autohide toggle keybindings (#254)
- fix: a translation bug and add a box outline of the subsettings

### 2.1.4

- style: add icons to each setting in the guidepopup, change margins, rework the wellbeing tab
- increase the padding for grouped elements in the bar
- feat: add new notification sounds
- fix: dock having an element cut off on position change and disconnect the dock when the bar is in modular mode
- fix: launcher having a bad corner at the bottom
- fix: dock evaluation warning
- fix: Dock taking up mouse area clicking when in hidden mode
- fix a local function call bug in serpantinumd
- fix: make all dock settings hide when dock is disabled

### 2.1.3

- feat: add a dock functionality: dock.qml, dock settings
- feat: make clicking on a random area in the screenposition selector not relocate the item for usability
- flake.lock update
- fix: detach OSD from the bar in autohide mode
- fix: make sure the bar doesn't disappear on startup
- fix: a bug with duplicated bar modules
- fix: make the launcher remove the bar offset when in full-screen or autohide mode
- fix repositioning bug with the notifications
- fix: make the screenselector not offset its coordinates due to the bar
- style: make the temp in calendarpopup have 1 number after the dot instead of integer rounded

### 2.1.2

- style: tune down the scale effect for clickbutton
- feat: create a on-screen position configuration for notifications and osd. New reusable - screen selector
- style: make all of the settings have separate configuration boxes
- fix: wallpaper picker recent wallpaper animation fixed
- fix wallpaper dir not being properly set on install
- fix: serpantinum not cleanly killing the quickshell process
- fix: a right corner in clipboard having a wrong target coordinate
- fix sounds not having access to the config
- Remove duplicate no-op lines in QR polygon parser (#253)
- Fix QR marker vertical position (#252)
- refactor: remove all fauly singleton imports, categorize singletons
- fix faulty pull request
- style: overhaul the systempanel colors
- fix: add previous/next media key bindings (#247)
- fix(current_focus): exit after SIGTERM cleanup instead of resuming loop (#245)
- really minor change (#242)
- fix a singleton bug
- i18n: add missing translations for new widgets

### 2.1.1

- feat/refactor: add a user widget and relocate sysinfo singletons
- fix: prevent location from auto-updating on re-boots or updates
- fix: fix inotifywait processes not being killed and being left as orphans
- style: change the toggle style in the launchertab
- feat: add a toggle to show the bar in the widget redactor
- fix: fix resize clamping bug in a widgetredactor
- fix: duplication bug in the wallpaperpicker
- style: change the cava template background color to surface
- i18n: add languages for the new capture setting
- feat(screenshot): optionally capture the region on mouse release (#239)
- style: make the visualizer widgets smoothly zero-out on the edges
- replace widget ipc calls with faster and immidiate singleton calls
- fix: fix jitter by removing continous background wifi-scanning
- feat: switch close-window keybind from Alt+f4 to Super + Q, and switch a music keybind to Super+M instead of Super + Q
- fix: a typo in matugen static config. Replace fastfetch with config
- feat: make the widgets in the redactor shrink if they become too big after rotation to prevent inaccassible states
- fix: fix the bug where the redactor toolbar for widgets wouldn't disappear
- fix: remove automatic network scanning to prevent jitter

### 2.1.0

- feat: add rotation iconbutton into the widget toolbar, allow to rotate widgets by 90 degrees
- feat: add a new visualizer widget
- fix: make sure the first launch applies the wallpaper through the wallpaper singleton
- fix: prevent crashes in the networkpopup widget. fixes #229
- feat: switch the wallpaperengine to use the singleton for communicating with the wallpaperpicker
- fix: battery widgets not following theme's borderradius
- style: make the draggable handle size bigger in the osd to match the syspanel
- feat: add a distinctPills setting for the solid and fill styles of the bar
- feat: optimize the opening sequence for the systempanel
- fix: make sure Main.qml specified the monitor the widget is open on
- feat/fix: add a distinctPills support for the topbar and sidebar, fix the topbar sliding out on all monitors when syspanel was open
- fix: make sure the visualizer widgets zero-out when nothing is playing
- feat: add a search animation for the clipboard
- feat: add a search animation for the launcher, add a center position
- i18n: add new keys for distinctPills setting for the bar and launcher center position
- style: implement a distinctPills property for pill-like look for all of the widgets. Change the paddings and adjust the sizes or all widgets for better look
- fix: eliminate the race condition of the displaywidgettab when only the last connected monitor was correctly reporting the existing desktop widgets
- feat: add Korean language support (#233)
- fix: show system monitor on the correct screen - #221
- style: increase the widget width and change alignment of icon glyps in the weatherfaceround
- style: change the harcoded JetBrains Font in dropdowns and switches to the fontfamily
- fix: prevent duplicate lockscreen cava subscriptions (#219)

### 2.0.7

- feat: a series of optimizations tied to visibility of widgets
- docs: add an update note. Solves #218
- fix: fix a duplication of modules bug
- make sure first launch correctly applies the wallpaper
- feat: a series of performance optimizations for components
- feat: make the first launch script a singleton instead
- fix a bug where location.sh was replaced by a single function
- i18n: add a missing translation for workspaces.desc
- feat: make the Sidebar able to change its height from the bartab settings like the topbar
- style: make the osd capslock, numlock and airplane mode display in the bottom center when the bar is on the side
- fix: clipboard search bar getting swallowed on the sides
- fix: make the order of calendar words depend on the language
- fix: change fullDate property to use toLocaleDateString (#214)
- fix: update targetMonthName formatting to use locale (#213)
- Fix installation script URL formatting in README (#215)
- fix: prevent niri workspaces variation from infinite looping

### 2.0.6-1

- Fix disc to desc typo and general improvements (#210)
- fix: delete lock and pid files for exiting
- fix: make bluelight enable correctly on startup
- feat: allow to shrink the topbar size up to 5%
- style: replace the on/off toggle in osd for capslock, numlock and airplane mode with a clickbutton, optimize it, and remove it for niri and sway
- fix: record selected monitor (#207)
- feat(osd): add CapsLock, NumLock and Airplane mode indicator support (#203)

### 2.0.6

- fix: make bluelight correctly and immidiatly follow the automated schedule. Add a city description
- add FUNDING.yml
- fix: blue_light_filter auto-location improved and fixed, also creating a flock for a single wl-gammarelay-rs instance
- feat(osd): add microphone OSD support and volume controls (#201)
- style: tune down the scale effect on hover for musicwdiget to prevent the thumbnail from sticking out on the left
- fix: loop property canExpand in quickshell
- style: change the volume of the whoosh sound in the MusicPopup equalizer
- feat: BlueLight singleton to ensure that bluelight applies on shell startup
- fix: stale thumbnails in the music player due to asynchronious loading
- fix: serpantinum --version flag to display version correctly on nix
- fix: make sure focus_daemon.py doesn't self-duplicate on reload and doesn't inflate the usage time
- feat: change the default icon in grouped notificatoins in the NotificationBox to use the icon of the grouped notifications that it contains
- fix(nix): add a ... to declare rev from flake.nix
- fix: return the expand functionality for the clipboard
- feat(i18n): add vietnamese translation
- fix: fix the FontAwesome icons being loaded in the widget redactor and making all of the icon glyps offset to the side
- fix: Weather location doesn't expire after 24h if manually set and doesn't get overwrriten on generaltab changes. fixes #195
- Fix switch.qml option text being outside of bounds on some translations
- docs: add autostart instructions for nix and the instructions on how to update for nixos
- fix(nix): make the version file help the Updater.qml display the correct version for about tab in the settings
- fix(i18n): fix the translation having a wrong key for widget tab
- fix: reroute lockscreen calls from systemctl to scripts that fix non-working buttons for niri or systems not on systemd
- nix: update the lockfile
- feat: add DDC brightness fallback (#193)

### 2.0.5

- fix: crucial bug where people couldn't use the config
- feat: make the musicpopup match the theme more by making the dim on the art in the background have the base theme color instead of black
- fix: make external kitty/fatfetch/cava configs not reinstall itself on update, and make location not re-evaluate itself on updates
- feat(i18n): add Armenian translation (#191)

### 2.0.4

- replace hardcoded delete buttons with a reusable
- Fix the calendar popup nodes having wrong scaling behavior breaking the 3d illusion
- feat: add a new reusable icon button instance for "delete button" implementation
- fix: prevent color theme reloads when the theme didn't actually change
- feat: add sub-nested tabs in the displaytab and split the widgets tab in the displaytab
- feat: make the launcher change its size based on the amount of elements and move the input to the bottom when attached to the bottom side of the screen
- feat: make the clipboard change its size based on the amount of elements and move the input to the bottom when attached to the bottom side of the screen
- docs: add a PR template
- Italian Translation fixes (#186)
- feat: make the Sddm theme have a better typing animation
- fix: remove sddm on-screen keyboard for some users
- fix: make config.sh not merge it on update

### 2.0.3

- fix: system options in the systempanel not being adapted to different init systems and different compositors
- feat: allow the launcher and the clipboard to close by clicking outside of their area- fix: make the draggable for changing sfx volume in the generaltab change the sound volume immidiatly on drag to allow the user to listen to how loud the sfx is directly
- Remove update notifications in the abouttab for nixos as redundant and disable updater singleton for nixos
- style: improve the appearing and disappearing animation for a volume/brightness osd when not attached to a bar)
- feat(notifications): add toggle for empty center graphic
- fix: make i18n fallback to english if a language misses a key, and only then fallback to a key
- feat(i18n): Add Italian localization
