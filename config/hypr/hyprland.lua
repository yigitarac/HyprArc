----------------------------------------------------------------------------------------
-- HyprArc — Hyprland Lua Configuration
-- Machine-specific overrides (monitor, GPU, keyboard, personal apps) go in local.lua
----------------------------------------------------------------------------------------
local home = os.getenv("HOME") or ""

-- Load active HyprArc theme colors (fallback to Moss if not yet built)
local ok, theme = pcall(dofile, home .. "/.config/hyprarc/current/colors.lua")
if not ok or type(theme) ~= "table" then
    theme = {
        active_border   = { "rgba(9cc5a1ff)", "rgba(83b0a8ff)" },
        inactive_border = "rgba(4b5953aa)",
    }
end

----------------------------------------------------------------------------------------
-- MONITOR & ENVIRONMENT DEFAULTS (override in ~/.config/hypr/local.lua)
----------------------------------------------------------------------------------------
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = 1,
})

hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")

----------------------------------------------------------------------------------------
-- INPUT, GENERAL, DECORATION & MISC
----------------------------------------------------------------------------------------
hl.config({
    input = {
        kb_layout    = "us",
        follow_mouse = 1,
        sensitivity  = 0,

        touchpad = {
            natural_scroll = true,
        },
    },

    general = {
        gaps_in     = 9,
        gaps_out    = 6,
        border_size = 2,
        col = {
            active_border   = { colors = theme.active_border, angle = 45 },
            inactive_border = theme.inactive_border,
        },
    },

    decoration = {
        rounding         = 4,
        active_opacity   = 1.0,
        inactive_opacity = 1.0,

        blur = {
            enabled           = true,
            size              = 8,
            passes            = 3,
            new_optimizations = true,
            vibrancy          = 0.16,
        },
    },

    animations = {
        enabled = true,
    },

    misc = {
        force_default_wallpaper    = 0,
        disable_hyprland_logo      = true,
        allow_session_lock_restore = true,
    },
})

----------------------------------------------------------------------------------------
-- ANIMATIONS (144Hz, crisp, no overshoot) & LAYER RULES
----------------------------------------------------------------------------------------
hl.curve("crispOut",   { type = "bezier", points = { {0.16, 1.0}, {0.30, 1.0} } })
hl.curve("snappy",     { type = "bezier", points = { {0.05, 0.9}, {0.10, 1.0} } })
hl.curve("fastLinear", { type = "bezier", points = { {0.40, 0.0}, {0.20, 1.0} } })

hl.animation({ leaf = "global",        enabled = true, speed = 2.0, bezier = "crispOut" })
hl.animation({ leaf = "border",        enabled = true, speed = 3.0, bezier = "crispOut" })
hl.animation({ leaf = "windows",       enabled = true, speed = 2.0, bezier = "crispOut" })
hl.animation({ leaf = "windowsIn",     enabled = true, speed = 1.8, bezier = "crispOut",   style = "popin 88%" })
hl.animation({ leaf = "windowsOut",    enabled = true, speed = 1.4, bezier = "fastLinear", style = "popin 88%" })
hl.animation({ leaf = "fadeIn",        enabled = true, speed = 1.5, bezier = "crispOut" })
hl.animation({ leaf = "fadeOut",       enabled = true, speed = 1.2, bezier = "fastLinear" })
hl.animation({ leaf = "workspaces",    enabled = true, speed = 2.0, bezier = "snappy",     style = "slide" })
hl.animation({ leaf = "layers",        enabled = true, speed = 1.8, bezier = "crispOut",   style = "slide" })
hl.animation({ leaf = "layersIn",      enabled = true, speed = 1.8, bezier = "crispOut",   style = "fade" })
hl.animation({ leaf = "layersOut",     enabled = true, speed = 3.0, bezier = "crispOut",   style = "fade" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true, speed = 1.6, bezier = "crispOut" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 2.2, bezier = "crispOut" })

hl.layer_rule({ name = "lock-shutter-noanim", match = { namespace = "^lock-shutter$" },               no_anim = true })
hl.layer_rule({ name = "waybar-blur",         match = { namespace = "^waybar$" },                     blur = true, ignore_alpha = 0.2 })
hl.layer_rule({ name = "rofi-fx",             match = { namespace = "^rofi$" },                       animation = "popin 90%" })
hl.layer_rule({ name = "swaync-cc-fx",        match = { namespace = "^swaync-control-center$" },      blur = true, ignore_alpha = 0.5, animation = "slide right" })
hl.layer_rule({ name = "swaync-notif-fx",     match = { namespace = "^swaync-notification-window$" }, animation = "slide right" })
hl.layer_rule({ name = "power-menu-fx",       match = { namespace = "^power-menu$" },                 blur = true, animation = "fade" })
hl.layer_rule({ name = "swayosd-fx",          match = { namespace = "^swayosd$" },                    blur = true, ignore_alpha = 0.2, animation = "popin 90%" })

----------------------------------------------------------------------------------------
-- WINDOW RULES (Floating dialogs & system utilities)
----------------------------------------------------------------------------------------
hl.window_rule({
    name   = "float-system-utils",
    match  = { class = "^(org\\.pulseaudio\\.pavucontrol|pavucontrol|nm-connection-editor|blueman-manager|nwg-look|qt6ct|org\\.kde\\.polkit-kde-authentication-agent-1|xdg-desktop-portal-gtk|org\\.freedesktop\\.impl\\.portal\\.desktop\\.kde)$" },
    float  = true,
    center = true,
})

hl.window_rule({
    name   = "float-file-dialogs",
    match  = { title = "^(Open File|Save File|Select File|Choose Files).*$" },
    float  = true,
    center = true,
})

hl.window_rule({
    name  = "pip-floating",
    match = { title = "^Picture-in-Picture$" },
    float = true,
    pin   = true,
})

----------------------------------------------------------------------------------------
-- AUTOSTART
----------------------------------------------------------------------------------------
hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP QT_QPA_PLATFORM")
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP QT_QPA_PLATFORM")
    hl.exec_cmd("waybar")
    hl.exec_cmd("swaync")
    hl.exec_cmd("nm-applet --indicator")
    hl.exec_cmd("swayosd-server")
    hl.exec_cmd("command -v cliphist >/dev/null && wl-paste --type text --watch cliphist store")
    hl.exec_cmd("command -v cliphist >/dev/null && wl-paste --type image --watch cliphist store")
    hl.exec_cmd("if [ -x \"$HOME/.config/hypr/scripts/hyprarc-wallpaper\" ] && [ -e \"$HOME/.config/hyprarc/current-wallpaper\" ]; then swaybg -i \"$HOME/.config/hyprarc/current-wallpaper\" -m fill; elif [ -x \"$HOME/.config/hypr/scripts/hyprarc-wallpaper\" ]; then \"$HOME/.config/hypr/scripts/hyprarc-wallpaper\" apply --quiet; elif [ -f \"$HOME/.config/hypr/wallpaper.jpg\" ]; then swaybg -i \"$HOME/.config/hypr/wallpaper.jpg\" -m fill; fi")
    hl.exec_cmd("if [ -x \"$HOME/.config/hypr/scripts/hyprarc-wallpaper\" ]; then \"$HOME/.config/hypr/scripts/hyprarc-wallpaper\" daemon; fi")
end)

----------------------------------------------------------------------------------------
-- KEYBINDINGS
----------------------------------------------------------------------------------------
local mainMod = "SUPER"

hl.bind(mainMod .. " + L",         hl.dsp.exec_cmd("python3 \"$HOME/.config/hypr/scripts/lock-screen.py\""))
hl.bind(mainMod .. " + Q",         hl.dsp.exec_cmd("alacritty"))
hl.bind(mainMod .. " + C",         hl.dsp.window.close())
hl.bind(mainMod .. " + M",         hl.dsp.exit())
hl.bind("ALT + SPACE",             hl.dsp.exec_cmd("pkill -x rofi || rofi -show drun"))
hl.bind(mainMod .. " + SHIFT + T", hl.dsp.exec_cmd("\"$HOME/.config/hypr/scripts/hyprarc-theme\""))
hl.bind(mainMod .. " + SHIFT + G", hl.dsp.exec_cmd("python3 \"$HOME/.config/hypr/scripts/hyprarc-settings.py\""))
hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("\"$HOME/.config/hypr/scripts/hyprarc-wallpaper\" next"))
hl.bind(mainMod .. " + ALT + W",   hl.dsp.exec_cmd("\"$HOME/.config/hypr/scripts/hyprarc-wallpaper\" pick"))
hl.bind(mainMod .. " + V",         hl.dsp.exec_cmd("\"$HOME/.config/hypr/scripts/clipboard.sh\""))
hl.bind(mainMod .. " + N",         hl.dsp.exec_cmd("swaync-client -t -sw"))
hl.bind("CTRL + ALT + Delete",     hl.dsp.exec_cmd("python3 \"$HOME/.config/hypr/scripts/power-menu.py\""))
hl.bind("PRINT",                   hl.dsp.exec_cmd("hyprshot -m output"))
hl.bind("ALT + PRINT",             hl.dsp.exec_cmd("hyprshot -m window"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("hyprshot -m region"))

-- Focus navigation
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }))

-- Workspaces 1..5
for i = 1, 5 do
    hl.bind(mainMod .. " + " .. i, hl.dsp.focus({ workspace = i }))
end

-- Move active window to workspace 1..5
for i = 1, 5 do
    hl.bind(mainMod .. " + SHIFT + " .. i, hl.dsp.window.move({ workspace = i }))
end

-- Mouse drag / resize
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Volume, brightness & media keys
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("swayosd-client --output-volume raise"),       { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("swayosd-client --output-volume lower"),       { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("swayosd-client --output-volume mute-toggle"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("swayosd-client --brightness raise"),          { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("swayosd-client --brightness lower"),          { locked = true, repeating = true })

hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"),       { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"),   { locked = true })

----------------------------------------------------------------------------------------
-- SETTINGS UI & LOCAL OVERRIDES (gitignored, optional)
----------------------------------------------------------------------------------------
pcall(dofile, home .. "/.config/hyprarc/overrides.lua")
pcall(dofile, home .. "/.config/hypr/local.lua")
