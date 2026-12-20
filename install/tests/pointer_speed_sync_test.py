#!/usr/bin/env python3
"""Verify cross-WM pointer speed/flat acceleration parity and user config migration."""

import os
import re
import subprocess
import tempfile
import tomllib
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
MIGRATION = REPO_ROOT / "src" / "scripts" / "update" / "migrations" / "0002-sync-pointer-speed.sh"


class TestPointerSpeedSync(unittest.TestCase):
    def test_shipped_compositor_configs_match_hyprland_reference(self):
        hypr = (REPO_ROOT / "compositors" / "hyprland" / "default" / "input.lua").read_text(encoding="utf-8")
        self.assertRegex(hypr, r"(?m)^\s*sensitivity\s*=\s*0\s*,")
        self.assertRegex(hypr, r'(?m)^\s*accel_profile\s*=\s*"flat"\s*,')

        sway = (REPO_ROOT / "compositors" / "sway" / "default" / "input").read_text(encoding="utf-8")
        self.assertRegex(sway, r"input type:pointer\s*\{[^}]*accel_profile flat[^}]*pointer_accel 0")
        self.assertRegex(sway, r"input type:touchpad\s*\{[^}]*accel_profile flat[^}]*pointer_accel 0")

        niri = (REPO_ROOT / "compositors" / "niri" / "default" / "input.kdl").read_text(encoding="utf-8")
        self.assertRegex(niri, r'touchpad\s*\{[^}]*accel-speed 0\.0[^}]*accel-profile "flat"')
        self.assertRegex(niri, r'mouse\s*\{[^}]*accel-speed 0\.0[^}]*accel-profile "flat"')

        mango = (REPO_ROOT / "compositors" / "mango" / "default" / "input.conf").read_text(encoding="utf-8")
        self.assertRegex(mango, r"(?m)^trackpad_accel_profile=1$")
        self.assertRegex(mango, r"(?m)^trackpad_accel_speed=0\.0$")
        self.assertRegex(mango, r"(?m)^mouse_accel_profile=1$")
        self.assertRegex(mango, r"(?m)^mouse_accel_speed=0\.0$")

        umbriel = tomllib.loads((REPO_ROOT / "compositors" / "umbriel" / "config" / "input.toml").read_text(encoding="utf-8"))
        self.assertEqual(umbriel["input"]["touchpad"]["accel_profile"], "flat")
        self.assertEqual(umbriel["input"]["touchpad"]["sensitivity"], 0.0)
        self.assertEqual(umbriel["input"]["mouse"]["accel_profile"], "flat")
        self.assertEqual(umbriel["input"]["mouse"]["sensitivity"], 0.0)

        driftwm = tomllib.loads((REPO_ROOT / "compositors" / "driftwm" / "config.toml").read_text(encoding="utf-8"))
        self.assertEqual(driftwm["input"]["trackpad"]["accel_profile"], "flat")
        self.assertEqual(driftwm["input"]["trackpad"]["accel_speed"], 0.0)
        self.assertEqual(driftwm["input"]["mouse"]["accel_profile"], "flat")
        self.assertEqual(driftwm["input"]["mouse"]["accel_speed"], 0.0)

    def _run_migration(self, cfg_home: Path, backup_dir: Path) -> None:
        env = dict(os.environ)
        env["HOME"] = str(cfg_home.parent)
        env["XDG_CONFIG_HOME"] = str(cfg_home)
        env["SERPANTINUM_DIR"] = str(REPO_ROOT / "src")
        env["SERPANTINUM_BACKUP_DIR"] = str(backup_dir)
        subprocess.run(["bash", str(MIGRATION)], env=env, check=True)

    def test_migration_updates_legacy_configs_preserves_layouts_and_backs_up(self):
        self.assertTrue(MIGRATION.is_file())
        self.assertIn("# scope: user", MIGRATION.read_text(encoding="utf-8"))

        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            cfg = root / ".config"
            backup = root / "backup"

            (cfg / "sway" / "default").mkdir(parents=True)
            (cfg / "niri" / "default").mkdir(parents=True)
            (cfg / "mango" / "default").mkdir(parents=True)
            (cfg / "umbriel" / "config").mkdir(parents=True)
            (cfg / "driftwm").mkdir(parents=True)

            legacy_sway = (
                'input type:keyboard {\n  xkb_layout "us,de"\n  xkb_options "grp:win_space_toggle"\n}\n\n'
                'input type:touchpad {\n  dwt enabled\n  accel_profile flat\n  click_method clickfinger\n}\n'
            )
            legacy_niri = (
                'input {\n    keyboard {\n        xkb {\n            layout "fr"\n        }\n    }\n'
                '    touchpad {\n        tap\n        accel-profile "flat"\n        click-method "clickfinger"\n    }\n}\n'
            )
            legacy_mango = (
                "xkb_rules_layout=us,de\nxkb_rules_options=grp:win_space_toggle\n"
                "tap_to_click=1\ntrackpad_accel_profile=1\ntrackpad_click_method=2\n"
            )
            legacy_umbriel = (
                '[input.keyboard]\nlayout = "fr"\n\n'
                '[input.touchpad]\ntap = true\naccel_profile = "flat"\nclick_method = "clickfinger"\n'
            )
            legacy_driftwm = (
                '[input.keyboard]\nlayout = "fr"\n\n'
                '[input.trackpad]\ntap_to_click = true\naccel_speed = 0.0\naccel_profile = "flat"\n\n[cursor]\ntheme = "Windows-11M-Dark"\n'
            )

            files = {
                cfg / "sway" / "default" / "input": legacy_sway,
                cfg / "niri" / "default" / "input.kdl": legacy_niri,
                cfg / "mango" / "default" / "input.conf": legacy_mango,
                cfg / "umbriel" / "config" / "input.toml": legacy_umbriel,
                cfg / "driftwm" / "config.toml": legacy_driftwm,
            }
            for p, content in files.items():
                p.write_text(content, encoding="utf-8")

            self._run_migration(cfg, backup)

            sway_new = (cfg / "sway" / "default" / "input").read_text(encoding="utf-8")
            self.assertIn('xkb_layout "us,de"', sway_new)
            self.assertRegex(sway_new, r"input type:pointer\s*\{[^}]*accel_profile flat[^}]*pointer_accel 0")
            self.assertRegex(sway_new, r"input type:touchpad\s*\{[^}]*accel_profile flat\n  pointer_accel 0")

            niri_new = (cfg / "niri" / "default" / "input.kdl").read_text(encoding="utf-8")
            self.assertIn('layout "fr"', niri_new)
            self.assertRegex(niri_new, r'touchpad\s*\{[^}]*accel-speed 0\.0\n\s*accel-profile "flat"')
            self.assertRegex(niri_new, r'mouse\s*\{[^}]*accel-speed 0\.0\n\s*accel-profile "flat"')

            mango_new = (cfg / "mango" / "default" / "input.conf").read_text(encoding="utf-8")
            self.assertIn("xkb_rules_layout=us,de", mango_new)
            self.assertIn("trackpad_accel_speed=0.0", mango_new)
            self.assertIn("mouse_accel_profile=1", mango_new)
            self.assertIn("mouse_accel_speed=0.0", mango_new)

            umbriel_new = tomllib.loads((cfg / "umbriel" / "config" / "input.toml").read_text(encoding="utf-8"))
            self.assertEqual(umbriel_new["input"]["keyboard"]["layout"], "fr")
            self.assertEqual(umbriel_new["input"]["touchpad"]["sensitivity"], 0.0)
            self.assertEqual(umbriel_new["input"]["mouse"], {"accel_profile": "flat", "sensitivity": 0.0})

            drift_new = tomllib.loads((cfg / "driftwm" / "config.toml").read_text(encoding="utf-8"))
            self.assertEqual(drift_new["input"]["keyboard"]["layout"], "fr")
            self.assertEqual(drift_new["input"]["mouse"], {"accel_speed": 0.0, "accel_profile": "flat"})

            for p, orig in files.items():
                bak = backup / str(p).lstrip("/")
                self.assertTrue(bak.is_file(), f"missing backup for {p}")
                self.assertEqual(bak.read_text(encoding="utf-8"), orig)

            # Second run must be an exact no-op.
            snapshot = {p: p.read_text(encoding="utf-8") for p in files}
            self._run_migration(cfg, root / "backup2")
            for p, content in snapshot.items():
                self.assertEqual(p.read_text(encoding="utf-8"), content)
            self.assertFalse((root / "backup2").exists())

    def test_migration_respects_user_overrides_and_minimal_driftwm(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            cfg = root / ".config"
            backup = root / "backup"

            (cfg / "sway" / "default").mkdir(parents=True)
            (cfg / "umbriel" / "config").mkdir(parents=True)
            (cfg / "driftwm").mkdir(parents=True)

            custom_sway = 'input type:pointer {\n  accel_profile adaptive\n  pointer_accel 0.4\n}\ninput type:touchpad {\n  accel_profile adaptive\n}\n'
            custom_umbriel = '[input.touchpad]\naccel_profile = "flat"\nsensitivity = 0.35\n\n[input.mouse]\naccel_profile = "adaptive"\nsensitivity = -0.2\n'
            minimal_driftwm = '[effects]\nblur_radius = 5\n'

            (cfg / "sway" / "default" / "input").write_text(custom_sway, encoding="utf-8")
            (cfg / "umbriel" / "config" / "input.toml").write_text(custom_umbriel, encoding="utf-8")
            (cfg / "driftwm" / "config.toml").write_text(minimal_driftwm, encoding="utf-8")

            self._run_migration(cfg, backup)

            self.assertEqual((cfg / "sway" / "default" / "input").read_text(encoding="utf-8"), custom_sway)
            self.assertEqual((cfg / "umbriel" / "config" / "input.toml").read_text(encoding="utf-8"), custom_umbriel)
            self.assertEqual((cfg / "driftwm" / "config.toml").read_text(encoding="utf-8"), minimal_driftwm)
            self.assertFalse(backup.exists())


if __name__ == "__main__":
    unittest.main()
