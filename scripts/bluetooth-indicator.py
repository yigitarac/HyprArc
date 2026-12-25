#!/usr/bin/env python3
"""
Waybar için nm-applet benzeri native Bluetooth tray menüsü (AyatanaAppIndicator3 + BlueZ D-Bus).
"""

import fcntl
import os
import re
import signal
import subprocess
import sys

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("AyatanaAppIndicator3", "0.1")

from gi.repository import AyatanaAppIndicator3 as AppIndicator  # noqa: E402
from gi.repository import Gio, GLib, Gtk  # noqa: E402

BLUEZ_SERVICE = "org.bluez"
ADAPTER_IFACE = "org.bluez.Adapter1"
DEVICE_IFACE = "org.bluez.Device1"
BATTERY_IFACE = "org.bluez.Battery1"
OBJ_MGR_IFACE = "org.freedesktop.DBus.ObjectManager"
PROPS_IFACE = "org.freedesktop.DBus.Properties"

AGENT_PATH = "/org/hyprland/BluetoothIndicatorAgent"
AGENT_XML = """
<node>
  <interface name="org.bluez.Agent1">
    <method name="Release"/>
    <method name="RequestPinCode">
      <arg type="o" name="device" direction="in"/>
      <arg type="s" name="pincode" direction="out"/>
    </method>
    <method name="DisplayPinCode">
      <arg type="o" name="device" direction="in"/>
      <arg type="s" name="pincode" direction="in"/>
    </method>
    <method name="RequestPasskey">
      <arg type="o" name="device" direction="in"/>
      <arg type="u" name="passkey" direction="out"/>
    </method>
    <method name="DisplayPasskey">
      <arg type="o" name="device" direction="in"/>
      <arg type="u" name="passkey" direction="in"/>
      <arg type="q" name="entered" direction="in"/>
    </method>
    <method name="RequestConfirmation">
      <arg type="o" name="device" direction="in"/>
      <arg type="u" name="passkey" direction="in"/>
    </method>
    <method name="RequestAuthorization">
      <arg type="o" name="device" direction="in"/>
    </method>
    <method name="AuthorizeService">
      <arg type="o" name="device" direction="in"/>
      <arg type="s" name="uuid" direction="in"/>
    </method>
    <method name="Cancel"/>
  </interface>
</node>
"""

MAC_RE = re.compile(r"^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$")


def notify(title: str, body: str, icon: str = "network-bluetooth") -> None:
    try:
        subprocess.Popen(
            ["notify-send", "-a", "Bluetooth", "-i", icon, title, body],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        pass


def device_glyph(icon_name: str) -> str:
    mapping = {
        "audio-headset": "󰋎",
        "audio-headphones": "󰋋",
        "audio-card": "󰓃",
        "audio-speakers": "󰓃",
        "input-keyboard": "󰌌",
        "input-mouse": "󰍽",
        "input-gaming": "󰊗",
        "phone": "󰏲",
        "computer": "󰌢",
    }
    return mapping.get(icon_name, "󰂯")


class BluetoothIndicator:
    def __init__(self) -> None:
        self.bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
        self.adapter_path = None
        self.adapter_props = {}
        self.devices = {}
        self.batteries = {}
        self.busy_paths = set()
        self._rebuild_source_id = None
        self._scan_stop_source_id = None
        self._building = False

        self.indicator = AppIndicator.Indicator.new(
            "z-bluetooth-indicator",
            "network-bluetooth",
            AppIndicator.IndicatorCategory.SYSTEM_SERVICES,
        )
        self.indicator.set_status(AppIndicator.IndicatorStatus.ACTIVE)
        self.indicator.set_title("Bluetooth")

        self._register_agent()
        self._subscribe_signals()
        self._refresh_state()
        self._rebuild_menu()

    def _register_agent(self) -> None:
        try:
            node_info = Gio.DBusNodeInfo.new_for_xml(AGENT_XML)
            self.bus.register_object(
                AGENT_PATH,
                node_info.interfaces[0],
                self._on_agent_call,
                None,
                None,
            )
            self.bus.call_sync(
                BLUEZ_SERVICE,
                "/org/bluez",
                "org.bluez.AgentManager1",
                "RegisterAgent",
                GLib.Variant("(os)", (AGENT_PATH, "NoInputNoOutput")),
                None,
                Gio.DBusCallFlags.NONE,
                3000,
                None,
            )
            self.bus.call_sync(
                BLUEZ_SERVICE,
                "/org/bluez",
                "org.bluez.AgentManager1",
                "RequestDefaultAgent",
                GLib.Variant("(o)", (AGENT_PATH,)),
                None,
                Gio.DBusCallFlags.NONE,
                3000,
                None,
            )
        except Exception:
            pass

    def _on_agent_call(
        self, _conn, _sender, _obj_path, _iface, method_name, parameters, invocation
    ) -> None:
        if method_name in (
            "Release",
            "Cancel",
            "DisplayPinCode",
            "DisplayPasskey",
            "RequestConfirmation",
            "RequestAuthorization",
            "AuthorizeService",
        ):
            invocation.return_value(None)
        elif method_name == "RequestPinCode":
            invocation.return_value(GLib.Variant("(s)", ("0000",)))
        elif method_name == "RequestPasskey":
            invocation.return_value(GLib.Variant("(u)", (0,)))
        else:
            invocation.return_dbus_error(
                "org.bluez.Error.Rejected", f"Unsupported method {method_name}"
            )

    def _subscribe_signals(self) -> None:
        self.bus.signal_subscribe(
            BLUEZ_SERVICE,
            OBJ_MGR_IFACE,
            "InterfacesAdded",
            None,
            None,
            Gio.DBusSignalFlags.NONE,
            self._on_dbus_event,
            None,
        )
        self.bus.signal_subscribe(
            BLUEZ_SERVICE,
            OBJ_MGR_IFACE,
            "InterfacesRemoved",
            None,
            None,
            Gio.DBusSignalFlags.NONE,
            self._on_dbus_event,
            None,
        )
        self.bus.signal_subscribe(
            BLUEZ_SERVICE,
            PROPS_IFACE,
            "PropertiesChanged",
            None,
            None,
            Gio.DBusSignalFlags.NONE,
            self._on_dbus_event,
            None,
        )

    def _on_dbus_event(self, *_args) -> None:
        if self._rebuild_source_id is not None:
            return
        self._rebuild_source_id = GLib.timeout_add(180, self._debounced_refresh)

    def _debounced_refresh(self) -> bool:
        self._rebuild_source_id = None
        self._refresh_state()
        self._rebuild_menu()
        return False

    def _refresh_state(self) -> None:
        self.adapter_path = None
        self.adapter_props = {}
        self.devices = {}
        self.batteries = {}

        try:
            res = self.bus.call_sync(
                BLUEZ_SERVICE,
                "/",
                OBJ_MGR_IFACE,
                "GetManagedObjects",
                None,
                GLib.VariantType("(a{oa{sa{sv}}})"),
                Gio.DBusCallFlags.NONE,
                3000,
                None,
            )
            objects = res.unpack()[0]
        except Exception:
            return

        for path, ifaces in objects.items():
            if ADAPTER_IFACE in ifaces and self.adapter_path is None:
                self.adapter_path = path
                self.adapter_props = ifaces[ADAPTER_IFACE]
            if DEVICE_IFACE in ifaces:
                self.devices[path] = ifaces[DEVICE_IFACE]
            if BATTERY_IFACE in ifaces:
                pct = ifaces[BATTERY_IFACE].get("Percentage")
                if pct is not None:
                    self.batteries[path] = int(pct)

    def _update_icon(self) -> None:
        powered = bool(self.adapter_props.get("Powered", False))
        connected = [
            d for d in self.devices.values() if d.get("Connected", False)
        ]

        if not self.adapter_path or not powered:
            self.indicator.set_icon_full("network-bluetooth-inactive", "Bluetooth Off")
            self.indicator.set_title("Bluetooth Off")
        elif connected:
            names = ", ".join(
                d.get("Alias") or d.get("Name") or "Device" for d in connected
            )
            self.indicator.set_icon_full(
                "network-bluetooth-activated", f"Connected: {names}"
            )
            self.indicator.set_title(f"Bluetooth — {names}")
        else:
            self.indicator.set_icon_full("network-bluetooth", "Bluetooth On")
            self.indicator.set_title("Bluetooth On")

    def _rebuild_menu(self) -> None:
        self._building = True
        try:
            self._update_icon()
            menu = Gtk.Menu()

            if not self.adapter_path:
                item = Gtk.MenuItem(label="No Bluetooth adapter found")
                item.set_sensitive(False)
                menu.append(item)
                menu.show_all()
                self.indicator.set_menu(menu)
                return

            powered = bool(self.adapter_props.get("Powered", False))
            discovering = bool(self.adapter_props.get("Discovering", False))

            power_item = Gtk.CheckMenuItem(label="Enable Bluetooth")
            power_item.set_active(powered)
            power_item.connect("toggled", self._on_toggle_power)
            menu.append(power_item)

            if powered:
                menu.append(Gtk.SeparatorMenuItem())

                paired = []
                nearby = []
                for path, props in self.devices.items():
                    if props.get("Adapter") != self.adapter_path:
                        continue
                    name = (props.get("Alias") or props.get("Name") or "").strip()
                    if props.get("Paired", False) or props.get("Connected", False):
                        paired.append((path, props, name or props.get("Address", "Unknown")))
                    elif name and not MAC_RE.match(name):
                        nearby.append((path, props, name))

                paired.sort(
                    key=lambda x: (not bool(x[1].get("Connected", False)), x[2].lower())
                )
                nearby.sort(key=lambda x: x[2].lower())

                if paired:
                    for path, props, name in paired:
                        is_connected = bool(props.get("Connected", False))
                        is_busy = path in self.busy_paths
                        glyph = device_glyph(props.get("Icon", ""))
                        pct = self.batteries.get(path)
                        label = f"{glyph}  {name}"
                        if is_connected and pct is not None:
                            label += f"  ({pct}%)"
                        if is_busy:
                            label += "  …"

                        item = Gtk.CheckMenuItem(label=label)
                        item.set_active(is_connected)
                        item.set_sensitive(not is_busy)
                        item.connect(
                            "toggled",
                            self._on_toggle_device,
                            path,
                            name,
                            is_connected,
                        )
                        menu.append(item)
                else:
                    empty_item = Gtk.MenuItem(label="No paired devices")
                    empty_item.set_sensitive(False)
                    menu.append(empty_item)

                menu.append(Gtk.SeparatorMenuItem())

                scan_label = "Stop Scanning…" if discovering else "Scan for Devices"
                scan_item = Gtk.MenuItem(label=scan_label)
                scan_item.connect("activate", self._on_toggle_scan, discovering)
                menu.append(scan_item)

                if nearby:
                    nearby_parent = Gtk.MenuItem(
                        label=f"Available Devices ({len(nearby)})"
                    )
                    submenu = Gtk.Menu()
                    for path, props, name in nearby[:15]:
                        glyph = device_glyph(props.get("Icon", ""))
                        sub_item = Gtk.MenuItem(label=f"{glyph}  {name}")
                        sub_item.set_sensitive(path not in self.busy_paths)
                        sub_item.connect("activate", self._on_pair_and_connect, path, name)
                        submenu.append(sub_item)
                    nearby_parent.set_submenu(submenu)
                    menu.append(nearby_parent)

            menu.append(Gtk.SeparatorMenuItem())
            mgr_item = Gtk.MenuItem(label="Bluetooth Manager…")
            mgr_item.connect("activate", self._on_open_manager)
            menu.append(mgr_item)

            menu.show_all()
            self.indicator.set_menu(menu)
        finally:
            self._building = False

    def _on_toggle_power(self, widget: Gtk.CheckMenuItem) -> None:
        if self._building or not self.adapter_path:
            return
        new_state = widget.get_active()
        self.bus.call(
            BLUEZ_SERVICE,
            self.adapter_path,
            PROPS_IFACE,
            "Set",
            GLib.Variant("(ssv)", (ADAPTER_IFACE, "Powered", GLib.Variant("b", new_state))),
            None,
            Gio.DBusCallFlags.NONE,
            5000,
            None,
            self._on_power_done,
            new_state,
        )

    def _on_power_done(self, _bus, res, new_state) -> None:
        try:
            self.bus.call_finish(res)
            notify(
                "Bluetooth",
                "Bluetooth enabled" if new_state else "Bluetooth disabled",
                "network-bluetooth" if new_state else "network-bluetooth-inactive",
            )
        except Exception as exc:
            notify("Bluetooth Error", str(exc), "network-bluetooth-inactive")

    def _on_toggle_device(
        self, _widget: Gtk.CheckMenuItem, path: str, name: str, was_connected: bool
    ) -> None:
        if self._building:
            return
        method = "Disconnect" if was_connected else "Connect"
        self.busy_paths.add(path)
        self._rebuild_menu()

        self.bus.call(
            BLUEZ_SERVICE,
            path,
            DEVICE_IFACE,
            method,
            None,
            None,
            Gio.DBusCallFlags.NONE,
            20000,
            None,
            self._on_device_action_done,
            (path, name, method),
        )

    def _on_device_action_done(self, _bus, res, user_data) -> None:
        path, name, method = user_data
        self.busy_paths.discard(path)
        try:
            self.bus.call_finish(res)
            if method == "Connect":
                notify("Bluetooth", f"Connected to {name}", "network-bluetooth-activated")
            else:
                notify("Bluetooth", f"Disconnected from {name}", "network-bluetooth")
        except Exception as exc:
            msg = str(exc).split(":")[-1].strip()
            notify("Bluetooth", f"{name}: {msg}", "network-bluetooth-inactive")
        self._refresh_state()
        self._rebuild_menu()

    def _on_toggle_scan(self, _widget: Gtk.MenuItem, discovering: bool) -> None:
        if not self.adapter_path:
            return
        if self._scan_stop_source_id is not None:
            GLib.source_remove(self._scan_stop_source_id)
            self._scan_stop_source_id = None

        method = "StopDiscovery" if discovering else "StartDiscovery"
        self.bus.call(
            BLUEZ_SERVICE,
            self.adapter_path,
            ADAPTER_IFACE,
            method,
            None,
            None,
            Gio.DBusCallFlags.NONE,
            5000,
            None,
            self._on_scan_done,
            not discovering,
        )

    def _on_scan_done(self, _bus, res, started: bool) -> None:
        try:
            self.bus.call_finish(res)
            if started:
                notify("Bluetooth", "Scanning for nearby devices…")
                self._scan_stop_source_id = GLib.timeout_add_seconds(
                    20, self._auto_stop_scan
                )
        except Exception as exc:
            notify("Bluetooth Scan Error", str(exc), "network-bluetooth-inactive")

    def _auto_stop_scan(self) -> bool:
        self._scan_stop_source_id = None
        if self.adapter_path and self.adapter_props.get("Discovering", False):
            self.bus.call(
                BLUEZ_SERVICE,
                self.adapter_path,
                ADAPTER_IFACE,
                "StopDiscovery",
                None,
                None,
                Gio.DBusCallFlags.NONE,
                3000,
                None,
                None,
                None,
            )
        return False

    def _on_pair_and_connect(self, _widget: Gtk.MenuItem, path: str, name: str) -> None:
        self.busy_paths.add(path)
        self._rebuild_menu()
        notify("Bluetooth", f"Pairing with {name}…")

        self.bus.call(
            BLUEZ_SERVICE,
            path,
            DEVICE_IFACE,
            "Pair",
            None,
            None,
            Gio.DBusCallFlags.NONE,
            30000,
            None,
            self._on_pair_done,
            (path, name),
        )

    def _on_pair_done(self, _bus, res, user_data) -> None:
        path, name = user_data
        try:
            self.bus.call_finish(res)
        except Exception as exc:
            if "AlreadyExists" not in str(exc):
                self.busy_paths.discard(path)
                notify("Bluetooth", f"Failed to pair with {name}", "network-bluetooth-inactive")
                self._refresh_state()
                self._rebuild_menu()
                return

        try:
            self.bus.call_sync(
                BLUEZ_SERVICE,
                path,
                PROPS_IFACE,
                "Set",
                GLib.Variant("(ssv)", (DEVICE_IFACE, "Trusted", GLib.Variant("b", True))),
                None,
                Gio.DBusCallFlags.NONE,
                3000,
                None,
            )
        except Exception:
            pass

        self.bus.call(
            BLUEZ_SERVICE,
            path,
            DEVICE_IFACE,
            "Connect",
            None,
            None,
            Gio.DBusCallFlags.NONE,
            20000,
            None,
            self._on_device_action_done,
            (path, name, "Connect"),
        )

    def _on_open_manager(self, _widget: Gtk.MenuItem) -> None:
        subprocess.Popen(
            ["blueman-manager"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )


def acquire_lock():
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
    lock_path = os.path.join(runtime_dir, "bluetooth-indicator.lock")
    lock_file = open(lock_path, "w")
    try:
        fcntl.flock(lock_file.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit(0)
    return lock_file


def main() -> None:
    ok, _ = Gtk.init_check(sys.argv)
    if not ok:
        sys.exit(1)
    _lock = acquire_lock()
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    signal.signal(signal.SIGTERM, signal.SIG_DFL)
    _app = BluetoothIndicator()
    Gtk.main()


if __name__ == "__main__":
    main()
