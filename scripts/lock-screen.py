#!/usr/bin/env python3
"""
HyprArc — 144Hz GtkLayerShell + Cairo shutter/light-beam lock transition for hyprlock.
Reads curtain, glow, and core colors dynamically from ~/.config/hyprarc/current/palette.json.
"""

import fcntl
import json
import math
import os
import signal
import subprocess
import sys
from pathlib import Path
from typing import Tuple

import cairo
import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GtkLayerShell", "0.1")

from gi.repository import Gdk, GLib, Gtk, GtkLayerShell  # noqa: E402

LOCK_FILE = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "lock-screen.lock")
VENDOR_LIB = "/usr/libexec/hyprland/vendor/lib64"
HYPRLOCK_CMD = (
    ["/usr/bin/env", f"LD_LIBRARY_PATH={VENDOR_LIB}", "hyprlock"]
    if os.path.isdir(VENDOR_LIB)
    else ["hyprlock"]
)

DEFAULT_COLORS = {
    "bg_dark": "#202724",
    "accent": "#9cc5a1",
    "fg1": "#f2f4ec",
}


def hex_to_rgb_float(hex_color: str) -> Tuple[float, float, float]:
    h = hex_color.strip().lstrip("#")
    return int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0


def load_beam_colors() -> Tuple[Tuple[float, float, float], Tuple[float, float, float], Tuple[float, float, float]]:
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
    return (
        hex_to_rgb_float(colors["bg_dark"]),
        hex_to_rgb_float(colors["accent"]),
        hex_to_rgb_float(colors["fg1"]),
    )


CURTAIN_RGB, GLOW_RGB, CORE_RGB = load_beam_colors()


def ease_in_out_cubic(x: float) -> float:
    x = max(0.0, min(1.0, x))
    if x < 0.5:
        return 4.0 * x * x * x
    return 1.0 - math.pow(-2.0 * x + 2.0, 3.0) / 2.0


def ease_out_cubic(x: float) -> float:
    x = max(0.0, min(1.0, x))
    return 1.0 - math.pow(1.0 - x, 3.0)


def draw_horizontal_beam(
    ctx: cairo.Context,
    y: float,
    x_center: float,
    half_w: float,
    intensity: float,
    glow_radius: float = 18.0,
) -> None:
    if intensity <= 0.005 or half_w <= 1.0:
        return

    x0 = x_center - half_w
    w = half_w * 2.0

    grad = cairo.LinearGradient(0, y - glow_radius, 0, y + glow_radius)
    grad.add_color_stop_rgba(0.0, *GLOW_RGB, 0.0)
    grad.add_color_stop_rgba(0.38, *GLOW_RGB, 0.30 * intensity)
    grad.add_color_stop_rgba(0.50, *CORE_RGB, 0.92 * intensity)
    grad.add_color_stop_rgba(0.62, *GLOW_RGB, 0.30 * intensity)
    grad.add_color_stop_rgba(1.0, *GLOW_RGB, 0.0)

    ctx.set_source(grad)
    ctx.rectangle(x0, y - glow_radius, w, glow_radius * 2.0)
    ctx.fill()

    hgrad = cairo.LinearGradient(x0, y, x0 + w, y)
    hgrad.add_color_stop_rgba(0.0, *GLOW_RGB, 0.0)
    hgrad.add_color_stop_rgba(0.08, *CORE_RGB, 0.95 * intensity)
    hgrad.add_color_stop_rgba(0.92, *CORE_RGB, 0.95 * intensity)
    hgrad.add_color_stop_rgba(1.0, *GLOW_RGB, 0.0)
    ctx.set_source(hgrad)
    ctx.rectangle(x0, y - 1.25, w, 2.5)
    ctx.fill()


class ShutterWindow(Gtk.Window):
    def __init__(
        self,
        initial_phase: str = "close",
        close_ms: int = 340,
        open_ms: int = 320,
        preview_only: bool = False,
    ) -> None:
        super().__init__(type=Gtk.WindowType.TOPLEVEL)
        self._phase = initial_phase
        self._close_us = close_ms * 1000.0
        self._open_us = open_ms * 1000.0
        self._preview_only = preview_only

        self._start_us = None
        self._progress = 0.0
        self._hyprlock_spawned = False
        self._hyprlock_exited = False
        self._tick_id = None

        self.set_decorated(False)
        self.set_app_paintable(True)
        visual = self.get_screen().get_rgba_visual()
        if visual is not None:
            self.set_visual(visual)

        GtkLayerShell.init_for_window(self)
        GtkLayerShell.set_layer(self, GtkLayerShell.Layer.OVERLAY)
        GtkLayerShell.set_namespace(self, "lock-shutter")
        GtkLayerShell.set_keyboard_mode(self, GtkLayerShell.KeyboardMode.NONE)
        GtkLayerShell.set_exclusive_zone(self, -1)
        for edge in (
            GtkLayerShell.Edge.TOP,
            GtkLayerShell.Edge.BOTTOM,
            GtkLayerShell.Edge.LEFT,
            GtkLayerShell.Edge.RIGHT,
        ):
            GtkLayerShell.set_anchor(self, edge, True)

        self.area = Gtk.DrawingArea()
        self.area.set_app_paintable(True)
        self.area.connect("draw", self._on_draw)
        self.add(self.area)

        self.connect("destroy", lambda *_: Gtk.main_quit())
        self._start_ticking()

    def _start_ticking(self) -> None:
        if self._tick_id is None:
            self._tick_id = self.area.add_tick_callback(self._on_tick)

    def _spawn_hyprlock(self) -> None:
        if self._hyprlock_spawned or self._preview_only:
            return
        self._hyprlock_spawned = True
        try:
            pid, _stdin, _stdout, _stderr = GLib.spawn_async(
                HYPRLOCK_CMD,
                flags=GLib.SpawnFlags.DO_NOT_REAP_CHILD | GLib.SpawnFlags.SEARCH_PATH,
                standard_output=False,
                standard_error=False,
            )
            GLib.child_watch_add(GLib.PRIORITY_HIGH, pid, self._on_hyprlock_exit)
        except GLib.Error:
            self._hyprlock_exited = True
            self._begin_open()

    def _on_hyprlock_exit(self, pid: int, _status: int) -> None:
        GLib.spawn_close_pid(pid)
        self._hyprlock_exited = True
        if self._phase == "holding":
            self._begin_open()

    def _begin_open(self) -> None:
        self._phase = "open"
        self._start_us = None
        self._progress = 0.0
        self.area.queue_draw()
        self._start_ticking()

    def _on_tick(self, _widget, frame_clock) -> bool:
        now = frame_clock.get_frame_time()
        if self._start_us is None:
            self._start_us = now

        duration_us = self._close_us if self._phase == "close" else self._open_us
        t = (now - self._start_us) / duration_us
        self._progress = min(1.0, max(0.0, t))
        self.area.queue_draw()

        if self._phase == "close":
            if not self._hyprlock_spawned and self._progress >= 0.72:
                self._spawn_hyprlock()

            if t >= 1.0:
                self._tick_id = None
                if self._preview_only:
                    self._finish()
                elif self._hyprlock_exited:
                    self._begin_open()
                else:
                    self._phase = "holding"
                    self.area.queue_draw()
                return False
            return True

        if self._phase == "open":
            if t >= 1.0:
                self._tick_id = None
                self._finish()
                return False
            return True

        self._tick_id = None
        return False

    def _finish(self) -> bool:
        self.hide()
        self.destroy()
        return False

    def _on_draw(self, widget: Gtk.DrawingArea, ctx: cairo.Context) -> bool:
        w = widget.get_allocated_width()
        h = widget.get_allocated_height()
        half_h = h / 2.0
        half_w = w / 2.0

        ctx.set_operator(cairo.OPERATOR_SOURCE)
        ctx.set_source_rgba(0, 0, 0, 0)
        ctx.paint()
        ctx.set_operator(cairo.OPERATOR_OVER)

        if self._phase == "holding":
            ctx.set_source_rgb(*CURTAIN_RGB)
            ctx.rectangle(0, 0, w, h)
            ctx.fill()
            return False

        t = self._progress

        if self._phase == "close":
            split = 0.72
            if t < split:
                p = ease_in_out_cubic(t / split)
                curtain = half_h * p
                alpha = min(1.0, 0.85 + 0.15 * p)

                ctx.set_source_rgba(*CURTAIN_RGB, alpha)
                ctx.rectangle(0, 0, w, curtain)
                ctx.rectangle(0, h - curtain, w, curtain)
                ctx.fill()

                beam_intensity = 0.35 + 0.65 * p
                draw_horizontal_beam(ctx, curtain, half_w, half_w, beam_intensity, 16.0)
                draw_horizontal_beam(ctx, h - curtain, half_w, half_w, beam_intensity, 16.0)
            else:
                p2 = ease_out_cubic((t - split) / (1.0 - split))
                ctx.set_source_rgb(*CURTAIN_RGB)
                ctx.rectangle(0, 0, w, h)
                ctx.fill()

                slit_half_w = half_w * (1.0 - p2)
                intensity = (1.0 - p2) * 1.15
                draw_horizontal_beam(
                    ctx,
                    half_h,
                    half_w,
                    slit_half_w,
                    min(1.0, intensity),
                    24.0 * (1.0 - 0.5 * p2),
                )
        else:
            split = 0.24
            if t < split:
                p1 = ease_out_cubic(t / split)
                ctx.set_source_rgb(*CURTAIN_RGB)
                ctx.rectangle(0, 0, w, h)
                ctx.fill()

                slit_half_w = half_w * p1
                draw_horizontal_beam(ctx, half_h, half_w, slit_half_w, 0.4 + 0.6 * p1, 22.0)
            else:
                p2 = ease_out_cubic((t - split) / (1.0 - split))
                curtain = half_h * (1.0 - p2)

                ctx.set_source_rgba(*CURTAIN_RGB, 1.0 - 0.12 * p2)
                ctx.rectangle(0, 0, w, curtain)
                ctx.rectangle(0, h - curtain, w, curtain)
                ctx.fill()

                beam_intensity = 1.0 - p2
                draw_horizontal_beam(ctx, curtain, half_w, half_w, beam_intensity, 18.0)
                draw_horizontal_beam(ctx, h - curtain, half_w, half_w, beam_intensity, 18.0)

        return False


def acquire_lock():
    f = open(LOCK_FILE, "w", encoding="utf-8")
    try:
        fcntl.flock(f.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit(0)
    return f


def main() -> None:
    if len(sys.argv) > 1 and sys.argv[1] in ("--preview-close", "--preview-open", "--preview"):
        arg = sys.argv[1]
        if arg in ("--preview-close", "--preview"):
            win = ShutterWindow("close", preview_only=True)
            win.show_all()
            Gtk.main()
        if arg in ("--preview-open", "--preview"):
            win = ShutterWindow("open", preview_only=True)
            win.show_all()
            Gtk.main()
        return

    _lock = acquire_lock()

    if (
        subprocess.run(
            ["pidof", "hyprlock"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        ).returncode
        == 0
    ):
        return

    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, Gtk.main_quit)
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, Gtk.main_quit)

    win = ShutterWindow("close", close_ms=340, open_ms=320, preview_only=False)
    win.show_all()
    Gtk.main()


if __name__ == "__main__":
    main()
