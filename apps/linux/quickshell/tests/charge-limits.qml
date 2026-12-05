import QtQuick
import Quickshell
import qs.palette
import qs.providers
import qs.services

ShellRoot {
    FloatingWindow {
        visible: true
        implicitWidth: 720
        implicitHeight: 420

        SystemDetailPage {
            id: detail
            anchors.fill: parent
            property var chargeState: Charge
            entry: ({
                name: "Battery", readings: [
                    ...SystemProvider.entries.find(e => e.opens.id === "power-profile").readings,
                    ...SystemProvider.chargeRows(chargeState), {label: "Draw", value: "2 W"}
                ]
            })
        }

        Timer {
            interval: 25
            repeat: true
            running: true
            property bool applied: false
            property int ticks: 0
            function check(ok, message) { if (!ok) throw new Error(message); }
            onTriggered: {
                try {
                    check(ticks++ < 100, "timed out waiting for fixture charge script");
                    if (applied) {
                        if (Notices.summary !== "Charge limit") return;
                        check(Notices.body.includes("90%"), "successful apply reports 90%");
                        console.log("PASS: battery profile and charge-limit strips");
                        Qt.quit();
                        return;
                    }
                    // Never call accept on a workstation backend, even if run outside tests/run.sh.
                    if (Charge.backend !== "fixture") return;
                    check(Charge.limit === 80 && Charge.usable, "fixture starts at writable 80%");
                    check(detail.rowCount === 3 && detail.selected.action === "profile", "two strips then one reading");
                    detail.horizontal(1);
                    const profile = detail.selected.profile;
                    detail.step(1);
                    check(detail.selected.limit === 60, "down enters charge strip");
                    detail.horizontal(1);
                    check(detail.selected.active && detail.selected.limit === 80, "current threshold marked active");
                    detail.horizontal(1);
                    detail.step(1);
                    check(detail.selected.label === "Draw" && !detail.horizontal(-1), "down from 90% goes straight to reading");
                    detail.step(-1);
                    check(detail.selected.limit === 90, "charge column retained");
                    detail.step(-1);
                    check(detail.selected.profile === profile, "profile column independently retained");

                    detail.query = "full";
                    check(detail.rowCount === 1 && detail.selected.limit === 100, "filter matches Full");
                    detail.query = "limit";
                    detail.horizontal(2);
                    check(detail.selected.limit === 90, "charge-only filtering keeps horizontal navigation");
                    const initialPending = Charge.pending;
                    detail.chargeState = {supported: true, writable: false, limit: 75, presets: Charge.presets};
                    check(detail.hint.includes("Read-only") && detail.selected.title.includes("75%"), "non-preset read-only threshold still visible");
                    detail.accept();
                    check(Charge.pending === initialPending, "read-only activation did not apply");
                    detail.chargeState = {supported: false};
                    check(detail.rowCount === 1 && !detail.strip && detail.selected.value === "Unavailable on this system", "one honest reading instead of controls on unsupported hardware");
                    detail.chargeState = Charge;
                    check(Charge.pending === 100 && detail.selected.limit === 90, "navigation and filtering did not apply");
                    detail.accept();
                    check(Charge.pending === 90, "explicit apply submitted selected charge limit");
                    applied = true;
                } catch (e) {
                    console.log("FAIL: " + e);
                    Qt.quit();
                }
            }
        }
    }
}
