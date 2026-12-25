#!/usr/bin/env python3
"""HyprArc — Minimal GtkLayerShell power menu with dynamic theme colors."""

import json
import os
import signal
import subprocess
from pathlib import Path

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GdkPixbuf", "2.0")
gi.require_version("GtkLayerShell", "0.1")

from gi.repository import Gdk, GdkPixbuf, GLib, Gtk, GtkLayerShell  # noqa: E402

PID_FILE = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "power-menu.pid")
ICON_SIZE = 28

DEFAULT_COLORS = {
    "bg0": "#2b3330",
    "bg1": "#36403c",
    "bg_dark": "#202724",
    "border": "#4b5953",
    "fg0": "#e3e5dc",
    "accent": "#9cc5a1",
}


def load_colors() -> dict[str, str]:
    xdg = os.environ.get("XDG_CONFIG_HOME")
    base = Path(xdg).expanduser() if xdg else Path.home() / ".config"
    palette_path = base / "hyprarc" / "current" / "palette.json"
    colors = dict(DEFAULT_COLORS)
    try:
        if palette_path.is_file():
            data = json.loads(palette_path.read_text(encoding="utf-8"))
            colors.update(data.get("colors", {}))
    except (OSError, json.JSONDecodeError):
        pass
    return colors


def hex_to_rgba(hex_color: str, alpha: float) -> str:
    h = hex_color.strip().lstrip("#")
    r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
    return f"rgba({r}, {g}, {b}, {alpha:.2f})"


def build_css(c: dict[str, str]) -> str:
    backdrop = hex_to_rgba(c["bg_dark"], 0.42)
    return f"""
window {{
    background-color: {backdrop};
}}

.power-box {{
    background-color: {c["bg0"]};
    border: 2px solid {c["border"]};
    border-radius: 12px;
    padding: 14px;
}}

button.power-btn {{
    background-color: {c["bg1"]};
    background-image: none;
    border: none;
    border-radius: 8px;
    min-width: 108px;
    min-height: 102px;
    padding: 14px 12px;
    box-shadow: none;
    outline: none;
    transition: background-color 110ms ease;
}}

button.power-btn:hover,
button.power-btn:focus {{
    background-color: {c["accent"]};
    outline: none;
}}

.btn-label {{
    font-family: "JetBrainsMono Nerd Font", sans-serif;
    font-size: 12px;
    font-weight: 600;
    color: {c["fg0"]};
    margin-top: 8px;
}}

button.power-btn:hover .btn-label,
button.power-btn:focus .btn-label {{
    color: {c["bg0"]};
}}
"""


LOCK_SCRIPT = str(Path.home() / ".config" / "hypr" / "scripts" / "lock-screen.py")

ACTIONS = [
    {
        "svg": (
            '<rect x="4" y="11" width="16" height="10" rx="2" ry="2"/>'
            '<path d="M8 11V7a4 4 0 0 1 8 0v4"/>'
        ),
        "label": "Lock",
        "key": Gdk.KEY_l,
        "cmd": ["python3", LOCK_SCRIPT],
    },
    {
        "svg": '<path d="M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z"/>',
        "label": "Suspend",
        "key": Gdk.KEY_s,
        "cmd": ["systemctl", "suspend"],
    },
    {
        "svg": (
            '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/>'
            '<polyline points="16 17 21 12 16 7"/>'
            '<line x1="21" y1="12" x2="9" y2="12"/>'
        ),
        "label": "Logout",
        "key": Gdk.KEY_e,
        "cmd": ["hyprctl", "eval", "hl.dispatch(hl.dsp.exit())"],
    },
    {
        "svg": (
            '<path d="M21 12a9 9 0 1 1-2.64-6.36L21 8"/>'
            '<polyline points="21 3 21 8 16 8"/>'
        ),
        "label": "Reboot",
        "key": Gdk.KEY_r,
        "cmd": ["systemctl", "reboot"],
    },
    {
        "svg": (
            '<path d="M12 3v8"/>'
            '<path d="M18.36 6.64a9 9 0 1 1-12.72 0"/>'
        ),
        "label": "Shutdown",
        "key": Gdk.KEY_p,
        "cmd": ["systemctl", "poweroff"],
    },
]


def render_svg_pixbuf(inner_svg: str, color: str, size: int = ICON_SIZE) -> GdkPixbuf.Pixbuf:
    svg_data = (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" '
        f'viewBox="0 0 24 24" fill="none" stroke="{color}" stroke-width="1.9" '
        f'stroke-linecap="round" stroke-linejoin="round">{inner_svg}</svg>'
    ).encode("utf-8")
    loader = GdkPixbuf.PixbufLoader.new_with_type("svg")
    loader.write(svg_data)
    loader.close()
    return loader.get_pixbuf()


def toggle_existing() -> bool:
    if not os.path.exists(PID_FILE):
        return False
    try:
        with open(PID_FILE, "r", encoding="utf-8") as f:
            old_pid = int(f.read().strip())
        os.kill(old_pid, signal.SIGTERM)
        return True
    except (ValueError, ProcessLookupError, PermissionError, OSError):
        return False


def write_pid() -> None:
    try:
        with open(PID_FILE, "w", encoding="utf-8") as f:
            f.write(str(os.getpid()))
    except OSError:
        pass


def remove_pid() -> None:
    try:
        if os.path.exists(PID_FILE):
            with open(PID_FILE, "r", encoding="utf-8") as f:
                if f.read().strip() == str(os.getpid()):
                    os.remove(PID_FILE)
    except OSError:
        pass


class PowerMenuWindow(Gtk.Window):
    def __init__(self, colors: dict[str, str]) -> None:
        super().__init__(type=Gtk.WindowType.TOPLEVEL)
        self.pending_cmd = None
        self.buttons = []

        self.set_decorated(False)
        self.set_app_paintable(True)
        visual = self.get_screen().get_rgba_visual()
        if visual is not None:
            self.set_visual(visual)

        GtkLayerShell.init_for_window(self)
        GtkLayerShell.set_layer(self, GtkLayerShell.Layer.OVERLAY)
        GtkLayerShell.set_namespace(self, "power-menu")
        GtkLayerShell.set_keyboard_mode(self, GtkLayerShell.KeyboardMode.EXCLUSIVE)
        GtkLayerShell.set_exclusive_zone(self, -1)
        for edge in (
            GtkLayerShell.Edge.TOP,
            GtkLayerShell.Edge.BOTTOM,
            GtkLayerShell.Edge.LEFT,
            GtkLayerShell.Edge.RIGHT,
        ):
            GtkLayerShell.set_anchor(self, edge, True)

        provider = Gtk.CssProvider()
        provider.load_from_data(build_css(colors).encode("utf-8"))
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(),
            provider,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
        )

        backdrop = Gtk.EventBox()
        backdrop.set_visible_window(False)
        backdrop.connect("button-press-event", self._on_backdrop_click)
        self.add(backdrop)

        center = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        center.set_halign(Gtk.Align.CENTER)
        center.set_valign(Gtk.Align.CENTER)
        backdrop.add(center)

        box_event = Gtk.EventBox()
        box_event.set_visible_window(False)
        box_event.connect("button-press-event", lambda *_: True)
        center.add(box_event)

        row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        row.set_homogeneous(True)
        row.get_style_context().add_class("power-box")
        box_event.add(row)

        icon_normal = colors["fg0"]
        icon_active = colors["bg0"]

        for action in ACTIONS:
            btn = Gtk.Button()
            btn.set_relief(Gtk.ReliefStyle.NONE)
            btn.get_style_context().add_class("power-btn")

            pb_normal = render_svg_pixbuf(action["svg"], icon_normal)
            pb_active = render_svg_pixbuf(action["svg"], icon_active)

            vbox = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
            vbox.set_valign(Gtk.Align.CENTER)
            vbox.set_halign(Gtk.Align.CENTER)

            img = Gtk.Image.new_from_pixbuf(pb_normal)
            img.set_halign(Gtk.Align.CENTER)
            img.set_valign(Gtk.Align.CENTER)
            vbox.pack_start(img, False, False, 0)

            text_lbl = Gtk.Label(label=action["label"])
            text_lbl.set_halign(Gtk.Align.CENTER)
            text_lbl.get_style_context().add_class("btn-label")
            vbox.pack_start(text_lbl, False, False, 0)

            btn.add(vbox)
            btn.connect(
                "state-flags-changed",
                self._on_btn_state_changed,
                img,
                pb_normal,
                pb_active,
            )
            btn.connect("clicked", self._on_action, action["cmd"])
            row.pack_start(btn, True, True, 0)
            self.buttons.append(btn)

        self.connect("key-press-event", self._on_key_press)
        self.connect("destroy", lambda *_: Gtk.main_quit())

    def _on_btn_state_changed(
        self, widget: Gtk.Button, _prev_flags, img: Gtk.Image, pb_normal, pb_active
    ) -> None:
        flags = widget.get_state_flags()
        is_active = bool(flags & (Gtk.StateFlags.PRELIGHT | Gtk.StateFlags.FOCUSED))
        img.set_from_pixbuf(pb_active if is_active else pb_normal)

    def _on_backdrop_click(self, _widget, _event) -> bool:
        self.close()
        return True

    def _on_key_press(self, _widget, event) -> bool:
        keyval = Gdk.keyval_to_lower(event.keyval)
        if keyval == Gdk.KEY_Escape:
            self.close()
            return True

        if self.buttons and event.keyval in (
            Gdk.KEY_Right,
            Gdk.KEY_Tab,
            Gdk.KEY_Left,
            Gdk.KEY_ISO_Left_Tab,
        ):
            focused = self.get_focus()
            try:
                idx = self.buttons.index(focused)
            except ValueError:
                idx = 0
            step = 1 if event.keyval in (Gdk.KEY_Right, Gdk.KEY_Tab) else -1
            self.buttons[(idx + step) % len(self.buttons)].grab_focus()
            return True

        for action in ACTIONS:
            if keyval == action["key"]:
                self._trigger(action["cmd"])
                return True
        return False

    def _on_action(self, _widget, cmd) -> None:
        self._trigger(cmd)

    def _trigger(self, cmd) -> None:
        self.pending_cmd = cmd
        self.hide()
        GLib.idle_add(Gtk.main_quit)


def main() -> None:
    if toggle_existing():
        return

    write_pid()
    signal.signal(signal.SIGINT, lambda *_: Gtk.main_quit())
    signal.signal(signal.SIGTERM, lambda *_: Gtk.main_quit())

    colors = load_colors()
    win = PowerMenuWindow(colors)
    win.show_all()
    if win.buttons:
        win.buttons[0].grab_focus()

    try:
        Gtk.main()
    finally:
        remove_pid()

    if win.pending_cmd:
        subprocess.Popen(
            win.pending_cmd,
            start_new_session=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )


if __name__ == "__main__":
    main()
