#!/usr/bin/env python3
"""Static and qmllint checks for Settings Bar -> Modules components."""

import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
GUIDE_BAR_DIR = REPO_ROOT / "src" / "quickshell" / "guide" / "bar"
BAR_DIR = REPO_ROOT / "src" / "quickshell" / "bar"
NOTIF_DIR = REPO_ROOT / "src" / "quickshell" / "notifications"
REUSABLES_DIR = REPO_ROOT / "src" / "quickshell" / "reusables"
WALLPAPER_DIR = REPO_ROOT / "src" / "quickshell" / "wallpaper"
CALENDAR_DIR = REPO_ROOT / "src" / "quickshell" / "calendar"


def _find_qmllint():
    return shutil.which("qmllint") or (
        "/usr/lib/qt6/bin/qmllint" if os.path.exists("/usr/lib/qt6/bin/qmllint") else None
    )


class TestBarModulesQml(unittest.TestCase):
    def test_all_face_paths_exist(self):
        registry = (BAR_DIR / "BarModuleRegistry.qml").read_text(encoding="utf-8")
        faces = re.findall(r'face:\s*"([^"]+)"', registry)
        self.assertGreater(len(faces), 0)
        for rel in faces:
            self.assertTrue(
                (BAR_DIR / rel).is_file(),
                f"Missing bar module face referenced in BarModuleRegistry.qml: {rel}",
            )

    def test_layout_imports_present_in_guide_bar(self):
        for qml_file in sorted(GUIDE_BAR_DIR.rglob("*.qml")):
            text = qml_file.read_text(encoding="utf-8")
            uses_layout = bool(re.search(r"\b(Layout\.|RowLayout\b|ColumnLayout\b|GridLayout\b|StackLayout\b)", text))
            has_import = bool(re.search(r"^\s*import\s+QtQuick\.Layouts\b", text, re.MULTILINE))
            if uses_layout:
                self.assertTrue(
                    has_import,
                    f"{qml_file.relative_to(REPO_ROOT)} uses Layout types without `import QtQuick.Layouts`",
                )

    def test_qmllint_no_unresolved_types_in_guide_bar(self):
        qmllint = _find_qmllint()
        if not qmllint:
            self.skipTest("qmllint not installed")

        qml_files = sorted(str(p) for p in GUIDE_BAR_DIR.rglob("*.qml"))
        res = subprocess.run(
            [qmllint, *qml_files],
            capture_output=True,
            text=True,
            timeout=15,
        )
        combined = f"{res.stdout}\n{res.stderr}"
        bad_lines = [
            line
            for line in combined.splitlines()
            if (line.startswith("Error:") or "[unresolved-type]" in line or "not a type" in line)
            and "Quickshell" not in line
            and "BluetoothAdapter" not in line
        ]
        self.assertEqual(bad_lines, [], f"qmllint found unresolved types:\n" + "\n".join(bad_lines))

    def test_notification_subdirs_have_valid_qmldir(self):
        for sub in ("weather", "battery"):
            sub_dir = NOTIF_DIR / sub
            qmldir = sub_dir / "qmldir"
            self.assertTrue(qmldir.is_file(), f"Missing qmldir in {sub_dir}")
            manifest = qmldir.read_text(encoding="utf-8")
            for qml in sorted(sub_dir.glob("*.qml")):
                self.assertIn(
                    f"{qml.stem} 1.0 {qml.name}",
                    manifest,
                    f"{qmldir} missing declaration for {qml.name}",
                )

    def test_bar_and_christmas_invariants(self):
        pill_base = (BAR_DIR / "BarPillFaceBase.qml").read_text(encoding="utf-8")
        self.assertIsNotNone(
            re.search(r'^\s*import\s+"\.\./"', pill_base, re.MULTILINE),
            "BarPillFaceBase.qml must import ../ for Festive",
        )

        bar_qmldir = (BAR_DIR / "qmldir").read_text(encoding="utf-8")
        for comp in ("BarChristmasUnder", "BarChristmasOver"):
            self.assertIn(f"{comp} 1.0 {comp}.qml", bar_qmldir)
            self.assertTrue((BAR_DIR / f"{comp}.qml").is_file())

        bar_mod = (BAR_DIR / "BarModule.qml").read_text(encoding="utf-8")
        self.assertNotIn("\n    clip: true\n", bar_mod)

        marquee = (REUSABLES_DIR / "display" / "MarqueeText.qml").read_text(encoding="utf-8")
        self.assertIn("TextMetrics", marquee)
        self.assertIn("Text.ElideRight", marquee)

        wp_engine = (WALLPAPER_DIR / "WallpaperEngine.qml").read_text(encoding="utf-8")
        self.assertIn("png jpg jpeg webp bmp mp4 mkv mov webm", wp_engine)

        cal_popup = (CALENDAR_DIR / "CalendarPopup.qml").read_text(encoding="utf-8")
        for needle in (
            'import "../bar/faces/christmas"',
            "CalendarChristmasUnder",
            "CalendarChristmasOver",
            "CalendarControlChristmasGlow",
            "CalendarControlChristmasOver",
            "weatherSnowAccent",
            "orbitCanvas",
            "CalendarDayCell",
        ):
            self.assertIn(needle, cal_popup, f"CalendarPopup.qml missing expected element: {needle}")

    def test_pill_faces_no_competing_inner_width_anim(self):
        bt_face = (BAR_DIR / "faces" / "bt" / "BtFace.qml").read_text(encoding="utf-8")
        wifi_face = (BAR_DIR / "faces" / "wifi" / "WifiFace.qml").read_text(encoding="utf-8")
        vol_face = (BAR_DIR / "faces" / "vol" / "VolFace.qml").read_text(encoding="utf-8")

        self.assertIn("useImplicitPillLength: !root.isVertical", bt_face)
        self.assertIn("useImplicitPillLength: !root.isVertical", wifi_face)
        self.assertIn("useImplicitPillLength: !root.isVertical && !root.isCircleStyle", vol_face)

        for name, text in (("BtFace.qml", bt_face), ("WifiFace.qml", wifi_face), ("VolFace.qml", vol_face)):
            self.assertNotIn(
                "Behavior on width",
                text,
                f"{name} must not animate inner pill width alongside BarModule.width",
            )

        for needle in ("onHasBtAdapterChanged", "onVisibleChanged", "wakeSettleTimer"):
            self.assertIn(needle, bt_face, f"BtFace.qml missing wake re-sync hook: {needle}")

    def test_selion_merge_and_updater_invariants(self):
        shell_qml = (REPO_ROOT / "src" / "quickshell" / "Shell.qml").read_text(encoding="utf-8")
        self.assertIn("Updater.start();", shell_qml)
        self.assertNotIn("DailyPing", shell_qml)
        self.assertNotIn("CommunityPresets", shell_qml)

        behavior_qml = (REPO_ROOT / "src" / "quickshell" / "guide" / "general" / "GeneralBehaviorSection.qml").read_text(encoding="utf-8")
        self.assertNotIn("section.tab", behavior_qml)
        self.assertIn("sectionRoot.tab.autoUpdate", behavior_qml)

        about_qml = (REPO_ROOT / "src" / "quickshell" / "guide" / "AboutTab.qml").read_text(encoding="utf-8")
        self.assertIn("Nathant16/Selion-dots", about_qml)
        self.assertNotIn("ilyamiro/serpantinum", about_qml)
        self.assertIn("Updater.restartToUpdate()", about_qml)

        net_py = (REPO_ROOT / "src" / "scripts" / "update" / "net.py").read_text(encoding="utf-8")
        self.assertIn("Nathant16/Selion-dots/releases/latest/download/manifest.json", net_py)

        deploy_local_py = (REPO_ROOT / "src" / "scripts" / "update" / "deploy_local.py").read_text(encoding="utf-8")
        self.assertIn("Nathant16/Selion-dots", deploy_local_py)

        disp_state = (REPO_ROOT / "src" / "quickshell" / "guide" / "display" / "DisplayMainState.qml").read_text(encoding="utf-8")
        self.assertIn("resolveNonOverlappingPosition(", disp_state)
        self.assertIn("_findContiguousPosition(", disp_state)
        self.assertIn("resolveRateForResolution(", disp_state)
        self.assertIn("Math.round(num * 10000) / 10000", disp_state)
        self.assertIn("overlapsNew", disp_state)
        self.assertIn("suppressMonitorSyncUntil(", disp_state)
        self.assertIn("onMonitorRecoveryCompleted()", disp_state)
        self.assertNotIn("resolution: m.dimensions", disp_state)

        mig_repair = REPO_ROOT / "src" / "scripts" / "update" / "migrations" / "0001-repair-monitor-layout.sh"
        self.assertTrue(mig_repair.is_file())
        self.assertIn("# scope: user", mig_repair.read_text(encoding="utf-8"))

        disp_card = (REPO_ROOT / "src" / "quickshell" / "guide" / "display" / "DisplayMonitorCard.qml").read_text(encoding="utf-8")
        self.assertIn("target: resDropdown", disp_card)
        self.assertIn("target: rateDropdown", disp_card)
        self.assertIn("resolveFramerateForResolution(", disp_card)

        comp_qml = (REPO_ROOT / "src" / "quickshell" / "singletons" / "system" / "Compositor.qml").read_text(encoding="utf-8")
        self.assertIn('return "ok"', comp_qml)
        self.assertIn("function runMonitorSync(", comp_qml)
        self.assertIn("function scheduleMonitorSync(", comp_qml)
        self.assertIn("function suppressMonitorSyncUntil(", comp_qml)
        self.assertIn('"repair", "--apply"', comp_qml)
        self.assertIn("root.scheduleMonitorSync(1200)", comp_qml)

        idle_qml = (REPO_ROOT / "src" / "quickshell" / "idle" / "Idle.qml").read_text(encoding="utf-8")
        self.assertIn("Compositor.runMonitorSync()", idle_qml)

        upd_notif = (REPO_ROOT / "src" / "quickshell" / "notifications" / "types" / "Update.qml").read_text(encoding="utf-8")
        self.assertIn("ThemeBackend.iconFont", upd_notif)
        self.assertNotIn("radius: width / 2", upd_notif)
        self.assertIn("updateGlyphMetrics.tightBoundingRect", upd_notif)

        def_notif = (REPO_ROOT / "src" / "quickshell" / "notifications" / "types" / "Default.qml").read_text(encoding="utf-8")
        self.assertIn("font.family: ThemeBackend.iconFont", def_notif)

        notif_mgr = (REPO_ROOT / "src" / "quickshell" / "notifications" / "NotificationManager.qml").read_text(encoding="utf-8")
        self.assertIn("updater.notification.app_name", notif_mgr)
        self.assertIn("software-update-available", notif_mgr)

        notif_box = (REPO_ROOT / "src" / "quickshell" / "reusables" / "display" / "NotificationBox.qml").read_text(encoding="utf-8")
        self.assertIn("groupUpdateMetrics.tightBoundingRect", notif_box)
        self.assertIn("iconPath: memberData.iconPath", notif_box)
        self.assertNotIn('text: "󰚰"\n                                                    font.family: ThemeBackend.fontFamily', notif_box)

        about_qml = (REPO_ROOT / "src" / "quickshell" / "guide" / "AboutTab.qml").read_text(encoding="utf-8")
        self.assertNotIn("⛁", about_qml)
        self.assertIn("resolveOsIcon", about_qml)
        self.assertIn("SystemInfo.osId", about_qml)

        sysinfo_qml = (REPO_ROOT / "src" / "quickshell" / "singletons" / "info" / "SystemInfo.qml").read_text(encoding="utf-8")
        self.assertIn("property string osId", sysinfo_qml)

        for excluded in (
            REPO_ROOT / "src" / "quickshell" / "singletons" / "system" / "CommunityPresets.qml",
            REPO_ROOT / "src" / "quickshell" / "singletons" / "system" / "CommunityPresetSafety.js",
            REPO_ROOT / "src" / "quickshell" / "singletons" / "system" / "WhatsNew.qml",
            REPO_ROOT / "src" / "quickshell" / "whatsnew" / "ReleaseNotes.qml",
            REPO_ROOT / "services" / "presets-worker" / "README.md",
        ):
            self.assertFalse(excluded.exists(), f"Excluded upstream file reintroduced: {excluded}")

        qs_dir = REPO_ROOT / "src" / "quickshell"
        for src_file in list(qs_dir.rglob("*.qml")) + list(qs_dir.rglob("*.js")):
            text = src_file.read_text(encoding="utf-8", errors="ignore")
            for forbidden in ("CommunityPresets", "CommunityPresetSafety", "WhatsNew", "ReleaseNotes", "PresetInstallPopup"):
                self.assertNotIn(
                    forbidden,
                    text,
                    f"{src_file.relative_to(REPO_ROOT)} still references excluded {forbidden}",
                )
            for match in re.finditer(r'^\s*\.?import\s+"([^"]+)"', text, re.MULTILINE):
                rel = match.group(1)
                if rel.startswith("qs:") or rel.endswith(".theme"):
                    continue
                self.assertTrue(
                    (src_file.parent / rel).resolve().exists(),
                    f"{src_file.relative_to(REPO_ROOT)} has broken relative import: {rel}",
                )

        app_matcher_qml = (REPO_ROOT / "src" / "quickshell" / "singletons" / "system" / "AppMatcher.qml").read_text(encoding="utf-8")
        self.assertIn("function iconSourceSize(", app_matcher_qml)
        self.assertIn("Math.max(64,", app_matcher_qml)

        for rel in (
            "launcher/Launcher.qml",
            "dock/DockItemButton.qml",
            "bar/faces/dock/BarDockButton.qml",
            "guide/bar/modules/BarDockAppsEditor.qml",
            "reusables/inputs/SearchableListPicker.qml",
            "guide/DockTab.qml",
            "popouts/DockAppMenu.qml",
            "guide/wellbeing/WellbeingHeader.qml",
            "guide/wellbeing/WellbeingBottomPanel.qml",
            "guide/wellbeing/WellbeingSettingsView.qml",
            "guide/wellbeing/WellbeingWeekDetails.qml",
            "guide/wellbeing/WellbeingLimitOverlay.qml",
            "widgets/faces/wellbeing/WellbeingFace.qml",
            "notifications/types/Default.qml",
            "reusables/display/NotificationBox.qml",
            "polkit/Polkit.qml",
            "bar/faces/tray/TrayFace.qml",
        ):
            src = (REPO_ROOT / "src" / "quickshell" / rel).read_text(encoding="utf-8")
            self.assertIn("AppMatcher.iconSourceSize(", src, f"{rel} missing AppMatcher.iconSourceSize(")
            self.assertIn("mipmap: true", src, f"{rel} missing mipmap: true")

        # Keep RAM icon glyphs aligned to NerdFont v3 U+EFC5 across all UI surfaces.
        sys_usage_src = (REPO_ROOT / "src" / "quickshell" / "quickactions" / "actions" / "SystemUsage.qml").read_text(encoding="utf-8")
        self.assertNotIn(r"\uF538", sys_usage_src)
        self.assertIn(r"\uEFC5", sys_usage_src)

        for rel in (
            "bar/faces/sysmon/SysMonFace.qml",
            "widgets/faces/usage/UsageFaceBase.qml",
            "widgets/faces/usage/UsageFaceCircleBase.qml",
            "widgets/WidgetRegistry.qml",
        ):
            src = (REPO_ROOT / "src" / "quickshell" / rel).read_text(encoding="utf-8")
            self.assertNotIn("0xF035C", src, f"{rel} still references legacy hamburger glyph 0xF035C")
            self.assertIn("0xEFC5", src, f"{rel} missing RAM glyph 0xEFC5")

        bar_sysmon_src = (REPO_ROOT / "src" / "quickshell" / "guide" / "bar" / "modules" / "BarSysmonCard.qml").read_text(encoding="utf-8")
        self.assertNotIn("\U000f061a", bar_sysmon_src)
        self.assertIn('id: "ram", icon: "\uefc5"', bar_sysmon_src)

        registry_src = (BAR_DIR / "BarModuleRegistry.qml").read_text(encoding="utf-8")
        sysmon_face_src = (BAR_DIR / "faces" / "sysmon" / "SysMonFace.qml").read_text(encoding="utf-8")
        bar_modules_settings_src = (GUIDE_BAR_DIR / "modules" / "BarModulesSettings.qml").read_text(encoding="utf-8")
        self.assertIn("BarModuleRegistry.normalizeSysmonStatList", sysmon_face_src)
        self.assertIn("BarModuleRegistry.sysmonStatsFromSettings", sysmon_face_src)
        self.assertIn("BarModuleRegistry.sysmonStatsFromSettings(barValues)", bar_modules_settings_src)
        stat_ids_match = re.search(r'readonly property var sysmonStatIds:\s*\[([^\]]+)\]', registry_src)
        self.assertIsNotNone(stat_ids_match, "Missing sysmonStatIds in BarModuleRegistry.qml")
        registry_ids = re.findall(r'"([^"]+)"', stat_ids_match.group(1))
        card_ids = re.findall(r'\{\s*id:\s*"([^"]+)"', bar_sysmon_src)
        self.assertEqual(card_ids, registry_ids)

        wp_engine_src = (REPO_ROOT / "src" / "quickshell" / "wallpaper" / "WallpaperEngine.qml").read_text(encoding="utf-8")
        lock_screen_src = (REPO_ROOT / "src" / "quickshell" / "lock" / "LockScreen.qml").read_text(encoding="utf-8")
        self.assertIn('=== "FALLBACK"', wp_engine_src)
        self.assertNotIn("barWindow.screen.name", wp_engine_src)
        self.assertIn('=== "FALLBACK"', lock_screen_src)

    def test_sysmon_stats_normalization_via_qml6(self):
        qml_bin = shutil.which("qml6") or shutil.which("qml")
        if not qml_bin:
            self.skipTest("qml6 runtime not available")

        registry_src = (BAR_DIR / "BarModuleRegistry.qml").read_text(encoding="utf-8")
        block = re.search(
            r'(readonly property var sysmonStatIds:.*?function sysmonStatsFromSettings\(bs\)\s*\{.*?\n    \})',
            registry_src,
            re.DOTALL,
        )
        self.assertIsNotNone(block, "Could not locate sysmon normalization block in BarModuleRegistry.qml")

        with tempfile.TemporaryDirectory() as td:
            harness = Path(td) / "check_sysmon.qml"
            harness.write_text(
                "import QtQuick\n\nQtObject {\n    id: registry\n    "
                + block.group(1)
                + """
    Component.onCompleted: {
        function eq(a, b, label) {
            if (JSON.stringify(a) !== JSON.stringify(b)) {
                console.error("FAIL", label, JSON.stringify(a), "vs", JSON.stringify(b));
                Qt.exit(1);
            }
        }
        eq(normalizeSysmonStatList(["cpu", "ram", "gpu", "vram"]), ["cpu", "ram"], "drop leftover gpu/vram");
        eq(normalizeSysmonStatList(["gpu", "vram"]), ["cpu", "ram", "temp"], "fallback when all unsupported");
        eq(normalizeSysmonStatList([]), [], "preserve explicit empty list");
        eq(normalizeSysmonStatList(["cpu", "ram", "cpu"]), ["cpu", "ram"], "deduplicate ids");
        eq(sysmonStatsFromSettings({ sysmonStats: ["cpu", "ram", "gpu", "vram"] }), ["cpu", "ram"], "settings array");
        eq(sysmonStatsFromSettings({ sysmon: { stats: ["temp", "gpu_temp", "disk"] } }), ["temp", "disk"], "nested stats");
        eq(sysmonStatsFromSettings({ sysmonShowCpu: true, sysmonShowRam: false, sysmonShowTemp: true, sysmonShowDisk: true }), ["cpu", "temp", "disk"], "legacy bools");
        Qt.exit(0);
    }
}
""",
                encoding="utf-8",
            )
            proc = subprocess.run(
                [qml_bin, str(harness)],
                env={"QT_QPA_PLATFORM": "offscreen", "PATH": "/usr/bin:/bin"},
                capture_output=True,
                text=True,
                timeout=15,
            )
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)

    def test_qmllint_clean_on_notifications_and_edited_bar(self):
        qmllint = _find_qmllint()
        if not qmllint:
            self.skipTest("qmllint not installed")

        targets = [
            *sorted(str(p) for p in NOTIF_DIR.rglob("*.qml")),
            str(BAR_DIR / "BarPillFaceBase.qml"),
            str(BAR_DIR / "BarChristmasUnder.qml"),
            str(BAR_DIR / "BarChristmasOver.qml"),
            str(BAR_DIR / "faces" / "christmas" / "FestivePillDecor.qml"),
            str(BAR_DIR / "faces" / "timedate" / "ChristmasFace.qml"),
            str(BAR_DIR / "faces" / "weather" / "WeatherFace.qml"),
            str(BAR_DIR / "faces" / "workspaces" / "ChristmasGiftsFace.qml"),
            str(BAR_DIR / "faces" / "media" / "MediaFace.qml"),
            str(BAR_DIR / "faces" / "media" / "MediaChristmasDecor.qml"),
            str(BAR_DIR / "faces" / "left" / "ActionsFace.qml"),
            str(BAR_DIR / "faces" / "vis" / "VisFace.qml"),
            str(BAR_DIR / "faces" / "bat" / "BatFace.qml"),
            str(BAR_DIR / "faces" / "bt" / "BtFace.qml"),
            str(BAR_DIR / "faces" / "wifi" / "WifiFace.qml"),
            str(BAR_DIR / "faces" / "vol" / "VolFace.qml"),
            str(BAR_DIR / "faces" / "wellbeing" / "WellbeingFace.qml"),
            str(CALENDAR_DIR / "CalendarPopup.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "Shell.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "singletons" / "info" / "SysData.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "lock" / "Lock.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "lock" / "LockScreen.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "idle" / "Idle.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "wallpaper" / "WallpaperEngine.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "singletons" / "theme" / "AppTheming.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "singletons" / "system" / "Updater.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "singletons" / "system" / "Compositor.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "idle" / "Idle.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "reusables" / "display" / "NotificationBox.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "AboutTab.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "singletons" / "info" / "SystemInfo.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "general" / "GeneralTab.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "general" / "GeneralBehaviorSection.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "display" / "DisplayMainState.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "display" / "DisplayMainTab.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "display" / "DisplayMonitorCard.qml"),
            str(CALENDAR_DIR / "CalendarChristmasUnder.qml"),
            str(CALENDAR_DIR / "CalendarChristmasOver.qml"),
            str(CALENDAR_DIR / "CalendarControlChristmasGlow.qml"),
            str(CALENDAR_DIR / "CalendarControlChristmasOver.qml"),
            str(REUSABLES_DIR / "display" / "WallpaperBlur.qml"),
            str(REUSABLES_DIR / "display" / "WallpaperLayerProvider.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "widgets" / "redactor" / "RedactorWorkspace.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "widgets" / "redactor" / "RedactorWindow.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "widgets" / "redactor" / "WidgetRedactor.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "widgets" / "redactor" / "WidgetProxy.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "singletons" / "system" / "AppMatcher.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "launcher" / "Launcher.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "dock" / "DockItemButton.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "bar" / "faces" / "dock" / "BarDockButton.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "bar" / "faces" / "dock" / "BarDockFace.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "bar" / "modules" / "BarDockCard.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "bar" / "modules" / "BarDockAppPicker.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "bar" / "BarModulesTab.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "widgets" / "faces" / "video" / "VideoFaceBase.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "widgets" / "faces" / "video" / "VideoFaceRect.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "widgets" / "faces" / "video" / "VideoFaceRounded.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "widgets" / "faces" / "video" / "VideoFaceRound.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "reusables" / "inputs" / "SearchableListPicker.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "DockTab.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "popouts" / "DockAppMenu.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "wellbeing" / "WellbeingHeader.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "wellbeing" / "WellbeingBottomPanel.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "wellbeing" / "WellbeingSettingsView.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "wellbeing" / "WellbeingWeekDetails.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "wellbeing" / "WellbeingLimitOverlay.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "polkit" / "Polkit.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "bar" / "faces" / "tray" / "TrayFace.qml"),
            str(BAR_DIR / "BarModuleRegistry.qml"),
            str(GUIDE_BAR_DIR / "modules" / "BarModulesSettings.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "quickactions" / "actions" / "SystemUsage.qml"),
            str(BAR_DIR / "faces" / "sysmon" / "SysMonFace.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "widgets" / "faces" / "usage" / "UsageFaceBase.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "widgets" / "faces" / "usage" / "UsageFaceCircleBase.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "widgets" / "WidgetRegistry.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "guide" / "bar" / "modules" / "BarSysmonCard.qml"),
            str(BAR_DIR / "faces" / "info" / "InfoFace.qml"),
            str(REPO_ROOT / "src" / "quickshell" / "singletons" / "system" / "RecordingState.qml"),
        ]
        res = subprocess.run(
            [qmllint, "-I", str(REPO_ROOT / "src" / "quickshell"), *targets],
            capture_output=True,
            text=True,
            timeout=20,
        )
        combined = f"{res.stdout}\n{res.stderr}"
        bad_lines = [
            line
            for line in combined.splitlines()
            if (
                line.startswith("Error:")
                or "[unresolved-type]" in line
                or "not a type" in line
                or "was not found" in line
                or "parent.parent.radius" in line
            )
            and "Quickshell" not in line
            and "BluetoothAdapter" not in line
        ]
        self.assertEqual(bad_lines, [], f"qmllint found issues:\n" + "\n".join(bad_lines))

    def test_qmllint_all_quickshell_files_no_missing_imports(self):
        qmllint = _find_qmllint()
        if not qmllint:
            self.skipTest("qmllint not installed")

        qs_root = REPO_ROOT / "src" / "quickshell"
        all_qml = sorted(str(p) for p in qs_root.rglob("*.qml"))
        res = subprocess.run(
            [qmllint, "-I", str(qs_root), *all_qml],
            capture_output=True,
            text=True,
            timeout=180,
        )
        combined = f"{res.stdout}\n{res.stderr}"
        bad_lines = [
            line
            for line in combined.splitlines()
            if (
                line.startswith("Error:")
                or "was not found" in line
                or "not a type" in line
                or "Failed to import" in line
                or "[syntax]" in line
                or "[missing-component]" in line
                or "[compiler]" in line
                or (
                    ("[duplicate-property-binding]" in line or "Duplicate binding on property" in line)
                    and "Cannot combine value source" not in line
                )
            )
            and not any(
                allowed in line
                for allowed in ("Quickshell", "QtQuick", "AuthFlow", "BluetoothAdapter", "qs:@")
            )
        ]
        self.assertEqual(bad_lines, [], f"qmllint found import/syntax errors:\n" + "\n".join(bad_lines))

        sys_sliders = (qs_root / "syspanel" / "SystemPanelSliders.qml").read_text(encoding="utf-8")
        self.assertIn("visible: panel.brightnessSupported", sys_sliders)
        self.assertNotIn("visible: Brightness.available", sys_sliders)

    def test_reusables_qmldir_declares_all_subcomponents(self):
        reusables_dir = REPO_ROOT / "src" / "quickshell" / "reusables"
        qmldir_path = reusables_dir / "qmldir"
        declared = set()
        for line in qmldir_path.read_text(encoding="utf-8").splitlines():
            parts = line.strip().split()
            if len(parts) >= 3 and not parts[0].startswith("#"):
                declared.add(parts[-1])

        sub_qmldirs = {p.parent for p in reusables_dir.rglob("qmldir") if p != qmldir_path}
        missing = []
        for qml_file in sorted(reusables_dir.rglob("*.qml")):
            cur = qml_file.parent
            owned_by_sub = False
            while cur != reusables_dir:
                if cur in sub_qmldirs:
                    owned_by_sub = True
                    break
                cur = cur.parent
            if not owned_by_sub:
                rel = qml_file.relative_to(reusables_dir).as_posix()
                if rel not in declared:
                    missing.append(rel)
        self.assertEqual(missing, [], f"reusables/qmldir is missing declarations for: {missing}")

    def test_recording_indicator_invariants(self):
        caching_sh = (REPO_ROOT / "src" / "scripts" / "caching.sh").read_text(encoding="utf-8")
        self.assertIn('qs_ensure_cache "recording"', caching_sh)

        rec_state = (REPO_ROOT / "src" / "quickshell" / "singletons" / "system" / "RecordingState.qml").read_text(
            encoding="utf-8"
        )
        self.assertIn("recDirReady", rec_state)
        self.assertRegex(rec_state, r"path:[^\n]*root\.recDirReady[^\n]*\?")
        self.assertRegex(rec_state, r"watchChanges:\s*root\.watching\s*&&\s*root\.recDirReady")
        self.assertIn('target: "recording"', rec_state)
        self.assertIn("function refresh()", rec_state)
        self.assertIn("_checkPending", rec_state)

        info_face = (BAR_DIR / "faces" / "info" / "InfoFace.qml").read_text(encoding="utf-8")
        self.assertIn("!root.showLayout && (!barWindow || barWindow.isStartupReady)", info_face)

        screenshot_sh = (REPO_ROOT / "src" / "scripts" / "screenshot.sh").read_text(encoding="utf-8")
        self.assertIn("notify_recording_state()", screenshot_sh)
        self.assertIn("ipc call recording refresh", screenshot_sh)
        self.assertGreaterEqual(screenshot_sh.count("notify_recording_state"), 4)

    def test_power_tab_and_collapsible_section_invariants(self):
        collapsible = (
            REPO_ROOT / "src" / "quickshell" / "reusables" / "guide" / "CollapsibleSection.qml"
        ).read_text(encoding="utf-8")
        self.assertIn("property bool allowed: true", collapsible)
        self.assertIn("visible: allowed && openProgress > 0.001", collapsible)
        self.assertIn("Layout.preferredHeight: implicitHeight", collapsible)

        power_tab = (REPO_ROOT / "src" / "quickshell" / "guide" / "PowerTab.qml").read_text(encoding="utf-8")
        self.assertIn("function enqueueCmd(", power_tab)
        self.assertIn("property int mutationSeq:", power_tab)
        self.assertIn("property var optStates:", power_tab)
        self.assertIn("function sameOptSchema(", power_tab)
        self.assertIn("allowed: settingsCol.hasPowerSaverOptions", power_tab)
        self.assertNotIn("visible: settingsCol.hasPowerSaverOptions", power_tab)
        self.assertIn("target: profileDropdown", power_tab)
        self.assertIn("target: cpuFreqSwitch", power_tab)

    def test_marquee_text_and_system_info_invariants(self):
        marquee = (REUSABLES_DIR / "display" / "MarqueeText.qml").read_text(encoding="utf-8")
        self.assertNotIn("alignedX", marquee)
        self.assertIn("x: 0", marquee)

        sysinfo = (
            REPO_ROOT / "src" / "quickshell" / "singletons" / "info" / "SystemInfo.qml"
        ).read_text(encoding="utf-8")
        self.assertIn("df -P -B1 /", sysinfo)
        self.assertIn("getent passwd", sysinfo)

        about_tab = (REPO_ROOT / "src" / "quickshell" / "guide" / "AboutTab.qml").read_text(encoding="utf-8")
        self.assertIn("SystemInfo.registerUptime()", about_tab)
        self.assertIn("SystemInfo.unregisterUptime()", about_tab)

    def test_plugin_semver_normalization_for_four_part_versions(self):
        util_js = (REPO_ROOT / "src" / "quickshell" / "plugins" / "PluginUtil.js").read_text(encoding="utf-8")
        self.assertIn("function semverVersion(", util_js)

        pm_qml = (REPO_ROOT / "src" / "quickshell" / "plugins" / "PluginManager.qml").read_text(encoding="utf-8")
        self.assertIn("Util.semverVersion(text())", pm_qml)

        cli_sh = (REPO_ROOT / "bin" / "serpantinum").read_text(encoding="utf-8")
        self.assertIn("cli_core_semver", cli_sh)

    def test_v283_upstream_merge_invariants(self):
        bar_layout = (BAR_DIR / "BarLayout.qml").read_text(encoding="utf-8")
        self.assertIn("import Quickshell", bar_layout)
        self.assertIn("BarModuleRegistry.pluginIds", bar_layout)

        wb_daily = (REPO_ROOT / "src" / "quickshell" / "guide" / "wellbeing" / "WellbeingDailyView.qml").read_text(
            encoding="utf-8"
        )
        self.assertIn('import "../../"', wb_daily)

        wb_state = (REPO_ROOT / "src" / "quickshell" / "guide" / "wellbeing" / "WellbeingState.qml").read_text(
            encoding="utf-8"
        )
        self.assertIn("function runStatsPoller()", wb_state)
        self.assertIn("if (wasPending && hadLive)", wb_state)

        gen_behavior = (
            REPO_ROOT / "src" / "quickshell" / "guide" / "general" / "GeneralBehaviorSection.qml"
        ).read_text(encoding="utf-8")
        self.assertIn("sectionRoot.tab", gen_behavior)
        self.assertNotIn("section.tab", gen_behavior)
        self.assertIn("quickactionsFreeFullscreenEdges", gen_behavior)
        self.assertIn("settingsSeparateWindow", gen_behavior)

        gen_tab = (REPO_ROOT / "src" / "quickshell" / "guide" / "general" / "GeneralTab.qml").read_text(
            encoding="utf-8"
        )
        self.assertNotIn("DailyPing", gen_tab)
        self.assertNotIn("dailyPing", gen_tab)

        osd_tab = (REPO_ROOT / "src" / "quickshell" / "guide" / "OnScreenDisplayTab.qml").read_text(
            encoding="utf-8"
        )
        self.assertIn("osd_note_reminder_duration", osd_tab)
        self.assertIn("PluginCards", osd_tab)

        screenshot_tab = (
            REPO_ROOT / "src" / "quickshell" / "guide" / "screenshot" / "ScreenshotTab.qml"
        ).read_text(encoding="utf-8")
        self.assertIn("isBase", screenshot_tab)
        self.assertIn("screenshotSubfolder", screenshot_tab)
        self.assertIn("PluginCards", screenshot_tab)

        welcome_tab = (REPO_ROOT / "src" / "quickshell" / "guide" / "WelcomeTab.qml").read_text(encoding="utf-8")
        self.assertNotIn("CommunityPresets", welcome_tab)

        pm_qml = (REPO_ROOT / "src" / "quickshell" / "plugins" / "PluginManager.qml").read_text(encoding="utf-8")
        self.assertNotIn("CommunityPresets", pm_qml)

        about_tab = (REPO_ROOT / "src" / "quickshell" / "guide" / "AboutTab.qml").read_text(encoding="utf-8")
        self.assertIn("so Selion went back to", about_tab)
        self.assertNotIn("so Serpantinum went back to", about_tab)

        settings_win = (REPO_ROOT / "src" / "quickshell" / "guide" / "SettingsWindow.qml").read_text(
            encoding="utf-8"
        )
        self.assertIn("Selion:", settings_win)
        self.assertNotIn("Serpantinum:", settings_win)

        daemon_sh = (REPO_ROOT / "bin" / "serpantinumd").read_text(encoding="utf-8")
        self.assertIn("plugins_may_crash", daemon_sh)
        self.assertIn("update_unproven", daemon_sh)


if __name__ == "__main__":
    unittest.main()
