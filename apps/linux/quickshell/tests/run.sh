#!/usr/bin/env bash
set -euo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' EXIT

for directory in "$here/../config/"*/; do
    if [[ $(basename -- "$directory") == scripts ]]; then
        cp -R -- "$directory" "$fixture/scripts"
    else
        ln -s -- "$directory" "$fixture/$(basename -- "$directory")"
    fi
done
cp -- "$here/shell.qml" "$fixture/shell.qml"
# Never probe firmware or write a hardware charging threshold in tests.
cat >"$fixture/scripts/charge.sh" <<'SH'
if [[ $1 == set ]]; then printf '%s\n' "$2" >>"$XDG_CACHE_HOME/charge-calls";
else printf '%s\n' '{"supported":true,"writable":true,"backend":"fixture","limit":80}'; fi
SH

# Isolate the persistent mode marker and compositor connection from the live session.
mkdir -m 700 "$fixture/runtime"
export QT_QPA_PLATFORM=offscreen
# Read the default audio nodes; no fixture invokes device or volume setters.
export PIPEWIRE_RUNTIME_DIR="/run/user/$(id -u)"
export XDG_RUNTIME_DIR="$fixture/runtime"
export HYPRLAND_INSTANCE_SIGNATURE=quickshell-tests-no-compositor
export WAYLAND_DISPLAY="$fixture/runtime/no-display"
export XDG_CACHE_HOME="$fixture/cache"
export XDG_STATE_HOME="$fixture/state"
mkdir -p "$XDG_CACHE_HOME/dotfiles"
printf '%s 2 1\n' "$(date +%s)" >"$XDG_CACHE_HOME/dotfiles/updates"

run_test() {
    # Settings tests must not scan or change the workstation's radios.
    timeout 20s dbus-run-session -- sh -c 'export DBUS_SYSTEM_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS"; exec qs -p "$1" --no-color' _ "$fixture" >"$fixture/output" 2>&1 || {
        grep -E 'FAIL:|ERROR|WARN|PASS:' "$fixture/output" || true
        exit 1
    }
    grep -F "$1" "$fixture/output" || { grep -E 'FAIL:|ERROR|WARN' "$fixture/output"; return 1; }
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
XDG_STATE_HOME="$fixture/state" run_test 'PASS: palette search, scopes, toggles, pins, and command output'
diff -u <(printf '%s\n' --theme ayu-light) "$fixture/state/theme-calls"

cp -- "$here/notes.qml" "$fixture/shell.qml"
XDG_STATE_HOME="$fixture/notes-state" run_test 'PASS: local notes, focus, immediate reopen and I/O errors'
# Full multiline text differs from the history row's one-line, 400-byte preview.
printf '  café\n%0450d\nlast line\n' 0 >"$fixture/note-text"
bash "$fixture/scripts/clipboard.sh" add text text/plain <"$fixture/note-text" >/dev/null
cp -- "$here/clipboard-note.qml" "$fixture/shell.qml"
XDG_STATE_HOME="$fixture/clip-state" run_test 'PASS: clipboard to Notes without truncation or query history'
jq -je 'if length == 1 then .[0].text else error("expected one note") end' "$fixture/clip-state/dotfiles/palette-notes.json" | cmp - "$fixture/note-text"

# Only these fakes see Ask questions, screenshots or copied answers.
cat >"$fixture/bin/claude" <<'PY'
#!/usr/bin/python3
import pathlib, sys, os, time
args = sys.argv[1:]
assert all(f in args for f in ['-p', '--safe-mode', '--strict-mcp-config', '--no-session-persistence', '--disable-slash-commands'])
assert args[args.index('--tools') + 1] == '' and os.getcwd() == '/'
question = sys.stdin.read().strip()
assert question not in args
with (pathlib.Path(os.environ['XDG_CACHE_HOME']) / 'ask-calls').open('a') as log: print(question, file=log)
if question == 'hold': time.sleep(18); sys.exit(1)
if question == 'fail': sys.exit('Please sign in')
assert question == 'Does $(echo hello) mean something?'
print('fixture answer')
PY
printf '#!/bin/sh\nif [ "$#" -eq 0 ]; then cat >"$XDG_CACHE_HOME/shot-copy"; else printf "%%s" "$2" >"$XDG_CACHE_HOME/answer-copy"; fi\n' >"$fixture/bin/wl-copy"
printf '#!/bin/sh\n[ "$*" = "-" ] && printf fixture-screen\n' >"$fixture/bin/grim"
chmod +x "$fixture/bin/"{claude,wl-copy,grim}
cp -- "$here/launcher-actions.qml" "$fixture/shell.qml"
ASK_FIXTURE=1 PATH="$fixture/bin:$PATH" run_test 'PASS: explicit Ask, notifications routing, copy screen and confirmed clipboard cleanup'
diff -u <(printf '%s\n' 'Does $(echo hello) mean something?' hold fail) "$XDG_CACHE_HOME/ask-calls"
cmp <(printf 'fixture answer') "$XDG_CACHE_HOME/answer-copy"
cmp <(printf 'fixture-screen') "$XDG_CACHE_HOME/shot-copy"
test ! -s "$XDG_CACHE_HOME/dotfiles/clipboard/index"

cp -- "$here/notifications.qml" "$fixture/shell.qml"
run_test 'PASS: notification search, actions, dismissal and confirmed clear'
cp -- "$here/motions.qml" "$fixture/shell.qml"
run_test 'PASS: note motions, registers and Unicode editing'

cp -- "$here/workspaces.qml" "$fixture/shell.qml"
run_test 'PASS: workspace grouping, search, navigation and activation'

# Calendar uses the shared forecast. Exercise known/unknown readings without calling the weather API.
printf '#!/bin/sh\nexit 1\n' >"$fixture/bin/curl"
chmod +x "$fixture/bin/curl"
cp -- "$here/calendar.qml" "$fixture/shell.qml"
PATH="$fixture/bin:$PATH" run_test 'PASS: calendar navigation, date jumps, clock and weather'

# Only the synthetic players on run_test's private session bus receive transport commands.
cp -- "$here/media-player.py" "$fixture/media-player.py"
cp -- "$here/now-playing.qml" "$fixture/shell.qml"
run_test 'PASS: active media recommendation, player selection and transport'
diff -u <(printf 'Radio Pause\nLibrary Next\n') <(sed 's/^Radio PlayPause$/Radio Pause/' "$XDG_CACHE_HOME/media-calls")

cp -- "$here/display-page.qml" "$fixture/shell.qml"
run_test 'PASS: display browsing, brightness drafts, night light and monitor modes'
cp -- "$here/tray-page.qml" "$fixture/shell.qml"
run_test 'PASS: tray search, nested menus and explicit activation'

test ! -e "$XDG_CACHE_HOME/charge-calls"
cp -- "$here/charge-limits.qml" "$fixture/shell.qml"
run_test 'PASS: battery profile and charge-limit strips'
diff -u <(printf '90\n') "$XDG_CACHE_HOME/charge-calls"

cp -- "$here/control-previews.qml" "$fixture/shell.qml"
run_test 'PASS: passive device previews and attention'

# Drive context transitions deterministically without competing with samples from this host.
printf 'import sys\nfor line in sys.stdin: pass\n' >"$fixture/scripts/monitor.py"
cp -- "$here/context.qml" "$fixture/shell.qml"
run_test 'PASS: live result previews, contextual ranking and stable keyboard selection'

# Test the actual BlueZ protocol on a private bus, and its launcher UI with a fake device.
"$here/pair-bluetooth.py"
cp -- "$here/pairing.qml" "$fixture/shell.qml"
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
