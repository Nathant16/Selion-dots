#!/usr/bin/env python3
"""
Serpantinum Unified Monitor Manager
Applies and persists display resolution, refresh rate, scaling, and 2D positions
across supported Wayland compositors:
- driftwm (~/.config/driftwm/config.toml)
- hyprland (~/.config/hypr/default/monitors.lua)
- sway (~/.config/sway/default/monitors)
- niri (~/.config/niri/default/monitors.kdl)
- mango (~/.config/mango/default/monitors.conf)
- umbriel (~/.config/umbriel/config/monitors.toml via umbriel config set)
- generic wlroots (wlr-randr)
"""

import argparse
import fcntl
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

_SCRIPT_DIR = Path(__file__).resolve().parent
_DATA_ROOT = Path(os.environ.get("XDG_DATA_HOME") or (Path.home() / ".local" / "share")) / "serpantinum"
for _p in (
    _SCRIPT_DIR,
    _DATA_ROOT / "current" / "src" / "scripts" / "system",
    _DATA_ROOT / "src" / "scripts" / "system",
):
    if _p.is_dir() and str(_p) not in sys.path:
        sys.path.insert(0, str(_p))

try:
    from monitors_detector import (
        detect_monitors,
        get_connected_drm_connectors,
        get_drm_modes,
        get_running_compositors,
        get_wayland_env,
        get_wlr_randr,
        monitor_sort_key,
    )
except Exception:
    detect_monitors = None
    get_connected_drm_connectors = None
    get_drm_modes = None
    get_running_compositors = None
    get_wayland_env = None
    get_wlr_randr = None
    monitor_sort_key = None


def _resolve_env():
    if get_wayland_env is not None:
        return get_wayland_env()
    env = dict(os.environ)
    env.setdefault("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
    return env


def _running_compositors():
    if get_running_compositors is not None:
        return get_running_compositors()
    found = set()
    try:
        res = subprocess.run(["ps", "-u", str(os.getuid()), "-o", "comm="], capture_output=True, text=True, timeout=2)
        if res.returncode == 0:
            for line in res.stdout.splitlines():
                comm = line.strip().lower()
                if comm in ("driftwm", "hyprland", "sway", "niri", "mango", "umbriel"):
                    found.add(comm)
    except Exception:
        pass
    return found


def detect_compositor(env):
    running = _running_compositors()
    desktop = (env.get("XDG_CURRENT_DESKTOP") or "").lower()
    session = (env.get("XDG_SESSION_DESKTOP") or "").lower()

    def _alive(comp):
        return (not running) or (comp in running)

    for needle, comp in (
        ("drift", "driftwm"),
        ("hypr", "hyprland"),
        ("sway", "sway"),
        ("niri", "niri"),
        ("mango", "mango"),
        ("umbriel", "umbriel"),
    ):
        if (needle in desktop or needle in session) and _alive(comp):
            return comp

    if len(running) == 1:
        return next(iter(running))

    if _alive("hyprland") and env.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return "hyprland"
    if _alive("sway") and env.get("SWAYSOCK"):
        return "sway"
    if _alive("niri") and env.get("NIRI_SOCKET"):
        return "niri"
    if _alive("umbriel") and env.get("UMBRIEL_SOCKET"):
        return "umbriel"

    for comp in ("driftwm", "hyprland", "sway", "niri", "mango", "umbriel"):
        if comp in running:
            return comp
    return "generic"


def _normalize_scale(scale):
    """Clamp and round display scale factor to avoid floating-point noise."""
    if scale is None:
        return 1.0
    return max(0.5, min(3.0, round(float(scale), 4)))


def _live_monitors_map(env):
    if detect_monitors is None:
        return {}
    try:
        items = detect_monitors(env)
        return {m["name"]: m for m in items if isinstance(m, dict) and m.get("name")}
    except Exception:
        return {}


def _resolve_mode_for_monitor(res, rate, live_entry=None):
    """Validate resolution/refresh rate against live supported modes when known."""
    eff_res = str(res) if res else (str(live_entry.get("dimensions")) if live_entry and live_entry.get("dimensions") else None)
    eff_rate = str(rate) if rate else (str(live_entry.get("framerate")) if live_entry and live_entry.get("framerate") else None)
    if eff_res and isinstance(live_entry, dict):
        rates_map = live_entry.get("resolutions_map") or live_entry.get("resolutionRates") or {}
        supported = [str(r) for r in (rates_map.get(eff_res) or []) if r]
        if supported:
            norm_rate = None
            if eff_rate:
                try:
                    norm_rate = str(int(round(float(eff_rate))))
                except (TypeError, ValueError):
                    norm_rate = eff_rate
            if eff_rate in supported:
                pass
            elif norm_rate and norm_rate in supported:
                eff_rate = norm_rate
            else:
                live_rate = str(live_entry.get("framerate")) if live_entry.get("framerate") else None
                eff_rate = live_rate if (live_rate in supported) else supported[0]
    return eff_res, eff_rate


def _logical_box_dims(res, scale_val, transform="normal"):
    w, h = 1920, 1080
    if res and "x" in str(res):
        try:
            w_s, h_s = str(res).split("x", 1)
            w, h = max(1, int(float(w_s))), max(1, int(float(h_s)))
        except (TypeError, ValueError):
            w, h = 1920, 1080
    tr = str(transform or "normal").lower()
    if "90" in tr or "270" in tr:
        w, h = h, w
    sc = _normalize_scale(scale_val if scale_val is not None else 1.0)
    return max(1, int(round(w / sc))), max(1, int(round(h / sc)))


def _parse_mode_res_rate(mode_str):
    if not mode_str:
        return None, None
    s = str(mode_str).strip()
    if "@" in s:
        res_part, rate_part = s.split("@", 1)
    else:
        res_part, rate_part = s, ""
    res_part = res_part.strip()
    if not re.match(r"^\d+x\d+$", res_part):
        return None, None
    rate_clean = None
    if rate_part:
        rm = re.match(r"([0-9]+(?:\.[0-9]+)?)", rate_part.strip())
        if rm:
            try:
                rate_clean = str(int(round(float(rm.group(1)))))
            except (TypeError, ValueError):
                rate_clean = None
    return res_part, rate_clean


def _parse_pos_pair(pos_str):
    if pos_str is None:
        return None
    s = str(pos_str).strip().lower()
    if not s or s == "auto":
        return None
    m = re.match(r"^(-?\d+)[x,\s]+(-?\d+)$", s)
    if not m:
        return None
    return (int(m.group(1)), int(m.group(2)))


def _boxes_overlap(a, b):
    """Return True when two logical rectangles (x1, y1, x2, y2) intersect with positive area."""
    return a[0] < b[2] and a[2] > b[0] and a[1] < b[3] and a[3] > b[1]


def _boxes_touch(a, b):
    """Return True when two logical rectangles share a non-zero edge segment."""
    horiz_touch = (a[2] == b[0] or b[2] == a[0]) and min(a[3], b[3]) > max(a[1], b[1])
    vert_touch = (a[3] == b[1] or b[3] == a[1]) and min(a[2], b[2]) > max(a[0], b[0])
    return horiz_touch or vert_touch


def _attach_to_placed(cx, cy, mw, mh, placed):
    """Attach rectangle (mw x mh) flush to existing placed boxes without overlaps or gaps."""
    exact_origin = any(cx == bx1 and cy == by1 for bx1, by1, _, _ in placed)
    cands = []
    seen = set()

    def _add(nx, ny):
        key = (int(nx), int(ny))
        if key in seen:
            return
        seen.add(key)
        box = (key[0], key[1], key[0] + mw, key[1] + mh)
        if any(_boxes_overlap(box, b) for b in placed):
            return
        if not any(_boxes_touch(box, b) for b in placed):
            return
        cands.append(key)

    for bx1, by1, bx2, by2 in placed:
        shares_y = min(cy + mh, by2) > max(cy, by1)
        shares_x = min(cx + mw, bx2) > max(cx, bx1)
        y_opts = ([cy] if shares_y else []) + [by1, by2 - mh]
        x_opts = ([cx] if shares_x else []) + [bx1, bx2 - mw]
        for ny in y_opts:
            _add(bx2, ny)
            _add(bx1 - mw, ny)
        for nx in x_opts:
            _add(nx, by2)
            _add(nx, by1 - mh)

    # Guaranteed fallback flush on the rightmost placed edge
    rightmost = max(placed, key=lambda b: (b[2], -b[1]))
    _add(rightmost[2], rightmost[1])

    if not cands:
        return (int(rightmost[2]), int(rightmost[1]))

    if exact_origin:
        same_row_right = [p for p in cands if p[1] == cy and p[0] > cx]
        if same_row_right:
            return min(same_row_right, key=lambda p: ((p[0] - cx) ** 2, p[0]))

    return min(cands, key=lambda p: ((p[0] - cx) ** 2 + (p[1] - cy) ** 2, abs(p[1]), abs(p[0]), p[0], p[1]))


def _resolve_overlaps_in_entries(entries):
    """Return {name: (new_x, new_y)} for enabled entries that overlap or sit disconnected from siblings."""
    candidates = []
    for idx, entry in enumerate(entries):
        if entry.get("disabled") or entry.get("mirror"):
            continue
        pos = entry.get("pos")
        if pos is None:
            continue
        mw, mh = _logical_box_dims(entry.get("res"), entry.get("scale", 1.0), entry.get("transform", "normal"))
        candidates.append((idx, entry, pos[0], pos[1], mw, mh))

    if len(candidates) < 2:
        return {}

    candidates.sort(
        key=lambda item: (
            item[2],
            item[3],
            0 if _is_internal_panel(item[1]["name"]) else 1,
            _sort_output_key(item[1]["name"]),
            item[0],
        )
    )

    placed = []
    moved = {}
    for _, entry, cx, cy, mw, mh in candidates:
        cand_box = (cx, cy, cx + mw, cy + mh)
        if not placed:
            placed.append(cand_box)
            continue
        overlaps = any(_boxes_overlap(cand_box, b) for b in placed)
        touches = any(_boxes_touch(cand_box, b) for b in placed)
        nx, ny = cx, cy
        if overlaps or not touches:
            nx, ny = _attach_to_placed(cx, cy, mw, mh, placed)
            if (nx, ny) != (cx, cy):
                moved[entry["name"]] = (nx, ny)
        placed.append((nx, ny, nx + mw, ny + mh))
    return moved


def _resolve_non_overlapping_pos(name, pos, res, scale_val, live_map, fallback_cfg=None):
    """Place a re-enabled monitor flush alongside active displays without overlaps or dead gaps."""
    other_boxes = []
    for other_name, other in (live_map or {}).items():
        if not other_name or other_name == name or not isinstance(other, dict):
            continue
        if other.get("active") is False:
            continue
        ow, oh = _logical_box_dims(other.get("dimensions"), other.get("scale", 1.0), other.get("transform", "normal"))
        ox = int(round(other.get("x", 0) or 0))
        oy = int(round(other.get("y", 0) or 0))
        other_boxes.append((ox, oy, ox + ow, oy + oh))

    cx, cy = (int(pos[0]), int(pos[1])) if pos is not None else (
        int(round((fallback_cfg or {}).get("x", 0) or 0)),
        int(round((fallback_cfg or {}).get("y", 0) or 0)),
    )
    if not other_boxes:
        return (cx, cy)

    mw, mh = _logical_box_dims(res, scale_val)
    cand_box = (cx, cy, cx + mw, cy + mh)
    if not any(_boxes_overlap(cand_box, b) for b in other_boxes) and any(_boxes_touch(cand_box, b) for b in other_boxes):
        return (cx, cy)

    return _attach_to_placed(cx, cy, mw, mh, other_boxes)


def _resolve_layout_item_spec(item, cfg_entry, saved_entry, live, rate_suffix="", fallback_rate=None):
    """Resolve persisted mode/scale for layout writes without letting transient live fallback overwrite saved QHD/HiDPI config."""
    cfg_entry = cfg_entry or {}
    saved_entry = saved_entry or {}
    live = live or {}

    explicit_res = item.get("resolution")
    explicit_rate = item.get("framerate")
    explicit_scale = item.get("scale")

    cfg_mode = str(cfg_entry.get("mode") or "")
    cfg_res = cfg_entry.get("res")
    cfg_rate = cfg_entry.get("rate")
    saved_res = str(saved_entry["resolution"]) if saved_entry.get("resolution") else None
    saved_rate = None
    if saved_entry.get("framerate"):
        _, saved_rate = _parse_mode_res_rate(f"1920x1080@{saved_entry['framerate']}")

    res = explicit_res or cfg_res or saved_res
    if not res and cfg_mode != "preferred":
        res = live.get("dimensions")

    if explicit_res or explicit_rate:
        rate = explicit_rate or cfg_rate or saved_rate or live.get("framerate") or fallback_rate
    else:
        rate = cfg_rate or saved_rate
        if not rate and res and res == live.get("dimensions"):
            rate = live.get("framerate")
        if not rate and not cfg_res and cfg_mode != "preferred":
            rate = live.get("framerate") or fallback_rate

    if res and rate:
        _, clean_rate = _parse_mode_res_rate(f"1920x1080@{rate}")
        rate = clean_rate or str(rate)
        mode_str = f"{res}@{rate}{rate_suffix}"
    elif res:
        mode_str = str(res)
    elif cfg_mode:
        mode_str = cfg_mode
    else:
        mode_str = ""

    raw_scale = explicit_scale if explicit_scale is not None else (
        cfg_entry.get("scale") if cfg_entry.get("scale") is not None else (
            saved_entry.get("scale") if saved_entry.get("scale") is not None else live.get("scale", 1.0)
        )
    )
    return res, rate, mode_str, _normalize_scale(raw_scale)


def _read_settings_with_backup(settings_path: Path) -> dict:
    for candidate in (settings_path, Path(f"{settings_path}.bak")):
        if not candidate.exists():
            continue
        try:
            raw = candidate.read_text(encoding="utf-8").strip()
            if not raw:
                continue
            parsed = json.loads(raw)
            if isinstance(parsed, dict):
                return parsed
        except Exception:
            continue
    return {}


def update_serpantinum_settings_batch(entries):
    try:
        settings_env = os.environ.get("QS_SETTINGS")
        settings_path = Path(settings_env) if settings_env else (Path.home() / ".config" / "serpantinum" / "settings.json")
        settings_path.parent.mkdir(parents=True, exist_ok=True)
        lock_path = Path(f"{settings_path}.lock")

        with open(lock_path, "w", encoding="utf-8") as lock_file:
            fcntl.flock(lock_file.fileno(), fcntl.LOCK_EX)
            try:
                data = _read_settings_with_backup(settings_path)

                if "display" not in data or not isinstance(data["display"], dict):
                    data["display"] = {"monitors": {}}
                if "monitors" not in data["display"] or not isinstance(data["display"]["monitors"], dict):
                    data["display"]["monitors"] = {}

                for item in entries:
                    name = item.get("name")
                    if not name:
                        continue
                    mon_entry = data["display"]["monitors"].get(name, {})
                    if not isinstance(mon_entry, dict):
                        mon_entry = {}
                    if item.get("resolution"):
                        mon_entry["resolution"] = str(item["resolution"])
                    if item.get("framerate"):
                        mon_entry["framerate"] = str(item["framerate"])
                    if item.get("scale") is not None:
                        mon_entry["scale"] = float(item["scale"])
                    if item.get("x") is not None:
                        mon_entry["x"] = int(round(item["x"]))
                    if item.get("y") is not None:
                        mon_entry["y"] = int(round(item["y"]))
                    if item.get("powerEnabled") is not None:
                        mon_entry["powerEnabled"] = bool(item["powerEnabled"])
                    data["display"]["monitors"][name] = mon_entry

                if settings_path.exists():
                    try:
                        prev_raw = settings_path.read_text(encoding="utf-8")
                        if prev_raw.strip() and isinstance(json.loads(prev_raw), dict):
                            bak_fd, bak_tmp = tempfile.mkstemp(prefix=".settings_bak_", suffix=".json", dir=settings_path.parent)
                            try:
                                with os.fdopen(bak_fd, "w", encoding="utf-8") as bf:
                                    bf.write(prev_raw)
                                    bf.flush()
                                    os.fsync(bf.fileno())
                                os.chmod(bak_tmp, 0o644)
                                os.replace(bak_tmp, f"{settings_path}.bak")
                            except Exception:
                                if os.path.exists(bak_tmp):
                                    os.unlink(bak_tmp)
                    except Exception:
                        pass

                tmp_fd, tmp_path = tempfile.mkstemp(prefix=".settings_tmp_", suffix=".json", dir=settings_path.parent)
                try:
                    with os.fdopen(tmp_fd, "w", encoding="utf-8") as tf:
                        json.dump(data, tf, indent=2)
                        tf.write("\n")
                        tf.flush()
                        os.fsync(tf.fileno())
                    os.chmod(tmp_path, 0o644)
                    os.replace(tmp_path, settings_path)
                except Exception:
                    if os.path.exists(tmp_path):
                        os.unlink(tmp_path)
                    raise
            finally:
                fcntl.flock(lock_file.fileno(), fcntl.LOCK_UN)
    except Exception as e:
        sys.stderr.write(f"Warning: Failed to update serpantinum settings: {e}\n")


def _apply_wlr_randr(name, resolution, framerate, scale_val, env, pos=None):
    """Apply mode, scale, and/or position dynamically via wlr-randr."""
    pos_args = [f"--pos={int(pos[0])},{int(pos[1])}"] if pos is not None else []
    if resolution:
        wlr_cmds = []
        if framerate and get_wlr_randr is not None:
            try:
                for out in (get_wlr_randr(env) or []):
                    if out.get("name") == name:
                        for m in out.get("modes", []):
                            m_res = f"{m.get('width')}x{m.get('height')}"
                            if m_res == str(resolution) and round(float(m.get("refresh", 0))) == round(float(framerate)):
                                wlr_cmds.append(["wlr-randr", "--output", name, "--mode", f"{m_res}@{m.get('refresh')}Hz", "--scale", str(scale_val)] + pos_args)
                                break
            except Exception:
                pass
        if framerate:
            wlr_cmds.append(["wlr-randr", "--output", name, "--custom-mode", f"{resolution}@{framerate}Hz", "--scale", str(scale_val)] + pos_args)
            wlr_cmds.append(["wlr-randr", "--output", name, "--mode", f"{resolution}@{framerate}Hz", "--scale", str(scale_val)] + pos_args)
            wlr_cmds.append(["wlr-randr", "--output", name, "--mode", f"{resolution}@{framerate}", "--scale", str(scale_val)] + pos_args)
        wlr_cmds.append(["wlr-randr", "--output", name, "--mode", str(resolution), "--scale", str(scale_val)] + pos_args)
        for wcmd in wlr_cmds:
            try:
                res = subprocess.run(wcmd, env=env, capture_output=True, timeout=2)
                if res.returncode == 0:
                    return True
            except Exception:
                pass
        return False

    cmd = ["wlr-randr", "--output", name]
    if scale_val is not None:
        cmd.extend(["--scale", str(scale_val)])
    cmd.extend(pos_args)
    if len(cmd) > 3:
        try:
            res = subprocess.run(cmd, env=env, capture_output=True, timeout=2)
            return res.returncode == 0
        except Exception:
            pass
    return False


def _apply_wlr_randr_positions(items, env):
    cmd = ["wlr-randr"]
    for item in items:
        if item.get("name") and item.get("x") is not None and item.get("y") is not None:
            cmd.extend(["--output", item["name"], f"--pos={int(round(item['x']))},{int(round(item['y']))}"])
    if len(cmd) <= 1:
        return False
    try:
        res = subprocess.run(cmd, env=env, capture_output=True, timeout=3)
        return res.returncode == 0
    except Exception:
        return False


def _find_brace_blocks(text, header_re):
    """Find top-level header { ... } spans in brace-delimited configs."""
    spans = []
    pos = 0
    while pos < len(text):
        m = header_re.search(text, pos)
        if not m:
            break
        start = m.start()
        brace_idx = text.find("{", m.end() - 1)
        if brace_idx == -1:
            break
        depth = 0
        i = brace_idx
        in_str = False
        esc = False
        while i < len(text):
            ch = text[i]
            if esc:
                esc = False
            elif ch == "\\" and in_str:
                esc = True
            elif ch == '"':
                in_str = not in_str
            elif not in_str:
                if ch == "{":
                    depth += 1
                elif ch == "}":
                    depth -= 1
                    if depth == 0:
                        end = i + 1
                        if end < len(text) and text[end] == "\n":
                            end += 1
                        spans.append((start, end, text[start:end]))
                        pos = end
                        break
            i += 1
        else:
            break
    return spans


def _upsert_brace_block(text, header_re, match_name_fn, new_block, default_header, drop_placeholder_fn=None):
    """Update or insert one named block inside a brace-delimited config while keeping other blocks."""
    spans = _find_brace_blocks(text, header_re)
    if not spans:
        prefix = text.rstrip() or default_header.rstrip()
        return prefix + "\n\n" + new_block.rstrip() + "\n", ""

    pieces = []
    last = 0
    replaced = False
    replaced_old = ""
    for start, end, blk in spans:
        pieces.append(text[last:start])
        if drop_placeholder_fn and drop_placeholder_fn(blk):
            last = end
            continue
        if match_name_fn(blk):
            if not replaced:
                pieces.append(new_block.rstrip() + "\n\n")
                replaced = True
                replaced_old = blk
        else:
            pieces.append(blk if blk.endswith("\n") else blk + "\n")
        last = end
    pieces.append(text[last:])

    out = "".join(pieces)
    if not replaced:
        out = out.rstrip() + "\n\n" + new_block.rstrip() + "\n"
    out = re.sub(r"\n{3,}", "\n\n", out).rstrip() + "\n"
    return out, replaced_old


def _find_hypr_spans(text):
    call_re = re.compile(r'^[ \t]*hl\.monitor\(\s*\{', re.MULTILINE)
    spans = []
    pos = 0
    while pos < len(text):
        m = call_re.search(text, pos)
        if not m:
            break
        start = m.start()
        paren_idx = text.find("(", m.start())
        depth = 0
        i = paren_idx
        in_str = False
        esc = False
        quote_char = '"'
        while i < len(text):
            ch = text[i]
            if esc:
                esc = False
            elif ch == "\\" and in_str:
                esc = True
            elif ch in ('"', "'") and not in_str:
                quote_char = ch
                in_str = True
            elif in_str and ch == quote_char:
                in_str = False
            elif not in_str:
                if ch == "(":
                    depth += 1
                elif ch == ")":
                    depth -= 1
                    if depth == 0:
                        end = i + 1
                        if end < len(text) and text[end] == "\n":
                            end += 1
                        spans.append((start, end, text[start:end]))
                        pos = end
                        break
            i += 1
        else:
            break
    return spans


def _upsert_hypr_block(text, name, mode_str, pos_str, scale_val, disabled=False):
    spans = _find_hypr_spans(text)
    esc_name = re.escape(name)
    disabled_line = "    disabled = true,\n" if disabled else ""
    new_blk = (
        f'hl.monitor({{\n'
        f'    output = "{name}",\n'
        f'    mode = "{mode_str}",\n'
        f'    position = "{pos_str}",\n'
        f'    scale = {scale_val},\n'
        f'{disabled_line}'
        f'}})\n'
    )
    if not spans:
        header = text.rstrip() or "-- Autogenerated monitors configuration for Serpantinum"
        return header + "\n\n" + new_blk

    pieces = []
    last = 0
    replaced = False
    for start, end, blk in spans:
        pieces.append(text[last:start])
        if re.search(r'output\s*=\s*["\']\s*["\']', blk):
            last = end
            continue
        if re.search(rf'output\s*=\s*["\']{esc_name}["\']', blk):
            if not replaced:
                pieces.append(new_blk + "\n")
                replaced = True
        else:
            pieces.append(blk if blk.endswith("\n") else blk + "\n")
        last = end
    pieces.append(text[last:])
    updated = "".join(pieces)
    if not replaced:
        updated = updated.rstrip() + "\n\n" + new_blk
    return re.sub(r"\n{3,}", "\n\n", updated).rstrip() + "\n"


def _set_toml_key(block, key, val_repr):
    if re.search(rf'(?m)^\s*{re.escape(key)}\s*=', block):
        return re.sub(rf'(?m)^\s*{re.escape(key)}\s*=\s*.*$', f'{key} = {val_repr}', block)
    return block.rstrip() + f'\n{key} = {val_repr}\n'


# ---- DriftWM ----

def _persist_driftwm_entry(text, name, mode_str, scale_val, pos_repr, update_mode=True, update_scale=True):
    esc_name = re.escape(name)
    pattern = rf'(\[\[outputs\]\](?:(?!\n\[).)*?name\s*=\s*"{esc_name}"(?:(?!\n\[).)*)'
    match = re.search(pattern, text, re.DOTALL)
    if match:
        block = match.group(1)
        if update_mode and mode_str:
            block = _set_toml_key(block, "mode", f'"{mode_str}"')
        if update_scale and scale_val is not None:
            block = _set_toml_key(block, "scale", f"{scale_val}")
        if pos_repr is not None:
            block = _set_toml_key(block, "position", pos_repr)
        return text[:match.start()] + block + text[match.end():]

    pos_line = pos_repr if pos_repr is not None else '"auto"'
    out_block = f'\n[[outputs]]\nname = "{name}"\nscale = {scale_val}\nposition = {pos_line}\nmode = "{mode_str or "preferred"}"\n'
    kb_match = re.search(r'\n\[keybindings\]', text)
    if kb_match:
        pos = kb_match.start()
        return text[:pos] + out_block + text[pos:]
    return text.rstrip() + "\n" + out_block


def apply_driftwm(name, resolution, framerate, scale, env, x=None, y=None):
    explicit_mode = bool(resolution or framerate)
    rate_str = f"@{framerate}" if framerate else "@60"
    mode_str = f"{resolution}{rate_str}" if resolution else "preferred"
    scale_val = _normalize_scale(scale)
    pos = (int(round(x)), int(round(y))) if (x is not None and y is not None) else None
    pos_repr = f"[{pos[0]}, {pos[1]}]" if pos is not None else None

    config_file = Path.home() / ".config" / "driftwm" / "config.toml"
    if config_file.exists():
        try:
            text = config_file.read_text(encoding="utf-8")
            text = _persist_driftwm_entry(text, name, mode_str if explicit_mode else None, scale_val, pos_repr, update_mode=explicit_mode)
            config_file.write_text(text, encoding="utf-8")
        except Exception as e:
            sys.stderr.write(f"Warning: failed to update driftwm config.toml: {e}\n")

    _apply_wlr_randr(name, resolution if explicit_mode else None, framerate if explicit_mode else None, scale_val, env, pos=pos)
    try:
        subprocess.run(["driftwm", "msg", "action", "reload-config"], env=env, capture_output=True, timeout=2)
    except Exception:
        pass


def apply_layout_driftwm(items, env, live_map):
    config_file = Path.home() / ".config" / "driftwm" / "config.toml"
    saved_cfg = _saved_display_monitors()
    _, _, cfg_entries = _load_compositor_config_entries("driftwm", saved_cfg)
    cfg_by_name = {e["name"]: e for e in cfg_entries}
    if config_file.exists():
        try:
            text = config_file.read_text(encoding="utf-8")
            for item in items:
                name = item["name"]
                live = live_map.get(name, {})
                _, _, mode_str, sc = _resolve_layout_item_spec(
                    item, cfg_by_name.get(name), saved_cfg.get(name), live, fallback_rate="60"
                )
                pos_repr = f"[{int(round(item['x']))}, {int(round(item['y']))}]"
                text = _persist_driftwm_entry(
                    text,
                    name,
                    mode_str or None,
                    sc,
                    pos_repr,
                    update_mode=bool(item.get("resolution")),
                    update_scale=(item.get("scale") is not None),
                )
            config_file.write_text(text, encoding="utf-8")
        except Exception as e:
            sys.stderr.write(f"Warning: failed to update driftwm config.toml layout: {e}\n")

    _apply_wlr_randr_positions(items, env)
    try:
        subprocess.run(["driftwm", "msg", "action", "reload-config"], env=env, capture_output=True, timeout=2)
    except Exception:
        pass


def apply_power_driftwm(name, enabled, res, rate, scale_val, pos, env):
    flag = "--on" if enabled else "--off"
    sc = _normalize_scale(scale_val)
    if enabled:
        config_file = Path.home() / ".config" / "driftwm" / "config.toml"
        if config_file.exists():
            try:
                text = config_file.read_text(encoding="utf-8")
                mode_str = f"{res}@{rate}" if (res and rate) else (str(res) if res else None)
                pos_repr = f"[{int(pos[0])}, {int(pos[1])}]" if pos is not None else None
                text = _persist_driftwm_entry(text, name, mode_str, sc, pos_repr, update_mode=bool(res), update_scale=(scale_val is not None))
                config_file.write_text(text, encoding="utf-8")
            except Exception as e:
                sys.stderr.write(f"Warning: failed to update driftwm config.toml power: {e}\n")
    try:
        if enabled:
            cmd = ["wlr-randr", "--output", name, "--on", "--scale", str(sc)]
            if pos is not None:
                cmd.append(f"--pos={int(pos[0])},{int(pos[1])}")
            subprocess.run(cmd, env=env, capture_output=True, timeout=2)
            if res:
                _apply_wlr_randr(name, res, rate, sc, env, pos=pos)
            subprocess.run(["driftwm", "msg", "action", "reload-config"], env=env, capture_output=True, timeout=2)
        else:
            subprocess.run(["wlr-randr", "--output", name, flag], env=env, capture_output=True, timeout=2)
    except Exception:
        pass


# ---- Hyprland ----

def _hypr_existing_fields(text, name):
    esc_name = re.escape(name)
    pos_str = None
    mode_str = None
    scale_val = None
    disabled = False
    for _, _, blk in _find_hypr_spans(text):
        if re.search(rf'output\s*=\s*["\']{esc_name}["\']', blk):
            pm = re.search(r'position\s*=\s*["\']([^"\']+)["\']', blk)
            if pm:
                pos_str = pm.group(1)
            mm = re.search(r'mode\s*=\s*["\']([^"\']+)["\']', blk)
            if mm:
                mode_str = mm.group(1)
            sm = re.search(r'scale\s*=\s*([0-9.]+)', blk)
            if sm:
                scale_val = float(sm.group(1))
            dm = re.search(r'disabled\s*=\s*(true|false)', blk)
            if dm:
                disabled = (dm.group(1) == "true")
            break
    return mode_str, pos_str, scale_val, disabled


def _run_hyprctl_monitor(name, mode_str, pos_str, scale_val, env, disabled=None):
    safe_name = str(name).replace('"', '\\"')
    safe_mode = str(mode_str or "preferred").replace('"', '\\"')
    safe_pos = str(pos_str or "auto").replace('"', '\\"')
    fields = [
        f'output = "{safe_name}"',
        f'mode = "{safe_mode}"',
        f'position = "{safe_pos}"',
        f'scale = {scale_val}',
    ]
    if disabled is not None:
        fields.append(f'disabled = {"true" if disabled else "false"}')
    lua_cmd = "hl.monitor({ " + ", ".join(fields) + ' }); return "ok"'
    try:
        r = subprocess.run(["hyprctl", "eval", lua_cmd], env=env, capture_output=True, text=True, timeout=2)
        out_l = (r.stdout + r.stderr).strip().lower()
        if r.returncode == 0 and "ok" in out_l and "error" not in out_l and "unknown" not in out_l and "invalid" not in out_l:
            return True
    except Exception:
        pass
    try:
        spec = f"{name},disable" if disabled else f"{name},{mode_str or 'preferred'},{pos_str or 'auto'},{scale_val}"
        r = subprocess.run(["hyprctl", "keyword", "monitor", spec], env=env, capture_output=True, text=True, timeout=2)
        out_l = (r.stdout + r.stderr).strip().lower()
        return r.returncode == 0 and "unknown" not in out_l and "invalid" not in out_l and not out_l.startswith("err")
    except Exception:
        return False


def apply_hyprland(name, resolution, framerate, scale, env, x=None, y=None):
    explicit_mode = bool(resolution or framerate)
    live = _live_monitors_map(env).get(name, {})
    cfg_path = Path.home() / ".config" / "hypr" / "default" / "monitors.lua"
    existing = cfg_path.read_text(encoding="utf-8") if cfg_path.exists() else ""
    old_mode, old_pos, old_scale, old_disabled = _hypr_existing_fields(existing, name)
    is_disabled = (not live.get("active", True)) if live else old_disabled

    if explicit_mode:
        res, rate = _resolve_mode_for_monitor(resolution, framerate, live)
        rate_str = f"@{rate}" if rate else ""
        mode_str = f"{res}{rate_str}" if res else (old_mode or "preferred")
    else:
        saved_m = _saved_display_monitors().get(name, {})
        old_res, old_rate = _parse_mode_res_rate(old_mode)
        saved_res = str(saved_m["resolution"]) if saved_m.get("resolution") else None
        saved_rate = str(saved_m["framerate"]) if saved_m.get("framerate") else None
        if old_res or saved_res:
            res, rate = _resolve_mode_for_monitor(old_res or saved_res, old_rate or saved_rate, live)
            rate_str = f"@{rate}" if rate else ""
            mode_str = f"{res}{rate_str}" if res else (old_mode or "preferred")
        elif old_mode:
            mode_str = old_mode
        else:
            res, rate = _resolve_mode_for_monitor(None, None, live)
            rate_str = f"@{rate}" if rate else ""
            mode_str = f"{res}{rate_str}" if res else "preferred"

    scale_val = _normalize_scale(scale if scale is not None else (old_scale if old_scale is not None else live.get("scale", 1.0)))
    live_pos = f"{int(round(live['x']))}x{int(round(live['y']))}" if (live and live.get("active", True) and live.get("x") is not None and live.get("y") is not None) else None
    eff_old_pos = old_pos if (old_pos and old_pos != "auto") else None
    pos_str = f"{int(round(x))}x{int(round(y))}" if (x is not None and y is not None) else (eff_old_pos or live_pos or old_pos or "auto")

    if not _run_hyprctl_monitor(name, mode_str, pos_str, scale_val, env, disabled=True if is_disabled else None):
        pos = (int(round(x)), int(round(y))) if (x is not None and y is not None) else None
        _apply_wlr_randr(name, resolution if explicit_mode else None, framerate if explicit_mode else None, scale_val, env, pos=pos)

    try:
        cfg_path.parent.mkdir(parents=True, exist_ok=True)
        updated = _upsert_hypr_block(existing, name, mode_str, pos_str, scale_val, disabled=is_disabled)
        cfg_path.write_text(updated, encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"Warning: failed to write hyprland monitors.lua: {e}\n")


def apply_layout_hyprland(items, env, live_map):
    cfg_path = Path.home() / ".config" / "hypr" / "default" / "monitors.lua"
    saved_cfg = _saved_display_monitors()
    _, existing, cfg_entries = _load_compositor_config_entries("hyprland", saved_cfg)
    cfg_by_name = {e["name"]: e for e in cfg_entries}
    updated = existing

    for item in items:
        name = item["name"]
        live = live_map.get(name, {})
        _, _, _, old_disabled = _hypr_existing_fields(updated, name)
        is_disabled = (not live.get("active", True)) if live else old_disabled
        _, _, mode_str, sc = _resolve_layout_item_spec(item, cfg_by_name.get(name), saved_cfg.get(name), live)
        mode_str = mode_str or "preferred"
        pos_str = f"{int(round(item['x']))}x{int(round(item['y']))}"
        _run_hyprctl_monitor(name, mode_str, pos_str, sc, env, disabled=True if is_disabled else None)
        updated = _upsert_hypr_block(updated, name, mode_str, pos_str, sc, disabled=is_disabled)

    try:
        cfg_path.parent.mkdir(parents=True, exist_ok=True)
        cfg_path.write_text(updated, encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"Warning: failed to write hyprland monitors.lua layout: {e}\n")


def apply_power_hyprland(name, enabled, res, rate, scale_val, pos, env):
    cfg_path = Path.home() / ".config" / "hypr" / "default" / "monitors.lua"
    existing = cfg_path.read_text(encoding="utf-8") if cfg_path.exists() else ""
    old_mode, old_pos, old_scale, _ = _hypr_existing_fields(existing, name)
    live = _live_monitors_map(env).get(name, {})
    eff_res, eff_rate = _resolve_mode_for_monitor(res, rate, live)
    mode_str = f"{eff_res}@{eff_rate}" if (eff_res and eff_rate) else (old_mode or eff_res or "preferred")
    pos_str = f"{int(pos[0])}x{int(pos[1])}" if pos is not None else (old_pos or "auto")
    sc = _normalize_scale(scale_val if scale_val is not None else (old_scale or 1.0))

    _run_hyprctl_monitor(name, mode_str, pos_str, sc, env, disabled=(not enabled))
    try:
        cfg_path.parent.mkdir(parents=True, exist_ok=True)
        updated = _upsert_hypr_block(existing, name, mode_str, pos_str, sc, disabled=(not enabled))
        cfg_path.write_text(updated, encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"Warning: failed to write hyprland monitors.lua power: {e}\n")


# ---- Sway ----

def _sway_existing_fields(text, name):
    esc_name = re.escape(name)
    header_re = re.compile(r'^[ \t]*output\s+(?:"[^"]+"|\S+)\s*\{', re.MULTILINE)
    for _, _, blk in _find_brace_blocks(text, header_re):
        if re.match(rf'^[ \t]*output\s+"?{esc_name}"?\s*\{{', blk):
            pm = re.search(r'^\s*(?:position|pos)\s+(-?\d+)\s+(-?\d+)', blk, re.MULTILINE)
            pos = (int(pm.group(1)), int(pm.group(2))) if pm else None
            dis = bool(re.search(r'^\s*disable\b', blk, re.MULTILINE))
            return pos, dis
    return None, False


def _sway_existing_pos(text, name):
    pos, _ = _sway_existing_fields(text, name)
    return pos


def _persist_sway_text(existing, name, mode_str, scale_val, pos, disabled=False):
    esc_name = re.escape(name)
    header_re = re.compile(r'^[ \t]*output\s+(?:"[^"]+"|\S+)\s*\{', re.MULTILINE)
    mode_part = f"    mode {mode_str}\n" if mode_str else ""
    pos_part = f"    position {int(pos[0])} {int(pos[1])}\n" if pos is not None else ""
    dis_part = "    disable\n" if disabled else ""
    new_block = (
        f'output "{name}" {{\n'
        f'{dis_part}'
        f'{mode_part}'
        f'{pos_part}'
        f'    scale {scale_val}\n'
        f'    adaptive_sync off\n'
        f'    render_bit_depth 8\n'
        f'    allow_tearing no\n'
        f'}}\n'
    )
    updated, _ = _upsert_brace_block(
        existing,
        header_re,
        lambda b: bool(re.match(rf'^[ \t]*output\s+"?{esc_name}"?\s*\{{', b)),
        new_block,
        "# Autogenerated monitor configuration for Serpantinum",
    )
    return updated


def apply_sway(name, resolution, framerate, scale, env, x=None, y=None):
    explicit_mode = bool(resolution or framerate)
    live = _live_monitors_map(env).get(name, {})
    res = resolution or live.get("dimensions")
    rate = framerate or live.get("framerate")
    rate_str = f"@{rate}Hz" if rate else ""
    mode_str = f"{res}{rate_str}" if res else ""
    scale_val = _normalize_scale(scale)

    cfg_path = Path.home() / ".config" / "sway" / "default" / "monitors"
    existing = cfg_path.read_text(encoding="utf-8") if cfg_path.exists() else ""
    old_pos, old_disabled = _sway_existing_fields(existing, name)
    is_disabled = (not live.get("active", True)) if live else old_disabled
    pos = (int(round(x)), int(round(y))) if (x is not None and y is not None) else old_pos

    if explicit_mode and mode_str:
        try:
            subprocess.run(["swaymsg", "output", name, "mode", mode_str], env=env, capture_output=True, timeout=2)
        except Exception:
            pass
    if scale is not None:
        try:
            subprocess.run(["swaymsg", "output", name, "scale", str(scale_val)], env=env, capture_output=True, timeout=2)
        except Exception:
            pass
    if x is not None and y is not None:
        try:
            subprocess.run(["swaymsg", "output", name, "position", str(int(round(x))), str(int(round(y)))], env=env, capture_output=True, timeout=2)
        except Exception:
            pass

    try:
        cfg_path.parent.mkdir(parents=True, exist_ok=True)
        cfg_path.write_text(_persist_sway_text(existing, name, mode_str, scale_val, pos, disabled=is_disabled), encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"Warning: failed to write sway monitors config: {e}\n")


def apply_layout_sway(items, env, live_map):
    cfg_path = Path.home() / ".config" / "sway" / "default" / "monitors"
    saved_cfg = _saved_display_monitors()
    _, updated, cfg_entries = _load_compositor_config_entries("sway", saved_cfg)
    cfg_by_name = {e["name"]: e for e in cfg_entries}
    sway_cmds = []

    for item in items:
        name = item["name"]
        live = live_map.get(name, {})
        _, old_disabled = _sway_existing_fields(updated, name)
        is_disabled = (not live.get("active", True)) if live else old_disabled
        _, _, mode_str, sc = _resolve_layout_item_spec(
            item, cfg_by_name.get(name), saved_cfg.get(name), live, rate_suffix="Hz"
        )
        pos = (int(round(item["x"])), int(round(item["y"])))
        sway_cmds.append(f'output "{name}" position {pos[0]} {pos[1]}')
        updated = _persist_sway_text(updated, name, mode_str, sc, pos, disabled=is_disabled)

    if sway_cmds:
        try:
            subprocess.run(["swaymsg", " ; ".join(sway_cmds)], env=env, capture_output=True, timeout=3)
        except Exception:
            pass

    try:
        cfg_path.parent.mkdir(parents=True, exist_ok=True)
        cfg_path.write_text(updated, encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"Warning: failed to write sway monitors config layout: {e}\n")


def apply_power_sway(name, enabled, res, rate, scale_val, pos, env):
    cfg_path = Path.home() / ".config" / "sway" / "default" / "monitors"
    existing = cfg_path.read_text(encoding="utf-8") if cfg_path.exists() else ""
    old_pos, _ = _sway_existing_fields(existing, name)
    eff_pos = pos if pos is not None else old_pos
    mode_str = f"{res}@{rate}Hz" if (res and rate) else (res or "")
    sc = _normalize_scale(scale_val)

    try:
        cmds = [f'output "{name}" {"enable" if enabled else "disable"}']
        if enabled:
            if mode_str:
                cmds.append(f'output "{name}" mode {mode_str}')
            cmds.append(f'output "{name}" scale {sc}')
            if eff_pos is not None:
                cmds.append(f'output "{name}" position {int(eff_pos[0])} {int(eff_pos[1])}')
        subprocess.run(["swaymsg", " ; ".join(cmds)], env=env, capture_output=True, timeout=3)
    except Exception:
        pass

    try:
        cfg_path.parent.mkdir(parents=True, exist_ok=True)
        cfg_path.write_text(_persist_sway_text(existing, name, mode_str, sc, eff_pos, disabled=(not enabled)), encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"Warning: failed to write sway monitors config power: {e}\n")


# ---- Niri ----

def _niri_existing_fields(text, name):
    esc_name = re.escape(name)
    header_re = re.compile(r'^[ \t]*output\s+"[^"]+"\s*\{', re.MULTILINE)
    for _, _, blk in _find_brace_blocks(text, header_re):
        if re.match(rf'^[ \t]*output\s+"{esc_name}"\s*\{{', blk):
            pm = re.search(r'^\s*position\s+x=(-?\d+)\s+y=(-?\d+)', blk, re.MULTILINE)
            pos = (int(pm.group(1)), int(pm.group(2))) if pm else None
            off = bool(re.search(r'^\s*off\b', blk, re.MULTILINE))
            return pos, off
    return None, False


def _niri_existing_pos(text, name):
    pos, _ = _niri_existing_fields(text, name)
    return pos


def _persist_niri_text(existing, name, mode_str, scale_val, pos, disabled=False):
    esc_name = re.escape(name)
    header_re = re.compile(r'^[ \t]*output\s+"[^"]+"\s*\{', re.MULTILINE)
    off_line = "    off\n" if disabled else ""
    mode_line = f'    mode "{mode_str}"\n' if mode_str else ""
    pos_line = f'    position x={int(pos[0])} y={int(pos[1])}\n' if pos is not None else ""
    new_block = (
        f'output "{name}" {{\n'
        f'{off_line}'
        f'{mode_line}'
        f'    scale {scale_val}\n'
        f'{pos_line}'
        f'}}\n'
    )
    updated, _ = _upsert_brace_block(
        existing,
        header_re,
        lambda b: bool(re.match(rf'^[ \t]*output\s+"{esc_name}"\s*\{{', b)),
        new_block,
        "// Autogenerated monitors configuration for Serpantinum",
    )
    return updated


def apply_niri(name, resolution, framerate, scale, env, x=None, y=None):
    explicit_mode = bool(resolution or framerate)
    live = _live_monitors_map(env).get(name, {})
    res = resolution or live.get("dimensions")
    rate = framerate or live.get("framerate")
    rate_str = f"@{rate}" if rate else ""
    mode_str = f"{res}{rate_str}" if res else ""
    scale_val = _normalize_scale(scale)

    cfg_path = Path.home() / ".config" / "niri" / "default" / "monitors.kdl"
    existing = cfg_path.read_text(encoding="utf-8") if cfg_path.exists() else ""
    old_pos, old_disabled = _niri_existing_fields(existing, name)
    is_disabled = (not live.get("active", True)) if live else old_disabled
    pos = (int(round(x)), int(round(y))) if (x is not None and y is not None) else old_pos

    if explicit_mode and res:
        live_mode = f"{res}@{float(rate):.3f}" if rate else str(res)
        for mcmd in (
            ["niri", "msg", "output", name, "mode", live_mode],
            ["niri", "msg", "output", name, "mode", mode_str],
            ["niri", "msg", "output", name, "mode", str(res)],
        ):
            try:
                r = subprocess.run(mcmd, env=env, capture_output=True, timeout=2)
                if r.returncode == 0:
                    break
            except Exception:
                pass
    if scale is not None:
        try:
            subprocess.run(["niri", "msg", "output", name, "scale", str(scale_val)], env=env, capture_output=True, timeout=2)
        except Exception:
            pass
    if x is not None and y is not None:
        try:
            subprocess.run(["niri", "msg", "output", name, "position", "set", "--", str(int(round(x))), str(int(round(y)))], env=env, capture_output=True, timeout=2)
        except Exception:
            pass

    try:
        cfg_path.parent.mkdir(parents=True, exist_ok=True)
        cfg_path.write_text(_persist_niri_text(existing, name, mode_str, scale_val, pos, disabled=is_disabled), encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"Warning: failed to write niri monitors.kdl: {e}\n")


def apply_layout_niri(items, env, live_map):
    cfg_path = Path.home() / ".config" / "niri" / "default" / "monitors.kdl"
    saved_cfg = _saved_display_monitors()
    _, updated, cfg_entries = _load_compositor_config_entries("niri", saved_cfg)
    cfg_by_name = {e["name"]: e for e in cfg_entries}

    for item in items:
        name = item["name"]
        live = live_map.get(name, {})
        _, old_disabled = _niri_existing_fields(updated, name)
        is_disabled = (not live.get("active", True)) if live else old_disabled
        _, _, mode_str, sc = _resolve_layout_item_spec(item, cfg_by_name.get(name), saved_cfg.get(name), live)
        pos = (int(round(item["x"])), int(round(item["y"])))
        try:
            subprocess.run(["niri", "msg", "output", name, "position", "set", "--", str(pos[0]), str(pos[1])], env=env, capture_output=True, timeout=2)
        except Exception:
            pass
        updated = _persist_niri_text(updated, name, mode_str, sc, pos, disabled=is_disabled)

    try:
        cfg_path.parent.mkdir(parents=True, exist_ok=True)
        cfg_path.write_text(updated, encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"Warning: failed to write niri monitors.kdl layout: {e}\n")


def apply_power_niri(name, enabled, res, rate, scale_val, pos, env):
    cfg_path = Path.home() / ".config" / "niri" / "default" / "monitors.kdl"
    existing = cfg_path.read_text(encoding="utf-8") if cfg_path.exists() else ""
    old_pos, _ = _niri_existing_fields(existing, name)
    eff_pos = pos if pos is not None else old_pos
    mode_str = f"{res}@{rate}" if (res and rate) else (res or "")
    sc = _normalize_scale(scale_val)

    try:
        subprocess.run(["niri", "msg", "output", name, "on" if enabled else "off"], env=env, capture_output=True, timeout=2)
        if enabled:
            subprocess.run(["niri", "msg", "output", name, "scale", str(sc)], env=env, capture_output=True, timeout=2)
            if eff_pos is not None:
                subprocess.run(["niri", "msg", "output", name, "position", "set", "--", str(int(eff_pos[0])), str(int(eff_pos[1]))], env=env, capture_output=True, timeout=2)
    except Exception:
        pass

    try:
        cfg_path.parent.mkdir(parents=True, exist_ok=True)
        cfg_path.write_text(_persist_niri_text(existing, name, mode_str, sc, eff_pos, disabled=(not enabled)), encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"Warning: failed to write niri monitors.kdl power: {e}\n")


# ---- Mango ----

def _mango_existing_fields(text, name):
    esc_name = re.escape(name)
    line_re = re.compile(rf'^\s*(?:monitor_rule|monitor)\s*=(?:[^,\n]*,)?\s*(?:name:)?{esc_name}(?:,|$)', re.MULTILINE)
    m = line_re.search(text)
    if m:
        line_start = text.rfind("\n", 0, m.start()) + 1
        line_end = text.find("\n", m.start())
        line = text[line_start:len(text) if line_end == -1 else line_end]
        xm = re.search(r'(?:^|,)\s*x:(-?\d+)', line)
        ym = re.search(r'(?:^|,)\s*y:(-?\d+)', line)
        pos = (int(xm.group(1)), int(ym.group(1))) if (xm and ym) else None
        dis = bool(re.search(r'(?:^|,)\s*disable:1(?:,|$)', line))
        return pos, dis
    return None, False


def _mango_existing_pos(text, name):
    pos, _ = _mango_existing_fields(text, name)
    return pos


def _persist_mango_text(existing, name, res, rate, scale_val, pos, disabled=False):
    if abs(scale_val - round(scale_val)) < 1e-6:
        scale_fmt = int(round(scale_val))
    else:
        scale_fmt = scale_val

    rule_parts = [f"name:{name}"]
    if res and "x" in str(res):
        w, h = str(res).split("x", 1)
        rule_parts.extend([f"width:{w}", f"height:{h}"])
    if rate:
        rule_parts.append(f"refresh:{int(round(float(rate)))}")
    rule_parts.append(f"scale:{scale_fmt}")
    if pos is not None:
        rule_parts.extend([f"x:{int(pos[0])}", f"y:{int(pos[1])}"])
    if disabled:
        rule_parts.append("disable:1")
    new_line = "monitor_rule=" + ",".join(rule_parts)

    esc_name = re.escape(name)
    line_re = re.compile(rf'^\s*(?:monitor_rule|monitor)\s*=(?:[^,\n]*,)?\s*(?:name:)?{esc_name}(?:,|$)')
    out_lines = []
    replaced = False
    for line in existing.splitlines():
        if line_re.search(line):
            if not replaced:
                out_lines.append(new_line)
                replaced = True
            continue
        out_lines.append(line)

    if not out_lines:
        out_lines = ["# Autogenerated monitor configuration for Serpantinum", new_line]
    elif not replaced:
        out_lines.append(new_line)

    return "\n".join(out_lines).rstrip() + "\n"


def apply_mango(name, resolution, framerate, scale, env, x=None, y=None):
    explicit_mode = bool(resolution or framerate)
    scale_val = _normalize_scale(scale)
    live = _live_monitors_map(env).get(name, {})
    cfg_path = Path.home() / ".config" / "mango" / "default" / "monitors.conf"
    existing = cfg_path.read_text(encoding="utf-8") if cfg_path.exists() else ""

    old_pos, old_disabled = _mango_existing_fields(existing, name)
    is_disabled = (not live.get("active", True)) if live else old_disabled
    pos = (int(round(x)), int(round(y))) if (x is not None and y is not None) else old_pos
    _apply_wlr_randr(name, resolution if explicit_mode else None, framerate if explicit_mode else None, scale_val, env, pos=(int(round(x)), int(round(y))) if (x is not None and y is not None) else None)

    res = resolution or live.get("dimensions")
    rate = framerate or live.get("framerate")
    try:
        cfg_path.parent.mkdir(parents=True, exist_ok=True)
        cfg_path.write_text(_persist_mango_text(existing, name, res, rate, scale_val, pos, disabled=is_disabled), encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"Warning: failed to write mango monitors.conf: {e}\n")


def apply_layout_mango(items, env, live_map):
    _apply_wlr_randr_positions(items, env)
    cfg_path = Path.home() / ".config" / "mango" / "default" / "monitors.conf"
    saved_cfg = _saved_display_monitors()
    _, updated, cfg_entries = _load_compositor_config_entries("mango", saved_cfg)
    cfg_by_name = {e["name"]: e for e in cfg_entries}
    for item in items:
        name = item["name"]
        live = live_map.get(name, {})
        _, old_disabled = _mango_existing_fields(updated, name)
        is_disabled = (not live.get("active", True)) if live else old_disabled
        res, rate, _, sc = _resolve_layout_item_spec(item, cfg_by_name.get(name), saved_cfg.get(name), live)
        pos = (int(round(item["x"])), int(round(item["y"])))
        updated = _persist_mango_text(updated, name, res, rate, sc, pos, disabled=is_disabled)
    try:
        cfg_path.parent.mkdir(parents=True, exist_ok=True)
        cfg_path.write_text(updated, encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"Warning: failed to write mango monitors.conf layout: {e}\n")


def apply_power_mango(name, enabled, res, rate, scale_val, pos, env):
    cfg_path = Path.home() / ".config" / "mango" / "default" / "monitors.conf"
    existing = cfg_path.read_text(encoding="utf-8") if cfg_path.exists() else ""
    old_pos, _ = _mango_existing_fields(existing, name)
    eff_pos = pos if pos is not None else old_pos
    sc = _normalize_scale(scale_val)

    wlr_ok = False
    try:
        cmd = ["wlr-randr", "--output", name, "--on" if enabled else "--off"]
        if enabled:
            cmd.extend(["--scale", str(sc)])
            if eff_pos is not None:
                cmd.append(f"--pos={int(eff_pos[0])},{int(eff_pos[1])}")
        r = subprocess.run(cmd, env=env, capture_output=True, timeout=2)
        wlr_ok = (r.returncode == 0)
    except Exception:
        pass
    if not wlr_ok:
        try:
            subprocess.run(["mmsg", "dispatch", f"{'enable_monitor' if enabled else 'disable_monitor'},{name}"], env=env, capture_output=True, timeout=2)
        except Exception:
            pass

    try:
        cfg_path.parent.mkdir(parents=True, exist_ok=True)
        cfg_path.write_text(_persist_mango_text(existing, name, res, rate, sc, eff_pos, disabled=(not enabled)), encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"Warning: failed to write mango monitors.conf power: {e}\n")


# ---- Umbriel ----

def _persist_umbriel_text(existing, name, mode_str, scale_val, pos, enabled=None):
    esc_name = re.escape(name)
    header_re = re.compile(rf'^\[output\.(?:"{esc_name}"|{esc_name})\]\s*$')
    lines = existing.splitlines()

    existing_mode = ""
    existing_pos = None
    existing_enabled = True
    i = 0
    while i < len(lines):
        if header_re.match(lines[i].strip()):
            j = i + 1
            while j < len(lines) and not lines[j].strip().startswith("["):
                m_mode = re.match(r'^\s*mode\s*=\s*"([^"]*)"', lines[j])
                if m_mode:
                    existing_mode = m_mode.group(1)
                m_pos = re.match(r'^\s*position\s*=\s*\[\s*(-?\d+)\s*,\s*(-?\d+)\s*\]', lines[j])
                if m_pos:
                    existing_pos = (int(m_pos.group(1)), int(m_pos.group(2)))
                if re.match(r'^\s*enabled\s*=\s*false\b', lines[j]):
                    existing_enabled = False
                elif re.match(r'^\s*enabled\s*=\s*true\b', lines[j]):
                    existing_enabled = True
                j += 1
            break
        i += 1

    eff_mode = mode_str or existing_mode
    eff_pos = pos if pos is not None else existing_pos
    eff_enabled = existing_enabled if enabled is None else bool(enabled)
    block_lines = [f'[output."{name}"]']
    if not eff_enabled:
        block_lines.append("enabled = false")
    if eff_mode:
        block_lines.append(f'mode = "{eff_mode}"')
    block_lines.append(f"scale = {scale_val}")
    if eff_pos is not None:
        block_lines.append(f"position = [{eff_pos[0]}, {eff_pos[1]}]")
    block_lines.extend([
        "direct_scanout = false",
        'hdr = "off"',
        'vrr = "disabled"',
        "bit_depth = 8",
        "tearing = false",
    ])

    out_lines = []
    i = 0
    replaced = False
    while i < len(lines):
        if header_re.match(lines[i].strip()):
            i += 1
            while i < len(lines) and not lines[i].strip().startswith("["):
                i += 1
            if not replaced:
                out_lines.extend(block_lines)
                replaced = True
            continue
        out_lines.append(lines[i])
        i += 1

    if not out_lines:
        out_lines = ["# Autogenerated monitor configuration for Serpantinum", ""] + block_lines
    elif not replaced:
        if out_lines and out_lines[-1].strip():
            out_lines.append("")
        out_lines.extend(block_lines)
    return "\n".join(out_lines).rstrip() + "\n"


def apply_umbriel(name, resolution, framerate, scale, env, x=None, y=None):
    explicit_mode = bool(resolution or framerate)
    live = _live_monitors_map(env).get(name, {})
    res = resolution or live.get("dimensions")
    rate = framerate or live.get("framerate")
    mode_str = f"{res}@{rate}" if rate and res else (res or "")
    scale_val = _normalize_scale(scale)
    pos = (int(round(x)), int(round(y))) if (x is not None and y is not None) else None
    is_enabled = live.get("active", True) if live else None

    live_applied = False
    try:
        if explicit_mode and mode_str:
            r1 = subprocess.run(["umbriel", "config", "set", f'output."{name}".mode', mode_str], env=env, capture_output=True, timeout=2)
            live_applied = (r1.returncode == 0)
        if scale is not None:
            r2 = subprocess.run(["umbriel", "config", "set", f'output."{name}".scale', str(scale_val)], env=env, capture_output=True, timeout=2)
            live_applied = live_applied or (r2.returncode == 0)
        if pos is not None:
            r3 = subprocess.run(["umbriel", "config", "set", f'output."{name}".position', f"[{pos[0]}, {pos[1]}]"], env=env, capture_output=True, timeout=2)
            live_applied = live_applied or (r3.returncode == 0)
    except Exception:
        pass

    if not live_applied:
        _apply_wlr_randr(name, resolution if explicit_mode else None, framerate if explicit_mode else None, scale_val, env, pos=pos)

    cfg_path = Path.home() / ".config" / "umbriel" / "config" / "monitors.toml"
    try:
        cfg_path.parent.mkdir(parents=True, exist_ok=True)
        existing = cfg_path.read_text(encoding="utf-8") if cfg_path.exists() else ""
        cfg_path.write_text(_persist_umbriel_text(existing, name, mode_str, scale_val, pos, enabled=is_enabled), encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"Warning: failed to write umbriel monitors.toml: {e}\n")


def apply_layout_umbriel(items, env, live_map):
    fallback_items = []
    for item in items:
        name = item["name"]
        pos = (int(round(item["x"])), int(round(item["y"])))
        ok = False
        try:
            r = subprocess.run(["umbriel", "config", "set", f'output."{name}".position', f"[{pos[0]}, {pos[1]}]"], env=env, capture_output=True, timeout=2)
            ok = (r.returncode == 0)
        except Exception:
            pass
        if not ok:
            fallback_items.append(item)
    if fallback_items:
        _apply_wlr_randr_positions(fallback_items, env)

    cfg_path = Path.home() / ".config" / "umbriel" / "config" / "monitors.toml"
    try:
        cfg_path.parent.mkdir(parents=True, exist_ok=True)
        saved_cfg = _saved_display_monitors()
        _, updated, cfg_entries = _load_compositor_config_entries("umbriel", saved_cfg)
        cfg_by_name = {e["name"]: e for e in cfg_entries}
        for item in items:
            name = item["name"]
            live = live_map.get(name, {})
            _, _, mode_str, sc = _resolve_layout_item_spec(item, cfg_by_name.get(name), saved_cfg.get(name), live)
            pos = (int(round(item["x"])), int(round(item["y"])))
            is_enabled = live.get("active", True) if live else None
            updated = _persist_umbriel_text(updated, name, mode_str, sc, pos, enabled=is_enabled)
        cfg_path.write_text(updated, encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"Warning: failed to write umbriel monitors.toml layout: {e}\n")


def apply_power_umbriel(name, enabled, res, rate, scale_val, pos, env):
    mode_str = f"{res}@{rate}" if (res and rate) else (res or "")
    sc = _normalize_scale(scale_val)
    try:
        subprocess.run(["umbriel", "config", "set", f'output."{name}".enabled', "true" if enabled else "false"], env=env, capture_output=True, timeout=2)
        if enabled:
            subprocess.run(["umbriel", "msg", "output-enable", name], env=env, capture_output=True, timeout=2)
            if mode_str:
                subprocess.run(["umbriel", "config", "set", f'output."{name}".mode', mode_str], env=env, capture_output=True, timeout=2)
            subprocess.run(["umbriel", "config", "set", f'output."{name}".scale', str(sc)], env=env, capture_output=True, timeout=2)
            if pos is not None:
                subprocess.run(["umbriel", "config", "set", f'output."{name}".position', f"[{int(pos[0])}, {int(pos[1])}]"], env=env, capture_output=True, timeout=2)
        else:
            r = subprocess.run(["umbriel", "msg", "output-disable", name], env=env, capture_output=True, timeout=2)
            if r.returncode != 0:
                subprocess.run(["wlr-randr", "--output", name, "--off"], env=env, capture_output=True, timeout=2)
    except Exception:
        pass

    cfg_path = Path.home() / ".config" / "umbriel" / "config" / "monitors.toml"
    try:
        cfg_path.parent.mkdir(parents=True, exist_ok=True)
        existing = cfg_path.read_text(encoding="utf-8") if cfg_path.exists() else ""
        cfg_path.write_text(_persist_umbriel_text(existing, name, mode_str, sc, pos, enabled=enabled), encoding="utf-8")
    except Exception as e:
        sys.stderr.write(f"Warning: failed to write umbriel monitors.toml power: {e}\n")


# ---- Generic ----

def apply_generic(name, resolution, framerate, scale, env, x=None, y=None):
    pos = (int(round(x)), int(round(y))) if (x is not None and y is not None) else None
    _apply_wlr_randr(name, resolution, framerate, _normalize_scale(scale), env, pos=pos)


def apply_layout_generic(items, env, _live_map):
    _apply_wlr_randr_positions(items, env)


def apply_power_generic(name, enabled, res, rate, scale_val, pos, env):
    try:
        cmd = ["wlr-randr", "--output", name, "--on" if enabled else "--off"]
        if enabled:
            cmd.extend(["--scale", str(_normalize_scale(scale_val))])
            if pos is not None:
                cmd.append(f"--pos={int(pos[0])},{int(pos[1])}")
        subprocess.run(cmd, env=env, capture_output=True, timeout=2)
    except Exception:
        pass


_SET_HANDLERS = {
    "driftwm": apply_driftwm,
    "hyprland": apply_hyprland,
    "sway": apply_sway,
    "niri": apply_niri,
    "mango": apply_mango,
    "umbriel": apply_umbriel,
}

_LAYOUT_HANDLERS = {
    "driftwm": apply_layout_driftwm,
    "hyprland": apply_layout_hyprland,
    "sway": apply_layout_sway,
    "niri": apply_layout_niri,
    "mango": apply_layout_mango,
    "umbriel": apply_layout_umbriel,
}

_POWER_HANDLERS = {
    "driftwm": apply_power_driftwm,
    "hyprland": apply_power_hyprland,
    "sway": apply_power_sway,
    "niri": apply_power_niri,
    "mango": apply_power_mango,
    "umbriel": apply_power_umbriel,
}


def _saved_display_monitors():
    settings_env = os.environ.get("QS_SETTINGS")
    settings_path = Path(settings_env) if settings_env else (Path.home() / ".config" / "serpantinum" / "settings.json")
    data = _read_settings_with_backup(settings_path)
    mons = data.get("display", {}).get("monitors", {}) if isinstance(data.get("display"), dict) else {}
    return mons if isinstance(mons, dict) else {}


def _load_compositor_config_entries(comp, saved_cfg):
    """Parse configured monitor entries for the requested compositor."""
    cfg_root = Path.home() / ".config"
    entries = []

    if comp == "hyprland":
        cfg_path = cfg_root / "hypr" / "default" / "monitors.lua"
        if not cfg_path.is_file():
            return cfg_path, "", entries
        text = cfg_path.read_text(encoding="utf-8")
        for _, _, blk in _find_hypr_spans(text):
            om = re.search(r'output\s*=\s*["\']([^"\']*)["\']', blk)
            name = om.group(1).strip() if om else ""
            if not name:
                continue
            mm = re.search(r'mode\s*=\s*["\']([^"\']+)["\']', blk)
            pm = re.search(r'position\s*=\s*["\']([^"\']+)["\']', blk)
            sm = re.search(r'scale\s*=\s*([0-9.]+)', blk)
            dm = re.search(r'disabled\s*=\s*(true|false)', blk)
            mode_str = mm.group(1) if mm else ""
            res, rate = _parse_mode_res_rate(mode_str)
            saved_m = saved_cfg.get(name, {}) if isinstance(saved_cfg.get(name), dict) else {}
            eff_res = res or (str(saved_m["resolution"]) if saved_m.get("resolution") else None)
            entries.append({
                "name": name,
                "mode": mode_str,
                "res": eff_res,
                "rate": rate,
                "pos": _parse_pos_pair(pm.group(1) if pm else ""),
                "scale": _normalize_scale(float(sm.group(1)) if sm else saved_m.get("scale", 1.0)),
                "disabled": bool(dm and dm.group(1) == "true"),
                "mirror": bool(re.search(r'\bmirror\s*=', blk)),
            })
        return cfg_path, text, entries

    if comp == "sway":
        cfg_path = cfg_root / "sway" / "default" / "monitors"
        if not cfg_path.is_file():
            return cfg_path, "", entries
        text = cfg_path.read_text(encoding="utf-8")
        header_re = re.compile(r'^[ \t]*output\s+(?:"([^"]+)"|(\S+))\s*\{', re.MULTILINE)
        for _, _, blk in _find_brace_blocks(text, header_re):
            hm = header_re.match(blk)
            name = (hm.group(1) or hm.group(2) or "").strip() if hm else ""
            if not name or name == "*":
                continue
            mm = re.search(r'^\s*mode\s+(\S+)', blk, re.MULTILINE)
            pm = re.search(r'^\s*(?:position|pos)\s+(-?\d+)\s+(-?\d+)', blk, re.MULTILINE)
            sm = re.search(r'^\s*scale\s+([0-9.]+)', blk, re.MULTILINE)
            mode_str = mm.group(1) if mm else ""
            res, rate = _parse_mode_res_rate(mode_str)
            saved_m = saved_cfg.get(name, {}) if isinstance(saved_cfg.get(name), dict) else {}
            entries.append({
                "name": name,
                "mode": mode_str,
                "res": res or (str(saved_m["resolution"]) if saved_m.get("resolution") else None),
                "rate": rate,
                "pos": (int(pm.group(1)), int(pm.group(2))) if pm else None,
                "scale": _normalize_scale(float(sm.group(1)) if sm else saved_m.get("scale", 1.0)),
                "disabled": bool(re.search(r'^\s*disable\b', blk, re.MULTILINE)),
                "mirror": False,
            })
        return cfg_path, text, entries

    if comp == "niri":
        cfg_path = cfg_root / "niri" / "default" / "monitors.kdl"
        if not cfg_path.is_file():
            return cfg_path, "", entries
        text = cfg_path.read_text(encoding="utf-8")
        header_re = re.compile(r'^[ \t]*output\s+"([^"]+)"\s*\{', re.MULTILINE)
        for _, _, blk in _find_brace_blocks(text, header_re):
            hm = header_re.match(blk)
            name = hm.group(1).strip() if hm else ""
            if not name:
                continue
            mm = re.search(r'^\s*mode\s+"([^"]+)"', blk, re.MULTILINE)
            pm = re.search(r'^\s*position\s+x=(-?\d+)\s+y=(-?\d+)', blk, re.MULTILINE)
            sm = re.search(r'^\s*scale\s+([0-9.]+)', blk, re.MULTILINE)
            mode_str = mm.group(1) if mm else ""
            res, rate = _parse_mode_res_rate(mode_str)
            saved_m = saved_cfg.get(name, {}) if isinstance(saved_cfg.get(name), dict) else {}
            entries.append({
                "name": name,
                "mode": mode_str,
                "res": res or (str(saved_m["resolution"]) if saved_m.get("resolution") else None),
                "rate": rate,
                "pos": (int(pm.group(1)), int(pm.group(2))) if pm else None,
                "scale": _normalize_scale(float(sm.group(1)) if sm else saved_m.get("scale", 1.0)),
                "disabled": bool(re.search(r'^\s*off\b', blk, re.MULTILINE)),
                "mirror": False,
            })
        return cfg_path, text, entries

    if comp == "mango":
        cfg_path = cfg_root / "mango" / "default" / "monitors.conf"
        if not cfg_path.is_file():
            return cfg_path, "", entries
        text = cfg_path.read_text(encoding="utf-8")
        for line in text.splitlines():
            if not re.match(r'^\s*(?:monitor_rule|monitor)\s*=', line):
                continue
            nm = re.search(r'(?:^|,|=)\s*(?:name:)?([A-Za-z0-9_.-]+)(?:,|$)', line)
            if not nm:
                continue
            name = nm.group(1)
            wm = re.search(r'(?:^|,)\s*width:(\d+)', line)
            hm = re.search(r'(?:^|,)\s*height:(\d+)', line)
            rm = re.search(r'(?:^|,)\s*refresh:([0-9.]+)', line)
            sm = re.search(r'(?:^|,)\s*scale:([0-9.]+)', line)
            xm = re.search(r'(?:^|,)\s*x:(-?\d+)', line)
            ym = re.search(r'(?:^|,)\s*y:(-?\d+)', line)
            saved_m = saved_cfg.get(name, {}) if isinstance(saved_cfg.get(name), dict) else {}
            res = f"{wm.group(1)}x{hm.group(1)}" if (wm and hm) else (str(saved_m["resolution"]) if saved_m.get("resolution") else None)
            rate = str(int(round(float(rm.group(1))))) if rm else None
            entries.append({
                "name": name,
                "mode": f"{res}@{rate}" if (res and rate) else (res or ""),
                "res": res,
                "rate": rate,
                "pos": (int(xm.group(1)), int(ym.group(1))) if (xm and ym) else None,
                "scale": _normalize_scale(float(sm.group(1)) if sm else saved_m.get("scale", 1.0)),
                "disabled": bool(re.search(r'(?:^|,)\s*disable:1(?:,|$)', line)),
                "mirror": False,
            })
        return cfg_path, text, entries

    if comp == "driftwm":
        cfg_path = cfg_root / "driftwm" / "config.toml"
        if not cfg_path.is_file():
            return cfg_path, "", entries
        text = cfg_path.read_text(encoding="utf-8")
        for blk in re.findall(r'(\[\[outputs\]\](?:(?!\n\[).)*)', text, re.DOTALL):
            nm = re.search(r'(?m)^\s*name\s*=\s*"([^"]+)"', blk)
            if not nm:
                continue
            name = nm.group(1)
            mm = re.search(r'(?m)^\s*mode\s*=\s*"([^"]+)"', blk)
            sm = re.search(r'(?m)^\s*scale\s*=\s*([0-9.]+)', blk)
            pm = re.search(r'(?m)^\s*position\s*=\s*\[\s*(-?\d+)\s*,\s*(-?\d+)\s*\]', blk)
            mode_str = mm.group(1) if mm else ""
            res, rate = _parse_mode_res_rate(mode_str)
            saved_m = saved_cfg.get(name, {}) if isinstance(saved_cfg.get(name), dict) else {}
            entries.append({
                "name": name,
                "mode": mode_str,
                "res": res or (str(saved_m["resolution"]) if saved_m.get("resolution") else None),
                "rate": rate,
                "pos": (int(pm.group(1)), int(pm.group(2))) if pm else None,
                "scale": _normalize_scale(float(sm.group(1)) if sm else saved_m.get("scale", 1.0)),
                "disabled": False,
                "mirror": False,
            })
        return cfg_path, text, entries

    if comp == "umbriel":
        cfg_path = cfg_root / "umbriel" / "config" / "monitors.toml"
        if not cfg_path.is_file():
            return cfg_path, "", entries
        text = cfg_path.read_text(encoding="utf-8")
        lines = text.splitlines()
        cur_name = None
        cur_data = {}

        def _flush_umb():
            if not cur_name:
                return
            saved_m = saved_cfg.get(cur_name, {}) if isinstance(saved_cfg.get(cur_name), dict) else {}
            mode_str = cur_data.get("mode", "")
            res, rate = _parse_mode_res_rate(mode_str)
            entries.append({
                "name": cur_name,
                "mode": mode_str,
                "res": res or (str(saved_m["resolution"]) if saved_m.get("resolution") else None),
                "rate": rate,
                "pos": cur_data.get("pos"),
                "scale": _normalize_scale(cur_data.get("scale", saved_m.get("scale", 1.0))),
                "disabled": cur_data.get("disabled", False),
                "mirror": False,
            })

        for line in lines:
            st = line.strip()
            mh = re.match(r'^\[output\.(?:"([^"]+)"|([A-Za-z0-9_.-]+))\]\s*$', st)
            if mh:
                _flush_umb()
                cur_name = mh.group(1) or mh.group(2)
                cur_data = {}
                continue
            if st.startswith("["):
                _flush_umb()
                cur_name = None
                cur_data = {}
                continue
            if cur_name:
                if re.match(r'^enabled\s*=\s*false\b', st):
                    cur_data["disabled"] = True
                mm = re.match(r'^mode\s*=\s*"([^"]+)"', st)
                if mm:
                    cur_data["mode"] = mm.group(1)
                pm = re.match(r'^position\s*=\s*\[\s*(-?\d+)\s*,\s*(-?\d+)\s*\]', st)
                if pm:
                    cur_data["pos"] = (int(pm.group(1)), int(pm.group(2)))
                sm = re.match(r'^scale\s*=\s*([0-9.]+)', st)
                if sm:
                    cur_data["scale"] = float(sm.group(1))
        _flush_umb()
        return cfg_path, text, entries

    return None, "", entries


def _rewrite_compositor_overlaps(comp, cfg_path, text, entries, moved):
    updated = text
    by_name = {e["name"]: e for e in entries}
    for name, pos in moved.items():
        e = by_name.get(name)
        if not e:
            continue
        mode_str = e.get("mode") or "preferred"
        sc = e.get("scale", 1.0)
        disabled = bool(e.get("disabled", False))
        if comp == "hyprland":
            updated = _upsert_hypr_block(updated, name, mode_str, f"{pos[0]}x{pos[1]}", sc, disabled=disabled)
        elif comp == "sway":
            updated = _persist_sway_text(updated, name, mode_str, sc, pos, disabled=disabled)
        elif comp == "niri":
            updated = _persist_niri_text(updated, name, mode_str, sc, pos, disabled=disabled)
        elif comp == "mango":
            updated = _persist_mango_text(updated, name, e.get("res"), e.get("rate"), sc, pos, disabled=disabled)
        elif comp == "driftwm":
            updated = _persist_driftwm_entry(updated, name, mode_str if e.get("mode") else None, sc, f"[{pos[0]}, {pos[1]}]", update_mode=bool(e.get("mode")), update_scale=False)
        elif comp == "umbriel":
            updated = _persist_umbriel_text(updated, name, e.get("mode", ""), sc, pos, enabled=(not disabled))

    if updated != text and cfg_path is not None:
        cfg_path.write_text(updated, encoding="utf-8")
        return True
    return False


def repair_monitors(env=None, comp_override=None, apply_live=False):
    """Repair overlapping saved monitor layouts across compositor configs/settings and optionally sync live outputs."""
    if env is None:
        env = _resolve_env()
    saved_cfg = _saved_display_monitors()

    repaired_configs = {}
    parsed_by_comp = {}
    for comp in ("hyprland", "sway", "niri", "mango", "driftwm", "umbriel"):
        cfg_path, text, entries = _load_compositor_config_entries(comp, saved_cfg)
        if not entries:
            continue
        moved = _resolve_overlaps_in_entries(entries)
        if moved:
            if _rewrite_compositor_overlaps(comp, cfg_path, text, entries, moved):
                repaired_configs[comp] = {n: list(p) for n, p in moved.items()}
            for entry in entries:
                if entry["name"] in moved:
                    entry["pos"] = moved[entry["name"]]
        parsed_by_comp[comp] = entries

    # Repair overlapping enabled entries stored in settings.json itself
    settings_entries = []
    for name, cfg in saved_cfg.items():
        if not isinstance(cfg, dict):
            continue
        if cfg.get("powerEnabled") is False:
            continue
        if cfg.get("x") is None or cfg.get("y") is None:
            continue
        settings_entries.append({
            "name": name,
            "res": str(cfg["resolution"]) if cfg.get("resolution") else None,
            "scale": _normalize_scale(cfg.get("scale", 1.0)),
            "pos": (int(round(cfg["x"])), int(round(cfg["y"]))),
            "disabled": False,
            "mirror": False,
        })
    settings_moved = _resolve_overlaps_in_entries(settings_entries)

    target_comp = (comp_override or detect_compositor(env)).lower()
    settings_patches = {}
    for name, (nx, ny) in settings_moved.items():
        settings_patches[name] = {"name": name, "x": nx, "y": ny}
    for comp_name, comp_moved in repaired_configs.items():
        if comp_name == target_comp:
            continue
        for name, (nx, ny) in comp_moved.items():
            settings_patches.setdefault(name, {"name": name, "x": nx, "y": ny})
    for name, (nx, ny) in (repaired_configs.get(target_comp) or {}).items():
        settings_patches[name] = {"name": name, "x": nx, "y": ny}
    if settings_patches:
        update_serpantinum_settings_batch(list(settings_patches.values()))

    applied_outputs = []
    if apply_live and target_comp != "generic":
        live_map = _live_monitors_map(env)
        entries = parsed_by_comp.get(target_comp, [])
        # Build targets from active compositor config merged with saved display settings
        by_name = {e["name"]: e for e in entries}
        comp_moved_names = set((repaired_configs.get(target_comp) or {}).keys())
        planned = []
        live_targets = []
        for name, live in live_map.items():
            if not live.get("active", True):
                continue
            cfg_e = by_name.get(name)
            if cfg_e and cfg_e.get("disabled"):
                continue
            if cfg_e and cfg_e.get("mirror"):
                continue

            saved_m = saved_cfg.get(name, {}) if isinstance(saved_cfg.get(name), dict) else {}
            cfg_res = (cfg_e.get("res") if cfg_e else None) or (str(saved_m["resolution"]) if saved_m.get("resolution") else None)
            cfg_rate = cfg_e.get("rate") if cfg_e else None
            if not cfg_rate and saved_m.get("framerate"):
                _, cfg_rate = _parse_mode_res_rate(f"1920x1080@{saved_m['framerate']}")
            eff_res, eff_rate = _resolve_mode_for_monitor(cfg_res, cfg_rate, live)

            cfg_pos = cfg_e.get("pos") if cfg_e else None
            if cfg_pos is None and saved_m.get("x") is not None and saved_m.get("y") is not None:
                cfg_pos = (int(round(saved_m["x"])), int(round(saved_m["y"])))

            cfg_scale = cfg_e.get("scale") if (cfg_e and cfg_e.get("scale") is not None) else (
                _normalize_scale(saved_m["scale"]) if saved_m.get("scale") is not None else live.get("scale", 1.0)
            )

            live_res = live.get("dimensions")
            try:
                live_rate = int(round(float(live.get("framerate", 60))))
            except (TypeError, ValueError):
                live_rate = 60
            avail_map = live.get("resolutions_map") or live.get("resolutionRates") or {}
            can_apply_mode = bool(eff_res) and (not avail_map or eff_res in avail_map)
            actual_res = eff_res if (can_apply_mode and eff_res) else live_res
            try:
                eff_rate_int = int(round(float(eff_rate))) if eff_rate else live_rate
            except (TypeError, ValueError):
                eff_rate_int = live_rate
            live_pos = (int(round(live.get("x", 0))), int(round(live.get("y", 0))))
            live_scale = float(live.get("scale", 1.0) or 1.0)
            base_pos = cfg_pos if cfg_pos is not None else live_pos

            live_targets.append({
                "name": name,
                "res": actual_res,
                "scale": _normalize_scale(cfg_scale),
                "pos": base_pos,
                "transform": live.get("transform", "normal"),
                "disabled": False,
                "mirror": False,
            })
            planned.append({
                "name": name,
                "eff_res": eff_res,
                "eff_rate": eff_rate,
                "eff_rate_int": eff_rate_int,
                "can_apply_mode": can_apply_mode,
                "cfg_pos": cfg_pos,
                "cfg_scale": cfg_scale,
                "live_res": live_res,
                "live_rate": live_rate,
                "live_pos": live_pos,
                "live_scale": live_scale,
                "base_pos": base_pos,
            })

        live_moved = _resolve_overlaps_in_entries(live_targets)
        apply_items = []
        for item in planned:
            name = item["name"]
            target_pos = live_moved.get(name, item["base_pos"])
            needs_mode = bool(
                item["can_apply_mode"]
                and item["eff_res"]
                and (item["eff_res"] != item["live_res"] or (item["eff_rate"] and abs(item["eff_rate_int"] - item["live_rate"]) > 1))
            )
            needs_pos = bool(
                target_pos != item["live_pos"]
                or name in comp_moved_names
                or (item["cfg_pos"] is not None and item["cfg_pos"] != item["live_pos"])
            )
            needs_scale = abs(float(item["cfg_scale"]) - item["live_scale"]) > 0.01

            if needs_mode or needs_pos or needs_scale:
                res_to_use = item["eff_res"] if item["can_apply_mode"] else None
                rate_to_use = item["eff_rate"] if (item["can_apply_mode"] and item["eff_res"]) else None
                apply_items.append((name, res_to_use, rate_to_use, _normalize_scale(item["cfg_scale"]), target_pos))

        # Apply outputs moving further right/down before resizing outputs to avoid transient overlap
        apply_items.sort(key=lambda item: (item[4][0], item[4][1]), reverse=True)
        handler = _SET_HANDLERS.get(target_comp, apply_generic)
        for name, res_v, rate_v, scale_v, (px, py) in apply_items:
            handler(name, res_v, rate_v, scale_v, env, x=px, y=py)
            applied_outputs.append(name)

    return {
        "success": True,
        "compositor": target_comp,
        "repaired_configs": repaired_configs,
        "repaired_settings": {n: list(p) for n, p in settings_moved.items()},
        "applied_outputs": applied_outputs,
    }


def _is_internal_panel(name):
    return str(name or "").strip().lower().startswith(("edp-", "lvds-", "dsi-"))


def _is_virtual_output(name):
    return str(name or "").strip().lower().startswith(("headless-", "vdisp-", "wl-", "x11-", "virtual-"))


def _sort_output_key(name):
    if monitor_sort_key is not None:
        return monitor_sort_key(name)
    return (str(name or "").lower(),)


def _pick_recovery_candidate(candidates, saved_cfg):
    def _rank(m):
        name = m["name"]
        saved_m = saved_cfg.get(name, {}) if isinstance(saved_cfg.get(name), dict) else {}
        px = saved_m.get("x", m.get("x", 0))
        py = saved_m.get("y", m.get("y", 0))
        is_origin = (px == 0 and py == 0)
        return (
            0 if _is_internal_panel(name) else 1,
            0 if is_origin else 1,
            _sort_output_key(name),
        )
    return min(candidates, key=_rank)


def _resolve_recovery_params(candidate, saved_cfg):
    name = candidate["name"]
    saved_m = saved_cfg.get(name, {}) if isinstance(saved_cfg.get(name), dict) else {}
    avail_res = [str(r) for r in (candidate.get("resolutions") or candidate.get("modes") or []) if r]
    rates_map = candidate.get("resolutionRates") or candidate.get("resolutions_map") or {}

    saved_res = str(saved_m["resolution"]) if saved_m.get("resolution") else None
    live_res = str(candidate["dimensions"]) if candidate.get("dimensions") else None

    if avail_res:
        if saved_res in avail_res:
            res = saved_res
        elif live_res in avail_res:
            res = live_res
        else:
            res = avail_res[0]
        avail_rates = [str(r) for r in (rates_map.get(res) or []) if r]
        saved_rate = str(int(round(float(saved_m["framerate"])))) if saved_m.get("framerate") else None
        live_rate = str(int(round(float(candidate["framerate"])))) if candidate.get("framerate") else None
        if avail_rates:
            if saved_rate in avail_rates:
                rate = saved_rate
            elif live_rate in avail_rates:
                rate = live_rate
            else:
                rate = avail_rates[0]
        else:
            rate = saved_rate or live_rate
    else:
        res = saved_res
        try:
            rate = str(int(round(float(saved_m["framerate"])))) if saved_m.get("framerate") else None
        except (TypeError, ValueError):
            rate = None

    raw_scale = saved_m.get("scale", candidate.get("scale", 1.0))
    try:
        scale_val = _normalize_scale(1.0 if raw_scale is None else raw_scale)
    except (TypeError, ValueError):
        scale_val = 1.0
    return res, rate, scale_val, (0, 0)


def _gather_recovery_state(env):
    monitors = list(detect_monitors(env) or []) if detect_monitors is not None else []
    connected_drm = set(get_connected_drm_connectors() or set()) if get_connected_drm_connectors is not None else set()
    drm_modes = dict(get_drm_modes() or {}) if get_drm_modes is not None else {}
    saved_cfg = _saved_display_monitors()

    known_names = {m["name"] for m in monitors if isinstance(m, dict) and m.get("name")}
    for conn in sorted(connected_drm, key=_sort_output_key):
        if conn not in known_names:
            modes = list(drm_modes.get(conn, []))
            cfg = saved_cfg.get(conn, {}) if isinstance(saved_cfg.get(conn), dict) else {}
            monitors.append({
                "name": conn,
                "active": False,
                "dimensions": cfg.get("resolution") or (modes[0] if modes else ""),
                "framerate": str(cfg.get("framerate", "")) if cfg.get("framerate") else "",
                "scale": cfg.get("scale", 1.0),
                "x": cfg.get("x", 0),
                "y": cfg.get("y", 0),
                "resolutions": modes,
                "resolutionRates": {},
            })

    if connected_drm:
        present = [
            m for m in monitors
            if isinstance(m, dict) and m.get("name") and (m["name"] in connected_drm or _is_virtual_output(m["name"]))
        ]
    else:
        present = [m for m in monitors if isinstance(m, dict) and m.get("name")]

    active_present = [m for m in present if m.get("active")]
    disabled_present = [m for m in present if not m.get("active")]
    return present, active_present, disabled_present, saved_cfg


def ensure_active_monitor(env=None, comp_override=None, wait_seconds=0.0):
    """Enable a connected monitor if all physically connected monitors are disabled."""
    if env is None:
        env = _resolve_env()
    wait_s = max(0.0, float(wait_seconds or 0.0))
    deadline = time.monotonic() + wait_s

    while True:
        comp = (comp_override or detect_compositor(env)).lower()
        present, active_present, disabled_present, saved_cfg = _gather_recovery_state(env)
        if active_present:
            return {
                "success": True,
                "recovered": False,
                "reason": "already_active",
                "compositor": comp,
                "active": [m["name"] for m in active_present],
            }
        # On cold boot, compositor sockets/outputs may still be coming up.
        if disabled_present and comp != "generic":
            break
        if time.monotonic() >= deadline:
            break
        time.sleep(min(0.15, max(0.01, deadline - time.monotonic())))

    if not disabled_present:
        return {
            "success": True,
            "recovered": False,
            "reason": "no_connected_monitors",
            "compositor": comp,
        }

    target = _pick_recovery_candidate(disabled_present, saved_cfg)
    target_name = target["name"]
    res, rate, scale_val, pos = _resolve_recovery_params(target, saved_cfg)

    update_serpantinum_settings_batch([{
        "name": target_name,
        "resolution": res,
        "framerate": rate,
        "scale": scale_val,
        "x": pos[0],
        "y": pos[1],
        "powerEnabled": True,
    }])
    handler = _POWER_HANDLERS.get(comp, apply_power_generic)
    handler(target_name, True, res, rate, scale_val, pos, env)

    return {
        "success": True,
        "recovered": True,
        "compositor": comp,
        "output": target_name,
        "resolution": res,
        "framerate": rate,
        "scale": scale_val,
        "x": pos[0],
        "y": pos[1],
    }


def main():
    parser = argparse.ArgumentParser(description="Serpantinum Monitor Manager")
    subparsers = parser.add_subparsers(dest="action", required=True)

    set_parser = subparsers.add_parser("set", help="Set and persist monitor configuration")
    set_parser.add_argument("--name", required=True, help="Output name, e.g. eDP-1")
    set_parser.add_argument("--resolution", help="Resolution WxH, e.g. 1920x1080")
    set_parser.add_argument("--framerate", help="Refresh rate in Hz, e.g. 60")
    set_parser.add_argument("--scale", type=float, help="Scale factor, e.g. 1.0")
    set_parser.add_argument("--x", type=int, help="Logical X position, e.g. 0")
    set_parser.add_argument("--y", type=int, help="Logical Y position, e.g. 0")
    set_parser.add_argument("--compositor", help="Override target compositor")

    layout_parser = subparsers.add_parser("set-layout", help="Apply and persist 2D positions for multiple monitors")
    layout_parser.add_argument("--layout", required=True, help="JSON array of {name, x, y, ...}")
    layout_parser.add_argument("--compositor", help="Override target compositor")

    power_parser = subparsers.add_parser("set-power", help="Enable or disable a monitor output cleanly")
    power_parser.add_argument("--name", required=True, help="Output name, e.g. HDMI-A-1")
    power_parser.add_argument("--enabled", required=True, help="1/true to enable, 0/false to disable")
    power_parser.add_argument("--resolution", help="Saved resolution WxH")
    power_parser.add_argument("--framerate", help="Saved refresh rate in Hz")
    power_parser.add_argument("--scale", type=float, help="Saved scale factor")
    power_parser.add_argument("--x", type=int, help="Saved logical X position")
    power_parser.add_argument("--y", type=int, help="Saved logical Y position")
    power_parser.add_argument("--compositor", help="Override target compositor")

    ensure_parser = subparsers.add_parser("ensure-active", help="Enable a connected monitor if all connected monitors are disabled")
    ensure_parser.add_argument("--compositor", help="Override target compositor")
    ensure_parser.add_argument("--wait", type=float, default=0.0, help="Max seconds to wait at startup for compositor outputs")

    repair_parser = subparsers.add_parser("repair", help="Repair overlapping saved monitor layouts and optionally sync live outputs")
    repair_parser.add_argument("--compositor", help="Override target compositor")
    repair_parser.add_argument("--apply", action="store_true", help="Also apply repaired/saved modes and positions to the running compositor")

    args = parser.parse_args()
    env = _resolve_env()
    comp = (args.compositor or detect_compositor(env)).lower()

    if args.action == "ensure-active":
        res = ensure_active_monitor(env=env, comp_override=args.compositor, wait_seconds=args.wait)
        print(json.dumps(res))
        return

    if args.action == "repair":
        res = repair_monitors(env=env, comp_override=args.compositor, apply_live=args.apply)
        print(json.dumps(res))
        return

    if args.action == "set":
        live_m = _live_monitors_map(env).get(args.name, {})
        eff_res = args.resolution
        eff_rate = args.framerate
        if args.resolution or args.framerate:
            eff_res, eff_rate = _resolve_mode_for_monitor(args.resolution, args.framerate, live_m)
        update_serpantinum_settings_batch([{
            "name": args.name,
            "resolution": eff_res,
            "framerate": eff_rate,
            "scale": args.scale,
            "x": args.x,
            "y": args.y,
        }])
        handler = _SET_HANDLERS.get(comp, apply_generic)
        handler(args.name, eff_res, eff_rate, args.scale, env, x=args.x, y=args.y)
        print(json.dumps({"success": True, "compositor": comp, "output": args.name}))
        return

    if args.action == "set-layout":
        items = json.loads(args.layout)
        if not isinstance(items, list) or not items:
            sys.stderr.write("Error: --layout must be a non-empty JSON array\n")
            sys.exit(1)
        clean_items = []
        for item in items:
            if not isinstance(item, dict) or not item.get("name"):
                continue
            clean_items.append({
                "name": str(item["name"]),
                "x": int(round(item.get("x", 0) or 0)),
                "y": int(round(item.get("y", 0) or 0)),
                "resolution": item.get("resolution"),
                "framerate": item.get("framerate"),
                "scale": item.get("scale"),
            })
        live_map = _live_monitors_map(env)
        saved_cfg = _saved_display_monitors()
        _, _, cfg_entries = _load_compositor_config_entries(comp, saved_cfg)
        cfg_by_name = {e["name"]: e for e in cfg_entries}
        layout_entries = []
        for item in clean_items:
            n = item["name"]
            live_m = live_map.get(n, {})
            cfg_e = cfg_by_name.get(n, {})
            res_l, _, _, sc_l = _resolve_layout_item_spec(item, cfg_e, saved_cfg.get(n), live_m)
            is_dis = (not live_m.get("active", True)) if live_m else bool(cfg_e.get("disabled", False))
            layout_entries.append({
                "name": n,
                "res": res_l,
                "scale": sc_l,
                "pos": (item["x"], item["y"]),
                "transform": live_m.get("transform", "normal"),
                "disabled": is_dis,
                "mirror": bool(cfg_e.get("mirror", False)),
            })
        layout_moved = _resolve_overlaps_in_entries(layout_entries)
        for item in clean_items:
            if item["name"] in layout_moved:
                item["x"], item["y"] = layout_moved[item["name"]]

        update_serpantinum_settings_batch(clean_items)
        handler = _LAYOUT_HANDLERS.get(comp, apply_layout_generic)
        handler(clean_items, env, live_map)
        print(json.dumps({"success": True, "compositor": comp, "outputs": [i["name"] for i in clean_items]}))
        return

    if args.action == "set-power":
        raw_en = str(args.enabled).strip().lower()
        enabled = raw_en in ("1", "true", "yes", "on", "enable", "enabled")
        live_map = _live_monitors_map(env)
        active_names = [n for n, m in live_map.items() if m.get("active", True)]
        if not enabled and args.name in active_names and len(active_names) <= 1:
            print(json.dumps({"success": False, "compositor": comp, "output": args.name, "error": "Cannot disable the last active monitor"}))
            sys.exit(1)

        saved_m = _saved_display_monitors().get(args.name, {})
        live_m = live_map.get(args.name, {})
        req_res = args.resolution or (str(saved_m["resolution"]) if saved_m.get("resolution") else None)
        req_rate = args.framerate or (str(saved_m["framerate"]) if saved_m.get("framerate") else None)
        res, rate = _resolve_mode_for_monitor(req_res, req_rate, live_m)
        sc = _normalize_scale(args.scale if args.scale is not None else (saved_m["scale"] if saved_m.get("scale") is not None else live_m.get("scale", 1.0)))
        req_pos = (int(args.x), int(args.y)) if (args.x is not None and args.y is not None) else (
            (int(saved_m["x"]), int(saved_m["y"])) if (saved_m.get("x") is not None and saved_m.get("y") is not None) else (
                (int(live_m.get("x", 0)), int(live_m.get("y", 0))) if live_m else None
            )
        )
        if enabled:
            pos = _resolve_non_overlapping_pos(args.name, req_pos, res, sc, live_map, fallback_cfg=saved_m)
        else:
            pos = req_pos
        update_serpantinum_settings_batch([{
            "name": args.name,
            "resolution": res,
            "framerate": rate,
            "scale": sc,
            "x": pos[0] if pos else None,
            "y": pos[1] if pos else None,
            "powerEnabled": enabled,
        }])
        handler = _POWER_HANDLERS.get(comp, apply_power_generic)
        handler(args.name, enabled, res, rate, sc, pos, env)
        print(json.dumps({"success": True, "compositor": comp, "output": args.name, "enabled": enabled}))


if __name__ == "__main__":
    main()
