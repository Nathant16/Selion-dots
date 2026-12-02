#!/usr/bin/env python3
"""Static and qmllint checks for Settings Bar -> Modules components."""

import os
import re
import shutil
import subprocess
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
GUIDE_BAR_DIR = REPO_ROOT / "src" / "quickshell" / "guide" / "bar"
BAR_DIR = REPO_ROOT / "src" / "quickshell" / "bar"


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
        ]
        self.assertEqual(bad_lines, [], f"qmllint found unresolved types:\n" + "\n".join(bad_lines))


if __name__ == "__main__":
    unittest.main()
