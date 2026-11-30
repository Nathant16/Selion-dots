import QtQuick
import QtQuick.Layouts
import "../../reusables"
import "../../"
import "NotesFormat.js" as NotesFormat

Item {
    id: root

    property var scaleFunc: null
    function s(val) {
        return typeof scaleFunc === "function" ? scaleFunc(val) : ((typeof Scaler !== "undefined" && Scaler.s) ? Scaler.s(val) : val);
    }

    property string nerdFont: ThemeBackend.iconFont
    property bool drawerOpen: false
    property bool compactOverlayMode: false
    property real remindAtMs: 0
    property bool textInputFocused: false

    readonly property bool isTimeEditing: reminderTimeSelector.isEditing

    signal reminderChanged(real newRemindAtMs)
    signal requestCloseDrawer()

    property bool hasSelectedDate: false
    property int selectedYear: 0
    property int selectedMonth: 0
    property int selectedDay: 0
    property int selectedHour: 0
    property int selectedMinute: 0

    property int monthOffset: 0
    property int targetMonthOffset: 0
    property string targetMonthName: ""
    property real calendarContentOpacity: 1.0
    property real calendarContentOffset: 0.0
    property int calendarAnimDirection: 1
    property int gridDayStamp: -1

    ListModel { id: calendarModel }

    function alpha(color, a) {
        return Qt.rgba(color.r, color.g, color.b, a);
    }

    readonly property int reminderMinuteStep: 1

    function currentNowDate() {
        return (typeof DateTime !== "undefined" && DateTime.now) ? new Date(DateTime.now.getTime()) : new Date();
    }

    function isSameYmd(y1, m1, d1, y2, m2, d2) {
        return y1 === y2 && m1 === m2 && d1 === d2;
    }

    readonly property bool isSelectedDateToday: {
        let _tick = root.gridDayStamp;
        if (!root.hasSelectedDate) return false;
        let n = root.currentNowDate();
        return root.isSameYmd(root.selectedYear, root.selectedMonth, root.selectedDay, n.getFullYear(), n.getMonth(), n.getDate());
    }

    readonly property int todayMinTotalMinutes: {
        let _tick = (typeof DateTime !== "undefined" && DateTime.now) ? DateTime.now.getMinutes() + DateTime.now.getHours() * 60 : 0;
        if (!root.isSelectedDateToday) return 0;
        let step = Math.max(1, root.reminderMinuteStep);
        let res = NotesFormat.computeTodayReminderMinutes(root.currentNowDate(), step);
        return res.rolledTomorrow ? (Math.floor(1439 / step) * step) : res.minMinutes;
    }

    function commitPendingTime() {
        if (typeof reminderTimeSelector.commitPending === "function") {
            reminderTimeSelector.commitPending();
        }
    }

    function syncFromRemindAt(ms) {
        let val = Number(ms || 0);
        if (val > 0) {
            let d = new Date(val);
            let now = root.currentNowDate();
            root.hasSelectedDate = true;
            root.selectedYear = d.getFullYear();
            root.selectedMonth = d.getMonth();
            root.selectedDay = d.getDate();
            root.selectedHour = d.getHours();
            root.selectedMinute = d.getMinutes();

            let offset = (d.getFullYear() - now.getFullYear()) * 12 + (d.getMonth() - now.getMonth());
            root.targetMonthOffset = Math.max(0, offset);
            root.monthOffset = root.targetMonthOffset;
        } else {
            root.hasSelectedDate = false;
            root.selectedYear = 0;
            root.selectedMonth = 0;
            root.selectedDay = 0;
            root.selectedHour = 0;
            root.selectedMinute = 0;
            root.targetMonthOffset = 0;
            root.monthOffset = 0;
        }
        root.updateCalendarGrid();
    }

    function clearReminder() {
        if (calendarTransitionAnim.running) {
            calendarTransitionAnim.stop();
            root.calendarContentOpacity = 1.0;
            root.calendarContentOffset = 0.0;
        }
        root.hasSelectedDate = false;
        root.selectedYear = 0;
        root.selectedMonth = 0;
        root.selectedDay = 0;
        root.selectedHour = 0;
        root.selectedMinute = 0;
        root.targetMonthOffset = 0;
        root.monthOffset = 0;
        root.updateCalendarGrid();
        root.reminderChanged(0);
    }

    function emitSelectedTimestamp() {
        if (!root.hasSelectedDate) return;
        let dt = new Date(root.selectedYear, root.selectedMonth, root.selectedDay, root.selectedHour, root.selectedMinute, 0, 0);
        root.reminderChanged(dt.getTime());
    }

    function selectCalendarCell(year, month, day, monthDelta) {
        let now = root.currentNowDate();
        let todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        let clickedDate = new Date(year, month, day);
        if (clickedDate.getTime() < todayStart.getTime()) return;

        let wasDateSet = root.hasSelectedDate;
        let wasSameDay = wasDateSet && root.isSameYmd(root.selectedYear, root.selectedMonth, root.selectedDay, year, month, day);
        if (wasSameDay) {
            root.clearReminder();
            return;
        }
        let clickedToday = root.isSameYmd(year, month, day, now.getFullYear(), now.getMonth(), now.getDate());
        let step = Math.max(1, root.reminderMinuteStep);
        let maxSlot = Math.floor(1439 / step) * step;
        let todayCalc = NotesFormat.computeTodayReminderMinutes(now, step);

        if (clickedToday && todayCalc.rolledTomorrow) {
            let tomorrow = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1);
            year = tomorrow.getFullYear();
            month = tomorrow.getMonth();
            day = tomorrow.getDate();
            clickedToday = false;
            let tomOffset = (year - now.getFullYear()) * 12 + (month - now.getMonth());
            if (tomOffset > root.targetMonthOffset) {
                root.setMonthOffset(tomOffset);
            }
        } else if (monthDelta !== 0) {
            root.setMonthOffset(root.targetMonthOffset + monthDelta);
        }

        root.hasSelectedDate = true;
        root.selectedYear = year;
        root.selectedMonth = month;
        root.selectedDay = day;

        if (clickedToday) {
            let defMins = todayCalc.defaultMinutes;
            if (!wasSameDay || (root.selectedHour * 60 + root.selectedMinute) < todayCalc.minMinutes) {
                root.selectedHour = Math.floor(defMins / 60);
                root.selectedMinute = defMins % 60;
            }
        } else if (!wasDateSet) {
            let future = new Date(now.getTime() + 15 * 60000);
            let totalM = Math.ceil((future.getHours() * 60 + future.getMinutes()) / step) * step;
            if (totalM >= 1440) totalM = maxSlot;
            root.selectedHour = Math.floor(totalM / 60);
            root.selectedMinute = totalM % 60;
        }

        root.updateCalendarGrid();
        root.emitSelectedTimestamp();
    }

    SequentialAnimation {
        id: calendarTransitionAnim
        ParallelAnimation {
            NumberAnimation { target: root; property: "calendarContentOpacity"; to: 0.0; duration: 200; easing.type: Easing.InSine }
            NumberAnimation { target: root; property: "calendarContentOffset"; to: -root.s(18) * root.calendarAnimDirection; duration: 200; easing.type: Easing.InSine }
        }
        ScriptAction {
            script: {
                root.monthOffset = root.targetMonthOffset;
                root.calendarContentOffset = root.s(18) * root.calendarAnimDirection;
            }
        }
        ParallelAnimation {
            NumberAnimation { target: root; property: "calendarContentOpacity"; to: 1.0; duration: 320; easing.type: Easing.OutQuart }
            NumberAnimation { target: root; property: "calendarContentOffset"; to: 0.0; duration: 320; easing.type: Easing.OutQuart }
        }
    }

    function setMonthOffset(newOffset) {
        let clamped = Math.max(0, newOffset);
        if (clamped === root.targetMonthOffset) return;

        if (calendarTransitionAnim.running) {
            calendarTransitionAnim.stop();
            root.monthOffset = root.targetMonthOffset;
            root.calendarContentOpacity = 1.0;
            root.calendarContentOffset = 0.0;
        }

        root.calendarAnimDirection = clamped > root.targetMonthOffset ? 1 : -1;
        root.targetMonthOffset = clamped;
        calendarTransitionAnim.start();
    }

    function updateCalendarGrid() {
        let now = root.currentNowDate();
        let todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
        let todayY = now.getFullYear();
        let todayM = now.getMonth();
        let todayD = now.getDate();

        let d = new Date(todayY, todayM + root.monthOffset, 1);
        let targetMonth = d.getMonth();
        let targetYear = d.getFullYear();

        let monthLoc = Qt.locale(I18n.qtLocaleName);
        let monthName = monthLoc.standaloneMonthName(targetMonth, Locale.LongFormat);
        root.targetMonthName = monthName.charAt(0).toUpperCase() + monthName.slice(1) + " " + targetYear;

        let firstDay = d.getDay();
        firstDay = (firstDay === 0) ? 6 : firstDay - 1;

        let daysInMonth = new Date(targetYear, targetMonth + 1, 0).getDate();
        let prevBase = new Date(targetYear, targetMonth, 0);
        let prevYear = prevBase.getFullYear();
        let prevMonth = prevBase.getMonth();
        let daysInPrevMonth = prevBase.getDate();

        let nextBase = new Date(targetYear, targetMonth + 1, 1);
        let nextYear = nextBase.getFullYear();
        let nextMonth = nextBase.getMonth();

        calendarModel.clear();

        let isRealCurrentMonth = (targetYear === todayY && targetMonth === todayM);

        for (let i = firstDay - 1; i >= 0; i--) {
            let dayN = daysInPrevMonth - i;
            let cellTs = new Date(prevYear, prevMonth, dayN).getTime();
            calendarModel.append({
                dayNum: String(dayN),
                cellYear: prevYear,
                cellMonth: prevMonth,
                cellDay: dayN,
                monthDelta: -1,
                isCurrentMonth: false,
                isToday: false,
                isPast: cellTs < todayStart
            });
        }

        for (let i = 1; i <= daysInMonth; i++) {
            let cellTs = new Date(targetYear, targetMonth, i).getTime();
            calendarModel.append({
                dayNum: String(i),
                cellYear: targetYear,
                cellMonth: targetMonth,
                cellDay: i,
                monthDelta: 0,
                isCurrentMonth: true,
                isToday: (isRealCurrentMonth && i === todayD),
                isPast: cellTs < todayStart
            });
        }

        let remaining = 42 - calendarModel.count;
        for (let i = 1; i <= remaining; i++) {
            let cellTs = new Date(nextYear, nextMonth, i).getTime();
            calendarModel.append({
                dayNum: String(i),
                cellYear: nextYear,
                cellMonth: nextMonth,
                cellDay: i,
                monthDelta: 1,
                isCurrentMonth: false,
                isToday: false,
                isPast: cellTs < todayStart
            });
        }
    }

    onMonthOffsetChanged: updateCalendarGrid()

    Connections {
        target: typeof I18n !== "undefined" ? I18n : null
        function onLanguageChanged() { root.updateCalendarGrid(); }
    }

    Connections {
        target: typeof DateTime !== "undefined" ? DateTime : null
        function onNowChanged() {
            let d = DateTime.now;
            let stamp = d.getFullYear() * 10000 + d.getMonth() * 100 + d.getDate();
            if (stamp !== root.gridDayStamp) {
                root.gridDayStamp = stamp;
                root.updateCalendarGrid();
            }
        }
    }

    Component.onCompleted: {
        let d = root.currentNowDate();
        root.gridDayStamp = d.getFullYear() * 10000 + d.getMonth() * 100 + d.getDate();
        root.updateCalendarGrid();
    }

    property real timeRevealProgress: root.hasSelectedDate ? 1.0 : 0.0
    Behavior on timeRevealProgress {
        NumberAnimation { duration: 300; easing.type: Easing.OutQuint }
    }

    Rectangle {
        id: drawerCard
        anchors.fill: parent
        radius: ThemeBackend.borderRadius
        color: drawerGlass.active ? "transparent" : root.alpha(ThemeBackend.surface1, ThemeBackend.elementOpacity)
        clip: true

        GlassFill {
            id: drawerGlass
            anchors.fill: parent
            radius: parent.radius
            tintColor: ThemeBackend.surface1
            tintAmount: 0.3
        }

        Item {
            id: drawerContent
            anchors.fill: parent
            anchors.leftMargin: root.s(16)
            anchors.rightMargin: root.s(16)
            anchors.topMargin: root.s(12)
            anchors.bottomMargin: root.s(12)

            readonly property real innerW: Math.max(root.s(160), width)
            readonly property real innerH: Math.max(root.s(220), height)

            // Exact CalendarPopup.qml inner dimensions & proportions (310x350 minus 16/12 margins = 278x326)
            readonly property real timeScaleFactor: Math.min(1.22, Math.max(0.85, (innerH - root.s(120)) / root.s(410)))
            readonly property real timeBlockNaturalH: Math.round(root.s(60) * timeScaleFactor) + root.s(28)

            readonly property real maxCalHForShare: Math.max(root.s(170), innerH - Math.max(timeBlockNaturalH + root.s(72), innerH * 0.36))
            readonly property real calFitScale: Math.min(1.0, innerW / Math.max(1, root.s(278)), maxCalHForShare / Math.max(1, root.s(326)))
            readonly property real calFitW: Math.round(root.s(278) * calFitScale)
            readonly property real calFitH: Math.round(root.s(326) * calFitScale)

            readonly property real remainingSpace: Math.max(0, innerH - calFitH - timeBlockNaturalH)
            readonly property real calCenteredY: Math.max(0, (innerH - calFitH) * 0.5)
            readonly property real calSelectedY: Math.round(Math.min(root.s(42), remainingSpace * 0.20))
            readonly property real timeZoneTopY: calSelectedY + calFitH
            readonly property real timeZoneH: Math.max(timeBlockNaturalH, innerH - timeZoneTopY)

            Item {
                id: calendarBlock
                width: drawerContent.calFitW
                height: drawerContent.calFitH
                anchors.horizontalCenter: parent.horizontalCenter
                y: drawerContent.calCenteredY + (drawerContent.calSelectedY - drawerContent.calCenteredY) * root.timeRevealProgress

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.bottomMargin: root.s(14)
                        layoutDirection: I18n.layoutDirection

                        IconButton {
                            Layout.preferredWidth: root.s(28)
                            Layout.preferredHeight: root.s(28)
                            size: root.s(28)
                            cornerRadius: root.s(8)
                            iconFont: root.nerdFont
                            buttonIcon: "󰃭"
                            iconFontSize: root.s(14)
                            accentColor: ThemeBackend.surface0
                            textColor: ThemeBackend.text
                            opacity: root.targetMonthOffset !== 0 ? 1.0 : 0.0
                            visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: 250 } }
                            onClicked: { if (root.targetMonthOffset !== 0) root.setMonthOffset(0) }
                        }

                        IconButton {
                            Layout.preferredWidth: root.s(28)
                            Layout.preferredHeight: root.s(28)
                            size: root.s(28)
                            cornerRadius: root.s(8)
                            iconFont: root.nerdFont
                            buttonIcon: I18n.rtl ? "" : ""
                            iconFontSize: root.s(14)
                            accentColor: ThemeBackend.surface0
                            textColor: root.targetMonthOffset > 0 ? ThemeBackend.text : ThemeBackend.overlay0
                            opacity: root.targetMonthOffset > 0 ? 1.0 : 0.35
                            enabled: root.targetMonthOffset > 0
                            onClicked: root.setMonthOffset(root.targetMonthOffset - 1)
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: root.s(28)
                            clip: true

                            Text {
                                anchors.fill: parent
                                text: root.targetMonthName.toUpperCase()
                                font.family: ThemeBackend.fontFamily
                                font.weight: Font.Black
                                font.pixelSize: root.s(14)
                                fontSizeMode: Text.Fit
                                minimumPixelSize: root.s(8)
                                color: ThemeBackend.text
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter

                                opacity: root.calendarContentOpacity
                                transform: Translate { x: root.calendarContentOffset }
                            }
                        }

                        IconButton {
                            Layout.preferredWidth: root.s(28)
                            Layout.preferredHeight: root.s(28)
                            size: root.s(28)
                            cornerRadius: root.s(8)
                            iconFont: root.nerdFont
                            buttonIcon: I18n.rtl ? "" : ""
                            iconFontSize: root.s(14)
                            accentColor: ThemeBackend.surface0
                            textColor: ThemeBackend.text
                            onClicked: root.setMonthOffset(root.targetMonthOffset + 1)
                        }

                        CloseButton {
                            visible: root.compactOverlayMode
                            Layout.preferredWidth: root.s(28)
                            Layout.preferredHeight: root.s(28)
                            size: root.s(28)
                            cornerRadius: root.s(8)
                            iconFont: root.nerdFont
                            iconFontSize: root.s(14)
                            textColor: ThemeBackend.text
                            accentColor: ThemeBackend.surface0
                            onClicked: root.requestCloseDrawer()
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.bottomMargin: root.s(4)
                        layoutDirection: I18n.layoutDirection

                        Repeater {
                            model: [
                                I18n.t("calendar.days.mo"),
                                I18n.t("calendar.days.tu"),
                                I18n.t("calendar.days.we"),
                                I18n.t("calendar.days.th"),
                                I18n.t("calendar.days.fr"),
                                I18n.t("calendar.days.sa"),
                                I18n.t("calendar.days.su")
                            ]
                            Text {
                                required property string modelData
                                Layout.fillWidth: true
                                text: modelData
                                font.family: ThemeBackend.fontFamily
                                font.weight: Font.Black
                                font.pixelSize: root.s(11.5)
                                color: ThemeBackend.overlay0
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        opacity: root.calendarContentOpacity

                        Item {
                            anchors.fill: parent
                            transform: Translate { x: root.calendarContentOffset }

                            GridLayout {
                                anchors.fill: parent
                                columns: 7
                                rowSpacing: root.s(2)
                                columnSpacing: root.s(3)
                                layoutDirection: I18n.layoutDirection

                                Repeater {
                                    model: calendarModel
                                    delegate: CalendarDayCell {
                                        required property string dayNum
                                        required property int cellYear
                                        required property int cellMonth
                                        required property int cellDay
                                        required property int monthDelta
                                        required property bool isCurrentMonth
                                        required property bool isToday
                                        required property bool isPast

                                        readonly property bool isSelected: root.hasSelectedDate
                                            && root.selectedYear === cellYear
                                            && root.selectedMonth === cellMonth
                                            && root.selectedDay === cellDay

                                        dotYear: cellYear
                                        dotMonth: cellMonth
                                        dotDay: cellDay
                                        cellCurrentMonth: isCurrentMonth
                                        cellHighlighted: isSelected
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        enabled: !isPast
                                        opacity: isPast ? 0.28 : 1.0
                                        buttonText: dayNum
                                        textFontSize: root.s(11.5)
                                        cornerRadius: root.s(5)
                                        horizontalPadding: 0
                                        accentColor: isSelected
                                            ? ThemeBackend.mauve
                                            : (isToday ? ThemeBackend.surface2 : ((ThemeBackend.liquidGlass && !isCurrentMonth) ? ThemeBackend.surface0 : "transparent"))
                                        glassTintScale: isSelected ? 2.6 : (isToday ? 1.8 : 1.0)
                                        textColor: isSelected
                                            ? (ThemeBackend.liquidGlass ? ThemeBackend.text : ThemeBackend.base)
                                            : (ThemeBackend.liquidGlass
                                                ? (isCurrentMonth ? ThemeBackend.text : ThemeBackend.subtext0)
                                                : (isToday ? ThemeBackend.mauve : (isCurrentMonth ? ThemeBackend.text : ThemeBackend.surface0)))
                                        onClicked: root.selectCalendarCell(cellYear, cellMonth, cellDay, monthDelta)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Item {
                id: timeHalfWrap
                x: 0
                y: drawerContent.timeZoneTopY
                width: parent.width
                height: drawerContent.timeZoneH
                visible: root.timeRevealProgress > 0.001
                opacity: Math.max(0.0, (root.timeRevealProgress - 0.15) / 0.85)
                transform: Translate { y: root.s(16) * (1.0 - root.timeRevealProgress) }

                ColumnLayout {
                    anchors.centerIn: parent
                    width: parent.width
                    spacing: root.s(12)

                    Text {
                        text: I18n.t("quickactions.notes.reminder_time_label", "Time")
                        color: ThemeBackend.subtext0
                        font.family: ThemeBackend.fontFamily
                        font.pixelSize: root.s(12)
                        font.weight: Font.Bold
                        Layout.alignment: Qt.AlignHCenter
                    }

                    TimeSelector {
                        id: reminderTimeSelector
                        Layout.alignment: Qt.AlignHCenter
                        showSeconds: false
                        minuteStep: Math.max(1, root.reminderMinuteStep)
                        maxHours: 23
                        minTotalMinutes: root.todayMinTotalMinutes
                        maxTotalMinutes: Math.floor(1439 / Math.max(1, root.reminderMinuteStep)) * Math.max(1, root.reminderMinuteStep)
                        scaleMultiplier: (typeof Scaler !== "undefined" ? Scaler.uiScale : 1.0) * drawerContent.timeScaleFactor
                        valueMs: (root.selectedHour * 3600 + root.selectedMinute * 60) * 1000
                        isActive: root.drawerOpen && root.hasSelectedDate && !root.textInputFocused
                        isWidgetVisible: root.drawerOpen && root.hasSelectedDate
                        iconFont: root.nerdFont
                        baseColor: root.alpha(ThemeBackend.surface0, ThemeBackend.elementOpacity)
                        accentColor: ThemeBackend.mauve
                        textColor: ThemeBackend.text
                        subTextColor: ThemeBackend.subtext0
                        borderColor: root.alpha(ThemeBackend.surface1, 0.5)
                        activeTextColor: ThemeBackend.mantle

                        function updateFromMs(newMs) {
                            let h = Math.floor(newMs / 3600000);
                            let m = Math.floor((newMs % 3600000) / 60000);
                            if (h !== root.selectedHour || m !== root.selectedMinute) {
                                root.selectedHour = h;
                                root.selectedMinute = m;
                                root.emitSelectedTimestamp();
                            }
                        }

                        onValueEditedImmediate: function(newMs) { updateFromMs(newMs); }
                        onValueChanged: function(newMs) { updateFromMs(newMs); }
                    }
                }
            }
        }
    }
}
