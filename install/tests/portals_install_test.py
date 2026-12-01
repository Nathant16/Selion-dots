#!/usr/bin/env python3
"""Tests for Wayland ScreenCast portal packages and per-compositor portals.conf setup."""

import os
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
DEPS_SH = REPO_ROOT / "install" / "modules" / "deps.sh"
SKI_SH = REPO_ROOT / "install" / "modules" / "ski.sh"
PM_DIR = REPO_ROOT / "install" / "modules" / "pm"
TUI_PY = REPO_ROOT / "install" / "tui.py"


class TestPortalsInstall(unittest.TestCase):
    def test_compositor_portal_packages_match_tui_and_resolve_every_pm(self):
        import sys
        sys.path.insert(0, str(REPO_ROOT / "install"))
        import tui  # type: ignore

        expected = {
            "hyprland": ["xdg-desktop-portal-hyprland"],
            "niri": ["xdg-desktop-portal-gnome"],
            "sway": ["xdg-desktop-portal-wlr", "slurp"],
            "mango": ["xdg-desktop-portal-wlr", "slurp"],
            "driftwm": ["xdg-desktop-portal-wlr", "slurp"],
            "umbriel": [],
        }

        for comp, exp in expected.items():
            out = subprocess.check_output(
                ["bash", "-c", f'source "{DEPS_SH}"; compositor_portal_packages "{comp}"'],
                text=True,
            )
            got = [line for line in out.splitlines() if line]
            self.assertEqual(got, exp, f"deps.sh portal mismatch for {comp}")

            st = tui.InstallerState(
                preview=True,
                auth_demo=False,
                project_root=str(REPO_ROOT),
                modules_dir=str(REPO_ROOT / "install" / "modules"),
                repo_slug="Nathant16/Selion-dots",
                install_state="fresh",
                old_version="",
                target_version="2.9.1.35",
                target_commit="test",
                old_commit="",
                user_name="test",
                os_name="Arch Linux",
                cpu_info="CPU",
                gpu_info="GPU",
                telemetry_id="id",
                enable_telemetry=False,
                opt_sddm=False,
                replace_dm=False,
                sddm_wayland=False,
                install_full_wallpapers=False,
                selected_compositors=[comp],
                detected_compositor_label="",
                multiple_compositors_detected=False,
                unsupported_compositor_detected=False,
                current_dm="",
                compositor_installed={"driftwm": True},
                required_pkgs=list(tui.DEFAULT_REQUIRED_PKGS),
                pm_extra_pkgs=[],
                sddm_pkgs=[],
                sddm_needs_weston=False,
                package_installed={},
            )
            active = st.active_packages()
            self.assertIn("xdg-desktop-portal", active)
            self.assertIn("xdg-desktop-portal-gtk", active)
            for p in exp:
                self.assertIn(p, active, f"tui.py active_packages missing {p} for {comp}")

        env = dict(os.environ, OS_RELEASE_FILE="/dev/null")
        all_portals = [
            "xdg-desktop-portal",
            "xdg-desktop-portal-gtk",
            "xdg-desktop-portal-hyprland",
            "xdg-desktop-portal-gnome",
            "xdg-desktop-portal-wlr",
            "slurp",
        ]
        for pm_name in ("pacman.sh", "dnf.sh", "void.sh", "portage.sh"):
            pm_path = PM_DIR / pm_name
            out = subprocess.check_output(
                [
                    "bash",
                    "-c",
                    f'''
                    set -e
                    source "{DEPS_SH}"
                    source "{pm_path}"
                    for p in {" ".join(all_portals)}; do
                        printf "%s=%s\\n" "$p" "$(pm_resolve_name "$p")"
                    done
                    ''',
                ],
                env=env,
                text=True,
            )
            resolved = dict(line.split("=", 1) for line in out.splitlines() if "=" in line)
            for p in all_portals:
                self.assertTrue(resolved.get(p), f"{p} unresolved in {pm_name}")
                if pm_name == "portage.sh":
                    self.assertRegex(resolved[p], r"^[a-z0-9-]+/[a-zA-Z0-9+_.-]+$")

    def test_ski_portal_preference_writes_per_compositor_configs(self):
        with tempfile.TemporaryDirectory() as td:
            xdg_cfg = Path(td) / "config"
            portal_dir = xdg_cfg / "xdg-desktop-portal"
            portal_dir.mkdir(parents=True)
            # Simulate legacy single-key portals.conf that used to shadow ScreenCast backends.
            (portal_dir / "portals.conf").write_text(
                "[preferred]\norg.freedesktop.impl.portal.FileChooser=ski\n",
                encoding="utf-8",
            )
            env = dict(os.environ, XDG_CONFIG_HOME=str(xdg_cfg))
            subprocess.run(
                [
                    "bash",
                    "-e",
                    "-c",
                    f'''
                    source "{SKI_SH}"
                    ski_set_portal_preference
                    # Second invocation under set -e must succeed cleanly when keys already exist.
                    ski_set_portal_preference
                    # Empty jq output on dock settings also must not abort set -e.
                    mkdir -p "{xdg_cfg}/serpantinum"
                    : > "{xdg_cfg}/serpantinum/settings.json"
                    ski_set_dock_entry
                    ''',
                ],
                env=env,
                check=True,
            )

            generic = (portal_dir / "portals.conf").read_text(encoding="utf-8")
            self.assertIn("default=gtk", generic)
            self.assertIn("org.freedesktop.impl.portal.FileChooser=ski;gtk", generic)

            hypr = (portal_dir / "hyprland-portals.conf").read_text(encoding="utf-8")
            self.assertIn("default=hyprland;gtk", hypr)
            self.assertIn("org.freedesktop.impl.portal.FileChooser=ski;gtk", hypr)

            niri = (portal_dir / "niri-portals.conf").read_text(encoding="utf-8")
            self.assertIn("default=gnome;gtk", niri)
            self.assertIn("org.freedesktop.impl.portal.FileChooser=ski;gtk", niri)

            for wlr_comp in ("sway", "mango", "driftwm"):
                txt = (portal_dir / f"{wlr_comp}-portals.conf").read_text(encoding="utf-8")
                self.assertIn("org.freedesktop.impl.portal.ScreenCast=wlr", txt)
                self.assertIn("org.freedesktop.impl.portal.FileChooser=ski;gtk", txt)

            umb = (portal_dir / "umbriel-portals.conf").read_text(encoding="utf-8")
            self.assertIn("default=umbriel;gtk", umb)
            self.assertIn("org.freedesktop.impl.portal.FileChooser=ski;luciole;gtk", umb)

    def test_github_latest_release_json_falls_back_on_api_403(self):
        with tempfile.TemporaryDirectory() as td:
            bin_dir = Path(td) / "bin"
            bin_dir.mkdir()
            curl_stub = bin_dir / "curl"
            curl_stub.write_text(
                """#!/usr/bin/env bash
url="${@: -1}"
if [[ "$url" == *"api.github.com"* ]]; then
    exit 22
elif [[ "$url" == *"/releases/latest" ]]; then
    printf "https://github.com/ilyamiro/Ski/releases/tag/v0.7.3"
    exit 0
elif [[ "$url" == *"/releases/expanded_assets/v0.7.3" ]]; then
    cat <<'HTML'
<a href="/ilyamiro/Ski/releases/download/v0.7.3/ski-0.7.3-x86_64-linux.tar.gz">pkg</a>
<a href="/ilyamiro/Ski/releases/download/v0.7.3/SHA256SUMS">sums</a>
HTML
    exit 0
fi
exit 1
""",
                encoding="utf-8",
            )
            curl_stub.chmod(0o755)
            env = dict(os.environ, PATH=f"{bin_dir}:{os.environ['PATH']}")
            out = subprocess.check_output(
                [
                    "bash",
                    "-e",
                    "-c",
                    f'source "{DEPS_SH}"; github_latest_release_json "ilyamiro/Ski"',
                ],
                env=env,
                text=True,
            )
            import json
            data = json.loads(out)
            self.assertEqual(data["tag_name"], "v0.7.3")
            names = [a["name"] for a in data["assets"]]
            self.assertIn("ski-0.7.3-x86_64-linux.tar.gz", names)
            self.assertIn("SHA256SUMS", names)


if __name__ == "__main__":
    unittest.main()
