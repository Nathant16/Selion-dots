#!/usr/bin/env python3
"""Tests for cross-distro font packages, fontconfig rules, and install_fonts()."""

import ast
import os
import re
import subprocess
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
DEPS_SH = REPO_ROOT / "install" / "modules" / "deps.sh"
DEPLOY_SH = REPO_ROOT / "install" / "modules" / "deploy.sh"
TUI_PY = REPO_ROOT / "install" / "tui.py"
PM_DIR = REPO_ROOT / "install" / "modules" / "pm"
FONTCONFIG_DIR = REPO_ROOT / "src" / "assets" / "fontconfig"

EXPECTED_CORE_FONTS = {
    "ttf-jetbrains-mono",
    "ttf-jetbrains-mono-nerd",
    "ttf-dejavu",
    "ttf-liberation",
    "noto-fonts",
    "noto-fonts-cjk",
    "noto-fonts-emoji",
}


def _bash_array(script_path: Path, var_name: str) -> list[str]:
    out = subprocess.check_output(
        [
            "bash",
            "-c",
            f'source "{script_path}"; printf "%s\\n" "${{{var_name}[@]}}"'
        ],
        text=True,
    )
    return [line for line in out.splitlines() if line]


def _tui_default_required_pkgs() -> list[str]:
    tree = ast.parse(TUI_PY.read_text(encoding="utf-8"))
    for node in tree.body:
        if isinstance(node, ast.Assign):
            for target in node.targets:
                if isinstance(target, ast.Name) and target.id == "DEFAULT_REQUIRED_PKGS":
                    val = ast.literal_eval(node.value)
                    return list(val)
    raise RuntimeError("DEFAULT_REQUIRED_PKGS not found in install/tui.py")


class TestInstallerFonts(unittest.TestCase):
    def test_required_pkgs_match_tui_and_include_core_fonts(self):
        deps_pkgs = _bash_array(DEPS_SH, "REQUIRED_PKGS")
        tui_pkgs = _tui_default_required_pkgs()
        self.assertEqual(deps_pkgs, tui_pkgs)
        for font_pkg in EXPECTED_CORE_FONTS:
            self.assertIn(font_pkg, deps_pkgs)

    def test_all_pm_backends_resolve_font_packages(self):
        env = dict(os.environ)
        env["OS_RELEASE_FILE"] = "/dev/null"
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
                    for pkg in "${{REQUIRED_PKGS[@]}}" "${{PM_EXTRA_PKGS[@]}}"; do
                        res="$(pm_resolve_name "$pkg")"
                        if [ -n "${{PM_RELEASE_MAP[$pkg]:-}}" ]; then
                            res="release:${{PM_RELEASE_MAP[$pkg]}}"
                        fi
                        printf "%s=%s\\n" "$pkg" "$res"
                    done
                    ''',
                ],
                env=env,
                text=True,
            )
            resolved = dict(line.split("=", 1) for line in out.splitlines() if "=" in line)
            for font_pkg in EXPECTED_CORE_FONTS:
                self.assertIn(font_pkg, resolved, f"{font_pkg} missing in {pm_name}")
                self.assertTrue(resolved[font_pkg], f"{font_pkg} resolved empty in {pm_name}")
                if pm_name != "pacman.sh":
                    self.assertNotEqual(
                        resolved[font_pkg],
                        "ttf-nerd-fonts-symbols-mono",
                        f"Arch-only package leaked to {pm_name}",
                    )
            if pm_name == "pacman.sh":
                self.assertIn("ttf-nerd-fonts-symbols-mono", resolved)
            if pm_name == "dnf.sh":
                for subpkg in (
                    "google-noto-sans-arabic-fonts",
                    "google-noto-sans-armenian-fonts",
                    "google-noto-sans-devanagari-fonts",
                    "google-noto-sans-hebrew-fonts",
                    "google-noto-sans-thai-fonts",
                    "google-noto-sans-georgian-fonts",
                    "google-noto-sans-mono-fonts",
                    "google-noto-sans-symbols-fonts",
                    "google-noto-sans-symbols2",
                    "google-noto-sans-math-fonts",
                ):
                    self.assertIn(subpkg, resolved)
                self.assertEqual(
                    resolved["google-noto-sans-symbols2"],
                    "google-noto-sans-symbols-2-fonts|google-noto-sans-symbols2-fonts",
                )
            if pm_name == "portage.sh":
                for atom in resolved.values():
                    self.assertRegex(atom, r"^[a-z0-9-]+/[a-zA-Z0-9+_.-]+(:[0-9]+)?$")

    def test_fontconfig_xml_valid_and_preserves_noto_fallback(self):
        fallbacks = FONTCONFIG_DIR / "59-selion-fallbacks.conf"
        twemoji = FONTCONFIG_DIR / "75-twemoji.conf"
        self.assertTrue(fallbacks.is_file())
        self.assertTrue(twemoji.is_file())

        fb_root = ET.parse(fallbacks).getroot()
        fb_families = {el.text.strip() for el in fb_root.findall(".//family") if el.text}
        fb_strings = {el.text.strip() for el in fb_root.findall(".//match//edit/string") if el.text}
        for fam in (
            "Noto Sans",
            "Noto Sans Mono",
            "Noto Sans Arabic",
            "Noto Sans Devanagari",
            "Noto Sans Armenian",
            "Noto Sans CJK SC",
            "Noto Sans CJK TC",
            "Noto Sans CJK JP",
            "Noto Sans CJK KR",
            "Noto Sans Symbols",
            "Noto Sans Symbols 2",
            "Noto Sans Math",
            "Symbols Nerd Font Mono",
            "DejaVu Sans",
        ):
            self.assertIn(fam, fb_families)
        for strong_fam in (
            "Noto Sans",
            "Noto Sans Mono",
            "Noto Sans Arabic",
            "Noto Sans Symbols",
            "Noto Sans Symbols 2",
            "Noto Sans Math",
        ):
            self.assertIn(strong_fam, fb_strings)

        tw_root = ET.parse(twemoji).getroot()
        tw_text = twemoji.read_text(encoding="utf-8")
        self.assertIn("Noto Color Emoji", tw_text)
        # Ensure Noto Color Emoji match prepends Twitter Color Emoji instead of erasing Noto Color Emoji.
        self.assertRegex(
            tw_text,
            re.compile(
                r'<string>Noto Color Emoji</string></test>\s*'
                r'<edit name="family" mode="prepend"',
                re.DOTALL,
            ),
        )
        self.assertIsNotNone(tw_root)

        deploy_text = DEPLOY_SH.read_text(encoding="utf-8")
        self.assertIn('for fc_conf in "$fontconfig_dir"/*.conf', deploy_text)
        self.assertIn('rm -f "$fontconfig_dir/66-selion-fallbacks.conf"', deploy_text)

    def test_install_fonts_deploys_bundled_symbols_when_missing(self):
        with tempfile.TemporaryDirectory() as td:
            home = Path(td) / "home"
            bin_dir = Path(td) / "bin"
            (home / ".local" / "share" / "fonts" / "IosevkaNerdFont").mkdir(parents=True)
            (home / ".local" / "share" / "fonts" / "IosevkaNerdFont" / "IosevkaNerdFont-Regular.ttf").write_text(
                "stub", encoding="utf-8"
            )
            bin_dir.mkdir(parents=True)

            # Mock fc-list (no Symbols Nerd Font installed), fc-cache, and sudo (no-op)
            fc_list = bin_dir / "fc-list"
            fc_list.write_text("#!/usr/bin/env bash\nexit 0\n", encoding="utf-8")
            fc_list.chmod(0o755)
            fc_cache = bin_dir / "fc-cache"
            fc_cache.write_text("#!/usr/bin/env bash\nexit 0\n", encoding="utf-8")
            fc_cache.chmod(0o755)
            sudo_stub = bin_dir / "sudo"
            sudo_stub.write_text("#!/usr/bin/env bash\nexit 0\n", encoding="utf-8")
            sudo_stub.chmod(0o755)

            env = dict(os.environ)
            env["HOME"] = str(home)
            env["PROJECT_ROOT"] = str(REPO_ROOT)
            env["PATH"] = f"{bin_dir}:{env['PATH']}"

            subprocess.run(
                ["bash", "-c", f'source "{DEPS_SH}"; install_fonts'],
                env=env,
                check=True,
                capture_output=True,
                text=True,
            )

            deployed_sym = home / ".local" / "share" / "fonts" / "NerdFontsSymbols" / "SymbolsNerdFontMono-Regular.ttf"
            self.assertTrue(deployed_sym.is_file())
            self.assertEqual(
                deployed_sym.stat().st_size,
                (REPO_ROOT / "src" / "assets" / "fonts" / "SymbolsNerdFontMono-Regular.ttf").stat().st_size,
            )

    def test_fontconfig_fallback_resolves_symbols_and_scripts_when_installed(self):
        import shutil
        if not shutil.which("fc-match") or not shutil.which("fc-list"):
            self.skipTest("fontconfig tools not installed")
        installed = subprocess.check_output(["fc-list", ":", "family"], text=True)
        for needed in ("Noto Sans Math", "Noto Sans Symbols 2", "Noto Sans Arabic", "Noto Sans"):
            if needed not in installed:
                self.skipTest(f"{needed} not installed on test host")

        with tempfile.TemporaryDirectory() as td:
            td_path = Path(td)
            conf_d = td_path / "conf.d"
            conf_d.mkdir()
            sys_conf_d = Path("/etc/fonts/conf.d")
            if sys_conf_d.is_dir():
                for entry in sys_conf_d.iterdir():
                    if entry.name in ("59-selion-fallbacks.conf", "66-selion-fallbacks.conf", "75-twemoji.conf"):
                        continue
                    if entry.suffix == ".conf":
                        (conf_d / entry.name).symlink_to(entry)
            (conf_d / "59-selion-fallbacks.conf").symlink_to(FONTCONFIG_DIR / "59-selion-fallbacks.conf")
            (conf_d / "75-twemoji.conf").symlink_to(FONTCONFIG_DIR / "75-twemoji.conf")

            root_conf = td_path / "fonts.conf"
            root_conf.write_text(
                f'''<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
<fontconfig>
    <dir>/usr/share/fonts</dir>
    <dir prefix="xdg">fonts</dir>
    <cachedir>/var/cache/fontconfig</cachedir>
    <cachedir prefix="xdg">fontconfig</cachedir>
    <include ignore_missing="yes">{conf_d}</include>
</fontconfig>
''',
                encoding="utf-8",
            )
            env = dict(os.environ)
            env["FONTCONFIG_FILE"] = str(root_conf)

            checks = [
                ("Adwaita Mono:charset=23af", "Noto Sans Math"),
                ("Adwaita Mono:charset=2750", "Noto Sans Symbols 2"),
                ("Adwaita Mono:charset=292c", "Noto Sans Math"),
                ("Adwaita Mono:charset=639", "Noto Sans Arabic"),
                ("sans-serif:charset=23af", "Noto Sans Math"),
                ("sans-serif:charset=2750", "Noto Sans Symbols 2"),
                ("sans-serif:charset=292c", "Noto Sans Math"),
                ("sans-serif:charset=639", "Noto Sans Arabic"),
                ("sans-serif:charset=30ab", "Noto Sans CJK SC"),
                ("sans-serif:lang=ar", "Noto Sans Arabic"),
                ("sans-serif:lang=ja", "Noto Sans CJK JP"),
                ("sans-serif:lang=ko", "Noto Sans CJK KR"),
                ("sans-serif:lang=zh-tw", "Noto Sans CJK TC"),
                ("sans-serif:lang=hi", "Noto Sans Devanagari"),
                ("sans-serif:lang=ru", "Noto Sans"),
            ]
            for query, expected_family in checks:
                got = subprocess.check_output(
                    ["fc-match", query, "-f", "%{family[0]}"],
                    env=env,
                    text=True,
                ).strip()
                self.assertEqual(got, expected_family, f"query {query!r} resolved to {got!r}")


if __name__ == "__main__":
    unittest.main()
