#!/usr/bin/env bash
# HyprArc — One-time SDDM Dynamic Theme Installer
# Sets up /usr/share/sddm/themes/hyprarc and a user-writable /var/cache/hyprarc-sddm
# so hyprarc-theme and hyprarc-wallpaper can sync SDDM colors & wallpaper without sudo.
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Please run with sudo: sudo bash $0"
    exit 1
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET_USER="${SUDO_USER:-root}"
TARGET_GROUP="$(id -gn "$TARGET_USER")"
THEME_DST="/usr/share/sddm/themes/hyprarc"
CACHE_DIR="/var/cache/hyprarc-sddm"

echo "[HyprArc SDDM] Installing theme to $THEME_DST..."
rm -rf "$THEME_DST"
mkdir -p "$THEME_DST"
cp -a "$REPO_DIR/sddm/hyprarc/Main.qml" "$THEME_DST/"
cp -a "$REPO_DIR/sddm/hyprarc/metadata.desktop" "$THEME_DST/"
chmod -R a+rX "$THEME_DST"

echo "[HyprArc SDDM] Creating live sync cache at $CACHE_DIR (owned by $TARGET_USER)..."
mkdir -p "$CACHE_DIR"
cp -f "$REPO_DIR/sddm/hyprarc/theme.conf" "$CACHE_DIR/theme.conf"
chown -R "$TARGET_USER:$TARGET_GROUP" "$CACHE_DIR"
chmod 755 "$CACHE_DIR"
chmod 644 "$CACHE_DIR/theme.conf"

ln -sf "$CACHE_DIR/theme.conf" "$THEME_DST/theme.conf"

mkdir -p /etc/sddm.conf.d
rm -f /etc/sddm.conf.d/10-hyprlock-nord.conf /etc/sddm.conf.d/10-hyprarc.conf
cat > /etc/sddm.conf.d/99-hyprarc.conf <<'EOF'
[Theme]
Current=hyprarc
Font=JetBrainsMono Nerd Font,11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1
EOF

echo ""
echo "[HyprArc SDDM] Done! Now run 'hyprarc-theme moss' (without sudo) to sync colors & wallpaper."
echo "Preview with: sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/hyprarc"
