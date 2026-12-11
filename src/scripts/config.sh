#!/usr/bin/env bash

declare -F qs_ensure_cache >/dev/null || {
    if [ -n "${SERPANTINUM_DIR:-}" ] && [ -f "$SERPANTINUM_DIR/scripts/caching.sh" ]; then
        source "$SERPANTINUM_DIR/scripts/caching.sh"
    elif [[ "${BASH_SOURCE[0]}" == /* && ! -L "${BASH_SOURCE[0]}" ]]; then
        source "${BASH_SOURCE[0]%/*}/caching.sh"
    else
        source "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/caching.sh"
    fi
}

CONFIG_SETTINGS_JSON="${QS_SETTINGS:-$HOME/.config/serpantinum/settings.json}"

_config_atomic_write_from_file() {
    local src_file="$1"
    local target_file="$2"
    local target_dir tmp_file
    target_dir="${target_file%/*}"
    [[ "$target_file" == */* ]] || target_dir="."
    : "${target_dir:=/}"
    tmp_file="$(mktemp "${target_dir}/.settings_tmp.XXXXXX")" || return 1
    if jq -e . "$src_file" >/dev/null 2>&1; then
        cp "$src_file" "$tmp_file" && chmod 644 "$tmp_file" 2>/dev/null && mv -f "$tmp_file" "$target_file"
        return $?
    fi
    rm -f "$tmp_file"
    return 1
}

_config_backup_current_locked() {
    local target_file="$1"
    local bak_file="${target_file}.bak"
    local target_dir="."
    if [[ "$target_file" == */* ]]; then
        target_dir="${target_file%/*}"
        : "${target_dir:=/}"
    fi
    if [[ -s "$target_file" ]] && jq -e 'type == "object"' "$target_file" >/dev/null 2>&1; then
        local bak_tmp
        bak_tmp="$(mktemp "${target_dir}/.settings_bak.XXXXXX")" || return 0
        if cp "$target_file" "$bak_tmp" 2>/dev/null; then
            chmod 644 "$bak_tmp" 2>/dev/null || true
            mv -f "$bak_tmp" "$bak_file" 2>/dev/null || rm -f "$bak_tmp"
        else
            rm -f "$bak_tmp"
        fi
    fi
}

_config_ensure_settings_locked() {
    local dir="." bak_file
    if [[ "$CONFIG_SETTINGS_JSON" == */* ]]; then
        dir="${CONFIG_SETTINGS_JSON%/*}"
        : "${dir:=/}"
    fi
    [[ -d "$dir" ]] || mkdir -p "$dir"
    bak_file="${CONFIG_SETTINGS_JSON}.bak"

    if [[ -s "$CONFIG_SETTINGS_JSON" ]] && jq -e 'type == "object"' "$CONFIG_SETTINGS_JSON" >/dev/null 2>&1; then
        return 0
    fi

    if [[ -s "$bak_file" ]] && jq -e 'type == "object"' "$bak_file" >/dev/null 2>&1; then
        _config_atomic_write_from_file "$bak_file" "$CONFIG_SETTINGS_JSON" && return 0
    fi

    local init_tmp
    init_tmp="$(mktemp "${dir}/.settings_init.XXXXXX")" || return 1
    printf '{}\n' > "$init_tmp"
    chmod 644 "$init_tmp" 2>/dev/null || true
    mv -f "$init_tmp" "$CONFIG_SETTINGS_JSON"
}

_config_ensure_settings() {
    local dir lock_file
    dir="$(dirname "$CONFIG_SETTINGS_JSON")"
    [[ -d "$dir" ]] || mkdir -p "$dir"
    lock_file="${CONFIG_SETTINGS_JSON}.lock"
    (
        if command -v flock >/dev/null 2>&1; then
            flock -x 200
        fi
        _config_ensure_settings_locked
    ) 200>"$lock_file"
}

get_setting() {
    local key="$1"
    local fallback="${2:-}"
    local dir lock_file val
    dir="$(dirname "$CONFIG_SETTINGS_JSON")"
    [[ -d "$dir" ]] || mkdir -p "$dir"
    lock_file="${CONFIG_SETTINGS_JSON}.lock"

    val="$(
        exec 200>"$lock_file"
        if command -v flock >/dev/null 2>&1; then
            flock -x 200
        fi
        _config_ensure_settings_locked
        jq -r --arg k "$key" 'if has($k) then .[$k] else "__MISSING__" end' "$CONFIG_SETTINGS_JSON" 2>/dev/null
    )"
    if [[ -z "$val" || "$val" == "__MISSING__" || "$val" == "null" ]]; then
        printf '%s' "$fallback"
    else
        printf '%s' "$val"
    fi
}

set_setting() {
    local key="$1"
    local value="$2"
    local dir lock_file json_value
    dir="$(dirname "$CONFIG_SETTINGS_JSON")"
    [[ -d "$dir" ]] || mkdir -p "$dir"
    lock_file="${CONFIG_SETTINGS_JSON}.lock"

    if printf '%s\n' "$value" | jq -e . >/dev/null 2>&1; then
        json_value="$value"
    else
        json_value="$(jq -Rn --arg v "$value" '$v')"
    fi

    (
        if command -v flock >/dev/null 2>&1; then
            flock -x 200
        fi
        _config_ensure_settings_locked
        _config_backup_current_locked "$CONFIG_SETTINGS_JSON"
        local tmp
        tmp="$(mktemp "${dir}/.settings_tmp.XXXXXX")" || exit 1
        trap 'rm -f "$tmp"' EXIT
        if jq --arg k "$key" --argjson v "$json_value" '. + {($k): $v}' "$CONFIG_SETTINGS_JSON" > "$tmp" 2>/dev/null; then
            if [[ -s "$tmp" ]] && jq -e 'type == "object"' "$tmp" >/dev/null 2>&1; then
                chmod 644 "$tmp" 2>/dev/null || true
                mv -f "$tmp" "$CONFIG_SETTINGS_JSON"
                trap - EXIT
                exit 0
            fi
        fi
        rm -f "$tmp"
        exit 1
    ) 200>"$lock_file"
}

update_settings_bulk() {
    local json_obj="$1"
    local dir lock_file
    dir="$(dirname "$CONFIG_SETTINGS_JSON")"
    [[ -d "$dir" ]] || mkdir -p "$dir"
    lock_file="${CONFIG_SETTINGS_JSON}.lock"

    (
        if command -v flock >/dev/null 2>&1; then
            flock -x 200
        fi
        _config_ensure_settings_locked
        _config_backup_current_locked "$CONFIG_SETTINGS_JSON"
        local tmp
        tmp="$(mktemp "${dir}/.settings_tmp.XXXXXX")" || exit 1
        trap 'rm -f "$tmp"' EXIT
        if jq --argjson patch "$json_obj" '. + $patch' "$CONFIG_SETTINGS_JSON" > "$tmp" 2>/dev/null; then
            if [[ -s "$tmp" ]] && jq -e 'type == "object"' "$tmp" >/dev/null 2>&1; then
                chmod 644 "$tmp" 2>/dev/null || true
                mv -f "$tmp" "$CONFIG_SETTINGS_JSON"
                trap - EXIT
                exit 0
            fi
        fi
        rm -f "$tmp"
        exit 1
    ) 200>"$lock_file"
}
