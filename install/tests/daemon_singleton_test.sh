#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PASS=0
FAIL=0

assert_eq() {
    local label="$1" expected="$2" actual="$3"
    if [[ "$expected" == "$actual" ]]; then
        PASS=$((PASS + 1))
    else
        echo "FAIL: $label (expected='$expected', actual='$actual')"
        FAIL=$((FAIL + 1))
    fi
}

TMP_ROOT="$(mktemp -d)"
SANDBOX_PIDS=()

cleanup_all() {
    local sb wd
    for sb in "$TMP_ROOT"/*; do
        [ -d "$sb/runtime/serpantinum" ] || continue
        for wd in wayland-1 wayland-2; do
            SERPANTINUM_RUNTIME_DIR="$sb/runtime/serpantinum" \
            XDG_RUNTIME_DIR="$sb/runtime" \
            WAYLAND_DISPLAY="$wd" \
            HOME="$sb/home" \
            MAIN_QML="$sb/Shell.qml" \
            SERPANTINUM_DIR="$REPO_ROOT/src" \
            PATH="$sb/bin:/usr/bin:/bin" \
            bash "$REPO_ROOT/bin/serpantinumd" stop >/dev/null 2>&1 || true
        done
    done
    local p
    for p in "${SANDBOX_PIDS[@]:-}"; do
        [ -n "$p" ] && kill -KILL "$p" 2>/dev/null || true
    done
    local env_file pid
    for env_file in /proc/[0-9]*/environ; do
        pid="${env_file#/proc/}"
        pid="${pid%/environ}"
        [[ "$pid" == "$$" || "$pid" == "$PPID" ]] && continue
        [ -r "$env_file" ] && [ -O "$env_file" ] || continue
        if { tr '\0' '\n' < "$env_file" | grep -q "^SERPANTINUM_RUNTIME_DIR=$TMP_ROOT/"; } 2>/dev/null; then
            kill -KILL "$pid" 2>/dev/null || true
        fi
    done
    rm -rf "$TMP_ROOT"
}
trap cleanup_all EXIT

setup_sandbox() {
    local name="$1"
    local sb="$TMP_ROOT/$name"
    mkdir -p "$sb/bin" "$sb/home/.config/serpantinum" "$sb/home/.local/state/serpantinum" "$sb/home/.cache/serpantinum" "$sb/runtime/serpantinum"
    printf '{}\n' > "$sb/home/.config/serpantinum/settings.json"
    : > "$sb/Shell.qml"
    : > "$sb/qs_started.log"
    : > "$sb/qs_ipc.log"
    touch "$sb/runtime/wayland-1"

    cat > "$sb/bin/quickshell" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *" ipc "* ]]; then
    echo "$*" >> "$QS_IPC_LOG"
    exit 0
fi
echo "$$|$*" >> "$QS_STARTED_LOG"
trap 'exit 0' TERM INT HUP
while true; do
    sleep 0.2 &
    wait $! 2>/dev/null || true
done
EOF

    cat > "$sb/bin/serpantinum-core" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    cat > "$sb/bin/serpantinum-audio" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    cat > "$sb/bin/systemctl" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
    cat > "$sb/bin/dbus-update-activation-environment" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    cat > "$sb/bin/gsettings" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    cat > "$sb/bin/serpantinum-gamma" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    cat > "$sb/bin/pgrep" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
    cat > "$sb/bin/pkill" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    cat > "$sb/bin/dbus-send" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
    cat > "$sb/bin/poweroff" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
    cat > "$sb/bin/reboot" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF

    chmod +x "$sb/bin/"*
    printf '%s\n' "$sb"
}

run_in_sb() {
    local sb="$1"
    shift
    env \
        HOME="$sb/home" \
        XDG_CONFIG_HOME="$sb/home/.config" \
        XDG_STATE_HOME="$sb/home/.local/state" \
        XDG_CACHE_HOME="$sb/home/.cache" \
        XDG_RUNTIME_DIR="$sb/runtime" \
        SERPANTINUM_RUNTIME_DIR="$sb/runtime/serpantinum" \
        SERPANTINUM_DIR="$REPO_ROOT/src" \
        MAIN_QML="$sb/Shell.qml" \
        QS_STARTED_LOG="$sb/qs_started.log" \
        QS_IPC_LOG="$sb/qs_ipc.log" \
        WAYLAND_DISPLAY="${SB_WAYLAND_DISPLAY:-wayland-1}" \
        DESKTOP_SESSION="hyprland" \
        XDG_CURRENT_DESKTOP="Hyprland" \
        HYPRLAND_INSTANCE_SIGNATURE="sig1" \
        PATH="$sb/bin:/usr/bin:/bin" \
        "$@"
}

count_sb_pids() {
    local sb="$1"
    local mode="$2"
    run_in_sb "$sb" bash -c '
        source "$SERPANTINUM_DIR/scripts/daemon_lock.sh"
        daemon_init_paths
        daemon_find_scoped_processes "'"$mode"'" | wc -l
    '
}

wait_for_qs_count() {
    local sb="$1"
    local expected="$2"
    local i=0
    while [ "$i" -lt 40 ]; do
        if [ "$(count_sb_pids "$sb" quickshell)" -eq "$expected" ] && [ -s "$sb/runtime/serpantinum/serpantinumd.pid" ]; then
            return 0
        fi
        sleep 0.1
        i=$((i + 1))
    done
    return 1
}

# Test 1: Concurrent `serpantinumd start` launches strictly one daemon and one quickshell
SB1="$(setup_sandbox concurrent_start)"
for _ in 1 2 3 4 5; do
    run_in_sb "$SB1" bash "$REPO_ROOT/bin/serpantinumd" start >/dev/null 2>&1 &
    SANDBOX_PIDS+=($!)
done
wait_for_qs_count "$SB1" 1 || true
sleep 0.4
assert_eq "concurrent start launches only 1 quickshell" "1" "$(count_sb_pids "$SB1" quickshell)"
assert_eq "concurrent start leaves only 1 daemon" "1" "$(count_sb_pids "$SB1" daemon)"
assert_eq "quickshell started once" "1" "$(wc -l < "$SB1/qs_started.log" | tr -d ' ')"

INODE_BEFORE="$(stat -c '%i' "$SB1/runtime/serpantinum/serpantinumd.lock")"

# Test 2: Power/session scripts never delete serpantinumd.lock/.pid, and multiple `serpantinum msg` calls do not break flock or spawn extras
if grep -qE 'rm[[:space:]]+.*serpantinumd\.(lock|pid)' "$REPO_ROOT/src/scripts/system/exit.sh" "$REPO_ROOT/src/scripts/system/poweroff.sh" "$REPO_ROOT/src/scripts/system/reboot.sh"; then
    echo "FAIL: system power/exit scripts still remove serpantinumd.lock or serpantinumd.pid"
    FAIL=$((FAIL + 1))
else
    PASS=$((PASS + 1))
fi

msg_pids=()
for _ in 1 2 3 4 5; do
    run_in_sb "$SB1" bash "$REPO_ROOT/bin/serpantinum" msg toggle launcher >/dev/null 2>&1 &
    msg_pids+=($!)
done
for p in "${msg_pids[@]}"; do
    wait "$p" || true
done
assert_eq "lock inode unchanged after static check and msg" "$INODE_BEFORE" "$(stat -c '%i' "$SB1/runtime/serpantinum/serpantinumd.lock")"
assert_eq "still 1 quickshell after static check and msg" "1" "$(count_sb_pids "$SB1" quickshell)"
assert_eq "quickshell still only started once" "1" "$(wc -l < "$SB1/qs_started.log" | tr -d ' ')"
assert_eq "all 5 ipc messages dispatched" "5" "$(wc -l < "$SB1/qs_ipc.log" | tr -d ' ')"

# Test 3: Stray duplicate quickshell cleanup on start & restart
run_in_sb "$SB1" "$SB1/bin/quickshell" -p "$SB1/Shell.qml" >/dev/null 2>&1 &
SANDBOX_PIDS+=($!)
run_in_sb "$SB1" "$SB1/bin/quickshell" -p "$SB1/Shell.qml" >/dev/null 2>&1 &
SANDBOX_PIDS+=($!)
sleep 0.2
assert_eq "pre-check spawned 2 extra stray quickshell processes" "3" "$(count_sb_pids "$SB1" quickshell)"

run_in_sb "$SB1" bash "$REPO_ROOT/bin/serpantinumd" restart >/dev/null 2>&1
wait_for_qs_count "$SB1" 1 || true
assert_eq "restart deduplicates down to 1 quickshell" "1" "$(count_sb_pids "$SB1" quickshell)"
assert_eq "restart keeps 1 daemon" "1" "$(count_sb_pids "$SB1" daemon)"

# Test 4: Stop cleans everything without deleting flock lock file
run_in_sb "$SB1" bash "$REPO_ROOT/bin/serpantinumd" stop >/dev/null 2>&1
assert_eq "stop leaves 0 quickshell processes" "0" "$(count_sb_pids "$SB1" quickshell)"
assert_eq "stop leaves 0 daemon processes" "0" "$(count_sb_pids "$SB1" daemon)"
assert_eq "stop preserves lock file inode" "$INODE_BEFORE" "$(stat -c '%i' "$SB1/runtime/serpantinum/serpantinumd.lock")"

# Test 5: Concurrent `bin/serpantinum msg` race from cold stopped state starts strictly 1 daemon
SB2="$(setup_sandbox cold_cli_race)"
cold_pids=()
for _ in 1 2 3 4 5; do
    run_in_sb "$SB2" bash "$REPO_ROOT/bin/serpantinum" msg toggle clipboard >/dev/null 2>&1 &
    cold_pids+=($!)
    SANDBOX_PIDS+=($!)
done
for p in "${cold_pids[@]}"; do
    wait "$p" || true
done
wait_for_qs_count "$SB2" 1 || true
sleep 0.3
assert_eq "cold ensure_daemon race starts only 1 quickshell" "1" "$(count_sb_pids "$SB2" quickshell)"
assert_eq "cold ensure_daemon race leaves only 1 daemon" "1" "$(count_sb_pids "$SB2" daemon)"
assert_eq "cold ensure_daemon race dispatches all 5 ipc calls" "5" "$(wc -l < "$SB2/qs_ipc.log" | tr -d ' ')"

# Test 6: Switching WAYLAND_DISPLAY replaces previous display's daemon cleanly
touch "$SB2/runtime/wayland-2"
SB_WAYLAND_DISPLAY="wayland-2" run_in_sb "$SB2" bash "$REPO_ROOT/bin/serpantinumd" start >/dev/null 2>&1 &
SANDBOX_PIDS+=($!)
SB_WAYLAND_DISPLAY="wayland-2" wait_for_qs_count "$SB2" 1 || true
sleep 0.3
assert_eq "new display has 1 quickshell" "1" "$(SB_WAYLAND_DISPLAY="wayland-2" count_sb_pids "$SB2" quickshell)"
assert_eq "old display wayland-1 daemon stopped cleanly" "0" "$(SB_WAYLAND_DISPLAY="wayland-1" count_sb_pids "$SB2" quickshell)"

# Test 7: SERPANTINUM_INSTALLER=1 / installer cache paths never leak into restarted quickshell or CLI IPC
SB3="$(setup_sandbox installer_env_isolation)"
mkdir -p "$SB3/installer_cache/src/quickshell" "$SB3/installed/bin"
: > "$SB3/installer_cache/src/quickshell/Shell.qml"
cp "$REPO_ROOT/bin/serpantinumd" "$REPO_ROOT/bin/serpantinum" "$SB3/installed/bin/"
chmod +x "$SB3/installed/bin/"*
ln -s "$REPO_ROOT/src" "$SB3/installed/src"

env -u MAIN_QML -u QS_DIR -u SERPANTINUM_DIR -u I18N_DIR \
    HOME="$SB3/home" \
    XDG_CONFIG_HOME="$SB3/home/.config" \
    XDG_STATE_HOME="$SB3/home/.local/state" \
    XDG_CACHE_HOME="$SB3/home/.cache" \
    XDG_RUNTIME_DIR="$SB3/runtime" \
    SERPANTINUM_RUNTIME_DIR="$SB3/runtime/serpantinum" \
    SERPANTINUM_INSTALLER="1" \
    SERPANTINUM_DIR="$SB3/installer_cache/src" \
    MAIN_QML="$SB3/installer_cache/src/quickshell/Shell.qml" \
    QS_DIR="$SB3/installer_cache/src/quickshell" \
    I18N_DIR="$SB3/installer_cache/src/assets/languages" \
    SUDO_PROMPT="[serpantinum-sudo] " \
    PROJECT_ROOT="$SB3/installer_cache" \
    SERP_FAILED_PKGS_FILE="$SB3/installer_cache/.failed_pkgs" \
    QS_STARTED_LOG="$SB3/qs_started.log" \
    QS_IPC_LOG="$SB3/qs_ipc.log" \
    WAYLAND_DISPLAY="wayland-1" \
    DESKTOP_SESSION="hyprland" \
    XDG_CURRENT_DESKTOP="Hyprland" \
    HYPRLAND_INSTANCE_SIGNATURE="sig1" \
    PATH="$SB3/bin:/usr/bin:/bin" \
    bash "$SB3/installed/bin/serpantinumd" start >/dev/null 2>&1 &
SANDBOX_PIDS+=($!)

for _ in $(seq 1 40); do
    if [ -s "$SB3/qs_started.log" ] && [ -s "$SB3/runtime/serpantinum/serpantinumd.pid" ]; then
        break
    fi
    sleep 0.1
done

QS_CHILD_PID="$(cut -d'|' -f1 "$SB3/qs_started.log" | head -n1)"
assert_eq "daemon strips SUDO_PROMPT from quickshell env" "" "$(tr '\0' '\n' < "/proc/$QS_CHILD_PID/environ" 2>/dev/null | grep '^SUDO_PROMPT=' || true)"
assert_eq "daemon strips PROJECT_ROOT from quickshell env" "" "$(tr '\0' '\n' < "/proc/$QS_CHILD_PID/environ" 2>/dev/null | grep '^PROJECT_ROOT=' || true)"
assert_eq "daemon strips SERP_FAILED_PKGS_FILE from quickshell env" "" "$(tr '\0' '\n' < "/proc/$QS_CHILD_PID/environ" 2>/dev/null | grep '^SERP_FAILED_PKGS_FILE=' || true)"

env -u MAIN_QML -u QS_DIR -u SERPANTINUM_DIR \
    HOME="$SB3/home" \
    XDG_CONFIG_HOME="$SB3/home/.config" \
    XDG_STATE_HOME="$SB3/home/.local/state" \
    XDG_CACHE_HOME="$SB3/home/.cache" \
    XDG_RUNTIME_DIR="$SB3/runtime" \
    SERPANTINUM_RUNTIME_DIR="$SB3/runtime/serpantinum" \
    SERPANTINUM_INSTALLER="1" \
    SERPANTINUM_DIR="$SB3/installer_cache/src" \
    MAIN_QML="$SB3/installer_cache/src/quickshell/Shell.qml" \
    QS_STARTED_LOG="$SB3/qs_started.log" \
    QS_IPC_LOG="$SB3/qs_ipc.log" \
    WAYLAND_DISPLAY="wayland-1" \
    PATH="$SB3/bin:/usr/bin:/bin" \
    bash "$SB3/installed/bin/serpantinum" msg toggle launcher >/dev/null 2>&1

assert_eq "daemon ignores SERPANTINUM_INSTALLER cache path" "$SB3/installed/src/quickshell/Shell.qml" "$(sed -n 's/.*-p \([^ ]*\).*/\1/p' "$SB3/qs_started.log" | head -n1)"
assert_eq "cli msg uses installed Shell.qml matching daemon" "$SB3/installed/src/quickshell/Shell.qml" "$(sed -n 's/.*-p \([^ ]*\).*/\1/p' "$SB3/qs_ipc.log" | head -n1)"

# Test 8: Stale QS_DIR/MAIN_QML/I18N_DIR/SERPANTINUM_DIR from an older versions/<old> tree must not bleed into versions/<new>
SB4="$(setup_sandbox versioned_upgrade_env_isolation)"
OLD_VER="$SB4/base/versions/2.9.1.49-aaaa"
NEW_VER="$SB4/base/versions/2.9.1.52-bbbb"
mkdir -p "$OLD_VER/src/quickshell" "$OLD_VER/src/assets/languages" "$NEW_VER/bin"
: > "$OLD_VER/src/quickshell/Shell.qml"
cp "$REPO_ROOT/bin/serpantinumd" "$REPO_ROOT/bin/serpantinum" "$NEW_VER/bin/"
chmod +x "$NEW_VER/bin/"*
ln -s "$REPO_ROOT/src" "$NEW_VER/src"
ln -s "versions/2.9.1.52-bbbb" "$SB4/base/current"

env -u MAIN_QML -u QS_DIR -u SERPANTINUM_DIR -u I18N_DIR -u SERPANTINUM_INSTALLER \
    HOME="$SB4/home" \
    XDG_CONFIG_HOME="$SB4/home/.config" \
    XDG_STATE_HOME="$SB4/home/.local/state" \
    XDG_CACHE_HOME="$SB4/home/.cache" \
    XDG_RUNTIME_DIR="$SB4/runtime" \
    SERPANTINUM_RUNTIME_DIR="$SB4/runtime/serpantinum" \
    SERPANTINUM_DIR="$OLD_VER/src" \
    MAIN_QML="$OLD_VER/src/quickshell/Shell.qml" \
    QS_DIR="$OLD_VER/src/quickshell" \
    I18N_DIR="$OLD_VER/src/assets/languages" \
    QS_STARTED_LOG="$SB4/qs_started.log" \
    QS_IPC_LOG="$SB4/qs_ipc.log" \
    WAYLAND_DISPLAY="wayland-1" \
    DESKTOP_SESSION="hyprland" \
    XDG_CURRENT_DESKTOP="Hyprland" \
    HYPRLAND_INSTANCE_SIGNATURE="sig1" \
    PATH="$SB4/bin:/usr/bin:/bin" \
    bash "$SB4/base/current/bin/serpantinumd" start >/dev/null 2>&1 &
SANDBOX_PIDS+=($!)

for _ in $(seq 1 40); do
    if [ -s "$SB4/qs_started.log" ] && [ -s "$SB4/runtime/serpantinum/serpantinumd.pid" ]; then
        break
    fi
    sleep 0.1
done

SB4_QS_PID="$(cut -d'|' -f1 "$SB4/qs_started.log" | head -n1)"
assert_eq "versioned daemon drops stale QS_DIR from older version" "$NEW_VER/src/quickshell" "$(tr '\0' '\n' < "/proc/$SB4_QS_PID/environ" 2>/dev/null | sed -n 's/^QS_DIR=//p' | head -n1)"
assert_eq "versioned daemon drops stale MAIN_QML from older version" "$NEW_VER/src/quickshell/Shell.qml" "$(tr '\0' '\n' < "/proc/$SB4_QS_PID/environ" 2>/dev/null | sed -n 's/^MAIN_QML=//p' | head -n1)"
assert_eq "versioned daemon launches new Shell.qml despite stale env" "$NEW_VER/src/quickshell/Shell.qml" "$(sed -n 's/.*-p \([^ ]*\).*/\1/p' "$SB4/qs_started.log" | head -n1)"

env -u MAIN_QML -u QS_DIR -u SERPANTINUM_DIR -u I18N_DIR -u SERPANTINUM_INSTALLER \
    HOME="$SB4/home" \
    XDG_CONFIG_HOME="$SB4/home/.config" \
    XDG_STATE_HOME="$SB4/home/.local/state" \
    XDG_CACHE_HOME="$SB4/home/.cache" \
    XDG_RUNTIME_DIR="$SB4/runtime" \
    SERPANTINUM_RUNTIME_DIR="$SB4/runtime/serpantinum" \
    SERPANTINUM_DIR="$OLD_VER/src" \
    MAIN_QML="$OLD_VER/src/quickshell/Shell.qml" \
    QS_DIR="$OLD_VER/src/quickshell" \
    I18N_DIR="$OLD_VER/src/assets/languages" \
    QS_STARTED_LOG="$SB4/qs_started.log" \
    QS_IPC_LOG="$SB4/qs_ipc.log" \
    WAYLAND_DISPLAY="wayland-1" \
    PATH="$SB4/bin:/usr/bin:/bin" \
    bash "$SB4/base/current/bin/serpantinum" msg toggle launcher >/dev/null 2>&1

assert_eq "versioned cli drops stale QS_DIR/MAIN_QML for IPC" "$NEW_VER/src/quickshell/Shell.qml" "$(sed -n 's/.*-p \([^ ]*\).*/\1/p' "$SB4/qs_ipc.log" | head -n1)"

make_wayland_sock() {
    local sock_path="$1"
    rm -f "$sock_path"
    python3 -c 'import socket, sys; s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); s.bind(sys.argv[1]); s.listen(1)' "$sock_path"
}

# Test 9: Crash watchdog restarts quickshell after unexpected crash and stops after crash-loop budget
SB5="$(setup_sandbox crash_watchdog)"
make_wayland_sock "$SB5/runtime/wayland-1"
cat > "$SB5/bin/quickshell" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *" ipc "* ]]; then
    exit 0
fi
echo "$$|$*" >> "$QS_STARTED_LOG"
count="$(wc -l < "$QS_STARTED_LOG" | tr -d ' ')"
if [ "$count" -eq 1 ]; then
    exit 1
fi
trap 'exit 0' TERM INT HUP
while true; do
    sleep 0.2 &
    wait $! 2>/dev/null || true
done
EOF
chmod +x "$SB5/bin/quickshell"

SERPANTINUM_CRASH_RESTART_DELAY="0.1" \
SERPANTINUM_CRASH_MAX_RETRIES="3" \
    run_in_sb "$SB5" bash "$REPO_ROOT/bin/serpantinumd" start >/dev/null 2>&1 &
SANDBOX_PIDS+=($!)

wait_for_qs_count "$SB5" 1 || true
for _ in $(seq 1 30); do
    [ "$(wc -l < "$SB5/qs_started.log" | tr -d ' ')" -ge 2 ] && [ "$(count_sb_pids "$SB5" quickshell)" -eq 1 ] && break
    sleep 0.1
done
assert_eq "crash watchdog relaunches crashed quickshell" "2" "$(wc -l < "$SB5/qs_started.log" | tr -d ' ')"
assert_eq "crash watchdog keeps exactly 1 quickshell running" "1" "$(count_sb_pids "$SB5" quickshell)"
assert_eq "crash watchdog keeps 1 daemon running" "1" "$(count_sb_pids "$SB5" daemon)"

run_in_sb "$SB5" bash "$REPO_ROOT/bin/serpantinumd" stop >/dev/null 2>&1
assert_eq "stop after watchdog relaunch leaves 0 quickshell" "0" "$(count_sb_pids "$SB5" quickshell)"
assert_eq "stop after watchdog relaunch leaves 0 daemon" "0" "$(count_sb_pids "$SB5" daemon)"

# Test 10: Repeated rapid crashes hit SERPANTINUM_CRASH_MAX_RETRIES and exit cleanly without spinning
SB6="$(setup_sandbox crash_loop_budget)"
make_wayland_sock "$SB6/runtime/wayland-1"
cat > "$SB6/bin/quickshell" <<'EOF'
#!/usr/bin/env bash
[[ "$*" == *" ipc "* ]] && exit 0
echo "$$|$*" >> "$QS_STARTED_LOG"
exit 1
EOF
chmod +x "$SB6/bin/quickshell"

SERPANTINUM_CRASH_RESTART_DELAY="0.05" \
SERPANTINUM_CRASH_MAX_RETRIES="2" \
    run_in_sb "$SB6" bash "$REPO_ROOT/bin/serpantinumd" start >/dev/null 2>&1
assert_eq "crash loop stops after 1 initial + 2 retries" "3" "$(wc -l < "$SB6/qs_started.log" | tr -d ' ')"
assert_eq "crash loop leaves 0 quickshell" "0" "$(count_sb_pids "$SB6" quickshell)"
assert_eq "crash loop leaves 0 daemon" "0" "$(count_sb_pids "$SB6" daemon)"

# Test 11: MAIN_QML resolution always prefers Shell.qml over bar/Bar.qml even across current symlink
SB7="$(setup_sandbox main_qml_prefers_shell)"
make_wayland_sock "$SB7/runtime/wayland-1"
SB7_REAL="$SB7/versions/2.9.1.68-test"
mkdir -p "$SB7_REAL/bin" "$SB7_REAL/src/quickshell/bar" "$SB7_REAL/src/scripts"
: > "$SB7_REAL/src/quickshell/bar/Bar.qml"
: > "$SB7_REAL/src/quickshell/Shell.qml"
cp -a "$REPO_ROOT/bin/serpantinum" "$SB7_REAL/bin/"
cp -a "$REPO_ROOT/bin/serpantinumd" "$SB7_REAL/bin/"
cp -a "$REPO_ROOT/src/scripts/." "$SB7_REAL/src/scripts/"
ln -s "$SB7_REAL" "$SB7/current"

env -u MAIN_QML -u QS_DIR -u SERPANTINUM_DIR -u I18N_DIR -u SERPANTINUM_INSTALLER \
    SERPANTINUM_RUNTIME_DIR="$SB7/runtime/serpantinum" \
    XDG_RUNTIME_DIR="$SB7/runtime" \
    WAYLAND_DISPLAY="wayland-1" \
    HOME="$SB7/home" \
    QS_LOG_DIR="$SB7/runtime/qslog" \
    QS_IPC_LOG="$SB7/qs_ipc.log" \
    QS_STARTED_LOG="$SB7/qs_started.log" \
    PATH="$SB7/bin:/usr/bin:/bin" \
    bash "$SB7/current/bin/serpantinum" settings open power >/dev/null 2>&1 || true
assert_eq "serpantinum resolves realpath Shell.qml rather than bar/Bar.qml" "$SB7_REAL/src/quickshell/Shell.qml" "$(sed -n 's/.*-p \([^ ]*\).*/\1/p' "$SB7/qs_ipc.log" | head -n1)"

: > "$SB7/qs_ipc.log"
mkdir -p "$SB7/mock_grim"
cat > "$SB7/mock_grim/grim" <<'EOF'
#!/usr/bin/env bash
out="${@: -1}"
: > "$out"
EOF
chmod +x "$SB7/mock_grim/grim"
env -u MAIN_QML -u QS_DIR -u SERPANTINUM_DIR -u I18N_DIR -u SERPANTINUM_INSTALLER \
    SERPANTINUM_RUNTIME_DIR="$SB7/runtime/serpantinum" \
    XDG_RUNTIME_DIR="$SB7/runtime" \
    WAYLAND_DISPLAY="wayland-1" \
    HOME="$SB7/home" \
    QS_LOG_DIR="$SB7/runtime/qslog" \
    QS_IPC_LOG="$SB7/qs_ipc.log" \
    QS_STARTED_LOG="$SB7/qs_started.log" \
    PATH="$SB7/mock_grim:$SB7/bin:/usr/bin:/bin" \
    bash "$SB7/current/bin/serpantinum" screenshot >/dev/null 2>&1 || true
assert_eq "serpantinum screenshot passes realpath Shell.qml to quickshell ipc" "$SB7_REAL/src/quickshell/Shell.qml" "$(sed -n 's/.*-p \([^ ]*\).*/\1/p' "$SB7/qs_ipc.log" | head -n1)"

echo "Passed: $PASS, Failed: $FAIL"
[ "$FAIL" -eq 0 ]
