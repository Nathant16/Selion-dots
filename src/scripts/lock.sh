#!/usr/bin/env bash

source "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/caching.sh"
qs_ensure_cache "lock"

case "$1" in
    --static) action="activateStatic" ;;
    --sleep) action="activateForSleep" ;;
    --pause-auth) action="pauseAuth" ;;
    --reauth) action="restartAuth" ;;
    *) action="activate" ;;
esac

quickshell -p "$MAIN_QML" ipc --any-display call lock "$action"
