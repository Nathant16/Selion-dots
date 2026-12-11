#!/usr/bin/env python3
"""Concurrency and backup-recovery tests for settings.json writers."""

import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile
import threading
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parents[2]
CONFIG_SH = REPO_ROOT / "src" / "scripts" / "config.sh"
CONFIG_QML = REPO_ROOT / "src" / "quickshell" / "singletons" / "system" / "Config.qml"
SYS_SCRIPTS_DIR = REPO_ROOT / "src" / "scripts" / "system"


def _load_monitor_manager() -> Any:
    """Load monitor_manager by file path so static analyzers resolve imports cleanly."""
    if str(SYS_SCRIPTS_DIR) not in sys.path:
        sys.path.insert(0, str(SYS_SCRIPTS_DIR))
    module_path = SYS_SCRIPTS_DIR / "monitor_manager.py"
    spec = importlib.util.spec_from_file_location("monitor_manager", module_path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Failed to load module spec for {module_path}")
    module = importlib.util.module_from_spec(spec)
    sys.modules["monitor_manager"] = module
    spec.loader.exec_module(module)
    return module


monitor_manager = _load_monitor_manager()


def _extract_qml_writer_script() -> str:
    txt = CONFIG_QML.read_text(encoding="utf-8")
    m = re.search(
        r"readonly property string writerScript:\s*\n(.*?)\n\s*function ",
        txt,
        re.DOTALL,
    )
    if not m:
        raise RuntimeError("Could not locate writerScript in Config.qml")
    lines = []
    for raw_line in m.group(1).splitlines():
        raw_line = raw_line.strip().rstrip("+").strip()
        if not raw_line:
            continue
        if (raw_line.startswith("'") and raw_line.endswith("'")) or (
            raw_line.startswith('"') and raw_line.endswith('"')
        ):
            s = raw_line[1:-1]
            s = re.sub(
                r"\\(.)",
                lambda ch: "\n" if ch.group(1) == "n" else ("\t" if ch.group(1) == "t" else ch.group(1)),
                s,
            )
            lines.append(s)
    return "".join(lines)


class TestSettingsAtomicLocking(unittest.TestCase):
    def test_concurrent_writers_never_corrupt_or_wipe(self):
        writer_script = _extract_qml_writer_script()
        with tempfile.TemporaryDirectory() as td:
            cfg_dir = Path(td)
            settings_file = cfg_dir / "settings.json"
            initial = {
                "general": {"language": "ru", "performance": False},
                "appearance": {"theme": "mocha"},
                "wallpaperDir": "/home/test/Wallpapers",
                "display": {
                    "monitors": {"DP-1": {"resolution": "2560x1440", "framerate": "165.00"}}
                },
            }
            settings_file.write_text(json.dumps(initial, indent=2) + "\n", encoding="utf-8")

            env = dict(os.environ)
            env["QS_SETTINGS"] = str(settings_file)
            env["HOME"] = td
            errors: list[str] = []

            def sh_worker(worker_id: int) -> None:
                try:
                    for step in range(12):
                        cmd = f'source "{CONFIG_SH}"; set_setting "sh_key_{worker_id}" "{step}"'
                        r = subprocess.run(["bash", "-c", cmd], env=env, capture_output=True, text=True)
                        if r.returncode != 0:
                            errors.append(f"sh write failed: {r.stderr}")
                        val = subprocess.run(
                            ["bash", "-c", f'source "{CONFIG_SH}"; get_setting "wallpaperDir" "MISSING"'],
                            env=env,
                            capture_output=True,
                            text=True,
                        )
                        if val.returncode != 0 or val.stdout.strip() != "/home/test/Wallpapers":
                            errors.append(f"Invalid wallpaperDir during sh read: rc={val.returncode} out={val.stdout!r}")
                except Exception as exc:
                    errors.append(f"sh_worker exc: {exc}")

            def mon_worker() -> None:
                try:
                    for step in range(15):
                        monitor_manager.update_serpantinum_settings_batch(
                            [
                                {
                                    "name": "DP-1",
                                    "resolution": "2560x1440",
                                    "framerate": str(144 + (step % 3)),
                                    "scale": 1.0,
                                }
                            ]
                        )
                except Exception as exc:
                    errors.append(f"mon_worker exc: {exc}")

            def qml_writer_worker() -> None:
                try:
                    for step in range(15):
                        payload = (
                            json.dumps(
                                {
                                    "general": {"language": "ru", "qmlStep": step},
                                    "appearance": {"theme": "mocha"},
                                    "wallpaperDir": "/home/test/Wallpapers",
                                    "display": {
                                        "monitors": {
                                            "DP-1": {"resolution": "2560x1440", "framerate": "165.00"}
                                        }
                                    },
                                },
                                indent=2,
                            )
                            + "\n"
                        )
                        r = subprocess.run(
                            ["bash", "-c", writer_script, "_", str(settings_file), payload],
                            env=env,
                            capture_output=True,
                            text=True,
                        )
                        if r.returncode != 0:
                            errors.append(f"qml writer failed: {r.stderr}")
                except Exception as exc:
                    errors.append(f"qml_writer exc: {exc}")

            def reader_worker() -> None:
                try:
                    for _ in range(40):
                        raw = settings_file.read_text(encoding="utf-8")
                        parsed = json.loads(raw)
                        if not isinstance(parsed, dict) or parsed.get("wallpaperDir") != "/home/test/Wallpapers":
                            errors.append(f"Reader saw invalid payload: {raw[:120]!r}")
                except Exception as exc:
                    errors.append(f"reader_worker exc: {exc}")

            with mock.patch.dict(os.environ, {"QS_SETTINGS": str(settings_file), "HOME": td}):
                threads = [
                    threading.Thread(target=sh_worker, args=(0,)),
                    threading.Thread(target=sh_worker, args=(1,)),
                    threading.Thread(target=mon_worker),
                    threading.Thread(target=qml_writer_worker),
                    threading.Thread(target=reader_worker),
                ]
                for t in threads:
                    t.start()
                for t in threads:
                    t.join()

            self.assertEqual([], errors)
            final_data = json.loads(settings_file.read_text(encoding="utf-8"))
            self.assertIsInstance(final_data, dict)
            self.assertEqual("mocha", final_data["appearance"]["theme"])
            self.assertEqual("/home/test/Wallpapers", final_data["wallpaperDir"])

            bak_file = cfg_dir / "settings.json.bak"
            self.assertTrue(bak_file.exists())
            bak_data = json.loads(bak_file.read_text(encoding="utf-8"))
            self.assertIsInstance(bak_data, dict)

            leftover_tmps = [
                p.name for p in cfg_dir.iterdir() if ".settings_tmp" in p.name or ".settings_bak" in p.name
            ]
            self.assertEqual([], leftover_tmps)

    def test_zero_byte_and_corrupt_recovery_from_bak(self):
        with tempfile.TemporaryDirectory() as td:
            cfg_dir = Path(td)
            settings_file = cfg_dir / "settings.json"
            bak_file = cfg_dir / "settings.json.bak"
            payload = {"general": {"language": "ru"}, "customKeep": 42}
            settings_file.write_text("", encoding="utf-8")
            bak_file.write_text(json.dumps(payload) + "\n", encoding="utf-8")

            env = dict(os.environ)
            env["QS_SETTINGS"] = str(settings_file)
            env["HOME"] = td

            res = subprocess.run(
                ["bash", "-c", f'source "{CONFIG_SH}"; get_setting "customKeep" "0"'],
                env=env,
                capture_output=True,
                text=True,
                check=True,
            )
            self.assertEqual("42", res.stdout.strip())
            recovered = json.loads(settings_file.read_text(encoding="utf-8"))
            self.assertEqual(42, recovered["customKeep"])

            # Corrupt settings.json and update via monitor_manager -> must recover from .bak
            settings_file.write_text("{corrupt", encoding="utf-8")
            bak_file.write_text(json.dumps(payload) + "\n", encoding="utf-8")
            with mock.patch.dict(os.environ, {"QS_SETTINGS": str(settings_file), "HOME": td}):
                monitor_manager.update_serpantinum_settings_batch(
                    [{"name": "DP-2", "resolution": "1920x1080"}]
                )
            merged = json.loads(settings_file.read_text(encoding="utf-8"))
            self.assertEqual(42, merged["customKeep"])
            self.assertEqual("1920x1080", merged["display"]["monitors"]["DP-2"]["resolution"])

    def test_config_qml_ondestruction_guards_unloaded_data(self):
        qml = CONFIG_QML.read_text(encoding="utf-8")
        self.assertIn("function flushOnExit()", qml)
        self.assertIn("Component.onDestruction: flushOnExit()", qml)
        self.assertIn("if (!dataReady) return;", qml)
        self.assertIn("Object.keys(targetObj).length === 0", qml)


if __name__ == "__main__":
    unittest.main()
