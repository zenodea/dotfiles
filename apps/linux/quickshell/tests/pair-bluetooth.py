#!/usr/bin/python3
"""Exercise the real helper against a fake BlueZ on a private bus; no radio needed."""
import json
import os
from pathlib import Path
import queue
import select
import subprocess
import sys
import threading
from concurrent.futures import ThreadPoolExecutor

from gi.repository import Gio, GLib

if sys.argv[1:] != ["--private"]:
    os.execvp("dbus-run-session", ["dbus-run-session", "--", sys.executable, __file__, "--private"])
os.environ["DBUS_SYSTEM_BUS_ADDRESS"] = os.environ["DBUS_SESSION_BUS_ADDRESS"]
script = Path(__file__).resolve().parents[1] / "config/scripts/pair-bluetooth.py"
device = "/org/bluez/hci0/dev_00_11_22_33_44_55"
agent_iface = "org.bluez.Agent1"
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
variant = GLib.Variant
calls = queue.Queue()


def record(conn, sender, path, iface, method, params, reply):
    calls.put((method, params.unpack(), sender, reply))
    if method != "Pair":
        reply.return_value(None)


def expect(method):
    actual, params, sender, reply = calls.get(timeout=5)
    assert actual == method, (actual, method)
    return params, sender, reply


def export(path, iface, methods):
    info = Gio.DBusNodeInfo.new_for_xml(f'<node><interface name="{iface}">{methods}</interface></node>')
    bus.register_object(path, info.interfaces[0], record, None, None)


export("/org/bluez", "org.bluez.AgentManager1", '''
    <method name="RegisterAgent"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
    <method name="UnregisterAgent"><arg type="o" direction="in"/></method>''')
export(device, "org.bluez.Device1", '<method name="Pair"/><method name="CancelPairing"/>')
bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "RequestName",
              variant("(su)", ("org.bluez", 0)), None, 0, 3000, None)
loop = GLib.MainLoop()
threading.Thread(target=loop.run, daemon=True).start()
other = Gio.DBusConnection.new_for_address_sync(os.environ["DBUS_SESSION_BUS_ADDRESS"],
    Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION, None, None)


def start():
    global proc, owner, agent
    proc = subprocess.Popen([sys.executable, script, device], stdin=-1, stdout=-1, stderr=-1)
    (agent, capability), owner, _ = expect("RegisterAgent")
    assert capability == "KeyboardDisplay"
    _, caller, pair = expect("Pair")
    assert owner == caller
    return pair


def invoke(method, signature="()", *args, caller=bus):
    return caller.call_sync(owner, agent, agent_iface, method, variant(signature, args), None, 0, 4000, None).unpack()


def event(kind, contains=""):
    assert select.select([proc.stdout], [], [], 5)[0], f"No {kind} event"
    message = json.loads(proc.stdout.readline())
    assert message["kind"] == kind and contains in message["text"], (kind, message)


def finish(kind):
    assert expect("UnregisterAgent")[0] == (agent,)
    event(kind)
    assert proc.wait(timeout=3) == (0 if kind == "success" else 1)
    stderr = proc.stderr.read()
    assert not stderr, stderr


with ThreadPoolExecutor(1) as worker:
    pair = start()
    for caller, method, path in [(other, "RequestPinCode", device), (bus, "RequestPinCode", device + "0"),
                                 (bus, "RequestAuthorization", device)]:
        try:
            invoke(method, "(o)", path, caller=caller)
            raise AssertionError("unexpected authorization")
        except GLib.Error as error:
            assert Gio.DBusError.get_remote_error(error) == "org.bluez.Error.Rejected"
    invoke("DisplayPinCode", "(os)", device, "000001")
    event("display", "000001")
    invoke("DisplayPasskey", "(ouq)", device, 42, 2)
    event("display", "000042")
    invoke("Cancel")  # Dismiss displayed code, not the pairing operation.
    event("pairing")
    for method, sig, args, kind, text, answer, expected in [
        ("RequestConfirmation", "(ou)", (device, 42), "confirm", "000042", "yes", ()),
        ("RequestPinCode", "(o)", (device,), "pin", "PIN", "0012", ("0012",)),
        ("RequestPasskey", "(o)", (device,), "passkey", "passkey", "000123", (123,)),
        ("AuthorizeService", "(os)", (device, "service-id"), "confirm", "service-id", "yes", ()),
    ]:
        response = worker.submit(invoke, method, sig, *args)
        event(kind, text)
        proc.stdin.write((json.dumps({"answer": answer}) + "\n").encode())
        proc.stdin.flush()
        assert response.result() == expected
    pair.return_value(None)
    finish("success")

    for cancel in (b'{"cancel":true}\n', b'{"answer":"abcdef"}\n', b''):
        start()
        response = worker.submit(invoke, "RequestPasskey", "(o)", device)
        event("passkey")
        proc.stdin.write(cancel)
        proc.stdin.close()
        try:
            response.result()
            raise AssertionError("expected canceled request")
        except GLib.Error as error:
            assert Gio.DBusError.get_remote_error(error) == "org.bluez.Error.Canceled"
        expect("CancelPairing")
        finish("error")

start()
bus.emit_signal(None, "/", "org.freedesktop.DBus.ObjectManager", "InterfacesRemoved",
                variant("(oas)", (device, ["org.bluez.Device1"])))
expect("CancelPairing")
finish("error")

invalid = subprocess.run([sys.executable, script, "/org/bluez"], capture_output=True, timeout=3)
assert invalid.returncode == 1 and json.loads(invalid.stdout)["kind"] == "error" and calls.empty()
print("Pairing helper: private-bus prompts, caller/device checks, cancellation and cleanup passed")
