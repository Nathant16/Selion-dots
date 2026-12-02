#!/usr/bin/env bash

if [[ "${BASH_SOURCE[0]}" == */* ]]; then
    SCRIPT_DIR="$(cd -- "${BASH_SOURCE[0]%/*}" 2>/dev/null && pwd -P)"
else
    SCRIPT_DIR="$(pwd -P)"
fi

source "$SCRIPT_DIR/caching.sh" 2>/dev/null || true
source "$SCRIPT_DIR/config.sh" 2>/dev/null || true
source "$SCRIPT_DIR/i18n.sh" 2>/dev/null || true

ACTION="$1"
TARGET="$2"
SUBTARGET="$3"

send_qs_ipc() {
    local target_qml="${MAIN_QML:-${QS_DIR:-}/Shell.qml}"
    local cmd="${1:-}"
    local widget="${2:-}"
    local arg="${3:-}"
    if [[ -f "$target_qml" ]]; then
        quickshell -p "$target_qml" ipc call main handleCommand "$cmd" "$widget" "$arg" >/dev/null 2>&1
    else
        quickshell ipc call main handleCommand "$cmd" "$widget" "$arg" >/dev/null 2>&1
    fi
}

log_widget_launch() {
    local target="$1"
    [[ -z "$target" ]] && return

    local app_name="$target"
    if command -v t &>/dev/null; then
        case "$target" in
            wallpaper) app_name="$(t "widgets.wallpaper.name")" ;;
            network) app_name="$(t "widgets.network.name")" ;;
            volume) app_name="$(t "widgets.volume.name")" ;;
            settings) app_name="$(t "widgets.guide.name")" ;;
            calendar) app_name="$(t "widgets.calendar.name")" ;;
            music) app_name="$(t "widgets.music.name")" ;;
            notifications) app_name="$(t "widgets.notifications.name")" ;;
            system) app_name="$(t "widgets.system.name")" ;;
        esac
    fi

    if command -v serpantinum-core &>/dev/null; then
        serpantinum-core launcher log "$target" >/dev/null 2>&1 &
        if [[ -n "$app_name" && "$app_name" != "$target" && "$app_name" != "widgets."* ]]; then
            serpantinum-core launcher log "$app_name" >/dev/null 2>&1 &
        fi
    fi
}

if [[ "$ACTION" == "workspace" ]]; then
    if [[ "$2" =~ ^[0-9]+$ ]]; then
        ACTION="$2"
        TARGET="$3"
        SUBTARGET="$4"
    elif [[ "$3" =~ ^[0-9]+$ ]]; then
        ACTION="$3"
        TARGET="$2"
        SUBTARGET="$4"
    elif [[ "$4" =~ ^[0-9]+$ ]]; then
        ACTION="$4"
        TARGET="$2"
        SUBTARGET="$3"
    else
        ACTION="$2"
        TARGET="$3"
        SUBTARGET="$4"
    fi
fi

if [[ "$ACTION" =~ ^[0-9]+$ ]]; then
    if (( ACTION < 1 )); then
        exit 0
    fi

    DE="${XDG_CURRENT_DESKTOP:-${DESKTOP_SESSION:-}}"
    DE="${DE,,}"

    if [[ "$DE" == *"drift"* ]] || [[ -n "${DRIFTWM_SOCKET:-}" ]]; then
        if [[ "$TARGET" == "move" ]]; then
            driftwm msg action move-to-bookmark "$ACTION" >/dev/null 2>&1 &
        else
            driftwm msg action go-to-bookmark "$ACTION" >/dev/null 2>&1 &
        fi
    elif [[ "$DE" == *"niri"* ]] || [[ -n "${NIRI_SOCKET:-}" ]]; then
        if [[ "$TARGET" == "move" ]]; then
            niri msg action move-window-to-workspace "$ACTION" >/dev/null 2>&1 &
        else
            niri msg action focus-workspace "$ACTION" >/dev/null 2>&1 &
        fi
    elif [[ "$DE" == *"mango"* ]] || [[ -n "${MANGO_INSTANCE_SIGNATURE:-}" ]]; then
        if [[ "$TARGET" == "move" ]]; then
            { mmsg dispatch "tag,$ACTION" && mmsg dispatch "view,$ACTION"; } >/dev/null 2>&1 &
        else
            mmsg dispatch "view,$ACTION" >/dev/null 2>&1 &
        fi
    elif [[ "$DE" == *"umbriel"* ]] || [[ -n "${UMBRIEL_SOCKET:-}" ]]; then
        if [[ "$TARGET" == "move" ]]; then
            { umbriel msg window-move-to-workspace "$ACTION" 2>/dev/null || umbriel msg "window-move-to-workspace:$ACTION"; } >/dev/null 2>&1 &
        else
            { umbriel msg workspace-switch "$ACTION" 2>/dev/null || umbriel msg "workspace-switch:$ACTION"; } >/dev/null 2>&1 &
        fi
    elif [[ "$DE" == *"sway"* ]] || [[ -n "${SWAYSOCK:-}" ]]; then
        if [[ "$TARGET" == "move" ]]; then
            swaymsg move container to workspace number "$ACTION" >/dev/null 2>&1 &
        else
            swaymsg workspace number "$ACTION" >/dev/null 2>&1 &
        fi
    else
        if [[ "$TARGET" == "move" ]]; then
            { [ "$(hyprctl dispatch movetoworkspace "$ACTION" 2>/dev/null)" = ok ] || hyprctl dispatch 'hl.dsp.window.move({ workspace = "'"$ACTION"'" })' >/dev/null 2>&1; } &
        else
            { [ "$(hyprctl dispatch workspace "$ACTION" 2>/dev/null)" = ok ] || hyprctl dispatch 'hl.dsp.focus({ workspace = "'"$ACTION"'" })' >/dev/null 2>&1; } &
        fi
    fi

    send_qs_ipc "close" "" "" &

    exit 0
fi

if [[ -z "${WALLPAPER_DIR:-}" ]]; then
    if [[ -f "$HOME/.config/serpantinum/settings.json" ]] && command -v jq >/dev/null 2>&1; then
        cfg_wp="$(jq -r '.wallpaperDir // .wallpaper_dir // empty' "$HOME/.config/serpantinum/settings.json" 2>/dev/null || true)"
        [[ -n "$cfg_wp" && "$cfg_wp" != "null" ]] && WALLPAPER_DIR="${cfg_wp/#\~/$HOME}"
    fi
fi
if [[ -z "${WALLPAPER_DIR:-}" ]]; then
    if [[ -d "$HOME/Pictures/Wallpapers" ]]; then
        SRC_DIR="$HOME/Pictures/Wallpapers"
    elif [[ -d "$HOME/Pictures/Wallpaper" ]]; then
        SRC_DIR="$HOME/Pictures/Wallpaper"
    else
        SRC_DIR="$HOME/Pictures/Wallpapers"
    fi
else
    SRC_DIR="${WALLPAPER_DIR/#\~/$HOME}"
fi
THUMB_DIR="$QS_CACHE_WALLPAPER/thumbs"
PREP_LOCK="$QS_RUN_DIR/wallpaper_prep.lock"

export MAGICK_THREAD_LIMIT=1

QS_NETWORK_CACHE="$QS_CACHE_NETWORK"
NETWORK_MODE_FILE="$QS_NETWORK_CACHE/mode"


MANIFEST="$THUMB_DIR/.manifest"

build_manifest() {
    find "$THUMB_DIR" -type f ! -name '.source_dir' ! -name '.manifest' \
        -printf "%P\n" | sort > "$MANIFEST"
}

handle_wallpaper_prep() {
    [[ -d "$THUMB_DIR" ]] || mkdir -p "$THUMB_DIR"

    if [[ -d "$SRC_DIR" ]]; then
        local p_dir="$(dirname "$SRC_DIR")"
        if [[ -L "$p_dir/Wallpaper" ]]; then
            local link_target
            link_target="$(readlink "$p_dir/Wallpaper" 2>/dev/null || true)"
            if [[ "$link_target" == "Wallpapers" || "$link_target" == "$SRC_DIR" || "$link_target" == "Wallpapers/" ]]; then
                rm -f "$p_dir/Wallpaper"
            fi
        fi
    fi

    (
        if [[ -f "$PREP_LOCK" ]]; then
            if kill -0 "$(cat "$PREP_LOCK")" 2>/dev/null; then
                exit 0
            fi
        fi
        echo $BASHPID > "$PREP_LOCK"

        export THUMB_DIR SRC_DIR MANIFEST MAGICK_THREAD_LIMIT=1

        THUMB_SOURCE_FILE="$THUMB_DIR/.source_dir"
        if [[ -f "$THUMB_SOURCE_FILE" ]]; then
            read -r CACHED_SRC < "$THUMB_SOURCE_FILE"
            if [[ "$CACHED_SRC" != "$SRC_DIR" ]]; then
                find "$THUMB_DIR" -mindepth 1 ! -name '.source_dir' ! -name '.manifest' -delete 2>/dev/null || true
                echo "$SRC_DIR" > "$THUMB_SOURCE_FILE"
                > "$MANIFEST"
            fi
        else
            echo "$SRC_DIR" > "$THUMB_SOURCE_FILE"
            > "$MANIFEST"
        fi

        [[ ! -f "$MANIFEST" ]] && build_manifest

        SHOW_SELION="true"
        SETTINGS_JSON="${QS_SETTINGS:-$HOME/.config/serpantinum/settings.json}"
        if [[ -f "$SETTINGS_JSON" ]] && command -v jq >/dev/null 2>&1; then
            val="$(jq -r 'if has("showSelionWallpapers") then .showSelionWallpapers else true end' "$SETTINGS_JSON" 2>/dev/null || echo "true")"
            [[ "$val" == "false" ]] && SHOW_SELION="false"
        fi

        SRC_LIST=$(mktemp)
        if [[ "$SHOW_SELION" == "false" ]]; then
            if [[ "$(basename "$SRC_DIR")" == "Selion" ]]; then
                > "$SRC_LIST"
            else
                find -L "$SRC_DIR" -type f ! -path '*/.*' ! -path "${SRC_DIR%/}/Selion" ! -path "${SRC_DIR%/}/Selion/*" \
                    \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" \
                       -o -iname "*.gif" -o -iname "*.mp4" -o -iname "*.mkv" \
                       -o -iname "*.mov" -o -iname "*.webm" \) \
                    -printf "%P\n" 2>/dev/null | sort > "$SRC_LIST"
            fi
        else
            find -L "$SRC_DIR" -type f ! -path '*/.*' \
                \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" \
                   -o -iname "*.gif" -o -iname "*.mp4" -o -iname "*.mkv" \
                   -o -iname "*.mov" -o -iname "*.webm" \) \
                -printf "%P\n" 2>/dev/null | sort > "$SRC_LIST"
        fi

        comm -23 <(sed 's|\(^\|/\)000_|\1|' "$MANIFEST" | sort) "$SRC_LIST" | while IFS= read -r orphan; do
            [[ -z "$orphan" ]] && continue
            orphan_dir="$(dirname "$orphan")"
            orphan_base="$(basename "$orphan")"
            if [[ "$orphan_dir" == "." ]]; then
                rm -f "$THUMB_DIR/$orphan_base" "$THUMB_DIR/000_$orphan_base"
                v_entry="000_$orphan_base"
            else
                rm -f "$THUMB_DIR/$orphan" "$THUMB_DIR/$orphan_dir/000_$orphan_base"
                v_entry="$orphan_dir/000_$orphan_base"
            fi
            if [[ -f "$MANIFEST" ]]; then
                tmp_m="$(mktemp)"
                grep -vxF -e "$orphan" -e "$v_entry" "$MANIFEST" > "$tmp_m" 2>/dev/null || true
                mv -f "$tmp_m" "$MANIFEST"
            fi
        done

        while IFS= read -r filename; do
            img="$SRC_DIR/$filename"
            [[ -f "$img" ]] || continue

            extension="${filename##*.}"
            file_dir="$(dirname "$filename")"
            file_base="$(basename "$filename")"

            if [[ "${extension,,}" == "webp" ]]; then
                new_img="${img%.*}.jpg"
                magick "$img" "$new_img" && rm -f "$img"
                img="$new_img"
                filename="${filename%.*}.jpg"
                file_base="$(basename "$filename")"
                extension="jpg"
            fi

            if [[ "${extension,,}" =~ ^(mp4|mkv|mov|webm)$ ]]; then
                if [[ "$file_dir" == "." ]]; then
                    thumb="$THUMB_DIR/000_$file_base"
                    v_rel="000_$file_base"
                else
                    thumb="$THUMB_DIR/$file_dir/000_$file_base"
                    v_rel="$file_dir/000_$file_base"
                fi
                mkdir -p "$(dirname "$thumb")"
                [[ -f "$THUMB_DIR/$filename" ]] && rm -f "$THUMB_DIR/$filename"
                if [[ ! -f "$thumb" ]]; then
                    ffmpeg -y -ss 00:00:05 -i "$img" -vframes 1 \
                        -threads 1 -f image2 -q:v 2 "$thumb" >/dev/null 2>&1 || rm -f "$thumb"
                    [[ -f "$thumb" ]] && echo "$v_rel" >> "$MANIFEST"
                fi
            else
                thumb="$THUMB_DIR/$filename"
                mkdir -p "$(dirname "$thumb")"
                if [[ ! -f "$thumb" ]]; then
                    magick "$img" -resize x420 -quality 70 "$thumb" >/dev/null 2>&1 || rm -f "$thumb"
                    [[ -f "$thumb" ]] && echo "$filename" >> "$MANIFEST"
                fi
            fi
        done < <(comm -23 "$SRC_LIST" <(sed 's|\(^\|/\)000_|\1|' "$MANIFEST" | sort))

        rm -f "$SRC_LIST" "$PREP_LOCK"
    ) </dev/null >/dev/null 2>&1 &
}

if [[ "$ACTION" == "close" ]]; then
    send_qs_ipc "close" "" ""
    exit 0
fi

if [[ ( "$ACTION" == "open" || "$ACTION" == "toggle" ) && "$TARGET" == "autohide" ]]; then
    echo "qs_manager: 'msg $ACTION autohide' is deprecated, use 'msg bar autohide' instead" >&2
    ACTION="bar"
fi

case "$ACTION $TARGET" in
    "notifications clear"|"network airplane"|"bar autohide")
        send_qs_ipc "$ACTION" "$TARGET" ""
        exit 0
        ;;
esac

if [[ "$ACTION" == "guide" || "$ACTION" == "settings" ]]; then
    [[ "$ACTION" == "guide" ]] && echo "qs_manager: 'guide' is deprecated, use 'settings' instead" >&2
    SUBTARGET="$TARGET"
    TARGET="settings"
    ACTION="open"
fi

if [[ ( "$ACTION" == "open" || "$ACTION" == "toggle" ) && ( "$TARGET" == "settings" || "$TARGET" == "guide" ) ]]; then
    [[ "$TARGET" == "guide" ]] && echo "qs_manager: 'guide' is deprecated, use 'settings' instead" >&2
    log_widget_launch "settings" &
    exec bash "$SCRIPT_DIR/settings.sh" "$ACTION" "$SUBTARGET"
fi

if [[ "$ACTION" == "open" || "$ACTION" == "toggle" ]]; then
    log_widget_launch "$TARGET" &
    case "$TARGET" in
        network)
            [[ -d "$QS_NETWORK_CACHE" ]] || mkdir -p "$QS_NETWORK_CACHE"
            [[ -n "$SUBTARGET" ]] && echo "$SUBTARGET" > "$NETWORK_MODE_FILE"
            ;;
        wallpaper)
            handle_wallpaper_prep
            SUBTARGET=""
            ;;
    esac
    send_qs_ipc "$ACTION" "$TARGET" "$SUBTARGET"
    exit 0
fi
