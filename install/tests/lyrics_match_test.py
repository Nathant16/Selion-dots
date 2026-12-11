#!/usr/bin/env python3
"""Tests for Lyrics normalization and credit filtering in Qt6."""

import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
LYRICS_QML = REPO_ROOT / "src/quickshell/singletons/audio/Lyrics.qml"


def _extract_lyrics_helpers() -> str:
    src = LYRICS_QML.read_text(encoding="utf-8")
    re_match = re.search(r"readonly property var neteaseCreditRe:\s*(/[^\n]+/)", src)
    if not re_match:
        raise AssertionError("neteaseCreditRe not found in Lyrics.qml")
    funcs = []
    for name in ("normalizeLyricsText", "isCreditLine", "normalizeLyricsList"):
        m = re.search(rf"(    function {name}\([^)]*\)\s*\{{.*?\n    \}})", src, re.DOTALL)
        if not m:
            raise AssertionError(f"function {name} not found in Lyrics.qml")
        funcs.append("\n".join(line[4:] if line.startswith("    ") else line for line in m.group(1).splitlines()))
    return f"var neteaseCreditRe = {re_match.group(1)};\n\n" + "\n\n".join(funcs) + "\n"


class TestLyricsNormalization(unittest.TestCase):
    def _run_qml_check(self, js_body: str) -> None:
        qml_bin = shutil.which("qml6") or shutil.which("qml")
        if not qml_bin:
            self.skipTest("qml6 runtime not available")

        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            (tmp / "LyricsHelpers.js").write_text(_extract_lyrics_helpers(), encoding="utf-8")
            harness = tmp / "check.qml"
            harness.write_text(
                f'import QtQuick\nimport "LyricsHelpers.js" as LM\n\nItem {{\n    Component.onCompleted: {{\n{js_body}\n        Qt.exit(0);\n    }}\n}}\n',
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

    def test_fullwidth_punctuation_normalized_via_qml6(self):
        self._run_qml_check(
            """
        var sample = [
            {
                time: 20.86,
                text: "Sh!t better get played in a palace （Word）",
                words: [
                    { time: 22.3, endTime: 22.55, text: "（" },
                    { time: 22.3, endTime: 22.45, text: "Word" },
                    { time: 22.45, endTime: 22.48, text: "）" }
                ]
            },
            {
                time: 25.51,
                text: "Bald （Ha）　I look like Ray Allen （Real）【Chorus】！？：",
                words: []
            }
        ];
        var out = LM.normalizeLyricsList(sample);
        if (out[0].text !== "Sh!t better get played in a palace (Word)") {
            console.error("BAD_LINE_0:" + out[0].text);
            Qt.exit(1);
        }
        if (out[0].words[0].text !== "(" || out[0].words[1].text !== "Word" || out[0].words[2].text !== ")") {
            console.error("BAD_WORDS:" + JSON.stringify(out[0].words));
            Qt.exit(1);
        }
        if (out[1].text !== "Bald (Ha) I look like Ray Allen (Real)[Chorus]!?:") {
            console.error("BAD_LINE_1:" + out[1].text);
            Qt.exit(1);
        }"""
        )

    def test_netease_credits_filtered_while_keeping_lyrics(self):
        self._run_qml_check(
            """
        var sample = [
            { time: 0, text: "作词 : JPEGMAFIA", words: [{ time: 0, endTime: 1, text: " 作词 : JPEGMAFIA" }] },
            { time: 1, text: "作曲 : JPEGMAFIA", words: [{ time: 1, endTime: 2, text: " 作曲 : JPEGMAFIA" }] },
            { time: 1.5, text: "編曲：Producer", words: [] },
            { time: 9.46, text: "Yeah", words: [{ time: 9.46, endTime: 9.76, text: "Yeah" }] }
        ];
        var out = LM.normalizeLyricsList(sample);
        if (out.length !== 1 || out[0].text !== "Yeah") {
            console.error("BAD_CREDIT_FILTER:" + JSON.stringify(out));
            Qt.exit(1);
        }
        var onlyCredits = [{ time: 0, text: "作词 : Test", words: [] }];
        var fallback = LM.normalizeLyricsList(onlyCredits);
        if (fallback.length !== 1) {
            console.error("BAD_FALLBACK:" + JSON.stringify(fallback));
            Qt.exit(1);
        }"""
        )

    def test_lyrics_qml_renders_no_space_after_open_paren(self):
        src = LYRICS_QML.read_text(encoding="utf-8")
        self.assertIn("normalizeLyricsList", src)
        self.assertIn(r"/[\(\[\u201C\u2018]$/", src)


if __name__ == "__main__":
    unittest.main()
