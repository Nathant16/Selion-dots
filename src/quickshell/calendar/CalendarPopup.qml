import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import "../"
import "../reusables"
import "../quickactions/actions"
import "../bar/faces/christmas"

    Item {
        id: window
        visible: false
        focus: true

        property bool _destroyed: false
        Component.onDestruction: _destroyed = true

        readonly property var activeNotesItem: bodyLoader.item ? bodyLoader.item.notesItem : null
        property var pendingPreviewNote: null

    function s(val) {
        return Scaler.s(val);
    }

    property bool vertical: false

    implicitWidth: vertical ? window.s(380) : window.s(1360)
    implicitHeight: vertical ? window.s(980) : window.s(510)

    readonly property real panelRadius: Math.min(ThemeBackend.borderRadius, window.s(28))
    readonly property real calendarCardRadius: Math.min(ThemeBackend.borderRadius, window.s(26))
    readonly property real calendarNavRadius: Math.max(window.s(8), calendarCardRadius - window.s(12))
    property color backgroundColor: Qt.alpha(ThemeBackend.base, ThemeBackend.elementOpacity)
    property real cornerTopLeft: panelRadius
    property real cornerTopRight: panelRadius
    property real cornerBottomLeft: panelRadius
    property real cornerBottomRight: panelRadius

    readonly property bool isNotesEditingOrFocused: Boolean(
        window.hasSelectedDate
        && window.activeNotesItem
        && (window.activeNotesItem.isEditing || window.activeNotesItem.hasInputFocus)
    )

    Shortcut {
        sequence: "Left"
        enabled: window.visible && !window.isNotesEditingOrFocused
        onActivated: {
            if (bodyLoader.item && bodyLoader.item.calendarHovered) {
                window.setMonthOffset(window.targetMonthOffset - 1);
            } else {
                window.setWeatherView(window.targetWeatherView - 1);
            }
        }
    }

    Shortcut {
        sequence: "Right"
        enabled: window.visible && !window.isNotesEditingOrFocused
        onActivated: {
            if (bodyLoader.item && bodyLoader.item.calendarHovered) {
                window.setMonthOffset(window.targetMonthOffset + 1);
            } else {
                window.setWeatherView(window.targetWeatherView + 1);
            }
        }
    }

    readonly property color base: ThemeBackend.base
    readonly property color mantle: ThemeBackend.mantle
    readonly property color crust: ThemeBackend.crust
    readonly property color text: ThemeBackend.text
    readonly property color subtext1: ThemeBackend.subtext1
    readonly property color subtext0: ThemeBackend.subtext0
    readonly property color overlay2: ThemeBackend.overlay2
    readonly property color overlay1: ThemeBackend.overlay1
    readonly property color overlay0: ThemeBackend.overlay0
    readonly property color surface2: ThemeBackend.surface2
    readonly property color surface1: ThemeBackend.surface1
    readonly property color surface0: ThemeBackend.surface0

    readonly property color mauve: ThemeBackend.mauve
    readonly property color pink: ThemeBackend.pink
    readonly property color blue: ThemeBackend.blue
    readonly property color sapphire: ThemeBackend.sapphire
    readonly property color peach: ThemeBackend.peach
    readonly property color yellow: ThemeBackend.yellow
    readonly property color teal: ThemeBackend.teal
    readonly property color green: ThemeBackend.green
    readonly property color red: ThemeBackend.red

    readonly property string scriptsDir: Caching.qsDir + "/calendar"

    property int currentHour: DateTime.now.getHours()
    property int currentMinute: DateTime.now.getMinutes()

    function syncClockParts() {
        let n = DateTime.now;
        let h = n.getHours();
        let m = n.getMinutes();
        if (h !== window.currentHour) window.currentHour = h;
        if (m !== window.currentMinute) window.currentMinute = m;
    }

    readonly property color timeColor: {
        let h = window.currentHour;
        if (h >= 5 && h < 12) return window.peach;
        if (h >= 12 && h < 17) return window.sapphire;
        if (h >= 17 && h < 21) return window.mauve;
        return window.blue;
    }

    readonly property color timeAccent: {
        let h = window.currentHour;
        if (h >= 5 && h < 12) return window.yellow;
        if (h >= 12 && h < 17) return window.teal;
        if (h >= 17 && h < 21) return window.pink;
        return window.mauve;
    }

    readonly property color textAccent: Qt.tint(window.timeAccent, Qt.alpha(window.text, 0.35))

    property bool startupComplete: false
    property real introMain: 0
    property real introAmbient: 0
    property real introClock: 0
    property real introCalendar: 0
    property real introWeather: 0

    property bool hasSelectedDate: false
    property int selectedYear: 0
    property int selectedMonth: 0
    property int selectedDay: 0
    property real clockHideProgress: 0.0
    property real notesRevealProgress: 0.0
    property real notesSwitchOpacity: 1.0
    readonly property real effectiveClockProgress: window.introClock * (1.0 - window.clockHideProgress)

    readonly property string selectedDateDisplayTitle: {
        if (window.selectedYear <= 0) return "";
        let _lang = I18n.currentLang;
        let d = new Date(window.selectedYear, window.selectedMonth, window.selectedDay);
        let loc = Qt.locale(I18n.qtLocaleName);
        let sameYear = window.selectedYear === window.currentTime.getFullYear();
        let pat = I18n.t("datetime.full_date");
        if (!pat || pat === "datetime.full_date") {
            pat = sameYear ? "dddd, d MMMM" : "d MMM yyyy";
        }
        let formatted = d.toLocaleDateString(loc, pat);
        if (!formatted || formatted.trim() === "") {
            formatted = Qt.formatDate(d, "yyyy-MM-dd");
        }
        formatted = formatted.trim();
        formatted = formatted.charAt(0).toUpperCase() + formatted.slice(1);
        if (!sameYear && formatted.indexOf(String(window.selectedYear)) === -1) {
            formatted += " " + window.selectedYear;
        }
        return formatted;
    }

    function flushNotesBeforeClose() {
        let notes = window.activeNotesItem;
        if (notes) notes.flushPendingEdit();
    }

    function handleEscape() {
        let notes = window.activeNotesItem;
        if (window.hasSelectedDate && notes) {
            if (notes.handleEscape()) {
                return true;
            }
            window.clearSelectedDate();
            return true;
        }
        return false;
    }

    function clearSelectedDate() {
        let notes = window.activeNotesItem;
        if (notes) {
            notes.flushPendingEdit();
            notes.clearSelection();
        }
        if (!window.hasSelectedDate) return;
        window.hasSelectedDate = false;
        clockToNotesAnim.stop();
        notesDateSwitchAnim.stop();
        window.notesSwitchOpacity = 1.0;
        notesToClockAnim.restart();
    }

    function selectCalendarDate(year, month, day, monthDelta) {
        let notes = window.activeNotesItem;
        if (window.hasSelectedDate
            && window.selectedYear === year
            && window.selectedMonth === month
            && window.selectedDay === day) {
            if (notes && notes.isEditing && !notes.isMarkdownPreview) {
                return;
            }
            if (notes && notes.isEditing && notes.isMarkdownPreview) {
                notes.flushPendingEdit();
                notes.resetViewImmediate();
                return;
            }
            window.clearSelectedDate();
            return;
        }

        let wasOpen = window.hasSelectedDate;
        let isEditing = Boolean(notes && notes.isEditing && !notes.isMarkdownPreview);

        if (isEditing) {
            notes.setEditingDate(year, month, day);
            window.selectedYear = year;
            window.selectedMonth = month;
            window.selectedDay = day;
            window.hasSelectedDate = true;
            if (monthDelta !== 0) {
                window.setMonthOffset(window.targetMonthOffset + monthDelta);
            }
            return;
        }

        if (notes) {
            notes.flushPendingEdit();
            notes.resetViewImmediate();
        }

        window.selectedYear = year;
        window.selectedMonth = month;
        window.selectedDay = day;
        window.hasSelectedDate = true;

        if (monthDelta !== 0) {
            window.setMonthOffset(window.targetMonthOffset + monthDelta);
        }

        if (!wasOpen) {
            notesToClockAnim.stop();
            notesDateSwitchAnim.stop();
            window.notesSwitchOpacity = 1.0;
            clockToNotesAnim.restart();
        } else {
            notesDateSwitchAnim.restart();
        }
    }

    function openNoteDirectly(note) {
        if (!note) return;
        let notes = window.activeNotesItem;
        if (typeof NoteReminders !== "undefined" && note.id) {
            let latest = NoteReminders.getNoteById(note.id);
            if (latest) note = latest;
        }
        if (notes
            && notes.isEditing && notes.isMarkdownPreview
            && notes.editingNoteId === note.id
            && window.hasSelectedDate) {
            return;
        }

        let ts = (note.remindAt && Number(note.remindAt) > 0)
            ? Number(note.remindAt)
            : (Number(note.updatedAt || note.createdAt) || Date.now());
        let d = new Date(ts);
        let y = d.getFullYear();
        let m = d.getMonth();
        let day = d.getDate();

        let baseDate = window.currentTime || new Date();
        let neededOffset = (y - baseDate.getFullYear()) * 12 + (m - baseDate.getMonth());
        if (neededOffset !== window.targetMonthOffset) {
            window.setMonthOffset(neededOffset);
        }

        let wasOpen = window.hasSelectedDate;
        window.selectedYear = y;
        window.selectedMonth = m;
        window.selectedDay = day;
        window.hasSelectedDate = true;

        if (!window.startupComplete) {
            window.clockHideProgress = 1.0;
            window.notesRevealProgress = 1.0;
            window.notesSwitchOpacity = 1.0;
        } else if (!wasOpen) {
            notesToClockAnim.stop();
            notesDateSwitchAnim.stop();
            window.notesSwitchOpacity = 1.0;
            clockToNotesAnim.restart();
        } else {
            notesDateSwitchAnim.restart();
        }

        if (notes) {
            notes.openNoteInPreview(note);
        } else {
            window.pendingPreviewNote = note;
        }
    }

    function checkPendingTargetNote() {
        if (typeof NoteReminders !== "undefined" && NoteReminders.pendingTargetNote) {
            let target = NoteReminders.pendingTargetNote;
            NoteReminders.pendingTargetNote = null;
            window.openNoteDirectly(target);
        }
    }

    property var exitCallback: null

    function startExit(onFinished) {
        let notes = window.activeNotesItem;
        if (notes) notes.flushPendingEdit();
        introAnim.stop();
        clockToNotesAnim.stop();
        notesToClockAnim.stop();
        notesDateSwitchAnim.stop();
        exitCallback = onFinished;
        exitAnim.restart();
    }

    function resetAndPlayIntro() {
        exitAnim.stop();
        clockToNotesAnim.stop();
        notesToClockAnim.stop();
        notesDateSwitchAnim.stop();
        let notes = window.activeNotesItem;
        if (notes) notes.resetViewImmediate();
        window.hasSelectedDate = false;
        window.selectedYear = 0;
        window.selectedMonth = 0;
        window.selectedDay = 0;
        window.clockHideProgress = 0.0;
        window.notesRevealProgress = 0.0;
        window.notesSwitchOpacity = 1.0;
        startupComplete = false;
        introMain = 0;
        introAmbient = 0;
        introClock = 0;
        introCalendar = 0;
        introWeather = 0;
        transitionSpin = 0.0;
        transitionScale = 1.0;
        weatherContentOpacity = 1.0;
        weatherContentOffset = 0.0;
        calendarContentOpacity = 1.0;
        calendarContentOffset = 0.0;
        introAnim.restart();
    }

    Connections {
        target: (typeof NoteReminders !== "undefined") ? NoteReminders : null
        function onRequestOpenNote(note, targetScreen) {
            if (window.visible) {
                window.openNoteDirectly(note);
            }
        }
    }

    onVisibleChanged: {
        if (visible) {
            syncClockParts();
            forceActiveFocus();
            window.gridDay = DateTime.now.getDate();
            updateCalendarGrid();
            Weather.refresh(false);
            resetAndPlayIntro();
            window.checkPendingTargetNote();
        } else {
            let notes = window.activeNotesItem;
            if (notes) {
                notes.flushPendingEdit();
                notes.resetViewImmediate();
            }
            window.pendingPreviewNote = null;
            introAnim.stop();
            exitAnim.stop();
            clockToNotesAnim.stop();
            notesToClockAnim.stop();
            notesDateSwitchAnim.stop();
            weatherTransitionAnim.stop();
            calendarTransitionAnim.stop();
            pulseReset.stop();
            secondPulse = 1.0;
            window.hasSelectedDate = false;
            window.selectedYear = 0;
            window.selectedMonth = 0;
            window.selectedDay = 0;
            window.clockHideProgress = 0.0;
            window.notesRevealProgress = 0.0;
            window.notesSwitchOpacity = 1.0;
            startupComplete = false;
            introMain = 0;
            introAmbient = 0;
            introClock = 0;
            introCalendar = 0;
            introWeather = 0;
            transitionSpin = 0.0;
            transitionScale = 1.0;
            weatherContentOpacity = 1.0;
            weatherContentOffset = 0.0;
            calendarContentOpacity = 1.0;
            calendarContentOffset = 0.0;
            Qt.callLater(function() {
                if (!window._destroyed && !window.visible) gc();
            });
        }
    }

    SequentialAnimation {
        id: introAnim
        running: false

        PauseAnimation { duration: 20 }

        ParallelAnimation {
            NumberAnimation { target: window; property: "introMain"; from: 0; to: 1.0; duration: 800; easing.type: Easing.OutQuart }

            SequentialAnimation {
                PauseAnimation { duration: 150 }
                NumberAnimation { target: window; property: "introAmbient"; from: 0; to: 1.0; duration: 1000; easing.type: Easing.OutSine }
            }

            SequentialAnimation {
                PauseAnimation { duration: 250 }
                NumberAnimation { target: window; property: "introClock"; from: 0; to: 1.0; duration: 900; easing.type: Easing.OutBack; easing.overshoot: 1.15 }
            }

            SequentialAnimation {
                PauseAnimation { duration: 400 }
                NumberAnimation { target: window; property: "introCalendar"; from: 0; to: 1.0; duration: 850; easing.type: Easing.OutQuint }
            }

            SequentialAnimation {
                PauseAnimation { duration: 400 }
                NumberAnimation { target: window; property: "introWeather"; from: 0; to: 1.0; duration: 850; easing.type: Easing.OutQuint }
            }
        }
        ScriptAction { script: window.startupComplete = true }
    }

    SequentialAnimation {
        id: exitAnim
        running: false
        ParallelAnimation {
            NumberAnimation { target: window; property: "introWeather"; to: 0; duration: 150; easing.type: Easing.InCubic }
            NumberAnimation { target: window; property: "introCalendar"; to: 0; duration: 150; easing.type: Easing.InCubic }
            SequentialAnimation {
                PauseAnimation { duration: 30 }
                NumberAnimation { target: window; property: "introClock"; to: 0; duration: 160; easing.type: Easing.InBack }
                NumberAnimation { target: window; property: "introAmbient"; to: 0; duration: 150; easing.type: Easing.InQuad }
            }
            SequentialAnimation {
                PauseAnimation { duration: 50 }
                NumberAnimation { target: window; property: "introMain"; to: 0; duration: 150; easing.type: Easing.InQuart }
            }
        }
        ScriptAction {
            script: {
                if (window.exitCallback) {
                    let cb = window.exitCallback;
                    window.exitCallback = null;
                    cb();
                }
            }
        }
    }

    ParallelAnimation {
        id: clockToNotesAnim
        running: false

        NumberAnimation {
            target: window
            property: "clockHideProgress"
            to: 1.0
            duration: 340
            easing.type: Easing.InBack
            easing.overshoot: 1.15
        }

        SequentialAnimation {
            PauseAnimation { duration: 170 }
            NumberAnimation {
                target: window
                property: "notesRevealProgress"
                to: 1.0
                duration: 420
                easing.type: Easing.OutBack
                easing.overshoot: 1.08
            }
        }
    }

    SequentialAnimation {
        id: notesToClockAnim
        running: false

        ParallelAnimation {
            NumberAnimation {
                target: window
                property: "notesRevealProgress"
                to: 0.0
                duration: 240
                easing.type: Easing.InBack
                easing.overshoot: 1.1
            }

            SequentialAnimation {
                PauseAnimation { duration: 130 }
                NumberAnimation {
                    target: window
                    property: "clockHideProgress"
                    to: 0.0
                    duration: 600
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.15
                }
            }
        }

        ScriptAction {
            script: {
                if (!window.hasSelectedDate) {
                    window.selectedYear = 0;
                    window.selectedMonth = 0;
                    window.selectedDay = 0;
                    let notes = window.activeNotesItem;
                    if (notes) notes.resetViewImmediate();
                }
            }
        }
    }

    SequentialAnimation {
        id: notesDateSwitchAnim
        running: false
        NumberAnimation { target: window; property: "notesSwitchOpacity"; from: 0.35; to: 1.0; duration: 180; easing.type: Easing.OutCubic }
    }

    property real globalOrbitOffset: 0
    NumberAnimation on globalOrbitOffset {
        from: 0; to: -360; duration: 60000; loops: Animation.Infinite; running: window.visible
    }

    property real globalOscPhase: 0
    NumberAnimation on globalOscPhase {
        from: 0; to: Math.PI * 2; duration: 9000; loops: Animation.Infinite; running: window.visible
    }

    property var currentTime: DateTime.now
    property real currentEpoch: currentTime.getTime() / 1000

    property real secondPulse: 1.0
    NumberAnimation on secondPulse {
        id: pulseReset
        to: 1.0; duration: 600; easing.type: Easing.OutQuint; running: false
    }

    property int gridDay: -1

    Connections {
        target: DateTime
        enabled: window.visible
        function onNowChanged() {
            window.syncClockParts();
            window.secondPulse = 1.02;
            pulseReset.start();

            let day = DateTime.now.getDate();
            if (day !== window.gridDay) {
                window.gridDay = day;
                window.updateCalendarGrid();
            }
        }
    }

    property var weatherData: Weather.data
    readonly property var forecastList: (window.weatherData && window.weatherData.forecast) ? window.weatherData.forecast : []
    readonly property bool weatherOffline: !!(window.weatherData && window.weatherData.offline)

    readonly property real rangeMin: {
        let list = window.forecastList;
        let v = Infinity;
        for (let i = 0; i < Math.min(5, list.length); i++) {
            let n = Number(list[i].min);
            if (!isNaN(n) && n < v) v = n;
        }
        return v;
    }

    readonly property real rangeMax: {
        let list = window.forecastList;
        let v = -Infinity;
        for (let i = 0; i < Math.min(5, list.length); i++) {
            let n = Number(list[i].max);
            if (!isNaN(n) && n > v) v = n;
        }
        return v;
    }

    property int weatherView: 0
    property color activeWeatherHex: {
        if (!window.weatherData) return window.mauve;
        if (window.weatherView === 0 && window.weatherData.current_hex) return window.weatherData.current_hex;
        if (window.weatherData.forecast && window.weatherData.forecast[window.weatherView]) return window.weatherData.forecast[window.weatherView].hex;
        return window.mauve;
    }

    property int targetWeatherView: 0
    property real weatherContentOpacity: 1.0
    property real weatherContentOffset: 0.0
    property int weatherAnimDirection: 1

    property real transitionSpin: 0.0
    property real transitionScale: 1.0

    property real targetTemp: {
        if (!window.weatherData || window.weatherData.offline) return 0;
        if (window.targetWeatherView === 0 && window.weatherData.current_temp !== undefined) {
            return Number(window.weatherData.current_temp);
        }
        if (window.weatherData.forecast && window.weatherData.forecast[window.targetWeatherView]) {
            return Number(window.weatherData.forecast[window.targetWeatherView].max);
        }
        return 0;
    }

    property real displayedTemp: targetTemp

    Behavior on displayedTemp {
        enabled: window.visible
        NumberAnimation {
            id: tempAnim
            duration: 800
            easing.type: Easing.OutQuart
        }
    }

    property bool isTempAnimating: tempAnim.running
    property color tempGlowColor: {
        if (!isTempAnimating || !window.startupComplete) return window.text;
        if (window.targetTemp > window.displayedTemp) return window.red;
        if (window.targetTemp < window.displayedTemp) return window.blue;
        return window.text;
    }

    SequentialAnimation {
        id: weatherTransitionAnim
        ParallelAnimation {
            NumberAnimation { target: window; property: "weatherContentOpacity"; to: 0.0; duration: 250; easing.type: Easing.InSine }
            NumberAnimation { target: window; property: "weatherContentOffset"; to: -window.s(40) * weatherAnimDirection; duration: 250; easing.type: Easing.InSine }
            NumberAnimation { target: window; property: "transitionSpin"; to: 180 * weatherAnimDirection; duration: 250; easing.type: Easing.InBack }
            NumberAnimation { target: window; property: "transitionScale"; to: 0.8; duration: 250; easing.type: Easing.InCubic }
        }
        ScriptAction {
            script: {
                window.weatherView = window.targetWeatherView;
                window.weatherContentOffset = window.s(40) * weatherAnimDirection;
                window.transitionSpin = -180 * weatherAnimDirection;
            }
        }
        ParallelAnimation {
            NumberAnimation { target: window; property: "weatherContentOpacity"; to: 1.0; duration: 400; easing.type: Easing.OutQuart }
            NumberAnimation { target: window; property: "weatherContentOffset"; to: 0.0; duration: 400; easing.type: Easing.OutQuart }
            NumberAnimation { target: window; property: "transitionSpin"; to: 0.0; duration: 600; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
            NumberAnimation { target: window; property: "transitionScale"; to: 1.0; duration: 500; easing.type: Easing.OutBack }
        }
    }

    function setWeatherView(idx) {
        if (idx < 0 || idx > 4 || !window.weatherData) return;
        if (idx === window.targetWeatherView) return;

        if (weatherTransitionAnim.running) {
            weatherTransitionAnim.stop();
            window.weatherView = window.targetWeatherView;
            window.transitionSpin = 0.0;
            window.transitionScale = 1.0;
            window.weatherContentOpacity = 1.0;
            window.weatherContentOffset = 0.0;
        }

        window.weatherAnimDirection = idx > window.weatherView ? 1 : -1;
        window.targetWeatherView = idx;
        weatherTransitionAnim.start();
    }

    property int activeHourIndex: {
        if (window.weatherView !== 0 || !window.weatherData || !window.weatherData.forecast || !window.weatherData.forecast[0] || !window.weatherData.forecast[0].hourly) return -1;

        let ch = window.currentTime.getHours();
        let hrArr = window.weatherData.forecast[0].hourly.slice(0, 8);
        let bestIdx = -1;
        let minDiff = 999;

        for (let i = 0; i < hrArr.length; i++) {
            let timeStr = hrArr[i].time || "00:00";
            let parts = timeStr.trim().split(" ");
            let clockPart = parts.length > 1 && parts[0].includes("-") ? parts[1] : parts[0];
            let h = parseInt(clockPart.split(":")[0]);
            if (isNaN(h)) h = 0;
            let diff = Math.abs(h - ch);
            if (diff < minDiff) {
                minDiff = diff;
                bestIdx = i;
            }
        }
        return bestIdx !== -1 ? bestIdx : 0;
    }

    property real centerOffset: 0
    property int monthOffset: 0
    property int targetMonthOffset: 0
    property string targetMonthName: ""
    ListModel { id: calendarModel }

    property real calendarContentOpacity: 1.0
    property real calendarContentOffset: 0.0
    property int calendarAnimDirection: 1

    SequentialAnimation {
        id: calendarTransitionAnim
        ParallelAnimation {
            NumberAnimation { target: window; property: "calendarContentOpacity"; to: 0.0; duration: 250; easing.type: Easing.InSine }
            NumberAnimation { target: window; property: "calendarContentOffset"; to: -window.s(20) * calendarAnimDirection; duration: 250; easing.type: Easing.InSine }
        }
        ScriptAction {
            script: {
                window.monthOffset = window.targetMonthOffset;
                window.calendarContentOffset = window.s(20) * calendarAnimDirection;
            }
        }
        ParallelAnimation {
            NumberAnimation { target: window; property: "calendarContentOpacity"; to: 1.0; duration: 400; easing.type: Easing.OutQuart }
            NumberAnimation { target: window; property: "calendarContentOffset"; to: 0.0; duration: 400; easing.type: Easing.OutQuart }
        }
    }

    function setMonthOffset(newOffset) {
        if (newOffset === window.targetMonthOffset) return;

        if (calendarTransitionAnim.running) {
            calendarTransitionAnim.stop();
            window.monthOffset = window.targetMonthOffset;
            window.calendarContentOpacity = 1.0;
            window.calendarContentOffset = 0.0;
        }

        window.calendarAnimDirection = newOffset > window.targetMonthOffset ? 1 : -1;
        window.targetMonthOffset = newOffset;
        calendarTransitionAnim.start();
    }

    function updateCalendarGrid() {
        let d = new Date(window.currentTime.getTime());
        d.setDate(1);
        d.setMonth(d.getMonth() + window.monthOffset);

        let targetMonth = d.getMonth();
        let targetYear = d.getFullYear();

        let actualToday = new Date();
        let isRealCurrentMonth = (actualToday.getMonth() === targetMonth && actualToday.getFullYear() === targetYear);
        let todayDate = actualToday.getDate();

        let monthLoc = Qt.locale(I18n.qtLocaleName);
        // standalone month name, so Ukrainian reads "Жовтень 2026" and not "жовтня 2026"
        let monthName = monthLoc.standaloneMonthName(d.getMonth(), Locale.LongFormat);
        window.targetMonthName = monthName.charAt(0).toUpperCase() + monthName.slice(1) + " " + d.getFullYear();

        let firstDay = new Date(targetYear, targetMonth, 1).getDay();
        firstDay = (firstDay === 0) ? 6 : firstDay - 1;

        let daysInMonth = new Date(targetYear, targetMonth + 1, 0).getDate();
        let prevBase = new Date(targetYear, targetMonth, 0);
        let prevYear = prevBase.getFullYear();
        let prevMonth = prevBase.getMonth();
        let daysInPrevMonth = prevBase.getDate();

        let nextBase = new Date(targetYear, targetMonth + 1, 1);
        let nextYear = nextBase.getFullYear();
        let nextMonth = nextBase.getMonth();

        let cells = [];
        for (let i = firstDay - 1; i >= 0; i--) {
            let dayN = daysInPrevMonth - i;
            cells.push({ dayNum: dayN.toString(), cellYear: prevYear, cellMonth: prevMonth, cellDay: dayN, monthDelta: -1, isCurrentMonth: false, isToday: false });
        }
        for (let i = 1; i <= daysInMonth; i++) {
            cells.push({ dayNum: i.toString(), cellYear: targetYear, cellMonth: targetMonth, cellDay: i, monthDelta: 0, isCurrentMonth: true, isToday: (isRealCurrentMonth && i === todayDate) });
        }
        let remaining = 42 - cells.length;
        for (let i = 1; i <= remaining; i++) {
            cells.push({ dayNum: i.toString(), cellYear: nextYear, cellMonth: nextMonth, cellDay: i, monthDelta: 1, isCurrentMonth: false, isToday: false });
        }

        if (calendarModel.count !== cells.length) {
            calendarModel.clear();
            for (let i = 0; i < cells.length; i++) calendarModel.append(cells[i]);
        } else {
            for (let i = 0; i < cells.length; i++) {
                let cur = calendarModel.get(i);
                let c = cells[i];
                if (cur.dayNum !== c.dayNum) calendarModel.setProperty(i, "dayNum", c.dayNum);
                if (cur.cellYear !== c.cellYear) calendarModel.setProperty(i, "cellYear", c.cellYear);
                if (cur.cellMonth !== c.cellMonth) calendarModel.setProperty(i, "cellMonth", c.cellMonth);
                if (cur.cellDay !== c.cellDay) calendarModel.setProperty(i, "cellDay", c.cellDay);
                if (cur.monthDelta !== c.monthDelta) calendarModel.setProperty(i, "monthDelta", c.monthDelta);
                if (cur.isCurrentMonth !== c.isCurrentMonth) calendarModel.setProperty(i, "isCurrentMonth", c.isCurrentMonth);
                if (cur.isToday !== c.isToday) calendarModel.setProperty(i, "isToday", c.isToday);
            }
        }
    }

    onMonthOffsetChanged: if (window.visible) updateCalendarGrid()

    Component.onCompleted: {
        if (visible) {
            syncClockParts();
            forceActiveFocus();
            window.gridDay = DateTime.now.getDate();
            updateCalendarGrid();
            Weather.refresh(false);
            resetAndPlayIntro();
            window.checkPendingTargetNote();
        }
    }

    Loader {
        id: bodyLoader
        anchors.fill: parent
        active: window.visible
        sourceComponent: bodyComp
        onLoaded: {
            if (window.pendingPreviewNote && item && item.notesItem) {
                let n = window.pendingPreviewNote;
                window.pendingPreviewNote = null;
                item.notesItem.openNoteInPreview(n);
            }
        }
    }

    Component {
        id: bodyComp

        Item {
            id: bodyRoot
            readonly property bool calendarHovered: calHover.hovered
            readonly property var notesItem: calendarNotesItem
            opacity: introMain
            Component.onDestruction: {
                if (typeof calendarNotesItem !== "undefined" && calendarNotesItem) {
                    calendarNotesItem.flushPendingEdit();
                }
            }

        Rectangle {
            anchors.fill: parent
            radius: window.panelRadius
            topLeftRadius: window.cornerTopLeft
            topRightRadius: window.cornerTopRight
            bottomLeftRadius: window.cornerBottomLeft
            bottomRightRadius: window.cornerBottomRight
            color: window.backgroundColor
            clip: true

            Loader {
                z: 1
                anchors.fill: parent
                active: Festive.decorations
                sourceComponent: Component {
                    CalendarChristmasUnder {
                        popup: window
                    }
                }
            }

            Rectangle {
                width: parent.width * 0.5; height: width; radius: width / 2
                x: parent.width * 0.75 - width / 2
                y: parent.height * 0.3 - height / 2
                opacity: 0.012 * window.introAmbient
                visible: opacity > 0
                color: window.activeWeatherHex
                Behavior on color { ColorAnimation { duration: 1000 } }

                transform: Translate {
                    SequentialAnimation on x {
                        loops: Animation.Infinite
                        running: window.visible && window.startupComplete
                        NumberAnimation { from: window.s(350); to: -window.s(350); duration: 30000; easing.type: Easing.InOutSine }
                        NumberAnimation { from: -window.s(350); to: window.s(350); duration: 30000; easing.type: Easing.InOutSine }
                    }
                    SequentialAnimation on y {
                        loops: Animation.Infinite
                        running: window.visible
                        NumberAnimation { from: 0; to: window.s(200); duration: 15000; easing.type: Easing.OutSine }
                        NumberAnimation { from: window.s(200); to: -window.s(200); duration: 30000; easing.type: Easing.InOutSine }
                        NumberAnimation { from: -window.s(200); to: 0; duration: 15000; easing.type: Easing.InSine }
                    }
                }
            }

            Rectangle {
                width: parent.width * 0.6; height: width; radius: width / 2
                x: parent.width * 0.25 - width / 2
                y: parent.height * 0.7 - height / 2
                opacity: 0.01 * window.introAmbient
                visible: opacity > 0
                color: window.timeColor
                Behavior on color { ColorAnimation { duration: 1000 } }

                transform: Translate {
                    SequentialAnimation on x {
                        loops: Animation.Infinite
                        running: window.visible && window.startupComplete
                        NumberAnimation { from: 0; to: -window.s(300); duration: 18750; easing.type: Easing.OutSine }
                        NumberAnimation { from: -window.s(300); to: window.s(300); duration: 37500; easing.type: Easing.InOutSine }
                        NumberAnimation { from: window.s(300); to: 0; duration: 18750; easing.type: Easing.InSine }
                    }
                    SequentialAnimation on y {
                        loops: Animation.Infinite
                        running: window.visible
                        NumberAnimation { from: -window.s(250); to: window.s(250); duration: 37500; easing.type: Easing.InOutSine }
                        NumberAnimation { from: window.s(250); to: -window.s(250); duration: 37500; easing.type: Easing.InOutSine }
                    }
                }
            }

            Rectangle {
                width: parent.width * 0.45; height: width; radius: width / 2
                x: parent.width * 0.5 - width / 2
                y: parent.height * 0.5 - height / 2
                opacity: 0.007 * window.introAmbient
                visible: opacity > 0
                color: window.timeAccent
                Behavior on color { ColorAnimation { duration: 1000 } }

                transform: Translate {
                    SequentialAnimation on x {
                        loops: Animation.Infinite
                        running: window.visible && window.startupComplete
                        NumberAnimation { from: window.s(400); to: -window.s(400); duration: 25000; easing.type: Easing.InOutSine }
                        NumberAnimation { from: -window.s(400); to: window.s(400); duration: 25000; easing.type: Easing.InOutSine }
                    }
                    SequentialAnimation on y {
                        loops: Animation.Infinite
                        running: window.visible
                        NumberAnimation { from: 0; to: -window.s(350); duration: 12500; easing.type: Easing.OutSine }
                        NumberAnimation { from: -window.s(350); to: window.s(350); duration: 25000; easing.type: Easing.InOutSine }
                        NumberAnimation { from: window.s(350); to: 0; duration: 12500; easing.type: Easing.InSine }
                    }
                }
            }

            Item {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: window.centerOffset
                z: 0
                opacity: window.introAmbient * window.weatherContentOpacity

                Text {
                    id: parallaxIcon
                    anchors.centerIn: parent
                    text: {
                        if (!window.weatherData) return "";
                        if (window.weatherView === 0 && window.weatherData.current_icon) return window.weatherData.current_icon;
                        if (window.weatherData.forecast && window.weatherData.forecast[window.weatherView]) return window.weatherData.forecast[window.weatherView].icon;
                        return "";
                    }
                    font.family: ThemeBackend.fontFamily
                    font.pixelSize: window.s(520)
                    color: window.activeWeatherHex
                    Behavior on color { ColorAnimation { duration: 1500 } }

                    opacity: 0.015
                    SequentialAnimation on opacity {
                        loops: Animation.Infinite
                        running: window.visible
                        NumberAnimation { from: 0.015; to: 0.018; duration: 5625; easing.type: Easing.OutSine }
                        NumberAnimation { from: 0.018; to: 0.012; duration: 11250; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 0.012; to: 0.015; duration: 5625; easing.type: Easing.InSine }
                    }

                    transform: [
                        Translate {
                            SequentialAnimation on y {
                                loops: Animation.Infinite
                                running: window.visible
                                NumberAnimation { to: -window.s(8); duration: 6000; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 0; duration: 6000; easing.type: Easing.InOutSine }
                            }
                        },
                        Translate { x: window.weatherContentOffset * 2 }
                    ]
                }
            }

            Item {
                id: centralHub
                x: parent.width / 2 - width / 2
                y: window.vertical ? (parent.height * 0.49 - height / 2) : (parent.height / 2 + window.centerOffset - height / 2)
                width: window.s(1)
                height: window.s(1)
                z: 5

                opacity: window.effectiveClockProgress
                visible: opacity > 0.001
                scale: (window.vertical ? 0.52 : 1.0) * (0.85 + (0.15 * window.effectiveClockProgress))

                transform: [
                    Translate { y: window.s(25) * (1.0 - window.effectiveClockProgress) },
                    Translate {
                        SequentialAnimation on y {
                            loops: Animation.Infinite
                            running: window.visible
                            NumberAnimation { to: -window.s(6); duration: 4500; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 0; duration: 4500; easing.type: Easing.InOutSine }
                        }
                    },
                    Rotation {
                        axis { x: 1; y: 0; z: 0 }
                        SequentialAnimation on angle {
                            loops: Animation.Infinite; running: window.visible
                            NumberAnimation { to: 1.5; duration: 4800; easing.type: Easing.InOutSine }
                            NumberAnimation { to: -1.5; duration: 4800; easing.type: Easing.InOutSine }
                        }
                    },
                    Rotation {
                        axis { x: 0; y: 1; z: 0 }
                        SequentialAnimation on angle {
                            loops: Animation.Infinite; running: window.visible
                            NumberAnimation { to: 1.2; duration: 5500; easing.type: Easing.InOutSine }
                            NumberAnimation { to: -1.2; duration: 5500; easing.type: Easing.InOutSine }
                        }
                    },
                    Rotation {
                        axis { x: 0; y: 0; z: 1 }
                        SequentialAnimation on angle {
                            loops: Animation.Infinite; running: window.visible
                            NumberAnimation { to: 0.8; duration: 6200; easing.type: Easing.InOutSine }
                            NumberAnimation { to: -0.8; duration: 6200; easing.type: Easing.InOutSine }
                        }
                    }
                ]

                ShaderEffect {
                    id: orbitCanvas
                    z: -10
                    anchors.centerIn: parent
                    width: window.s(680)
                    height: window.s(320)
                    opacity: 0.35

                    property vector2d itemSize: Qt.vector2d(width, height)
                    property vector2d radii: Qt.vector2d(window.s(268), window.s(124))
                    property vector2d dash: Qt.vector2d(window.s(4), window.s(12))
                    property real lineWidth: Math.max(1, window.s(2))
                    property color color: Qt.alpha(Festive.decorations ? Festive.gold : window.textAccent, 0.45)

                    fragmentShader: "file://" + Caching.serpantinumDir + "/assets/shaders/ui/dashed_ellipse.frag.qsb"

                    SequentialAnimation on scale {
                        loops: Animation.Infinite
                        running: window.visible
                        NumberAnimation { to: 1.012; duration: 4000; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1.0; duration: 4000; easing.type: Easing.InOutSine }
                    }

                    Behavior on opacity { NumberAnimation { duration: 1500 } }
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 0
                    z: 0
                    scale: 0.98 + (0.02 * window.secondPulse)

                    Text {
                        id: clockTimeText
                        Layout.alignment: Qt.AlignHCenter
                        text: DateTime.time
                        font.family: ThemeBackend.fontFamily
                        font.weight: Font.Black
                        font.pixelSize: {
                            let baseSize = window.s(84);
                            let len = (DateTime.time || "").length;
                            if (len <= 5) return baseSize;
                            let scaleFactor = Math.min(1.0, Math.pow(5 / len, 0.7));
                            return Math.round(Math.max(window.s(36), baseSize * scaleFactor));
                        }
                        color: window.text
                        style: Text.Outline
                        styleColor: Qt.alpha(window.crust, 0.4)

                        Loader {
                            z: 5
                            active: Festive.decorations
                            sourceComponent: Component {
                                Item {
                                    id: clockHatHost
                                    enabled: false
                                    readonly property real hatScale: Math.max(0.62, clockTimeText.font.pixelSize / window.s(72))
                                    width: clockHat.width
                                    height: clockHat.height
                                    x: I18n.rtl ? (clockTimeText.width - width * 0.84) : (-width * 0.16)
                                    y: clockTimeText.font.pixelSize * 0.2 - height * 0.64
                                    transform: Scale {
                                        origin.x: clockHatHost.width / 2
                                        xScale: I18n.rtl ? -1 : 1
                                    }

                                    SantaHat {
                                        id: clockHat
                                        u: window.s(1.24) * clockHatHost.hatScale
                                        swaying: window.visible
                                        baseRotation: -12
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: DateTime.fullDate
                        font.family: ThemeBackend.fontFamily
                        font.weight: Font.Bold
                        font.pixelSize: window.s(16)
                        color: window.subtext0
                        opacity: 0.9
                    }
                }

                Item {
                    anchors.fill: parent
                    opacity: window.weatherContentOpacity
                    scale: window.transitionScale
                    transform: Translate { x: window.weatherContentOffset * 1.5 }

                    Repeater {
                        id: hourRepeater
                        model: window && window.weatherData && window.weatherData.forecast[window.weatherView] && window.weatherData.forecast[window.weatherView].hourly ? window.weatherData.forecast[window.weatherView].hourly.slice(0, 8) : []

                        delegate: Item {
                            property int mCount: hourRepeater.count
                            property bool isToday: !!window && window.weatherView === 0
                            property bool isHighlighted: isToday && !!window && index === window.activeHourIndex

                            property real rx: window.s(268) * orbitCanvas.scale
                            property real ry: window.s(124) * orbitCanvas.scale

                            property int relIdx: isToday ? (index - window.activeHourIndex) : index
                            property real targetAngleDeg: isToday ? (65 + (relIdx * 30)) : (index * (360 / Math.max(1, mCount)))
                            property real orbitOffset: isToday ? 0 : window.globalOrbitOffset
                            property real osc: isToday ? (Math.sin(window.globalOscPhase + index) * 2.5) : 0
                            property real rad: (targetAngleDeg + orbitOffset + osc + window.transitionSpin) * (Math.PI / 180)

                            property real depthFactor: (Math.sin(rad) + 1.0) / 2.0

                            x: Math.cos(rad) * rx - width / 2
                            y: Math.sin(rad) * ry - height / 2
                            z: isHighlighted ? (Math.sin(rad) * window.s(100) + 10) : (Math.sin(rad) * window.s(100))

                            property real baseScale: isHighlighted ? (0.80 + 0.55 * depthFactor) : (0.68 + 0.42 * depthFactor)
                            property real hoverScale: hrMa.containsMouse && !isHighlighted ? 1.04 : 1.0
                            Behavior on hoverScale { NumberAnimation { duration: 150 } }

                            scale: baseScale * hoverScale

                            opacity: isHighlighted ? (0.75 + 0.25 * depthFactor) : (0.55 + 0.45 * depthFactor)

                            width: window.s(52)
                            height: window.s(86)

                            Rectangle {
                                id: hourCard
                                anchors.fill: parent
                                radius: Math.min(window.s(26), ThemeBackend.borderRadius * 1.75)
                                color: hourGlass.active ? "transparent" : (isHighlighted ? (Festive.decorations ? Festive.green : window.textAccent) : Qt.alpha(hrMa.containsMouse ? Qt.lighter(window.surface0, 1.12) : window.surface0, 1.0))

                                GlassFill {
                                    id: hourGlass
                                    anchors.fill: parent
                                    radius: parent.radius
                                    forceClear: true
                                    tintColor: window ? (isHighlighted ? (Festive.decorations ? Festive.green : window.textAccent) : window.surface0) : ThemeBackend.surface0
                                    tintAmount: isHighlighted ? 0.4 : 0.2
                                    tintStrength: 1.0
                                    press: hrMa.pressed ? 0.8 : (hrMa.containsMouse ? 0.25 : 0)
                                    Behavior on press { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                }

                                Behavior on color { ColorAnimation { duration: 150 } }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: window.s(3)

                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: modelData ? modelData.time : ""
                                        font.family: ThemeBackend.fontFamily
                                        font.weight: Font.Bold
                                        font.pixelSize: window.s(11.5)
                                        color: (isHighlighted && !hourGlass.active) ? (Festive.decorations ? Festive.cream : window.base) : (hrMa.containsMouse || isHighlighted ? window.text : window.overlay1)
                                        Behavior on color { ColorAnimation { duration: 150 } }
                                    }

                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: modelData ? (modelData.icon || (window.weatherData && window.weatherData.forecast[window.weatherView] ? window.weatherData.forecast[window.weatherView].icon : "")) : ""
                                        font.family: ThemeBackend.fontFamily
                                        font.pixelSize: window.s(16.5)
                                        color: (isHighlighted && !hourGlass.active) ? (Festive.decorations ? Festive.cream : window.base) : (modelData ? (modelData.hex || window.text) : window.text)
                                    }

                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: modelData ? (modelData.temp + "°") : ""
                                        font.family: ThemeBackend.fontFamily
                                        font.weight: Font.Black
                                        font.pixelSize: window.s(12.5)
                                        color: (isHighlighted && !hourGlass.active) ? (Festive.decorations ? Festive.cream : window.base) : window.text
                                    }
                                }

                                Loader {
                                    z: 5
                                    anchors.fill: parent
                                    active: Festive.decorations && isHighlighted
                                    sourceComponent: Component {
                                        FestivePillDecor {
                                            radius: hourCard.radius
                                            u: window.s(0.85)
                                            compact: true
                                            active: true
                                            running: window.visible
                                            mirrored: I18n.rtl
                                            seed: 31
                                            bulbColor: Festive.red
                                            bulbPeriod: 1200
                                            idleRing: 0.55
                                            activeRing: 0.8
                                            showHolly: false
                                            showGarland: false
                                            showHat: false
                                            showSparkle: false
                                        }
                                    }
                                }
                            }
                            MouseArea { id: hrMa; anchors.fill: parent; enabled: window.effectiveClockProgress > 0.5; hoverEnabled: true; cursorShape: Qt.PointingHandCursor }
                        }
                    }
                }
            }

            Rectangle {
                id: calendarNotesCard
                x: (parent.width - width) / 2
                y: window.vertical
                    ? ((weatherContainer.y + weatherContainer.height + calendarRect.y - height) / 2)
                    : ((parent.height - height) / 2 + window.centerOffset)
                width: window.vertical ? (parent.width - window.s(40)) : window.s(460)
                height: window.vertical ? window.s(328) : window.s(446)
                color: calendarNotesGlass.active ? "transparent" : Qt.alpha(window.surface0, 0.2)
                radius: ThemeBackend.borderRadius
                z: 12

                visible: window.notesRevealProgress > 0.001
                opacity: window.notesRevealProgress * window.introCalendar
                scale: 0.88 + (0.12 * window.notesRevealProgress)
                transform: Translate { y: window.s(22) * (1.0 - window.notesRevealProgress) }

                GlassFill {
                    id: calendarNotesGlass
                    anchors.fill: parent
                    radius: parent.radius
                    tintColor: window.surface0
                    tintAmount: 0.25
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    Item {
                        id: calendarNotesHeader
                        Layout.fillWidth: true
                        Layout.preferredHeight: (!window.vertical || !calendarNotesItem.isEditing) ? window.s(40) : 0
                        visible: (!window.vertical || !calendarNotesItem.isEditing)
                        clip: true

                        RowLayout {
                            id: calendarNotesHeaderRow
                            anchors.fill: parent
                            anchors.leftMargin: window.s(12)
                            anchors.rightMargin: window.s(10)
                            anchors.topMargin: window.s(6)
                            spacing: window.s(8)
                            layoutDirection: I18n.layoutDirection

                            readonly property bool inSelectionMode: Boolean(
                                typeof calendarNotesItem !== "undefined"
                                && calendarNotesItem
                                && calendarNotesItem.selectedCount > 0
                            )

                            Text {
                                text: calendarNotesHeaderRow.inSelectionMode ? "󰄲" : "󰃭"
                                font.family: ThemeBackend.iconFont
                                font.pixelSize: window.s(15)
                                color: window.mauve
                                Layout.alignment: Qt.AlignVCenter
                            }

                            Text {
                                text: {
                                    if (calendarNotesHeaderRow.inSelectionMode) {
                                        let cnt = calendarNotesItem.selectedCount;
                                        let t = I18n.t("quickactions.notes.selected_count", { count: cnt });
                                        return (t && t !== "quickactions.notes.selected_count") ? t : (cnt + " selected");
                                    }
                                    return window.selectedDateDisplayTitle;
                                }
                                font.family: ThemeBackend.fontFamily
                                font.weight: Font.Bold
                                font.pixelSize: window.s(13)
                                color: calendarNotesHeaderRow.inSelectionMode ? window.mauve : window.text
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                            }

                            Rectangle {
                                visible: !calendarNotesHeaderRow.inSelectionMode && calendarNotesItem.displayNotesList.length > 0
                                Layout.preferredWidth: Math.max(window.s(22), notesCountText.implicitWidth + window.s(12))
                                Layout.preferredHeight: window.s(22)
                                Layout.alignment: Qt.AlignVCenter
                                radius: window.s(7)
                                color: Qt.alpha(window.mauve, 0.16)

                                Text {
                                    id: notesCountText
                                    anchors.centerIn: parent
                                    text: String(calendarNotesItem.displayNotesList.length)
                                    font.family: ThemeBackend.fontFamily
                                    font.weight: Font.Bold
                                    font.pixelSize: window.s(11)
                                    color: window.mauve
                                }
                            }

                            IconButton {
                                visible: calendarNotesHeaderRow.inSelectionMode
                                size: window.s(28)
                                cornerRadius: window.s(8)
                                iconFont: ThemeBackend.iconFont
                                iconFontSize: window.s(14)
                                buttonIcon: "󰐃"
                                textColor: (typeof calendarNotesItem !== "undefined" && calendarNotesItem && calendarNotesItem.areSelectedNotesPinned) ? window.mauve : window.subtext0
                                accentColor: (typeof calendarNotesItem !== "undefined" && calendarNotesItem && calendarNotesItem.areSelectedNotesPinned) ? Qt.alpha(window.mauve, 0.2) : window.surface0
                                Layout.alignment: Qt.AlignVCenter
                                onClicked: {
                                    if (typeof calendarNotesItem !== "undefined" && calendarNotesItem) {
                                        calendarNotesItem.togglePinSelectedNotes();
                                    }
                                }
                            }

                            IconButton {
                                visible: calendarNotesHeaderRow.inSelectionMode
                                size: window.s(28)
                                cornerRadius: window.s(8)
                                iconFont: ThemeBackend.iconFont
                                iconFontSize: window.s(14)
                                buttonIcon: "󰆴"
                                textColor: window.red
                                accentColor: Qt.alpha(window.red, 0.18)
                                Layout.alignment: Qt.AlignVCenter
                                onClicked: {
                                    if (typeof calendarNotesItem !== "undefined" && calendarNotesItem) {
                                        calendarNotesItem.deleteSelectedNotes();
                                    }
                                }
                            }

                            CloseButton {
                                size: window.s(28)
                                cornerRadius: window.s(8)
                                iconFont: ThemeBackend.iconFont
                                iconFontSize: window.s(14)
                                accentColor: window.surface0
                                textColor: window.text
                                Layout.alignment: Qt.AlignVCenter
                                onClicked: {
                                    if (calendarNotesHeaderRow.inSelectionMode) {
                                        calendarNotesItem.clearSelection();
                                    } else {
                                        window.clearSelectedDate();
                                    }
                                }
                            }
                        }
                    }

                    Notes {
                        id: calendarNotesItem
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        customScaleFunc: window.s
                        isActiveTab: window.visible && window.hasSelectedDate
                        dateFilterEnabled: true
                        showReminderButton: false
                        filterYear: window.selectedYear
                        filterMonth: window.selectedMonth
                        filterDay: window.selectedDay
                        allowSideDrawerExpansion: false
                        emptyStateTextOverride: {
                            let msg = I18n.t("quickactions.notes.no_notes_for_date");
                            return (msg && msg !== "quickactions.notes.no_notes_for_date") ? msg : I18n.t("quickactions.notes.no_notes");
                        }
                        opacity: window.notesSwitchOpacity
                    }
                }
            }

            Rectangle {
                id: calendarRect
                x: window.vertical ? window.s(20) : window.s(40)
                y: window.vertical ? (parent.height - height - window.s(24)) : ((parent.height - height) / 2)
                width: window.vertical ? (parent.width - window.s(40)) : window.s(310)
                height: window.vertical ? window.s(290) : window.s(350)
                color: calendarGlass.active ? "transparent" : (Festive.decorations ? Qt.alpha(Qt.tint(window.surface0, Qt.rgba(Festive.green.r, Festive.green.g, Festive.green.b, 0.14)), 0.28) : Qt.alpha(window.surface0, 0.2))
                radius: window.calendarCardRadius
                z: 10

                GlassFill {
                    id: calendarGlass
                    anchors.fill: parent
                    radius: parent.radius
                    tintColor: Festive.decorations ? Qt.tint(window.surface0, Qt.rgba(Festive.green.r, Festive.green.g, Festive.green.b, 0.14)) : window.surface0
                    tintAmount: 0.25
                }

                opacity: introCalendar
                transform: Translate { x: -window.s(40) * (1.0 - introCalendar) }

                HoverHandler { id: calHover }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.topMargin: window.s(12)
                    anchors.bottomMargin: window.s(12)
                    anchors.leftMargin: window.s(16)
                    anchors.rightMargin: window.s(16)
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.bottomMargin: window.s(14)
                        layoutDirection: I18n.layoutDirection

                        Item {
                            Layout.preferredWidth: window.s(28)
                            Layout.preferredHeight: window.s(28)
                            opacity: window.targetMonthOffset !== 0 ? 1.0 : 0.0
                            visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: 250 } }

                            Loader {
                                anchors.fill: parent
                                active: Festive.decorations
                                sourceComponent: Component {
                                    CalendarControlChristmasGlow {
                                        glowColor: todayJumpBtn.isHoveredOrHighlighted ? Festive.gold : Festive.red
                                        activeGlow: true
                                        running: window.visible
                                    }
                                }
                            }

                            IconButton {
                                id: todayJumpBtn
                                anchors.fill: parent
                                size: window.s(28)
                                cornerRadius: window.calendarNavRadius
                                buttonIcon: "󰃭"
                                iconFontSize: window.s(14)
                                accentColor: Festive.decorations ? Qt.tint(window.surface0, Qt.rgba(Festive.red.r, Festive.red.g, Festive.red.b, 0.28)) : window.surface0
                                textColor: Festive.decorations && isHoveredOrHighlighted ? Festive.gold : window.text
                                onClicked: { if (window.targetMonthOffset !== 0) window.setMonthOffset(0) }
                            }

                            Loader {
                                anchors.fill: parent
                                active: Festive.decorations
                                sourceComponent: Component {
                                    CalendarControlChristmasOver {
                                        detailKind: "bow"
                                        accentColor: Festive.red
                                        seed: 67
                                        running: window.visible
                                    }
                                }
                            }
                        }

                        Item {
                            Layout.preferredWidth: window.s(28)
                            Layout.preferredHeight: window.s(28)

                            Loader {
                                anchors.fill: parent
                                active: Festive.decorations
                                sourceComponent: Component {
                                    CalendarControlChristmasGlow {
                                        glowColor: prevMonthBtn.isHoveredOrHighlighted ? Qt.tint(Festive.green, Qt.rgba(Festive.gold.r, Festive.gold.g, Festive.gold.b, 0.45)) : Festive.green
                                        activeGlow: prevMonthBtn.isHoveredOrHighlighted
                                        running: window.visible
                                    }
                                }
                            }

                            IconButton {
                                id: prevMonthBtn
                                anchors.fill: parent
                                size: window.s(28)
                                cornerRadius: window.calendarNavRadius
                                buttonIcon: I18n.rtl ? "" : ""
                                iconFontSize: window.s(14)
                                accentColor: Festive.decorations ? Qt.tint(window.surface0, Qt.rgba(Festive.green.r, Festive.green.g, Festive.green.b, 0.24)) : window.surface0
                                textColor: Festive.decorations && isHoveredOrHighlighted ? Festive.gold : window.text
                                onClicked: window.setMonthOffset(window.targetMonthOffset - 1)
                            }

                            Loader {
                                anchors.fill: parent
                                active: Festive.decorations
                                sourceComponent: Component {
                                    CalendarControlChristmasOver {
                                        detailKind: "holly"
                                        mirrored: I18n.rtl
                                        accentColor: Festive.red
                                        seed: 71
                                        running: window.visible
                                    }
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: window.targetMonthName.toUpperCase()
                            font.family: ThemeBackend.fontFamily
                            font.weight: Font.Black
                            font.pixelSize: window.s(14)
                            fontSizeMode: Text.Fit
                            minimumPixelSize: window.s(8)
                            color: window.text
                            horizontalAlignment: Text.AlignHCenter

                            opacity: window.calendarContentOpacity
                            transform: Translate { x: window.calendarContentOffset }
                        }

                        Item {
                            Layout.preferredWidth: window.s(28)
                            Layout.preferredHeight: window.s(28)

                            Loader {
                                anchors.fill: parent
                                active: Festive.decorations
                                sourceComponent: Component {
                                    CalendarControlChristmasGlow {
                                        glowColor: nextMonthBtn.isHoveredOrHighlighted ? Qt.tint(Festive.green, Qt.rgba(Festive.gold.r, Festive.gold.g, Festive.gold.b, 0.45)) : Festive.green
                                        activeGlow: nextMonthBtn.isHoveredOrHighlighted
                                        running: window.visible
                                    }
                                }
                            }

                            IconButton {
                                id: nextMonthBtn
                                anchors.fill: parent
                                size: window.s(28)
                                cornerRadius: window.calendarNavRadius
                                buttonIcon: I18n.rtl ? "" : ""
                                iconFontSize: window.s(14)
                                accentColor: Festive.decorations ? Qt.tint(window.surface0, Qt.rgba(Festive.green.r, Festive.green.g, Festive.green.b, 0.24)) : window.surface0
                                textColor: Festive.decorations && isHoveredOrHighlighted ? Festive.gold : window.text
                                onClicked: window.setMonthOffset(window.targetMonthOffset + 1)
                            }

                            Loader {
                                anchors.fill: parent
                                active: Festive.decorations
                                sourceComponent: Component {
                                    CalendarControlChristmasOver {
                                        detailKind: "holly"
                                        mirrored: !I18n.rtl
                                        accentColor: Festive.red
                                        seed: 73
                                        running: window.visible
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.bottomMargin: window.s(4)
                        layoutDirection: I18n.layoutDirection

                        Repeater {
                            model: [I18n.t("calendar.days.mo"), I18n.t("calendar.days.tu"), I18n.t("calendar.days.we"), I18n.t("calendar.days.th"), I18n.t("calendar.days.fr"), I18n.t("calendar.days.sa"), I18n.t("calendar.days.su")]
                            Text {
                                Layout.fillWidth: true
                                text: modelData
                                font.family: ThemeBackend.fontFamily
                                font.weight: Font.Black
                                font.pixelSize: window.s(11.5)
                                color: window.overlay0
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        columns: 7
                        rowSpacing: window.s(2)
                        columnSpacing: window.s(3)
                        layoutDirection: I18n.layoutDirection

                        opacity: window.calendarContentOpacity
                        transform: Translate { x: window.calendarContentOffset }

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

                                readonly property bool isSelected: window.hasSelectedDate
                                    && window.selectedYear === cellYear
                                    && window.selectedMonth === cellMonth
                                    && window.selectedDay === cellDay

                                dotYear: cellYear
                                dotMonth: cellMonth
                                dotDay: cellDay
                                cellCurrentMonth: isCurrentMonth
                                cellHighlighted: isSelected || (!window.hasSelectedDate && isToday)
                                dotActiveColor: window.mauve
                                dotFiredColor: window.overlay1
                                dotOnAccentColor: (isToday && Festive.decorations) ? Festive.cream : window.base
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                enabled: true
                                buttonText: dayNum
                                textFontSize: window.s(11.5)
                                cornerRadius: window.s(5)
                                horizontalPadding: 0
                                accentColor: {
                                    if (isSelected) return window.mauve;
                                    if (isToday) {
                                        if (Festive.decorations) {
                                            return window.hasSelectedDate ? Qt.alpha(Festive.red, 0.28) : Festive.red;
                                        }
                                        return window.hasSelectedDate ? Qt.alpha(window.textAccent, 0.24) : window.textAccent;
                                    }
                                    return (ThemeBackend.liquidGlass && !isCurrentMonth) ? window.surface0 : "transparent";
                                }
                                glassTintScale: isSelected ? 2.6 : (isToday ? (window.hasSelectedDate ? 1.5 : 2.6) : 1.0)
                                textColor: {
                                    if (ThemeBackend.liquidGlass) {
                                        return isCurrentMonth ? window.text : window.subtext0;
                                    }
                                    if (isSelected) return window.base;
                                    if (isToday) return window.hasSelectedDate ? (Festive.decorations ? Festive.red : window.textAccent) : (Festive.decorations ? Festive.cream : window.base);
                                    return isCurrentMonth ? window.text : window.surface0;
                                }
                                onClicked: window.selectCalendarDate(cellYear, cellMonth, cellDay, monthDelta)
                            }
                        }
                    }
                }
            }

            Item {
                id: weatherContainer
                x: window.vertical ? window.s(20) : (parent.width - width - window.s(40))
                y: window.vertical ? window.s(24) : ((parent.height - height) / 2)
                width: window.vertical ? (parent.width - window.s(40)) : window.s(260)
                height: window.vertical ? window.s(290) : window.s(364)
                z: 10

                opacity: introWeather
                transform: Translate { x: window.s(40) * (1.0 - introWeather) }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: window.vertical ? window.s(6) : window.s(10)

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: window.s(10)
                        layoutDirection: I18n.layoutDirection

                        Item {
                            Layout.preferredWidth: window.s(28)
                            Layout.preferredHeight: window.s(28)

                            Loader {
                                anchors.fill: parent
                                active: Festive.decorations
                                sourceComponent: Component {
                                    CalendarControlChristmasGlow {
                                        glowColor: weatherPrevBtn.isHoveredOrHighlighted ? Festive.gold : Festive.blue
                                        activeGlow: weatherPrevBtn.isHoveredOrHighlighted
                                        baseOpacity: 0.35
                                        running: window.visible
                                    }
                                }
                            }

                            IconButton {
                                id: weatherPrevBtn
                                anchors.fill: parent
                                size: window.s(28)
                                cornerRadius: window.calendarNavRadius
                                buttonIcon: I18n.rtl ? "" : ""
                                iconFontSize: window.s(12)
                                accentColor: Festive.decorations ? Qt.tint(window.surface0, Qt.rgba(Festive.blue.r, Festive.blue.g, Festive.blue.b, 0.22)) : window.surface0
                                textColor: isHoveredOrHighlighted ? (Festive.decorations ? Festive.gold : window.textAccent) : window.overlay1
                                onClicked: window.setWeatherView(window.targetWeatherView - 1)
                            }

                            Loader {
                                anchors.fill: parent
                                active: Festive.decorations
                                sourceComponent: Component {
                                    CalendarControlChristmasOver {
                                        detailKind: "holly"
                                        mirrored: I18n.rtl
                                        accentColor: Festive.red
                                        seed: 83
                                        running: window.visible
                                    }
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: window.weatherData && window.weatherData.forecast[window.weatherView] ? window.weatherData.forecast[window.weatherView].day_full.toUpperCase() : I18n.t("calendar.loading")
                            font.family: ThemeBackend.fontFamily
                            font.weight: Font.Black
                            font.pixelSize: window.s(14)
                            fontSizeMode: Text.Fit
                            minimumPixelSize: window.s(8)
                            color: window.text
                        }

                        Item {
                            Layout.preferredWidth: window.s(28)
                            Layout.preferredHeight: window.s(28)

                            Loader {
                                anchors.fill: parent
                                active: Festive.decorations
                                sourceComponent: Component {
                                    CalendarControlChristmasGlow {
                                        glowColor: weatherNextBtn.isHoveredOrHighlighted ? Festive.gold : Festive.blue
                                        activeGlow: weatherNextBtn.isHoveredOrHighlighted
                                        baseOpacity: 0.35
                                        running: window.visible
                                    }
                                }
                            }

                            IconButton {
                                id: weatherNextBtn
                                anchors.fill: parent
                                size: window.s(28)
                                cornerRadius: window.calendarNavRadius
                                buttonIcon: I18n.rtl ? "" : ""
                                iconFontSize: window.s(12)
                                accentColor: Festive.decorations ? Qt.tint(window.surface0, Qt.rgba(Festive.blue.r, Festive.blue.g, Festive.blue.b, 0.22)) : window.surface0
                                textColor: isHoveredOrHighlighted ? (Festive.decorations ? Festive.gold : window.textAccent) : window.overlay1
                                onClicked: window.setWeatherView(window.targetWeatherView + 1)
                            }

                            Loader {
                                anchors.fill: parent
                                active: Festive.decorations
                                sourceComponent: Component {
                                    CalendarControlChristmasOver {
                                        detailKind: "holly"
                                        mirrored: !I18n.rtl
                                        accentColor: Festive.red
                                        seed: 89
                                        running: window.visible
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: weatherHeroCol.implicitHeight

                        Loader {
                            anchors.fill: parent
                            active: Festive.decorations && !window.vertical
                            sourceComponent: Component {
                                Item {
                                    id: weatherSnowAccent
                                    anchors.fill: parent
                                    enabled: false
                                    property real driftPhase: 0
                                    SequentialAnimation on driftPhase {
                                        running: window.visible && weatherSnowAccent.visible
                                        loops: Animation.Infinite
                                        NumberAnimation { to: 1.0; duration: 4800; easing.type: Easing.InOutSine }
                                        NumberAnimation { to: 0.0; duration: 4800; easing.type: Easing.InOutSine }
                                    }

                                    FestiveSnowflake {
                                        size: window.s(15)
                                        x: I18n.rtl ? (weatherSnowAccent.width - width - window.s(8)) : window.s(8)
                                        y: window.s(68) - weatherSnowAccent.driftPhase * window.s(3)
                                        rotation: -14 + weatherSnowAccent.driftPhase * 22
                                        opacity: 0.28
                                    }

                                    FestiveSnowflake {
                                        size: window.s(10)
                                        x: I18n.rtl ? (weatherSnowAccent.width - width - window.s(32)) : window.s(32)
                                        y: window.s(86) + weatherSnowAccent.driftPhase * window.s(2.5)
                                        rotation: 22 - weatherSnowAccent.driftPhase * 26
                                        opacity: 0.20
                                    }

                                    Item {
                                        readonly property real sx: I18n.rtl ? (weatherSnowAccent.width - width - window.s(10)) : window.s(10)
                                        x: sx
                                        y: window.s(8)
                                        width: window.s(5)
                                        height: width
                                        opacity: 0.35 + 0.35 * weatherSnowAccent.driftPhase

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: parent.width
                                            height: window.s(1.2)
                                            radius: height / 2
                                            color: Festive.gold
                                        }
                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: window.s(1.2)
                                            height: parent.height
                                            radius: width / 2
                                            color: Festive.gold
                                        }
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            id: weatherHeroCol
                            anchors.fill: parent
                            spacing: 0

                        Text {
                            Layout.alignment: window.vertical ? Qt.AlignHCenter : Qt.AlignRight
                            text: (window.weatherData && window.weatherData.offline ? "--" : window.displayedTemp.toFixed(1)) + (Weather.unitSym || "°")
                            font.family: ThemeBackend.fontFamily
                            font.weight: Font.Black
                            font.pixelSize: window.vertical ? window.s(48) : window.s(58)
                            color: window.tempGlowColor
                            style: Text.Outline
                            styleColor: window.isTempAnimating ? Qt.alpha(window.tempGlowColor, 0.5) : Qt.alpha(window.crust, 0.4)

                            Behavior on color { ColorAnimation { duration: 250 } }
                            Behavior on styleColor { ColorAnimation { duration: 250 } }
                        }

                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: window.vertical ? Text.AlignHCenter : Text.AlignRight
                            text: (typeof Location !== "undefined" && Location.city && Location.city !== "") ? Location.city : (window.weatherData && window.weatherData.city ? window.weatherData.city : "")
                            font.family: ThemeBackend.fontFamily
                            font.weight: Font.Bold
                            font.pixelSize: window.s(14)
                            color: window.text
                            elide: Text.ElideRight
                            visible: text !== ""
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.topMargin: window.s(2)
                            horizontalAlignment: window.vertical ? Text.AlignHCenter : Text.AlignRight
                            text: window.weatherData && window.weatherData.forecast[window.weatherView] ? window.weatherData.forecast[window.weatherView].desc : ""
                            font.family: ThemeBackend.fontFamily
                            font.weight: Font.Medium
                            font.pixelSize: window.s(13)
                            elide: Text.ElideRight
                            color: window.textAccent
                            Behavior on color { ColorAnimation { duration: 1000 } }

                            opacity: window.weatherContentOpacity
                            Behavior on opacity { NumberAnimation { duration: 250 } }
                        }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    Item {
                        id: dayStrip
                        Layout.fillWidth: true
                        Layout.preferredHeight: window.vertical ? window.s(58) : window.s(70)

                        Rectangle {
                            id: dayHighlight
                            readonly property Item currentItem: dayRepeater.count > 0 ? dayRepeater.itemAt(Math.min(window.targetWeatherView, dayRepeater.count - 1)) : null
                            property real targetLeft: currentItem ? currentItem.x : 0
                            property real targetRight: currentItem ? currentItem.x + currentItem.width : 0
                            property real actualLeft: targetLeft
                            property real actualRight: targetRight
                            property int prevIdx: 0
                            property int curIdx: window.targetWeatherView

                            onCurIdxChanged: {
                                if (curIdx > prevIdx) { dayRightAnim.duration = 200; dayLeftAnim.duration = 350; }
                                else if (curIdx < prevIdx) { dayLeftAnim.duration = 200; dayRightAnim.duration = 350; }
                                prevIdx = curIdx;
                            }

                            Behavior on actualLeft { NumberAnimation { id: dayLeftAnim; duration: 250; easing.type: Easing.OutExpo } }
                            Behavior on actualRight { NumberAnimation { id: dayRightAnim; duration: 250; easing.type: Easing.OutExpo } }

                            readonly property bool isMoving: Math.abs(actualLeft - targetLeft) > 0.5 || Math.abs(actualRight - targetRight) > 0.5
                            property real lift: (dayHighlightGlass.active && isMoving) ? 1.0 : 0.0
                            Behavior on lift { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

                            x: actualLeft
                            width: Math.max(0, actualRight - actualLeft)
                            height: parent.height
                            radius: window.s(9)
                            scale: 1.0 + 0.1 * lift
                            transformOrigin: Item.Center
                            visible: dayRepeater.count > 0
                            color: dayHighlightGlass.active ? "transparent" : Qt.alpha(Festive.decorations ? Festive.red : window.textAccent, 0.22)
                            Behavior on color { ColorAnimation { duration: 150 } }

                            GlassFill {
                                id: dayHighlightGlass
                                anchors.fill: parent
                                radius: parent.radius
                                tintColor: Festive.decorations ? Festive.red : window.textAccent
                                tintAmount: 0.4
                                shadow: 1
                                press: 0.35 + 0.65 * dayHighlight.lift
                            }

                            Loader {
                                z: 5
                                anchors.fill: parent
                                active: Festive.decorations
                                sourceComponent: Component {
                                    FestivePillDecor {
                                        radius: window.s(9)
                                        u: window.s(0.8)
                                        compact: true
                                        active: true
                                        running: window.visible
                                        mirrored: I18n.rtl
                                        seed: 43
                                        bulbColor: Festive.gold
                                        bulbPeriod: 1350
                                        idleRing: 0.55
                                        activeRing: 0.78
                                        showHolly: false
                                        showGarland: false
                                        showHat: false
                                        showSparkle: false
                                    }
                                }
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            spacing: window.s(4)
                            layoutDirection: I18n.layoutDirection

                            Repeater {
                                id: dayRepeater
                                model: window.forecastList.slice(0, 5)

                                Rectangle {
                                    id: dayCell
                                    required property var modelData
                                    required property int index
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Layout.preferredWidth: 1

                                    readonly property bool selected: index === window.targetWeatherView
                                    readonly property real dMin: Number(modelData.min)
                                    readonly property real dMax: Number(modelData.max)
                                    readonly property bool hasRange: !window.weatherOffline && !isNaN(dMin) && !isNaN(dMax) && isFinite(window.rangeMin) && isFinite(window.rangeMax)
                                    readonly property real span: Math.max(0.0001, window.rangeMax - window.rangeMin)

                                    radius: window.s(9)
                                    color: (selected || dayGlass.active) ? "transparent" : (dayMa.containsMouse ? Qt.alpha(ThemeBackend.surface0, 0.6) : "transparent")
                                    Behavior on color { ColorAnimation { duration: 150 } }

                                    GlassFill {
                                        id: dayGlass
                                        anchors.fill: parent
                                        radius: parent.radius
                                        forceClear: true
                                        allowed: dayMa.containsMouse && !dayCell.selected
                                        tintColor: ThemeBackend.surface0
                                        tintAmount: 0.2
                                        tintStrength: 1.0
                                        press: dayMa.pressed ? 0.8 : 0.25
                                    }

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: window.s(4)
                                        spacing: window.s(2)

                                        Text {
                                            Layout.fillWidth: true
                                            text: dayCell.modelData.day || ""
                                            font.family: ThemeBackend.fontFamily
                                            font.weight: Font.Black
                                            font.pixelSize: window.s(10.5)
                                            color: dayCell.selected ? ThemeBackend.text : ThemeBackend.overlay1
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: dayCell.modelData.icon || ""
                                            font.family: ThemeBackend.fontFamily
                                            font.pixelSize: window.s(15)
                                            color: dayCell.modelData.hex || ThemeBackend.text
                                            horizontalAlignment: Text.AlignHCenter
                                        }

                                        Item {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: window.s(4)
                                            Layout.leftMargin: window.s(4)
                                            Layout.rightMargin: window.s(4)

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: height / 2
                                                color: Qt.alpha(ThemeBackend.overlay0, 0.3)
                                            }

                                            Rectangle {
                                                visible: dayCell.hasRange
                                                height: parent.height
                                                radius: height / 2
                                                x: (dayCell.dMin - window.rangeMin) / dayCell.span * (parent.width - width)
                                                width: Math.max(parent.height, (dayCell.dMax - dayCell.dMin) / dayCell.span * parent.width)
                                                color: dayCell.modelData.hex || window.textAccent
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: dayCell.hasRange ? Math.round(dayCell.dMax) + "°" : "--"
                                            font.family: ThemeBackend.fontFamily
                                            font.weight: Font.Bold
                                            font.pixelSize: window.s(10.5)
                                            color: ThemeBackend.text
                                            horizontalAlignment: Text.AlignHCenter
                                        }
                                    }

                                    MouseArea {
                                        id: dayMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: window.setWeatherView(dayCell.index)
                                    }
                                }
                            }
                        }
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        rowSpacing: window.s(8)
                        columnSpacing: window.s(8)
                        layoutDirection: I18n.layoutDirection

                        Repeater {
                            model: 4

                            Item {
                                id: weatherStatSlot
                                required property int index
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: window.vertical ? window.s(38) : window.s(40)

                                readonly property var forecast: window.weatherData && window.weatherData.forecast[window.targetWeatherView] ? window.weatherData.forecast[window.targetWeatherView] : null

                                Loader {
                                    anchors.fill: parent
                                    active: Festive.decorations && statBtn.isHoveredOrHighlighted
                                    sourceComponent: Component {
                                        CalendarControlChristmasGlow {
                                            glowColor: weatherStatSlot.index % 2 === 0 ? Festive.blue : Festive.gold
                                            activeGlow: true
                                            running: window.visible
                                            spreadX: 16
                                            spreadY: 12
                                        }
                                    }
                                }

                                ClickButton {
                                    id: statBtn
                                    anchors.fill: parent
                                    cornerRadius: window.s(9)
                                    horizontalPadding: window.s(8)

                                    buttonIcon: weatherStatSlot.index === 0 ? "" : weatherStatSlot.index === 1 ? "" : weatherStatSlot.index === 2 ? "" : ""
                                    buttonText: window.weatherData && window.weatherData.offline ? "--" : weatherStatSlot.forecast ? (
                                        weatherStatSlot.index === 0 ? weatherStatSlot.forecast.wind + " " + (Weather.unit === "imperial" ? I18n.t("widgets.weather.mph", "mph") : I18n.t("widgets.weather.kmh", "km/h")) :
                                        weatherStatSlot.index === 1 ? weatherStatSlot.forecast.humidity + "%" :
                                        weatherStatSlot.index === 2 ? weatherStatSlot.forecast.pop + "%" :
                                        weatherStatSlot.forecast.feels_like + "°"
                                    ) : ""
                                    subText: weatherStatSlot.index === 0 ? I18n.t("calendar.weather.wind") : weatherStatSlot.index === 1 ? I18n.t("calendar.weather.humid") : weatherStatSlot.index === 2 ? I18n.t("calendar.weather.rain") : I18n.t("calendar.weather.feels")

                                    iconFontSize: window.s(14)
                                    textFontSize: window.s(11.5)

                                    accentColor: Festive.decorations
                                        ? Qt.tint(window.surface0, Qt.rgba(Festive.blue.r, Festive.blue.g, Festive.blue.b, 0.12))
                                        : window.surface0
                                    textColor: isHoveredOrHighlighted ? (Festive.decorations ? Festive.gold : window.textAccent) : window.overlay0
                                }
                            }
                        }
                    }
                }
            }

                Loader {
                    z: 200
                    anchors.fill: parent
                    active: Festive.decorations
                    sourceComponent: Component {
                        CalendarChristmasOver {
                            popup: window
                        }
                    }
                }
            }
        }
    }
}
