import QtQuick
import QtQuick.Layouts

Item {
    id: root
    Layout.fillWidth: true
    clip: true

    property bool allowed: true
    property bool open: true
    property var row: null

    property real openProgress: (allowed && open) ? 1 : 0
    visible: allowed && openProgress > 0.001
    implicitHeight: (row ? row.implicitHeight : 0) * openProgress
    Layout.preferredHeight: implicitHeight
    Layout.minimumHeight: 0
    Layout.maximumHeight: implicitHeight

    Behavior on openProgress {
        NumberAnimation { duration: 250; easing.type: Easing.InOutCubic }
    }
}
