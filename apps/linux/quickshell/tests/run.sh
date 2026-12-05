#!/usr/bin/env bash
set -euo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' EXIT

for directory in "$here/../config/"*/; do
    ln -s -- "$directory" "$fixture/$(basename -- "$directory")"
done
cp -- "$here/shell.qml" "$fixture/shell.qml"

# Isolate the persistent mode marker and compositor connection from the live session.
mkdir -m 700 "$fixture/runtime"
export QT_QPA_PLATFORM=offscreen
export XDG_RUNTIME_DIR="$fixture/runtime"
export HYPRLAND_INSTANCE_SIGNATURE=quickshell-tests-no-compositor
export WAYLAND_DISPLAY="$fixture/runtime/no-display"
export XDG_CACHE_HOME="$fixture/cache"
mkdir -p "$XDG_CACHE_HOME/dotfiles"
printf '%s 2 1\n' "$(date +%s)" >"$XDG_CACHE_HOME/dotfiles/updates"

run_test() {
    # Settings tests must not scan or change the workstation's radios.
    timeout 20s dbus-run-session -- sh -c 'export DBUS_SYSTEM_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS"; exec qs -p "$1" --no-color' _ "$fixture" >"$fixture/output" 2>&1 || {
        grep -E 'FAIL:|ERROR|WARN|PASS:' "$fixture/output" || true
        exit 1
    }
    grep -F "$1" "$fixture/output"
    ! grep -E 'FAIL:|ERROR|TypeError|ReferenceError' "$fixture/output" | grep -vF 'quickshell.network: Network will not work. Could not find an available backend.'
}

run_test 'PASS: Wi-Fi password entry, retries, and sticky Zen mode'
TEST_ZEN_RESTORE=1 run_test 'PASS: Zen mode persists across shell restarts'

# The palette test reads the real audio server but writes its state under the fixture.
cp -- "$here/palette.qml" "$fixture/shell.qml"
# Record theme selections instead of changing the desktop.
mkdir -p "$fixture/state/dotfiles" "$fixture/bin"
printf 'kanagawa-light\n' >"$fixture/.current-theme"
printf '%s\n' '#!/bin/sh' 'printf "%s\n" "$@" >> "$XDG_STATE_HOME/theme-calls"' >"$fixture/bin/dotfiles"
chmod +x "$fixture/bin/dotfiles"
XDG_STATE_HOME="$fixture/state" PIPEWIRE_RUNTIME_DIR="/run/user/$(id -u)" run_test 'PASS: palette search, scopes, toggles, pins, and command output'
diff -u <(printf '%s\n' --theme ayu-light) "$fixture/state/theme-calls"

cp -- "$here/notes.qml" "$fixture/shell.qml"
XDG_STATE_HOME="$fixture/notes-state" run_test 'PASS: local notes, focus, immediate reopen and I/O errors'
cp -- "$here/motions.qml" "$fixture/shell.qml"
run_test 'PASS: note motions, registers and Unicode editing'

# Test the actual BlueZ protocol on a private bus, and its launcher UI with a fake device.
"$here/pair-bluetooth.py"
cp -- "$here/pairing.qml" "$fixture/shell.qml"
unlink "$fixture/scripts"
mkdir "$fixture/scripts"
cat >"$fixture/scripts/pair-bluetooth.py" <<'PY'
#!/usr/bin/python3
import json, sys
from pathlib import Path
for kind, answer in [("confirm", "yes"), ("passkey", "001234")]:
    print(json.dumps({"kind": kind, "text": "Test prompt"}), flush=True)
    line = sys.stdin.readline()
    if line and json.loads(line) == {"cancel": True}:
        Path(__file__).with_name("canceled").touch()
        sys.exit(1)
    assert json.loads(line) == {"answer": answer}
print(json.dumps({"kind": "success", "text": "Paired"}), flush=True)
PY
chmod +x "$fixture/scripts/pair-bluetooth.py"
run_test 'PASS: inline Bluetooth discovery, confirmation, passkey and result'
test -f "$fixture/scripts/canceled"
