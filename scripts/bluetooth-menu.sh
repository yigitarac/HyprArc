#!/usr/bin/env bash
# HyprArc — Waybar Bluetooth status & Rofi quick menu
set -u

status_json() {
    if ! command -v bluetoothctl >/dev/null 2>&1; then
        printf '{"text":"󰂲","tooltip":"bluetoothctl not found","class":"off"}\n'
        return
    fi

    if ! bluetoothctl show 2>/dev/null | grep -q "Powered: yes"; then
        printf '{"text":"󰂲","tooltip":"Bluetooth: Off (click to turn on)","class":"off"}\n'
        return
    fi

    mapfile -t connected < <(bluetoothctl devices Connected 2>/dev/null | sed 's/^Device [^ ]* //')
    if [[ ${#connected[@]} -gt 0 ]]; then
        local joined
        joined="$(printf '%s, ' "${connected[@]}")"
        joined="${joined%, }"
        # Escape quotes for valid JSON
        joined="${joined//\"/\\\"}"
        printf '{"text":"󰂱","tooltip":"Bluetooth: Connected (%s)","class":"connected"}\n' "$joined"
    else
        printf '{"text":"󰂯","tooltip":"Bluetooth: On","class":"on"}\n'
    fi
}

toggle_power() {
    if bluetoothctl show 2>/dev/null | grep -q "Powered: yes"; then
        bluetoothctl power off >/dev/null 2>&1
    else
        bluetoothctl power on >/dev/null 2>&1
    fi
}

open_menu() {
    if pkill -x rofi 2>/dev/null; then
        exit 0
    fi

    local powered=0
    bluetoothctl show 2>/dev/null | grep -q "Powered: yes" && powered=1

    local lines=()
    if [[ $powered -eq 1 ]]; then
        lines+=("󰂲  Turn Off Bluetooth")
        while IFS= read -r line; do
            [[ -z "$line" ]] && continue
            local mac name icon
            mac="$(awk '{print $2}' <<< "$line")"
            name="$(cut -d' ' -f3- <<< "$line")"
            if bluetoothctl info "$mac" 2>/dev/null | grep -q "Connected: yes"; then
                icon="●"
            else
                icon="○"
            fi
            lines+=("${icon}  ${name}  [${mac}]")
        done < <(bluetoothctl devices Paired 2>/dev/null)
    else
        lines+=("󰂯  Turn On Bluetooth")
    fi

    if command -v blueman-manager >/dev/null 2>&1; then
        lines+=("󰒓  Open Bluetooth Manager")
    fi

    local choice
    choice="$(printf '%s\n' "${lines[@]}" | rofi -dmenu -i -p "󰂯 bluetooth" -no-custom)"
    [[ -z "$choice" ]] && exit 0

    case "$choice" in
        *"Turn Off Bluetooth"*)
            bluetoothctl power off >/dev/null 2>&1
            ;;
        *"Turn On Bluetooth"*)
            bluetoothctl power on >/dev/null 2>&1
            ;;
        *"Open Bluetooth Manager"*)
            blueman-manager >/dev/null 2>&1 &
            ;;
        *"["*"]"*)
            local mac
            mac="$(sed -n 's/.*\[\([^]]*\)\].*/\1/p' <<< "$choice")"
            if [[ -n "$mac" ]]; then
                if bluetoothctl info "$mac" 2>/dev/null | grep -q "Connected: yes"; then
                    bluetoothctl disconnect "$mac" >/dev/null 2>&1 && notify-send -a Bluetooth "Disconnected" "$choice"
                else
                    bluetoothctl connect "$mac" >/dev/null 2>&1 && notify-send -a Bluetooth "Connected" "$choice"
                fi
            fi
            ;;
    esac
}

case "${1:-menu}" in
    status) status_json ;;
    toggle) toggle_power ;;
    menu|*) open_menu ;;
esac
