pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.style
import qs.widgets

Column {
    id: root

    required property string title
    required property var options
    required property int cursor
    signal picked(int index)

    spacing: Metrics.gap

    SectionHeader { text: root.title }

    Row {
        id: strip

        width: parent.width
        spacing: Metrics.gap

        Repeater {
            model: root.options.length

            Rectangle {
                id: option

                required property int index
                readonly property var mode: root.options[index]
                readonly property bool active: mode?.active ?? false
                enabled: mode?.writable !== false
                readonly property bool focused: root.cursor === index

                width: (strip.width - strip.spacing * (root.options.length - 1)) / Math.max(1, root.options.length)
                height: 40
                radius: Metrics.radius
                color: active ? Theme.alpha(Theme.accent, 0.16) : Theme.alpha(Theme.fg, hover.hovered ? 0.09 : 0.045)
                border.width: focused ? 2 : 1
                border.color: focused ? Theme.accent : Theme.alpha(Theme.fg, 0.13)

                Accessible.role: Accessible.RadioButton
                Accessible.name: mode?.label ?? ""
                Accessible.checkable: true
                Accessible.checked: active
                Accessible.onPressAction: if (enabled) root.picked(index)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    Icon {
                        text: option.mode?.icon ?? ""
                        font.pixelSize: 18
                        color: option.active ? Theme.accent : Theme.muted
                    }

                    Label {
                        Layout.fillWidth: true
                        text: option.mode?.label ?? ""
                        font.pixelSize: 12
                        elide: Text.ElideRight
                        color: option.enabled ? Theme.fgBright : Theme.muted
                    }

                    Label {
                        visible: option.active
                        text: "Active"
                        color: Theme.accent
                        font.bold: true
                    }
                }

                HoverHandler { id: hover }
                TapHandler { onTapped: root.picked(option.index) }
            }
        }
    }
}
