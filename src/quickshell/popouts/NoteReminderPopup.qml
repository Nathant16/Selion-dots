import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../reusables"
import "../"

PanelWindow {
    id: reminderWindow

    screen: NoteReminders.targetScreen || OsdController.screen || Compositor.focusedScreen()

    WlrLayershell.namespace: "note-reminder"
    WlrLayershell.layer: WlrLayer.Overlay
    focusable: false
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    mask: Region {
        item: (reminderWindow.isVisible || bannerContainer.animProgress > 0.001) ? bannerContainer : null
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    function s(val) { return (typeof Scaler !== "undefined") ? Scaler.s(val) : val; }

    readonly property bool isVisible: NoteReminders.bannerVisible && NoteReminders.activeReminder !== null
    readonly property var reminderData: NoteReminders.activeReminder
    readonly property string reminderTitle: reminderData && reminderData.title ? String(reminderData.title) : ""
    readonly property string reminderCaption: I18n.t("quickactions.notes.reminder_banner_label", "Note reminder")
    readonly property string reminderTimeText: (reminderData && reminderData.remindAt) ? NoteReminders.formatTimeOnly(reminderData.remindAt) : ""

    readonly property color alarmColor: Qt.lighter(ThemeBackend.peach, 1.2)

    property int configRevision: 0

    Connections {
        target: (typeof Config !== "undefined") ? Config : null
        function onSettingsLoaded() {
            reminderWindow.configRevision++;
        }
        function onRawSettingsChanged() {
            reminderWindow.configRevision++;
        }
    }

    property var defaultOsdSettings: ({
        "horizontalPosition": 50,
        "verticalPosition": 90,
        "orientation": "horizontal",
        "attachToBar": true
    })

    property var osdSettings: {
        let dummy = configRevision;
        let st = (typeof Config !== "undefined" && Config.rawSettings) ? Config.rawSettings["osd"] : undefined;
        if (st !== undefined && st !== null) return st;
        if (typeof Config !== "undefined" && typeof Config.getSetting === "function") {
            return Config.getSetting("osd", defaultOsdSettings);
        }
        return defaultOsdSettings;
    }

    readonly property string orientation: osdSettings.orientation !== undefined ? osdSettings.orientation : "horizontal"
    readonly property bool isVerticalSetting: orientation === "vertical"
    readonly property bool attachToBar: osdSettings.attachToBar !== undefined ? osdSettings.attachToBar : true
    readonly property real horizontalPosition: osdSettings.horizontalPosition !== undefined ? osdSettings.horizontalPosition : 50
    readonly property real verticalPosition: osdSettings.verticalPosition !== undefined ? osdSettings.verticalPosition : 90

    readonly property string barPosition: SurfaceRegistry.barPosition
    readonly property bool isFullscreen: Compositor.isFullscreenOn(reminderWindow.screen)
    readonly property bool barAutohide: SurfaceRegistry.barAutohide
    readonly property bool isBarEffectivelyHidden: barAutohide || isFullscreen || !SurfaceRegistry.isBarEnabledOnScreen(reminderWindow.screen)
    readonly property bool isSideBar: SurfaceRegistry.isSideBar
    readonly property bool isRightBar: barPosition === "right"
    readonly property bool isBottomBar: barPosition === "bottom"
    readonly property bool isSolid: SurfaceRegistry.isSolidBar || SurfaceRegistry.isFillBar
    readonly property bool isAttached: attachToBar && isSolid && !isBarEffectivelyHidden && !isSideBar && !isVerticalSetting

    readonly property real barHeight: s(SurfaceRegistry.barRawHeight)
    readonly property real cornerRadius: ThemeBackend.borderRadius || s(12)

    TextMetrics {
        id: captionMetrics
        font.family: ThemeBackend.fontFamily
        font.pixelSize: reminderWindow.s(10.5)
        font.weight: Font.Medium
        text: reminderWindow.reminderCaption
    }

    TextMetrics {
        id: titleMetrics
        font.family: ThemeBackend.fontFamily
        font.pixelSize: reminderWindow.s(14.5)
        font.weight: Font.Bold
        text: reminderWindow.reminderTitle
    }

    TextMetrics {
        id: timePillMetrics
        font.family: ThemeBackend.fontFamily
        font.pixelSize: reminderWindow.s(11.5)
        font.weight: Font.Bold
        text: reminderWindow.reminderTimeText
    }

    readonly property real maxBannerWidth: Math.max(s(340), Math.min((reminderWindow.width > 0 ? reminderWindow.width : 1280) * 0.62, s(560)))
    readonly property real iconBoxSize: s(36)
    readonly property real timePillWidth: reminderTimeText !== "" ? (Math.ceil(timePillMetrics.width) + s(20)) : 0
    readonly property real textSideChrome: s(12) + iconBoxSize + s(10) + (timePillWidth > 0 ? (timePillWidth + s(10)) : 0) + s(14)

    readonly property real bannerWidth: Math.max(
        s(336),
        Math.min(maxBannerWidth, textSideChrome + Math.max(Math.ceil(titleMetrics.advanceWidth), Math.ceil(captionMetrics.advanceWidth)) + s(14))
    )

    readonly property real availableTitleWidth: Math.max(s(140), bannerWidth - textSideChrome)

    Text {
        id: titleMeasure
        visible: false
        width: reminderWindow.availableTitleWidth
        text: reminderWindow.reminderTitle
        font.family: ThemeBackend.fontFamily
        font.pixelSize: reminderWindow.s(14.5)
        font.weight: Font.Bold
        wrapMode: Text.WordWrap
        maximumLineCount: 4
    }

    readonly property real bannerHeight: Math.max(
        s(68),
        Math.ceil(titleMeasure.implicitHeight + captionMetrics.height + s(24))
    )
    readonly property real collapsedWidth: s(64)

    readonly property real clampedX: {
        if (isAttached) {
            return (reminderWindow.width - bannerWidth) / 2;
        }
        return (reminderWindow.width - bannerWidth) * (horizontalPosition / 100.0);
    }

    property real osdCollisionShift: {
        if (!OsdController.isVisible) return 0;
        let gap = s(68);
        if (isAttached) {
            return isBottomBar ? -gap : gap;
        }
        return verticalPosition >= 50 ? -gap : gap;
    }

    readonly property real clampedY: {
        if (isAttached) {
            let baseY = isBottomBar ? (reminderWindow.height - barHeight - bannerHeight) : barHeight;
            return baseY + osdCollisionShift;
        }
        let basePos = (reminderWindow.height - bannerHeight) * (verticalPosition / 100.0);
        return Math.max(s(12), Math.min(reminderWindow.height - bannerHeight - s(12), basePos + osdCollisionShift));
    }

    Behavior on osdCollisionShift {
        NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
    }

    visible: isVisible || bannerContainer.animProgress > 0.001

    AttachedSurface {
        kind: "note-reminder"
        visible: bannerContainer.opacity > 0.001 && bannerContainer.width > 0 && bannerContainer.height > 0
        opacity: bannerContainer.opacity
        rects: [{
            x: bannerContainer.x,
            y: bannerContainer.y,
            w: bannerContainer.width,
            h: bannerContainer.height,
            r: [bannerBox.topLeftRadius, bannerBox.topRightRadius, bannerBox.bottomRightRadius, bannerBox.bottomLeftRadius]
        }]
        filletRadius: (reminderWindow.isAttached && reminderWindow.osdCollisionShift === 0 && bannerContainer.dynamicCornerRadius > 0.5) ? bannerContainer.dynamicCornerRadius : 0
        attachTo: (reminderWindow.isAttached && reminderWindow.osdCollisionShift === 0) ? ["bar"] : []
        publishShape: reminderWindow.isAttached && reminderWindow.osdCollisionShift === 0
    }

    Item {
        id: bannerContainer

        property real animProgress: reminderWindow.isVisible ? 1.0 : 0.0
        Behavior on animProgress {
            NumberAnimation {
                id: bannerAnim
                duration: reminderWindow.isVisible ? 450 : 300
                easing.type: reminderWindow.isVisible ? Easing.OutQuint : Easing.InCubic
                onRunningChanged: bannerContainer.syncVisualState()
            }
        }

        function syncVisualState() {
            if (typeof NoteReminders === "undefined") return;
            NoteReminders.hasBannerHost = true;
            NoteReminders.bannerVisualProgress = animProgress;
            NoteReminders.bannerVisualAnimating = bannerAnim.running;
        }

        onAnimProgressChanged: syncVisualState()
        Component.onCompleted: syncVisualState()

        property real dynamicCornerRadius: reminderWindow.isAttached ? Math.max(0, Math.min(reminderWindow.cornerRadius, height)) : 0

        x: reminderWindow.isAttached
            ? reminderWindow.clampedX
            : (reminderWindow.width - width) * (reminderWindow.horizontalPosition / 100.0)

        y: {
            if (reminderWindow.isAttached) {
                if (reminderWindow.isBottomBar) {
                    return (reminderWindow.clampedY + reminderWindow.bannerHeight) - height;
                }
                return reminderWindow.clampedY;
            }
            let rawY = (reminderWindow.height - height) * (reminderWindow.verticalPosition / 100.0) + reminderWindow.osdCollisionShift;
            return Math.max(reminderWindow.s(12), Math.min(reminderWindow.height - height - reminderWindow.s(12), rawY));
        }

        width: reminderWindow.isAttached
            ? reminderWindow.bannerWidth
            : (reminderWindow.collapsedWidth + (reminderWindow.bannerWidth - reminderWindow.collapsedWidth) * animProgress)

        height: reminderWindow.isAttached
            ? (reminderWindow.bannerHeight * animProgress)
            : reminderWindow.bannerHeight

        opacity: reminderWindow.isAttached
            ? ((reminderWindow.isVisible || animProgress > 0.001) ? 1.0 : 0.0)
            : Math.max(0.0, Math.min(1.0, animProgress * 1.5))

        transformOrigin: reminderWindow.isAttached
            ? (reminderWindow.isBottomBar ? Item.Bottom : Item.Top)
            : Item.Center

        scale: bannerMouse.pressed ? 0.985 : (bannerHover.hovered ? 1.015 : 1.0)
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Rectangle {
            id: bannerBox
            anchors.fill: parent
            color: "transparent"
            radius: reminderWindow.cornerRadius
            readonly property bool flatTop: reminderWindow.isAttached && !reminderWindow.isBottomBar && reminderWindow.osdCollisionShift === 0
            readonly property bool flatBottom: reminderWindow.isAttached && reminderWindow.isBottomBar && reminderWindow.osdCollisionShift === 0
            topLeftRadius: flatTop ? 0 : reminderWindow.cornerRadius
            topRightRadius: flatTop ? 0 : reminderWindow.cornerRadius
            bottomLeftRadius: flatBottom ? 0 : reminderWindow.cornerRadius
            bottomRightRadius: flatBottom ? 0 : reminderWindow.cornerRadius
            clip: true

            HoverHandler {
                id: bannerHover
                onHoveredChanged: {
                    if (hovered) NoteReminders.pauseHideTimer();
                    else NoteReminders.resumeHideTimer();
                }
            }

            MouseArea {
                id: bannerMouse
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        NoteReminders.dismissCurrent();
                    } else {
                        NoteReminders.openCalendarTarget(reminderWindow.screen);
                    }
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: reminderWindow.s(12)
                anchors.rightMargin: reminderWindow.s(14)
                opacity: Math.max(0.0, Math.min(1.0, (bannerContainer.animProgress - 0.2) / 0.8))
                spacing: reminderWindow.s(10)
                layoutDirection: I18n.layoutDirection

                Rectangle {
                    Layout.preferredWidth: reminderWindow.iconBoxSize
                    Layout.preferredHeight: reminderWindow.iconBoxSize
                    Layout.alignment: Qt.AlignVCenter
                    radius: reminderWindow.s(9)
                    color: ThemeBackend.surface1

                    Text {
                        anchors.centerIn: parent
                        text: "󰀠"
                        font.family: ThemeBackend.iconFont
                        font.pixelSize: reminderWindow.s(18)
                        color: reminderWindow.alarmColor
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: reminderWindow.s(1)

                    Text {
                        text: reminderWindow.reminderCaption
                        font.family: ThemeBackend.fontFamily
                        font.pixelSize: reminderWindow.s(10.5)
                        font.weight: Font.Medium
                        color: ThemeBackend.subtext0
                        Layout.fillWidth: true
                        horizontalAlignment: I18n.textAlignment
                        elide: Text.ElideRight
                    }

                    Text {
                        text: reminderWindow.reminderTitle
                        font.family: ThemeBackend.fontFamily
                        font.pixelSize: reminderWindow.s(14.5)
                        font.bold: true
                        color: ThemeBackend.text
                        Layout.fillWidth: true
                        horizontalAlignment: I18n.textAlignment
                        wrapMode: Text.WordWrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                    }
                }

                ClickButton {
                    visible: reminderWindow.reminderTimeText !== ""
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredHeight: reminderWindow.s(26)
                    Layout.preferredWidth: implicitWidth
                    cornerRadius: reminderWindow.s(7)
                    horizontalPadding: reminderWindow.s(10)
                    buttonText: reminderWindow.reminderTimeText
                    textFontSize: reminderWindow.s(11.5)
                    accentColor: reminderWindow.alarmColor
                    textColor: ThemeBackend.base
                    onClicked: NoteReminders.openCalendarTarget(reminderWindow.screen)
                }
            }
        }
    }
}
