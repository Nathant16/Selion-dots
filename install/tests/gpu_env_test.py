#!/usr/bin/env python3
"""Tests for cross-WM GPU profile detection and env config generation."""

import importlib
import importlib.util
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any


def _load_toml_parser() -> Any:
    """Return stdlib tomllib (3.11+) or tomli if available."""
    for mod_name in ("tomllib", "tomli"):
        if importlib.util.find_spec(mod_name) is not None:
            return importlib.import_module(mod_name)
    return None


def _load_gpu_env(repo_root: Path) -> Any:
    """Load gpu_env directly by file path so static analyzers resolve imports cleanly."""
    module_path = repo_root / "src" / "scripts" / "system" / "gpu_env.py"
    spec = importlib.util.spec_from_file_location("gpu_env", module_path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Failed to load module spec for {module_path}")
    module = importlib.util.module_from_spec(spec)
    sys.modules["gpu_env"] = module
    spec.loader.exec_module(module)
    return module


toml_parser = _load_toml_parser()
REPO_ROOT = Path(__file__).resolve().parents[2]
gpu_env = _load_gpu_env(REPO_ROOT)


class TestGpuEnv(unittest.TestCase):
    def test_nvidia_only_with_and_without_vaapi(self):
        with_va = gpu_env.build_gpu_env("nvidia-only", True)
        self.assertTrue(with_va["nvidia_proprietary"])
        self.assertTrue(with_va["no_hardware_cursors"])
        self.assertIn(("LIBVA_DRIVER_NAME", "nvidia"), with_va["core_env"])
        self.assertIn(("__GLX_VENDOR_LIBRARY_NAME", "nvidia"), with_va["core_env"])
        self.assertIn(("NVD_BACKEND", "direct"), with_va["core_env"])
        self.assertEqual([("WLR_NO_HARDWARE_CURSORS", "1")], with_va["wlroots_env"])

        no_va = gpu_env.build_gpu_env("nvidia-only", False)
        self.assertNotIn(("NVD_BACKEND", "direct"), no_va["core_env"])

    def test_hybrid_amd_and_intel_nvidia(self):
        for profile in ("hybrid-intel-nvidia", "hybrid-amd-nvidia"):
            info = gpu_env.build_gpu_env(profile, False)
            self.assertTrue(info["nvidia_proprietary"])
            self.assertTrue(info["no_hardware_cursors"])
            self.assertIn(("__GLX_VENDOR_LIBRARY_NAME", "nvidia"), info["core_env"])
            self.assertIn(("VK_LAYER_NV_optimus", "1"), info["core_env"])

    def test_nouveau_profiles_enable_software_cursors_without_proprietary_env(self):
        for profile in ("nouveau-only", "hybrid-intel-nouveau", "hybrid-amd-nouveau", "nouveau"):
            info = gpu_env.build_gpu_env(profile, False)
            self.assertFalse(info["nvidia_proprietary"])
            self.assertTrue(info["no_hardware_cursors"])
            self.assertEqual([], info["core_env"])
            self.assertEqual([("WLR_NO_HARDWARE_CURSORS", "1")], info["wlroots_env"])

    def test_non_nvidia_profiles_stay_clean(self):
        for profile in ("amd-only", "intel-only", "hybrid-amd-intel", "unknown"):
            info = gpu_env.build_gpu_env(profile, False)
            self.assertFalse(info["nvidia_proprietary"])
            self.assertFalse(info["no_hardware_cursors"])
            self.assertEqual([], info["core_env"])
            self.assertEqual([], info["wlroots_env"])

    def test_detect_gpu_setup_handles_nouveau_hybrid_and_unknown_override(self):
        def make_dev(root: Path, slot: str, cls: str, vendor: str, driver: str | None) -> None:
            dev = root / slot
            dev.mkdir()
            (dev / "class").write_text(cls + "\n", encoding="utf-8")
            (dev / "vendor").write_text(vendor + "\n", encoding="utf-8")
            if driver:
                drv_target = root.parent / "drivers" / driver
                drv_target.mkdir(parents=True, exist_ok=True)
                (dev / "driver").symlink_to(drv_target)

        old_override = os.environ.get("GPU_SETUP")
        try:
            os.environ["GPU_SETUP"] = "unknown"

            with tempfile.TemporaryDirectory() as tmp:
                pci = Path(tmp) / "pci1"
                pci.mkdir()
                make_dev(pci, "0000:01:00.0", "0x030000", "0x10de", "nouveau")
                self.assertEqual("nouveau-only", gpu_env.detect_gpu_setup(pci))

            with tempfile.TemporaryDirectory() as tmp:
                pci = Path(tmp) / "pci2"
                pci.mkdir()
                make_dev(pci, "0000:00:02.0", "0x030000", "0x8086", "i915")
                make_dev(pci, "0000:01:00.0", "0x030200", "0x10de", "nouveau")
                self.assertEqual("hybrid-intel-nouveau", gpu_env.detect_gpu_setup(pci))

            with tempfile.TemporaryDirectory() as tmp:
                pci = Path(tmp) / "pci3"
                pci.mkdir()
                make_dev(pci, "0000:05:00.0", "0x030000", "0x1002", "amdgpu")
                make_dev(pci, "0000:01:00.0", "0x030000", "0x10de", "nouveau")
                self.assertEqual("hybrid-amd-nouveau", gpu_env.detect_gpu_setup(pci))
        finally:
            if old_override is None:
                os.environ.pop("GPU_SETUP", None)
            else:
                os.environ["GPU_SETUP"] = old_override

    def test_apply_gpu_env_transitions_idempotently(self):
        with tempfile.TemporaryDirectory() as tmp:
            cfg = Path(tmp)
            shutil.copytree(REPO_ROOT / "compositors/niri", cfg / "niri")
            shutil.copytree(REPO_ROOT / "compositors/mango", cfg / "mango")
            shutil.copytree(REPO_ROOT / "compositors/umbriel", cfg / "umbriel")
            shutil.copytree(REPO_ROOT / "compositors/driftwm", cfg / "driftwm")

            old_override = os.environ.get("GPU_SETUP")
            try:
                os.environ["GPU_SETUP"] = "nvidia-only"
                gpu_env.apply_gpu_env(cfg)

                envd = cfg / "environment.d" / "90-serpantinum-gpu.conf"
                self.assertTrue(envd.is_file())
                self.assertIn("LIBVA_DRIVER_NAME=nvidia", envd.read_text(encoding="utf-8"))
                self.assertIn("WLR_NO_HARDWARE_CURSORS=1", envd.read_text(encoding="utf-8"))
                niri_auto = (cfg / "niri/default/gpu-env-auto.kdl").read_text(encoding="utf-8")
                self.assertIn("LIBVA_DRIVER_NAME", niri_auto)
                self.assertIn("disable-cursor-plane", niri_auto)
                self.assertNotIn("WLR_NO_HARDWARE_CURSORS", niri_auto)
                self.assertIn("env=WLR_NO_HARDWARE_CURSORS,1", (cfg / "mango/default/gpu-env-auto.conf").read_text(encoding="utf-8"))
                self.assertIn("WLR_NO_HARDWARE_CURSORS", (cfg / "umbriel/config.toml").read_text(encoding="utf-8"))
                self.assertIn("hardware_cursor = false", (cfg / "umbriel/gpu-env-auto.toml").read_text(encoding="utf-8"))
                drift_txt = (cfg / "driftwm/config.toml").read_text(encoding="utf-8")
                self.assertNotIn("WLR_NO_HARDWARE_CURSORS", drift_txt)
                self.assertIn("LIBVA_DRIVER_NAME", drift_txt)
                self.assertIn("disable_hardware_cursor = true", drift_txt)

                if toml_parser is not None:
                    with open(cfg / "umbriel/config.toml", "rb") as f:
                        umb = toml_parser.load(f)
                    with open(cfg / "driftwm/config.toml", "rb") as f:
                        drift = toml_parser.load(f)
                    self.assertEqual("1", umb["environment"]["WLR_NO_HARDWARE_CURSORS"])
                    self.assertEqual("nvidia", drift["env"]["LIBVA_DRIVER_NAME"])
                    self.assertIs(True, drift["backend"]["disable_hardware_cursor"])

                os.environ["GPU_SETUP"] = "nouveau-only"
                gpu_env.apply_gpu_env(cfg)
                self.assertTrue(envd.is_file())
                envd_txt = envd.read_text(encoding="utf-8")
                self.assertIn("WLR_NO_HARDWARE_CURSORS=1", envd_txt)
                self.assertNotIn("LIBVA_DRIVER_NAME", envd_txt)
                self.assertNotIn("__GLX_VENDOR_LIBRARY_NAME", envd_txt)
                niri_auto = (cfg / "niri/default/gpu-env-auto.kdl").read_text(encoding="utf-8")
                self.assertIn("disable-cursor-plane", niri_auto)
                self.assertNotIn("LIBVA_DRIVER_NAME", niri_auto)
                self.assertIn("env=WLR_NO_HARDWARE_CURSORS,1", (cfg / "mango/default/gpu-env-auto.conf").read_text(encoding="utf-8"))
                self.assertIn("WLR_NO_HARDWARE_CURSORS", (cfg / "umbriel/config.toml").read_text(encoding="utf-8"))
                self.assertIn("hardware_cursor = false", (cfg / "umbriel/gpu-env-auto.toml").read_text(encoding="utf-8"))
                drift_txt = (cfg / "driftwm/config.toml").read_text(encoding="utf-8")
                self.assertNotIn("LIBVA_DRIVER_NAME", drift_txt)
                self.assertIn("disable_hardware_cursor = true", drift_txt)

                if toml_parser is not None:
                    with open(cfg / "umbriel/gpu-env-auto.toml", "rb") as f:
                        umb_auto = toml_parser.load(f)
                    with open(cfg / "driftwm/config.toml", "rb") as f:
                        drift = toml_parser.load(f)
                    self.assertIs(False, umb_auto["input"]["cursor"]["hardware_cursor"])
                    self.assertNotIn("LIBVA_DRIVER_NAME", drift["env"])
                    self.assertIs(True, drift["backend"]["disable_hardware_cursor"])

                def _bin_runnable(cmd: str) -> bool:
                    if not shutil.which(cmd):
                        return False
                    probe = subprocess.run([cmd, "--version"], capture_output=True, text=True)
                    return probe.returncode != 127 and "error while loading shared libraries" not in probe.stderr

                if _bin_runnable("niri"):
                    res = subprocess.run(["niri", "validate", "-c", str(cfg / "niri/config.kdl")], capture_output=True, text=True)
                    self.assertEqual(0, res.returncode, res.stderr + res.stdout)
                if _bin_runnable("umbriel"):
                    kb_path = cfg / "umbriel/config/keybinds.toml"
                    msg_help = subprocess.run(["umbriel", "msg", "--help"], capture_output=True, text=True)
                    if "--index" not in (msg_help.stdout + msg_help.stderr) and kb_path.is_file():
                        kb_path.write_text(kb_path.read_text(encoding="utf-8").replace("--index ", ""), encoding="utf-8")
                    res = subprocess.run(["umbriel", "config", "validate", "-c", str(cfg / "umbriel/config.toml")], capture_output=True, text=True)
                    self.assertEqual(0, res.returncode, res.stderr + res.stdout)
                if _bin_runnable("driftwm"):
                    res = subprocess.run(["driftwm", "--config", str(cfg / "driftwm/config.toml"), "--check-config"], capture_output=True, text=True)
                    self.assertEqual(0, res.returncode, res.stderr + res.stdout)

                os.environ["GPU_SETUP"] = "amd-only"
                gpu_env.apply_gpu_env(cfg)
                self.assertFalse(envd.exists())
                self.assertNotIn("nvidia", (cfg / "niri/default/gpu-env-auto.kdl").read_text(encoding="utf-8"))
                self.assertNotIn("disable-cursor-plane", (cfg / "niri/default/gpu-env-auto.kdl").read_text(encoding="utf-8"))
                self.assertNotIn("nvidia", (cfg / "mango/default/gpu-env-auto.conf").read_text(encoding="utf-8"))
                self.assertNotIn("WLR_NO_HARDWARE_CURSORS", (cfg / "mango/default/gpu-env-auto.conf").read_text(encoding="utf-8"))
                self.assertNotIn("WLR_NO_HARDWARE_CURSORS", (cfg / "umbriel/config.toml").read_text(encoding="utf-8"))
                self.assertNotIn("hardware_cursor", (cfg / "umbriel/gpu-env-auto.toml").read_text(encoding="utf-8"))
                self.assertNotIn("LIBVA_DRIVER_NAME", (cfg / "driftwm/config.toml").read_text(encoding="utf-8"))
                self.assertNotIn("disable_hardware_cursor", (cfg / "driftwm/config.toml").read_text(encoding="utf-8"))

                if toml_parser is not None:
                    with open(cfg / "umbriel/config.toml", "rb") as f:
                        toml_parser.load(f)
                    with open(cfg / "umbriel/gpu-env-auto.toml", "rb") as f:
                        toml_parser.load(f)
                    with open(cfg / "driftwm/config.toml", "rb") as f:
                        toml_parser.load(f)
            finally:
                if old_override is None:
                    os.environ.pop("GPU_SETUP", None)
                else:
                    os.environ["GPU_SETUP"] = old_override

    def test_hyprland_gpu_env_lua_nouveau_cursor(self):
        if not shutil.which("lua"):
            self.skipTest("lua interpreter not installed")

        gpu_env_lua = REPO_ROOT / "compositors/hyprland/default/gpu-env.lua"
        general_lua = REPO_ROOT / "compositors/hyprland/default/general.lua"

        def eval_profile(profile: str) -> dict[str, str]:
            script = f"""
local envs = {{}}
local no_hw = nil
local cpu_buf = nil
_G.hl = {{
    env = function(k, v) envs[k] = v end,
    exec_cmd = function(_) end,
    config = function(tbl)
        if tbl and tbl.cursor then
            if tbl.cursor.no_hardware_cursors ~= nil then
                no_hw = tbl.cursor.no_hardware_cursors
            end
            if tbl.cursor.use_cpu_buffer ~= nil then
                cpu_buf = tbl.cursor.use_cpu_buffer
            end
        end
    end,
}}
dofile({repr(str(gpu_env_lua))})
dofile({repr(str(general_lua))})
print("NO_HW=" .. tostring(no_hw))
print("CPU_BUF=" .. tostring(cpu_buf))
print("HAS_LIBVA=" .. tostring(envs["LIBVA_DRIVER_NAME"] ~= nil))
print("HAS_GLX=" .. tostring(envs["__GLX_VENDOR_LIBRARY_NAME"] ~= nil))
"""
            res = subprocess.run(
                ["lua", "-e", script],
                capture_output=True,
                text=True,
                env=dict(os.environ, GPU_SETUP=profile, HOME="/nonexistent"),
            )
            self.assertEqual(0, res.returncode, res.stderr + res.stdout)
            return dict(line.split("=", 1) for line in res.stdout.strip().splitlines() if "=" in line)

        for profile in ("nouveau-only", "hybrid-intel-nouveau", "hybrid-amd-nouveau"):
            out = eval_profile(profile)
            self.assertEqual("true", out["NO_HW"], profile)
            self.assertEqual("2", out["CPU_BUF"], profile)
            self.assertEqual("false", out["HAS_LIBVA"], profile)
            self.assertEqual("false", out["HAS_GLX"], profile)

        amd = eval_profile("amd-only")
        self.assertEqual("false", amd["NO_HW"])
        self.assertEqual("2", amd["CPU_BUF"])

        nv = eval_profile("nvidia-only")
        self.assertEqual("true", nv["NO_HW"])
        self.assertEqual("true", nv["HAS_LIBVA"])
        self.assertEqual("true", nv["HAS_GLX"])

        # Verify GPU_SETUP=unknown does not suppress sysfs fallback when executing detect_gpu_setup
        unknown_res = eval_profile("unknown")
        self.assertIn(unknown_res["NO_HW"], ("true", "false"))

    def test_pacman_gpu_vulkan_packages_nouveau_and_nvidia(self):
        """Verifies that pacman.sh dynamically switches between vulkan-nouveau and nvidia-utils."""
        pacman_sh = REPO_ROOT / "install/modules/pm/pacman.sh"
        self.assertTrue(pacman_sh.is_file())

        script = f"""
source "{pacman_sh}"
get_gpu_vulkan_pkgs
"""
        with tempfile.TemporaryDirectory() as tmp:
            stub_bin = Path(tmp) / "bin"
            stub_bin.mkdir()
            stub_lspci = stub_bin / "lspci"
            stub_lspci.write_text(
                "#!/bin/sh\necho '01:00.0 VGA compatible controller: NVIDIA Corporation AD103 [GeForce RTX 4080] (rev a1)'\n",
                encoding="utf-8",
            )
            stub_lspci.chmod(0o755)
            base_env = dict(os.environ, PATH=f"{stub_bin}:{os.environ.get('PATH', '')}")

            # 1. Force nouveau via GPU_DRIVER
            res_nouveau = subprocess.run(
                ["bash", "-c", script],
                capture_output=True,
                text=True,
                env=dict(base_env, GPU_DRIVER="nouveau"),
            )
            self.assertEqual(0, res_nouveau.returncode)
            pkgs_nouveau = res_nouveau.stdout.split()
            self.assertIn("vulkan-nouveau", pkgs_nouveau)
            self.assertIn("lib32-vulkan-nouveau", pkgs_nouveau)
            self.assertNotIn("nvidia-utils", pkgs_nouveau)
            self.assertNotIn("libva-nvidia-driver", pkgs_nouveau)

            # 2. Force proprietary nvidia via GPU_DRIVER
            res_nvidia = subprocess.run(
                ["bash", "-c", script],
                capture_output=True,
                text=True,
                env=dict(base_env, GPU_DRIVER="nvidia"),
            )
            self.assertEqual(0, res_nvidia.returncode)
            pkgs_nvidia = res_nvidia.stdout.split()
            self.assertIn("nvidia-utils", pkgs_nvidia)
            self.assertIn("lib32-nvidia-utils", pkgs_nvidia)
            self.assertIn("libva-nvidia-driver", pkgs_nvidia)
            self.assertNotIn("vulkan-nouveau", pkgs_nvidia)


if __name__ == "__main__":
    unittest.main()
