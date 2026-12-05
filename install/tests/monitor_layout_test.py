#!/usr/bin/env python3
"""Tests for cross-WM monitor detection, compositor disambiguation, and 2D layout persistence."""

import importlib.util
import os
import sys
import unittest
from pathlib import Path
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parents[2]
SYS_SCRIPTS = REPO_ROOT / "src" / "scripts" / "system"


def _load_module(name: str, path: Path):
    if str(SYS_SCRIPTS) not in sys.path:
        sys.path.insert(0, str(SYS_SCRIPTS))
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Failed to load {path}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


monitors_detector = _load_module("monitors_detector", SYS_SCRIPTS / "monitors_detector.py")
monitor_manager = _load_module("monitor_manager", SYS_SCRIPTS / "monitor_manager.py")


class TestMonitorsDetector(unittest.TestCase):
    def test_builders_preserve_positions_scales_and_rotations(self):
        hypr = monitors_detector._build_from_hyprland([
            {
                "name": "DP-1",
                "width": 3840,
                "height": 2160,
                "refreshRate": 144.0,
                "scale": 1.5,
                "x": 0,
                "y": 0,
                "transform": 0,
                "disabled": False,
                "availableModes": ["3840x2160@144.00Hz", "2560x1440@60.00Hz"],
            },
            {
                "name": "HDMI-A-1",
                "width": 1920,
                "height": 1080,
                "refreshRate": 60.0,
                "scale": 1.0,
                "x": 2560,
                "y": 180,
                "transform": 1,
                "disabled": False,
                "availableModes": ["1920x1080@60.00Hz"],
            },
        ])
        self.assertEqual(hypr[0]["x"], 0)
        self.assertEqual(hypr[0]["scale"], 1.5)
        self.assertEqual(hypr[1]["x"], 2560)
        self.assertEqual(hypr[1]["y"], 180)
        self.assertEqual(hypr[1]["transform"], "90")

        with mock.patch.object(monitors_detector, "_saved_monitor_prefs", return_value={"VDISP-1": {"resolution": "1280x720", "framerate": "60", "scale": 1.0, "x": 320, "y": 1080}}):
            h_dis = monitors_detector._build_from_hyprland([
                {
                    "name": "VDISP-1",
                    "width": 1920,
                    "height": 1080,
                    "refreshRate": 60.0,
                    "scale": 2.0,
                    "x": 0,
                    "y": 0,
                    "transform": 0,
                    "disabled": True,
                    "availableModes": ["1920x1080@60.00Hz"],
                }
            ])
        self.assertFalse(h_dis[0]["active"])
        self.assertEqual(h_dis[0]["dimensions"], "1280x720")
        self.assertEqual(h_dis[0]["x"], 320)
        self.assertEqual(h_dis[0]["y"], 1080)

        niri = monitors_detector._build_from_niri({
            "eDP-1": {
                "modes": [{"width": 1920, "height": 1080, "refresh_rate": 60008, "is_preferred": True}],
                "current_mode": 0,
                "logical": {"x": 120, "y": 40, "scale": 1.25, "transform": "Normal"},
            }
        })
        self.assertEqual(niri[0]["x"], 120)
        self.assertEqual(niri[0]["y"], 40)
        self.assertEqual(niri[0]["scale"], 1.25)

        sway = monitors_detector._build_from_sway([
            {
                "name": "HEADLESS-1",
                "active": True,
                "scale": 1.0,
                "transform": "270",
                "rect": {"x": 320, "y": 1080, "width": 720, "height": 1280},
                "current_mode": {"width": 1280, "height": 720, "refresh": 60000},
                "modes": [{"width": 1280, "height": 720, "refresh": 60000}],
            }
        ], {})
        self.assertEqual(sway[0]["x"], 320)
        self.assertEqual(sway[0]["y"], 1080)
        self.assertEqual(sway[0]["transform"], "270")

    def test_umbriel_detect_retains_virtual_outputs_over_partial_wlr_randr(self):
        umb_payload = [
            {
                "name": "eDP-1",
                "enabled": True,
                "scale": 1.0,
                "position": {"x": 0, "y": 0},
                "transform": "normal",
                "modes": [{"width": 1920, "height": 1080, "refresh_mhz": 60008, "current": True}],
            },
            {
                "name": "VDISP-1",
                "enabled": True,
                "scale": 1.0,
                "position": {"x": 320, "y": 1080},
                "transform": "normal",
                "modes": [{"width": 1280, "height": 720, "refresh_mhz": 60000, "current": True}],
            },
        ]
        wlr_payload = [
            {
                "name": "eDP-1",
                "enabled": True,
                "scale": 1.0,
                "position": {"x": 0, "y": 0},
                "transform": "normal",
                "modes": [{"width": 1920, "height": 1080, "refresh": 60.0, "current": True}],
            }
        ]
        env = {"UMBRIEL_SOCKET": "/run/user/1000/umbriel-wayland-0.sock"}
        with mock.patch.object(monitors_detector, "get_drm_modes", return_value={}), \
             mock.patch.object(monitors_detector, "get_wlr_randr", return_value=wlr_payload), \
             mock.patch.object(monitors_detector, "get_umbriel_outputs", return_value=umb_payload):
            result = monitors_detector.detect_monitors(env)
        self.assertEqual([m["name"] for m in result], ["eDP-1", "VDISP-1"])
        self.assertEqual(result[1]["x"], 320)
        self.assertEqual(result[1]["y"], 1080)

    def test_stale_niri_socket_ignored_when_driftwm_running(self):
        fake_env = {
            "XDG_RUNTIME_DIR": "/tmp/nonexistent-runtime-check",
            "NIRI_SOCKET": "/tmp/stale-niri.sock",
            "UMBRIEL_SOCKET": "/tmp/stale-umbriel.sock",
        }
        with mock.patch.object(monitors_detector.os, "environ", fake_env), \
             mock.patch.object(monitors_detector, "get_running_compositors", return_value={"driftwm"}):
            cleaned = monitors_detector.get_wayland_env()
        self.assertNotIn("NIRI_SOCKET", cleaned)
        self.assertNotIn("UMBRIEL_SOCKET", cleaned)


    def test_disabled_output_recovery_across_niri_sway_umbriel(self):
        saved = {"HDMI-A-1": {"x": 1920, "y": 120, "scale": 1.25, "resolution": "1280x720"}}
        with mock.patch.object(monitors_detector, "_saved_monitor_prefs", return_value=saved):
            niri = monitors_detector._build_from_niri({
                "eDP-1": {
                    "modes": [{"width": 1920, "height": 1080, "refresh_rate": 60000, "is_preferred": True}],
                    "current_mode": 0,
                    "logical": {"x": 0, "y": 0, "scale": 1.0, "transform": "Normal"},
                },
                "HDMI-A-1": {
                    "modes": [{"width": 1280, "height": 720, "refresh_rate": 60000, "is_preferred": True}],
                    "current_mode": 0,
                    "logical": None,
                },
            })
        self.assertFalse(niri[1]["active"])
        self.assertEqual(niri[1]["x"], 1920)
        self.assertEqual(niri[1]["y"], 120)

        with mock.patch.object(monitors_detector, "_saved_monitor_prefs", return_value=saved):
            sway = monitors_detector._build_from_sway([
                {
                    "name": "HDMI-A-1",
                    "active": False,
                    "scale": 1.0,
                    "rect": {"x": 0, "y": 0},
                    "current_mode": None,
                    "modes": [],
                }
            ], {})
        self.assertFalse(sway[0]["active"])
        self.assertEqual(sway[0]["dimensions"], "1280x720")
        self.assertEqual(sway[0]["x"], 1920)

        with mock.patch.object(monitors_detector, "_saved_monitor_prefs", return_value=saved), \
             mock.patch.object(monitors_detector, "_umbriel_disabled_outputs", return_value={"VDISP-1": {"enabled": False, "mode": "1280x720@60", "scale": 1.0, "x": 320, "y": 1080}}):
            umb = monitors_detector._build_from_umbriel([
                {
                    "name": "eDP-1",
                    "enabled": True,
                    "scale": 1.0,
                    "position": {"x": 0, "y": 0},
                    "modes": [{"width": 1920, "height": 1080, "refresh_mhz": 60000, "current": True}],
                }
            ], {})
        self.assertEqual([m["name"] for m in umb], ["eDP-1", "VDISP-1"])
        self.assertFalse(umb[1]["active"])
        self.assertEqual(umb[1]["x"], 320)
        self.assertEqual(umb[1]["y"], 1080)

    def test_sort_monitors_natural_alphabetical_order(self):
        raw = [
            {"name": "HDMI-A-10"},
            {"name": "DP-10"},
            {"name": "VGA-1"},
            {"name": "eDP-1"},
            {"name": "DP-2"},
            {"name": "HDMI-A-2"},
            {"name": "DP-1"},
            {"name": "HDMI-A-1"},
            {"name": "DP-01"},
            {"name": "DVI-D-1"},
        ]
        ordered = [m["name"] for m in monitors_detector.sort_monitors(raw)]
        self.assertEqual(
            ordered,
            ["DP-01", "DP-1", "DP-2", "DP-10", "DVI-D-1", "eDP-1", "HDMI-A-1", "HDMI-A-2", "HDMI-A-10", "VGA-1"],
        )

    def test_detect_monitors_sorts_across_compositors_and_drm_fallback(self):
        hypr_payload = [
            {"name": "HDMI-A-1", "width": 1920, "height": 1080, "refreshRate": 60.0, "scale": 1.0, "x": 2560, "y": 0, "transform": 0, "disabled": False, "availableModes": []},
            {"name": "DP-2", "width": 1920, "height": 1080, "refreshRate": 60.0, "scale": 1.0, "x": 1920, "y": 0, "transform": 0, "disabled": False, "availableModes": []},
            {"name": "DP-10", "width": 1920, "height": 1080, "refreshRate": 60.0, "scale": 1.0, "x": 4480, "y": 0, "transform": 0, "disabled": False, "availableModes": []},
            {"name": "DP-1", "width": 2560, "height": 1440, "refreshRate": 144.0, "scale": 1.0, "x": 0, "y": 0, "transform": 0, "disabled": False, "availableModes": []},
        ]
        with mock.patch.object(monitors_detector, "get_drm_modes", return_value={}), \
             mock.patch.object(monitors_detector, "get_hyprland_monitors", return_value=hypr_payload), \
             mock.patch.object(monitors_detector, "_saved_monitor_prefs", return_value={}):
            hypr_res = monitors_detector.detect_monitors({"HYPRLAND_INSTANCE_SIGNATURE": "sig"})
        self.assertEqual([m["name"] for m in hypr_res], ["DP-1", "DP-2", "DP-10", "HDMI-A-1"])

        niri_payload = {
            "HDMI-A-1": {"modes": [{"width": 1920, "height": 1080, "refresh_rate": 60000, "is_preferred": True}], "current_mode": 0, "logical": {"x": 1920, "y": 0, "scale": 1.0, "transform": "Normal"}},
            "DP-2": {"modes": [{"width": 1920, "height": 1080, "refresh_rate": 60000, "is_preferred": True}], "current_mode": 0, "logical": {"x": 3840, "y": 0, "scale": 1.0, "transform": "Normal"}},
            "DP-1": {"modes": [{"width": 1920, "height": 1080, "refresh_rate": 60000, "is_preferred": True}], "current_mode": 0, "logical": {"x": 0, "y": 0, "scale": 1.0, "transform": "Normal"}},
        }
        with mock.patch.object(monitors_detector, "get_drm_modes", return_value={}), \
             mock.patch.object(monitors_detector, "get_niri_outputs", return_value=niri_payload), \
             mock.patch.object(monitors_detector, "_saved_monitor_prefs", return_value={}):
            niri_res = monitors_detector.detect_monitors({"NIRI_SOCKET": "/tmp/niri.sock"})
        self.assertEqual([m["name"] for m in niri_res], ["DP-1", "DP-2", "HDMI-A-1"])

        drm_modes = {
            "HDMI-A-1": ["1920x1080"],
            "DP-2": ["1920x1080"],
            "DP-1": ["2560x1440"],
        }
        with mock.patch.object(monitors_detector, "get_drm_modes", return_value=drm_modes), \
             mock.patch.object(monitors_detector, "get_wlr_randr", return_value=None), \
             mock.patch.object(monitors_detector, "get_umbriel_outputs", return_value=None), \
             mock.patch.object(monitors_detector, "get_niri_outputs", return_value=None), \
             mock.patch.object(monitors_detector, "get_hyprland_monitors", return_value=None), \
             mock.patch.object(monitors_detector, "_saved_monitor_prefs", return_value={}), \
             mock.patch.object(monitors_detector.subprocess, "run", side_effect=OSError("no driftwm")):
            drm_res = monitors_detector.detect_monitors({})
        self.assertEqual([(m["name"], m["x"]) for m in drm_res], [("DP-1", 0), ("DP-2", 2560), ("HDMI-A-1", 4480)])

    def test_qml_monitor_lists_use_shared_compositor_sort(self):
        comp_text = (REPO_ROOT / "src/quickshell/singletons/system/Compositor.qml").read_text(encoding="utf-8")
        self.assertIn("function compareMonitorNames(", comp_text)
        self.assertIn("function sortMonitors(", comp_text)
        for rel in (
            "src/quickshell/guide/display/DisplayMainState.qml",
            "src/quickshell/guide/display/DisplayWidgetsState.qml",
            "src/quickshell/reusables/inputs/MonitorSelector.qml",
            "src/quickshell/guide/bar/modules/BarModulesSettings.qml",
        ):
            content = (REPO_ROOT / rel).read_text(encoding="utf-8")
            self.assertIn("Compositor.sortMonitors(", content, f"Missing Compositor.sortMonitors in {rel}")


class TestMonitorManager(unittest.TestCase):
    def test_detect_compositor_prefers_running_compositor_over_stale_sockets(self):
        stale_env = {
            "NIRI_SOCKET": "/run/user/1000/niri.wayland-1.sock",
            "UMBRIEL_SOCKET": "/run/user/1000/umbriel-wayland-0.sock",
        }
        with mock.patch.object(monitor_manager, "_running_compositors", return_value={"driftwm"}):
            self.assertEqual(monitor_manager.detect_compositor(stale_env), "driftwm")
        with mock.patch.object(monitor_manager, "_running_compositors", return_value={"umbriel"}):
            self.assertEqual(monitor_manager.detect_compositor(stale_env), "umbriel")
        with mock.patch.object(monitor_manager, "_running_compositors", return_value={"hyprland"}):
            self.assertEqual(monitor_manager.detect_compositor(stale_env), "hyprland")
        with mock.patch.object(monitor_manager, "_running_compositors", return_value=set()):
            self.assertEqual(monitor_manager.detect_compositor({"SWAYSOCK": "/tmp/s.sock"}), "sway")

    def test_config_persistence_all_six_compositors(self):
        # Hyprland Lua
        hypr_out = monitor_manager._upsert_hypr_block("", "DP-1", "2560x1440@144", "1920x0", 1.25, disabled=True)
        self.assertIn('output = "DP-1"', hypr_out)
        self.assertIn('position = "1920x0"', hypr_out)
        self.assertIn('disabled = true', hypr_out)
        self.assertEqual(monitor_manager._hypr_existing_fields(hypr_out, "DP-1"), ("2560x1440@144", "1920x0", 1.25, True))

        # Sway
        sway_out = monitor_manager._persist_sway_text("", "HEADLESS-1", "1280x720@60Hz", 1.0, (320, 1080), disabled=True)
        self.assertIn("position 320 1080", sway_out)
        self.assertIn("disable\n", sway_out)
        self.assertEqual(monitor_manager._sway_existing_fields(sway_out, "HEADLESS-1"), ((320, 1080), True))

        # Niri KDL
        niri_out = monitor_manager._persist_niri_text("", "eDP-1", "1920x1080@60", 1.25, (120, 40), disabled=True)
        self.assertIn("position x=120 y=40", niri_out)
        self.assertIn("    off\n", niri_out)
        self.assertEqual(monitor_manager._niri_existing_fields(niri_out, "eDP-1"), ((120, 40), True))

        # Mango
        mango_out = monitor_manager._persist_mango_text("", "eDP-1", "1920x1080", "60", 1.0, (120, 40), disabled=True)
        self.assertIn("monitor_rule=name:eDP-1,width:1920,height:1080,refresh:60,scale:1,x:120,y:40,disable:1", mango_out)
        self.assertEqual(monitor_manager._mango_existing_fields(mango_out, "eDP-1"), ((120, 40), True))

        # DriftWM TOML
        drift_src = '[env]\nQT_QPA_PLATFORM = "wayland"\n\n[keybindings]\n"mod+q" = "close"\n'
        drift_out = monitor_manager._persist_driftwm_entry(drift_src, "eDP-1", "1920x1080@60", 1.0, "[120, 40]")
        self.assertIn("[[outputs]]", drift_out)
        self.assertIn("position = [120, 40]", drift_out)
        self.assertLess(drift_out.index("[[outputs]]"), drift_out.index("[keybindings]"))

        # Umbriel TOML
        umb_out = monitor_manager._persist_umbriel_text("", "VDISP-1", "1280x720@60", 1.0, (320, 1080), enabled=False)
        self.assertIn('[output."VDISP-1"]', umb_out)
        self.assertIn("enabled = false", umb_out)
        self.assertIn("position = [320, 1080]", umb_out)
        umb_re = monitor_manager._persist_umbriel_text(umb_out, "VDISP-1", "", 1.25, None)
        self.assertIn("enabled = false", umb_re)
        self.assertIn('mode = "1280x720@60"', umb_re)
        self.assertIn("position = [320, 1080]", umb_re)

    def test_driftwm_ipc_fallback_uses_saved_scale_not_canvas_zoom(self):
        import json
        from types import SimpleNamespace

        drift_state_json = json.dumps({
            "Ok": {
                "State": {
                    "outputs": [
                        {"name": "DP-1", "size": [2560, 1440], "zoom": 0.5, "active": True},
                        {"name": "DP-2", "size": [1920, 1080], "zoom": 0.75, "active": False},
                    ]
                }
            }
        })
        fake_proc = SimpleNamespace(returncode=0, stdout=drift_state_json)
        with mock.patch.object(monitors_detector, "get_wayland_env", return_value={}), \
             mock.patch.object(monitors_detector, "get_drm_modes", return_value={}), \
             mock.patch.object(monitors_detector, "get_wlr_randr", return_value=None), \
             mock.patch.object(monitors_detector, "get_umbriel_outputs", return_value=None), \
             mock.patch.object(monitors_detector, "get_niri_outputs", return_value=None), \
             mock.patch.object(monitors_detector, "get_hyprland_monitors", return_value=None), \
             mock.patch("subprocess.run", return_value=fake_proc), \
             mock.patch("os.path.exists", return_value=False):
            mons = monitors_detector.detect_monitors({})
        by_name = {m["name"]: m for m in mons}
        self.assertEqual(by_name["DP-1"]["scale"], 1.0)
        self.assertEqual(by_name["DP-2"]["scale"], 1.0)
        self.assertEqual(by_name["DP-2"]["x"], 2560)


class TestMonitorFailSafeRecovery(unittest.TestCase):
    def test_already_active_monitor_does_not_re_enable_disabled_sibling(self):
        mons = [
            {"name": "DP-1", "active": True, "dimensions": "2560x1440", "framerate": "144", "scale": 1.0, "x": 0, "y": 0, "resolutions": ["2560x1440"], "resolutionRates": {"2560x1440": ["144"]}},
            {"name": "HDMI-A-1", "active": False, "dimensions": "1920x1080", "framerate": "60", "scale": 1.0, "x": 2560, "y": 0, "resolutions": ["1920x1080"], "resolutionRates": {"1920x1080": ["60"]}},
        ]
        handler_mock = mock.MagicMock()
        with mock.patch.object(monitor_manager, "detect_monitors", return_value=mons), \
             mock.patch.object(monitor_manager, "get_connected_drm_connectors", return_value={"DP-1", "HDMI-A-1"}), \
             mock.patch.object(monitor_manager, "get_drm_modes", return_value={}), \
             mock.patch.object(monitor_manager, "update_serpantinum_settings_batch") as mock_cfg, \
             mock.patch.dict(monitor_manager._POWER_HANDLERS, {"hyprland": handler_mock}):
            res = monitor_manager.ensure_active_monitor({"HYPRLAND_INSTANCE_SIGNATURE": "sig"}, comp_override="hyprland")
            mock_cfg.assert_not_called()
            handler_mock.assert_not_called()
        self.assertFalse(res["recovered"])
        self.assertEqual(res["reason"], "already_active")

    def test_recovers_sole_disabled_connected_monitor_after_reboot_or_unplug(self):
        import json
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            settings_p = Path(tmp) / "settings.json"
            settings_p.write_text(json.dumps({
                "display": {
                    "monitors": {
                        "DP-1": {"powerEnabled": True, "x": 0, "y": 0, "resolution": "2560x1440", "framerate": "144", "scale": 1.0},
                        "HDMI-A-1": {"powerEnabled": False, "x": 2560, "y": 0, "resolution": "1920x1080", "framerate": "60", "scale": 1.25},
                        "DP-2": {"powerEnabled": False, "x": 4480, "y": 0, "resolution": "1920x1080", "framerate": "60", "scale": 1.0},
                    }
                }
            }), encoding="utf-8")
            # Scenario: DP-1 and DP-2 are unplugged, only disabled HDMI-A-1 remains connected
            mons = [
                {"name": "HDMI-A-1", "active": False, "dimensions": "1920x1080", "framerate": "60", "scale": 1.25, "x": 2560, "y": 0, "resolutions": ["1920x1080"], "resolutionRates": {"1920x1080": ["60"]}},
                {"name": "DP-2", "active": False, "dimensions": "1920x1080", "framerate": "60", "scale": 1.0, "x": 4480, "y": 0, "resolutions": ["1920x1080"], "resolutionRates": {"1920x1080": ["60"]}},
            ]
            for comp in ("hyprland", "sway", "niri", "mango", "driftwm", "umbriel"):
                handler_mock = mock.MagicMock()
                with mock.patch.dict(os.environ, {"QS_SETTINGS": str(settings_p)}), \
                     mock.patch.object(monitor_manager, "detect_monitors", return_value=mons), \
                     mock.patch.object(monitor_manager, "get_connected_drm_connectors", return_value={"HDMI-A-1"}), \
                     mock.patch.object(monitor_manager, "get_drm_modes", return_value={"HDMI-A-1": ["1920x1080"]}), \
                     mock.patch.dict(monitor_manager._POWER_HANDLERS, {comp: handler_mock}):
                    res = monitor_manager.ensure_active_monitor({}, comp_override=comp)
                self.assertTrue(res["recovered"])
                self.assertEqual(res["output"], "HDMI-A-1")
                self.assertEqual((res["x"], res["y"]), (0, 0))
                handler_mock.assert_called_once_with("HDMI-A-1", True, "1920x1080", "60", 1.25, (0, 0), {})
                updated = json.loads(settings_p.read_text(encoding="utf-8"))
                self.assertTrue(updated["display"]["monitors"]["HDMI-A-1"]["powerEnabled"])
                self.assertEqual(updated["display"]["monitors"]["HDMI-A-1"]["x"], 0)
                self.assertEqual(updated["display"]["monitors"]["HDMI-A-1"]["y"], 0)
                # Reset powerEnabled back to false for next compositor iteration
                updated["display"]["monitors"]["HDMI-A-1"]["powerEnabled"] = False
                settings_p.write_text(json.dumps(updated), encoding="utf-8")

    def test_prefers_internal_edp_panel_when_multiple_disabled_monitors_remain(self):
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            settings_p = Path(tmp) / "settings.json"
            mons = [
                {"name": "HDMI-A-1", "active": False, "dimensions": "1920x1080", "framerate": "60", "scale": 1.0, "x": 0, "y": 0, "resolutions": ["1920x1080"], "resolutionRates": {"1920x1080": ["60"]}},
                {"name": "eDP-1", "active": False, "dimensions": "2560x1600", "framerate": "165", "scale": 1.5, "x": 1920, "y": 0, "resolutions": ["2560x1600"], "resolutionRates": {"2560x1600": ["165", "60"]}},
            ]
            handler_mock = mock.MagicMock()
            with mock.patch.dict(os.environ, {"QS_SETTINGS": str(settings_p)}), \
                 mock.patch.object(monitor_manager, "detect_monitors", return_value=mons), \
                 mock.patch.object(monitor_manager, "get_connected_drm_connectors", return_value={"HDMI-A-1", "eDP-1"}), \
                 mock.patch.object(monitor_manager, "get_drm_modes", return_value={}), \
                 mock.patch.dict(monitor_manager._POWER_HANDLERS, {"niri": handler_mock}):
                res = monitor_manager.ensure_active_monitor({}, comp_override="niri")
            self.assertTrue(res["recovered"])
            self.assertEqual(res["output"], "eDP-1")
            self.assertEqual((res["x"], res["y"]), (0, 0))
            handler_mock.assert_called_once_with("eDP-1", True, "2560x1600", "165", 1.5, (0, 0), {})

    def test_recovers_from_drm_even_when_compositor_ipc_omits_disabled_outputs(self):
        import json
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            settings_p = Path(tmp) / "settings.json"
            settings_p.write_text(json.dumps({
                "display": {"monitors": {"HDMI-A-1": {"powerEnabled": False, "x": 1920, "y": 0, "scale": 1.0}}}
            }), encoding="utf-8")
            handler_mock = mock.MagicMock()
            with mock.patch.dict(os.environ, {"QS_SETTINGS": str(settings_p)}), \
                 mock.patch.object(monitor_manager, "detect_monitors", return_value=[]), \
                 mock.patch.object(monitor_manager, "get_connected_drm_connectors", return_value={"HDMI-A-1"}), \
                 mock.patch.object(monitor_manager, "get_drm_modes", return_value={"HDMI-A-1": ["1920x1080"]}), \
                 mock.patch.dict(monitor_manager._POWER_HANDLERS, {"mango": handler_mock}):
                res = monitor_manager.ensure_active_monitor({}, comp_override="mango")
            self.assertTrue(res["recovered"])
            self.assertEqual(res["output"], "HDMI-A-1")
            handler_mock.assert_called_once_with("HDMI-A-1", True, "1920x1080", None, 1.0, (0, 0), {})

    def test_no_connected_monitors_does_nothing(self):
        with mock.patch.object(monitor_manager, "detect_monitors", return_value=[]), \
             mock.patch.object(monitor_manager, "get_connected_drm_connectors", return_value=set()), \
             mock.patch.object(monitor_manager, "get_drm_modes", return_value={}), \
             mock.patch.object(monitor_manager, "update_serpantinum_settings_batch") as mock_cfg:
            res = monitor_manager.ensure_active_monitor({}, comp_override="sway")
        self.assertFalse(res["recovered"])
        self.assertEqual(res["reason"], "no_connected_monitors")
        mock_cfg.assert_not_called()

    def test_umbriel_all_disabled_ipc_empty_list_still_recovers(self):
        with mock.patch.object(monitors_detector, "get_drm_modes", return_value={"HDMI-A-1": ["1920x1080"]}), \
             mock.patch.object(monitors_detector, "get_wlr_randr", return_value=None), \
             mock.patch.object(monitors_detector, "get_umbriel_outputs", return_value=[]), \
             mock.patch.object(monitors_detector, "_saved_monitor_prefs", return_value={}), \
             mock.patch.object(monitors_detector, "_umbriel_disabled_outputs", return_value={"HDMI-A-1": {"enabled": False, "mode": "1920x1080@60", "scale": 1.0, "x": 1920, "y": 0}}):
            mons = monitors_detector.detect_monitors({"UMBRIEL_SOCKET": "/run/user/1000/umbriel.sock"})
        self.assertEqual(len(mons), 1)
        self.assertEqual(mons[0]["name"], "HDMI-A-1")
        self.assertFalse(mons[0]["active"])

    def test_recovery_reads_monitors_detector_modes_and_rates_map(self):
        candidate = {
            "name": "DP-1",
            "active": False,
            "dimensions": "1920x1080",
            "framerate": "120",
            "scale": 1.0,
            "x": 0,
            "y": 0,
            "modes": ["2560x1440", "1920x1080"],
            "resolutions_map": {"2560x1440": ["165", "144"], "1920x1080": ["120", "60"]},
        }
        saved = {"DP-1": {"resolution": "2560x1440", "framerate": "165", "scale": 1.0}}
        res, rate, sc, pos = monitor_manager._resolve_recovery_params(candidate, saved)
        self.assertEqual((res, rate, sc, pos), ("2560x1440", "165", 1.0, (0, 0)))

    def test_resolve_mode_clamps_unsupported_framerate_and_non_overlap_power(self):
        live_dp1 = {
            "name": "DP-1",
            "active": True,
            "dimensions": "2560x1440",
            "framerate": "165",
            "scale": 1.0,
            "x": 0,
            "y": 0,
            "resolutions_map": {
                "2560x1440": ["165", "144", "120", "60"],
                "1920x1080": ["120", "60"],
            },
        }
        res, rate = monitor_manager._resolve_mode_for_monitor("1920x1080", "165", live_dp1)
        self.assertEqual((res, rate), ("1920x1080", "120"))

        live_map = {
            "DP-1": live_dp1,
            "DP-2": {"name": "DP-2", "active": False, "dimensions": "1920x1080", "framerate": "60", "scale": 1.0, "x": 0, "y": 0},
        }
        safe_pos = monitor_manager._resolve_non_overlapping_pos("DP-2", (0, 0), "1920x1080", 1.0, live_map)
        self.assertEqual(safe_pos, (2560, 0))

    def test_hyprland_eval_returns_ok_without_double_modeset_and_preserves_live_pos(self):
        from types import SimpleNamespace
        calls = []

        def fake_run(cmd, **_kwargs):
            calls.append(cmd)
            if cmd[:2] == ["hyprctl", "eval"]:
                return SimpleNamespace(returncode=0, stdout="ok\n", stderr="")
            return SimpleNamespace(returncode=0, stdout="", stderr="")

        with mock.patch.object(monitor_manager.subprocess, "run", side_effect=fake_run):
            ok = monitor_manager._run_hyprctl_monitor("DP-1", "2560x1440@165", "0x0", 1.0, {}, disabled=False)
        self.assertTrue(ok)
        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0][:2], ["hyprctl", "eval"])
        self.assertIn('return "ok"', calls[0][2])

        # Fallback when eval returns unknown/error (legacy .conf Hyprland)
        calls.clear()

        def fake_legacy_run(cmd, **_kwargs):
            calls.append(cmd)
            if cmd[:2] == ["hyprctl", "eval"]:
                return SimpleNamespace(returncode=0, stdout="unknown request\n", stderr="")
            return SimpleNamespace(returncode=0, stdout="ok\n", stderr="")

        with mock.patch.object(monitor_manager.subprocess, "run", side_effect=fake_legacy_run):
            ok = monitor_manager._run_hyprctl_monitor("DP-1", "2560x1440@165", "0x0", 1.0, {}, disabled=None)
        self.assertTrue(ok)
        self.assertEqual(len(calls), 2)
        self.assertEqual(calls[1][:3], ["hyprctl", "keyword", "monitor"])

        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            fake_home = Path(tmp)
            cfg_dir = fake_home / ".config" / "hypr" / "default"
            cfg_dir.mkdir(parents=True, exist_ok=True)
            cfg_file = cfg_dir / "monitors.lua"
            cfg_file.write_text('hl.monitor({\n    output = "",\n    mode = "preferred",\n    position = "auto",\n    scale = 1.0,\n})\n', encoding="utf-8")
            live_dp2 = {
                "DP-2": {
                    "name": "DP-2",
                    "active": True,
                    "dimensions": "1920x1080",
                    "framerate": "60",
                    "scale": 1.0,
                    "x": 2560,
                    "y": 0,
                    "resolutions_map": {"1920x1080": ["60"], "1280x720": ["60"]},
                }
            }
            with mock.patch.object(monitor_manager.Path, "home", return_value=fake_home), \
                 mock.patch.object(monitor_manager, "_live_monitors_map", return_value=live_dp2), \
                 mock.patch.object(monitor_manager, "_run_hyprctl_monitor", return_value=True) as mock_h:
                monitor_manager.apply_hyprland("DP-2", "1280x720", "165", 1.0, {}, x=None, y=None)
            mock_h.assert_called_once_with("DP-2", "1280x720@60", "2560x0", 1.0, {}, disabled=None)
            written = cfg_file.read_text(encoding="utf-8")
            self.assertIn('position = "2560x0"', written)
            self.assertIn('mode = "1280x720@60"', written)

    def test_repair_monitors_fixes_overlaps_across_compositors_and_syncs_live_fallback(self):
        import json
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            fake_home = Path(tmp)
            cfg = fake_home / ".config"
            settings_file = cfg / "serpantinum" / "settings.json"
            settings_file.parent.mkdir(parents=True, exist_ok=True)
            settings_file.write_text(
                json.dumps({
                    "display": {
                        "monitors": {
                            "DP-1": {"resolution": "2560x1440", "framerate": "165", "scale": 1.0, "x": 0, "y": 0},
                            "DP-2": {"resolution": "1920x1080", "framerate": "60", "scale": 1.0, "x": 0, "y": 0},
                        }
                    }
                }),
                encoding="utf-8",
            )

            # Seed overlapping layouts across all 6 compositors
            files = {
                "hypr/default/monitors.lua": (
                    'hl.monitor({\n    output = "DP-1",\n    mode = "2560x1440@165",\n    position = "0x0",\n    scale = 1.0,\n})\n\n'
                    'hl.monitor({\n    output = "DP-2",\n    mode = "1920x1080@60",\n    position = "0x0",\n    scale = 1.0,\n})\n'
                ),
                "sway/default/monitors": (
                    'output "DP-1" {\n    mode 2560x1440@165Hz\n    scale 1.0\n    position 0 0\n}\n'
                    'output "DP-2" {\n    mode 1920x1080@60Hz\n    scale 1.0\n    position 0 0\n}\n'
                ),
                "niri/default/monitors.kdl": (
                    'output "DP-1" {\n    mode "2560x1440@165"\n    scale 1.0\n    position x=0 y=0\n}\n'
                    'output "DP-2" {\n    mode "1920x1080@60"\n    scale 1.0\n    position x=0 y=0\n}\n'
                ),
                "mango/default/monitors.conf": (
                    "monitor_rule=name:DP-1,width:2560,height:1440,refresh:165,scale:1,x:0,y:0\n"
                    "monitor_rule=name:DP-2,width:1920,height:1080,refresh:60,scale:1,x:0,y:0\n"
                ),
                "driftwm/config.toml": (
                    'mod_key = "super"\n\n[[outputs]]\nname = "DP-1"\nscale = 1.0\nposition = [0, 0]\nmode = "2560x1440@165"\n\n'
                    '[[outputs]]\nname = "DP-2"\nscale = 1.0\nposition = [0, 0]\nmode = "1920x1080@60"\n'
                ),
                "umbriel/config/monitors.toml": (
                    '[output."DP-1"]\nmode = "2560x1440@165"\nscale = 1.0\nposition = [0, 0]\n\n'
                    '[output."DP-2"]\nmode = "1920x1080@60"\nscale = 1.0\nposition = [0, 0]\n'
                ),
            }
            for rel, body in files.items():
                p = cfg / rel
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_text(body, encoding="utf-8")

            live_map = {
                "DP-1": {
                    "name": "DP-1",
                    "active": True,
                    "dimensions": "1920x1080",
                    "framerate": "120",
                    "scale": 1.0,
                    "x": 0,
                    "y": 0,
                    "resolutions_map": {"2560x1440": ["180", "165", "120", "60"], "1920x1080": ["120", "60"]},
                },
                "DP-2": {
                    "name": "DP-2",
                    "active": True,
                    "dimensions": "1920x1080",
                    "framerate": "60",
                    "scale": 1.0,
                    "x": 0,
                    "y": 0,
                    "resolutions_map": {"1920x1080": ["60"]},
                },
            }

            hypr_calls = []
            with mock.patch.dict(os.environ, {"QS_SETTINGS": str(settings_file)}), \
                 mock.patch.object(monitor_manager.Path, "home", return_value=fake_home), \
                 mock.patch.object(monitor_manager, "_live_monitors_map", return_value=live_map), \
                 mock.patch.object(monitor_manager, "_run_hyprctl_monitor", side_effect=lambda *a, **kw: hypr_calls.append(a) or True):
                res = monitor_manager.repair_monitors({}, comp_override="hyprland", apply_live=True)

            self.assertEqual(res["repaired_configs"]["hyprland"]["DP-2"], [2560, 0])
            self.assertEqual(res["repaired_settings"]["DP-2"], [2560, 0])
            self.assertEqual(res["applied_outputs"], ["DP-2", "DP-1"])
            self.assertEqual(hypr_calls[0][:4], ("DP-2", "1920x1080@60", "2560x0", 1.0))
            self.assertEqual(hypr_calls[1][:4], ("DP-1", "2560x1440@165", "0x0", 1.0))

            self.assertIn('position = "2560x0"', (cfg / "hypr/default/monitors.lua").read_text(encoding="utf-8"))
            self.assertIn("position 2560 0", (cfg / "sway/default/monitors").read_text(encoding="utf-8"))
            self.assertIn("position x=2560 y=0", (cfg / "niri/default/monitors.kdl").read_text(encoding="utf-8"))
            self.assertIn("x:2560,y:0", (cfg / "mango/default/monitors.conf").read_text(encoding="utf-8"))
            self.assertIn("position = [2560, 0]", (cfg / "driftwm/config.toml").read_text(encoding="utf-8"))
            self.assertIn("position = [2560, 0]", (cfg / "umbriel/config/monitors.toml").read_text(encoding="utf-8"))
            saved_after = json.loads(settings_file.read_text(encoding="utf-8"))["display"]["monitors"]
            self.assertEqual(saved_after["DP-2"]["x"], 2560)
            self.assertEqual(saved_after["DP-2"]["y"], 0)

            # Second pass must be an idempotent no-op when non-overlapping & live matches saved
            clean_live = {
                "DP-1": dict(live_map["DP-1"], dimensions="2560x1440", framerate="165"),
                "DP-2": dict(live_map["DP-2"], x=2560, y=0),
            }
            with mock.patch.dict(os.environ, {"QS_SETTINGS": str(settings_file)}), \
                 mock.patch.object(monitor_manager.Path, "home", return_value=fake_home), \
                 mock.patch.object(monitor_manager, "_live_monitors_map", return_value=clean_live):
                res2 = monitor_manager.repair_monitors({}, comp_override="hyprland", apply_live=True)
            self.assertEqual(res2["repaired_configs"], {})
            self.assertEqual(res2["repaired_settings"], {})
            self.assertEqual(res2["applied_outputs"], [])

    def test_resolve_overlaps_closes_gaps_and_diagonal_corners_while_preserving_valid_layouts(self):
        # Horizontal gap (DP-1 1920x1080 at 0,0 and DP-2 at 2560,0) snaps flush
        self.assertEqual(
            monitor_manager._resolve_overlaps_in_entries([
                {"name": "DP-1", "res": "1920x1080", "scale": 1.0, "pos": (0, 0), "disabled": False, "mirror": False},
                {"name": "DP-2", "res": "1920x1080", "scale": 1.0, "pos": (2560, 0), "disabled": False, "mirror": False},
            ]),
            {"DP-2": (1920, 0)},
        )

        # Vertical gap preserves vertical stacking rather than flipping horizontal
        self.assertEqual(
            monitor_manager._resolve_overlaps_in_entries([
                {"name": "DP-1", "res": "1920x1080", "scale": 1.0, "pos": (0, 0), "disabled": False, "mirror": False},
                {"name": "DP-2", "res": "1920x1080", "scale": 1.0, "pos": (0, 1440), "disabled": False, "mirror": False},
            ]),
            {"DP-2": (0, 1080)},
        )

        # Diagonal corner-only contact (0px shared edge) snaps flush so cursor can cross
        self.assertEqual(
            monitor_manager._resolve_overlaps_in_entries([
                {"name": "DP-1", "res": "1920x1080", "scale": 1.0, "pos": (0, 0), "disabled": False, "mirror": False},
                {"name": "DP-2", "res": "1920x1080", "scale": 1.0, "pos": (1920, 1080), "disabled": False, "mirror": False},
            ]),
            {"DP-2": (1920, 0)},
        )

        # Exact-origin 3-monitor stack packs side-by-side left to right
        self.assertEqual(
            monitor_manager._resolve_overlaps_in_entries([
                {"name": "DP-1", "res": "2560x1440", "scale": 1.0, "pos": (0, 0), "disabled": False, "mirror": False},
                {"name": "DP-2", "res": "1920x1080", "scale": 1.0, "pos": (0, 0), "disabled": False, "mirror": False},
                {"name": "DP-3", "res": "1920x1080", "scale": 1.0, "pos": (0, 0), "disabled": False, "mirror": False},
            ]),
            {"DP-2": (2560, 0), "DP-3": (4480, 0)},
        )

        # Valid flush left, flush bottom, and 3-monitor L-shape remain completely untouched
        self.assertEqual(
            monitor_manager._resolve_overlaps_in_entries([
                {"name": "DP-1", "res": "2560x1440", "scale": 1.0, "pos": (-2560, 0), "disabled": False, "mirror": False},
                {"name": "DP-2", "res": "1920x1080", "scale": 1.0, "pos": (0, 0), "disabled": False, "mirror": False},
            ]),
            {},
        )
        self.assertEqual(
            monitor_manager._resolve_overlaps_in_entries([
                {"name": "DP-1", "res": "2560x1440", "scale": 1.0, "pos": (0, 0), "disabled": False, "mirror": False},
                {"name": "DP-2", "res": "1920x1080", "scale": 1.0, "pos": (0, 1440), "disabled": False, "mirror": False},
                {"name": "DP-3", "res": "1920x1080", "scale": 1.0, "pos": (2560, 0), "disabled": False, "mirror": False},
            ]),
            {},
        )

        # Re-enabling DP-2 when DP-1 shrunk closes the gap instead of sticking at 2560,0
        live_map = {
            "DP-1": {"name": "DP-1", "active": True, "dimensions": "1920x1080", "framerate": "120", "scale": 1.0, "x": 0, "y": 0},
        }
        self.assertEqual(
            monitor_manager._resolve_non_overlapping_pos("DP-2", (2560, 0), "1920x1080", 1.0, live_map),
            (1920, 0),
        )

    def test_set_layout_never_clobbers_saved_qhd_with_live_fhd_fallback(self):
        import json
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            fake_home = Path(tmp)
            cfg = fake_home / ".config"
            settings_file = cfg / "serpantinum" / "settings.json"
            settings_file.parent.mkdir(parents=True, exist_ok=True)
            settings_file.write_text(
                json.dumps({
                    "display": {
                        "monitors": {
                            "DP-1": {"resolution": "2560x1440", "framerate": "165", "scale": 1.25, "x": 0, "y": 0},
                            "DP-2": {"resolution": "1920x1080", "framerate": "60", "scale": 1.0, "x": 2048, "y": 0},
                        }
                    }
                }),
                encoding="utf-8",
            )
            seed_files = {
                "hypr/default/monitors.lua": (
                    'hl.monitor({\n    output = "DP-1",\n    mode = "2560x1440@165",\n    position = "0x0",\n    scale = 1.25,\n})\n\n'
                    'hl.monitor({\n    output = "DP-2",\n    mode = "1920x1080@60",\n    position = "2048x0",\n    scale = 1.0,\n})\n'
                ),
                "sway/default/monitors": (
                    'output "DP-1" {\n    mode 2560x1440@165Hz\n    scale 1.25\n    position 0 0\n}\n'
                    'output "DP-2" {\n    mode 1920x1080@60Hz\n    scale 1.0\n    position 2048 0\n}\n'
                ),
                "niri/default/monitors.kdl": (
                    'output "DP-1" {\n    mode "2560x1440@165"\n    scale 1.25\n    position x=0 y=0\n}\n'
                    'output "DP-2" {\n    mode "1920x1080@60"\n    scale 1.0\n    position x=2048 y=0\n}\n'
                ),
                "mango/default/monitors.conf": (
                    "monitor_rule=name:DP-1,width:2560,height:1440,refresh:165,scale:1.25,x:0,y:0\n"
                    "monitor_rule=name:DP-2,width:1920,height:1080,refresh:60,scale:1,x:2048,y:0\n"
                ),
                "driftwm/config.toml": (
                    '[[outputs]]\nname = "DP-1"\nscale = 1.25\nposition = [0, 0]\nmode = "2560x1440@165"\n\n'
                    '[[outputs]]\nname = "DP-2"\nscale = 1.0\nposition = [2048, 0]\nmode = "1920x1080@60"\n'
                ),
                "umbriel/config/monitors.toml": (
                    '[output."DP-1"]\nmode = "2560x1440@165"\nscale = 1.25\nposition = [0, 0]\n\n'
                    '[output."DP-2"]\nmode = "1920x1080@60"\nscale = 1.0\nposition = [2048, 0]\n'
                ),
            }
            for rel, body in seed_files.items():
                p = cfg / rel
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_text(body, encoding="utf-8")

            degraded_live = {
                "DP-1": {"name": "DP-1", "active": True, "dimensions": "1920x1080", "framerate": "120", "scale": 1.0, "x": 0, "y": 0},
                "DP-2": {"name": "DP-2", "active": True, "dimensions": "1920x1080", "framerate": "60", "scale": 1.0, "x": 1920, "y": 0},
            }
            layout_items = [{"name": "DP-1", "x": 0, "y": 0}, {"name": "DP-2", "x": 2048, "y": 0}]

            with mock.patch.dict(os.environ, {"QS_SETTINGS": str(settings_file)}), \
                 mock.patch.object(monitor_manager.Path, "home", return_value=fake_home), \
                 mock.patch.object(monitor_manager, "_live_monitors_map", return_value=degraded_live), \
                 mock.patch.object(monitor_manager, "_run_hyprctl_monitor", return_value=True), \
                 mock.patch.object(monitor_manager.subprocess, "run"):
                for handler in (
                    monitor_manager.apply_layout_hyprland,
                    monitor_manager.apply_layout_sway,
                    monitor_manager.apply_layout_niri,
                    monitor_manager.apply_layout_mango,
                    monitor_manager.apply_layout_driftwm,
                    monitor_manager.apply_layout_umbriel,
                ):
                    handler(layout_items, {}, degraded_live)

                with mock.patch.object(sys, "argv", ["monitor_manager.py", "set-layout", "--compositor", "hyprland", "--layout", json.dumps(layout_items)]):
                    monitor_manager.main()

            self.assertIn('mode = "2560x1440@165"', (cfg / "hypr/default/monitors.lua").read_text(encoding="utf-8"))
            self.assertIn("scale = 1.25", (cfg / "hypr/default/monitors.lua").read_text(encoding="utf-8"))
            self.assertIn("mode 2560x1440@165Hz", (cfg / "sway/default/monitors").read_text(encoding="utf-8"))
            self.assertIn('mode "2560x1440@165"', (cfg / "niri/default/monitors.kdl").read_text(encoding="utf-8"))
            self.assertIn("width:2560,height:1440,refresh:165,scale:1.25", (cfg / "mango/default/monitors.conf").read_text(encoding="utf-8"))
            self.assertIn('mode = "2560x1440@165"', (cfg / "driftwm/config.toml").read_text(encoding="utf-8"))
            self.assertIn('mode = "2560x1440@165"', (cfg / "umbriel/config/monitors.toml").read_text(encoding="utf-8"))
            saved_after = json.loads(settings_file.read_text(encoding="utf-8"))["display"]["monitors"]
            self.assertEqual(saved_after["DP-1"]["resolution"], "2560x1440")
            self.assertEqual(saved_after["DP-1"]["framerate"], "165")
            self.assertEqual(saved_after["DP-2"]["x"], 2048)

    def test_repair_monitors_packs_hotplugged_stack_and_transient_unavailable_qhd(self):
        import json
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            fake_home = Path(tmp)
            cfg = fake_home / ".config"
            settings_file = cfg / "serpantinum" / "settings.json"
            settings_file.parent.mkdir(parents=True, exist_ok=True)
            settings_file.write_text(
                json.dumps({
                    "display": {
                        "monitors": {
                            "DP-1": {"resolution": "2560x1440", "framerate": "165", "scale": 1.0, "x": 0, "y": 0},
                        }
                    }
                }),
                encoding="utf-8",
            )
            hypr_cfg = cfg / "hypr" / "default" / "monitors.lua"
            hypr_cfg.parent.mkdir(parents=True, exist_ok=True)
            hypr_cfg.write_text(
                'hl.monitor({\n    output = "DP-1",\n    mode = "2560x1440@165",\n    position = "0x0",\n    scale = 1.0,\n})\n',
                encoding="utf-8",
            )

            # Part A: Hotplugged DP-2 starts at (0, 0) overlapping DP-1 -> moved live to (2560, 0)
            hotplug_live = {
                "DP-1": {"name": "DP-1", "active": True, "dimensions": "2560x1440", "framerate": "165", "scale": 1.0, "x": 0, "y": 0, "resolutions_map": {"2560x1440": ["165", "60"]}},
                "DP-2": {"name": "DP-2", "active": True, "dimensions": "1920x1080", "framerate": "60", "scale": 1.0, "x": 0, "y": 0, "resolutions_map": {"1920x1080": ["60"]}},
            }
            hypr_calls = []
            with mock.patch.dict(os.environ, {"QS_SETTINGS": str(settings_file)}), \
                 mock.patch.object(monitor_manager.Path, "home", return_value=fake_home), \
                 mock.patch.object(monitor_manager, "_live_monitors_map", return_value=hotplug_live), \
                 mock.patch.object(monitor_manager, "_run_hyprctl_monitor", side_effect=lambda *a, **kw: hypr_calls.append(a) or True):
                res_a = monitor_manager.repair_monitors({}, comp_override="hyprland", apply_live=True)
            self.assertEqual(res_a["applied_outputs"], ["DP-2"])
            self.assertEqual(hypr_calls[0][:4], ("DP-2", "1920x1080@60", "2560x0", 1.0))

            # Part B: Saved QHD at 2560 gap, live DRM temporarily lacks 2560x1440 -> closes live gap to 1920x0 without erasing saved 2560x1440, then restores QHD once DRM exposes it again
            settings_file.write_text(
                json.dumps({
                    "display": {
                        "monitors": {
                            "DP-1": {"resolution": "2560x1440", "framerate": "165", "scale": 1.0, "x": 0, "y": 0},
                            "DP-2": {"resolution": "1920x1080", "framerate": "60", "scale": 1.0, "x": 2560, "y": 0},
                        }
                    }
                }),
                encoding="utf-8",
            )
            hypr_cfg.write_text(
                'hl.monitor({\n    output = "DP-1",\n    mode = "2560x1440@165",\n    position = "0x0",\n    scale = 1.0,\n})\n\n'
                'hl.monitor({\n    output = "DP-2",\n    mode = "1920x1080@60",\n    position = "2560x0",\n    scale = 1.0,\n})\n',
                encoding="utf-8",
            )
            drm_limited = {
                "DP-1": {"name": "DP-1", "active": True, "dimensions": "1920x1080", "framerate": "120", "scale": 1.0, "x": 0, "y": 0, "resolutions_map": {"1920x1080": ["120", "60"]}},
                "DP-2": {"name": "DP-2", "active": True, "dimensions": "1920x1080", "framerate": "60", "scale": 1.0, "x": 2560, "y": 0, "resolutions_map": {"1920x1080": ["60"]}},
            }
            hypr_calls.clear()
            with mock.patch.dict(os.environ, {"QS_SETTINGS": str(settings_file)}), \
                 mock.patch.object(monitor_manager.Path, "home", return_value=fake_home), \
                 mock.patch.object(monitor_manager, "_live_monitors_map", return_value=drm_limited), \
                 mock.patch.object(monitor_manager, "_run_hyprctl_monitor", side_effect=lambda *a, **kw: hypr_calls.append(a) or True):
                res_b1 = monitor_manager.repair_monitors({}, comp_override="hyprland", apply_live=True)
            self.assertEqual(res_b1["applied_outputs"], ["DP-2"])
            self.assertEqual(hypr_calls[0][:4], ("DP-2", "1920x1080@60", "1920x0", 1.0))
            self.assertIn('mode = "2560x1440@165"', hypr_cfg.read_text(encoding="utf-8"))
            self.assertEqual(json.loads(settings_file.read_text(encoding="utf-8"))["display"]["monitors"]["DP-1"]["resolution"], "2560x1440")

            # Now DP link training finishes and 2560x1440 becomes available again -> restores 2560x1440@165 + DP-2 at 2560x0
            drm_recovered = {
                "DP-1": {"name": "DP-1", "active": True, "dimensions": "1920x1080", "framerate": "120", "scale": 1.0, "x": 0, "y": 0, "resolutions_map": {"2560x1440": ["165", "120"], "1920x1080": ["120", "60"]}},
                "DP-2": {"name": "DP-2", "active": True, "dimensions": "1920x1080", "framerate": "60", "scale": 1.0, "x": 1920, "y": 0, "resolutions_map": {"1920x1080": ["60"]}},
            }
            hypr_calls.clear()
            with mock.patch.dict(os.environ, {"QS_SETTINGS": str(settings_file)}), \
                 mock.patch.object(monitor_manager.Path, "home", return_value=fake_home), \
                 mock.patch.object(monitor_manager, "_live_monitors_map", return_value=drm_recovered), \
                 mock.patch.object(monitor_manager, "_run_hyprctl_monitor", side_effect=lambda *a, **kw: hypr_calls.append(a) or True):
                res_b2 = monitor_manager.repair_monitors({}, comp_override="hyprland", apply_live=True)
            self.assertEqual(res_b2["applied_outputs"], ["DP-2", "DP-1"])
            self.assertEqual(hypr_calls[0][:4], ("DP-2", "1920x1080@60", "2560x0", 1.0))
            self.assertEqual(hypr_calls[1][:4], ("DP-1", "2560x1440@165", "0x0", 1.0))


if __name__ == "__main__":
    unittest.main()
