pragma Singleton

import Quickshell
import Quickshell.Io

// The helper must outlive the page long enough to cancel Pair and unregister its agent.
Singleton {
    id: root
    readonly property alias running: helper.running
    signal message(string kind, string text)
    signal stopped()

    function start(path: string): void {
        helper.exec([`${Quickshell.shellDir}/scripts/pair-bluetooth.py`, path]);
    }
    function send(response: var): void {
        if (helper.running) helper.write(JSON.stringify(response) + "\n");
    }

    Process {
        id: helper
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                const event = JSON.parse(line);
                root.message(event.kind, event.text);
            }
        }
        onExited: root.stopped()
    }
}
