#!/usr/bin/env python3

import json
import re
import select
import socket
import subprocess
import sys
import time

PSM = 0x1001
APPLE = "004C"
UNKNOWN_MODEL = 3

MODELS = {
    "2002": "AirPods",
    "200F": "AirPods 2",
    "2013": "AirPods 3",
    "2019": "AirPods 4",
    "201B": "AirPods 4 ANC",
    "2030": "AirPods 5",
    "2036": "AirPods 5",
    "200E": "AirPods Pro",
    "2014": "AirPods Pro 2",
    "2024": "AirPods Pro 2",
    "2027": "AirPods Pro 3",
    "200A": "AirPods Max",
    "201F": "AirPods Max",
    "202D": "AirPods Max 2",
}

HANDSHAKE = bytes.fromhex("00000400010002000000000000000000")
FEATURES = bytes.fromhex("040004004d00d700000000000000")
NOTIFY = bytes.fromhex("040004000f00ffffffff")
HANDSHAKE_ACK = bytes.fromhex("01000400")
FEATURES_ACK = bytes.fromhex("040004002b00")
BATTERY = bytes.fromhex("040004000400")
LISTENING = bytes.fromhex("0400040009000d")

PARTS = {0x04: "left", 0x02: "right", 0x08: "case"}
ORDER = ["left", "right", "case"]
CHARGING = 0x01
DISCHARGING = 0x02
MODES = {0x01: "off", 0x02: "anc", 0x03: "transparency", 0x04: "adaptive"}
CODES = {name: code for code, name in MODES.items()}

STEP = 1.0
RETRY = 2.0


def model_of(address):
    try:
        info = subprocess.run(["bluetoothctl", "info", address], capture_output=True, text=True, timeout=5).stdout
    except (OSError, subprocess.SubprocessError):
        return None
    found = re.search(r"Modalias: bluetooth:v([0-9A-Fa-f]{4})p([0-9A-Fa-f]{4})", info)
    if not found or found.group(1).upper() != APPLE:
        return None
    return MODELS.get(found.group(2).upper())


def batteries(packet):
    found = {}
    count = packet[6] if len(packet) > 6 else 0
    for at in range(7, 7 + count * 5, 5):
        entry = packet[at : at + 5]
        if len(entry) < 5:
            break
        part = PARTS.get(entry[0])
        if not part:
            continue
        present = entry[3] in (CHARGING, DISCHARGING)
        found[part] = {"part": part, "level": min(100, entry[2]), "charging": entry[3] == CHARGING} if present else None
    return found


def mode_packet(name):
    return LISTENING + bytes([CODES[name], 0, 0, 0])


def serve(link, commands, model, emit):
    state = {"model": model, "batteries": [], "mode": ""}
    levels = {}
    queue = [FEATURES, NOTIFY]
    seen_battery = False

    link.send(HANDSHAKE)
    due = time.monotonic() + STEP
    emit(state)

    while True:
        ready, _, _ = select.select([link, commands], [], [], max(0.0, due - time.monotonic()))

        if link in ready:
            packet = link.recv(1024)
            if not packet:
                return
            if queue and packet.startswith((HANDSHAKE_ACK, FEATURES_ACK)):
                link.send(queue.pop(0))
                due = time.monotonic() + STEP
            elif packet.startswith(BATTERY):
                seen_battery = True
                levels.update(batteries(packet))
                listed = [levels[part] for part in ORDER if levels.get(part)]
                if listed != state["batteries"]:
                    state["batteries"] = listed
                    emit(state)
            elif packet.startswith(LISTENING) and len(packet) > 7:
                mode = MODES.get(packet[7], "")
                if mode and mode != state["mode"]:
                    state["mode"] = mode
                    emit(state)

        if commands in ready:
            line = commands.readline()
            if not line:
                return
            words = line.split()
            if len(words) == 2 and words[0] == "mode" and words[1] in CODES:
                link.send(mode_packet(words[1]))

        if time.monotonic() >= due:
            if queue:
                link.send(queue.pop(0))
                due = time.monotonic() + STEP
            elif not seen_battery:
                link.send(NOTIFY)
                due = time.monotonic() + RETRY
            else:
                due = time.monotonic() + 3600


def emit(state):
    print(json.dumps(state), flush=True)


def main():
    if len(sys.argv) != 2:
        sys.exit(2)
    address = sys.argv[1]
    model = model_of(address)
    if not model:
        sys.exit(UNKNOWN_MODEL)
    link = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_SEQPACKET, socket.BTPROTO_L2CAP)
    try:
        link.settimeout(10)
        link.connect((address, PSM))
        link.settimeout(None)
        serve(link, sys.stdin, model, emit)
    except OSError:
        sys.exit(1)
    finally:
        link.close()


if __name__ == "__main__":
    main()
