#!/usr/bin/env python3
"""Fake-sysfs and safety tests for Selion battery & power profile scripts."""

import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
BATTERY_BIN = REPO_ROOT / "src" / "scripts" / "system" / "battery"
HELPER_SH = REPO_ROOT / "src" / "scripts" / "system" / "apply-power-profile.sh"
SUDOERS_FILE = REPO_ROOT / "src" / "assets" / "sudoers" / "99-serpantinum-power"
DEPLOY_SH = REPO_ROOT / "install" / "modules" / "deploy.sh"


def _w(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")


def _r(path: Path) -> str:
    return path.read_text(encoding="utf-8").strip()


class FakeHardwareEnv:
    def __init__(self, tmp: Path, mode: str = "desktop"):
        self.root = tmp / "sysroot"
        self.ps_dir = self.root / "sys/class/power_supply"
        self.chassis_file = self.root / "sys/class/dmi/id/chassis_type"
        self.lid_dir = self.root / "proc/acpi/button/lid"
        self.opts_file = tmp / "config/serpantinum/power_optimizations.json"
        self.state_dir = tmp / "run"
        self.driftwm_cfg = tmp / "config/driftwm/config.toml"

        # Common CPU + kernel + sound + ASPM knobs
        _w(self.root / "sys/module/pcie_aspm/parameters/policy", "[default] performance powersave powersupersave\n")
        _w(self.root / "sys/devices/system/cpu/cpufreq/boost", "1\n")
        _w(self.root / "sys/devices/system/cpu/intel_pstate/no_turbo", "0\n")
        p0 = self.root / "sys/devices/system/cpu/cpufreq/policy0"
        _w(p0 / "energy_performance_preference", "balance_performance\n")
        _w(p0 / "scaling_governor", "powersave\n")
        _w(p0 / "cpuinfo_max_freq", "4500000\n")
        _w(p0 / "cpuinfo_min_freq", "800000\n")
        _w(p0 / "base_frequency", "4000000\n")
        _w(p0 / "scaling_max_freq", "4500000\n")

        _w(self.root / "proc/sys/vm/dirty_writeback_centisecs", "500\n")
        _w(self.root / "proc/sys/vm/laptop_mode", "0\n")
        _w(self.root / "proc/sys/vm/dirty_expire_centisecs", "3000\n")
        _w(self.root / "proc/sys/kernel/nmi_watchdog", "1\n")
        _w(self.root / "sys/module/snd_hda_intel/parameters/power_save", "0\n")
        _w(self.root / "sys/module/snd_hda_intel/parameters/power_save_controller", "N\n")
        _w(self.root / "sys/class/drm/card0/device/power_dpm_force_performance_level", "auto\n")
        _w(self.root / "sys/firmware/acpi/platform_profile", "balanced\n")

        # PCI topology mirroring desktop RTX 4080 + dual NVMe + bridges + safe leaf
        pci = self.root / "sys/bus/pci/devices"
        # Root bridge with child
        _w(pci / "0000:00:03.1/class", "0x060400\n")
        _w(pci / "0000:00:03.1/power/control", "on\n")
        _w(pci / "0000:00:03.1/0000:0b:00.0/vendor", "0x10de\n")
        # NVIDIA GPU
        _w(pci / "0000:0b:00.0/class", "0x030000\n")
        _w(pci / "0000:0b:00.0/power/control", "on\n")
        # Dual NVMe SSDs
        _w(pci / "0000:01:00.0/class", "0x010802\n")
        _w(pci / "0000:01:00.0/power/control", "on\n")
        _w(pci / "0000:08:00.0/class", "0x010802\n")
        _w(pci / "0000:08:00.0/power/control", "on\n")
        # USB xHCI controller
        _w(pci / "0000:00:14.0/class", "0x0c0330\n")
        _w(pci / "0000:00:14.0/power/control", "on\n")
        # Device with d3cold_allowed=0
        _w(pci / "0000:05:00.0/class", "0x020000\n")
        _w(pci / "0000:05:00.0/d3cold_allowed", "0\n")
        _w(pci / "0000:05:00.0/power/control", "on\n")
        # Bridge lacking standard 0x0604 class? Edge check: any device owning child 0000:*
        _w(pci / "0000:00:07.1/class", "0x068000\n")
        _w(pci / "0000:00:07.1/power/control", "on\n")
        _w(pci / "0000:00:07.1/0000:0c:00.0/vendor", "0x1022\n")
        # Safe leaf PCI device (card reader)
        _w(pci / "0000:09:00.0/class", "0x080501\n")
        _w(pci / "0000:09:00.0/d3cold_allowed", "1\n")
        _w(pci / "0000:09:00.0/power/control", "on\n")

        # USB topology: root hub + composite HID keyboard/mouse + plain USB mass storage
        usb = self.root / "sys/bus/usb/devices"
        _w(usb / "usb1/power/control", "on\n")
        _w(usb / "usb1/autosuspend_delay_ms", "0\n")
        # Composite HID device where bInterfaceClass lives in child interface 1-2:1.0
        _w(usb / "1-2/product", "USB Generic Composite\n")
        _w(usb / "1-2/idVendor", "9999\n")
        _w(usb / "1-2/power/control", "on\n")
        _w(usb / "1-2/autosuspend_delay_ms", "2000\n")
        _w(usb / "1-2/power/wakeup", "disabled\n")
        _w(usb / "1-2/1-2:1.0/bInterfaceClass", "03\n")
        # Plain non-HID mass storage device
        _w(usb / "1-3/product", "Flash Drive\n")
        _w(usb / "1-3/idVendor", "0781\n")
        _w(usb / "1-3/power/control", "on\n")
        _w(usb / "1-3/1-3:1.0/bInterfaceClass", "08\n")

        _w(
            self.driftwm_cfg,
            '[general]\nfoo = 1\n\n[background]\ntype = "shader"\n\n[[window_rules]]\ntype = "default"\n',
        )

        self.ps_dir.mkdir(parents=True, exist_ok=True)
        self.lid_dir.mkdir(parents=True, exist_ok=True)

        if mode == "desktop":
            _w(self.chassis_file, "3\n")
            # Peripheral wireless mouse battery (must NOT make desktop count as laptop!)
            _w(self.ps_dir / "hidpp_battery_0/type", "Battery\n")
            _w(self.ps_dir / "hidpp_battery_0/scope", "Device\n")
            _w(self.ps_dir / "hidpp_battery_0/capacity", "85\n")
        elif mode == "laptop":
            _w(self.chassis_file, "10\n")
            _w(self.lid_dir / "LID0/state", "state: open\n")
            bat = self.ps_dir / "BAT0"
            _w(bat / "type", "Battery\n")
            _w(bat / "scope", "System\n")
            _w(bat / "charge_control_end_threshold", "100\n")
            _w(bat / "charge_control_start_threshold", "95\n")
            _w(
                bat / "uevent",
                "POWER_SUPPLY_STATUS=Discharging\n"
                "POWER_SUPPLY_CAPACITY=77\n"
                "POWER_SUPPLY_ENERGY_NOW=35000000\n"
                "POWER_SUPPLY_ENERGY_FULL=45000000\n"
                "POWER_SUPPLY_ENERGY_FULL_DESIGN=50000000\n"
                "POWER_SUPPLY_POWER_NOW=9000000\n"
                "POWER_SUPPLY_CYCLE_COUNT=42\n",
            )
            _w(self.root / "sys/class/backlight/intel_backlight/actual_brightness", "500\n")
            _w(self.root / "sys/class/backlight/intel_backlight/max_brightness", "1000\n")

    def env(self) -> dict:
        e = dict(os.environ)
        e["SERP_SYS_ROOT"] = str(self.root)
        e["SERP_SYS_POWER_SUPPLY"] = str(self.ps_dir)
        e["SERP_SYS_CHASSIS"] = str(self.chassis_file)
        e["SERP_PROC_LID"] = str(self.lid_dir)
        e["SERP_SYS_LID"] = str(self.lid_dir)
        e["SERP_POWER_OPTS"] = str(self.opts_file)
        e["SERP_POWER_STATE_DIR"] = str(self.state_dir)
        e["SERP_DRIFTWM_CONFIG"] = str(self.driftwm_cfg)
        e["SERP_APPLY_PROFILE_HELPER"] = str(HELPER_SH)
        e["SERP_POWER_USE_SUDO"] = "0"
        return e


class TestPowerProfileSafety(unittest.TestCase):
    def test_desktop_ignores_device_battery_and_blocks_aggressive_tweaks(self):
        with tempfile.TemporaryDirectory() as td:
            hw = FakeHardwareEnv(Path(td), mode="desktop")
            # Simulate active power-saver + stale aggressive config from older version
            _w(hw.root / "sys/firmware/acpi/platform_profile", "low-power\n")
            _w(
                hw.opts_file,
                json.dumps(
                    {
                        "bus_device_pm": True,
                        "storage_kernel_pm": True,
                        "audio_powersave": True,
                        "cpu_freq_mode": "manual",
                        "cpu_max_freq": 2400000,
                    }
                ),
            )

            # Query JSON as GUI does
            jproc = subprocess.run([str(BATTERY_BIN), "json"], capture_output=True, text=True, env=hw.env(), check=True)
            data = json.loads(jproc.stdout)
            self.assertEqual("desktop", data["hardware_profile"])
            self.assertFalse(data["has_battery"])
            self.assertEqual([], data["optimizations"])
            self.assertFalse(data["display_refresh"]["supported"])

            # Simulate serpantinumd login hook + shell hook + manual set-opt
            subprocess.run([str(BATTERY_BIN), "apply-opts"], capture_output=True, text=True, env=hw.env(), check=True)
            subprocess.run([str(BATTERY_BIN), "set-opt", "bus_device_pm", "true"], capture_output=True, text=True, env=hw.env(), check=True)
            subprocess.run([str(BATTERY_BIN), "profile", "power-saver"], capture_output=True, text=True, env=hw.env(), check=True)

            # None of the dangerous nodes on desktop may ever be touched
            self.assertEqual("[default] performance powersave powersupersave", _r(hw.root / "sys/module/pcie_aspm/parameters/policy"))
            for dev in ("0000:00:03.1", "0000:0b:00.0", "0000:01:00.0", "0000:08:00.0", "0000:00:14.0", "0000:09:00.0"):
                self.assertEqual("on", _r(hw.root / f"sys/bus/pci/devices/{dev}/power/control"), f"PCI {dev} modified on desktop!")
            for udev in ("usb1", "1-2", "1-3"):
                self.assertEqual("on", _r(hw.root / f"sys/bus/usb/devices/{udev}/power/control"), f"USB {udev} modified on desktop!")
            self.assertEqual("500", _r(hw.root / "proc/sys/vm/dirty_writeback_centisecs"))
            self.assertEqual("0", _r(hw.root / "proc/sys/vm/laptop_mode"))
            self.assertEqual("1", _r(hw.root / "proc/sys/kernel/nmi_watchdog"))
            self.assertEqual("0", _r(hw.root / "sys/module/snd_hda_intel/parameters/power_save"))
            # DriftWM shader on desktop stays untouched
            self.assertIn('[background]\ntype = "shader"', hw.driftwm_cfg.read_text(encoding="utf-8"))
            # Safe CPU profile tuning still works on desktop
            self.assertEqual("power", _r(hw.root / "sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference"))
            self.assertEqual("0", _r(hw.root / "sys/devices/system/cpu/cpufreq/boost"))
            self.assertEqual("2400000", _r(hw.root / "sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq"))

    def test_laptop_defaults_safe_and_explicit_opt_respects_pci_usb_allowlists(self):
        with tempfile.TemporaryDirectory() as td:
            hw = FakeHardwareEnv(Path(td), mode="laptop")
            _w(hw.root / "sys/firmware/acpi/platform_profile", "low-power\n")

            # Check safe defaults: aggressive toggles start disabled even on laptops
            oproc = subprocess.run([str(BATTERY_BIN), "opts"], capture_output=True, text=True, env=hw.env(), check=True)
            opts = {o["id"]: o["enabled"] for o in json.loads(oproc.stdout)}
            self.assertFalse(opts["bus_device_pm"])
            self.assertFalse(opts["storage_kernel_pm"])
            self.assertTrue(opts["audio_powersave"])

            # Apply defaults: ASPM / PCI / USB / VM / watchdog stay untouched!
            subprocess.run([str(BATTERY_BIN), "apply-opts"], capture_output=True, text=True, env=hw.env(), check=True)
            self.assertEqual("[default] performance powersave powersupersave", _r(hw.root / "sys/module/pcie_aspm/parameters/policy"))
            self.assertEqual("on", _r(hw.root / "sys/bus/pci/devices/0000:09:00.0/power/control"))
            self.assertEqual("1", _r(hw.root / "proc/sys/kernel/nmi_watchdog"))
            # Audio codec (default True on laptop) does activate
            self.assertEqual("1", _r(hw.root / "sys/module/snd_hda_intel/parameters/power_save"))

            # Explicitly enable bus_device_pm: safe leaf PCI & non-HID USB go auto, unsafe PCI & HID USB stay 'on'
            subprocess.run([str(BATTERY_BIN), "set-opt", "bus_device_pm", "true"], capture_output=True, text=True, env=hw.env(), check=True)
            self.assertEqual("powersupersave", _r(hw.root / "sys/module/pcie_aspm/parameters/policy"))
            for unsafe_dev in ("0000:00:03.1", "0000:0b:00.0", "0000:01:00.0", "0000:08:00.0", "0000:00:14.0", "0000:05:00.0", "0000:00:07.1"):
                self.assertEqual("on", _r(hw.root / f"sys/bus/pci/devices/{unsafe_dev}/power/control"), f"Unsafe PCI {unsafe_dev} became auto!")
            self.assertEqual("auto", _r(hw.root / "sys/bus/pci/devices/0000:09:00.0/power/control"))

            # Composite USB HID child class 03 and root hub stay protected
            self.assertEqual("on", _r(hw.root / "sys/bus/usb/devices/usb1/power/control"))
            self.assertEqual("on", _r(hw.root / "sys/bus/usb/devices/1-2/power/control"))
            self.assertEqual("-1", _r(hw.root / "sys/bus/usb/devices/1-2/autosuspend_delay_ms"))
            self.assertEqual("enabled", _r(hw.root / "sys/bus/usb/devices/1-2/power/wakeup"))
            # Plain mass storage USB goes auto
            self.assertEqual("auto", _r(hw.root / "sys/bus/usb/devices/1-3/power/control"))

    def test_laptop_state_snapshot_restore_and_driftwm_bg(self):
        with tempfile.TemporaryDirectory() as td:
            hw = FakeHardwareEnv(Path(td), mode="laptop")
            _w(hw.root / "sys/module/pcie_aspm/parameters/policy", "default [performance] powersave powersupersave\n")
            _w(hw.opts_file, json.dumps({"bus_device_pm": True, "storage_kernel_pm": True}))

            subprocess.run([str(BATTERY_BIN), "profile", "power-saver"], capture_output=True, text=True, env=hw.env(), check=True)
            self.assertEqual("powersupersave", _r(hw.root / "sys/module/pcie_aspm/parameters/policy"))
            self.assertEqual("0", _r(hw.root / "proc/sys/kernel/nmi_watchdog"))
            dw_txt = hw.driftwm_cfg.read_text(encoding="utf-8")
            self.assertIn('[background]\ntype = "default"', dw_txt)
            self.assertIn('[[window_rules]]\ntype = "default"', dw_txt)

            # Switch to balanced -> restores baseline performance ASPM + shader + NMI watchdog
            subprocess.run([str(BATTERY_BIN), "profile", "balanced"], capture_output=True, text=True, env=hw.env(), check=True)
            self.assertEqual("performance", _r(hw.root / "sys/module/pcie_aspm/parameters/policy"))
            self.assertEqual("1", _r(hw.root / "proc/sys/kernel/nmi_watchdog"))
            self.assertIn('[background]\ntype = "shader"', hw.driftwm_cfg.read_text(encoding="utf-8"))

            # When DriftWM background is NOT shader (e.g. "default"), power-saver->balanced must NOT force "shader"
            _w(hw.driftwm_cfg, '[background]\ntype = "default"\n')
            subprocess.run([str(BATTERY_BIN), "profile", "power-saver"], capture_output=True, text=True, env=hw.env(), check=True)
            subprocess.run([str(BATTERY_BIN), "profile", "balanced"], capture_output=True, text=True, env=hw.env(), check=True)
            self.assertIn('[background]\ntype = "default"', hw.driftwm_cfg.read_text(encoding="utf-8"))

    def test_dry_run_and_helper_security_validation(self):
        with tempfile.TemporaryDirectory() as td:
            hw = FakeHardwareEnv(Path(td), mode="laptop")
            _w(hw.opts_file, json.dumps({"bus_device_pm": True, "storage_kernel_pm": True}))

            res = subprocess.run([str(BATTERY_BIN), "--dry-run", "profile", "power-saver"], capture_output=True, text=True, env=hw.env())
            self.assertEqual(0, res.returncode, res.stderr)
            self.assertIn("DRY-RUN", res.stderr)
            self.assertEqual("[default] performance powersave powersupersave", _r(hw.root / "sys/module/pcie_aspm/parameters/policy"))
            self.assertEqual("1", _r(hw.root / "proc/sys/kernel/nmi_watchdog"))

            # Helper validation checks
            bad_vm = subprocess.run([str(HELPER_SH), "--helper", "vm-pm", "bad", "0", "3000", "1"], capture_output=True, text=True, env=hw.env())
            self.assertNotEqual(0, bad_vm.returncode)

            bad_bat = subprocess.run([str(HELPER_SH), "--helper", "bat-threshold", "/etc/passwd", "80"], capture_output=True, text=True, env=hw.env())
            self.assertNotEqual(0, bad_bat.returncode)

            # Desktop helper blocks non-default ASPM directly
            d_hw = FakeHardwareEnv(Path(td) / "desk", mode="desktop")
            res_desk = subprocess.run([str(HELPER_SH), "--helper", "aspm", "powersupersave"], capture_output=True, text=True, env=d_hw.env())
            self.assertEqual(0, res_desk.returncode)
            self.assertEqual("[default] performance powersave powersupersave", _r(d_hw.root / "sys/module/pcie_aspm/parameters/policy"))

    def test_battery_threshold_via_helper_and_desktop_blocked(self):
        with tempfile.TemporaryDirectory() as td:
            l_hw = FakeHardwareEnv(Path(td) / "lap", mode="laptop")
            res = subprocess.run([str(BATTERY_BIN), "limit", "80"], capture_output=True, text=True, env=l_hw.env())
            self.assertEqual(0, res.returncode)
            self.assertEqual("80", _r(l_hw.ps_dir / "BAT0/charge_control_end_threshold"))
            self.assertEqual("75", _r(l_hw.ps_dir / "BAT0/charge_control_start_threshold"))

            d_hw = FakeHardwareEnv(Path(td) / "desk", mode="desktop")
            res_d = subprocess.run([str(BATTERY_BIN), "limit", "80"], capture_output=True, text=True, env=d_hw.env())
            self.assertIn("не поддерживается", res_d.stdout)

    def test_battery_threshold_handles_sysfs_symlink_and_partial_failure(self):
        with tempfile.TemporaryDirectory() as td:
            hw = FakeHardwareEnv(Path(td) / "sym", mode="laptop")
            real_bat = hw.root / "sys/devices/LNXSYSTM:00/power_supply/BAT0"
            real_bat.mkdir(parents=True, exist_ok=True)
            bat_link = hw.ps_dir / "BAT0"
            for f in bat_link.iterdir():
                (real_bat / f.name).write_text(f.read_text(encoding="utf-8"), encoding="utf-8")
            import shutil as _shutil
            _shutil.rmtree(bat_link)
            bat_link.symlink_to(real_bat)

            # Force helper path cleanly using SERP_APPLY_PROFILE_HELPER directly on symlinked sysfs path
            res = subprocess.run(
                [str(HELPER_SH), "--helper", "bat-threshold", str(bat_link / "charge_control_end_threshold"), "80"],
                capture_output=True,
                text=True,
                env=hw.env(),
            )
            self.assertEqual(0, res.returncode, res.stderr)
            self.assertEqual("80", _r(real_bat / "charge_control_end_threshold"))

            # If end threshold is read-only and helper unavailable, partial write to start must NOT succeed cleanly
            (real_bat / "charge_control_end_threshold").chmod(0o444)
            env_no_helper = hw.env()
            env_no_helper["SERP_APPLY_PROFILE_HELPER"] = "/nonexistent/helper"
            try:
                res_fail = subprocess.run(
                    [str(BATTERY_BIN), "limit", "85"],
                    capture_output=True,
                    text=True,
                    env=env_no_helper,
                )
            finally:
                (real_bat / "charge_control_end_threshold").chmod(0o644)
            self.assertNotEqual(0, res_fail.returncode)
            self.assertNotIn("✔", res_fail.stdout)

    def test_sudoers_and_deploy_least_privilege(self):
        sudoers_txt = SUDOERS_FILE.read_text(encoding="utf-8")
        active_lines = [l.strip() for l in sudoers_txt.splitlines() if l.strip() and not l.strip().startswith("#")]
        self.assertEqual(["%wheel ALL=(ALL) NOPASSWD: /usr/local/bin/apply-power-profile.sh"], active_lines)

        deploy_txt = DEPLOY_SH.read_text(encoding="utf-8")
        self.assertNotIn("/usr/bin/tee", deploy_txt.split("99-serpantinum-power")[0].splitlines()[-1])
        self.assertNotIn("NOPASSWD: /usr/local/bin/apply-power-profile.sh, /usr/bin/sysctl", deploy_txt)


if __name__ == "__main__":
    unittest.main()
