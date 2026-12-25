#!/usr/bin/env python3
"""Tests for Notes reminder formatting, adaptive +15m/5m stepping, i18n coverage, and QML behavior."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

try:
    from PySide6.QtCore import QCoreApplication, QDate, QLocale
    from PySide6.QtQml import QJSEngine
    HAS_PYSIDE6 = True
except ImportError:
    QCoreApplication = None  # type: ignore[assignment]
    QDate = None  # type: ignore[assignment]
    QLocale = None  # type: ignore[assignment]
    QJSEngine = None  # type: ignore[assignment]
    HAS_PYSIDE6 = False

REPO_ROOT = Path(__file__).resolve().parents[2]
NOTES_FORMAT_JS = REPO_ROOT / "src" / "quickshell" / "quickactions" / "actions" / "NotesFormat.js"
LANG_DIR = REPO_ROOT / "src" / "assets" / "languages"

EXPECTED_LANGS = {
    "ar", "az", "bg", "bn", "de", "en", "es", "fa", "fr", "hi", "hr", "hy", "id",
    "it", "ja", "ko", "nl", "pl", "pt", "ru", "sr", "tr", "ua", "vi", "zh", "zh_tw",
}


@unittest.skipUnless(HAS_PYSIDE6, "PySide6 not installed")
class TestNoteReminders(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls._app = QCoreApplication.instance() or QCoreApplication([])
        js_src = NOTES_FORMAT_JS.read_text(encoding="utf-8")
        # Strip QML `.pragma library` directive for pure QJSEngine evaluation
        js_src = "\n".join(line for line in js_src.splitlines() if not line.strip().startswith(".pragma"))
        cls.engine = QJSEngine()
        res = cls.engine.evaluate(js_src)
        if res.isError():
            raise RuntimeError(f"Failed evaluating NotesFormat.js: {res.toString()}")

    def _call_compute_today(self, year, month, day, hour, minute, step=5):
        out = self.engine.evaluate(
            f"computeTodayReminderMinutes(new Date({year}, {month - 1}, {day}, {hour}, {minute}, 0, 0), {step})"
        )
        self.assertFalse(out.isError(), out.toString())
        return {
            "rolledTomorrow": out.property("rolledTomorrow").toBool(),
            "minMinutes": int(out.property("minMinutes").toInt()),
            "defaultMinutes": int(out.property("defaultMinutes").toInt()),
        }

    def test_today_adaptive_default_plus_15_and_5m_grid(self):
        # 12:03 -> min valid future 5m slot is 12:05 (725), default +15m snapped up is 12:20 (740)
        res = self._call_compute_today(2026, 11, 30, 12, 3, 5)
        self.assertFalse(res["rolledTomorrow"])
        self.assertEqual(res["minMinutes"], 12 * 60 + 5)
        self.assertEqual(res["defaultMinutes"], 12 * 60 + 20)
        self.assertEqual(res["defaultMinutes"] % 5, 0)

        # Exact multiple: 00:50 -> +15m = 01:05 (65), min = 00:55 (55)
        res2 = self._call_compute_today(2026, 11, 30, 0, 50, 5)
        self.assertFalse(res2["rolledTomorrow"])
        self.assertEqual(res2["minMinutes"], 55)
        self.assertEqual(res2["defaultMinutes"], 65)

        # Late night 23:50 -> still fits 23:55 today without overflowing into 24:00
        res3 = self._call_compute_today(2026, 11, 30, 23, 50, 5)
        self.assertFalse(res3["rolledTomorrow"])
        self.assertEqual(res3["minMinutes"], 23 * 60 + 55)
        self.assertEqual(res3["defaultMinutes"], 23 * 60 + 55)

        # After last 5m slot of today (23:56) -> rolls cleanly to tomorrow 00:15
        res4 = self._call_compute_today(2026, 11, 30, 23, 56, 5)
        self.assertTrue(res4["rolledTomorrow"])
        self.assertEqual(res4["minMinutes"], 0)
        self.assertEqual(res4["defaultMinutes"], 15)

        # 1m test mode: next minute allowed immediately, +15m default exact
        res5 = self._call_compute_today(2026, 11, 30, 12, 3, 1)
        self.assertFalse(res5["rolledTomorrow"])
        self.assertEqual(res5["minMinutes"], 12 * 60 + 4)
        self.assertEqual(res5["defaultMinutes"], 12 * 60 + 18)

        # 1m test mode at 23:59 -> rolls to tomorrow 00:15
        res6 = self._call_compute_today(2026, 11, 30, 23, 59, 1)
        self.assertTrue(res6["rolledTomorrow"])
        self.assertEqual(res6["minMinutes"], 0)
        self.assertEqual(res6["defaultMinutes"], 15)

    def test_all_25_languages_have_reminder_and_date_keys_and_valid_qt_formats(self):
        files = {p.stem: p for p in LANG_DIR.glob("*.json")}
        self.assertEqual(set(files.keys()), EXPECTED_LANGS)

        sample_date = QDate(2026, 11, 11)
        for code, path in sorted(files.items()):
            with self.subTest(lang=code):
                data = json.loads(path.read_text(encoding="utf-8"))
                notes = data["quickactions"]["notes"]
                for key in ("reminder_title", "reminder_time_label", "reminder_banner_label", "test_reminder_banner", "no_notes_for_date"):
                    self.assertIn(key, notes)
                    self.assertTrue(notes[key].strip(), f"Empty {key} in {code}")
                self.assertIn("{seconds}", notes["test_reminder_banner"])

                dt = data["datetime"]
                for key in ("short_month_day", "short_month_day_year"):
                    self.assertIn(key, dt)
                    self.assertTrue(dt[key].strip(), f"Empty {key} in {code}")

                qt_loc = QLocale("uk_UA" if code == "ua" else code)
                short_str = qt_loc.toString(sample_date, dt["short_month_day"])
                year_str = qt_loc.toString(sample_date, dt["short_month_day_year"])
                self.assertTrue(short_str.strip())
                self.assertTrue(year_str.strip())
                # Ensure year appears in cross-year variant
                self.assertTrue("2026" in year_str or "٢٠٢٦" in year_str or "۲۰۲۶" in year_str or "২০২৬" in year_str)

    def test_list_snippet_omits_empty_content(self):
        for expr in ("listSnippet('')", "listSnippet(null)", "listSnippet('   \\n\\t  ')"):
            out = self.engine.evaluate(expr)
            self.assertFalse(out.isError(), out.toString())
            self.assertEqual(out.toString(), "", f"Expected empty string for {expr}")

        non_empty = self.engine.evaluate("listSnippet('\\n  Первая строка\\nВторая строка  ')")
        self.assertFalse(non_empty.isError(), non_empty.toString())
        self.assertEqual(non_empty.toString(), "Первая строка Вторая строка")

    def test_notes_for_date_includes_expired_and_sorts_chronologically(self):
        script = """
        (function() {
            var list = [
                { id: "n_no_rem", title: "No reminder", updatedAt: 1000 },
                { id: "n_late_active", title: "Evening", remindAt: new Date(2026, 10, 30, 21, 15).getTime(), reminded: false, pinned: false, createdAt: 10 },
                { id: "n_early_expired", title: "Morning fired", remindAt: new Date(2026, 10, 30, 8, 5).getTime(), reminded: true, pinned: false, createdAt: 20 },
                { id: "n_other_day", title: "Tomorrow", remindAt: new Date(2026, 11, 1, 9, 0).getTime(), reminded: false, pinned: true, createdAt: 30 },
                { id: "n_mid_expired", title: "Noon fired", remindAt: new Date(2026, 10, 30, 12, 30).getTime(), reminded: true, pinned: true, createdAt: 40 }
            ];
            var out = notesForDate(list, 2026, 10, 30);
            return out.map(function(x) { return x.id; }).join(",");
        })()
        """
        res = self.engine.evaluate(script)
        self.assertFalse(res.isError(), res.toString())
        self.assertEqual(res.toString(), "n_early_expired,n_mid_expired,n_late_active")

        def_script = """
        (function() {
            var now = new Date(2026, 10, 30, 14, 10, 0, 0);
            return {
                today: defaultRemindAtForDate(2026, 10, 30, now, 5),
                future: defaultRemindAtForDate(2026, 11, 5, now, 5),
                past: defaultRemindAtForDate(2026, 10, 25, now, 5)
            };
        })()
        """
        dres = self.engine.evaluate(def_script)
        self.assertFalse(dres.isError(), dres.toString())
        today_r = dres.property("today")
        future_r = dres.property("future")
        past_r = dres.property("past")
        self.assertFalse(today_r.property("reminded").toBool())
        self.assertFalse(future_r.property("reminded").toBool())
        self.assertTrue(past_r.property("reminded").toBool())

    def test_note_reminders_qml_test_after_osd_and_queue(self):
        qml_bin = shutil.which("qml6") or shutil.which("qml")
        if not qml_bin:
            self.skipTest("qml6 runtime not available")

        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            qs_dir = tmp / "imports/Quickshell"
            (qs_dir / "Io").mkdir(parents=True)

            (qs_dir / "qmldir").write_text(
                "module Quickshell\nsingleton Quickshell 1.0 Quickshell.qml\n",
                encoding="utf-8",
            )
            (qs_dir / "Quickshell.qml").write_text(
                "pragma Singleton\nimport QtQuick\nItem { property var screens: [] }\n",
                encoding="utf-8",
            )
            (qs_dir / "Io/qmldir").write_text(
                "module Quickshell.Io\nFileView 1.0 FileView.qml\nIpcHandler 1.0 IpcHandler.qml\n",
                encoding="utf-8",
            )
            (qs_dir / "Io/FileView.qml").write_text(
                "import QtQuick\nItem {\n"
                "    property string path: ''\n"
                "    property bool printErrors: false\n"
                "    property bool watchChanges: false\n"
                "    signal fileChanged()\n"
                "    signal loaded()\n"
                "    signal loadFailed()\n"
                "    function text() { return ''; }\n"
                "    function setText(v) {}\n"
                "    function reload() {}\n"
                "}\n",
                encoding="utf-8",
            )
            (qs_dir / "Io/IpcHandler.qml").write_text(
                "import QtQuick\nQtObject { property string target: '' }\n",
                encoding="utf-8",
            )

            app_dir = tmp / "app"
            sys_out = app_dir / "singletons/system"
            qa_out = app_dir / "quickactions/actions"
            sys_out.mkdir(parents=True)
            qa_out.mkdir(parents=True)

            shutil.copy(REPO_ROOT / "src/quickshell/singletons/system/NoteReminders.qml", sys_out / "NoteReminders.qml")
            shutil.copy(NOTES_FORMAT_JS, qa_out / "NotesFormat.js")

            stubs = {
                "Caching.qml": "pragma Singleton\nimport QtQuick\nItem { function getStateDir(x) { return '/tmp'; } }\n",
                "Compositor.qml": "pragma Singleton\nimport QtQuick\nItem { function focusedScreen() { return null; } }\n",
                "Config.qml": "pragma Singleton\nimport QtQuick\nItem {\n    property var rawSettings: ({ osd: { noteReminderDuration: 9 } })\n    signal settingsLoaded()\n    function getSetting(k, fb) { return rawSettings[k] !== undefined ? rawSettings[k] : fb; }\n}\n",
                "DateTime.qml": "pragma Singleton\nimport QtQuick\nItem { property var now: new Date(); property string timeFormat: 'HH:mm' }\n",
                "I18n.qml": "pragma Singleton\nimport QtQuick\nItem {\n    property string currentLang: 'en'\n    property string qtLocaleName: 'en'\n    function t(k, a) {\n        if (k === 'quickactions.notes.test_reminder_banner' && a && a.seconds !== undefined) return 'Test reminder banner — closes in ' + a.seconds + 's';\n        return typeof a === 'string' ? a : k;\n    }\n}\n",
                "OsdController.qml": (
                    "pragma Singleton\nimport QtQuick\nItem {\n"
                    "    property bool isVisible: false\n"
                    "    property bool hasVisualHost: false\n"
                    "    property real visualProgress: 0.0\n"
                    "    property bool visualAnimating: false\n"
                    "    property string kind: ''\n"
                    "    property int showCount: 0\n"
                    "    property int hideCount: 0\n"
                    "    property var screen: null\n"
                    "    function show(k) { kind = k || 'volume'; showCount++; isVisible = true; }\n"
                    "    function hide() { hideCount++; isVisible = false; }\n"
                    "    function cancelHide() {}\n"
                    "}\n"
                ),
                "ShellRouter.qml": "pragma Singleton\nimport QtQuick\nItem { property string lastOpened: ''; function open(t, a, s) { lastOpened = t; } }\n",
                "ShellSurfaces.qml": "pragma Singleton\nimport QtQuick\nItem { property bool isLocked: false }\n",
                "Sounds.qml": "pragma Singleton\nimport QtQuick\nItem { function play(p) {} function playSfx(p) {} }\n",
            }
            for fname, body in stubs.items():
                (app_dir / fname).write_text(body, encoding="utf-8")

            (app_dir / "qmldir").write_text(
                "\n".join([
                    "singleton NoteReminders 1.0 singletons/system/NoteReminders.qml",
                    *[f"singleton {k[:-4]} 1.0 {k}" for k in stubs],
                ]) + "\n",
                encoding="utf-8",
            )

            harness = app_dir / "test_harness.qml"
            harness.write_text(
                """import QtQuick
import "."

Item {
    id: root
    property int phase: 0

    function fail(msg) {
        console.error(msg);
        Qt.exit(1);
    }

    Timer {
        id: guardTimer
        interval: 4000
        running: true
        onTriggered: root.fail("timeout in phase " + root.phase)
    }

    Timer {
        id: stepTimer
        interval: 450
        repeat: false
        onTriggered: {
            if (root.phase === 1) {
                if (!NoteReminders.bannerVisible || !NoteReminders.activeReminder) {
                    root.fail("test reminder banner did not open after OSD closed");
                }
                if (NoteReminders.activeReminder.title !== "Test reminder banner — closes in 9s") {
                    root.fail("unexpected title: " + NoteReminders.activeReminder.title);
                }
                if (NoteReminders.bannerDurationSeconds !== 9) {
                    root.fail("expected duration 9, got " + NoteReminders.bannerDurationSeconds);
                }
                // Reset and verify queued banners survive openCalendarTarget click
                NoteReminders.pendingQueue = [];
                NoteReminders.bannerVisible = false;
                NoteReminders.enqueueReminder({ id: "q1", title: "First", remindAt: Date.now() });
                NoteReminders.enqueueReminder({ id: "q2", title: "Second", remindAt: Date.now() });
                if (!NoteReminders.bannerVisible || NoteReminders.activeReminder.title !== "First") {
                    root.fail("expected First banner active");
                }
                if (NoteReminders.pendingQueue.length !== 1) {
                    root.fail("expected q2 queued");
                }
                NoteReminders.openCalendarTarget(null);
                if (ShellRouter.lastOpened !== "calendar") {
                    root.fail("calendar did not open");
                }
                if (NoteReminders.bannerVisible || NoteReminders.pendingQueue.length !== 1) {
                    root.fail("openCalendarTarget should dismiss only current banner and keep queue");
                }
                root.phase = 2;
                stepTimer.start();
            } else if (root.phase === 2) {
                if (!NoteReminders.bannerVisible || !NoteReminders.activeReminder || NoteReminders.activeReminder.title !== "Second") {
                    root.fail("second queued reminder did not appear after calendar click");
                }
                Qt.exit(0);
            }
        }
    }

    Component.onCompleted: {
        NoteReminders.restoreNotes("[]");
        OsdController.isVisible = true;
        NoteReminders.scheduleTestAfterOsd();
        if (!NoteReminders.pendingTestAfterOsd || NoteReminders.bannerVisible) {
            fail("test reminder must wait until OSD closes");
        }
        OsdController.isVisible = false;
        root.phase = 1;
        stepTimer.start();
    }
}
""",
                encoding="utf-8",
            )

            proc = subprocess.run(
                [qml_bin, "-I", str(tmp / "imports"), "-I", str(app_dir), str(harness)],
                env={"QT_QPA_PLATFORM": "offscreen", "PATH": "/usr/bin:/bin"},
                capture_output=True,
                text=True,
                timeout=15,
            )
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)

            harness_restart = app_dir / "test_restart_harness.qml"
            harness_restart.write_text(
                """import QtQuick
import "."

Item {
    id: root
    property int step: 0

    function fail(msg) {
        console.error(msg);
        Qt.exit(1);
    }

    function assertTrue(cond, msg) {
        if (!cond) fail(msg);
    }

    Timer {
        id: guardTimer
        interval: 6000
        running: true
        onTriggered: root.fail("timeout at step " + root.step)
    }

    Timer {
        id: tickTimer
        interval: 60
        repeat: false
        onTriggered: {
            if (root.step === 1) {
                // Case 1: Trigger while OSD #1 is OPENING -> waits for open finish, hides OSD #1, waits close finish, then starts OSD #2 (and never spawns stale banner #1)
                OsdController.visualProgress = 1.0;
                OsdController.visualAnimating = false;
                root.assertTrue(!OsdController.isVisible, "expected OSD #1 to hide immediately once opening finished");
                root.assertTrue(NoteReminders.testOsdPhase === "waiting_osd_close", "expected waiting_osd_close phase, got " + NoteReminders.testOsdPhase);
                root.assertTrue(OsdController.showCount === 1, "OSD #2 must not start before OSD #1 finishes closing");
                OsdController.visualProgress = 0.0;
                OsdController.visualAnimating = false;
                root.step = 2;
                tickTimer.interval = 60;
                tickTimer.start();
            } else if (root.step === 2) {
                root.assertTrue(OsdController.showCount === 2 && OsdController.isVisible, "OSD #2 should have started after OSD #1 closed");
                root.assertTrue(!NoteReminders.bannerVisible, "stale banner #1 must not appear when OSD #1 was cancelled");

                // Case 2: User clicks Test OSD while OSD #2 is CLOSING during gap timer
                OsdController.visualProgress = 1.0;
                OsdController.visualAnimating = false;
                OsdController.hide();
                OsdController.visualProgress = 0.45;
                OsdController.visualAnimating = true;
                NoteReminders.triggerOsdTest();
                root.assertTrue(!NoteReminders.pendingTestAfterOsd, "old pendingTestAfterOsd must be cleared");
                root.assertTrue(NoteReminders.testOsdPhase === "waiting_osd_close", "expected waiting_osd_close during closing animation");
                root.assertTrue(OsdController.showCount === 2, "must finish close before starting OSD #3");
                OsdController.visualProgress = 0.0;
                OsdController.visualAnimating = false;
                root.step = 3;
                tickTimer.interval = 60;
                tickTimer.start();
            } else if (root.step === 3) {
                root.assertTrue(OsdController.showCount === 3 && OsdController.isVisible, "OSD #3 should start after OSD #2 close finished");

                // Let OSD #3 finish normally so Banner #2 appears (simulate animation finish -> wait 420ms for 340ms gap timer)
                OsdController.visualProgress = 1.0;
                OsdController.visualAnimating = false;
                OsdController.hide();
                OsdController.visualProgress = 0.0;
                OsdController.visualAnimating = false;
                root.step = 4;
                tickTimer.interval = 420;
                tickTimer.start();
            } else if (root.step === 4) {
                root.assertTrue(NoteReminders.bannerVisible && NoteReminders._isTestOsdBanner(NoteReminders.activeReminder), "Test Banner should now be visible");

                // Case 3: User clicks Test OSD while Test Banner is OPENING -> wait open finish, then immediately hide, then close -> launch OSD #4
                NoteReminders.bannerVisualProgress = 0.35;
                NoteReminders.bannerVisualAnimating = true;
                NoteReminders.triggerOsdTest();
                root.assertTrue(NoteReminders.bannerVisible, "Banner must finish opening first before hiding");
                root.assertTrue(NoteReminders.testOsdPhase === "waiting_banner_open_to_hide", "expected waiting_banner_open_to_hide");

                NoteReminders.bannerVisualProgress = 1.0;
                NoteReminders.bannerVisualAnimating = false;
                root.assertTrue(!NoteReminders.bannerVisible, "Banner must hide right after finishing open animation");
                root.assertTrue(NoteReminders.testOsdPhase === "waiting_banner_close", "expected waiting_banner_close");
                root.assertTrue(OsdController.showCount === 3, "OSD #4 must wait for banner closing");

                NoteReminders.bannerVisualProgress = 0.0;
                NoteReminders.bannerVisualAnimating = false;
                root.step = 5;
                tickTimer.interval = 60;
                tickTimer.start();
            } else if (root.step === 5) {
                root.assertTrue(OsdController.showCount === 4 && OsdController.isVisible, "OSD #4 should start after banner closed");

                // Wait for banner again, then Case 4: click while banner is STEADY -> hides immediately -> close -> launch OSD #5
                OsdController.hide();
                root.step = 6;
                tickTimer.interval = 420;
                tickTimer.start();
            } else if (root.step === 6) {
                root.assertTrue(NoteReminders.bannerVisible, "Banner should open for steady hide test");
                NoteReminders.bannerVisualProgress = 1.0;
                NoteReminders.bannerVisualAnimating = false;
                NoteReminders.triggerOsdTest();
                root.assertTrue(!NoteReminders.bannerVisible, "Steady banner must hide immediately on new test");
                root.assertTrue(NoteReminders.testOsdPhase === "waiting_banner_close", "expected waiting_banner_close for steady banner");

                // Case 5 (already mid-close): duplicate click during closing must wait for closing finish and still launch only once
                NoteReminders.bannerVisualProgress = 0.3;
                NoteReminders.bannerVisualAnimating = true;
                NoteReminders.triggerOsdTest();
                root.assertTrue(OsdController.showCount === 4, "must still wait for banner close animation");
                NoteReminders.bannerVisualProgress = 0.0;
                NoteReminders.bannerVisualAnimating = false;
                root.step = 7;
                tickTimer.interval = 60;
                tickTimer.start();
            } else if (root.step === 7) {
                root.assertTrue(OsdController.showCount === 5 && OsdController.isVisible, "OSD #5 should launch once after banner closed");
                Qt.exit(0);
            }
        }
    }

    Component.onCompleted: {
        NoteReminders.restoreNotes("[]");
        OsdController.hasVisualHost = true;
        NoteReminders.hasBannerHost = true;

        // Start Test #1 while idle
        NoteReminders.triggerOsdTest();
        assertTrue(OsdController.showCount === 1 && OsdController.isVisible, "OSD #1 should open immediately");

        // Click Test OSD during OSD #1 OPENING animation
        OsdController.visualProgress = 0.4;
        OsdController.visualAnimating = true;
        NoteReminders.triggerOsdTest();
        assertTrue(NoteReminders.testOsdPhase === "waiting_osd_open_to_hide", "expected waiting_osd_open_to_hide");
        assertTrue(!NoteReminders.pendingTestAfterOsd, "old test's second banner must be cancelled");

        root.step = 1;
        tickTimer.interval = 40;
        tickTimer.start();
    }
}
""",
                encoding="utf-8",
            )
            proc2 = subprocess.run(
                [qml_bin, "-I", str(tmp / "imports"), "-I", str(app_dir), str(harness_restart)],
                env={"QT_QPA_PLATFORM": "offscreen", "PATH": "/usr/bin:/bin"},
                capture_output=True,
                text=True,
                timeout=15,
            )
            self.assertEqual(proc2.returncode, 0, proc2.stdout + proc2.stderr)

    def test_clock_embedded_notes_left_calendar_integration(self):
        """Verifies that in clock mode (dateFilterEnabled: true), reminderBtn is hidden,
        drawer cannot slide out, and left calendar clicks update the note being edited."""
        notes_qml = REPO_ROOT / "src/quickshell/quickactions/actions/Notes.qml"
        cal_qml = REPO_ROOT / "src/quickshell/calendar/CalendarPopup.qml"
        notes_src = notes_qml.read_text(encoding="utf-8")
        cal_src = cal_qml.read_text(encoding="utf-8")

        # 1. Verification of showReminderButton in Notes.qml
        self.assertIn("property bool showReminderButton: !dateFilterEnabled", notes_src)
        self.assertIn("visible: root.showReminderButton", notes_src)
        self.assertIn("function setEditingDate(year, month, day)", notes_src)
        self.assertIn("effectiveDrawerWidth + root.reminderDrawerGap", notes_src)
        self.assertIn("readonly property real baseEditorWidth: Math.max(0, root.baseW - root.s(20))", notes_src)
        self.assertIn("return root.baseEditorWidth;", notes_src)

        # 2. Verification of CalendarPopup.qml integration
        self.assertIn("notes.setEditingDate(year, month, day)", cal_src)
        self.assertIn("showReminderButton: false", cal_src)
        # Verify card width does NOT expand to 616 when editing or reminder picker is triggered
        self.assertNotIn("616", cal_src)
        self.assertIn("width: window.vertical ? (parent.width - window.s(40)) : window.s(460)", cal_src)

        # 3. Direct logic simulation of setEditingDate with QJSEngine
        js_code = """
(function() {
    function setEditingDate(state, year, month, day) {
        if (year <= 0 || day <= 0) return;
        state.filterYear = year;
        state.filterMonth = month;
        state.filterDay = day;

        let hours = 12, minutes = 0, hadExistingTime = false;
        if (state.editingRemindAt > 0) {
            let prevDate = new Date(state.editingRemindAt);
            if (!isNaN(prevDate.getTime())) {
                hours = prevDate.getHours();
                minutes = prevDate.getMinutes();
                hadExistingTime = true;
            }
        }

        if (!hadExistingTime || state._autoAnchoredNewDraft) {
            let def = defaultRemindAtForDate(year, month, day, new Date(), 5);
            state.editingRemindAt = def.remindAt;
            state.editingReminded = def.reminded;
        } else {
            let targetDate = new Date(year, month, day, hours, minutes, 0, 0);
            state.editingRemindAt = targetDate.getTime();
            state.editingReminded = (targetDate.getTime() <= Date.now());
        }
        state._autoAnchoredNewDraft = false;
        state.editingReminderDirty = true;
    }

    let noteState = {
        isEditing: true,
        filterYear: 2026,
        filterMonth: 10,
        filterDay: 20,
        editingRemindAt: new Date(2026, 10, 20, 15, 0, 0, 0).getTime(),
        editingReminded: false,
        _autoAnchoredNewDraft: false,
        editingReminderDirty: false
    };

    setEditingDate(noteState, 2026, 10, 25);
    let updatedDate = new Date(noteState.editingRemindAt);
    return JSON.stringify({
        filterYear: noteState.filterYear,
        filterMonth: noteState.filterMonth,
        filterDay: noteState.filterDay,
        updatedYear: updatedDate.getFullYear(),
        updatedMonth: updatedDate.getMonth(),
        updatedDay: updatedDate.getDate(),
        updatedHours: updatedDate.getHours(),
        dirty: noteState.editingReminderDirty
    });
})()
"""
        eval_res = self.engine.evaluate(js_code)
        self.assertFalse(eval_res.isError(), str(eval_res.toString()))
        res_dict = json.loads(eval_res.toString())
        self.assertEqual(res_dict["filterYear"], 2026)
        self.assertEqual(res_dict["filterMonth"], 10)
        self.assertEqual(res_dict["filterDay"], 25)
        self.assertEqual(res_dict["updatedYear"], 2026)
        self.assertEqual(res_dict["updatedMonth"], 10)
        self.assertEqual(res_dict["updatedDay"], 25)
        self.assertEqual(res_dict["updatedHours"], 15)
        self.assertTrue(res_dict["dirty"])

    def test_editor_width_stability_and_drawer_slide(self):
        """Verifies that editorFixedWidth remains invariant when reminderPicker is toggled,
        ensuring the note editor card never twitches or stretches across the window."""
        notes_qml = REPO_ROOT / "src/quickshell/quickactions/actions/Notes.qml"
        picker_qml = REPO_ROOT / "src/quickshell/quickactions/actions/NoteReminderPicker.qml"
        notes_src = notes_qml.read_text(encoding="utf-8")
        picker_src = picker_qml.read_text(encoding="utf-8")

        # 1. Invariance of editorFixedWidth
        self.assertIn("readonly property real baseEditorWidth: Math.max(0, root.baseW - root.s(20))", notes_src)
        self.assertIn("return root.baseEditorWidth;", notes_src)
        self.assertNotIn("root.baseW - root.s(24)", notes_src)

        # 2. Expansion amount includes full drawer + gap (symmetric 8px margins on both sides)
        self.assertIn("reminderExpansionAmount: (root.allowSideDrawerExpansion && root.isEditing && root.reminderPickerOpen) ? (root.effectiveDrawerWidth + root.reminderDrawerGap) : 0", notes_src)

        # 3. Drawer alignment slides cleanly with collapsing clip without conditional left/right anchors
        self.assertIn("x: editorView.expandLeftwards ? 0 : (parent.width - width)", notes_src)
        self.assertNotIn("anchors.left: root.safeActiveEdge === \"right\" ? undefined : parent.left", notes_src)
        self.assertNotIn("anchors.right: root.safeActiveEdge === \"right\" ? parent.right : undefined", notes_src)
        self.assertNotIn("anchors.left: editorView.expandLeftwards ? undefined : parent.left", notes_src)
        self.assertNotIn("anchors.left: editorView.expandLeftwards ? parent.left : undefined", notes_src)

        # 4. Reminder toggle does not erase chosen reminder on drawer close
        self.assertIn("root.reminderPickerOpen = !root.reminderPickerOpen;", notes_src)

        # 5. Clicking same day toggles off and clears reminder
        self.assertIn("if (wasSameDay) {\n            root.clearReminder();\n            return;\n        }", picker_src)

        # 6. Non-current-month days colored with surface0 (darker) matching CalendarPopup
        self.assertIn("(isCurrentMonth ? ThemeBackend.text : ThemeBackend.surface0)", picker_src)
        self.assertNotIn("(isCurrentMonth ? ThemeBackend.text : ThemeBackend.overlay1)", picker_src)

        # 7. isToday only true for current displayed month
        self.assertIn("isToday: (isRealCurrentMonth && i === todayD)", picker_src)

        # 8. Selection toolbar in Notes.qml is suppressed when embedded in calendar with dateFilterEnabled
        self.assertIn("visible: !root.dateFilterEnabled && root.selectedCount > 0", notes_src)

    def test_reminder_banner_click_opens_note_in_preview_mode(self):
        """Verifies that clicking a reminder banner directs into CalendarPopup and
        immediately opens the note in markdown preview mode."""
        notes_src = (REPO_ROOT / "src/quickshell/quickactions/actions/Notes.qml").read_text(encoding="utf-8")
        reminders_src = (REPO_ROOT / "src/quickshell/singletons/system/NoteReminders.qml").read_text(encoding="utf-8")
        popup_src = (REPO_ROOT / "src/quickshell/calendar/CalendarPopup.qml").read_text(encoding="utf-8")
        banner_src = (REPO_ROOT / "src/quickshell/popouts/NoteReminderPopup.qml").read_text(encoding="utf-8")

        # 1. NoteReminders: state, signal, lookup and openCalendarTarget
        self.assertIn("property var pendingTargetNote: null", reminders_src)
        self.assertIn("signal requestOpenNote(var note, var targetScreen)", reminders_src)
        self.assertIn("function getNoteById(id)", reminders_src)
        self.assertIn("root.pendingTargetNote = freshNote;", reminders_src)
        self.assertIn("root.requestOpenNote(freshNote, targetScr);", reminders_src)

        # 2. NoteReminderPopup: click routing
        self.assertIn("NoteReminders.openCalendarTarget(reminderWindow.screen)", banner_src)

        # 3. CalendarPopup: direct note opening, connection and pending consumption
        self.assertIn("function openNoteDirectly(note)", popup_src)
        self.assertIn("function checkPendingTargetNote()", popup_src)
        self.assertIn("window.checkPendingTargetNote();", popup_src)
        self.assertIn("function onRequestOpenNote(note, targetScreen)", popup_src)
        self.assertIn("notes.openNoteInPreview(note);", popup_src)

        # 4. Notes.qml: preview open, instant fallback rendering, reset logic
        self.assertIn("function openNoteInPreview(noteItem)", notes_src)
        self.assertIn("root.isMarkdownPreview = true;", notes_src)
        self.assertIn("root.expandProgress = 1.0;", notes_src)
        self.assertIn("root.markdownToHtml((root.contentField && root.contentField.text !== \"\") ? root.contentField.text : root.editorSeed)", notes_src)
        self.assertIn("isMarkdownPreview = false;", notes_src)

    def test_notes_edge_transitions_preserve_width_and_empty_wrapping(self):
        """Verifies in real Qt6 qml6 that warming Notes while collapsed and cycling activeEdge
        across left/right/bottom/top/left never breaks mainListView/editorCard/reminderPicker
        width bindings or overflows the empty-state ColumnLayout."""
        qml_bin = shutil.which("qml6") or shutil.which("qml") or "/usr/lib/qt6/bin/qml"
        if not qml_bin or not Path(qml_bin).is_file():
            self.skipTest("Qt6 qml runtime not installed")

        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            imp = tmp / "app"
            imp.mkdir()
            shutil.copytree(REPO_ROOT / "src/quickshell/reusables", imp / "reusables")
            shutil.copytree(REPO_ROOT / "src/quickshell/quickactions", imp / "quickactions")
            shutil.copytree(REPO_ROOT / "src/quickshell/bar/faces/christmas", imp / "bar" / "faces" / "christmas")

            singletons = [
                "ThemeBackend", "I18n", "NoteReminders", "Caching", "Config",
                "DateTime", "Scaler", "Sounds", "SurfaceRegistry",
                "Compositor", "ShellRouter", "FloatingController", "Festive",
            ]
            (imp / "qmldir").write_text(
                "\n".join(f"singleton {s} 1.0 {s}.qml" for s in singletons) + "\n",
                encoding="utf-8",
            )
            (imp / "ThemeBackend.qml").write_text(
                'pragma Singleton\nimport QtQuick\n'
                'QtObject { property string fontFamily: "Sans"; property string iconFont: "Sans"; '
                'property int borderRadius: 10; property real elementOpacity: 0.85; '
                'property color base: "#111"; property color mantle: "#111"; property color crust: "#000"; '
                'property color surface0: "#222"; property color surface1: "#333"; property color surface2: "#444"; '
                'property color text: "#fff"; property color subtext0: "#aaa"; property color subtext1: "#bbb"; '
                'property color overlay0: "#777"; property color overlay1: "#888"; property color mauve: "#a6e3a1"; '
                'property color red: "#f38ba8"; property bool liquidGlass: false }\n',
                encoding="utf-8",
            )
            (imp / "I18n.qml").write_text(
                'pragma Singleton\nimport QtQuick\n'
                'QtObject { property string currentLang: "ru"; property string qtLocaleName: "ru_RU"; '
                'property int layoutDirection: Qt.LeftToRight; property bool rtl: false; '
                'signal languageChanged(); '
                'function t(k) { '
                'if (k === "quickactions.notes.add_note") return "Добавить заметку"; '
                'if (k === "quickactions.notes.no_notes") return "Заметок пока нет. Нажмите «Добавить заметку»."; '
                'return k; } }\n',
                encoding="utf-8",
            )
            (imp / "NoteReminders.qml").write_text(
                'pragma Singleton\nimport QtQuick\n'
                'QtObject { property bool stateLoaded: true; property var notesList: []; '
                'signal notesChanged(); function dayReminderInfo() { return null; } '
                'function deleteNotesByIds() {} function upsertNote() {} }\n',
                encoding="utf-8",
            )
            (imp / "Caching.qml").write_text(
                'pragma Singleton\nimport QtQuick\nQtObject { function getStateDir(x) { return "/tmp"; } }\n',
                encoding="utf-8",
            )
            (imp / "Config.qml").write_text(
                'pragma Singleton\nimport QtQuick\nQtObject { property var rawSettings: ({}); function getSetting(k, d) { return d; } }\n',
                encoding="utf-8",
            )
            (imp / "DateTime.qml").write_text(
                'pragma Singleton\nimport QtQuick\nQtObject { property string timeFormat: "HH:mm"; property var now: new Date() }\n',
                encoding="utf-8",
            )
            (imp / "Scaler.qml").write_text(
                'pragma Singleton\nimport QtQuick\nQtObject { property real baseScale: 1.0; property real uiScale: 1.0; function s(v) { return v; } }\n',
                encoding="utf-8",
            )
            (imp / "Sounds.qml").write_text(
                'pragma Singleton\nimport QtQuick\nQtObject { function playSfx() {} function play() {} }\n',
                encoding="utf-8",
            )
            (imp / "SurfaceRegistry.qml").write_text(
                'pragma Singleton\nimport QtQuick\nQtObject { function windowOrigin() { return Qt.point(0,0); } function shapesOn() { return ({}); } function withdrawShape() {} }\n',
                encoding="utf-8",
            )
            for name in ("Compositor", "ShellRouter", "FloatingController"):
                (imp / f"{name}.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject {}\n', encoding="utf-8")
            (imp / "Festive.qml").write_text(
                'pragma Singleton\nimport QtQuick\n'
                'QtObject { property bool decorations: false; property color red: "#f38ba8"; '
                'property color gold: "#f9e2af"; property color green: "#a6e3a1"; '
                'property color blue: "#89b4fa"; property color cream: "#f5e0dc" }\n',
                encoding="utf-8",
            )

            qsio = tmp / "imports" / "Quickshell" / "Io"
            qsio.mkdir(parents=True)
            (tmp / "imports" / "Quickshell" / "qmldir").write_text(
                "module Quickshell\nsingleton Quickshell 1.0 Quickshell.qml\n",
                encoding="utf-8",
            )
            (tmp / "imports" / "Quickshell" / "Quickshell.qml").write_text(
                'pragma Singleton\nimport QtQuick\nQtObject { function execDetached(cmd) {} }\n',
                encoding="utf-8",
            )
            (qsio / "qmldir").write_text("module Quickshell.Io\nFileView 1.0 FileView.qml\nProcess 1.0 Process.qml\n", encoding="utf-8")
            (qsio / "FileView.qml").write_text(
                'import QtQuick\nQtObject { property string path: ""; property bool printErrors: false; property bool watchChanges: false; signal loaded(); signal loadFailed(); signal fileChanged(); function text() { return ""; } function setText(t) {} function reload() {} }\n',
                encoding="utf-8",
            )
            (qsio / "Process.qml").write_text(
                'import QtQuick\nQtObject { property var command: []; property bool running: false; property var stdout: null }\n',
                encoding="utf-8",
            )

            (imp / "Dummy.qml").write_text(
                'import QtQuick\nItem { property real preferredWidth: 380; property real preferredExtraLength: 330 }\n',
                encoding="utf-8",
            )
            harness = imp / "test_notes_edges.qml"
            harness.write_text(
                '''import QtQuick
import "."

Item {
    id: fw
    width: 1920; height: 1080
    property string activeEdge: "left"
    property int activeIndex: 0
    property bool isExpanded: false
    property bool modulesWarm: false
    property real expandedWidth: 340
    property real expandedExtraLength: 200
    property real expandProgress: isExpanded ? 1.0 : 0.0
    property real currentExtraWidth: (expandedWidth + 4) * expandProgress
    property real currentExtraLength: expandedExtraLength * expandProgress
    function s(v) { return v; }

    function fail(msg) {
        console.error(msg);
        Qt.exit(1);
    }

    Timer { interval: 5000; running: true; onTriggered: fw.fail("timeout at step " + fw.step) }

    Item {
        width: 35 + fw.currentExtraWidth
        height: 290 + fw.currentExtraLength
        Item {
            id: expandedContainer
            x: 35; y: 0
            height: parent.height
            width: fw.currentExtraWidth
            clip: true
            Repeater {
                id: rep
                model: [
                    { id: "dummy", source: "Dummy.qml", eager: false },
                    { id: "notes", source: "quickactions/actions/Notes.qml", eager: false }
                ]
                delegate: Loader {
                    id: contentLoader
                    x: fw.s(4)
                    y: fw.s(4)
                    width: Math.max(0, parent.width - fw.s(8))
                    height: Math.max(0, parent.height - fw.s(8))
                    visible: index === fw.activeIndex && fw.expandProgress > 0.01
                    active: fw.modulesWarm || (index === fw.activeIndex && fw.isExpanded)
                    source: modelData.source
                    asynchronous: true
                    property var scaleFunc: fw.s
                    property string activeEdge: fw.activeEdge
                    property bool isCurrentTarget: index === fw.activeIndex
                    property bool isExpandedState: fw.isExpanded
                    property real modWidth: (status === Loader.Ready && item && item.preferredWidth !== undefined) ? item.preferredWidth : 340
                    property real modExt: (status === Loader.Ready && item && item.preferredExtraLength !== undefined) ? item.preferredExtraLength : 200
                    function updateSizes() {
                        if (isCurrentTarget) {
                            fw.expandedWidth = modWidth;
                            fw.expandedExtraLength = modExt;
                        }
                    }
                    onLoaded: updateSizes()
                    onIsCurrentTargetChanged: updateSizes()
                    onModWidthChanged: updateSizes()
                    onModExtChanged: updateSizes()
                }
            }
        }
    }

    function verifyOpen(label, expectDrawerHiddenOnBottomTop) {
        let ldr = rep.itemAt(1);
        if (!ldr || ldr.status !== Loader.Ready || !ldr.item) fail(label + ": Notes loader not ready");
        if (ldr.width < 400) fail(label + ": expected loader width >= 400, got " + ldr.width);
        let n = ldr.item;
        let oroot = n.children[0];
        let rect = oroot.children[0];
        let mlv = rect.children[0];
        let lcb = mlv.children[0];
        let ew = mlv.children[2];
        let ec = ew.children[0];
        let ev = rect.children[1];
        let ecard = ev.children[0];
        let clip = ev.children[1];
        let rp = clip.children[0];
        if (mlv.width < 440) fail(label + ": mainListView collapsed to " + mlv.width);
        if (lcb.width < 440) fail(label + ": listControlBar collapsed to " + lcb.width);
        if (ew.width <= 0 || ec.x < 0 || ec.width > ew.width) {
            fail(label + ": emptyCol overflow ecX=" + ec.x + " ecW=" + ec.width + " ewW=" + ew.width);
        }
        if (ecard.width < 420) fail(label + ": editorCard collapsed to " + ecard.width);
        if (rp.width < 280) fail(label + ": reminderPicker collapsed to " + rp.width);
        if (expectDrawerHiddenOnBottomTop && clip.visible) {
            fail(label + ": reminderDrawerClip should remain hidden on bottom/top when closed, clipW=" + clip.width);
        }
    }

    property int step: 0
    Timer {
        interval: 80; running: true; repeat: true
        onTriggered: {
            step++;
            if (step === 1) {
                let ldr = rep.itemAt(1);
                if (ldr.width < 0 || ldr.height < 0) fw.fail("negative collapsed loader size");
                fw.modulesWarm = true;
            } else if (step === 2) {
                fw.activeIndex = 1; fw.isExpanded = true;
            } else if (step === 3) {
                fw.verifyOpen("left initial", false);
                fw.isExpanded = false;
            } else if (step === 4) {
                fw.activeEdge = "right"; fw.isExpanded = true;
            } else if (step === 5) {
                fw.verifyOpen("right", false);
                fw.isExpanded = false;
            } else if (step === 6) {
                fw.activeEdge = "bottom"; fw.isExpanded = true;
            } else if (step === 7) {
                fw.verifyOpen("bottom", true);
                fw.isExpanded = false;
            } else if (step === 8) {
                fw.activeEdge = "top"; fw.isExpanded = true;
            } else if (step === 9) {
                fw.verifyOpen("top", true);
                fw.isExpanded = false;
            } else if (step === 10) {
                fw.activeEdge = "left"; fw.isExpanded = true;
            } else if (step === 11) {
                let n = rep.itemAt(1).item;
                n.createNewNote();
                n.reminderPickerOpen = true;
            } else if (step === 12) {
                fw.verifyOpen("left after cycling all edges", false);
                Qt.exit(0);
            }
        }
    }
}
''',
                encoding="utf-8",
            )
            res = subprocess.run(
                [qml_bin, "-I", str(tmp / "imports"), "-I", str(imp), str(harness)],
                env={"QT_QPA_PLATFORM": "offscreen", "PATH": "/usr/bin:/bin"},
                capture_output=True,
                text=True,
                timeout=15,
            )
            self.assertEqual(0, res.returncode, res.stdout + res.stderr)


if __name__ == "__main__":
    unittest.main()
