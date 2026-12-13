pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root

    readonly property string id: "ask"
    readonly property string label: "Ask"
    readonly property string hint: "Ask Claude a question…"
    readonly property string prefix: "?"
    readonly property string tag: "Ask"
    readonly property string glyph: "󰘥"
    readonly property bool scoped: true
    readonly property bool live: true
    readonly property bool fleeting: true
    property var answers: []
    property var job: null
    readonly property bool showing: job !== null
    readonly property bool running: job?.running ?? false
    readonly property string text: job?.reply ?? ""
    readonly property bool failed: job?.failed ?? false
    readonly property bool canCopy: !running && !failed && text !== ""

    function ask(query: string): void {
        const question = query.trim();
        answers = question ? [{ name: "submit", title: question, sub: "Enter sends only this question to Claude" }] : [];
    }

    function actions(item: var): var {
        return [{ label: "Ask Claude", stay: true, unlogged: true, run: () => root.submit(item.title) }];
    }

    function submit(question: string): void {
        if (job || !question.trim()) return;
        job = request.createObject(root, { question });
        job.running = true;
    }

    function dismiss(): void {
        if (!job) return;
        const old = job;
        job = null;
        old.running = false;
        old.destroy();
    }

    function copy(): void {
        if (!canCopy || !Tools.has("wl-copy")) return;
        Quickshell.execDetached(["wl-copy", "--", text]);
        Notices.show("Ask", "Answer copied", glyph);
    }

    Component {
        id: request
        Process {
            id: proc
            required property string question
            property string reply: ""
            property bool failed: false

            // Keep the question off argv, and out of the desktop agent's tools, session and files.
            workingDirectory: "/"
            stdinEnabled: true
            command: ["sh", "-c", 'export PATH="$PATH:$HOME/.local/bin"; exec claude "$@"', "ask",
                "-p", "--safe-mode", "--tools", "", "--strict-mcp-config", "--disable-slash-commands",
                "--no-session-persistence", "--output-format", "text", "--system-prompt",
                "Answer the user's question concisely in plain text. You have no access to their desktop or files."]
            onStarted: { write(question + "\n"); stdinEnabled = false; }
            stdout: StdioCollector { id: output }
            stderr: StdioCollector { id: errors }
            onExited: code => {
                failed = code !== 0 || !output.text.trim();
                reply = code === 127 ? "Claude Code isn't installed. Install it and sign in to use Ask."
                    : failed ? (errors.text.trim() || output.text.trim() || "No answer received. Check your Claude login and try again.")
                    : output.text.trim();
            }
        }
    }
}
