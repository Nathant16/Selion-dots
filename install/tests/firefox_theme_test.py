#!/usr/bin/env python3
"""Tests for built-in Firefox (userChrome) theming and late-created profiles."""

import contextlib
import importlib.util
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]


def _load_mod(name: str, rel_path: str) -> Any:
    mod_path = REPO_ROOT / rel_path
    spec = importlib.util.spec_from_file_location(name, mod_path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Failed to load {mod_path}")
    mod = importlib.util.module_from_spec(spec)
    mod.__file__ = str(mod_path)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


apptheme_mod = _load_mod("apptheme", "src/scripts/theming/apptheme.py")


class TestFirefoxTheme(unittest.TestCase):
    @contextlib.contextmanager
    def _sandbox(self, with_bin: bool = True):
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            home = tmp / "home"
            cfg = home / ".config"
            cache = home / ".cache"
            data_home = home / ".local" / "share"
            state = home / ".local" / "state" / "serpantinum"
            bin_dir = tmp / "bin"
            (cfg / "serpantinum").mkdir(parents=True)
            (state / "matugen").mkdir(parents=True)
            cache.mkdir(parents=True)
            data_home.mkdir(parents=True)
            bin_dir.mkdir(parents=True)

            if with_bin:
                fake_ff = bin_dir / "firefox"
                fake_ff.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
                fake_ff.chmod(0o755)

            palette = {
                "surface": "#14140c",
                "surface_container_low": "#1d1c14",
                "surface_container": "#212018",
                "surface_container_high": "#2b2a22",
                "surface_container_highest": "#36352c",
                "on_surface": "#e6e2d5",
                "on_surface_variant": "#cac7b5",
                "outline_variant": "#49473a",
                "primary": "#cfca74",
                "secondary_container": "#4a482c",
                "on_secondary_container": "#e8e4be",
            }
            palette_doc = {
                "colors": {
                    k: {"default": {"hex": v}, "dark": {"hex": v}, "light": {"hex": v}}
                    for k, v in palette.items()
                }
            }
            (state / "matugen/palette.json").write_text(json.dumps(palette_doc), encoding="utf-8")
            (cfg / "serpantinum/settings.json").write_text(
                json.dumps({"theme": {"mode": "dark", "apps": ["firefox"]}}),
                encoding="utf-8",
            )

            old_env = os.environ.copy()
            try:
                os.environ["HOME"] = str(home)
                os.environ["XDG_CONFIG_HOME"] = str(cfg)
                os.environ["XDG_CACHE_HOME"] = str(cache)
                os.environ["XDG_DATA_HOME"] = str(data_home)
                os.environ["XDG_STATE_HOME"] = str(home / ".local" / "state")
                os.environ["QS_STATE_DIR"] = str(state)
                os.environ["QS_SETTINGS"] = str(cfg / "serpantinum/settings.json")
                os.environ["SERPANTINUM_APPTHEME_BUILTIN"] = str(REPO_ROOT / "src/assets/matugen/apps")
                os.environ["PATH"] = f"{bin_dir}:{old_env.get('PATH', '')}"
                apptheme_mod._PATH_CACHE.clear()
                yield home, cfg
            finally:
                os.environ.clear()
                os.environ.update(old_env)
                apptheme_mod._PATH_CACHE.clear()

    def test_late_xdg_profile_detected_applied_rendered_and_undone(self):
        with self._sandbox() as (_home, cfg):
            ctx = apptheme_mod.Context()

            # Initial apply occurs before Firefox has ever launched (no prefs.js yet).
            first_apply = apptheme_mod.apply(ctx, only=["firefox"])
            self.assertTrue(first_apply["ok"], first_apply)

            # User launches Firefox later; modern Firefox stores profiles under $XDG_CONFIG_HOME/mozilla/firefox.
            profile = cfg / "mozilla/firefox/abcd1234.default-release"
            profile.mkdir(parents=True)
            (profile / "prefs.js").write_text("// Mozilla User Preferences\n", encoding="utf-8")

            # list_apps must report applied=False because the new profile has no generated theme files yet.
            listing_before = apptheme_mod.list_apps(ctx)
            ff_before = next(a for a in listing_before["apps"] if a["id"] == "firefox")
            self.assertTrue(ff_before["installed"])
            self.assertTrue(ff_before["enabled"])
            self.assertFalse(ff_before["applied"])
            self.assertEqual(
                ff_before["outputs"],
                ["~/.config/mozilla/firefox/abcd1234.default-release/chrome/serpantinum.css"],
            )

            # Re-running apply without force must populate the newly discovered profile.
            second_apply = apptheme_mod.apply(ctx, only=["firefox"], force=False)
            self.assertTrue(second_apply["ok"], second_apply)
            self.assertTrue(second_apply["apps"]["firefox"]["changed"])

            serp_css = profile / "chrome/serpantinum.css"
            user_chrome = profile / "chrome/userChrome.css"
            user_js = profile / "user.js"
            self.assertTrue(serp_css.is_file())
            self.assertTrue(user_chrome.is_file())
            self.assertTrue(user_js.is_file())

            css_text = serp_css.read_text(encoding="utf-8")
            for token in (
                "--toolbox-background-color: #1d1c14 !important;",
                "--toolbar-background-color: #212018 !important;",
                "--tab-background-color-selected: #36352c !important;",
                "--panel-background-color: #212018 !important;",
                "panel,\nmenupopup",
                ".tab-background:is([selected], [multiselected])",
            ):
                self.assertIn(token, css_text)

            self.assertIn('@import url("serpantinum.css");', user_chrome.read_text(encoding="utf-8"))
            self.assertIn(
                'user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);',
                user_js.read_text(encoding="utf-8"),
            )

            listing_after = apptheme_mod.list_apps(ctx)
            ff_after = next(a for a in listing_after["apps"] if a["id"] == "firefox")
            self.assertTrue(ff_after["applied"])

            # Removing userChrome.css externally must flip applied back to False and trigger re-apply cleanly.
            user_chrome.unlink()
            listing_broken = apptheme_mod.list_apps(ctx)
            ff_broken = next(a for a in listing_broken["apps"] if a["id"] == "firefox")
            self.assertFalse(ff_broken["applied"])

            reapply = apptheme_mod.apply(ctx, only=["firefox"], force=False)
            self.assertTrue(reapply["ok"])
            self.assertTrue(user_chrome.is_file())

            undone = apptheme_mod.undo(ctx, ["firefox"])
            self.assertEqual(undone["undone"], ["firefox"])
            self.assertFalse(serp_css.exists())
            self.assertFalse(user_chrome.exists())
            self.assertFalse(user_js.exists())


if __name__ == "__main__":
    unittest.main()
