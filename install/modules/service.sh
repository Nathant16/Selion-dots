#!/usr/bin/env bash

detect_init_system() {
    if [[ -d /run/systemd/system ]] || command -v systemctl &>/dev/null; then
        echo "systemd"
    elif command -v openrc-init &>/dev/null || [[ -d /run/openrc ]]; then
        echo "openrc"
    elif command -v dinit &>/dev/null || [[ -d /etc/dinit.d ]]; then
        echo "dinit"
    elif command -v runit &>/dev/null || [[ -d /run/runit ]]; then
        echo "runit"
    elif command -v s6-svscan &>/dev/null; then
        echo "s6"
    else
        echo "generic"
    fi
}

enable_system_service() {
    local svc="$1"
    local init_sys="$2"

    case "$init_sys" in
        systemd)
            if [[ "$svc" =~ ^(sddm|gdm|gdm3|lightdm|lxdm|ly|greetd)$ ]]; then
                sudo systemctl enable "$svc.service" 2>/dev/null || sudo systemctl enable -f "$svc.service" 2>/dev/null || sudo systemctl enable "$svc" 2>/dev/null || true
            else
                sudo systemctl enable --now "$svc.service" 2>/dev/null || sudo systemctl enable -f "$svc.service" 2>/dev/null || sudo systemctl enable "$svc.service" 2>/dev/null || true
            fi
            ;;
        openrc)
            sudo rc-update add "$svc" default 2>/dev/null || true
            if [[ ! "$svc" =~ ^(sddm|gdm|gdm3|lightdm|lxdm|ly|greetd)$ ]]; then
                sudo rc-service "$svc" start 2>/dev/null || true
            fi
            ;;
        dinit)
            sudo dinitctl enable "$svc" 2>/dev/null || sudo dinitctl start "$svc" 2>/dev/null || true
            ;;
        runit)
            if [ -d "/etc/sv/$svc" ]; then
                sudo ln -sf "/etc/sv/$svc" /var/service/ 2>/dev/null || true
            fi
            ;;
        s6)
            sudo s6-rc-bundle-update -b add default "$svc" 2>/dev/null || true
            ;;
        *)
            true
            ;;
    esac
}

disable_system_service() {
    local svc="$1"
    local init_sys="$2"

    case "$init_sys" in
        systemd)
            sudo systemctl disable --now "$svc.service" 2>/dev/null || sudo systemctl disable "$svc.service" 2>/dev/null || sudo systemctl disable "$svc" 2>/dev/null || true
            ;;
        openrc)
            sudo rc-service "$svc" stop 2>/dev/null || true
            sudo rc-update del "$svc" default 2>/dev/null || true
            ;;
        dinit)
            sudo dinitctl stop "$svc" 2>/dev/null || true
            sudo dinitctl disable "$svc" 2>/dev/null || true
            ;;
        runit)
            if [ -L "/var/service/$svc" ] || [ -d "/var/service/$svc" ]; then
                sudo rm -f "/var/service/$svc" 2>/dev/null || true
            fi
            ;;
        s6)
            sudo s6-rc-bundle-update -b del default "$svc" 2>/dev/null || true
            ;;
        *)
            true
            ;;
    esac
}

enable_user_service() {
    local svc="$1"
    local init_sys="$2"

    case "$init_sys" in
        systemd)
            systemctl --user daemon-reload 2>/dev/null || true
            systemctl --user enable --now "$svc.service" 2>/dev/null || systemctl --user enable "$svc.service" 2>/dev/null || true
            ;;
        dinit)
            dinitctl --user enable "$svc" 2>/dev/null || dinitctl --user start "$svc" 2>/dev/null || true
            ;;
        *)
            true
            ;;
    esac
}

configure_bluetooth() {
    local init_sys="$1"

    sudo mkdir -p /etc/bluetooth 2>/dev/null || true
    sudo chmod 755 /etc/bluetooth 2>/dev/null || true

    if [ -f /etc/bluetooth/main.conf ]; then
        if grep -q "^\[Policy\]" /etc/bluetooth/main.conf; then
            if grep -qE "^#?AutoEnable" /etc/bluetooth/main.conf; then
                sudo sed -i 's/^#\?AutoEnable=.*/AutoEnable=true/' /etc/bluetooth/main.conf
            else
                sudo sed -i '/^\[Policy\]/a AutoEnable=true' /etc/bluetooth/main.conf
            fi
        else
            printf "\n[Policy]\nAutoEnable=true\n" | sudo tee -a /etc/bluetooth/main.conf >/dev/null
        fi
    else
        printf "[Policy]\nAutoEnable=true\n" | sudo tee /etc/bluetooth/main.conf >/dev/null
    fi

    if command -v rfkill &>/dev/null; then
        sudo rfkill unblock bluetooth 2>/dev/null || true
    fi

    enable_system_service "bluetooth" "$init_sys"
    enable_system_service "bluetoothd" "$init_sys"

    if [[ "$init_sys" == "systemd" ]]; then
        sudo systemctl enable --now bluetooth.service 2>/dev/null || sudo systemctl start bluetooth.service 2>/dev/null || true
    fi

    if command -v bluetoothctl &>/dev/null; then
        (sleep 1 && bluetoothctl power on 2>/dev/null || true) &
    fi
}

_selion_privileged_run() {
    if [ "${SERP_TEST_NO_SUDO:-0}" = "1" ] || [ -n "${SERP_ETC_ROOT:-}" ] || [ "${EUID:-$(id -u)}" -eq 0 ]; then
        "$@"
    else
        sudo "$@"
    fi
}

_selion_write_system_file() {
    local dest="$1"
    local content="$2"
    local mode="${3:-0644}"
    local parent
    parent="$(dirname "$dest")"

    if [ -f "$dest" ] && [ "$(cat "$dest" 2>/dev/null)" = "$content" ]; then
        return 1
    fi

    local tmp
    tmp="$(mktemp)" || return 2
    printf '%s\n' "$content" > "$tmp"
    _selion_privileged_run mkdir -p "$parent" 2>/dev/null || { rm -f "$tmp"; return 2; }
    if _selion_privileged_run install -m "$mode" "$tmp" "$dest" 2>/dev/null; then
        rm -f "$tmp"
        return 0
    fi
    rm -f "$tmp"
    return 2
}

has_proprietary_nvidia() {
    local drv_override="${GPU_DRIVER:-${NVIDIA_DRIVER:-}}"
    case "${drv_override,,}" in
        nouveau|amd|intel) return 1 ;;
        nvidia) return 0 ;;
    esac

    local sys_root="${SERP_SYS_ROOT:-}"
    local proc_root="${SERP_PROC_ROOT:-}"
    local pci_root="${sys_root}/sys/bus/pci/devices"
    local dev vendor cls drv_link drv_name saw_nouveau=false

    if [ -d "$pci_root" ]; then
        for dev in "$pci_root"/*; do
            [ -f "$dev/vendor" ] && [ -f "$dev/class" ] || continue
            vendor="$(tr '[:upper:]' '[:lower:]' < "$dev/vendor" 2>/dev/null | tr -d '[:space:]')"
            cls="$(tr '[:upper:]' '[:lower:]' < "$dev/class" 2>/dev/null | tr -d '[:space:]')"
            case "$cls" in
                0x0300*|0x0302*|0x0380*) ;;
                *) continue ;;
            esac
            [ "$vendor" = "0x10de" ] || continue
            if [ -L "$dev/driver" ]; then
                drv_link="$(readlink -f "$dev/driver" 2>/dev/null || readlink "$dev/driver" 2>/dev/null || true)"
                drv_name="${drv_link##*/}"
                if [ "$drv_name" = "nvidia" ]; then
                    return 0
                elif [ "$drv_name" = "nouveau" ]; then
                    saw_nouveau=true
                fi
            fi
        done
    fi

    if [ "$saw_nouveau" = true ]; then
        return 1
    fi

    if [ -f "${proc_root}/proc/driver/nvidia/version" ] || [ -d "${sys_root}/sys/module/nvidia" ]; then
        return 0
    fi

    if [ -z "$sys_root" ] && [ -z "$proc_root" ] && command -v lsmod >/dev/null 2>&1; then
        if lsmod 2>/dev/null | grep -qE '^nvidia(_drm|_modeset)?\b'; then
            return 0
        fi
    fi

    return 1
}

_nvidia_temp_path_supported() {
    if [ "${SERP_FORCE_NVIDIA_TMP:-0}" = "1" ]; then
        return 0
    fi
    if [ "${SERP_FORCE_NVIDIA_TMP:-0}" = "0" ] && [ -n "${SERP_SYS_ROOT:-}${SERP_ETC_ROOT:-}" ]; then
        return 1
    fi
    local tmp_path="/var/tmp"
    [ -d "$tmp_path" ] || return 1
    local fs_info fs_type avail_mb
    fs_info="$(df -PT -BM "$tmp_path" 2>/dev/null | awk 'NR==2 {gsub(/M$/, "", $5); print $2 " " $5}')"
    fs_type="${fs_info%% *}"
    avail_mb="${fs_info##* }"
    [ -n "$fs_type" ] && [ "$fs_type" != "tmpfs" ] && [[ "$avail_mb" =~ ^[0-9]+$ ]] && [ "$avail_mb" -ge 4096 ]
}

_systemd_unit_exists() {
    local unit="$1"
    local search_dirs="${SERP_SYSTEMD_UNIT_DIRS:-/etc/systemd/system:/usr/lib/systemd/system:/lib/systemd/system}"
    local dir
    local IFS=':'
    for dir in $search_dirs; do
        [ -e "$dir/$unit" ] && return 0
    done
    if [ -z "${SERP_SYSTEMD_UNIT_DIRS:-}" ] && command -v systemctl >/dev/null 2>&1; then
        systemctl cat "$unit" >/dev/null 2>&1 && return 0
    fi
    return 1
}

_systemd_freeze_dropin_exists() {
    local unit="$1"
    local search_dirs="${SERP_SYSTEMD_UNIT_DIRS:-/etc/systemd/system:/usr/lib/systemd/system:/lib/systemd/system}"
    local dir f
    local IFS=':'
    for dir in $search_dirs; do
        [ -d "$dir/${unit}.d" ] || continue
        for f in "$dir/${unit}.d"/*.conf; do
            [ -f "$f" ] || continue
            case "${f##*/}" in
                10-selion-nvidia-no-freeze-session.conf) continue ;;
            esac
            if grep -qE 'SYSTEMD_SLEEP_FREEZE_USER_SESSIONS=' "$f" 2>/dev/null; then
                return 0
            fi
        done
    done
    return 1
}

setup_nvidia_power_management() {
    local init_sys="${1:-$(detect_init_system)}"
    local etc_root="${SERP_ETC_ROOT:-}"
    local modprobe_file="${etc_root}/etc/modprobe.d/99-selion-nvidia.conf"
    local dropin_units=("systemd-suspend.service" "systemd-hibernate.service" "systemd-suspend-then-hibernate.service")
    local u selion_dropin

    if ! has_proprietary_nvidia; then
        if [ -f "$modprobe_file" ] && grep -q "Managed by Selion installer" "$modprobe_file" 2>/dev/null; then
            _selion_privileged_run rm -f "$modprobe_file" 2>/dev/null || true
        fi
        for u in "${dropin_units[@]}"; do
            selion_dropin="${etc_root}/etc/systemd/system/${u}.d/10-selion-nvidia-no-freeze-session.conf"
            if [ -f "$selion_dropin" ] && grep -q "Managed by Selion installer" "$selion_dropin" 2>/dev/null; then
                _selion_privileged_run rm -f "$selion_dropin" 2>/dev/null || true
            fi
        done
        return 0
    fi

    local msg="Configuring NVIDIA suspend/hibernate memory preservation and sleep hooks..."
    if command -v t &>/dev/null; then
        msg="$(t "installer.power.nvidia_sleep_setup" "$msg")"
    fi
    echo -e "\n\e[36m[ INFO ]\e[0m $msg"

    # Fedora RPM Fusion ships nvidia-{suspend,hibernate,resume}.service in xorg-x11-drv-nvidia-power
    if [ -z "$etc_root" ] && [ -z "${SERP_SYS_ROOT:-}" ] && command -v rpm >/dev/null 2>&1 && command -v dnf >/dev/null 2>&1; then
        if rpm -q xorg-x11-drv-nvidia >/dev/null 2>&1 && ! rpm -q xorg-x11-drv-nvidia-power >/dev/null 2>&1; then
            sudo dnf install -y xorg-x11-drv-nvidia-power >/dev/null 2>&1 || true
        fi
    fi

    local nv_opts="NVreg_PreserveVideoMemoryAllocations=1"
    if _nvidia_temp_path_supported; then
        nv_opts="${nv_opts} NVreg_TemporaryFilePath=/var/tmp"
    fi

    local modprobe_content
    modprobe_content="# Managed by Selion installer for reliable Wayland suspend/hibernate resume
options nvidia ${nv_opts}
options nvidia_drm modeset=1 fbdev=1"

    local modprobe_changed=false
    if _selion_write_system_file "$modprobe_file" "$modprobe_content" 0644; then
        modprobe_changed=true
    fi

    if [[ "$init_sys" == "systemd" ]]; then
        local nv_unit enable_cmd
        enable_cmd="${SERP_SYSTEMD_ENABLE_CMD:-}"
        for nv_unit in nvidia-suspend.service nvidia-hibernate.service nvidia-resume.service nvidia-suspend-then-hibernate.service; do
            _systemd_unit_exists "$nv_unit" || continue
            if [ -n "$enable_cmd" ]; then
                "$enable_cmd" "$nv_unit" || true
            elif [ -z "$etc_root" ]; then
                # Never pass --now: these are oneshot sleep hooks invoked by systemd sleep targets.
                sudo systemctl enable "$nv_unit" 2>/dev/null || true
            fi
        done

        local dropin_changed=false
        local dropin_content="# Managed by Selion installer for NVIDIA Wayland sleep/hibernate reliability
[Service]
Environment=\"SYSTEMD_SLEEP_FREEZE_USER_SESSIONS=false\""
        for u in "${dropin_units[@]}"; do
            selion_dropin="${etc_root}/etc/systemd/system/${u}.d/10-selion-nvidia-no-freeze-session.conf"
            if ! _systemd_unit_exists "$u" || _systemd_freeze_dropin_exists "$u"; then
                if [ -f "$selion_dropin" ] && grep -q "Managed by Selion installer" "$selion_dropin" 2>/dev/null; then
                    _selion_privileged_run rm -f "$selion_dropin" 2>/dev/null || true
                    dropin_changed=true
                fi
                continue
            fi
            if _selion_write_system_file "$selion_dropin" "$dropin_content" 0644; then
                dropin_changed=true
            fi
        done

        if [ "$dropin_changed" = true ] && [ -z "$etc_root" ] && command -v systemctl >/dev/null 2>&1; then
            sudo systemctl daemon-reload 2>/dev/null || true
        fi
    fi

    # Rebuild initramfs only if modprobe options changed and NVIDIA modules are baked into early initramfs
    if [ "$modprobe_changed" = true ] && [ -z "$etc_root" ]; then
        if [ -f /etc/mkinitcpio.conf ] && grep -qE '^MODULES=.*nvidia' /etc/mkinitcpio.conf 2>/dev/null && command -v mkinitcpio >/dev/null 2>&1; then
            sudo mkinitcpio -P 2>/dev/null || true
        elif ls /etc/dracut.conf.d/*.conf >/dev/null 2>&1 && grep -qE 'nvidia' /etc/dracut.conf.d/*.conf 2>/dev/null && command -v dracut >/dev/null 2>&1; then
            sudo dracut --regenerate-all --force 2>/dev/null || true
        fi
    fi
}

setup_hibernation() {
    local init_sys
    init_sys=$(detect_init_system)
    [[ "$init_sys" == "systemd" ]] || return 0

    setup_nvidia_power_management "$init_sys"

    local msg="Configuring system hibernation and swapfile..."
    if command -v t &>/dev/null; then
        msg="$(t "installer.power.hibernation_setup" "$msg")"
    fi
    echo -e "\n\e[36m[ INFO ]\e[0m $msg"

    local total_ram_mb
    total_ram_mb=$(free -m | awk '/^Mem:/{print $2}')
    local total_swap_mb
    total_swap_mb=$(free -m | awk '/^Swap:/{print $2}')
    [ -n "$total_swap_mb" ] || total_swap_mb=0

    # Hibernation requires swap >= RAM. We target RAM + 2048 MB.
    local target_swap_mb=$(( total_ram_mb + 2048 ))
    if [ "$target_swap_mb" -lt 8192 ]; then
        target_swap_mb=8192
    fi

    local swap_file="/swapfile"
    if [ "$total_swap_mb" -lt "$total_ram_mb" ]; then
        local avail_root_mb
        avail_root_mb=$(df -m / | awk 'NR==2{print $4}')
        local min_required_mb=$(( target_swap_mb + 4096 ))

        if [ "$avail_root_mb" -ge "$min_required_mb" ]; then
            echo -e "\e[34m::\e[0m Creating ${target_swap_mb}MB swapfile at $swap_file..."
            if [ ! -f "$swap_file" ]; then
                sudo fallocate -l "${target_swap_mb}M" "$swap_file" 2>/dev/null || \
                sudo dd if=/dev/zero of="$swap_file" bs=1M count="$target_swap_mb" status=progress
                sudo chmod 600 "$swap_file"
                sudo mkswap -U clear "$swap_file"
            fi

            if ! grep -qs "$swap_file" /etc/fstab; then
                echo "$swap_file none swap defaults 0 0" | sudo tee -a /etc/fstab >/dev/null
            fi
            sudo swapon "$swap_file" 2>/dev/null || sudo swapon -a 2>/dev/null || true
        else
            echo -e "\e[33m[ WARN ]\e[0m Insufficient disk space on / to allocate ${target_swap_mb}MB swap for hibernation."
        fi
    fi

    # Configure resume kernel parameter for GRUB if swapfile or swap partition is active
    local root_uuid
    root_uuid=$(findmnt -no UUID -T "$swap_file" 2>/dev/null || findmnt -no UUID / 2>/dev/null || true)
    local resume_offset=""

    if [ -f "$swap_file" ] && command -v filefrag &>/dev/null; then
        resume_offset=$(sudo filefrag -v "$swap_file" 2>/dev/null | awk '{if($1=="0:"){print substr($4, 1, length($4)-2)}}')
    fi

    if [ -n "$root_uuid" ] && [ -n "$resume_offset" ]; then
        # Update GRUB configuration
        if [ -f /etc/default/grub ]; then
            if ! grep -q "resume=" /etc/default/grub; then
                echo -e "\e[34m::\e[0m Adding resume kernel parameters to GRUB..."
                sudo sed -i -E "s/(GRUB_CMDLINE_LINUX_DEFAULT=\"[^\"]*)/\1 resume=UUID=$root_uuid resume_offset=$resume_offset/" /etc/default/grub
                if command -v grub-mkconfig &>/dev/null; then
                    echo -e "\e[34m::\e[0m Generating /boot/grub/grub.cfg..."
                    sudo grub-mkconfig -o /boot/grub/grub.cfg 2>/dev/null || true
                fi
            fi
        fi

        # Check mkinitcpio hooks for Arch Linux
        if [ -f /etc/mkinitcpio.conf ]; then
            local hooks
            hooks=$(grep '^HOOKS=' /etc/mkinitcpio.conf 2>/dev/null || true)
            # If systemd hook is NOT present and resume hook is NOT present, insert resume before filesystems
            if [[ "$hooks" != *"systemd"* && "$hooks" != *"resume"* ]]; then
                echo -e "\e[34m::\e[0m Adding resume hook to /etc/mkinitcpio.conf..."
                sudo sed -i -E 's/\b(filesystems)\b/resume \1/' /etc/mkinitcpio.conf
                if command -v mkinitcpio &>/dev/null; then
                    echo -e "\e[34m::\e[0m Rebuilding initramfs..."
                    sudo mkinitcpio -P 2>/dev/null || true
                fi
            fi
        fi
        echo -e "\e[32m[ OK ] Hibernation configured successfully\e[0m"
    fi
}

setup_services() {
    local init_sys
    init_sys=$(detect_init_system)

    sudo -v 2>/dev/null || true
    configure_bluetooth "$init_sys"
    setup_nvidia_power_management "$init_sys"

    if declare -f pm_setup_services >/dev/null; then
        pm_setup_services "$init_sys"
        return 0
    fi

    if [[ "$init_sys" == "systemd" ]]; then
        systemctl --user enable pipewire.socket pipewire-pulse.socket wireplumber.service 2>/dev/null || true
        systemctl --user start pipewire.socket pipewire-pulse.socket wireplumber.service 2>/dev/null || true
    fi

    enable_system_service "NetworkManager" "$init_sys"
    enable_system_service "power-profiles-daemon" "$init_sys"
    enable_system_service "fprintd" "$init_sys"
}
