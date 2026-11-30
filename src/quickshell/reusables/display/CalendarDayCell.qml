import QtQuick
import "../../"
import "../"

ClickButton {
    id: dayCell

    property int dotYear: 0
    property int dotMonth: 0
    property int dotDay: 0
    property bool cellCurrentMonth: true
    property bool cellHighlighted: false

    property color dotActiveColor: ThemeBackend.mauve
    property color dotFiredColor: ThemeBackend.overlay1
    property color dotOnAccentColor: ThemeBackend.base

    readonly property var reminderInfo: {
        let map = (typeof NoteReminders !== "undefined") ? NoteReminders.reminderDaysMap : null;
        if (!map || dayCell.dotYear <= 0) return null;
        return map[dayCell.dotYear + "-" + dayCell.dotMonth + "-" + dayCell.dotDay] || null;
    }
    readonly property bool hasReminders: Boolean(reminderInfo && reminderInfo.total > 0)
    readonly property bool hasActiveReminders: Boolean(reminderInfo && reminderInfo.active > 0)
    readonly property real dotSize: Math.max(4, Math.round(height * 0.12))

    Rectangle {
        visible: dayCell.hasReminders
        width: dayCell.dotSize
        height: dayCell.dotSize
        radius: width / 2
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.max(2, Math.round(parent.height * 0.10))
        color: (dayCell.cellHighlighted && !ThemeBackend.liquidGlass)
            ? dayCell.dotOnAccentColor
            : (dayCell.hasActiveReminders ? dayCell.dotActiveColor : dayCell.dotFiredColor)
        opacity: dayCell.hasActiveReminders
            ? (dayCell.cellCurrentMonth ? 1.0 : 0.65)
            : (dayCell.cellCurrentMonth ? 0.68 : 0.42)
        z: 2
    }
}
