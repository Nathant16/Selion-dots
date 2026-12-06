#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SUSPEND_SH="$REPO_ROOT/src/scripts/system/suspend.sh"
HIBERNATE_SH="$REPO_ROOT/src/scripts/system/hibernate.sh"
CLAMSHELL_SH="$REPO_ROOT/src/scripts/system/clamshell.sh"
SERVICE_SH="$REPO_ROOT/install/modules/service.sh"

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

assert_contains() {
    local label="$1" needle="$2" haystack="$3"
    if [[ "$haystack" == *"$needle"* ]]; then
        PASS=$((PASS + 1))
    else
        echo "FAIL: $label (missing '$needle')"
        FAIL=$((FAIL + 1))
    fi
}

assert_not_contains() {
    local label="$1" needle="$2" haystack="$3"
    if [[ "$haystack" != *"$needle"* ]]; then
        PASS=$((PASS + 1))
    else
        echo "FAIL: $label (unexpected '$needle')"
        FAIL=$((FAIL + 1))
    fi
}

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

setup_sleep_sandbox() {
    local name="$1"
    local sb="$TMP_ROOT/$name"
    mkdir -p "$sb/bin" "$sb/systemd" "$sb/runtime/serpantinum/lock" "$sb/cache" "$sb/state" "$sb/config/serpantinum"
    : > "$sb/log"

    cat > "$sb/lock.sh" <<EOF
#!/usr/bin/env bash
echo "lock \$*" >> "$sb/log"
if [[ "\${1:-}" == "--static" || "\${1:-}" == "--sleep" ]]; then
    touch "$sb/runtime/serpantinum/lock/locked"
fi
exit 0
EOF
    chmod +x "$sb/lock.sh"

    cat > "$sb/monitor_manager.py" <<EOF
#!/usr/bin/env python3
import sys
with open("$sb/log", "a", encoding="utf-8") as f:
    f.write("monitor " + " ".join(sys.argv[1:]) + "\n")
EOF
    chmod +x "$sb/monitor_manager.py"

    cat > "$sb/bin/quickshell" <<EOF
#!/usr/bin/env bash
echo "quickshell \$*" >> "$sb/log"
exit 0
EOF
    cat > "$sb/bin/systemctl" <<EOF
#!/usr/bin/env bash
echo "systemctl \$*" >> "$sb/log"
exit 0
EOF
    cat > "$sb/bin/timeout" <<EOF
#!/usr/bin/env bash
shift
exec "\$@"
EOF
    chmod +x "$sb/bin/quickshell" "$sb/bin/systemctl" "$sb/bin/timeout"
    echo "$sb"
}

echo "== 1. suspend.sh static locks before sleep and recovers DPMS/lock after wake =="
sb1="$(setup_sleep_sandbox s1)"
env -i PATH="$sb1/bin:/usr/bin:/bin" HOME="$sb1" \
    XDG_RUNTIME_DIR="$sb1/runtime" XDG_CACHE_HOME="$sb1/cache" XDG_CONFIG_HOME="$sb1/config" \
    SERP_LOCK_SCRIPT="$sb1/lock.sh" \
    SERP_LOCK_FILE="$sb1/runtime/serpantinum/lock/locked" \
    SERP_MONITOR_SCRIPT="$sb1/monitor_manager.py" \
    SERP_QUICKSHELL_BIN="$sb1/bin/quickshell" \
    SERP_QUICKSHELL_RUNNING="1" \
    SERP_SYSTEMD_DIR="$sb1/systemd" \
    SERP_NVIDIA_MODULE_VERSION_FILE="$sb1/no_nvidia" \
    SERP_PROC_MOUNTS_FILE="$sb1/no_mounts" \
    SERP_LOCK_POLL_INTERVAL="0.01" \
    SERP_LOCK_WAIT_STEPS="5" \
    bash "$SUSPEND_SH"

log1="$(cat "$sb1/log")"
expected_s1=$'lock --sleep\nsystemctl suspend\nlock --reauth\nquickshell -p '"$REPO_ROOT/src/quickshell/Shell.qml"$' ipc --any-display call idle wake\nmonitor ensure-active'
assert_eq "suspend.sh lifecycle order" "$expected_s1" "$log1"

echo "== 2. hibernate.sh static locks before hibernate and recovers DPMS/lock after wake =="
sb2="$(setup_sleep_sandbox s2)"
env -i PATH="$sb2/bin:/usr/bin:/bin" HOME="$sb2" \
    XDG_RUNTIME_DIR="$sb2/runtime" XDG_CACHE_HOME="$sb2/cache" XDG_CONFIG_HOME="$sb2/config" \
    SERP_LOCK_SCRIPT="$sb2/lock.sh" \
    SERP_LOCK_FILE="$sb2/runtime/serpantinum/lock/locked" \
    SERP_MONITOR_SCRIPT="$sb2/monitor_manager.py" \
    SERP_QUICKSHELL_BIN="$sb2/bin/quickshell" \
    SERP_QUICKSHELL_RUNNING="1" \
    SERP_SYSTEMD_DIR="$sb2/systemd" \
    SERP_NVIDIA_MODULE_VERSION_FILE="$sb2/no_nvidia" \
    SERP_PROC_MOUNTS_FILE="$sb2/no_mounts" \
    SERP_LOCK_POLL_INTERVAL="0.01" \
    SERP_LOCK_WAIT_STEPS="5" \
    bash "$HIBERNATE_SH"

log2="$(cat "$sb2/log")"
expected_s2=$'lock --sleep\nsystemctl hibernate\nlock --reauth\nquickshell -p '"$REPO_ROOT/src/quickshell/Shell.qml"$' ipc --any-display call idle wake\nmonitor ensure-active'
assert_eq "hibernate.sh lifecycle order" "$expected_s2" "$log2"

echo "== 3. suspend.sh --locked skips duplicate lock but still recovers on wake =="
sb3="$(setup_sleep_sandbox s3)"
env -i PATH="$sb3/bin:/usr/bin:/bin" HOME="$sb3" \
    XDG_RUNTIME_DIR="$sb3/runtime" XDG_CACHE_HOME="$sb3/cache" XDG_CONFIG_HOME="$sb3/config" \
    SERP_LOCK_SCRIPT="$sb3/lock.sh" \
    SERP_LOCK_FILE="$sb3/runtime/serpantinum/lock/locked" \
    SERP_MONITOR_SCRIPT="$sb3/monitor_manager.py" \
    SERP_QUICKSHELL_BIN="$sb3/bin/quickshell" \
    SERP_QUICKSHELL_RUNNING="1" \
    SERP_SYSTEMD_DIR="$sb3/systemd" \
    SERP_NVIDIA_MODULE_VERSION_FILE="$sb3/no_nvidia" \
    SERP_PROC_MOUNTS_FILE="$sb3/no_mounts" \
    bash "$SUSPEND_SH" --locked

log3="$(cat "$sb3/log")"
assert_not_contains "--locked skips lock creation" "lock --sleep" "$log3"
assert_contains "--locked still pauses fingerprint/PAM auth" "lock --pause-auth" "$log3"
assert_contains "--locked still wakes idle IPC" "call idle wake" "$log3"
assert_contains "--locked still runs ensure-active" "monitor ensure-active" "$log3"

echo "== 3b. suspend.sh still releases PAM/fprintd when lock sentinel already exists =="
sb3b="$(setup_sleep_sandbox s3b)"
touch "$sb3b/runtime/serpantinum/lock/locked"
env -i PATH="$sb3b/bin:/usr/bin:/bin" HOME="$sb3b" \
    XDG_RUNTIME_DIR="$sb3b/runtime" XDG_CACHE_HOME="$sb3b/cache" XDG_CONFIG_HOME="$sb3b/config" \
    SERP_LOCK_SCRIPT="$sb3b/lock.sh" \
    SERP_LOCK_FILE="$sb3b/runtime/serpantinum/lock/locked" \
    SERP_MONITOR_SCRIPT="$sb3b/monitor_manager.py" \
    SERP_QUICKSHELL_BIN="$sb3b/bin/quickshell" \
    SERP_QUICKSHELL_RUNNING="1" \
    SERP_SYSTEMD_DIR="$sb3b/systemd" \
    SERP_NVIDIA_MODULE_VERSION_FILE="$sb3b/no_nvidia" \
    SERP_PROC_MOUNTS_FILE="$sb3b/no_mounts" \
    bash "$SUSPEND_SH"

log3b="$(cat "$sb3b/log")"
expected_s3b=$'lock --sleep\nsystemctl suspend\nlock --reauth\nquickshell -p '"$REPO_ROOT/src/quickshell/Shell.qml"$' ipc --any-display call idle wake\nmonitor ensure-active'
assert_eq "pre-locked suspend pauses fpPam before suspend" "$expected_s3b" "$log3b"

echo "== 4. failed suspend propagates non-zero and skips wake recovery =="
sb4="$(setup_sleep_sandbox s4)"
cat > "$sb4/bin/systemctl" <<EOF
#!/usr/bin/env bash
echo "systemctl \$* FAIL" >> "$sb4/log"
exit 1
EOF
chmod +x "$sb4/bin/systemctl"
set +e
env -i PATH="$sb4/bin:/usr/bin:/bin" HOME="$sb4" \
    XDG_RUNTIME_DIR="$sb4/runtime" XDG_CACHE_HOME="$sb4/cache" XDG_CONFIG_HOME="$sb4/config" \
    SERP_LOCK_SCRIPT="$sb4/lock.sh" \
    SERP_LOCK_FILE="$sb4/runtime/serpantinum/lock/locked" \
    SERP_MONITOR_SCRIPT="$sb4/monitor_manager.py" \
    SERP_QUICKSHELL_BIN="$sb4/bin/quickshell" \
    SERP_QUICKSHELL_RUNNING="1" \
    SERP_SYSTEMD_DIR="$sb4/systemd" \
    SERP_NVIDIA_MODULE_VERSION_FILE="$sb4/no_nvidia" \
    SERP_PROC_MOUNTS_FILE="$sb4/no_mounts" \
    SERP_LOCK_POLL_INTERVAL="0.01" \
    SERP_LOCK_WAIT_STEPS="5" \
    bash "$SUSPEND_SH"
rc4=$?
set -e
assert_eq "failed suspend exit code" "1" "$rc4"
assert_contains "failed suspend re-enables lock auth" "lock --reauth" "$(cat "$sb4/log")"
assert_not_contains "failed suspend skips wake" "call idle wake" "$(cat "$sb4/log")"

echo "== 5. clamshell.sh close delegates to suspend.sh == "
assert_contains "clamshell uses suspend.sh" 'suspend.sh' "$(cat "$CLAMSHELL_SH")"
assert_not_contains "clamshell avoids raw systemctl suspend" 'systemctl suspend' "$(cat "$CLAMSHELL_SH")"

echo "== 6. setup_nvidia_power_management on proprietary NVIDIA (Arch & Fedora drop-in fallback) =="
nv_sb="$TMP_ROOT/nv_sb"
mkdir -p "$nv_sb/sys/sys/bus/pci/devices/0000:01:00.0" "$nv_sb/sys/drivers/nvidia"
printf '0x10de\n' > "$nv_sb/sys/sys/bus/pci/devices/0000:01:00.0/vendor"
printf '0x030000\n' > "$nv_sb/sys/sys/bus/pci/devices/0000:01:00.0/class"
ln -s "$nv_sb/sys/drivers/nvidia" "$nv_sb/sys/sys/bus/pci/devices/0000:01:00.0/driver"

mkdir -p "$nv_sb/usr_units" "$nv_sb/etc_root/etc/systemd/system" "$nv_sb/bin"
for u in nvidia-suspend.service nvidia-hibernate.service nvidia-resume.service nvidia-suspend-then-hibernate.service \
         systemd-suspend.service systemd-hibernate.service systemd-suspend-then-hibernate.service; do
    touch "$nv_sb/usr_units/$u"
done

cat > "$nv_sb/enable_stub" <<EOF
#!/usr/bin/env bash
echo "\$*" >> "$nv_sb/enabled_units"
EOF
chmod +x "$nv_sb/enable_stub"

env SERP_SYS_ROOT="$nv_sb/sys" \
    SERP_PROC_ROOT="$nv_sb/sys" \
    SERP_ETC_ROOT="$nv_sb/etc_root" \
    SERP_TEST_NO_SUDO="1" \
    SERP_FORCE_NVIDIA_TMP="1" \
    SERP_SYSTEMD_UNIT_DIRS="$nv_sb/etc_root/etc/systemd/system:$nv_sb/usr_units" \
    SERP_SYSTEMD_ENABLE_CMD="$nv_sb/enable_stub" \
    bash -euo pipefail -c 'source "'"$SERVICE_SH"'"; setup_nvidia_power_management systemd; setup_nvidia_power_management systemd'

modprobe_text="$(cat "$nv_sb/etc_root/etc/modprobe.d/99-selion-nvidia.conf")"
assert_contains "modprobe preserves VRAM" "NVreg_PreserveVideoMemoryAllocations=1" "$modprobe_text"
assert_contains "modprobe sets /var/tmp" "NVreg_TemporaryFilePath=/var/tmp" "$modprobe_text"
assert_contains "modprobe sets nvidia_drm modeset & fbdev" "options nvidia_drm modeset=1 fbdev=1" "$modprobe_text"

enabled_text="$(cat "$nv_sb/enabled_units")"
for u in nvidia-suspend.service nvidia-hibernate.service nvidia-resume.service nvidia-suspend-then-hibernate.service; do
    assert_contains "enables $u" "$u" "$enabled_text"
    assert_not_contains "never uses --now on $u" "--now" "$enabled_text"
done

for u in systemd-suspend.service systemd-hibernate.service systemd-suspend-then-hibernate.service; do
    dropin="$nv_sb/etc_root/etc/systemd/system/${u}.d/10-selion-nvidia-no-freeze-session.conf"
    if [ -f "$dropin" ]; then
        assert_contains "dropin sets freeze=false for $u" 'SYSTEMD_SLEEP_FREEZE_USER_SESSIONS=false' "$(cat "$dropin")"
    else
        echo "FAIL: missing freeze drop-in for $u"
        FAIL=$((FAIL + 1))
    fi
done

echo "== 7. skips duplicate drop-in when distro already provides SYSTEMD_SLEEP_FREEZE_USER_SESSIONS =="
mkdir -p "$nv_sb/usr_units/systemd-suspend.service.d"
printf '[Service]\nEnvironment="SYSTEMD_SLEEP_FREEZE_USER_SESSIONS=false"\n' > "$nv_sb/usr_units/systemd-suspend.service.d/10-nvidia-no-freeze-session.conf"
env SERP_SYS_ROOT="$nv_sb/sys" \
    SERP_PROC_ROOT="$nv_sb/sys" \
    SERP_ETC_ROOT="$nv_sb/etc_root" \
    SERP_TEST_NO_SUDO="1" \
    SERP_FORCE_NVIDIA_TMP="1" \
    SERP_SYSTEMD_UNIT_DIRS="$nv_sb/etc_root/etc/systemd/system:$nv_sb/usr_units" \
    SERP_SYSTEMD_ENABLE_CMD="$nv_sb/enable_stub" \
    bash -euo pipefail -c 'source "'"$SERVICE_SH"'"; setup_nvidia_power_management systemd'

if [ ! -f "$nv_sb/etc_root/etc/systemd/system/systemd-suspend.service.d/10-selion-nvidia-no-freeze-session.conf" ]; then
    PASS=$((PASS + 1))
else
    echo "FAIL: should remove redundant Selion drop-in when distro drop-in exists"
    FAIL=$((FAIL + 1))
fi

echo "== 8. nouveau cleans Selion proprietary configs and skips NVIDIA units =="
nouv_sb="$TMP_ROOT/nouv_sb"
mkdir -p "$nouv_sb/sys/sys/bus/pci/devices/0000:01:00.0" "$nouv_sb/sys/drivers/nouveau" "$nouv_sb/usr_units" "$nouv_sb/etc_root/etc/modprobe.d"
printf '0x10de\n' > "$nouv_sb/sys/sys/bus/pci/devices/0000:01:00.0/vendor"
printf '0x030000\n' > "$nouv_sb/sys/sys/bus/pci/devices/0000:01:00.0/class"
ln -s "$nouv_sb/sys/drivers/nouveau" "$nouv_sb/sys/sys/bus/pci/devices/0000:01:00.0/driver"
cp "$nv_sb/etc_root/etc/modprobe.d/99-selion-nvidia.conf" "$nouv_sb/etc_root/etc/modprobe.d/99-selion-nvidia.conf"
touch "$nouv_sb/usr_units/nvidia-suspend.service"
: > "$nouv_sb/enabled_units"
env SERP_SYS_ROOT="$nouv_sb/sys" \
    SERP_PROC_ROOT="$nouv_sb/sys" \
    SERP_ETC_ROOT="$nouv_sb/etc_root" \
    SERP_TEST_NO_SUDO="1" \
    SERP_SYSTEMD_UNIT_DIRS="$nouv_sb/usr_units" \
    SERP_SYSTEMD_ENABLE_CMD="$nv_sb/enable_stub" \
    bash -euo pipefail -c 'source "'"$SERVICE_SH"'"; : > "'"$nv_sb/enabled_units"'"; setup_nvidia_power_management systemd'

if [ ! -e "$nouv_sb/etc_root/etc/modprobe.d/99-selion-nvidia.conf" ]; then
    PASS=$((PASS + 1))
else
    echo "FAIL: nouveau should clean stale Selion 99-selion-nvidia.conf"
    FAIL=$((FAIL + 1))
fi
assert_eq "nouveau enables no nvidia units" "" "$(cat "$nv_sb/enabled_units")"

echo "== 9. Hyprland general.lua & QML wake wiring checks =="
general_lua="$(cat "$REPO_ROOT/compositors/hyprland/default/general.lua")"
assert_contains "mouse_move_enables_dpms enabled" "mouse_move_enables_dpms = true" "$general_lua"
assert_contains "key_press_enables_dpms enabled" "key_press_enables_dpms = true" "$general_lua"

idle_qml="$(cat "$REPO_ROOT/src/quickshell/idle/Idle.qml")"
assert_contains "Idle exposes wake IPC" "function wake(): void { idleRoot.handleSystemWake(); }" "$idle_qml"
assert_contains "Idle handleSystemWake restores DPMS unconditionally" "idleRoot.restoreDpmsAfterWake();" "$idle_qml"
assert_contains "Idle suspend uses sleep-safe static lock" "idleRoot.sleepLockSession();" "$idle_qml"
assert_not_contains "Idle drops unsafe hyprctl repl cursor move" "hl.dsp.cursor.move" "$idle_qml"

lock_qml="$(cat "$REPO_ROOT/src/quickshell/lock/Lock.qml")"
assert_contains "Lock has wakeRefresh" "function wakeRefresh()" "$lock_qml"
assert_contains "Lock has sleepPaused guard" "property bool sleepPaused" "$lock_qml"
assert_contains "Lock has lockForSleep" "function lockForSleep()" "$lock_qml"
assert_contains "Lock has pauseAuthForSleep" "function pauseAuthForSleep()" "$lock_qml"
assert_contains "Lock has lockSentinelFallbackTimer" "lockSentinelFallbackTimer" "$lock_qml"
assert_contains "Lock pauses SysData during sleep" "setSysDataSleepPaused(true)" "$lock_qml"
assert_contains "Idle pauses SysData during sleep" "setSysDataSleepPaused(true)" "$idle_qml"

sysdata_qml="$(cat "$REPO_ROOT/src/quickshell/singletons/info/SysData.qml")"
assert_contains "SysData exposes sleepPaused gate" "property bool sleepPaused: false" "$sysdata_qml"
assert_contains "SysData gates streamProc with sleepPaused" "!root.sleepPaused" "$sysdata_qml"

echo "== 10. NVIDIA kernel/disk mismatch guard & unresponsive FUSE mount warning =="
sb_nv="$(setup_sleep_sandbox s_nv_mismatch)"
mkdir -p "$sb_nv/fw/620.85.02" "$sb_nv/libs"
printf '620.73.04\n' > "$sb_nv/mod_ver"
touch "$sb_nv/libs/libGLX_nvidia.so.620.85.02"
cat > "$sb_nv/bin/notify-send" <<EOF
#!/usr/bin/env bash
echo "notify \$*" >> "$sb_nv/log"
exit 0
EOF
chmod +x "$sb_nv/bin/notify-send"

set +e
env -i PATH="$sb_nv/bin:/usr/bin:/bin" HOME="$sb_nv" \
    XDG_RUNTIME_DIR="$sb_nv/runtime" XDG_CACHE_HOME="$sb_nv/cache" XDG_CONFIG_HOME="$sb_nv/config" \
    SERP_LOCK_SCRIPT="$sb_nv/lock.sh" \
    SERP_LOCK_FILE="$sb_nv/runtime/serpantinum/lock/locked" \
    SERP_MONITOR_SCRIPT="$sb_nv/monitor_manager.py" \
    SERP_QUICKSHELL_BIN="$sb_nv/bin/quickshell" \
    SERP_QUICKSHELL_RUNNING="1" \
    SERP_SYSTEMD_DIR="$sb_nv/systemd" \
    SERP_NVIDIA_MODULE_VERSION_FILE="$sb_nv/mod_ver" \
    SERP_NVIDIA_FIRMWARE_DIRS="$sb_nv/fw" \
    SERP_NVIDIA_LIB_DIRS="$sb_nv/libs" \
    SERP_PROC_MOUNTS_FILE="$sb_nv/no_mounts" \
    SERP_LOCK_POLL_INTERVAL="0.01" \
    SERP_LOCK_WAIT_STEPS="5" \
    bash "$SUSPEND_SH" >/dev/null 2>&1
rc_nv=$?
set -e
log_nv="$(cat "$sb_nv/log")"
assert_eq "stale nvidia kernel module aborts suspend" "1" "$rc_nv"
assert_contains "stale nvidia notifies user" "notify -u critical" "$log_nv"
assert_not_contains "stale nvidia avoids systemctl suspend" "systemctl suspend" "$log_nv"
assert_contains "stale nvidia re-enables lock auth" "lock --reauth" "$log_nv"

: > "$sb_nv/log"
mkdir -p "$sb_nv/fw/620.73.04"
touch "$sb_nv/libs/libGLX_nvidia.so.620.73.04"
printf 'Hosting-Dev /mnt/missing_sshfs fuse.sshfs rw 0 0\n' > "$sb_nv/mounts"
env -i PATH="$sb_nv/bin:/usr/bin:/bin" HOME="$sb_nv" \
    XDG_RUNTIME_DIR="$sb_nv/runtime" XDG_CACHE_HOME="$sb_nv/cache" XDG_CONFIG_HOME="$sb_nv/config" \
    SERP_LOCK_SCRIPT="$sb_nv/lock.sh" \
    SERP_LOCK_FILE="$sb_nv/runtime/serpantinum/lock/locked" \
    SERP_MONITOR_SCRIPT="$sb_nv/monitor_manager.py" \
    SERP_QUICKSHELL_BIN="$sb_nv/bin/quickshell" \
    SERP_QUICKSHELL_RUNNING="1" \
    SERP_SYSTEMD_DIR="$sb_nv/systemd" \
    SERP_NVIDIA_MODULE_VERSION_FILE="$sb_nv/mod_ver" \
    SERP_NVIDIA_FIRMWARE_DIRS="$sb_nv/fw" \
    SERP_NVIDIA_LIB_DIRS="$sb_nv/libs" \
    SERP_PROC_MOUNTS_FILE="$sb_nv/mounts" \
    SERP_LOCK_POLL_INTERVAL="0.01" \
    SERP_LOCK_WAIT_STEPS="5" \
    bash "$SUSPEND_SH" >/dev/null 2>&1
log_fuse="$(cat "$sb_nv/log")"
assert_contains "unresponsive fuse mount logs warning" "Unresponsive network mount" "$log_fuse"
assert_contains "unresponsive fuse mount still allows systemctl suspend" "systemctl suspend" "$log_fuse"

echo "PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
