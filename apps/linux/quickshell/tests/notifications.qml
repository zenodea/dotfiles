import QtQuick
import QtTest
import Quickshell
import qs.palette

ShellRoot {
    id: root
    property int opens: 0
    property int closes: 0
    property int dismissals: 0
    property var messages: []
    function message(app, title, body, actions) {
        const n = {appName: app, summary: title, body, actions, dismiss() {
            ++root.dismissals;
            root.messages = root.messages.filter(x => x !== n);
        }};
        return n;
    }
    function check(ok, why) { if (!ok) throw new Error(why); }
    function finish(error) {
        if (error) console.error("FAIL:", error.message);
        else console.log("PASS: notification search, actions, dismissal and confirmed clear");
        Qt.exit(error ? 1 : 0);
    }
    TestEvent { id: mouse }
    FloatingWindow {
        visible: true; implicitWidth: 720; implicitHeight: 320
        NotificationsPage {
            id: page
            anchors.fill: parent; items: root.messages
            onDismissed: ++root.closes
        }
        Timer {
            running: true; interval: 40
            onTriggered: {
                try {
                    root.check(!page.accept() && !page.back() && !page.dismissSelected(), "Empty inbox must be inert");
                    const first = root.message("Mail", "Inbox", "Hello Ada", [{ invoke() { ++root.opens; } }, { invoke() { throw new Error("wrong action"); } }]);
                    const second = root.message("Chat", "Lunch", "Soup", []);
                    root.messages = [first, second];
                    root.check(page.rows[0] === second && !page.accept() && !root.closes, "Newest first, no action is inert");
                    for (const q of ["MAil", "inb", "aDa"]) {
                        page.query = q;
                        root.check(page.rows.length === 1 && page.rows[0] === first && !page.canClear, "Filter app, summary and body");
                    }
                    page.query = "none";
                    root.check(!page.accept() && !page.dismissSelected() && !page.clear(), "No matching item or bulk action");
                    page.query = "";
                    page.step(1);
                    const extra = root.message("Extra", "Something new", "", []);
                    root.messages = [...root.messages, extra];
                    root.check(page.rows[page.row] === first && page.accept() && root.opens === 1 && root.closes === 1, "Arrival preserves the chosen action");
                    page.step(1);
                    root.check(page.accept() && page.pending && !root.dismissals && !page.dismissSelected(), "Bulk dismissal must wait for confirmation");
                    root.check(page.back() && !page.pending && !page.back(), "Esc cancels then returns control to palette");
                    page.accept();
                    root.messages = [first, second];
                    root.check(!page.pending && !root.dismissals, "Changed inbox cancels old confirmation");
                    page.step(-1);
                    root.check(page.dismissSelected() && root.messages.length === 1 && root.messages[0] === second, "Delete dismisses only selected and stays open");
                    root.messages = [first, second];
                    click.start();
                } catch (e) { root.finish(e); }
            }
        }
        Timer {
            id: click; interval: 60
            onTriggered: {
                try {
                    mouse.mouseClick(page, 80, 105, Qt.LeftButton, Qt.NoModifier, 0);
                    root.check(root.opens === 2 && root.closes === 2, "Click opens exact older notification");
                    mouse.mouseClick(page, page.width - 50, 50, Qt.LeftButton, Qt.NoModifier, 0);
                    root.check(root.messages.length === 1 && root.messages[0].appName === "Mail" && root.dismissals === 2, "Dismiss button does not open the message");
                    mouse.mouseClick(page, 60, page.height - 15, Qt.LeftButton, Qt.NoModifier, 0);
                    root.check(page.pending && root.dismissals === 2, "Click clear asks first");
                    mouse.mouseClick(page, page.width - 50, page.height - 15, Qt.LeftButton, Qt.NoModifier, 0);
                    root.check(!page.pending && root.dismissals === 2, "Click cancel keeps messages");
                    root.messages = [...root.messages, root.message("Chat", "Back", "", [])];
                    page.step(20);
                    root.check(page.accept() && page.accept() && !root.messages.length && root.dismissals === 4 && root.closes === 2, "Confirmed clear dismisses every waiting message, stays open");
                    root.finish();
                } catch (e) { root.finish(e); }
            }
        }
    }
}
