#!/usr/bin/python3
"""Pair one BlueZ device. stdin/stdout carry newline-delimited JSON, never logs."""
import json
import os
import re
import signal
import sys

from gi.repository import Gio, GLib, GLibUnix

AGENT = "/quickshell/pairing"
MANAGER = "org.bluez.AgentManager1"
DEVICE = "org.bluez.Device1"
DBUS = "org.freedesktop.DBus"
DEVICE_PATH = re.compile(r"/org/bluez/hci[0-9]+/dev_[0-9A-Fa-f]{2}(?:_[0-9A-Fa-f]{2}){5}")
AGENT_METHODS = {
    "Release": ("", ""), "Cancel": ("", ""), "RequestPinCode": ("o", "s"),
    "DisplayPinCode": ("os", ""), "RequestPasskey": ("o", "u"),
    "DisplayPasskey": ("ouq", ""), "RequestConfirmation": ("ou", ""),
    "RequestAuthorization": ("o", ""), "AuthorizeService": ("os", ""),
}
AGENT_INFO = Gio.DBusNodeInfo.new_for_xml(
    '<node><interface name="org.bluez.Agent1">' + ''.join(
        f'<method name="{name}">' + ''.join(
            f'<arg type="{t}" direction="{direction}"/>'
            for direction, types in zip(('in', 'out'), signature) for t in types
        ) + '</method>' for name, signature in AGENT_METHODS.items()
    ) + '</interface></node>'
)


def emit(kind, text):
    print(json.dumps({"kind": kind, "text": text}), flush=True)


class Pairing:
    def __init__(self, path):
        self.path = path
        self.loop = GLib.MainLoop()
        self.bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)
        self.owner, = self.bus.call_sync(DBUS, "/org/freedesktop/DBus", DBUS,
            "GetNameOwner", GLib.Variant("(s)", ("org.bluez",)), None, 0, 3000, None).unpack()
        self.pending = None
        self.buffer = b""
        self.result = None
        self.pairing = False

    def call(self, path, interface, method, args=None):
        return self.bus.call_sync(self.owner, path, interface, method, args, None, 0, 3000, None)

    def stop(self, text, kind="error"):
        if self.result is None:
            self.result = kind, text
            if self.pending:
                self.pending[1].return_dbus_error("org.bluez.Error.Canceled", "Pairing canceled")
                self.pending = None
            self.loop.quit()
        return False

    def agent(self, bus, sender, path, interface, method, params, reply):
        args = params.unpack()
        if (sender != self.owner or not self.pairing or self.result or
                (args and args[0] != self.path) or method == "RequestAuthorization"):
            # RequestAuthorization is specifically incoming or cable pairing.
            return reply.return_dbus_error("org.bluez.Error.Rejected", "Not this pairing request")
        if method == "Release":
            reply.return_value(None)
            return self.stop("Bluetooth pairing agent was released")
        if method == "Cancel":
            reply.return_value(None)
            if self.pending:
                return self.stop("Pairing request canceled")
            # BlueZ also sends Cancel to dismiss a displayed code on success.
            return emit("display", "Waiting for pairing to finish…")
        if self.pending:
            return reply.return_dbus_error("org.bluez.Error.Rejected", "Another prompt is open")
        if method == "DisplayPinCode" or method == "DisplayPasskey":
            code = args[1] if method == "DisplayPinCode" else f"{args[1]:06d} ({args[2]} entered)"
            emit("display", f"Type {code} on the Bluetooth device")
            return reply.return_value(None)
        if method == "RequestConfirmation":
            kind, text = "confirm", f"Does the device show {args[1]:06d}?"
        elif method == "AuthorizeService":
            kind, text = "confirm", f"Allow service {args[1]} on this device?"
        elif method == "RequestPinCode":
            kind, text = "pin", "Enter the device’s PIN"
        elif method == "RequestPasskey":
            kind, text = "passkey", "Enter the device’s numeric passkey"
        else:
            return reply.return_dbus_error("org.bluez.Error.Rejected", "Unknown request")
        self.pending = kind, reply
        emit(kind, text)

    def input(self, fd, condition):
        chunk = os.read(fd, 4096)
        if not chunk:
            return self.stop("Pairing closed")
        self.buffer += chunk
        while b"\n" in self.buffer:
            line, self.buffer = self.buffer.split(b"\n", 1)
            try:
                message = json.loads(line)
            except (ValueError, RecursionError):
                return self.stop("Invalid pairing response")
            if message == {"cancel": True}:
                return self.stop("Pairing canceled")
            answer = message.get("answer") if isinstance(message, dict) else None
            if not self.pending or not isinstance(answer, str):
                return self.stop("Unexpected pairing response")
            kind, reply = self.pending
            if kind == "confirm" and answer == "yes":
                value = None
            elif kind == "passkey" and re.fullmatch(r"[0-9]{1,6}", answer):
                value = GLib.Variant("(u)", (int(answer),))
            elif kind == "pin" and answer.isprintable() and 1 <= len(answer.encode()) <= 16:
                value = GLib.Variant("(s)", (answer,))
            else:
                return self.stop("Pairing response rejected")
            self.pending = None
            reply.return_value(value)
        if len(self.buffer) > 4096:
            return self.stop("Invalid pairing response")
        return True

    def paired(self, bus, result):
        self.pairing = False
        try:
            bus.call_finish(result)
        except GLib.Error as error:
            name = Gio.DBusError.get_remote_error(error) or "Failed"
            return self.stop(f"Pairing failed: {name.rsplit('.', 1)[-1]}")
        self.stop("Device paired", "success")

    def removed(self, bus, sender, path, interface, member, parameters):
        device, interfaces = parameters.unpack()
        if device == self.path and DEVICE in interfaces:
            self.stop("Bluetooth device disappeared")

    def run(self):
        self.bus.register_object(AGENT, AGENT_INFO.interfaces[0], self.agent, None, None)
        self.bus.signal_subscribe(DBUS, DBUS, "NameOwnerChanged", "/org/freedesktop/DBus",
            "org.bluez", 0, lambda *_: self.stop("Bluetooth service changed"))
        self.bus.signal_subscribe(self.owner, "org.freedesktop.DBus.ObjectManager",
            "InterfacesRemoved", None, None, 0, self.removed)
        GLib.io_add_watch(0, GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP | GLib.IO_ERR, self.input)
        GLib.timeout_add_seconds(120, self.stop, "Pairing timed out")
        for sig in (signal.SIGTERM, signal.SIGINT):
            GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, sig, self.stop, "Pairing canceled")
        self.call("/org/bluez", MANAGER, "RegisterAgent", GLib.Variant("(os)", (AGENT, "KeyboardDisplay")))
        try:
            self.bus.call(self.owner, self.path, DEVICE, "Pair", None, None, 0, 125000, None, self.paired)
            self.pairing = True
            self.loop.run()
        finally:
            for path, iface, method, args in [
                (self.path, DEVICE, "CancelPairing", None),
                ("/org/bluez", MANAGER, "UnregisterAgent", GLib.Variant("(o)", (AGENT,))),
            ]:
                if method == "CancelPairing" and not self.pairing:
                    continue
                try:
                    self.call(path, iface, method, args)
                except GLib.Error:
                    pass  # BlueZ or the device may already be gone.
        return self.result


if __name__ == "__main__":
    if len(sys.argv) != 2 or not DEVICE_PATH.fullmatch(sys.argv[1]):
        result = "error", "Invalid Bluetooth device path"
    else:
        try:
            result = Pairing(sys.argv[1]).run()
        except GLib.Error:
            result = "error", "Bluetooth pairing service unavailable"
    emit(*result)
    sys.exit(result[0] != "success")
