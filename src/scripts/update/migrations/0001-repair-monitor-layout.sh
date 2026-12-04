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

settings_file="${QS_SETTINGS:-${SERPANTINUM_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/serpantinum}/settings.json}"
backup_if_supported "$settings_file"

cfg_home="${XDG_CONFIG_HOME:-$HOME/.config}"
for rel in \
    "hypr/default/monitors.lua" \
    "sway/default/monitors" \
    "niri/default/monitors.kdl" \
    "mango/default/monitors.conf" \
    "driftwm/config.toml" \
    "umbriel/config/monitors.toml"
do
    backup_if_supported "$cfg_home/$rel"
done

monitor_script="${SERPANTINUM_DIR:-}/scripts/system/monitor_manager.py"
if [ -f "$monitor_script" ] && command -v python3 >/dev/null 2>&1; then
    if command -v timeout >/dev/null 2>&1; then
        timeout 8 python3 "$monitor_script" repair --apply >/dev/null 2>&1 || true
    else
        python3 "$monitor_script" repair --apply >/dev/null 2>&1 || true
    fi
fi
