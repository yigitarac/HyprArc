#!/usr/bin/env bash
# HyprArc — Interactive Installer
# Backs up existing configs, creates symlinks, builds themes, and applies a theme.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
LOCAL_BIN="$HOME/.local/bin"
BACKUP_DIR="$CONFIG_DIR/hyprarc-backup-$(date +%Y%m%d-%H%M%S)"
BACKED_UP=0

THEME=""
AUTO_YES=0
CHECK_DEPS=1
FASTFETCH_MODE="auto"

usage() {
    cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Options:
  --theme <slug>        Theme to apply after installation (e.g., moss, lichen, nord, gruvbox)
  --fastfetch <mode>    Fastfetch logo: auto, skip, fedora, arch, cachyos, endeavouros, nixos, debian, ubuntu
  --yes, -y             Run non-interactively (accept defaults)
  --no-deps             Skip dependency check
  --help, -h            Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --theme)
            THEME="${2:-}"
            shift 2
            ;;
        --fastfetch)
            FASTFETCH_MODE="${2:-auto}"
            shift 2
            ;;
        --yes|-y)
            AUTO_YES=1
            shift
            ;;
        --no-deps)
            CHECK_DEPS=0
            shift
            ;;
        --help|-h)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            usage
            exit 1
            ;;
    esac
done

info()  { printf '\033[1;32m[HyprArc]\033[0m %s\n' "$*"; }
warn()  { printf '\033[1;33m[Warning]\033[0m %s\n' "$*"; }
err()   { printf '\033[1;31m[Error]\033[0m %s\n' "$*" >&2; }

link_file() {
    local src="$1"
    local dst="$2"

    mkdir -p "$(dirname "$dst")"

    if [[ -L "$dst" ]]; then
        local current_target
        current_target="$(readlink -f "$dst" || true)"
        if [[ "$current_target" == "$(readlink -f "$src")" ]]; then
            return 0
        fi
        rm -f "$dst"
    elif [[ -e "$dst" ]]; then
        local rel="${dst#"$CONFIG_DIR"/}"
        local backup_target="$BACKUP_DIR/$rel"
        mkdir -p "$(dirname "$backup_target")"
        mv "$dst" "$backup_target"
        BACKED_UP=1
    fi

    ln -s "$src" "$dst"
}

check_dependencies() {
    local required=(hyprland waybar rofi alacritty swaync swayosd-server hyprlock hypridle python3)
    local optional=(swaybg cliphist wl-copy hyprshot playerctl fastfetch notify-send)
    local missing_req=()
    local missing_opt=()

    for cmd in "${required[@]}"; do
        command -v "$cmd" >/dev/null 2>&1 || missing_req+=("$cmd")
    done
    for cmd in "${optional[@]}"; do
        command -v "$cmd" >/dev/null 2>&1 || missing_opt+=("$cmd")
    done

    if [[ ${#missing_req[@]} -gt 0 ]]; then
        warn "Missing core tools: ${missing_req[*]}"
    fi
    if [[ ${#missing_opt[@]} -gt 0 ]]; then
        info "Optional tools not found: ${missing_opt[*]}"
    fi
}

choose_theme() {
    if [[ -n "$THEME" ]]; then
        return 0
    fi
    if [[ "$AUTO_YES" -eq 1 ]]; then
        THEME="moss"
        return 0
    fi

    echo
    info "Available themes:"
    local slugs=()
    local i=1
    for dir in "$REPO_DIR"/themes/*/; do
        [[ -f "$dir/palette.json" ]] || continue
        local slug
        slug="$(basename "$dir")"
        slugs+=("$slug")
        printf '  %d) %s\n' "$i" "$slug"
        ((i++))
    done

    printf '\nChoose initial theme [1-%d] (default: moss): ' "${#slugs[@]}"
    read -r choice
    if [[ -z "$choice" ]]; then
        THEME="moss"
    elif [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#slugs[@]} )); then
        THEME="${slugs[$((choice - 1))]}"
    else
        THEME="$choice"
    fi
}

choose_fastfetch() {
    if [[ "$AUTO_YES" -eq 1 ]]; then
        return 0
    fi
    echo
    info "Fastfetch configuration:"
    echo "  1) Auto-detect compact distro logo (Recommended)"
    echo "  2) Fedora    3) Arch    4) CachyOS    5) EndeavourOS"
    echo "  6) NixOS     7) Debian  8) Ubuntu"
    echo "  9) Skip (keep my existing Fastfetch config)"
    printf '\nChoose Fastfetch option [1-9] (default: 1): '
    read -r ff_choice
    case "$ff_choice" in
        ""|1) FASTFETCH_MODE="auto" ;;
        2) FASTFETCH_MODE="fedora" ;;
        3) FASTFETCH_MODE="arch" ;;
        4) FASTFETCH_MODE="cachyos" ;;
        5) FASTFETCH_MODE="endeavouros" ;;
        6) FASTFETCH_MODE="nixos" ;;
        7) FASTFETCH_MODE="debian" ;;
        8) FASTFETCH_MODE="ubuntu" ;;
        9) FASTFETCH_MODE="skip" ;;
        *) FASTFETCH_MODE="auto" ;;
    esac
}

install_fastfetch_config() {
    if [[ "$FASTFETCH_MODE" == "skip" ]]; then
        info "Skipping Fastfetch (keeping existing config)."
        return 0
    fi
    if [[ "$FASTFETCH_MODE" == "auto" ]]; then
        link_file "$REPO_DIR/config/fastfetch/config.jsonc" "$CONFIG_DIR/fastfetch/config.jsonc"
        return 0
    fi

    # Write distro-specific small logo preset without modifying repo file
    local dst="$CONFIG_DIR/fastfetch/config.jsonc"
    mkdir -p "$(dirname "$dst")"
    if [[ -e "$dst" || -L "$dst" ]]; then
        local backup_target="$BACKUP_DIR/fastfetch/config.jsonc"
        mkdir -p "$(dirname "$backup_target")"
        mv "$dst" "$backup_target"
        BACKED_UP=1
    fi
    python3 - "$REPO_DIR/config/fastfetch/config.jsonc" "$dst" "${FASTFETCH_MODE}_small" <<'PY'
import json, sys
src, dst, logo_src = sys.argv[1], sys.argv[2], sys.argv[3]
data = json.load(open(src, encoding="utf-8"))
data.setdefault("logo", {}).pop("type", None)
data["logo"]["source"] = logo_src
with open(dst, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
PY
    info "Configured Fastfetch logo preset: ${FASTFETCH_MODE}_small"
}

optional_apps_menu() {
    if [[ "$AUTO_YES" -eq 1 ]]; then
        return 0
    fi
    echo
    info "Optional HyprArc-themed companion apps:"
    echo "  HyprArc automatically themes Zed, Luciole, GTK 3/4 (Helium), and SDDM if installed."
    printf 'Would you like to install optional themed apps now? [y/N] '
    read -r ans
    if [[ "${ans,,}" != "y" && "${ans,,}" != "yes" ]]; then
        return 0
    fi

    if ! command -v zed >/dev/null 2>&1 && ! command -v zed-cli >/dev/null 2>&1; then
        printf '  Install Zed editor (official installer)? [y/N] '
        read -r a_zed
        if [[ "${a_zed,,}" == "y" || "${a_zed,,}" == "yes" ]]; then
            curl -f https://zed.dev/install.sh | sh || warn "Zed installation failed."
        fi
    fi

    printf '  Install dynamic HyprArc SDDM login theme (requires sudo)? [y/N] '
    read -r a_sddm
    if [[ "${a_sddm,,}" == "y" || "${a_sddm,,}" == "yes" ]]; then
        sudo bash "$REPO_DIR/scripts/install-sddm.sh" || warn "SDDM theme installation failed."
    fi
}

main() {
    info "Installing HyprArc from $REPO_DIR"

    if [[ "$CHECK_DEPS" -eq 1 ]]; then
        check_dependencies
    fi

    choose_theme
    choose_fastfetch

    if [[ ! -f "$REPO_DIR/themes/$THEME/palette.json" ]]; then
        err "Theme '$THEME' not found in $REPO_DIR/themes/"
        exit 1
    fi

    if [[ "$AUTO_YES" -eq 0 ]]; then
        printf '\nThis will back up conflicting configs and link HyprArc (theme: %s, fastfetch: %s). Continue? [Y/n] ' "$THEME" "$FASTFETCH_MODE"
        read -r confirm
        if [[ "${confirm,,}" == "n" || "${confirm,,}" == "no" ]]; then
            info "Installation cancelled."
            exit 0
        fi
    fi

    # Link core configs (preserving local.lua, wallpapers, and custom scripts)
    link_file "$REPO_DIR/config/hypr/hyprland.lua"      "$CONFIG_DIR/hypr/hyprland.lua"
    link_file "$REPO_DIR/config/hypr/hyprlock.conf"     "$CONFIG_DIR/hypr/hyprlock.conf"
    link_file "$REPO_DIR/config/hypr/hypridle.conf"     "$CONFIG_DIR/hypr/hypridle.conf"
    link_file "$REPO_DIR/config/waybar/config"          "$CONFIG_DIR/waybar/config"
    link_file "$REPO_DIR/config/waybar/style.css"       "$CONFIG_DIR/waybar/style.css"
    link_file "$REPO_DIR/config/swaync/config.json"     "$CONFIG_DIR/swaync/config.json"
    link_file "$REPO_DIR/config/swaync/style.css"       "$CONFIG_DIR/swaync/style.css"
    link_file "$REPO_DIR/config/swayosd/style.css"      "$CONFIG_DIR/swayosd/style.css"
    link_file "$REPO_DIR/config/rofi/config.rasi"       "$CONFIG_DIR/rofi/config.rasi"
    link_file "$REPO_DIR/config/alacritty/alacritty.toml" "$CONFIG_DIR/alacritty/alacritty.toml"
    install_fastfetch_config

    # Link HyprArc scripts
    mkdir -p "$CONFIG_DIR/hypr/scripts" "$LOCAL_BIN"
    link_file "$REPO_DIR/scripts/lock-screen.py"          "$CONFIG_DIR/hypr/scripts/lock-screen.py"
    link_file "$REPO_DIR/scripts/power-menu.py"           "$CONFIG_DIR/hypr/scripts/power-menu.py"
    link_file "$REPO_DIR/scripts/bluetooth-indicator.py"  "$CONFIG_DIR/hypr/scripts/bluetooth-indicator.py"
    link_file "$REPO_DIR/scripts/clipboard.sh"            "$CONFIG_DIR/hypr/scripts/clipboard.sh"
    link_file "$REPO_DIR/scripts/hyprarc-theme"       "$CONFIG_DIR/hypr/scripts/hyprarc-theme"
    link_file "$REPO_DIR/scripts/hyprarc-wallpaper"   "$CONFIG_DIR/hypr/scripts/hyprarc-wallpaper"
    link_file "$REPO_DIR/scripts/hyprarc-settings.py" "$CONFIG_DIR/hypr/scripts/hyprarc-settings.py"
    link_file "$REPO_DIR/scripts/theme-build.py"      "$CONFIG_DIR/hypr/scripts/theme-build.py"
    link_file "$REPO_DIR/scripts/hyprarc-theme"       "$LOCAL_BIN/hyprarc-theme"
    link_file "$REPO_DIR/scripts/hyprarc-wallpaper"   "$LOCAL_BIN/hyprarc-wallpaper"
    link_file "$REPO_DIR/scripts/hyprarc-settings.py" "$LOCAL_BIN/hyprarc-settings"

    optional_apps_menu

    # Build all themes and activate chosen theme
    info "Building all HyprArc themes..."
    python3 "$REPO_DIR/scripts/theme-build.py" --all --repo "$REPO_DIR"

    info "Applying theme '$THEME'..."
    HYPRARC_ROOT="$REPO_DIR" python3 "$REPO_DIR/scripts/hyprarc-theme" "$THEME"

    echo
    if [[ "$BACKED_UP" -eq 1 ]]; then
        info "Previous configs backed up to: $BACKUP_DIR"
    fi
    if [[ ! -f "$CONFIG_DIR/hypr/local.lua" ]]; then
        info "Tip: Copy config/hypr/local.lua.example to ~/.config/hypr/local.lua for machine-specific monitor/GPU/keyboard settings."
    fi
    info "Done! Press Super + Shift + T (or run 'hyprarc-theme') anytime to switch themes."
}

main "$@"
