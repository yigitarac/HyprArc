#!/usr/bin/env bash
# HyprArc — Clipboard history picker via cliphist + rofi
set -u

if pkill -x rofi 2>/dev/null; then
    exit 0
fi

if ! command -v cliphist >/dev/null 2>&1; then
    notify-send "Clipboard History" "cliphist is not installed."
    exit 1
fi

pgrep -f "wl-paste.*cliphist store" >/dev/null 2>&1 || {
    wl-paste --type text --watch cliphist store >/dev/null 2>&1 &
    wl-paste --type image --watch cliphist store >/dev/null 2>&1 &
}

selection="$(cliphist list | rofi -dmenu -p "󰅌 clipboard:")"
[ -n "$selection" ] && printf '%s' "$selection" | cliphist decode | wl-copy
