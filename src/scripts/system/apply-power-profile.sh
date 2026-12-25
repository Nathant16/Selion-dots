#!/usr/bin/env bash
# ==============================================================================
# Selion Hardware Power Helper
# Privileged sysfs/sysctl executor with strict desktop safety & class filtering.
# ==============================================================================
set -u

DRY_RUN="${SERP_POWER_DRY_RUN:-0}"
VERBOSE="${SERP_POWER_VERBOSE:-0}"
SYS_ROOT="${SERP_SYS_ROOT:-}"

while [ "$#" -gt 0 ]; do
    case "$1" in
        --dry-run|-n)
            DRY_RUN=1
            shift
            ;;
        --verbose|-v)
            VERBOSE=1
            shift
            ;;
        *)
            break
            ;;
    esac
done

sys_p() {
    local rel="$1"
    if [ -n "$SYS_ROOT" ]; then
        printf '%s/%s\n' "${SYS_ROOT%/}" "${rel#/}"
    else
        printf '%s\n' "$rel"
    fi
}

log_power() {
    local msg="$1"
    if command -v logger >/dev/null 2>&1 && [ -z "$SYS_ROOT" ]; then
        logger -t serpantinum-power -- "$msg" 2>/dev/null || true
    fi
    if [ "$VERBOSE" = "1" ] || [ "$DRY_RUN" = "1" ]; then
        printf '[serpantinum-power] %s\n' "$msg" >&2
    fi
}

write_node() {
    local path="$1"
    local val="$2"
    [ -e "$path" ] || return 0
    local prev="?"
    prev="$(cat "$path" 2>/dev/null || printf '?')"
    if [ "$DRY_RUN" = "1" ]; then
        log_power "DRY-RUN write $path: '$prev' -> '$val'"
        return 0
    fi
    if [ -w "$path" ]; then
        if printf '%s\n' "$val" > "$path" 2>/dev/null; then
            log_power "write $path: '$prev' -> '$val'"
            return 0
        fi
    fi
    return 1
}

get_hardware_profile() {
    local ps_dir="${SERP_SYS_POWER_SUPPLY:-$(sys_p /sys/class/power_supply)}"
    if [ -d "$ps_dir" ]; then
        if compgen -G "$ps_dir/BAT*" >/dev/null 2>&1 || \
           [ -e "$ps_dir/macsmc-battery/charge_control_limit_max" ]; then
            printf 'laptop\n'
            return 0
        fi
        local ps ps_type ps_scope
        for ps in "$ps_dir"/*; do
            [ -e "$ps/type" ] || continue
            ps_type="$(cat "$ps/type" 2>/dev/null | tr '[:upper:]' '[:lower:]')"
            ps_scope="$(cat "$ps/scope" 2>/dev/null | tr '[:upper:]' '[:lower:]')"
            if [ "$ps_type" = "battery" ] && [ "$ps_scope" != "device" ]; then
                printf 'laptop\n'
                return 0
            fi
        done
    fi

    local chassis_file="${SERP_SYS_CHASSIS:-$(sys_p /sys/class/dmi/id/chassis_type)}"
    if [ -r "$chassis_file" ]; then
        case "$(tr -d '[:space:]' < "$chassis_file" 2>/dev/null)" in
            8|9|10|11|14|30|31|32)
                printf 'laptop\n'
                return 0
                ;;
        esac
    fi

    local lid_dir="${SERP_SYS_LID:-${SERP_PROC_LID:-$(sys_p /proc/acpi/button/lid)}}"
    if compgen -G "$lid_dir/*" >/dev/null 2>&1; then
        printf 'laptop\n'
        return 0
    fi

    printf 'desktop\n'
}

apply_cpu_base() {
    local prof="$1"
    local cpu_epp cpu_gov acpi_prof boost_val intel_no_turbo amd_dpm amd_prof_mode

    case "$prof" in
        performance)
            cpu_epp="performance"
            cpu_gov="performance"
            acpi_prof="performance"
            boost_val="1"
            intel_no_turbo="0"
            amd_dpm="high"
            amd_prof_mode="1"
            ;;
        power-saver)
            cpu_epp="power"
            cpu_gov="powersave"
            acpi_prof="low-power"
            boost_val="0"
            intel_no_turbo="1"
            amd_dpm="low"
            amd_prof_mode="2"
            ;;
        balanced)
            cpu_epp="balance_performance"
            cpu_gov="powersave"
            acpi_prof="balanced"
            boost_val="1"
            intel_no_turbo="0"
            amd_dpm="auto"
            amd_prof_mode="0"
            ;;
        *)
            echo "Invalid profile: $prof" >&2
            return 1
            ;;
    esac

    local hw
    hw="$(get_hardware_profile)"

    local p g pb mf
    for p in "$(sys_p /sys/devices/system/cpu/cpufreq)"/policy*/energy_performance_preference; do
        [ -e "$p" ] && write_node "$p" "$cpu_epp" || true
    done
    for g in "$(sys_p /sys/devices/system/cpu)"/cpu*/cpufreq/scaling_governor; do
        [ -e "$g" ] && write_node "$g" "$cpu_gov" || true
    done
    for g in "$(sys_p /sys/devices/system/cpu/cpufreq)"/policy*/scaling_governor; do
        [ -e "$g" ] && write_node "$g" "$cpu_gov" || true
    done

    local acpi_file
    acpi_file="$(sys_p /sys/firmware/acpi/platform_profile)"
    if [ "$hw" = "laptop" ] && [ -e "$acpi_file" ]; then
        write_node "$acpi_file" "$acpi_prof" || true
    fi

    local boost_file intel_nt
    boost_file="$(sys_p /sys/devices/system/cpu/cpufreq/boost)"
    [ -e "$boost_file" ] && write_node "$boost_file" "$boost_val" || true
    for pb in "$(sys_p /sys/devices/system/cpu/cpufreq)"/policy*/boost; do
        [ -e "$pb" ] && write_node "$pb" "$boost_val" || true
    done
    intel_nt="$(sys_p /sys/devices/system/cpu/intel_pstate/no_turbo)"
    [ -e "$intel_nt" ] && write_node "$intel_nt" "$intel_no_turbo" || true

    if [ "$prof" = "balanced" ] || [ "$prof" = "performance" ]; then
        local max_f
        for p in "$(sys_p /sys/devices/system/cpu/cpufreq)"/policy*; do
            [ -f "$p/cpuinfo_max_freq" ] && [ -e "$p/scaling_max_freq" ] || continue
            max_f="$(cat "$p/cpuinfo_max_freq" 2>/dev/null || true)"
            [[ "$max_f" =~ ^[0-9]+$ ]] && write_node "$p/scaling_max_freq" "$max_f" || true
        done
    fi

    local dpm pm
    for dpm in "$(sys_p /sys/class/drm)"/card*/device/power_dpm_force_performance_level; do
        [ -e "$dpm" ] && write_node "$dpm" "$amd_dpm" || true
    done
    for pm in "$(sys_p /sys/class/drm)"/card*/device/pp_power_profile_mode; do
        [ -e "$pm" ] && write_node "$pm" "$amd_prof_mode" || true
    done
}

apply_cpu_max_freq() {
    local khz="$1"
    if ! [[ "$khz" =~ ^[0-9]+$ ]]; then
        echo "Invalid cpu-max-freq: $khz" >&2
        return 1
    fi
    local p
    for p in "$(sys_p /sys/devices/system/cpu/cpufreq)"/policy*; do
        [ -e "$p/scaling_max_freq" ] && write_node "$p/scaling_max_freq" "$khz" || true
    done
    for p in "$(sys_p /sys/devices/system/cpu)"/cpu*/cpufreq; do
        [ -e "$p/scaling_max_freq" ] && write_node "$p/scaling_max_freq" "$khz" || true
    done
}

is_unsafe_pci_device() {
    local pci_dir="$1"
    local pci_class=""
    if [ -f "$pci_dir/class" ]; then
        pci_class="$(cat "$pci_dir/class" 2>/dev/null | tr '[:upper:]' '[:lower:]')"
    fi
    # Never runtime-suspend host bridges, PCIe root/switch ports, GPUs, NVMe, SATA, or USB host controllers
    case "$pci_class" in
        0x0600*|0x0604*|0x0300*|0x0302*|0x0380*|0x0108*|0x0106*|0x0c03*)
            return 0
            ;;
    esac
    # Skip any bridge/device that owns downstream PCI child devices in sysfs
    if compgen -G "$pci_dir/0000:*" >/dev/null 2>&1; then
        return 0
    fi
    if [ -f "$pci_dir/d3cold_allowed" ]; then
        local d3c
        d3c="$(cat "$pci_dir/d3cold_allowed" 2>/dev/null | tr -d '[:space:]')"
        if [ "$d3c" = "0" ]; then
            return 0
        fi
    fi
    return 1
}

apply_aspm() {
    local policy="$1"
    case "$policy" in
        default|performance|powersave|powersupersave) ;;
        *) echo "Invalid ASPM policy: $policy" >&2; return 1 ;;
    esac

    local hw
    hw="$(get_hardware_profile)"
    if [ "$hw" != "laptop" ] && [ "$policy" != "default" ]; then
        log_power "Blocked non-default ASPM ($policy) on desktop profile"
        return 0
    fi

    local aspm_param
    aspm_param="$(sys_p /sys/module/pcie_aspm/parameters/policy)"
    [ -e "$aspm_param" ] && write_node "$aspm_param" "$policy" || true
}

apply_pci_pm() {
    local mode="$1"
    case "$mode" in
        auto|on) ;;
        *) echo "Invalid pci-pm mode: $mode" >&2; return 1 ;;
    esac

    local hw
    hw="$(get_hardware_profile)"
    if [ "$hw" != "laptop" ] && [ "$mode" = "auto" ]; then
        log_power "Blocked PCI runtime PM auto on desktop profile"
        return 0
    fi

    local ctrl pci_dir
    for ctrl in "$(sys_p /sys/bus/pci/devices)"/*/power/control; do
        [ -e "$ctrl" ] || continue
        pci_dir="$(dirname "$(dirname "$ctrl")")"
        if is_unsafe_pci_device "$pci_dir"; then
            log_power "Skipping protected PCI device: $(basename "$pci_dir")"
            continue
        fi
        write_node "$ctrl" "$mode" || true
    done
}

is_protected_usb_device() {
    local udev_dir="$1"
    local dev_name
    dev_name="$(basename "$udev_dir")"

    # Always keep root hubs active
    case "$dev_name" in
        usb*) return 0 ;;
    esac

    local prod="" vendor=""
    prod="$(cat "$udev_dir/product" 2>/dev/null || cat "$udev_dir/../product" 2>/dev/null || true)"
    vendor="$(cat "$udev_dir/idVendor" 2>/dev/null || cat "$udev_dir/../idVendor" 2>/dev/null || true)"
    vendor="$(printf '%s' "$vendor" | tr '[:upper:]' '[:lower:]')"

    local prod_lower
    prod_lower="$(printf '%s' "$prod" | tr '[:upper:]' '[:lower:]')"
    case "$prod_lower" in
        *receiver*|*mouse*|*keyboard*|*touchpad*|*trackpoint*|*pointer*|*dongle*|*wireless*)
            return 0
            ;;
    esac

    case "$vendor" in
        046d|1532|045e|1038|0951|258a|3434|1b1c|04d9|2516)
            return 0
            ;;
    esac

    # Inspect both top-level and every child USB interface bInterfaceClass properly
    local iclass="" iface
    for iface in "$udev_dir/bInterfaceClass" "$udev_dir"/*/bInterfaceClass; do
        [ -f "$iface" ] || continue
        iclass="$(cat "$iface" 2>/dev/null | tr -d '[:space:]')"
        if [ "$iclass" = "03" ]; then
            return 0
        fi
    done

    return 1
}

apply_usb_pm() {
    local mode="$1"
    case "$mode" in
        auto|on) ;;
        *) echo "Invalid usb-pm mode: $mode" >&2; return 1 ;;
    esac

    local hw
    hw="$(get_hardware_profile)"
    if [ "$hw" != "laptop" ] && [ "$mode" = "auto" ]; then
        log_power "Blocked USB autosuspend on desktop profile"
        return 0
    fi

    local uctrl udev_dir
    for uctrl in "$(sys_p /sys/bus/usb/devices)"/*/power/control; do
        [ -e "$uctrl" ] || continue
        udev_dir="$(dirname "$(dirname "$uctrl")")"
        if [ "$mode" = "auto" ] && is_protected_usb_device "$udev_dir"; then
            write_node "$uctrl" "on" || true
            [ -e "$udev_dir/autosuspend_delay_ms" ] && write_node "$udev_dir/autosuspend_delay_ms" "-1" || true
            [ -e "$udev_dir/power/wakeup" ] && write_node "$udev_dir/power/wakeup" "enabled" || true
        else
            write_node "$uctrl" "$mode" || true
        fi
    done
}

apply_wifi_pm() {
    local mode="$1"
    case "$mode" in
        on|off) ;;
        *) echo "Invalid wifi-pm mode: $mode" >&2; return 1 ;;
    esac

    local hw
    hw="$(get_hardware_profile)"
    if [ "$hw" != "laptop" ] && [ "$mode" = "on" ]; then
        log_power "Blocked Wi-Fi power_save on desktop profile"
        return 0
    fi

    command -v iw >/dev/null 2>&1 || return 0
    local w wdev
    for w in "$(sys_p /sys/class/net)"/*/wireless; do
        [ -d "$w" ] || continue
        wdev="$(basename "$(dirname "$w")")"
        [[ "$wdev" =~ ^[a-zA-Z0-9_.:-]+$ ]] || continue
        if [ "$DRY_RUN" = "1" ]; then
            log_power "DRY-RUN iw dev $wdev set power_save $mode"
        else
            iw dev "$wdev" set power_save "$mode" 2>/dev/null || true
            log_power "iw dev $wdev set power_save $mode"
        fi
    done
}

apply_audio_pm() {
    local val="$1" ctrl="$2"
    case "$val" in 0|1) ;; *) echo "Invalid audio-pm val" >&2; return 1 ;; esac
    case "$ctrl" in N|Y) ;; *) echo "Invalid audio-pm ctrl" >&2; return 1 ;; esac

    local hw
    hw="$(get_hardware_profile)"
    if [ "$hw" != "laptop" ] && [ "$val" = "1" ]; then
        log_power "Blocked audio codec power_save on desktop profile"
        return 0
    fi

    local p1 p2
    p1="$(sys_p /sys/module/snd_hda_intel/parameters/power_save)"
    p2="$(sys_p /sys/module/snd_hda_intel/parameters/power_save_controller)"
    [ -e "$p1" ] && write_node "$p1" "$val" || true
    [ -e "$p2" ] && write_node "$p2" "$ctrl" || true
}

apply_vm_pm() {
    local wb="$1" lm="$2" de="$3" nmi="$4"
    local v
    for v in "$wb" "$lm" "$de" "$nmi"; do
        [[ "$v" =~ ^[0-9]+$ ]] || { echo "Invalid vm-pm value: $v" >&2; return 1; }
    done
    [ "$wb" -ge 100 ] && [ "$wb" -le 12000 ] || { echo "Out of range writeback: $wb" >&2; return 1; }
    [ "$lm" -ge 0 ] && [ "$lm" -le 10 ] || { echo "Out of range laptop_mode: $lm" >&2; return 1; }
    [ "$de" -ge 100 ] && [ "$de" -le 12000 ] || { echo "Out of range dirty_expire: $de" >&2; return 1; }
    [ "$nmi" -eq 0 ] || [ "$nmi" -eq 1 ] || { echo "Out of range nmi_watchdog: $nmi" >&2; return 1; }

    local hw
    hw="$(get_hardware_profile)"
    if [ "$hw" != "laptop" ] && { [ "$lm" -gt 0 ] || [ "$wb" -gt 1500 ] || [ "$nmi" -eq 0 ]; }; then
        log_power "Blocked aggressive VM/NMI tuning on desktop profile"
        return 0
    fi

    write_node "$(sys_p /proc/sys/vm/dirty_writeback_centisecs)" "$wb" || true
    write_node "$(sys_p /proc/sys/vm/laptop_mode)" "$lm" || true
    write_node "$(sys_p /proc/sys/vm/dirty_expire_centisecs)" "$de" || true
    write_node "$(sys_p /proc/sys/kernel/nmi_watchdog)" "$nmi" || true
}

apply_ryzen_tdp() {
    local stapm="$1" fast="$2" slow="$3"
    local v
    for v in "$stapm" "$fast" "$slow"; do
        [[ "$v" =~ ^[0-9]+$ ]] || { echo "Invalid TDP: $v" >&2; return 1; }
        [ "$v" -ge 5000 ] && [ "$v" -le 65000 ] || { echo "Out of range TDP: $v" >&2; return 1; }
    done

    local hw
    hw="$(get_hardware_profile)"
    if [ "$hw" != "laptop" ]; then
        log_power "Blocked ryzenadj TDP change on desktop profile"
        return 0
    fi

    local bin=""
    if [ -x /usr/local/bin/ryzenadj ]; then
        bin="/usr/local/bin/ryzenadj"
    elif [ -x /usr/bin/ryzenadj ]; then
        bin="/usr/bin/ryzenadj"
    fi
    [ -n "$bin" ] || return 0
    if [ "$DRY_RUN" = "1" ]; then
        log_power "DRY-RUN $bin --stapm-limit=$stapm --fast-limit=$fast --slow-limit=$slow"
    else
        "$bin" "--stapm-limit=$stapm" "--fast-limit=$fast" "--slow-limit=$slow" >/dev/null 2>&1 || true
        log_power "ryzenadj stapm=$stapm fast=$fast slow=$slow"
    fi
}

apply_bat_threshold() {
    local path="$1" val="$2"
    local resolved
    resolved="$(realpath -m "$path" 2>/dev/null)" || return 1
    case "$val" in
        [0-9]|[0-9][0-9]|100) ;;
        "[0-9]* [0-9]*") ;;
        *)
            if ! [[ "$val" =~ ^[0-9]+([[:space:]][0-9]+)?$ ]]; then
                echo "Invalid threshold value: $val" >&2
                return 1
            fi
            ;;
    esac

    local allowed=0
    local ps_prefix="${SERP_SYS_POWER_SUPPLY:-$(sys_p /sys/class/power_supply)}"
    local sys_devices
    sys_devices="$(sys_p /sys/devices)"
    case "$resolved" in
        "$ps_prefix"/*/charge_control_end_threshold|\
        "$ps_prefix"/*/charge_control_start_threshold|\
        "$ps_prefix"/*/charge_stop_threshold|\
        "$ps_prefix"/*/charge_start_threshold|\
        "$ps_prefix"/macsmc-battery/charge_control_limit_max|\
        "$sys_devices"/*/power_supply/*/charge_control_end_threshold|\
        "$sys_devices"/*/power_supply/*/charge_control_start_threshold|\
        "$sys_devices"/*/power_supply/*/charge_stop_threshold|\
        "$sys_devices"/*/power_supply/*/charge_start_threshold|\
        "$sys_devices"/*/power_supply/macsmc-battery/charge_control_limit_max|\
        "$(sys_p /sys/bus/platform/drivers/ideapad_acpi)"/*/conservation_mode|\
        "$(sys_p /sys/bus/platform/drivers/ideapad_laptop)"/*/conservation_mode|\
        "$(sys_p /sys/devices/platform/ideapad_acpi/conservation_mode)"|\
        "$(sys_p /sys/devices/platform/asus-nb-wmi/charge_control_end_threshold)"|\
        "$(sys_p /sys/devices/platform/lg-laptop/battery_care_limit)"|\
        "$(sys_p /sys/devices/platform/samsung/battery_life_extender)"|\
        "$(sys_p /sys/devices/platform/huawei-wmi/charge_thresholds)")
            allowed=1
            ;;
    esac
    if [ "$allowed" -ne 1 ]; then
        echo "Forbidden battery threshold path: $resolved" >&2
        return 1
    fi
    write_node "$resolved" "$val"
}

if [ "${1:-}" = "--helper" ]; then
    shift
    ACTION="${1:-}"
    shift || true
    case "$ACTION" in
        cpu-base)      apply_cpu_base "${1:?missing profile}" ;;
        cpu-max-freq)  apply_cpu_max_freq "${1:?missing khz}" ;;
        aspm)          apply_aspm "${1:?missing policy}" ;;
        pci-pm)        apply_pci_pm "${1:?missing mode}" ;;
        usb-pm)        apply_usb_pm "${1:?missing mode}" ;;
        wifi-pm)       apply_wifi_pm "${1:?missing mode}" ;;
        audio-pm)      apply_audio_pm "${1:?missing val}" "${2:?missing ctrl}" ;;
        vm-pm)         apply_vm_pm "${1:?}" "${2:?}" "${3:?}" "${4:?}" ;;
        ryzen-tdp)     apply_ryzen_tdp "${1:?}" "${2:?}" "${3:?}" ;;
        bat-threshold) apply_bat_threshold "${1:?missing path}" "${2:?missing val}" ;;
        *)             echo "Unknown helper action: $ACTION" >&2; exit 1 ;;
    esac
    exit $?
fi

PROFILE="${1:-balanced}"
case "$PROFILE" in
    performance|balanced|power-saver) ;;
    perf) PROFILE="performance" ;;
    bal)  PROFILE="balanced" ;;
    save) PROFILE="power-saver" ;;
    *) echo "Usage: $0 [--dry-run] [--verbose] [performance|balanced|power-saver]" >&2; exit 1 ;;
esac

if command -v powerprofilesctl >/dev/null 2>&1 && [ -z "$SYS_ROOT" ]; then
    if [ "$DRY_RUN" = "1" ]; then
        log_power "DRY-RUN powerprofilesctl set $PROFILE"
    else
        powerprofilesctl set "$PROFILE" 2>/dev/null || true
    fi
fi

apply_cpu_base "$PROFILE"
exit 0
