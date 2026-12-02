#!/usr/bin/env bash
# Shared pre-sleep static lock and post-wake display/session recovery helpers.

_sleep_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_scripts_dir="$(cd "$_sleep_dir/.." && pwd)"

_sleep_lock_script() {
    printf '%s\n' "${SERP_LOCK_SCRIPT:-$_scripts_dir/lock.sh}"
}

_sleep_monitor_script() {
    printf '%s\n' "${SERP_MONITOR_SCRIPT:-$_sleep_dir/monitor_manager.py}"
}

_sleep_source_caching() {
    local caching_script="${SERP_CACHING_SCRIPT:-$_scripts_dir/caching.sh}"
    if [ -f "$caching_script" ]; then
        # shellcheck source=/dev/null
        source "$caching_script" >/dev/null 2>&1 || true
    fi
}

_sleep_locked_file() {
    if [ -n "${SERP_LOCK_FILE:-}" ]; then
        printf '%s\n' "$SERP_LOCK_FILE"
        return 0
    fi
    _sleep_source_caching
    local run_dir="${QS_RUN_DIR:-${XDG_RUNTIME_DIR:-/tmp}/serpantinum}"
    printf '%s/lock/locked\n' "$run_dir"
}

_sleep_quickshell_running() {
    if [ -n "${SERP_QUICKSHELL_RUNNING:-}" ]; then
        [ "$SERP_QUICKSHELL_RUNNING" = "1" ]
        return $?
    fi
    pgrep -u "$(id -u)" -x quickshell >/dev/null 2>&1
}

_sleep_timeout_run() {
    local secs="$1"
    shift
    if command -v timeout >/dev/null 2>&1; then
        timeout "$secs" "$@"
    else
        "$@"
    fi
}

serpantinum_pause_auth_for_sleep() {
    local lock_script
    lock_script="$(_sleep_lock_script)"
    [ -f "$lock_script" ] || return 0

    if [ -z "${SERP_LOCK_SCRIPT:-}" ] && ! _sleep_quickshell_running; then
        return 0
    fi

    _sleep_timeout_run 2 bash "$lock_script" --pause-auth >/dev/null 2>&1 || true
    return 0
}

serpantinum_pre_sleep_lock() {
    local lock_script locked_file poll_interval max_steps i was_locked=false
    lock_script="$(_sleep_lock_script)"
    [ -f "$lock_script" ] || return 0

    locked_file="$(_sleep_locked_file)"
    [ -f "$locked_file" ] && was_locked=true

    if [ -z "${SERP_LOCK_SCRIPT:-}" ] && ! _sleep_quickshell_running; then
        return 0
    fi

    _sleep_timeout_run 2 bash "$lock_script" --sleep >/dev/null 2>&1 || return 0

    if [ "$was_locked" = true ]; then
        return 0
    fi

    poll_interval="${SERP_LOCK_POLL_INTERVAL:-0.1}"
    max_steps="${SERP_LOCK_WAIT_STEPS:-12}"
    i=0
    while [ "$i" -lt "$max_steps" ]; do
        [ -f "$locked_file" ] && break
        sleep "$poll_interval"
        i=$((i + 1))
    done
    return 0
}

serpantinum_post_wake_recover() {
    local lock_script monitor_script qs_bin
    lock_script="$(_sleep_lock_script)"
    monitor_script="$(_sleep_monitor_script)"
    qs_bin="${SERP_QUICKSHELL_BIN:-quickshell}"

    _sleep_source_caching

    if [ -f "$lock_script" ]; then
        if [ -n "${SERP_LOCK_SCRIPT:-}" ] || _sleep_quickshell_running; then
            _sleep_timeout_run 2 bash "$lock_script" --reauth >/dev/null 2>&1 || true
        fi
    fi

    if [ -n "${MAIN_QML:-}" ] && command -v "$qs_bin" >/dev/null 2>&1; then
        if [ -n "${SERP_QUICKSHELL_BIN:-}" ] || _sleep_quickshell_running; then
            _sleep_timeout_run 2 "$qs_bin" -p "$MAIN_QML" ipc --any-display call idle wake >/dev/null 2>&1 || true
        fi
    fi

    if [ -f "$monitor_script" ] && command -v python3 >/dev/null 2>&1; then
        _sleep_timeout_run 3 python3 "$monitor_script" ensure-active >/dev/null 2>&1 || true
    fi
}

serpantinum_run_sleep() {
    local mode="$1"
    shift || true

    local skip_lock=false
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --locked|--no-lock) skip_lock=true ;;
            --verbose|-v) ;;
        esac
        shift
    done

    local systemd_dir="${SERP_SYSTEMD_DIR:-/run/systemd/system}"
    local power_state="${SERP_POWER_STATE_FILE:-/sys/power/state}"
    local dbus_method sysfs_state void_cmd

    case "$mode" in
        suspend)
            dbus_method="Suspend"
            sysfs_state="mem"
            void_cmd="zzz"
            ;;
        hibernate)
            dbus_method="Hibernate"
            sysfs_state="disk"
            void_cmd="ZZZ"
            ;;
        *)
            echo "Unknown sleep mode: $mode" >&2
            return 1
            ;;
    esac

    if [ "$skip_lock" != true ]; then
        serpantinum_pre_sleep_lock
    else
        serpantinum_pause_auth_for_sleep
    fi

    local rc=1
    local invoked=false

    if command -v systemctl >/dev/null 2>&1 && [ -d "$systemd_dir" ]; then
        invoked=true
        systemctl "$mode" && rc=0 || rc=$?
    elif command -v loginctl >/dev/null 2>&1; then
        invoked=true
        loginctl "$mode" && rc=0 || rc=$?
    elif command -v dbus-send >/dev/null 2>&1; then
        invoked=true
        dbus-send --system --print-reply --dest=org.freedesktop.login1 /org/freedesktop/login1 "org.freedesktop.login1.Manager.${dbus_method}" boolean:true >/dev/null 2>&1 && rc=0 || rc=$?
    elif command -v "$void_cmd" >/dev/null 2>&1; then
        invoked=true
        "$void_cmd" && rc=0 || rc=$?
    elif [ -w "$power_state" ]; then
        invoked=true
        printf '%s\n' "$sysfs_state" > "$power_state" && rc=0 || rc=$?
    fi

    if [ "$invoked" = true ] && [ "$rc" -eq 0 ]; then
        serpantinum_post_wake_recover
    fi

    return "$rc"
}
