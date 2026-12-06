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

serpantinum_notify_sleep_warning() {
    local title="$1"
    local body="$2"
    printf '%s: %s\n' "$title" "$body" >&2
    if command -v notify-send >/dev/null 2>&1; then
        _sleep_timeout_run 1 notify-send -u critical -a "Serpantinum" "$title" "$body" >/dev/null 2>&1 || true
    fi
}

serpantinum_resume_auth_on_sleep_abort() {
    local lock_script
    lock_script="$(_sleep_lock_script)"
    [ -f "$lock_script" ] || return 0
    if [ -z "${SERP_LOCK_SCRIPT:-}" ] && ! _sleep_quickshell_running; then
        return 0
    fi
    _sleep_timeout_run 2 bash "$lock_script" --reauth >/dev/null 2>&1 || true
    return 0
}

serpantinum_nvidia_driver_mismatch() {
    local mod_ver_file="${SERP_NVIDIA_MODULE_VERSION_FILE:-/sys/module/nvidia/version}"
    [ -r "$mod_ver_file" ] || return 1

    local mod_ver
    mod_ver="$(tr -d ' \t\r\n' < "$mod_ver_file" 2>/dev/null || true)"
    [ -n "$mod_ver" ] || return 1

    local fw_dirs="${SERP_NVIDIA_FIRMWARE_DIRS:-/usr/lib/firmware/nvidia /lib/firmware/nvidia}"
    fw_dirs="${fw_dirs//:/ }"
    local fw_match=false fw_other="" d sub base
    for d in $fw_dirs; do
        [ -d "$d" ] || continue
        if [ -d "$d/$mod_ver" ]; then
            fw_match=true
            break
        fi
        for sub in "$d"/[0-9]*.[0-9]*; do
            [ -d "$sub" ] || continue
            base="$(basename "$sub")"
            if [ "$base" != "$mod_ver" ]; then
                fw_other="$base"
            fi
        done
    done
    if [ -n "$fw_other" ] && [ "$fw_match" = false ]; then
        printf 'kernel=%s firmware=%s\n' "$mod_ver" "$fw_other"
        return 0
    fi

    local lib_dirs="${SERP_NVIDIA_LIB_DIRS:-/usr/lib /usr/lib64 /usr/lib/x86_64-linux-gnu}"
    lib_dirs="${lib_dirs//:/ }"
    local libdir lib found_match=false found_other=""
    for libdir in $lib_dirs; do
        [ -d "$libdir" ] || continue
        for lib in "$libdir"/libnvidia-ml.so.[0-9]* "$libdir"/libGLX_nvidia.so.[0-9]*; do
            [ -e "$lib" ] || continue
            case "${lib##*.so.}" in
                0|1|2) continue ;;
                "$mod_ver") found_match=true ;;
                [0-9]*.*) found_other="${lib##*.so.}" ;;
            esac
        done
    done
    if [ -n "$found_other" ] && [ "$found_match" = false ]; then
        printf 'kernel=%s userspace=%s\n' "$mod_ver" "$found_other"
        return 0
    fi

    return 1
}

serpantinum_warn_unresponsive_network_mount() {
    local mounts_file="${SERP_PROC_MOUNTS_FILE:-/proc/mounts}"
    [ -r "$mounts_file" ] || return 0
    command -v timeout >/dev/null 2>&1 || return 0

    local _src mp fstype _opts _dump _pass
    while read -r _src mp fstype _opts _dump _pass; do
        case "$fstype" in
            fuse.sshfs|fuse.rclone|fuse.curlftpfs|cifs|smb3|nfs|nfs4|9p)
                mp="${mp//\\040/ }"
                mp="${mp//\\011/	}"
                if ! timeout 0.8 stat -t "$mp" >/dev/null 2>&1; then
                    serpantinum_notify_sleep_warning \
                        "Unresponsive network mount" \
                        "Mount '$mp' ($fstype) may block suspend and cause processes to hang."
                    return 0
                fi
                ;;
        esac
    done < "$mounts_file"
    return 0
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

    if [ "${SERP_ALLOW_STALE_NVIDIA_SLEEP:-0}" != "1" ]; then
        local nv_mismatch
        if nv_mismatch="$(serpantinum_nvidia_driver_mismatch)"; then
            serpantinum_notify_sleep_warning \
                "Reboot required before $mode" \
                "NVIDIA kernel module and installed driver differ ($nv_mismatch). Aborting $mode to avoid GPU/display freeze."
            serpantinum_resume_auth_on_sleep_abort
            return 1
        fi
    fi

    serpantinum_warn_unresponsive_network_mount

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
    elif [ "$invoked" = true ]; then
        serpantinum_resume_auth_on_sleep_abort
    fi

    return "$rc"
}
