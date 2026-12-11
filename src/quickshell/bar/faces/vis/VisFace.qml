import QtQuick
import QtQuick.Window
import "../../../reusables"
import "../../../"
import "../../"

BarFaceBase {
    id: root

    readonly property color moduleAccent: themeAccent("vis")

    property bool showLayout: isPreview || !barWindow || barWindow.isStartupReady
    property bool isVisVisible: moduleActive && showLayout && root.visible
    property bool isFaceVisible: showLayout
    readonly property bool shouldSubscribe: isVisVisible

    property int barCount: {
        if (widget && widget !== root && widget.barCount !== undefined) return widget.barCount;
        if (module && module.barCount !== undefined) return module.barCount;
        let dummy = configRevision;
        if (typeof Config !== "undefined" && Config.rawSettings) {
            let bs = Config.rawSettings.bar || {};
            if (bs.visBarCount !== undefined) return Math.max(4, Math.min(64, bs.visBarCount));
            if (!isVertical && bs.vis && bs.vis.barCount !== undefined) return Math.max(4, Math.min(64, bs.vis.barCount));
            if (!isVertical && bs.visBars !== undefined) return Math.max(4, Math.min(64, bs.visBars));
        }
        return isVertical ? 12 : 16;
    }

    property string visAlignment: {
        if (widget && widget !== root && widget.visAlignment !== undefined) return widget.visAlignment;
        if (module && module.visAlignment !== undefined) return module.visAlignment;
        let dummy = configRevision;
        if (typeof Config !== "undefined" && Config.rawSettings) {
            let bs = Config.rawSettings.bar || {};
            if (bs.visAlignment) return bs.visAlignment;
            if (!isVertical && bs.vis && bs.vis.alignment) return bs.vis.alignment;
        }
        return "center";
    }

    property bool visContinuous: {
        if (widget && widget !== root && widget.visContinuous !== undefined) return widget.visContinuous;
        if (module && module.visContinuous !== undefined) return module.visContinuous;
        let dummy = configRevision;
        if (typeof Config !== "undefined" && Config.rawSettings) {
            let bs = Config.rawSettings.bar || {};
            if (bs.visContinuous !== undefined) return Boolean(bs.visContinuous);
            if (!isVertical && bs.vis && bs.vis.continuous !== undefined) return Boolean(bs.vis.continuous);
            if (!isVertical && bs.visStyle !== undefined) return bs.visStyle === "continuous";
        }
        return false;
    }

    SubscriptionGate {
        id: spectrumGate
        target: Spectrum
        wanted: root.shouldSubscribe
    }

    Connections {
        target: (!isPreview && barWindow) ? barWindow : null
        function onIsStartupReadyChanged() {
            if (barWindow && barWindow.isStartupReady) {
                root.showLayout = true;
            }
        }
    }

    Component.onCompleted: {
        if (!barWindow || barWindow.isStartupReady) {
            root.showLayout = true;
        }
    }

    property int sampleCount: Math.max(16, Math.min(128, root.barCount * 2))

    readonly property real barThickness: isVertical ? s(root.isCompact ? 3 : 4) : s(root.isCompact ? 4 : 5)
    readonly property real barSp: s(root.isCompact ? 3 : 4)
    readonly property real contentLength: root.barCount * barThickness + Math.max(0, root.barCount - 1) * barSp
    readonly property real padding: isVertical ? s(root.isCompact ? 18 : 22) : s(root.isCompact ? 20 : 24)

    property real targetLength: (moduleActive && contentLength > 0) ? (contentLength + padding) : 0

    readonly property real crossSize: s(root.isCompact ? 24 : 32)
    implicitWidth: isVertical ? crossSize : targetLength
    implicitHeight: isVertical ? targetLength : crossSize

    Timer {
        running: root.moduleActive && barWindow && !root.showLayout
        interval: 100
        onTriggered: {
            if (barWindow && barWindow.isStartupReady) {
                root.showLayout = true;
            }
        }
    }

    readonly property color visBaseAccent: root.isCompact ? Qt.lighter(root.moduleAccent, 1.08) : root.moduleAccent
    readonly property color visFestiveAccent: Qt.tint(Qt.lighter(root.visBaseAccent, 1.12), Qt.alpha(Festive.cream, 0.28))

    property real visSparkle: 0.0
    SequentialAnimation on visSparkle {
        running: Festive.decorations && !root.isPreview && root.moduleActive && root.isFaceVisible
        loops: Animation.Infinite
        NumberAnimation { from: 0.0; to: 1.0; duration: 1800; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1.0; to: 0.0; duration: 1800; easing.type: Easing.InOutSine }
    }

    Repeater {
        model: Festive.decorations ? 3 : 0
        Item {
            required property int index
            readonly property real px: index === 0 ? 0.14 : (index === 1 ? 0.54 : 0.88)
            readonly property real py: index === 0 ? 0.22 : (index === 1 ? 0.78 : 0.28)
            readonly property real phase: Math.sin((root.visSparkle + index * 0.33) * Math.PI * 2)
            x: root.isVertical ? (parent.width - width) * py : parent.width * px - width / 2
            y: root.isVertical ? parent.height * px - height / 2 : (parent.height - height) * py
            width: root.s(4)
            height: width
            opacity: 0.28 + 0.55 * (0.5 + 0.5 * phase)
            scale: 0.75 + 0.3 * (0.5 + 0.5 * phase)

            Rectangle {
                anchors.centerIn: parent
                width: parent.width
                height: Math.max(1, root.s(0.9))
                radius: height / 2
                color: index === 1 ? Festive.gold : Festive.snow
            }
            Rectangle {
                anchors.centerIn: parent
                width: Math.max(1, root.s(0.9))
                height: parent.height
                radius: width / 2
                color: index === 1 ? Festive.gold : Festive.snow
            }
        }
    }

    Visualizer {
        width: root.isVertical ? Math.max(14, root.width - root.s(8)) : root.contentLength
        height: root.isVertical ? root.contentLength : Math.max(14, root.height - root.s(8))
        anchors.centerIn: parent
        vertical: root.isVertical
        active: spectrumGate.active
        continuous: root.visContinuous
        alignment: (root.visAlignment === "top" || root.visAlignment === "left")
            ? "start"
            : ((root.visAlignment === "bottom" || root.visAlignment === "right") ? "end" : "center")
        count: root.visContinuous ? root.sampleCount : root.barCount
        color: Festive.decorations ? root.visFestiveAccent : root.visBaseAccent
        previewDemo: root.isPreview

        mirrored: root.visContinuous
        curve: root.visContinuous ? 1.25 : 1.4
        interpolate: root.visContinuous
        threshold: root.visContinuous ? 0.03 : 0.04
        gamma: root.visContinuous ? 1.15 : 1.25
        rise: root.visContinuous ? 0.25 : 0.5
        fall: root.visContinuous ? 0.12 : 0.5

        maxLength: root.visContinuous ? (root.isVertical ? width : height) - 2 : (root.isVertical ? width : height)
        spacing: root.barSp
        minLength: root.s(root.isCompact ? 3 : 4)
        opacityBase: 0.45
        opacityRange: 0.55
        opacity: root.visContinuous ? 0.55 + Math.min(0.45, energy * 0.75) : 1.0
    }
}
