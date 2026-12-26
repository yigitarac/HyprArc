# HyprArc

A minimalist, multi-theme Hyprland rice with instant, Omarchy-style live theme switching.

![HyprArc Moss Theme](assets/screenshots/moss.png)

## Theme Gallery

| Moss (Default) | Everforest |
| :---: | :---: |
| ![Moss](assets/screenshots/moss.png) | ![Everforest](assets/screenshots/everforest.png) |

| Nord | Gruvbox |
| :---: | :---: |
| ![Nord](assets/screenshots/nord.png) | ![Gruvbox](assets/screenshots/gruvbox.png) |

| Catppuccin Mocha | Tokyo Night |
| :---: | :---: |
| ![Catppuccin](assets/screenshots/catppuccin.png) | ![Tokyo Night](assets/screenshots/tokyo-night.png) |

| Rosé Pine | Lichen |
| :---: | :---: |
| ![Rosé Pine](assets/screenshots/rose-pine.png) | ![Lichen](assets/screenshots/lichen.png) |

## Features
- **Instant Live Theme Switching:** Switch themes across the entire desktop in under a second via Rofi (`Super + Shift + T`) or CLI (`hyprarc-theme <name>`).
- **Single-Source Theme Engine:** Each theme is defined by a single `themes/<name>/palette.json`. `scripts/theme-build.py` generates all per-app theme files (`colors.lua`, `colors.css`, `rofi.rasi`, `alacritty.toml`, `hyprlock-colors.conf`), and `~/.config/hyprarc/current` points to the active theme.
- **Built-in Themes (8):**
  - `moss` — Pastel forest green hybrid blending Nord restraint with Gruvbox warmth *(default)*
  - `everforest` — Comfortable, warm forest green palette (Everforest Dark Medium)
  - `lichen` — Calm misty lichen green with cool matte Nordic contrast
  - `nord` — Arctic, north-bluish clean palette
  - `gruvbox` — Warm retro groove dark material palette
  - `catppuccin` — Soothing pastel dark theme (Catppuccin Mocha)
  - `tokyo-night` — Clean dark indigo night palette (Storm)
  - `rose-pine` — Natural pine, faux fur, and cozy plum/rose tones
- **Custom GtkLayerShell & System Utilities:**
  - `lock-screen.py` — 144Hz Cairo shutter & light-beam lock/unlock transition wrapper for `hyprlock`
  - `power-menu.py` — Minimalist SVG-icon power menu styled dynamically from `palette.json`
  - `bluetooth-indicator.py` — Native BlueZ Waybar tray menu
  - `clipboard.sh` — `cliphist` + Rofi clipboard history picker
- **App & Login Sync:** Automatically syncs **Zed**, **Luciole**, **GTK 3/4** (including Helium/Chromium GTK mode), dynamic per-theme SVG folder icons, and an optional **SDDM** login theme (`scripts/install-sddm.sh`).
- **Clean Machine Overrides:** Keep hardware, GPU, monitor, keyboard layout, and personal app bindings in `~/.config/hypr/local.lua` without modifying tracked dotfiles.

## Stack
- **Window Manager:** Hyprland (Lua config)
- **Status Bar:** Waybar
- **Launcher:** Rofi
- **Terminal:** Alacritty
- **Notifications & OSD:** SwayNC, SwayOSD
- **Lock, Idle & Wallpaper:** Hyprlock, Hypridle, `swaybg` (with `swww` / `hyprpaper` fallback)
- **System Info:** Fastfetch

## Dependencies

**Fedora:**
```bash
sudo dnf install -y hyprland waybar rofi-wayland alacritty swaync swayosd hyprlock hypridle swaybg cliphist wl-clipboard playerctl fastfetch libnotify python3-gobject gtk-layer-shell
```

**Arch Linux:**
```bash
sudo pacman -S --needed hyprland waybar rofi-wayland alacritty swaync swayosd hyprlock hypridle swaybg cliphist wl-clipboard playerctl fastfetch libnotify python-gobject gtk-layer-shell
```

## Quick Install
```bash
git clone https://github.com/yigitarac/HyprArc.git
cd HyprArc
./install.sh
```

Non-interactive install with a specific theme:
```bash
./install.sh --theme moss --yes
```

Existing configs are automatically backed up to `~/.config/hyprarc-backup-<timestamp>/`.

### Machine-Specific Overrides
Copy `config/hypr/local.lua.example` to `~/.config/hypr/local.lua` to configure your monitor, NVIDIA environment variables, keyboard layout, or personal keybindings.

## Theme Switching
- **Rofi picker:** Press `Super + Shift + T` (or run `hyprarc-theme`)
- **CLI:**
  ```bash
  hyprarc-theme --list
  hyprarc-theme moss
  hyprarc-theme nord
  hyprarc-theme gruvbox
  ```

## Adding a Custom Theme
1. Create `themes/<your-theme>/palette.json` (copy any existing `palette.json` as a template).
2. Optional: drop `wallpaper.jpg` (or `.png` / `.webp`) in `themes/<your-theme>/`.
3. Run `hyprarc-theme <your-theme>`.

## Wallpapers (Per-Theme Cycling)
Drop any `.jpg`, `.png`, or `.webp` images into `wallpapers/<theme>/` (for example `wallpapers/moss/`, `wallpapers/nord/`, `wallpapers/gruvbox/`):
- Switching themes automatically applies that theme's active wallpaper.
- Press **`Super + Shift + W`** (or run `hyprarc-wallpaper next`) to cycle sequentially through the active theme's wallpapers.
- Press **`Super + Alt + W`** (or run `hyprarc-wallpaper`) to pick a wallpaper via Rofi.

## Keybindings
| Shortcut | Action |
| --- | --- |
| `Super + Shift + T` | Open HyprArc theme switcher (Rofi) |
| `Super + Shift + G` | Open HyprArc live Settings UI (GtkLayerShell) |
| `Super + Shift + W` | Next wallpaper (active theme) |
| `Super + Alt + W` | Pick wallpaper (Rofi) |
| `Alt + Space` | Application launcher (Rofi) |
| `Super + Q` | Open Alacritty terminal |
| `Super + C` | Close active window |
| `Super + L` | Lock screen (shutter animation + Hyprlock) |
| `Ctrl + Alt + Delete` | Power menu |
| `Super + N` | Toggle SwayNC notification center |
| `Super + V` | Clipboard history |
| `Print` / `Alt + Print` / `Super + Shift + S` | Screenshot (output / window / region) |
| `Super + 1..5` | Switch workspace |
| `Super + Shift + 1..5` | Move window to workspace |
