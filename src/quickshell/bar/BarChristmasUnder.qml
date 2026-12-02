pragma ComponentBehavior: Bound
import QtQuick
import "../"

Item {
    id: decor
    required property var layout
    required property var solidBg
    readonly property var barWin: layout ? layout.barWindow : null

    anchors.fill: solidBg
    visible: !!solidBg && solidBg.visible && Festive.decorations
    enabled: false

    readonly property bool isVertical: layout ? layout.isVertical : false
    readonly property bool barAtBottom: layout ? layout.barAtBottom : false
    readonly property bool barAtRight: layout ? layout.barAtRight : false
    readonly property real u: barWin ? barWin.s(1) : 1
    readonly property bool running: visible && (!barWin || (barWin.visible !== false && barWin.isRevealed))

    readonly property var starSpots: {
        let r = Festive.rng(2519);
        let out = [];
        let count = isVertical ? 8 : 14;
        for (let i = 0; i < count; i++) {
            let mainPos = 0.04 + (i + 0.15 + r() * 0.7) / count * 0.92;
            let crossPos = 0.16 + r() * 0.68;
            out.push({
                fx: isVertical ? crossPos : mainPos,
                fy: isVertical ? mainPos : crossPos,
                size: 3.0 + r() * 3.0,
                period: 1300 + Math.floor(r() * 1900),
                gold: r() > 0.45
            });
        }
        return out;
    }

    Rectangle {
        anchors.fill: parent
        radius: decor.solidBg ? decor.solidBg.radius : 0
        topLeftRadius: decor.solidBg ? decor.solidBg.topLeftRadius : radius
        topRightRadius: decor.solidBg ? decor.solidBg.topRightRadius : radius
        bottomLeftRadius: decor.solidBg ? decor.solidBg.bottomLeftRadius : radius
        bottomRightRadius: decor.solidBg ? decor.solidBg.bottomRightRadius : radius
        clip: true
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: decor.isVertical ? Gradient.Vertical : Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.rgba(Festive.blue.r, Festive.blue.g, Festive.blue.b, 0.07) }
                GradientStop { position: 0.5; color: Qt.rgba(Festive.green.r, Festive.green.g, Festive.green.b, 0.09) }
                GradientStop { position: 1.0; color: Qt.rgba(Festive.red.r, Festive.red.g, Festive.red.b, 0.07) }
            }
        }

        Repeater {
            model: decor.starSpots
            delegate: Item {
                id: starItem
                required property var modelData
                x: decor.width * modelData.fx - width / 2
                y: decor.height * modelData.fy - height / 2
                width: modelData.size * decor.u
                height: width
                property real tw: 0.25

                SequentialAnimation on tw {
                    running: decor.running
                    loops: Animation.Infinite
                    NumberAnimation { to: 1.0; duration: starItem.modelData.period; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 0.22; duration: starItem.modelData.period; easing.type: Easing.InOutSine }
                    PauseAnimation { duration: starItem.modelData.period }
                }

                opacity: 0.28 * tw
                scale: 0.55 + 0.45 * tw
                rotation: 45 * tw

                readonly property color sparkColor: modelData.gold ? Festive.gold : Festive.snow

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width
                    height: Math.max(1, parent.width * 0.2)
                    radius: height / 2
                    color: starItem.sparkColor
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: Math.max(1, parent.width * 0.2)
                    height: parent.height
                    radius: width / 2
                    color: starItem.sparkColor
                }
            }
        }
    }
}
