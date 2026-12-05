import QtQuick
import QtTest
import Quickshell
import qs.palette

ShellRoot {
    id: root

    property var calls: []
    property int nextAddress: 0
    function focusCommand(window) { return `hl.dsp.focus({ window = "address:0x${window.address}" })`; }
    function check(ok, message) { if (!ok) throw new Error(message); }
    function window(appId, klass, title) {
        return { title, address: (++nextAddress).toString(16), lastIpcObject: { class: klass }, wayland: { appId } };
    }
    function workspace(id, name, windows) {
        return { id, name, toplevels: { values: windows } };
    }
    function finish(error) {
        if (error) console.error("FAIL:", error.message);
        else console.log("PASS: workspace grouping, search, navigation and activation");
        Qt.exit(error ? 1 : 0);
    }

    QtObject {
        id: transient
        property string title: "Draft"
        readonly property var lastIpcObject: ({ class: "ReadOnly" })
        readonly property var wayland: null
    }
    TestEvent { id: mouse }
    FloatingWindow {
        visible: true
        implicitWidth: 500
        implicitHeight: 160

        WorkspacePage {
            id: page
            anchors.fill: parent
            workspaces: []
            desktopEntries: QtObject {
                function heuristicLookup(id) { return id === "org.example.Editor" ? { name: "Studio" } : null; }
            }
            onFocusRequested: command => root.calls.push(command)
        }

        Timer {
            interval: 50
            running: true
            onTriggered: {
                try {
                    root.check(!page.step(1) && !page.horizontal(1) && !page.accept(), "No compositor must be inert");
                    const first = root.workspace(1, "Dev", [root.window("org.example.Editor", "Code", "Project A"), root.window("Term", "kitty", "Shell")]);
                    const second = root.workspace(2, "Web", [root.window("Browser", "zilla", "Mail"), root.window("org.example.Editor", "Code", "Project B")]);
                    const empty = root.workspace(3, "Play", []);
                    page.workspaces = [second, empty, first];
                    root.check(page.rows.length === 3 && page.rows[0].name === "Dev", "One sorted row per workspace");
                    for (const term of ["studio", "ORG.EXAMPLE.EDITOR", "Code", "Project"]) {
                        page.query = term;
                        root.check(page.rows.map(r => r.name).join() === "Dev,Web" && page.rows.every(r => r.windows.length === 1 && r.windows[0].app === "Studio"), "Group only the program/title matches: " + term);
                    }
                    page.query = "Workspace 2";
                    root.check(page.rows.length === 1 && page.selected.windows.length === 2, "Workspace number keeps all its windows");
                    page.query = "3";
                    root.check(page.selected.name === "Play" && !page.horizontal(1), "Search bare workspace number including empty workspaces");
                    page.query = "wEb";
                    page.horizontal(1);
                    root.check(page.selected.name === "Web" && page.column === 1 && !root.calls.length, "Browsing is passive");
                    root.check(page.accept() && root.calls.length === 1 && root.calls[0] === root.focusCommand(second.toplevels.values[1]), "Activate the selected window");
                    page.query = "play";
                    root.check(page.accept() && root.calls.length === 2 && root.calls[1] === "hl.dsp.focus({ workspace = 3 })", "Switch to empty workspace");
                    page.query = "No such window";
                    root.check(!page.accept() && !page.rows.length && root.calls.length === 2, "No matches do not dismiss");
                    page.workspaces = [root.workspace(5, "Editing", [transient])];
                    page.query = "draft";
                    root.check(page.rows.length === 1 && !page.accept() && root.calls.length === 2, "No window address must not dismiss");
                    transient.title = "Published";
                    root.check(!page.rows.length, "Live title changes update the filter");
                    page.query = "";
                    const many = Array.from({ length: 15 }, (_, i) => root.workspace(i + 1, "ws" + i, Array.from({ length: 8 }, (_, j) => root.window("App", "app", `window ${i}:${j}`))));
                    page.workspaces = many;
                    page.step(14);
                    page.horizontal(7);
                    clickLast.start();
                } catch (e) { root.finish(e); }
            }
        }

        Timer {
            id: clickLast
            interval: 100
            onTriggered: {
                try {
                    // The final window must be visible and clickable after keyboard navigation.
                    mouse.mouseClick(page, page.width - 30, page.height - 25, Qt.LeftButton, Qt.NoModifier, 0);
                    const windows = page.workspaces[14].toplevels.values;
                    root.check(root.calls[2] === root.focusCommand(windows[7]), "Keyboard selection scrolls both axes into view");
                    mouse.mouseClick(page, 180, page.height - 25, Qt.LeftButton, Qt.NoModifier, 0);
                    root.check(root.calls[3] === root.focusCommand(windows[6]), "Click focuses the exact tile even when another is selected");
                    mouse.mouseClick(page, 40, page.height - 25, Qt.LeftButton, Qt.NoModifier, 0);
                    root.check(root.calls[4] === root.focusCommand(windows[7]), "Clicking the workspace heading focuses its selected window");
                    page.workspaces = [];
                    root.check(!page.accept() && root.calls.length === 5, "Removed window cannot be activated");
                    root.finish();
                } catch (e) { root.finish(e); }
            }
        }
    }
}
