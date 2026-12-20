#!/usr/bin/env bash
# scope: user
set -euo pipefail

[ -f "${SERPANTINUM_DIR:-}/scripts/update/migrate_lib.sh" ] && source "$SERPANTINUM_DIR/scripts/update/migrate_lib.sh"

backup_if_supported() {
    local target="$1"
    if declare -F backup_file >/dev/null 2>&1 && [ -n "${SERPANTINUM_BACKUP_DIR:-}" ]; then
        backup_file "$target"
    fi
}

command -v python3 >/dev/null 2>&1 || exit 0

cfg_home="${XDG_CONFIG_HOME:-$HOME/.config}"

run_sync() {
    local mode="$1"
    python3 - "$cfg_home" "$mode" <<'PY'
import re
import sys
from pathlib import Path

cfg_home = Path(sys.argv[1])
mode = sys.argv[2]


def _strip_comment(line: str, comment_prefix: str) -> str:
    idx = line.find(comment_prefix)
    return line[:idx] if idx >= 0 else line


def _find_brace_block(lines: list[str], header_re: str, comment_prefix: str, start: int = 0, end: int | None = None):
    limit = len(lines) if end is None else end
    pat = re.compile(header_re)
    depth = 0
    block_start = None
    for i in range(start, limit):
        code = _strip_comment(lines[i], comment_prefix)
        if block_start is None:
            if pat.match(code):
                block_start = i
                depth = code.count("{") - code.count("}")
                if depth <= 0:
                    return i, i
        else:
            depth += code.count("{") - code.count("}")
            if depth <= 0:
                return block_start, i
    return None


def _find_toml_section(lines: list[str], section_name: str):
    pat = re.compile(rf"^\s*\[{re.escape(section_name)}\]\s*(?:#.*)?$")
    any_sec = re.compile(r"^\s*\[+[^\]]+\]+\s*(?:#.*)?$")
    sec_start = None
    for i, line in enumerate(lines):
        if sec_start is None:
            if pat.match(line):
                sec_start = i
        elif any_sec.match(line):
            return sec_start, i - 1
    if sec_start is not None:
        return sec_start, len(lines) - 1
    return None


def _line_indent(line: str, default: str = "    ") -> str:
    m = re.match(r"^(\s*)", line)
    return m.group(1) if m else default


def _sync_sway(text: str) -> str:
    lines = text.splitlines()
    has_pointer = any(re.match(r"^\s*input\s+type:pointer\b", _strip_comment(l, "#")) for l in lines)

    tp_bounds = _find_brace_block(lines, r"^\s*input\s+type:touchpad\s*\{", "#")
    if tp_bounds is not None:
        s, e = tp_bounds
        sub = lines[s:e + 1]
        has_accel = any(re.match(r"^\s*pointer_accel\b", _strip_comment(l, "#")) for l in sub)
        if not has_accel:
            for j in range(s + 1, e):
                if re.match(r"^\s*accel_profile\s+flat\b", _strip_comment(lines[j], "#")):
                    indent = _line_indent(lines[j], "  ")
                    lines.insert(j + 1, f"{indent}pointer_accel 0")
                    break

    if not has_pointer:
        pointer_block = [
            "input type:pointer {",
            "  accel_profile flat",
            "  pointer_accel 0",
            "}",
            "",
        ]
        tp_idx = next(
            (i for i, l in enumerate(lines) if re.match(r"^\s*input\s+type:touchpad\b", _strip_comment(l, "#"))),
            None,
        )
        if tp_idx is not None:
            lines[tp_idx:tp_idx] = pointer_block
        else:
            if lines and lines[-1] != "":
                lines.append("")
            lines.extend(pointer_block[:-1])

    out = "\n".join(lines)
    if text.endswith("\n") and not out.endswith("\n"):
        out += "\n"
    return out


def _sync_niri(text: str) -> str:
    lines = text.splitlines()
    inp_bounds = _find_brace_block(lines, r"^\s*input\s*\{", "//")
    if inp_bounds is None:
        return text

    in_s, in_e = inp_bounds
    tp_bounds = _find_brace_block(lines, r"^\s*touchpad\s*\{", "//", start=in_s + 1, end=in_e)
    if tp_bounds is not None:
        tp_s, tp_e = tp_bounds
        sub = lines[tp_s:tp_e + 1]
        has_speed = any(re.match(r"^\s*accel-speed\b", _strip_comment(l, "//")) for l in sub)
        if not has_speed:
            for j in range(tp_s + 1, tp_e):
                if re.match(r'^\s*accel-profile\s+"flat"', _strip_comment(lines[j], "//")):
                    indent = _line_indent(lines[j], "        ")
                    lines.insert(j, f"{indent}accel-speed 0.0")
                    in_e += 1
                    break

    # Re-locate touchpad end after optional insertion.
    inp_bounds = _find_brace_block(lines, r"^\s*input\s*\{", "//")
    if inp_bounds is None:
        return text
    in_s, in_e = inp_bounds
    has_mouse = any(
        re.match(r"^\s*mouse\s*\{", _strip_comment(lines[i], "//"))
        for i in range(in_s + 1, in_e)
    )
    if not has_mouse:
        tp_bounds = _find_brace_block(lines, r"^\s*touchpad\s*\{", "//", start=in_s + 1, end=in_e)
        insert_at = (tp_bounds[1] + 1) if tp_bounds is not None else in_e
        base_indent = _line_indent(lines[tp_bounds[0]], "    ") if tp_bounds is not None else (_line_indent(lines[in_s], "") + "    ")
        inner_indent = base_indent + "    "
        lines[insert_at:insert_at] = [
            f"{base_indent}mouse {{",
            f"{inner_indent}accel-speed 0.0",
            f'{inner_indent}accel-profile "flat"',
            f"{base_indent}}}",
        ]

    out = "\n".join(lines)
    if text.endswith("\n") and not out.endswith("\n"):
        out += "\n"
    return out


def _sync_mango(text: str) -> str:
    lines = text.splitlines()
    keys = set()
    tp_profile_flat_idx = None
    last_trackpad_idx = None
    for i, line in enumerate(lines):
        code = _strip_comment(line, "#").strip()
        m = re.match(r"^([A-Za-z0-9_]+)\s*=\s*(.+?)\s*$", code)
        if not m:
            continue
        k, v = m.group(1), m.group(2)
        keys.add(k)
        if k == "trackpad_accel_profile" and v == "1":
            tp_profile_flat_idx = i
        if k.startswith("trackpad_"):
            last_trackpad_idx = i

    if tp_profile_flat_idx is not None and "trackpad_accel_speed" not in keys:
        lines.insert(tp_profile_flat_idx + 1, "trackpad_accel_speed=0.0")
        keys.add("trackpad_accel_speed")
        if last_trackpad_idx is not None and last_trackpad_idx >= tp_profile_flat_idx:
            last_trackpad_idx += 1

    if "mouse_accel_profile" not in keys and "mouse_accel_speed" not in keys:
        mouse_lines = ["mouse_accel_profile=1", "mouse_accel_speed=0.0"]
        if last_trackpad_idx is not None:
            lines[last_trackpad_idx + 1:last_trackpad_idx + 1] = mouse_lines
        else:
            if lines and lines[-1] != "":
                lines.append("")
            lines.extend(mouse_lines)

    out = "\n".join(lines)
    if text.endswith("\n") and not out.endswith("\n"):
        out += "\n"
    return out


def _sync_umbriel(text: str) -> str:
    lines = text.splitlines()
    tp_bounds = _find_toml_section(lines, "input.touchpad")
    has_dotted_tp_sens = any(re.match(r"^\s*input\.touchpad\.sensitivity\s*=", _strip_comment(l, "#")) for l in lines)
    if tp_bounds is not None and not has_dotted_tp_sens:
        s, e = tp_bounds
        sub = lines[s + 1:e + 1]
        has_sens = any(re.match(r"^\s*sensitivity\s*=", _strip_comment(l, "#")) for l in sub)
        if not has_sens:
            for j in range(s + 1, e + 1):
                if re.match(r'^\s*accel_profile\s*=\s*"flat"', _strip_comment(lines[j], "#")):
                    lines.insert(j + 1, "sensitivity = 0.0")
                    break

    has_mouse = (
        _find_toml_section(lines, "input.mouse") is not None
        or any(re.match(r"^\s*input\.mouse\.", _strip_comment(l, "#")) for l in lines)
    )
    if not has_mouse:
        while lines and lines[-1] == "":
            lines.pop()
        if lines:
            lines.append("")
        lines.extend(["[input.mouse]", 'accel_profile = "flat"', "sensitivity = 0.0"])

    out = "\n".join(lines)
    if text.endswith("\n") and not out.endswith("\n"):
        out += "\n"
    return out


def _sync_driftwm(text: str) -> str:
    lines = text.splitlines()
    tp_bounds = _find_toml_section(lines, "input.trackpad")
    if tp_bounds is None:
        return text

    s, e = tp_bounds
    sub = lines[s + 1:e + 1]
    has_speed = any(re.match(r"^\s*accel_speed\s*=", _strip_comment(l, "#")) for l in sub)
    if not has_speed:
        for j in range(s + 1, e + 1):
            if re.match(r'^\s*accel_profile\s*=\s*"flat"', _strip_comment(lines[j], "#")):
                lines.insert(j, "accel_speed = 0.0")
                e += 1
                break

    has_mouse = (
        _find_toml_section(lines, "input.mouse") is not None
        or any(re.match(r"^\s*input\.mouse\.", _strip_comment(l, "#")) for l in lines)
    )
    if not has_mouse:
        while e > s and lines[e].strip() == "":
            e -= 1
        lines[e + 1:e + 1] = ["", "[input.mouse]", "accel_speed = 0.0", 'accel_profile = "flat"']

    out = "\n".join(lines)
    if text.endswith("\n") and not out.endswith("\n"):
        out += "\n"
    return out


TARGETS = [
    (cfg_home / "sway" / "default" / "input", _sync_sway),
    (cfg_home / "niri" / "default" / "input.kdl", _sync_niri),
    (cfg_home / "mango" / "default" / "input.conf", _sync_mango),
    (cfg_home / "umbriel" / "config" / "input.toml", _sync_umbriel),
    (cfg_home / "driftwm" / "config.toml", _sync_driftwm),
]

for path, fn in TARGETS:
    if not path.is_file():
        continue
    try:
        old_text = path.read_text(encoding="utf-8")
    except OSError:
        continue
    new_text = fn(old_text)
    if new_text == old_text:
        continue
    if mode == "--list":
        print(str(path))
    elif mode == "--apply":
        path.write_text(new_text, encoding="utf-8")
PY
}

while IFS= read -r target; do
    [ -n "$target" ] || continue
    backup_if_supported "$target"
done < <(run_sync --list)

run_sync --apply
