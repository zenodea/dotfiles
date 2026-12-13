pragma ComponentBehavior: Bound

import QtQuick
import qs.launcher
import qs.providers
import qs.services
import qs.style
import qs.widgets
import "fuzzy.js" as Fuzzy

Rectangle {
    id: root

    required property PaletteModel model

    readonly property alias input: input
    readonly property int headerHeight: 48
    readonly property int labelHeight: 30
    readonly property int rowHeight: 40
    readonly property int cardHeight: 96
    readonly property int footerHeight: 34
    readonly property int rows: 8
    readonly property int pad: 14
    readonly property int fullHeight: headerHeight + labelHeight + rows * rowHeight + 6 + footerHeight + Metrics.borderWidth * 4
    readonly property color line: Theme.alpha(Theme.fg, 0.15)
    readonly property var blank: ({
            title: "",
            sub: "",
            tag: "",
            image: "",
            glyph: "",
            card: false,
            swatch: null,
            face: "",
            meter: -1,
            tint: "",
            lit: false,
            mark: "",
            positions: []
        })

    readonly property bool themePage: model.gridProvider?.id === "themes"
    property bool lightThemes: false
    readonly property var results: themePage ? model.results.filter(e => e.item?.light === lightThemes) : model.results
    readonly property var resultView: model.gridPage ? grid : list
    readonly property bool notesPage: model.scope?.notes === true
    readonly property bool workspacePage: model.scope?.workspaces === true
    readonly property bool calendarPage: model.scope?.calendar === true
    readonly property string toolPage: model.scope?.page ?? ""
    readonly property bool appPage: !!(model.monitorPage || model.settingsPage || notesPage || workspacePage || calendarPage || toolPage)
    readonly property var pageItem: notesPage ? notesBody.item : pageBody.item
    readonly property var current: {
        const entry = results[resultView.currentIndex];
        return entry?.item?.kind === "blank" ? null : entry ?? null;
    }
    readonly property var actions: current ? model.actions(current) : []
    readonly property var runner: model.scope?.showing ? model.scope : null
    property bool acting: false
    property string homeSelection: ""

    signal dismissed
    signal activated(var entry, var action)
    signal workspaceFocusRequested(string command)

    function reset(): void {
        acting = false;
        input.text = "";
        selectFirst();
    }

    function selectFirst(): void {
        homeSelection = "";
        resultView.currentIndex = results.findIndex(e => e.item?.kind !== "blank");
        resultView.positionViewAtBeginning();
    }

    function selectTheme(base: string): void {
        const index = results.findIndex(e => e.item.base === base);
        if (index < 0) {
            selectFirst();
            return;
        }
        grid.currentIndex = index;
        grid.positionViewAtIndex(index, GridView.Contain);
    }

    function switchThemeMode(): void {
        const family = current?.item.base ?? "";
        lightThemes = !lightThemes;
        selectTheme(family);
    }

    function step(by: int): void {
        if (runner) {
            pane.scroll(by * rowHeight);
            return;
        }
        if (pageItem) {
            pageItem.step?.(by);
            return;
        }
        if (model.gridPage && !acting) {
            if (Math.abs(by) === 1)
                grid.step(by > 0 ? "down" : "up");
            else
                grid.page(Math.sign(by));
            return;
        }
        const view = acting ? menu : list;
        if (view.count) {
            view.currentIndex = Math.max(0, Math.min(view.count - 1, view.currentIndex + by));
            if (view === list && !model.scope && !model.query.trim()) homeSelection = current?.key ?? "";
        }
    }

    function accept(): void {
        if (pageItem) {
            pageItem.accept?.();
            return;
        }
        if (runner) {
            runner.copy();
            return;
        }
        const action = actions[acting ? menu.currentIndex : 0];
        if (current && action)
            activated(current, action);
    }

    function sync(): void {
        const wanted = model.gridPage ? 0 : results.length;
        if (slots.count > wanted)
            slots.remove(wanted, slots.count - wanted);
        while (slots.count < wanted)
            slots.append({
                slot: slots.count
            });
        // A new urgent result must not change what Enter opens after the user has moved.
        if (homeSelection && !model.scope && !model.query.trim()) {
            const index = results.findIndex(r => r.key === homeSelection);
            if (index >= 0) list.currentIndex = index;
            else { homeSelection = ""; acting = false; }
        }
        if (list.currentIndex >= wanted || (list.currentIndex < 0 && wanted))
            list.currentIndex = wanted ? 0 : -1;
    }

    width: 720
    height: fullHeight
    color: Theme.alpha(Theme.bg, 0.8)
    radius: Metrics.frameRadius
    border.width: Metrics.borderWidth
    border.color: line

    onResultsChanged: sync()
    onVisibleChanged: if (!visible && model?.scope === AskProvider) model.scope = null
    onActingChanged: {
        menu.currentIndex = 0;
        if (acting && !model.scope && !model.query.trim()) homeSelection = current?.key ?? "";
    }
    Component.onCompleted: sync()

    Connections {
        target: root.model

        function onScopeChanged(): void {
            root.lightThemes = false;
            root.reset();
            const destination = root.model.scope;
            if (destination !== AskProvider && AskProvider.showing) AskProvider.dismiss();
            if (destination?.clipboardId) Qt.callLater(() => {
                if (root.visible && root.model.scope === destination) notesBody.item?.importClip(destination.clipboardId);
            });
            if (root.themePage)
                root.selectTheme(root.model.results.find(e => e.item?.current)?.item.base ?? "");
            else if (root.model.gridPage)
                grid.selectCurrent();
        }
    }

    ListModel {
        id: slots
    }

    component Key: Rectangle {
        property alias text: keyLabel.text

        width: keyLabel.implicitWidth + 12
        height: 18
        color: "transparent"
        border.width: Metrics.borderWidth
        border.color: Theme.alpha(Theme.fg, 0.25)

        Label {
            id: keyLabel

            anchors.centerIn: parent
        }
    }

    component Hint: Row {
        property alias key: hintKey.text
        property alias text: hintLabel.text

        spacing: 6

        Key {
            id: hintKey
        }

        Label {
            id: hintLabel

            anchors.verticalCenter: parent.verticalCenter
            color: Theme.muted
        }
    }

    Column {
        id: column

        x: Metrics.borderWidth
        y: Metrics.borderWidth
        width: parent.width - Metrics.borderWidth * 2

        Item {
            width: parent.width
            height: root.headerHeight

            Icon {
                x: root.pad
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{f0349}"
                color: Theme.muted
                font.pixelSize: Metrics.iconSize
            }

            Rectangle {
                id: chip

                visible: root.model.scope !== null
                x: root.pad + Metrics.iconSize + 12
                anchors.verticalCenter: parent.verticalCenter
                width: visible ? chipLabel.implicitWidth + 16 : 0
                height: 22
                color: Theme.alpha(Theme.fg, 0.1)
                border.width: Metrics.borderWidth
                border.color: Theme.alpha(Theme.fg, 0.25)

                Label {
                    id: chipLabel

                    anchors.centerIn: parent
                    text: root.model.scope?.pageCommand ?? root.model.scope?.label ?? ""
                    color: Theme.fgBright
                }
            }

            TextInput {
                id: input

                enabled: !root.notesPage
                readOnly: root.model.scope === ClipboardProvider.clearPage
                x: chip.x + (chip.visible ? chip.width + 10 : 0)
                width: escapeKey.x - x - 12
                height: parent.height
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.fgBright
                font.family: Theme.fontMono
                font.pixelSize: 15
                selectionColor: Theme.alpha(Theme.accent, 0.35)
                selectedTextColor: Theme.fgBright
                clip: true

                onTextChanged: {
                    const target = root.model.scope ? null : root.model.prefixed(text.charAt(0));
                    if (target) {
                        const rest = text.slice(1);
                        root.model.scope = target;
                        input.text = rest;
                        return;
                    }
                    if (root.runner)
                        root.runner.dismiss();
                    root.acting = false;
                    root.model.query = text;
                    root.selectFirst();
                }

                Keys.onEscapePressed: {
                    if (root.acting)
                        root.acting = false;
                    else if (root.model.scope === AskProvider)
                        root.model.scope = null;
                    else if (root.runner?.running)
                        root.runner.stop();
                    else if (root.runner)
                        root.runner.dismiss();
                    else if (root.model.scope) {
                        if (!root.pageItem?.back?.()) root.model.scope = null;
                    }
                    else
                        root.dismissed();
                }
                Keys.onDownPressed: root.step(1)
                Keys.onUpPressed: root.step(-1)
                function enter(modifiers): void {
                    if ((modifiers & Qt.AltModifier) && root.toolPage === "tray") root.pageItem?.alternate();
                    else root.accept();
                }
                Keys.onReturnPressed: event => enter(event.modifiers)
                Keys.onEnterPressed: event => enter(event.modifiers)
                Keys.onTabPressed: {
                    if (root.themePage)
                        root.switchThemeMode();
                    else
                        root.acting = !root.runner && !root.acting && root.actions.length > 1;
                }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Delete && event.modifiers === Qt.ControlModifier && root.model.scope === ClipboardProvider) {
                        root.model.scope = ClipboardProvider.clearPage;
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Delete && root.toolPage === "notifications" && (event.modifiers === Qt.ControlModifier || (!text && event.modifiers === Qt.NoModifier))) {
                        root.pageItem?.dismissSelected();
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Backspace && text === "" && root.model.scope) {
                        if (!root.pageItem?.back?.()) root.model.scope = null;
                        event.accepted = true;
                        return;
                    }
                    if (root.calendarPage && !text && event.modifiers === Qt.NoModifier && [Qt.Key_Home, Qt.Key_PageUp, Qt.Key_PageDown].includes(event.key)) {
                        if (event.key === Qt.Key_Home) root.pageItem.today();
                        else root.pageItem.moveMonth(event.key === Qt.Key_PageUp ? -1 : 1);
                        event.accepted = true;
                        return;
                    }
                    if (!root.acting && (root.model.gridPage || typeof root.pageItem?.horizontal === "function")) {
                        const left = (event.modifiers === Qt.NoModifier && event.key === Qt.Key_Left) || (event.modifiers === Qt.ControlModifier && event.key === Qt.Key_H);
                        const right = (event.modifiers === Qt.NoModifier && event.key === Qt.Key_Right) || (event.modifiers === Qt.ControlModifier && event.key === Qt.Key_L);
                        if (left || right) {
                            if (root.model.gridPage) {
                                grid.step(left ? "left" : "right");
                                event.accepted = true;
                            } else if (root.pageItem?.horizontal) {
                                event.accepted = root.pageItem.horizontal(left ? -1 : 1) !== false;
                            }
                            return;
                        }
                    }
                    if (!(event.modifiers & Qt.ControlModifier))
                        return;
                    const steps = {
                        [Qt.Key_J]: 1,
                        [Qt.Key_N]: 1,
                        [Qt.Key_K]: -1,
                        [Qt.Key_P]: -1,
                        [Qt.Key_D]: root.rows,
                        [Qt.Key_U]: -root.rows
                    };
                    if (!steps[event.key])
                        return;
                    root.step(steps[event.key]);
                    event.accepted = true;
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: input.text === ""
                    text: root.model.scope ? root.model.scope.hint ?? `Search ${root.model.scope.label.toLowerCase()}…` : "Search apps, commands, themes…"
                    color: Theme.alpha(Theme.muted, 0.7)
                    font: input.font
                }
            }

            Key {
                id: escapeKey

                x: parent.width - width - root.pad
                anchors.verticalCenter: parent.verticalCenter
                text: root.model.scope?.pageCommand ? "Esc  Back" : "Esc"
            }
        }

        Rectangle {
            width: parent.width
            height: Metrics.borderWidth
            color: root.line
            DividerGlide { visible: root.runner === AskProvider && AskProvider.running }
        }

        Item {
            width: parent.width
            height: root.labelHeight

            Label {
                x: root.pad
                y: 10
                text: {
                    if (root.toolPage) return root.model.scope.label.toUpperCase();
                    if (root.calendarPage) return "DATE & TIME";
                    if (root.workspacePage) return "WORKSPACES";
                    if (root.notesPage) return root.pageItem?.editing ? "EDIT NOTE" : "NOTES";
                    if (root.model.settingsPage) return "SETTINGS";
                    if (root.model.monitorPage) return "LIVE MONITOR";
                    if (root.runner === AskProvider) return "ANSWER";
                    if (root.runner) return "OUTPUT";
                    if (root.model.scope === ClipboardProvider.clearPage) return "CONFIRM CLEAR";
                    if (root.themePage) return (root.lightThemes ? "LIGHT THEMES" : "NIGHT THEMES") + (root.results.length ? "" : "  ·  NO MATCHES");
                    if (!root.results.length) return root.model.scope?.live && input.text.trim().length < 2 ? "START TYPING" : "NO RESULTS";
                    if (input.text.trim()) return "RESULTS";
                    if (root.model.scope?.pageCommand) return `ALL ${root.model.scope.label.toUpperCase()}`;
                    return root.model.scope ? "RECENT" : "SUGGESTED";
                }
                color: Theme.muted
                font.letterSpacing: 1
            }
        }

        Item {
            width: parent.width
            height: root.rows * root.rowHeight
            visible: root.model.gridPage

            Row {
                id: fontHead
                visible: grid.mode === "fonts"
                width: parent.width
                height: visible ? 20 : 0
                Repeater {
                    model: ["MONO", "TEXT"]
                    Label {
                        required property string modelData
                        width: fontHead.width / 2
                        leftPadding: 10
                        text: modelData
                        color: Theme.muted
                        font.letterSpacing: 1
                    }
                }
            }

            ResultGrid {
                id: grid

                y: fontHead.height
                width: parent.width
                height: parent.height - y
                mode: root.model.gridProvider?.id ?? ""
                flow: GridView.FlowLeftToRight
                cellWidth: Math.floor(width / (mode === "fonts" ? 2 : 3))
                results: root.model.gridPage ? root.results.map(r => r.item) : []
                interactive: !root.acting
                onActivated: {
                    root.acting = false;
                    root.accept();
                }
            }
        }

        // Keep a failed save recoverable if the user closes and reopens Notes.
        Loader {
            id: notesBody

            width: parent.width
            height: root.rows * root.rowHeight
            visible: root.notesPage
            active: false
            onVisibleChanged: if (visible) active = true
            sourceComponent: NotesPage {
                onBackRequested: {
                    root.model.scope = null;
                    input.forceActiveFocus();
                }
            }
        }

        Loader {
            id: pageBody

            width: parent.width
            height: root.rows * root.rowHeight
            active: root.visible && root.appPage && !root.notesPage
            visible: active
            sourceComponent: root.toolPage ? ({media: mediaApp, display: displayApp, tray: trayApp, notifications: notificationsApp})[root.toolPage] : root.calendarPage ? calendarApp : root.workspacePage ? workspaceApp : root.model.settingsPage ? settingsApp : root.model.monitorPage === "system-detail" ? detailApp : root.model.monitorPage === "network" ? networkApp : computeApp

            Component {
                id: displayApp
                DisplayPage { query: root.model.query }
            }
            Component {
                id: notificationsApp
                NotificationsPage { query: root.model.query; onDismissed: root.dismissed() }
            }
            Component {
                id: trayApp
                SystemTrayPage {
                    query: root.model.query
                    onClearSearch: input.text = ""
                    onDismissed: root.dismissed()
                }
            }
            Component {
                id: mediaApp
                NowPlayingPage { query: root.model.query; onClearSearch: input.text = "" }
            }
            Component {
                id: calendarApp
                CalendarPage {
                    now: CommandProvider.now
                    query: root.model.query
                    onClearSearch: input.text = ""
                }
            }
            Component {
                id: workspaceApp
                WorkspacePage {
                    query: root.model.query
                    onFocusRequested: command => root.workspaceFocusRequested(command)
                }
            }
            Component {
                id: settingsApp
                SettingsPage {
                    page: root.model.settingsPage
                    query: root.model.query
                    onRequestSearchFocus: input.forceActiveFocus()
                    onClearSearch: {
                        input.text = "";
                        input.forceActiveFocus();
                    }
                }
            }
            Component {
                id: detailApp
                SystemDetailPage {
                    page: root.model.scope?.id ?? ""
                    query: root.model.query
                }
            }

            Component {
                id: networkApp
                NetworkPage { query: root.model.query }
            }
            Component {
                id: computeApp
                ComputePage {
                    page: root.model.monitorPage
                    query: root.model.query
                }
            }
        }

        Binding {
            target: Monitor
            property: "palettePage"
            value: pageBody.active ? root.model.monitorPage : ""
        }

        ListView {
            id: list

            width: parent.width
            height: root.rows * root.rowHeight
            visible: !root.runner && !root.model.gridPage && !root.appPage
            model: slots
            clip: true
            currentIndex: -1
            keyNavigationEnabled: false
            boundsBehavior: Flickable.StopAtBounds
            interactive: !root.acting
            highlightFollowsCurrentItem: true
            highlightMoveDuration: 60
            highlightMoveVelocity: -1
            highlightResizeDuration: 0
            highlight: Marker {}

            Momentum {}

            delegate: Item {
                id: row

                required property int index

                readonly property var entry: root.results[index] ?? root.blank
                readonly property bool selected: list.currentIndex === index

                width: list.width
                height: entry.card ? root.cardHeight : root.rowHeight

                Row {
                    visible: row.entry.card
                    anchors.centerIn: parent
                    spacing: 28

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, 230)
                        text: row.entry.sub
                        color: Theme.fg
                        font.pixelSize: 22
                        elide: Text.ElideRight
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "→"
                        color: Theme.accent
                        font.pixelSize: 20
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, 260)
                        text: row.entry.title
                        color: Theme.fgBright
                        font.pixelSize: 22
                        font.bold: true
                        elide: Text.ElideRight
                    }
                }

                Image {
                    id: picture

                    x: root.pad
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !row.entry.card && row.entry.image !== "" && status !== Image.Error
                    source: row.entry.image
                    width: 20
                    height: 20
                    sourceSize.width: 40
                    sourceSize.height: 40
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }

                Rectangle {
                    x: root.pad + 1
                    anchors.verticalCenter: parent.verticalCenter
                    visible: row.entry.swatch !== null
                    width: 18
                    height: 18
                    color: row.entry.swatch?.[0] ?? "transparent"
                    border.width: Metrics.borderWidth
                    border.color: Theme.alpha(Theme.fg, 0.3)

                    Rectangle {
                        anchors.centerIn: parent
                        width: 8
                        height: 8
                        color: row.entry.swatch?.[1] ?? "transparent"
                    }
                }

                Label {
                    x: root.pad - 2
                    width: 24
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignHCenter
                    visible: row.entry.mark !== ""
                    text: row.entry.mark
                    color: row.selected ? Theme.fgBright : Theme.fg
                    font.pixelSize: 17
                }

                Label {
                    x: root.pad
                    width: 20
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignHCenter
                    visible: row.entry.face !== ""
                    text: "Aa"
                    color: row.selected ? Theme.fgBright : Theme.fg
                    font.family: row.entry.face || Theme.fontMono
                    font.pixelSize: 13
                }

                Icon {
                    x: root.pad
                    width: 20
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignHCenter
                    visible: !row.entry.card && !picture.visible && row.entry.swatch === null && row.entry.face === "" && row.entry.mark === ""
                    text: row.entry.glyph ?? ""
                    color: row.selected ? Theme.fgBright : Theme.muted
                    font.pixelSize: Metrics.iconSize
                }

                Label {
                    id: title

                    visible: !row.entry.card
                    x: root.pad + 32
                    width: Math.min(implicitWidth, Math.max(0, (meter.visible ? meter.x : tag.x) - x - 12))
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.StyledText
                    text: Fuzzy.marked(row.entry.title, row.entry.positions, Theme.accent) + (row.entry.preview ? ` (${Fuzzy.safe(row.entry.preview)})` : "")
                    maximumLineCount: 1
                    color: row.selected ? Theme.fgBright : Theme.fg
                    font.pixelSize: Metrics.fontSize
                    elide: Text.ElideRight
                }

                Label {
                    visible: !row.entry.card && width > 0
                    x: title.x + title.width + 8
                    width: Math.max(0, (meter.visible ? meter.x : tag.x) - x - 12)
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.entry.sub
                    textFormat: Text.PlainText
                    color: Theme.muted
                    font.pixelSize: Metrics.fontSize
                    elide: Text.ElideRight
                }

                Label {
                    id: tag

                    x: parent.width - width - root.pad
                    y: row.entry.card ? 10 : (parent.height - height) / 2
                    text: row.entry.tag
                    color: row.entry.lit ? Theme.accent : Theme.muted
                }

                Rectangle {
                    id: meter

                    visible: !row.entry.card && row.entry.meter >= 0
                    x: parent.width - root.pad - 150
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    height: 4
                    color: Theme.alpha(Theme.fg, 0.15)

                    Rectangle {
                        width: Math.round(parent.width * Math.max(0, Math.min(1, row.entry.meter)))
                        height: parent.height
                        color: row.entry.tint || Theme.accent
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        list.currentIndex = row.index;
                        root.acting = false;
                        root.accept();
                    }
                }
            }
        }

        OutputPane {
            id: pane

            width: parent.width
            height: root.rows * root.rowHeight
            visible: root.runner !== null
            runner: root.runner
        }

        Item {
            width: parent.width
            height: 6
        }

        Rectangle {
            width: parent.width
            height: Metrics.borderWidth
            color: root.line
        }

        Item {
            width: parent.width
            height: root.footerHeight

            Label {
                x: root.pad
                anchors.verticalCenter: parent.verticalCenter
                visible: root.runner !== null
                text: {
                    if (root.runner === AskProvider) return AskProvider.running ? "Asking Claude…" : AskProvider.failed ? "Ask failed" : "Claude";
                    if (root.runner !== RunProvider) return "";
                    return RunProvider.running ? "Running…" : `Exit ${RunProvider.code} · ${RunProvider.took.toFixed(1)}s · ${RunProvider.lines} ${RunProvider.lines === 1 ? "line" : "lines"}`;
                }
                color: (root.runner === AskProvider ? AskProvider.failed : root.runner && !root.runner.running && root.runner.code !== 0) ? Theme.red : Theme.muted
            }

            Row {
                x: parent.width - width - root.pad
                anchors.verticalCenter: parent.verticalCenter
                spacing: 16
                visible: root.runner !== null

                Hint {
                    key: "↵"
                    visible: root.runner !== AskProvider || AskProvider.canCopy && Tools.has("wl-copy")
                    text: root.runner === AskProvider ? "Copy answer" : "Copy output"
                    Accessible.role: Accessible.Button
                    Accessible.name: text
                    Accessible.onPressAction: root.runner?.copy()
                    TapHandler { onTapped: root.runner?.copy() }
                }

                Hint {
                    key: "Esc"
                    text: root.runner?.running ? "Stop" : "Back"
                }
            }

            Row {
                x: root.pad
                anchors.verticalCenter: parent.verticalCenter
                spacing: 16
                visible: !root.runner && !root.model.scope && input.text === ""

                Repeater {
                    model: root.model.prefixes

                    Hint {
                        required property var modelData

                        key: modelData.key
                        text: modelData.label
                    }
                }
            }

            Hint {
                anchors.centerIn: parent
                visible: root.model.scope === ClipboardProvider
                key: "Ctrl Del"
                text: "Clear history…"
                Accessible.role: Accessible.Button
                Accessible.name: text
                Accessible.onPressAction: root.model.scope = ClipboardProvider.clearPage
                TapHandler { onTapped: root.model.scope = ClipboardProvider.clearPage }
            }

            Label {
                x: root.pad
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.runner && (root.model.scope !== null || input.text !== "")
                text: {
                    if (root.appPage) return root.pageItem?.hint ?? "";
                    if (root.model.gridPage) {
                        const count = root.results.filter(e => e.item.kind !== "blank").length;
                        return `${count} ${count === 1 ? "result" : "results"}   ·   Ctrl H/J/K/L to move`;
                    }
                    return root.results.length === 1 ? "1 result" : `${root.results.length}${root.results.length >= root.model.limit ? "+" : ""} results`;
                }
                color: Theme.muted
            }

            Row {
                x: parent.width - width - root.pad
                anchors.verticalCenter: parent.verticalCenter
                spacing: 16
                visible: (root.current !== null || root.themePage) && !root.runner

                Hint {
                    visible: root.current !== null
                    key: "↵"
                    text: root.actions[root.acting ? menu.currentIndex : 0]?.label ?? ""
                }

                Hint {
                    visible: root.themePage || root.actions.length > 1
                    key: "Tab"
                    text: root.themePage ? (root.lightThemes ? "Night" : "Light") : "Actions"
                }
            }
        }
    }

    Rectangle {
        visible: root.acting
        x: parent.width - width - 10
        y: Math.max(root.headerHeight + 8, parent.height - height - root.footerHeight - 10)
        width: 300
        height: menuColumn.height + Metrics.borderWidth * 2
        color: Theme.surface
        radius: Metrics.frameRadius
        border.width: Metrics.borderWidth
        border.color: Theme.alpha(Theme.fg, 0.25)

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: menuColumn

            x: Metrics.borderWidth
            y: Metrics.borderWidth
            width: parent.width - Metrics.borderWidth * 2

            Item {
                width: parent.width
                height: root.labelHeight

                Label {
                    x: 12
                    y: 10
                    width: parent.width - 24
                    text: (root.current?.title ?? "").toUpperCase()
                    color: Theme.muted
                    font.letterSpacing: 1
                    elide: Text.ElideRight
                }
            }

            ListView {
                id: menu

                width: parent.width
                height: Math.min(count, 7) * 36
                model: root.actions
                clip: true
                keyNavigationEnabled: false
                boundsBehavior: Flickable.StopAtBounds
                highlightFollowsCurrentItem: true
                highlightMoveDuration: 60
                highlightMoveVelocity: -1
                highlightResizeDuration: 0
                highlight: Marker {}

                delegate: Item {
                    id: choice

                    required property int index
                    required property var modelData

                    width: menu.width
                    height: 36

                    Label {
                        x: 12
                        width: parent.width - 24
                        anchors.verticalCenter: parent.verticalCenter
                        text: choice.modelData.label
                        color: menu.currentIndex === choice.index ? Theme.fgBright : Theme.fg
                        font.pixelSize: Metrics.fontSize
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            menu.currentIndex = choice.index;
                            root.accept();
                        }
                    }
                }
            }
        }
    }
}
