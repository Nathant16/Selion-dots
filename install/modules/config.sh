CONFIG_DIR="$HOME/.config/serpantinum"
CONFIG_FILE="$CONFIG_DIR/settings.json"

init_serpantinum_config() {
    local project_root="$1"
    local wallpaper_dir="$2"
    local install_state="$3"
    local is_reinstall="$4"
    local template_json="$project_root/config/serpantinum/settings.json"
    local script_path="$project_root/src/scripts/location.sh"

    if [[ "$install_state" == "current" && "$is_reinstall" != "true" ]]; then
        # Ensure wallpaperDir is populated even on updates if missing
        if [ -f "$CONFIG_FILE" ] && command -v jq >/dev/null 2>&1; then
            local cur_wp
            cur_wp="$(jq -r '.wallpaperDir // .wallpaper_dir // empty' "$CONFIG_FILE" 2>/dev/null || true)"
            if [ -z "$cur_wp" ] && [ -n "$wallpaper_dir" ]; then
                local updated tmp_cfg
                updated="$(jq --arg wp "$wallpaper_dir" '. + {wallpaperDir: $wp}' "$CONFIG_FILE" 2>/dev/null || true)"
                if [ -n "$updated" ]; then
                    tmp_cfg="$(mktemp "$CONFIG_DIR/.settings_tmp.XXXXXX")"
                    printf '%s\n' "$updated" > "$tmp_cfg" && chmod 644 "$tmp_cfg" 2>/dev/null && mv -f "$tmp_cfg" "$CONFIG_FILE" || rm -f "$tmp_cfg"
                fi
            fi
        fi
        return 0
    fi

    mkdir -p "$CONFIG_DIR"

    local sys_lang="en"
    command -v detect_system_language &>/dev/null && sys_lang="$(detect_system_language)"

    if [ -f "$template_json" ]; then
        if [ -f "$CONFIG_FILE" ] && [ -s "$CONFIG_FILE" ]; then
            local merged_json
            merged_json=$(jq -s --arg wp "$wallpaper_dir" --arg lang "$sys_lang" '
                (.[0] * .[1])
                * (if ($wp | length > 0) then {wallpaperDir: $wp} else {} end)
                * (if (.[1].general.language // null) == null then {general: {language: $lang}} else {} end)
            ' "$template_json" "$CONFIG_FILE" 2>/dev/null)
            if [ -n "$merged_json" ]; then
                local tmp_cfg
                tmp_cfg="$(mktemp "$CONFIG_DIR/.settings_tmp.XXXXXX")"
                printf '%s\n' "$merged_json" > "$tmp_cfg" && chmod 644 "$tmp_cfg" 2>/dev/null && mv -f "$tmp_cfg" "$CONFIG_FILE" || rm -f "$tmp_cfg"
            fi
        else
            local initial_json
            initial_json=$(jq --arg wp "$wallpaper_dir" --arg lang "$sys_lang" '
                . * (if ($wp | length > 0) then {wallpaperDir: $wp} else {} end)
                  * {general: {language: $lang}}
            ' "$template_json" 2>/dev/null)
            if [ -n "$initial_json" ]; then
                local tmp_cfg
                tmp_cfg="$(mktemp "$CONFIG_DIR/.settings_tmp.XXXXXX")"
                printf '%s\n' "$initial_json" > "$tmp_cfg" && chmod 644 "$tmp_cfg" 2>/dev/null && mv -f "$tmp_cfg" "$CONFIG_FILE" || rm -f "$tmp_cfg"
            else
                cp "$template_json" "$CONFIG_FILE"
            fi
        fi
    elif [ ! -f "$CONFIG_FILE" ]; then
        if [ -n "$wallpaper_dir" ]; then
            echo "{\"wallpaperDir\": \"$wallpaper_dir\"}" > "$CONFIG_FILE"
        else
            echo "{}" > "$CONFIG_FILE"
        fi
    fi

    if [[ "$is_reinstall" == "true" || "$install_state" == "fresh" || "$install_state" == "legacy" ]]; then
        if [ -f "$script_path" ]; then
            bash "$script_path" --refresh >/dev/null 2>&1 || true
        elif [ -f "${XDG_DATA_HOME:-$HOME/.local/share}/serpantinum/current/src/scripts/location.sh" ]; then
            bash "${XDG_DATA_HOME:-$HOME/.local/share}/serpantinum/current/src/scripts/location.sh" --refresh >/dev/null 2>&1 || true
        fi
    fi
}
