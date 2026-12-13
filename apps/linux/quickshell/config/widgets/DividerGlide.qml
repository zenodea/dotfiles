import QtQuick
import qs.style

// An overlay, not a progress bar: the parent owns the wait state and its label.
Rectangle {
    id: root

    readonly property bool reducedMotion: (Qt.styleHints.accessibility?.motionPreference ?? -1) === Qt.ReducedMotion
    anchors.bottom: parent.bottom
    width: parent.width
    height: 2
    clip: true
    color: reducedMotion ? Theme.alpha(Theme.accent, 0.5) : "transparent"

    Rectangle {
        id: glint
        visible: !root.reducedMotion
        width: root.width / 4
        height: parent.height
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Theme.alpha(Theme.accent, 0) }
            GradientStop { position: 0.62; color: Theme.accent }
            GradientStop { position: 1; color: Theme.alpha(Theme.accent, 0) }
        }
        XAnimator on x {
            from: -glint.width
            to: root.width
            duration: 2800
            loops: Animation.Infinite
            running: glint.visible && root.width > 0 && !!root.Window.window?.visible
        }
    }
}
