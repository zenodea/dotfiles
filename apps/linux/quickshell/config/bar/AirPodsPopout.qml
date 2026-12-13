import QtQuick
import qs.services
import qs.style
import qs.widgets

Column {
    id: root

    property string heading: ""
    property real level: -1

    readonly property int span: 3 * 74 + 2 * Metrics.sectionSpacing
    readonly property var modes: [["off", "Off"], ["anc", "ANC"], ["transparency", "Hear"], ["adaptive", "Auto"]]

    spacing: Metrics.sectionSpacing

    Row {
        spacing: Metrics.gap + 2

        Icon {
            anchors.verticalCenter: parent.verticalCenter
            text: "\u{f02cb}"
            color: Theme.accent
            font.pixelSize: 22
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            PopoutTitle {
                text: AirPods.model
            }

            PopoutLabel {
                text: root.heading
            }
        }
    }

    PopoutLevel {
        width: root.span
        visible: root.level >= 0
        level: root.level
    }

    PopoutLabel {
        text: AirPods.batteries.length === 0 ? "Reading batteries…" : ""
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: AirPods.batteries.length > 0
        spacing: Metrics.sectionSpacing

        Repeater {
            model: AirPods.batteries

            Gauge {
                id: cell

                required property var modelData

                value: modelData.level / 100
                label: `${modelData.level}%`
                caption: modelData.part.toUpperCase()
                fill: modelData.charging ? Theme.green : modelData.level <= 20 ? Theme.red : Theme.accent

                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    visible: cell.modelData.charging
                    text: "\u{f140b}"
                    color: Theme.green
                    font.pixelSize: 12
                }
            }
        }
    }

    Row {
        visible: AirPods.mode !== ""
        spacing: Metrics.gap

        Repeater {
            model: root.modes

            PillButton {
                required property var modelData

                width: (root.span - 3 * Metrics.gap) / 4
                label: modelData[1]
                active: AirPods.mode === modelData[0]
                onClicked: AirPods.setMode(modelData[0])
            }
        }
    }
}
