# HyprArc

A minimalist, multi-theme Hyprland rice with instant, Omarchy-style live theme switching.

> **Status:** Work in Progress (WIP)

## Planned Features
- **Instant Theme Switching:** Switch themes across the entire desktop in one second via Rofi (`Super + Shift + T`) or CLI (`hyprarc-theme <name>`).
- **Multiple Built-in Themes:** Custom dark forest green theme (default), Nord, and Gruvbox — plus effortless extensibility via a single `palette.json` per theme.
- **Custom GtkLayerShell Utilities:**
  - `lock-screen.py` — 144Hz Cairo shutter & light-beam lock/unlock transition wrapper for `hyprlock`
  - `power-menu.py` — Minimalist SVG-icon power menu
  - `bluetooth-indicator.py` — Native BlueZ Waybar tray menu
- **Interactive Installer (`install.sh`):** Automatic backup of existing configs, clean symlink setup, and optional dependency installation.

## Stack
- **Window Manager:** Hyprland (Lua config)
- **Status Bar:** Waybar
- **Launcher:** Rofi
- **Terminal:** Alacritty
- **Notifications & OSD:** SwayNC, SwayOSD
- **Lock, Idle & Wallpaper:** Hyprlock, Hypridle, Hyprpaper
- **System Info:** Fastfetch
