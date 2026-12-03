#!/usr/bin/env bash

pinned_daemon_version() {
    local name="$1"
    local root="${2:-${PROJECT_ROOT:-}}"
    [ -n "$root" ] || return 1
    local nix_file="$root/nix/${name}.nix"
    [ -f "$nix_file" ] || return 1
    sed -nE 's/^[[:space:]]*version[[:space:]]*=[[:space:]]*"([0-9]+\.[0-9]+\.[0-9]+)".*/\1/p' "$nix_file" | head -n 1
}

daemon_libexec_dir() {
    local dir="${SERPANTINUM_STAGE_LIBEXEC_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/serpantinum-installer/libexec}"
    mkdir -p "$dir"
    echo "$dir"
}

restart_daemon_if_running() {
    local name="$1" pattern="$2" pids pid count
    shift 2
    [ "${SERPANTINUM_SKIP_DAEMON_RESTART:-0}" = "1" ] && return 0
    command -v "$name" >/dev/null 2>&1 || return 0
    pids="$(pgrep -u "$(id -u)" -f "$pattern" 2>/dev/null)" || return 0
    "$name" "$@" >/dev/null 2>&1 || true
    for pid in $pids; do
        count=0
        while kill -0 "$pid" 2>/dev/null && [ "$count" -lt 40 ]; do
            sleep 0.05
            count=$((count + 1))
        done
    done
    "$name" start >/dev/null 2>&1 || true
}

restart_serpantinumd_if_running() {
    local target_base="${1:-${XDG_DATA_HOME:-$HOME/.local/share}/serpantinum}"
    local daemon_bin="$target_base/current/bin/serpantinumd"
    if [ ! -x "$daemon_bin" ]; then
        daemon_bin="$target_base/bin/serpantinumd"
    fi
    [ -x "$daemon_bin" ] || return 0
    [ -n "${WAYLAND_DISPLAY:-}" ] || return 0
    local uid
    uid="$(id -u)"
    if pgrep -u "$uid" -f "$target_base/(versions/[^/]+/|current/)?(bin/serpantinumd|src/quickshell/Shell\\.qml)" >/dev/null 2>&1; then
        env -u SERPANTINUM_DIR -u SERPANTINUM_INSTALLER -u MAIN_QML -u QS_DIR -u I18N_DIR \
            -u QS_CACHE_DIR -u QS_STATE_DIR -u QS_RUN_DIR -u QS_LOG_DIR \
            -u SUDO_PROMPT -u SERP_FAILED_PKGS_FILE -u PROJECT_ROOT -u MODULES_DIR -u REPO_SLUG \
            -u INSTALL_STATE -u OLD_VERSION -u TARGET_VERSION -u OLD_COMMIT -u TARGET_COMMIT \
            -u TELEMETRY_ID -u ENABLE_TELEMETRY -u OPT_SDDM -u REPLACE_DM -u SDDM_WAYLAND \
            -u INSTALL_FULL_WALLPAPERS -u IS_REINSTALL -u DO_UNINSTALL \
            -u SELECTED_COMPOSITORS_STR -u SELECTED_ADDITIONAL_PKGS_STR \
            -u KEYBOARD_LAYOUT -u KEYBOARD_TOGGLE -u OPT_FAST_REPOS \
            "$daemon_bin" restart </dev/null >/dev/null 2>&1 || true
    fi
}
