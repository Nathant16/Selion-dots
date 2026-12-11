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

assert_ok() {
    local label="$1"
    shift
    if "$@"; then
        PASS=$((PASS + 1))
    else
        echo "FAIL: $label (command failed: $*)"
        FAIL=$((FAIL + 1))
    fi
}

assert_fail() {
    local label="$1"
    shift
    if "$@"; then
        echo "FAIL: $label (expected failure, got success: $*)"
        FAIL=$((FAIL + 1))
    else
        PASS=$((PASS + 1))
    fi
}

assert_contains() {
    local label="$1" needle="$2" haystack="$3"
    if [[ "$haystack" == *"$needle"* ]]; then
        PASS=$((PASS + 1))
    else
        echo "FAIL: $label (missing '$needle' in '$haystack')"
        FAIL=$((FAIL + 1))
    fi
}

assert_not_contains() {
    local label="$1" needle="$2" haystack="$3"
    if [[ "$haystack" != *"$needle"* ]]; then
        PASS=$((PASS + 1))
    else
        echo "FAIL: $label (unexpected '$needle' in '$haystack')"
        FAIL=$((FAIL + 1))
    fi
}

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

TOOLS_BIN="$TMP_ROOT/tools"
mkdir -p "$TOOLS_BIN"
for tool in bash cat sed grep mkdir rm mv cp dirname realpath id jq tr cut head awk env uname tee printf test touch chmod sleep wc nproc sort date mktemp; do
    if path="$(command -v "$tool" 2>/dev/null)"; then
        ln -sf "$path" "$TOOLS_BIN/$tool"
    fi
done

setup_sudo_mock() {
    local dir="$1"
    mkdir -p "$dir"
    : > "$dir/calls.log"
    cat > "$dir/sudo" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$MOCK_STATE/calls.log"
exit 0
EOF
    chmod +x "$dir/sudo"
}

# ==============================================================================
# 1. Void Linux (void.sh)
# ==============================================================================
VOID_SB="$TMP_ROOT/void_sb"
mkdir -p "$VOID_SB/bin"
setup_sudo_mock "$VOID_SB/bin"
MOCK_STATE="$VOID_SB"

cat > "$VOID_SB/bin/xbps-query" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
cat > "$VOID_SB/bin/xbps-install" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
chmod +x "$VOID_SB/bin/"*

VOID_OUT="$(
    PATH="$VOID_SB/bin:$TOOLS_BIN" MOCK_STATE="$VOID_SB" \
    I18N_DIR="$REPO_ROOT/src/assets/languages" SERPANTINUM_DIR="$REPO_ROOT/src" LANG="en_US.UTF-8" \
    bash -c '
        source "'"$REPO_ROOT"'/src/scripts/i18n.sh"
        source "'"$REPO_ROOT"'/install/modules/pm/void.sh"
        echo "fish=$(pm_resolve_name fish)"
        echo "pillow=$(pm_resolve_name python-pillow)"
        echo "vesktop=$(pm_resolve_name vesktop-bin)"
        echo "vesktop_repo=${PM_EXTERNAL_REPO_MAP[vesktop-bin]:-}"
        echo "ayu=$(pm_resolve_name ayugram-desktop-bin)"
        echo "ayu_repo=${PM_EXTERNAL_REPO_MAP[ayugram-desktop-bin]:-}"
        echo "zen=$(pm_resolve_name zen-browser-bin)"
        echo "zen_repo=${PM_EXTERNAL_REPO_MAP[zen-browser-bin]:-}"
        echo "steam_repo=${PM_EXTERNAL_REPO_MAP[steam]:-}"
        echo "vscode=$(pm_resolve_name visual-studio-code-bin)"
        echo "sup_drift=$(pm_is_pkg_supported driftwm-bin && echo yes || echo no)"
        echo "sup_zed=$(pm_is_pkg_supported zed && echo yes || echo no)"
        echo "sup_discord=$(pm_is_pkg_supported discord && echo yes || echo no)"
        echo "sup_brave=$(pm_is_pkg_supported brave-bin && echo yes || echo no)"
        echo "sup_spotify=$(pm_is_pkg_supported spotify && echo yes || echo no)"
        echo "sup_obsidian=$(pm_is_pkg_supported obsidian && echo yes || echo no)"
        echo "sup_onlyoffice=$(pm_is_pkg_supported onlyoffice-bin && echo yes || echo no)"
        echo "sup_hypr=$(pm_is_pkg_supported hyprland && echo yes || echo no)"
        echo "sup_vesktop=$(pm_is_pkg_supported vesktop-bin && echo yes || echo no)"
        echo "sup_zen=$(pm_is_pkg_supported zen-browser-bin && echo yes || echo no)"
        echo "sup_steam=$(pm_is_pkg_supported steam && echo yes || echo no)"
        pm_enable_external_repo nonfree
    '
)"
assert_contains "void maps fish to fish-shell" "fish=fish-shell" "$VOID_OUT"
assert_contains "void maps python-pillow to python3-Pillow" "pillow=python3-Pillow" "$VOID_OUT"
assert_contains "void maps vesktop-bin to vesktop" "vesktop=vesktop" "$VOID_OUT"
assert_contains "void maps vesktop-bin external repo to hyprland" "vesktop_repo=hyprland" "$VOID_OUT"
assert_contains "void maps ayugram-desktop-bin to ayugram-desktop" "ayu=ayugram-desktop" "$VOID_OUT"
assert_contains "void maps ayugram-desktop-bin external repo to universal" "ayu_repo=universal" "$VOID_OUT"
assert_contains "void maps zen-browser-bin to zen-browser" "zen=zen-browser" "$VOID_OUT"
assert_contains "void maps zen-browser-bin external repo to universal" "zen_repo=universal" "$VOID_OUT"
assert_contains "void maps steam external repo to nonfree" "steam_repo=nonfree" "$VOID_OUT"
assert_contains "void maps visual-studio-code-bin to vscode" "vscode=vscode" "$VOID_OUT"
assert_contains "void rejects driftwm-bin" "sup_drift=no" "$VOID_OUT"
assert_contains "void rejects zed" "sup_zed=no" "$VOID_OUT"
assert_contains "void rejects discord" "sup_discord=no" "$VOID_OUT"
assert_contains "void rejects brave-bin" "sup_brave=no" "$VOID_OUT"
assert_contains "void rejects spotify" "sup_spotify=no" "$VOID_OUT"
assert_contains "void rejects obsidian" "sup_obsidian=no" "$VOID_OUT"
assert_contains "void rejects onlyoffice-bin" "sup_onlyoffice=no" "$VOID_OUT"
assert_contains "void accepts hyprland" "sup_hypr=yes" "$VOID_OUT"
assert_contains "void accepts vesktop-bin" "sup_vesktop=yes" "$VOID_OUT"
assert_contains "void accepts zen-browser-bin" "sup_zen=yes" "$VOID_OUT"
assert_contains "void accepts steam" "sup_steam=yes" "$VOID_OUT"
assert_contains "void pm_enable_external_repo nonfree installs void-repo-nonfree" "xbps-install -Sy void-repo-nonfree" "$(cat "$VOID_SB/calls.log")"

# ==============================================================================
# 2. Fedora (dnf.sh)
# ==============================================================================
DNF_SB="$TMP_ROOT/dnf_sb"
mkdir -p "$DNF_SB/bin"
setup_sudo_mock "$DNF_SB/bin"
cat > "$DNF_SB/bin/rpm" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "-q" ]]; then
    shift
    [[ "${1:-}" == "--whatprovides" ]] && shift
    grep -qxF "${1:-}" "$MOCK_STATE/rpm_installed" 2>/dev/null
    exit $?
fi
exit 1
EOF
cat > "$DNF_SB/bin/dnf" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
chmod +x "$DNF_SB/bin/"*
printf 'umbriel-nightly\n' > "$DNF_SB/rpm_installed"
cat > "$DNF_SB/os-f41" <<'EOF'
ID=fedora
VERSION_ID=41
EOF
cat > "$DNF_SB/os-f42" <<'EOF'
ID=fedora
VERSION_ID=42
EOF
cat > "$DNF_SB/os-f43" <<'EOF'
ID=fedora
VERSION_ID=43
EOF
cat > "$DNF_SB/os-f44" <<'EOF'
ID=fedora
VERSION_ID=44
EOF

DNF_OUT="$(
    PATH="$DNF_SB/bin:$TOOLS_BIN" MOCK_STATE="$DNF_SB" OS_RELEASE_FILE="$DNF_SB/os-f44" bash -c '
        source "'"$REPO_ROOT"'/install/modules/pm/dnf.sh"
        echo "extra=${PM_EXTRA_PKGS[*]}"
        echo "drift=$(pm_resolve_name driftwm-bin)"
        echo "drift_terra=${PM_TERRA_MAP[driftwm-bin]:-}"
        echo "umbriel=$(pm_resolve_name umbriel)"
        echo "docker=$(pm_resolve_name docker)"
        echo "gh=$(pm_resolve_name github-cli)"
        echo "inst_umbriel=$(pm_is_installed umbriel && echo yes || echo no)"
        echo "inst_docker=$(pm_is_installed docker && echo yes || echo no)"
        echo "sup_chrome=$(pm_is_pkg_supported google-chrome && echo yes || echo no)"
        echo "sup_spotify=$(pm_is_pkg_supported spotify && echo yes || echo no)"
    '
)"
assert_contains "dnf PM_EXTRA_PKGS includes fprintd-pam" "fprintd-pam" "$DNF_OUT"
assert_contains "dnf maps driftwm-bin to driftwm" "drift=driftwm" "$DNF_OUT"
assert_contains "dnf marks driftwm-bin in PM_TERRA_MAP" "drift_terra=1" "$DNF_OUT"
assert_contains "dnf maps umbriel alternatives" "umbriel=umbriel|umbriel-nightly" "$DNF_OUT"
assert_contains "dnf maps docker alternatives" "docker=moby-engine|docker-cli" "$DNF_OUT"
assert_contains "dnf maps github-cli to gh" "gh=gh" "$DNF_OUT"
assert_contains "dnf pm_is_installed detects second alternative umbriel-nightly" "inst_umbriel=yes" "$DNF_OUT"
assert_contains "dnf pm_is_installed returns no when all alternatives absent" "inst_docker=no" "$DNF_OUT"
assert_contains "dnf rejects unmapped google-chrome" "sup_chrome=no" "$DNF_OUT"
assert_contains "dnf rejects unmapped spotify" "sup_spotify=no" "$DNF_OUT"

for ver in 41 42 43 44; do
    VER_CHECK="$(
        PATH="$DNF_SB/bin:$TOOLS_BIN" MOCK_STATE="$DNF_SB" OS_RELEASE_FILE="$DNF_SB/os-f$ver" bash -c '
            source "'"$REPO_ROOT"'/install/modules/pm/dnf.sh"
            echo "ver=$(dnf_fedora_version)"
            echo "drift=$(pm_is_pkg_supported driftwm-bin && echo yes || echo no)"
            echo "mango=$(pm_is_pkg_supported mangowm && echo yes || echo no)"
            echo "umbriel=$(pm_is_pkg_supported umbriel && echo yes || echo no)"
        '
    )"
    case "$ver" in
        41)
            assert_contains "F41 gates driftwm-bin" "drift=no" "$VER_CHECK"
            assert_contains "F41 gates mangowm" "mango=no" "$VER_CHECK"
            assert_contains "F41 gates umbriel" "umbriel=no" "$VER_CHECK"
            ;;
        42)
            assert_contains "F42 enables driftwm-bin" "drift=yes" "$VER_CHECK"
            assert_contains "F42 gates mangowm" "mango=no" "$VER_CHECK"
            assert_contains "F42 gates umbriel" "umbriel=no" "$VER_CHECK"
            ;;
        43)
            assert_contains "F43 enables driftwm-bin" "drift=yes" "$VER_CHECK"
            assert_contains "F43 enables mangowm" "mango=yes" "$VER_CHECK"
            assert_contains "F43 gates umbriel" "umbriel=no" "$VER_CHECK"
            ;;
        44)
            assert_contains "F44 enables driftwm-bin" "drift=yes" "$VER_CHECK"
            assert_contains "F44 enables mangowm" "mango=yes" "$VER_CHECK"
            assert_contains "F44 enables umbriel" "umbriel=yes" "$VER_CHECK"
            ;;
    esac
done

# ==============================================================================
# 3. Arch Linux (pacman.sh)
# ==============================================================================
PAC_SB="$TMP_ROOT/pac_sb"
mkdir -p "$PAC_SB/bin"
setup_sudo_mock "$PAC_SB/bin"
cat > "$PAC_SB/bin/pacman" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "-Si" ]]; then
    exit 1
fi
exit 1
EOF
cat > "$PAC_SB/bin/yay" <<'EOF'
#!/usr/bin/env bash
echo "yay $*" >> "$MOCK_STATE/calls.log"
for arg in "$@"; do
    last="$arg"
done
if [[ "$last" == "umbriel-git" ]]; then
    exit 0
fi
exit 1
EOF
chmod +x "$PAC_SB/bin/"*

PAC_OUT="$(
    PATH="$PAC_SB/bin:$TOOLS_BIN" MOCK_STATE="$PAC_SB" bash -c '
        source "'"$REPO_ROOT"'/install/modules/pm/pacman.sh"
        echo "extra=${PM_EXTRA_PKGS[*]}"
        pm_install_pkg umbriel 2
    '
)"
assert_contains "pacman PM_EXTRA_PKGS keeps unzip" "unzip" "$PAC_OUT"
assert_contains "pacman PM_EXTRA_PKGS keeps fontconfig" "fontconfig" "$PAC_OUT"
assert_contains "pacman PM_EXTRA_PKGS keeps base-devel" "base-devel" "$PAC_OUT"
assert_contains "pacman PM_EXTRA_PKGS appends pam-fprint-grosshack" "pam-fprint-grosshack" "$PAC_OUT"
assert_contains "pacman PM_EXTRA_PKGS appends ttf-nerd-fonts-symbols-mono" "ttf-nerd-fonts-symbols-mono" "$PAC_OUT"
assert_contains "pacman falls back to umbriel-git on AUR helper" " --needed --answerclean None --answerdiff None --answeredit None --answerupgrade None umbriel-git" "$(cat "$PAC_SB/calls.log")"

# ==============================================================================
# 4. deps.sh + ui.sh integration (skipping unsupported compositors / optional apps)
# ==============================================================================
DEPS_SB="$TMP_ROOT/deps_sb"
mkdir -p "$DEPS_SB/bin"
setup_sudo_mock "$DEPS_SB/bin"
cat > "$DEPS_SB/os-gentoo" <<'EOF'
ID=gentoo
PRETTY_NAME="Gentoo Linux"
EOF
cat > "$DEPS_SB/bin/emerge" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
chmod +x "$DEPS_SB/bin/"*

: > "$DEPS_SB/inst.log"
DEPS_OUT="$(
    PATH="$DEPS_SB/bin:$TOOLS_BIN" MOCK_STATE="$DEPS_SB" OS_RELEASE_FILE="$DEPS_SB/os-gentoo" \
    I18N_DIR="$REPO_ROOT/src/assets/languages" SERPANTINUM_DIR="$REPO_ROOT/src" LANG="en_US.UTF-8" \
    bash -c '
        source "'"$REPO_ROOT"'/src/scripts/i18n.sh"
        source "'"$REPO_ROOT"'/install/modules/pm.sh"
        source "'"$REPO_ROOT"'/install/modules/deps.sh"
        REQUIRED_PKGS=(jq)
        PM_EXTRA_PKGS=()
        OPT_SDDM=false
        FAILED_PKGS=()
        pm_prepare_repos() { :; }
        pm_remove_conflicting_pkg() { :; }
        pm_full_upgrade() { :; }
        pm_sync_repos() { :; }
        pm_bootstrap_helper() { :; }
        pm_missing_pkgs() { printf "%s\n" "$@"; }
        pm_install_batch() { PM_BATCH_LEFT=("$@"); }
        pm_install_pkg() {
            echo "install_pkg:$1" >> "'"$DEPS_SB"'/inst.log"
            return 0
        }
        pm_is_installed() { return 1; }
        ensure_quickshell_version() { :; }
        install_fonts() { :; }
        configure_qt_icon_theme() { :; }

        install_dependencies false update driftwm sway
        install_additional_packages brave-bin neovim
        echo "failed_count=${#FAILED_PKGS[@]}"
    '
)"
INST_LOG="$(cat "$DEPS_SB/inst.log")"
assert_contains "deps skips unsupported driftwm-bin with warning" "driftwm-bin is not available for this OS, skipping." "$DEPS_OUT"
assert_not_contains "deps never calls pm_install_pkg for driftwm-bin" "install_pkg:driftwm-bin" "$INST_LOG"
assert_contains "deps still installs supported sway" "install_pkg:sway" "$INST_LOG"
assert_contains "additional pkgs skips unsupported brave-bin" "[ SKIP ] brave-bin is not available for this OS" "$DEPS_OUT"
assert_not_contains "additional pkgs never installs brave-bin" "install_pkg:brave-bin" "$INST_LOG"
assert_contains "additional pkgs installs supported neovim" "install_pkg:neovim" "$INST_LOG"
assert_contains "skipped additional pkgs do not populate FAILED_PKGS" "failed_count=0" "$DEPS_OUT"

mkdir -p "$DEPS_SB/home" "$DEPS_SB/state"
UI_NONINT="$(
    PATH="$DEPS_SB/bin:$TOOLS_BIN" MOCK_STATE="$DEPS_SB" HOME="$DEPS_SB/home" XDG_STATE_HOME="$DEPS_SB/state" \
    OS_RELEASE_FILE="$DEPS_SB/os-gentoo" \
    I18N_DIR="$REPO_ROOT/src/assets/languages" SERPANTINUM_DIR="$REPO_ROOT/src" LANG="en_US.UTF-8" \
    bash -c '
        NONINTERACTIVE=1
        AUTO_INSTALL=1
        source "'"$REPO_ROOT"'/src/scripts/i18n.sh"
        source "'"$REPO_ROOT"'/install/modules/pm.sh"
        source "'"$REPO_ROOT"'/install/modules/deps.sh"
        source "'"$REPO_ROOT"'/install/modules/ui.sh"
        trap - EXIT INT TERM
        is_compositor_installed() { return 1; }
        SELECTED_COMPOSITORS=()
        init_compositor_detection
        run_installer_ui
        echo "comps=${SELECTED_COMPOSITORS[*]}"
        echo "fast_repos=$OPT_FAST_REPOS"
    '
)"
assert_not_contains "AUTO_INSTALL excludes unsupported driftwm on Gentoo" "driftwm" "$UI_NONINT"
assert_contains "AUTO_INSTALL includes supported hyprland on Gentoo" "hyprland" "$UI_NONINT"
assert_contains "non-pacman keeps OPT_FAST_REPOS=false" "fast_repos=false" "$UI_NONINT"

echo "Passed: $PASS, Failed: $FAIL"
[ "$FAIL" -eq 0 ]
