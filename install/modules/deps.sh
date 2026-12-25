#!/usr/bin/env bash

if ! declare -f os_release_get >/dev/null; then
    source "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/os_release.sh"
fi

SUPPORTED_DISTROS=(
    "arch"
    "endeavouros"
    "manjaro"
    "cachyos"
    "garuda"
    "arcolinux"
    "archcraft"
    "artix"
    "blackarch"
    "rebornos"
    "mabox"
    "blendos"
    "parch"
    "parchlinux"
    "biglinux"
    "archlabs"
    "archman"
    "alci"
    "bluestar"
    "archbang"
    "archex"
    "archstrike"
    "athena"
    "athenaos"
    "chimeraos"
    "ctlos"
    "crystal"
    "hefftorlinux"
    "instantos"
    "nyarch"
    "obarun"
    "hyperbola"
    "parabola"
    "salientos"
    "snal"
    "steamos"
    "holo"
    "stormos"
    "tearch"
    "xerolinux"
    "axyl"
    "omarchy"
)

REQUIRED_PKGS=(
    "kitty" "btop" "zbar" "tesseract" "tesseract-data-eng"
    "wl-clipboard" "qt6-multimedia"
    "jq" "ddcutil" "curl"
    "bluez" "bluez-utils" "networkmanager" "matugen"
    "pipewire" "wireplumber" "pipewire-pulse" "pipewire-alsa" "libpulse" "rtkit" "python" "python-pillow" "fprintd"
    "imagemagick" "file"
    "ffmpeg" "fastfetch" "quickshell" "loupe"
    "grim" "playerctl" "satty" "xdg-desktop-portal" "xdg-desktop-portal-gtk" "power-profiles-daemon" "qt6-wayland" "wlr-randr"
    "qt6ct" "adwaita-icon-theme" "gpu-screen-recorder" "wf-recorder" "adw-gtk-theme"
    "fish" "starship" "bat" "eza" "zoxide"
    "ttf-jetbrains-mono" "ttf-jetbrains-mono-nerd" "ttf-dejavu" "ttf-liberation"
    "noto-fonts" "noto-fonts-cjk" "noto-fonts-emoji"
)

FAILED_PKGS=()

suppress_tty_sleep() {
    setterm -blank 0 -powerdown 0 2>/dev/null || true
    printf '\033[9;0]' 2>/dev/null || true
}

check_supported_platform() {
    if [ "${SERP_ALLOW_UNSUPPORTED_ARCH:-0}" = "1" ]; then
        return 0
    fi
    local arch="${SERP_ARCH_OVERRIDE:-$(uname -m)}"
    if [ "$arch" != "x86_64" ]; then
        echo "$(t "installer.os.error_unsupported_arch" "arch=$arch")" >&2
        exit 1
    fi
    local libc="${SERP_LIBC_OVERRIDE:-}"
    if [ -z "$libc" ]; then
        if compgen -G "/lib/ld-musl-*.so*" >/dev/null 2>&1 \
            || compgen -G "/usr/lib/ld-musl-*.so*" >/dev/null 2>&1 \
            || (command -v ldd >/dev/null 2>&1 && ldd --version 2>&1 | grep -qi musl); then
            libc="musl"
        fi
    fi
    if [ "$libc" = "musl" ]; then
        echo "$(t "installer.os.error_unsupported_libc" "libc=musl")" >&2
        exit 1
    fi
}

check_supported_os() {
    if [ "$EUID" -eq 0 ]; then
        echo "$(t "installer.os.error_root")" >&2
        exit 1
    fi

    local os_release
    os_release="$(os_release_path)"
    if [ -f "$os_release" ]; then
        local DETECTED_OS detected_os_lower
        DETECTED_OS="$(os_release_get ID "$os_release")"
        detected_os_lower="${DETECTED_OS,,}"

        for os in "${SUPPORTED_DISTROS[@]}"; do
            if [ "$detected_os_lower" = "$os" ]; then
                check_supported_platform
                return 0
            fi
        done

        if declare -f pm_supports_os >/dev/null && pm_supports_os; then
            check_supported_platform
            return 0
        fi

        echo "$(t "installer.os.error_unsupported" "os=$DETECTED_OS")"
        exit 1
    else
        echo "$(t "installer.os.error_not_found")"
        exit 1
    fi
}

bootstrap_installer_deps() {
    suppress_tty_sleep

    local unresolved=() tool missing=()
    for tool in "${PM_BOOTSTRAP_TOOLS[@]}"; do
        if ! command -v "$tool" &>/dev/null; then
            unresolved+=("$tool")
        fi
    done

    if [ ${#unresolved[@]} -gt 0 ]; then
        if declare -f pm_missing_pkgs >/dev/null; then
            local missing_raw
            missing_raw="$(pm_missing_pkgs "${unresolved[@]}" 2>/dev/null || true)"
            while IFS= read -r tool; do
                [ -n "$tool" ] && missing+=("$tool")
            done <<< "$missing_raw"
        else
            missing=("${unresolved[@]}")
        fi
    fi

    if [ ${#missing[@]} -gt 0 ]; then
        if declare -f pm_prepare_repos >/dev/null; then pm_prepare_repos; fi
        pm_bootstrap_install "${missing[@]}"
    fi
}

install_fonts() {
    local target_fonts_dir="$HOME/.local/share/fonts/IosevkaNerdFont"
    local installed_new=false
    if [ ! -d "$target_fonts_dir" ] || [ -z "$(ls -A "$target_fonts_dir" 2>/dev/null | grep -i "\.ttf")" ]; then
        local font_cache="${XDG_CACHE_HOME:-"$HOME/.cache"}/serpantinum-fonts"
        mkdir -p "$target_fonts_dir"
        echo -e "\n\e[36m[ INFO ]\e[0m Downloading Iosevka Nerd Font..."
        local prefetched=false
        if declare -f prefetch_wait >/dev/null && prefetch_wait fast fonts; then
            local pdir
            pdir="$(prefetch_dir)"
            if compgen -G "$pdir/fonts.ready/*.ttf" >/dev/null 2>&1; then
                echo -e "\e[36m[ INFO ]\e[0m Unpacking fonts..."
                mv -f "$pdir/fonts.ready"/*.ttf "$target_fonts_dir/" 2>/dev/null || true
                rm -rf "$pdir/fonts.ready"
                prefetched=true
                installed_new=true
            fi
        fi
        if [ "$prefetched" != true ]; then
            mkdir -p "$font_cache"
            if declare -f download_iosevka_fonts >/dev/null && download_iosevka_fonts "$font_cache"; then
                echo -e "\e[36m[ INFO ]\e[0m Unpacking fonts..."
                mv -f "$font_cache"/*.ttf "$target_fonts_dir/" 2>/dev/null || true
                installed_new=true
            elif ! declare -f download_iosevka_fonts >/dev/null && curl -# -L --connect-timeout 15 --retry 3 "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/Iosevka.zip" -o "$font_cache/Iosevka.zip"; then
                if [ -f "$font_cache/Iosevka.zip" ]; then
                    echo -e "\e[36m[ INFO ]\e[0m Unpacking fonts..."
                    unzip -qo "$font_cache/Iosevka.zip" '*.ttf' -x '*Mono*.ttf' -d "$target_fonts_dir/" 2>/dev/null || true
                    installed_new=true
                fi
            else
                echo -e "\e[33m[ WARN ]\e[0m Failed to download fonts, skipping..."
            fi
            rm -rf "$font_cache"
        fi
        if [ "$installed_new" = true ]; then
            sudo mkdir -p /usr/share/fonts/IosevkaNerdFont
            sudo cp -r "$target_fonts_dir/"* /usr/share/fonts/IosevkaNerdFont/ 2>/dev/null || true
        fi
    fi

    local symbols_src="${PROJECT_ROOT:-"$HOME/.local/share/serpantinum/current"}/src/assets/fonts/SymbolsNerdFontMono-Regular.ttf"
    if [ ! -f "$symbols_src" ]; then
        symbols_src="$HOME/.local/share/serpantinum/current/src/assets/fonts/SymbolsNerdFontMono-Regular.ttf"
    fi
    if [ ! -f "$symbols_src" ]; then
        symbols_src="$HOME/.local/share/serpantinum/src/assets/fonts/SymbolsNerdFontMono-Regular.ttf"
    fi
    if [ -f "$symbols_src" ] && ! fc-list : family 2>/dev/null | grep -qiF "Symbols Nerd Font"; then
        local symbols_dir="$HOME/.local/share/fonts/NerdFontsSymbols"
        mkdir -p "$symbols_dir"
        cp -f "$symbols_src" "$symbols_dir/SymbolsNerdFontMono-Regular.ttf" 2>/dev/null || true
        sudo mkdir -p /usr/share/fonts/NerdFontsSymbols 2>/dev/null || true
        sudo install -m 0644 "$symbols_src" /usr/share/fonts/NerdFontsSymbols/SymbolsNerdFontMono-Regular.ttf 2>/dev/null || true
    fi

    find "$HOME/.local/share/fonts" -type f -exec chmod 644 {} + 2>/dev/null || true
    find "$HOME/.local/share/fonts" -type d -exec chmod 755 {} + 2>/dev/null || true

    if command -v fc-cache &>/dev/null; then
        fc-cache -f "$HOME/.local/share/fonts" >/dev/null 2>&1 || true
        sudo fc-cache -f /usr/share/fonts >/dev/null 2>&1 || true
    fi
}

configure_qt_icon_theme() {
    local icon_theme="Adwaita"
    local config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
    local qtct

    for qtct in qt6ct; do
        local conf="$config_home/$qtct/$qtct.conf"
        [ -d "$config_home/$qtct" ] || mkdir -p "$config_home/$qtct" 2>/dev/null || continue
        if [ ! -f "$conf" ]; then
            printf '[Appearance]\nicon_theme=%s\n' "$icon_theme" > "$conf"
        elif grep -q '^icon_theme=.\+' "$conf"; then
            continue
        elif grep -q '^icon_theme=' "$conf"; then
            sed -i "s|^icon_theme=.*|icon_theme=$icon_theme|" "$conf"
        elif grep -q '^\[Appearance\]' "$conf"; then
            sed -i "/^\[Appearance\]/a icon_theme=$icon_theme" "$conf"
        else
            printf '\n[Appearance]\nicon_theme=%s\n' "$icon_theme" >> "$conf"
        fi
    done

    local env_dir="$config_home/environment.d"
    local env_file="$env_dir/serpantinum-qt.conf"
    if [ -z "${QT_QPA_PLATFORMTHEME:-}" ] && ! grep -rqs '^QT_QPA_PLATFORMTHEME=' "$env_dir" 2>/dev/null; then
        mkdir -p "$env_dir"
        printf 'QT_QPA_PLATFORMTHEME=qt6ct\n' > "$env_file"
    fi
}

compositor_package_name() {
    case "$1" in
        mango) echo "mangowm" ;;
        driftwm) echo "driftwm-bin" ;;
        *) echo "$1" ;;
    esac
}

compositor_portal_packages() {
    case "$1" in
        hyprland) echo "xdg-desktop-portal-hyprland" ;;
        niri) echo "xdg-desktop-portal-gnome" ;;
        sway|mango|driftwm)
            echo "xdg-desktop-portal-wlr"
            echo "slurp"
            ;;
    esac
}

find_sddm_binary() {
    local name="$1" dir
    local IFS=:
    for dir in ${SDDM_SEARCH_PATH:-/usr/local/bin:/usr/bin:/bin}; do
        if [ -x "$dir/$name" ]; then
            echo "$dir/$name"
            return 0
        fi
    done
    return 1
}

sddm_has_xorg() {
    find_sddm_binary Xorg >/dev/null || find_sddm_binary X >/dev/null
}

sddm_packages() {
    printf '%s\n' sddm qt6-declarative qt6-svg "${PM_SDDM_EXTRA_PKGS[@]}"
    if [ "$SDDM_WAYLAND" = true ] \
        && ! find_sddm_binary kwin_wayland >/dev/null \
        && ! find_sddm_binary weston >/dev/null; then
        echo weston
    fi
}

MIN_QUICKSHELL_VERSION="0.3.0"

github_latest_release_json() {
    local repo="$1"
    local req_tag="${2:-}"
    local api_url="https://api.github.com/repos/$repo/releases/latest"
    if [ -n "$req_tag" ]; then
        api_url="https://api.github.com/repos/$repo/releases/tags/$req_tag"
    fi
    local json=""
    json="$(curl -fsSL --connect-timeout 15 --retry 2 "$api_url" 2>/dev/null || true)"
    if [ -n "$json" ] && jq -e '.tag_name? // empty | length > 0' >/dev/null 2>&1 <<< "$json"; then
        printf '%s\n' "$json"
        return 0
    fi

    local final_url tag html
    if [ -n "$req_tag" ]; then
        tag="$req_tag"
    else
        final_url="$(curl -fsSLI -o /dev/null --connect-timeout 15 --retry 2 -w '%{url_effective}' "https://github.com/$repo/releases/latest" 2>/dev/null || true)"
        tag="${final_url##*/tag/}"
        if [ -z "$tag" ] || [ "$tag" = "$final_url" ]; then
            return 1
        fi
    fi

    html="$(curl -fsSL --connect-timeout 15 --retry 2 "https://github.com/$repo/releases/expanded_assets/$tag" 2>/dev/null || true)"
    jq -n --arg repo "$repo" --arg tag "$tag" --arg html "$html" '
        {
            tag_name: $tag,
            tarball_url: ("https://github.com/" + $repo + "/archive/refs/tags/" + $tag + ".tar.gz"),
            assets: [
                ($html | scan("/" + $repo + "/releases/download/[^\"<> ]+"))
                | {
                    name: (split("/") | last),
                    browser_download_url: ("https://github.com" + .)
                }
            ]
        }'
}

quickshell_version() {
    quickshell --version 2>/dev/null | sed -n 's/^[Qq]uickshell \([0-9][0-9.]*\).*/\1/p' | head -n 1
}

quickshell_is_current() {
    local version
    version="$(quickshell_version)"
    [ -n "$version" ] && [ "$(printf '%s\n%s\n' "$MIN_QUICKSHELL_VERSION" "$version" | sort -V | head -n 1)" = "$MIN_QUICKSHELL_VERSION" ]
}

ensure_quickshell_version() {
    command -v quickshell >/dev/null 2>&1 || return 0
    quickshell_is_current && return 0

    echo -e "\n\e[33m  $(t "installer.deps.quickshell_outdated" "version=$(quickshell_version)" "minimum=$MIN_QUICKSHELL_VERSION")\e[0m"
    if declare -f pm_upgrade_quickshell >/dev/null; then pm_upgrade_quickshell || true; fi
    hash -r

    if ! quickshell_is_current; then
        echo -e "\n\e[31m  $(t "installer.deps.quickshell_still_old" "minimum=$MIN_QUICKSHELL_VERSION")\e[0m"
    fi
}

compositor_has_missing_libs() {
    local bin
    bin="$(command -v "$1" 2>/dev/null || true)"
    [ -n "$bin" ] || return 1
    ldd "$bin" 2>/dev/null | grep -q 'not found'
}

ensure_compositor_runtime() {
    command -v pacman >/dev/null 2>&1 || return 0
    local compositors=("$@")
    local comp pkg_conflict rebuild_pkg
    local safe_jobs=$(( $(nproc) / 2 ))
    [[ $safe_jobs -lt 1 ]] && safe_jobs=1
    [[ $safe_jobs -gt 4 ]] && safe_jobs=4

    for comp in "${compositors[@]}"; do
        case "$comp" in
            driftwm)
                pkg_conflict="driftwm-bin"
                rebuild_pkg="aur/driftwm"
                ;;
            umbriel)
                pkg_conflict=""
                rebuild_pkg="aur/umbriel"
                ;;
            *) continue ;;
        esac
        compositor_has_missing_libs "$comp" || continue

        echo -e "\n\e[33m[ WARN ] $comp binary has missing shared libraries; rebuilding $rebuild_pkg from AUR...\e[0m"
        declare -f pm_bootstrap_helper >/dev/null && pm_bootstrap_helper
        if [ -n "$pkg_conflict" ] && declare -f pm_remove_conflicting_pkg >/dev/null; then
            pm_remove_conflicting_pkg "$pkg_conflict"
        fi
        if [ "$comp" = "driftwm" ]; then
            local compat_link
            for compat_link in /usr/share/wayland-sessions/driftwm.desktop /usr/share/xdg-desktop-portal/driftwm-portals.conf; do
                if [ -L "$compat_link" ]; then
                    sudo rm -f "$compat_link" 2>/dev/null || true
                fi
            done
        fi
        if pm_install_pkg "$rebuild_pkg" "$safe_jobs"; then
            hash -r
            echo -e "\e[32m[ OK ] Rebuilt $comp against current system libraries.\e[0m"
        else
            echo -e "\e[31m[ FAILED ] Failed to rebuild $comp from AUR.\e[0m"
            FAILED_PKGS+=("$comp")
        fi
    done
}

install_dependencies() {
    local install_state="${1:-$INSTALL_STATE}"
    local is_reinstall="${2:-$IS_REINSTALL}"
    shift 2 2>/dev/null || true
    local compositors=("$@")

    if declare -f pm_prepare_repos >/dev/null; then pm_prepare_repos; fi
    pm_remove_conflicting_pkg "quickshell-git"

    local target_list=("${REQUIRED_PKGS[@]}")
    declare -A seen_pkgs=()
    local _existing
    for _existing in "${target_list[@]}"; do
        seen_pkgs["$_existing"]=1
    done
    local portal_pkg
    for comp in "${compositors[@]}"; do
        if ! { { declare -f is_compositor_installed >/dev/null && is_compositor_installed "$comp"; } || { [[ "$comp" == "driftwm" ]] && command -v driftwm &>/dev/null; }; }; then
            local comp_pkg
            comp_pkg="$(compositor_package_name "$comp")"
            if ! declare -f pm_is_pkg_supported >/dev/null || pm_is_pkg_supported "$comp_pkg"; then
                if [[ -z "${seen_pkgs[$comp_pkg]:-}" ]]; then
                    target_list+=("$comp_pkg")
                    seen_pkgs["$comp_pkg"]=1
                fi
            else
                echo -e "\e[33m[ WARN ]\e[0m $comp_pkg is not available for this OS, skipping."
            fi
        fi
        while IFS= read -r portal_pkg; do
            [[ -n "$portal_pkg" && -z "${seen_pkgs[$portal_pkg]:-}" ]] || continue
            if ! declare -f pm_is_pkg_supported >/dev/null || pm_is_pkg_supported "$portal_pkg"; then
                target_list+=("$portal_pkg")
                seen_pkgs["$portal_pkg"]=1
            fi
        done < <(compositor_portal_packages "$comp")
    done

    if [ "$OPT_SDDM" = true ]; then
        local sddm_pkgs=()
        mapfile -t sddm_pkgs < <(sddm_packages)
        target_list+=("${sddm_pkgs[@]}")
    fi
    target_list+=("${PM_EXTRA_PKGS[@]}")

    if [[ ("$install_state" == "fresh" || "$install_state" == "legacy") && "$is_reinstall" != "true" ]]; then
        pm_full_upgrade
    fi

    local missing_raw
    missing_raw=$(pm_missing_pkgs "${target_list[@]}")

    local MISSING_PKGS=()
    while IFS= read -r pkg; do
        [[ -n "$pkg" ]] && MISSING_PKGS+=("$pkg")
    done <<< "$missing_raw"

    FAILED_PKGS=()

    if [ ${#MISSING_PKGS[@]} -eq 0 ]; then
        echo -e "\n\e[32m  $(t "installer.deps.all_installed")\e[0m\n"
        [ "${SELF_UPDATE_MODE:-false}" = true ] || pm_bootstrap_helper
    else
        echo -e "\n\e[33m  $(t "installer.deps.missing_count" "count=${#MISSING_PKGS[@]}")\e[0m"
        echo -e "\n\e[36m[ INFO ]\e[0m $(t "installer.deps.installing_title")\n"

        declare -f pm_sync_repos >/dev/null && pm_sync_repos

        local SAFE_JOBS=$(( $(nproc) / 2 ))
        [[ $SAFE_JOBS -lt 1 ]] && SAFE_JOBS=1
        [[ $SAFE_JOBS -gt 4 ]] && SAFE_JOBS=4

        if declare -f pm_install_batch >/dev/null; then
            pm_install_batch "${MISSING_PKGS[@]}"
            MISSING_PKGS=("${PM_BATCH_LEFT[@]}")
        fi

        [ "${SELF_UPDATE_MODE:-false}" = true ] || pm_bootstrap_helper

        for pkg in "${MISSING_PKGS[@]}"; do
            echo -e "\n\e[36m=================================================================\e[0m"
            echo -e "\e[34m::\e[0m \e[1m$(t "installer.deps.installing_pkg" "pkg=$pkg")\e[0m"
            echo -e "\e[36m=================================================================\e[0m"

            if pm_install_pkg "$pkg" "$SAFE_JOBS"; then
                echo -e "\n\e[32m[ OK ] $(t "installer.deps.install_ok" "pkg=$pkg")\e[0m"
            else
                echo -e "\n\e[31m[ FAILED ] $(t "installer.deps.install_failed" "pkg=$pkg")\e[0m"
                FAILED_PKGS+=("$pkg")
            fi
        done
    fi

    ensure_compositor_runtime "${compositors[@]}"
    ensure_quickshell_version
    install_fonts
    configure_qt_icon_theme
}

install_additional_packages() {
    local pkgs=("$@")
    [ ${#pkgs[@]} -eq 0 ] && return 0

    sudo -n true 2>/dev/null || sudo -v 2>/dev/null || true
    echo -e "\n\e[36m[ INFO ]\e[0m $(t "installer.deps.additional_installing" "Installing additional packages...")\n"
    local SAFE_JOBS=$(( $(nproc) / 2 ))
    [[ $SAFE_JOBS -lt 1 ]] && SAFE_JOBS=1
    [[ $SAFE_JOBS -gt 4 ]] && SAFE_JOBS=4

    for pkg in "${pkgs[@]}"; do
        if pm_is_installed "$pkg"; then
            echo -e "\e[32m[ OK ] $pkg already installed\e[0m"
            continue
        fi
        if declare -f pm_is_pkg_supported >/dev/null && ! pm_is_pkg_supported "$pkg"; then
            echo -e "\e[33m[ SKIP ] $pkg is not available for this OS\e[0m"
            continue
        fi
        echo -e "\n\e[36m=================================================================\e[0m"
        echo -e "\e[34m::\e[0m \e[1mInstalling $pkg...\e[0m"
        echo -e "\e[36m=================================================================\e[0m"
        if pm_install_pkg "$pkg" "$SAFE_JOBS"; then
            echo -e "\n\e[32m[ OK ] Successfully installed $pkg\e[0m"
        else
            echo -e "\n\e[31m[ FAIL ] Could not install $pkg\e[0m"
            FAILED_PKGS+=("$pkg")
        fi
        sleep 0.2
    done
}
