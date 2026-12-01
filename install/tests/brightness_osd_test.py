#!/usr/bin/env python3
"""Static regression and qmllint checks for QML brightness serialization and OSD guards."""

import os
import re
import shutil
import subprocess
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
QML_ROOT = REPO_ROOT / "src" / "quickshell"
BRIGHTNESS_QML = QML_ROOT / "singletons" / "system" / "Brightness.qml"
SYSPANEL_QML = QML_ROOT / "syspanel" / "SystemPanel.qml"
OSD_CONTROLLER_QML = QML_ROOT / "singletons" / "widgetcontrols" / "OsdController.qml"
DRAGGABLE_QML = QML_ROOT / "reusables" / "behavior" / "Draggable.qml"


class TestBrightnessAndOsdQml(unittest.TestCase):
    def test_brightness_serializes_writes_via_process(self):
        text = BRIGHTNESS_QML.read_text(encoding="utf-8")
        self.assertNotIn("Quickshell.execDetached", text)
        self.assertIn("id: setProc", text)
        self.assertIn("onRunningChanged", text)
        self.assertIn("root._dispatchPending", text)
        self.assertIn("throttleTimer.running && !setProc.running && root._pendingPercent < 0", text)
        self.assertIn("suppressNextOsd", text)

    def test_system_panel_uses_silent_brightness_refresh(self):
        text = SYSPANEL_QML.read_text(encoding="utf-8")
        self.assertGreaterEqual(text.count("Brightness.refresh(true)"), 3)
        self.assertEqual(len(re.findall(r"Brightness\.refresh\(\s*\)", text)), 0)

    def test_osd_controller_honors_suppress_next_osd(self):
        text = OSD_CONTROLLER_QML.read_text(encoding="utf-8")
        self.assertIn("Brightness.suppressNextOsd", text)

    def test_draggable_clears_drag_state_on_cancel(self):
        text = DRAGGABLE_QML.read_text(encoding="utf-8")
        self.assertRegex(
            text,
            re.compile(
                r"onCanceled:\s*\{[^}]*root\.isDragging\s*=\s*false;[^}]*root\.dragFinished\(\);",
                re.DOTALL,
            ),
        )

    def test_qmllint_clean_for_brightness_and_draggable(self):
        qmllint = shutil.which("qmllint") or (
            "/usr/lib/qt6/bin/qmllint" if os.path.exists("/usr/lib/qt6/bin/qmllint") else None
        )
        if not qmllint:
            self.skipTest("qmllint not installed")
        proc = subprocess.run(
            [qmllint, str(BRIGHTNESS_QML), str(DRAGGABLE_QML)],
            capture_output=True,
            text=True,
            check=False,
        )
        output = (proc.stdout + "\n" + proc.stderr).strip()
        self.assertEqual(proc.returncode, 0, output)
        self.assertEqual(output, "", f"Unexpected qmllint output:\n{output}")


if __name__ == "__main__":
    unittest.main()
