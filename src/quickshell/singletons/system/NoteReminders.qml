pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import "../../quickactions/actions/NotesFormat.js" as NotesFormat

Item {
    id: root

    property bool stateLoaded: false
    property var notesList: []

    readonly property var reminderDaysMap: {
        let map = ({});
        let list = root.notesList || [];
        for (let i = 0; i < list.length; i++) {
            let n = list[i];
            let rAt = Number((n && n.remindAt) || 0);
            if (rAt <= 0) continue;
            let d = new Date(rAt);
            let key = d.getFullYear() + "-" + d.getMonth() + "-" + d.getDate();
            if (!map[key]) {
                map[key] = { active: 0, fired: 0, total: 0 };
            }
            map[key].total++;
            if (n.reminded) map[key].fired++;
            else map[key].active++;
        }
        return map;
    }

    function dayReminderInfo(year, month, day) {
        if (year <= 0) return null;
        return root.reminderDaysMap[year + "-" + month + "-" + day] || null;
    }

    function getNoteById(id) {
        if (!id) return null;
        let list = root.notesList || [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].id === id) return list[i];
        }
        return null;
    }

    property var activeReminder: null
    property var pendingTargetNote: null
    signal requestOpenNote(var note, var targetScreen)
    property var pendingQueue: []
    property bool bannerVisible: false
    property bool isHovered: false
    property var targetScreen: null
    property bool pendingTestAfterOsd: false

    property bool hasBannerHost: false
    property real bannerVisualProgress: 0.0
    property bool bannerVisualAnimating: false
    property string testOsdPhase: "idle"
    property bool queuedNewOsdTest: false
    property bool _launchingNextTest: false

    property bool bootReady: false
    property bool unlockReady: typeof ShellSurfaces !== "undefined" ? !ShellSurfaces.isLocked : true
    readonly property bool canDeliver: root.stateLoaded && root.bootReady && root.unlockReady && (typeof ShellSurfaces === "undefined" || !ShellSurfaces.isLocked)

    property int configRevision: 0

    readonly property var osdSettings: {
        let _rev = root.configRevision;
        let st = (typeof Config !== "undefined" && Config.rawSettings) ? Config.rawSettings["osd"] : undefined;
        if (st !== undefined && st !== null) return st;
        if (typeof Config !== "undefined" && typeof Config.getSetting === "function") {
            return Config.getSetting("osd", ({}));
        }
        return ({});
    }

    readonly property int bannerDurationSeconds: {
        let raw = osdSettings.noteReminderDuration !== undefined ? Number(osdSettings.noteReminderDuration) : 7;
        if (!isFinite(raw)) return 7;
        return Math.max(2, Math.min(300, Math.round(raw)));
    }

    onBannerDurationSecondsChanged: {
        if (root.bannerVisible && !root.isHovered) {
            bannerHideTimer.restart();
        }
    }

    property string _lastSavedJson: ""
    property bool _checkingDue: false

    signal notesChanged()

    function getStorageDir() {
        return Caching.getStateDir("quickactions");
    }

    function ensureActive() {
        if (!startupDelayTimer.running && !root.bootReady && (typeof ShellSurfaces === "undefined" || !ShellSurfaces.isLocked)) {
            startupDelayTimer.start();
        }
    }

    FileView {
        id: notesStore
        printErrors: false
        watchChanges: true
        path: root.getStorageDir() + "/notes.json"
        onFileChanged: reload()
        onLoaded: root.restoreNotes(text())
        onLoadFailed: root.restoreNotes("")
    }

    function normalizeNotes(list) {
        if (!Array.isArray(list)) return [];
        let clean = [];
        for (let i = 0; i < list.length; i++) {
            let n = list[i];
            if (!n || n.id === undefined) continue;
            let copy = Object.assign({}, n);
            if (copy.remindAt !== undefined && copy.remindAt !== null) {
                copy.remindAt = Number(copy.remindAt) || 0;
            }
            if (copy.reminded !== undefined) {
                copy.reminded = Boolean(copy.reminded);
            }
            clean.push(copy);
        }
        return clean;
    }

    function restoreNotes(rawText) {
        let txt = (rawText || "").trim();
        if (root.stateLoaded && txt === root._lastSavedJson && txt !== "") {
            return;
        }
        if (txt !== "") {
            try {
                let data = JSON.parse(txt);
                if (Array.isArray(data)) {
                    root.notesList = root.normalizeNotes(data);
                }
            } catch (e) {}
        }
        root.stateLoaded = true;
        root.notesChanged();
        root.reschedule();
    }

    function saveNotesList(newList) {
        let clean = root.normalizeNotes(newList);
        root.notesList = clean;
        let payload = JSON.stringify(clean);
        root._lastSavedJson = payload;
        if (root.stateLoaded) {
            notesStore.setText(payload);
        }
        root.notesChanged();
        root.reschedule();
    }

    function upsertNote(noteObj) {
        if (!noteObj || !noteObj.id) return;
        let list = (root.notesList || []).slice();
        let idx = -1;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === noteObj.id) {
                idx = i;
                break;
            }
        }
        let copy = Object.assign({}, noteObj);
        if (idx !== -1) {
            list[idx] = copy;
        } else {
            list.unshift(copy);
        }
        root.saveNotesList(list);
    }

    function deleteNotesByIds(selectedIds) {
        if (!selectedIds) return;
        let remaining = [];
        let list = root.notesList || [];
        for (let i = 0; i < list.length; i++) {
            if (!selectedIds[list[i].id]) {
                remaining.push(list[i]);
            }
        }
        root.saveNotesList(remaining);
    }

    function togglePinByIds(selectedIds, targetPinned) {
        if (!selectedIds) return;
        let list = (root.notesList || []).map(n => {
            if (selectedIds[n.id]) {
                let copy = Object.assign({}, n);
                copy.pinned = targetPinned;
                return copy;
            }
            return n;
        });
        root.saveNotesList(list);
    }

    function playReminderSound() {
        if (typeof Sounds === "undefined") return;
        let cfg = (typeof Config !== "undefined") ? Config.getSetting("notifications", { "sound": true, "soundFile": "", "dnd": false }) : ({ "sound": true, "soundFile": "", "dnd": false });
        if (cfg && cfg.dnd === true) return;
        let soundEnabled = !cfg || cfg.sound === undefined || cfg.sound === true;
        if (!soundEnabled) return;
        let sf = (cfg && cfg.soundFile) ? String(cfg.soundFile) : "";
        if (sf !== "") {
            Sounds.play(sf);
        } else {
            Sounds.playSfx("notifications/WakeUp.mp3");
        }
    }

    function resolveBannerScreen() {
        if (typeof Compositor !== "undefined" && typeof Compositor.focusedScreen === "function") {
            let fs = Compositor.focusedScreen();
            if (fs) return fs;
        }
        if (typeof OsdController !== "undefined" && OsdController.screen) {
            return OsdController.screen;
        }
        return (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null;
    }

    function enqueueReminder(entry) {
        if (!entry) return;
        let q = (root.pendingQueue || []).slice();
        for (let i = 0; i < q.length; i++) {
            if (q[i].id === entry.id && q[i].remindAt === entry.remindAt) return;
        }
        if (root.bannerVisible && root.activeReminder && root.activeReminder.id === entry.id && root.activeReminder.remindAt === entry.remindAt) {
            return;
        }
        q.push(entry);
        root.pendingQueue = q;
        if (!root.bannerVisible && !queueGapTimer.running) {
            root.presentNextReminder();
        }
    }

    function presentNextReminder() {
        if (!root.canDeliver) return;
        let q = (root.pendingQueue || []).slice();
        if (q.length === 0) return;
        let next = q.shift();
        root.pendingQueue = q;
        root.activeReminder = next;
        root.targetScreen = root.resolveBannerScreen();
        root.bannerVisible = true;
        bannerHideTimer.restart();
        root.playReminderSound();
    }

    function dismissCurrent() {
        bannerHideTimer.stop();
        root.bannerVisible = false;
        if ((root.pendingQueue || []).length > 0 && root.canDeliver) {
            queueGapTimer.restart();
        }
    }

    function pauseHideTimer() {
        root.isHovered = true;
        bannerHideTimer.stop();
    }

    function resumeHideTimer() {
        root.isHovered = false;
        if (root.bannerVisible) {
            bannerHideTimer.restart();
        }
    }

    function scheduleTestAfterOsd() {
        testAfterOsdTimer.stop();
        if (typeof OsdController !== "undefined" && OsdController.isVisible) {
            root.pendingTestAfterOsd = true;
        } else {
            root.pendingTestAfterOsd = false;
            testAfterOsdTimer.start();
        }
    }

    function _isTestOsdBanner(entry) {
        return Boolean(entry && (entry.isTestOsd === true || (entry.id && String(entry.id).indexOf("test_osd_") === 0)));
    }

    function _purgeQueuedTestBanners() {
        let q = root.pendingQueue || [];
        if (q.length === 0) return;
        let kept = [];
        for (let i = 0; i < q.length; i++) {
            if (!root._isTestOsdBanner(q[i])) {
                kept.push(q[i]);
            }
        }
        if (kept.length !== q.length) {
            root.pendingQueue = kept;
        }
    }

    function _osdVisualBusy() {
        return typeof OsdController !== "undefined" && (
            OsdController.isVisible ||
            (OsdController.hasVisualHost && (OsdController.visualAnimating || OsdController.visualProgress > 0.001))
        );
    }

    function _bannerTestVisualBusy() {
        return root._isTestOsdBanner(root.activeReminder) && (
            root.bannerVisible ||
            (root.hasBannerHost && (root.bannerVisualAnimating || root.bannerVisualProgress > 0.001))
        );
    }

    function _dismissTestBannerNow() {
        bannerHideTimer.stop();
        queueGapTimer.stop();
        root.isHovered = false;
        root.bannerVisible = false;
    }

    function _startFreshOsdTest() {
        root.testOsdPhase = "idle";
        root.queuedNewOsdTest = false;
        root._launchingNextTest = false;
        if (typeof ShellSurfaces !== "undefined" && ShellSurfaces.isLocked) return;
        if (typeof OsdController !== "undefined") {
            OsdController.show("volume");
        }
        root.scheduleTestAfterOsd();
    }

    function _finishOsdTestDrain() {
        root.testOsdPhase = "idle";
        if (!root.queuedNewOsdTest) return;
        if (root._bannerTestVisualBusy() || root._osdVisualBusy()) {
            root._drainBeforeFreshOsdTest();
            return;
        }
        root.queuedNewOsdTest = false;
        root._launchingNextTest = true;
        Qt.callLater(root._startFreshOsdTest);
    }

    function _drainBeforeFreshOsdTest() {
        if (root._bannerTestVisualBusy()) {
            if (root.bannerVisible) {
                let bannerOpening = root.hasBannerHost && (root.bannerVisualAnimating || root.bannerVisualProgress < 0.999);
                if (bannerOpening) {
                    bannerHideTimer.stop();
                    root.queuedNewOsdTest = true;
                    root.testOsdPhase = "waiting_banner_open_to_hide";
                    return;
                }
                root._dismissTestBannerNow();
            }
            if (root.hasBannerHost && (root.bannerVisualAnimating || root.bannerVisualProgress > 0.001)) {
                root.queuedNewOsdTest = true;
                root.testOsdPhase = "waiting_banner_close";
                return;
            }
        }

        if (root._osdVisualBusy()) {
            if (OsdController.isVisible) {
                let osdOpening = OsdController.hasVisualHost && (OsdController.visualAnimating || OsdController.visualProgress < 0.999);
                if (osdOpening) {
                    OsdController.cancelHide();
                    root.queuedNewOsdTest = true;
                    root.testOsdPhase = "waiting_osd_open_to_hide";
                    return;
                }
                OsdController.hide();
            }
            if (OsdController.hasVisualHost && (OsdController.visualAnimating || OsdController.visualProgress > 0.001)) {
                root.queuedNewOsdTest = true;
                root.testOsdPhase = "waiting_osd_close";
                return;
            }
        }

        root._startFreshOsdTest();
    }

    function _advanceOsdTestDrain() {
        if (root.testOsdPhase === "idle") return;

        if (root.testOsdPhase === "waiting_banner_open_to_hide") {
            if (!root.bannerVisible) {
                if (!root.hasBannerHost || (!root.bannerVisualAnimating && root.bannerVisualProgress <= 0.001)) {
                    root._finishOsdTestDrain();
                } else {
                    root.testOsdPhase = "waiting_banner_close";
                }
                return;
            }
            if (!root.hasBannerHost || (!root.bannerVisualAnimating && root.bannerVisualProgress >= 0.999)) {
                root._dismissTestBannerNow();
                if (!root.hasBannerHost || (!root.bannerVisualAnimating && root.bannerVisualProgress <= 0.001)) {
                    root._finishOsdTestDrain();
                } else {
                    root.testOsdPhase = "waiting_banner_close";
                }
            }
            return;
        }

        if (root.testOsdPhase === "waiting_banner_close") {
            if (!root.bannerVisible && (!root.hasBannerHost || (!root.bannerVisualAnimating && root.bannerVisualProgress <= 0.001))) {
                root._finishOsdTestDrain();
            }
            return;
        }

        if (root.testOsdPhase === "waiting_osd_open_to_hide") {
            if (typeof OsdController === "undefined" || !OsdController.isVisible) {
                if (typeof OsdController === "undefined" || !OsdController.hasVisualHost || (!OsdController.visualAnimating && OsdController.visualProgress <= 0.001)) {
                    root._finishOsdTestDrain();
                } else {
                    root.testOsdPhase = "waiting_osd_close";
                }
                return;
            }
            if (!OsdController.hasVisualHost || (!OsdController.visualAnimating && OsdController.visualProgress >= 0.999)) {
                OsdController.hide();
                if (!OsdController.hasVisualHost || (!OsdController.visualAnimating && OsdController.visualProgress <= 0.001)) {
                    root._finishOsdTestDrain();
                } else {
                    root.testOsdPhase = "waiting_osd_close";
                }
            }
            return;
        }

        if (root.testOsdPhase === "waiting_osd_close") {
            if (typeof OsdController === "undefined" || (!OsdController.isVisible && (!OsdController.hasVisualHost || (!OsdController.visualAnimating && OsdController.visualProgress <= 0.001)))) {
                root._finishOsdTestDrain();
            }
        }
    }

    function triggerOsdTest() {
        testAfterOsdTimer.stop();
        root.pendingTestAfterOsd = false;
        root._purgeQueuedTestBanners();

        if (root._launchingNextTest) {
            return;
        }
        if (root.testOsdPhase !== "idle") {
            root.queuedNewOsdTest = true;
            return;
        }
        root._drainBeforeFreshOsdTest();
    }

    onBannerVisibleChanged: root._advanceOsdTestDrain()
    onBannerVisualProgressChanged: root._advanceOsdTestDrain()
    onBannerVisualAnimatingChanged: root._advanceOsdTestDrain()

    function openCalendarTarget(scr) {
        let note = root.activeReminder;
        let freshNote = (note && note.id) ? (root.getNoteById(note.id) || note) : note;
        let targetScr = scr || root.targetScreen || root.resolveBannerScreen();
        root.isHovered = false;
        root.dismissCurrent();
        root.pendingTargetNote = freshNote;
        if (typeof ShellRouter !== "undefined") {
            ShellRouter.open("calendar", "", targetScr);
        }
        root.requestOpenNote(freshNote, targetScr);
    }

    function checkDueReminders() {
        if (!root.canDeliver || root._checkingDue) return;
        root._checkingDue = true;
        try {
            let now = Date.now();
            let list = root.notesList || [];
            let dueEntries = [];
            let dirty = false;
            let nextList = [];

            for (let i = 0; i < list.length; i++) {
                let n = list[i];
                let rAt = Number(n.remindAt || 0);
                if (rAt > 0 && !n.reminded && rAt <= now) {
                    let copy = Object.assign({}, n);
                    copy.reminded = true;
                    nextList.push(copy);
                    dueEntries.push({
                        id: copy.id,
                        title: (copy.title && String(copy.title).trim() !== "")
                            ? String(copy.title).trim()
                            : ((typeof I18n !== "undefined") ? I18n.t("quickactions.notes.new_note_title", "New note") : "New note"),
                        content: String(copy.content || ""),
                        remindAt: rAt
                    });
                    dirty = true;
                } else {
                    nextList.push(n);
                }
            }

            if (dirty) {
                dueEntries.sort((a, b) => a.remindAt - b.remindAt);
                root.notesList = nextList;
                let payload = JSON.stringify(nextList);
                root._lastSavedJson = payload;
                notesStore.setText(payload);
                root.notesChanged();

                for (let j = 0; j < dueEntries.length; j++) {
                    root.enqueueReminder(dueEntries[j]);
                }
            }
        } finally {
            root._checkingDue = false;
            root.reschedule();
        }
    }

    function reschedule() {
        dueCheckTimer.stop();
        if (!root.canDeliver) return;

        let now = Date.now();
        let earliest = 0;
        let list = root.notesList || [];
        for (let i = 0; i < list.length; i++) {
            let n = list[i];
            let rAt = Number(n.remindAt || 0);
            if (rAt > 0 && !n.reminded) {
                if (earliest === 0 || rAt < earliest) {
                    earliest = rAt;
                }
            }
        }

        if (earliest === 0) return;

        let diff = earliest - now;
        if (diff <= 0) {
            Qt.callLater(root.checkDueReminders);
            return;
        }
        dueCheckTimer.interval = Math.max(100, Math.min(diff, 15000));
        dueCheckTimer.restart();
    }

    function formatTimeOnly(ts) {
        let fmt = (typeof DateTime !== "undefined" && DateTime.timeFormat) ? DateTime.timeFormat : "HH:mm";
        return NotesFormat.formatReminderTimeOnly(ts, fmt);
    }

    Timer {
        id: startupDelayTimer
        interval: 5000
        running: typeof ShellSurfaces === "undefined" || !ShellSurfaces.isLocked
        repeat: false
        onTriggered: {
            root.bootReady = true;
            root.checkDueReminders();
        }
    }

    Timer {
        id: unlockDelayTimer
        interval: 5000
        running: false
        repeat: false
        onTriggered: {
            root.unlockReady = true;
            root.checkDueReminders();
        }
    }

    Timer {
        id: dueCheckTimer
        interval: 1000
        running: false
        repeat: false
        onTriggered: root.checkDueReminders()
    }

    Timer {
        id: bannerHideTimer
        interval: root.bannerDurationSeconds * 1000
        running: false
        repeat: false
        onTriggered: {
            if (!root.isHovered) {
                root.dismissCurrent();
            }
        }
    }

    Timer {
        id: queueGapTimer
        interval: 340
        running: false
        repeat: false
        onTriggered: {
            if (root.testOsdPhase === "idle" && !root._launchingNextTest) {
                root.presentNextReminder();
            }
        }
    }

    Timer {
        id: testAfterOsdTimer
        interval: 340
        running: false
        repeat: false
        onTriggered: {
            if (root.testOsdPhase !== "idle" || root._launchingNextTest) {
                return;
            }
            if (typeof OsdController !== "undefined" && OsdController.isVisible) {
                root.pendingTestAfterOsd = true;
                return;
            }
            root.bootReady = true;
            root.unlockReady = true;
            let secs = root.bannerDurationSeconds;
            let msg = (typeof I18n !== "undefined")
                ? I18n.t("quickactions.notes.test_reminder_banner", { seconds: secs })
                : "";
            if (!msg || msg === "quickactions.notes.test_reminder_banner") {
                msg = "Test reminder banner — closes in " + secs + "s";
            }
            root.enqueueReminder({
                id: "test_osd_" + Date.now(),
                isTestOsd: true,
                title: msg,
                content: "",
                remindAt: Date.now()
            });
        }
    }

    Connections {
        target: typeof OsdController !== "undefined" ? OsdController : null
        function onIsVisibleChanged() {
            if (root.testOsdPhase !== "idle") {
                root._advanceOsdTestDrain();
                return;
            }
            if (!OsdController.isVisible && root.pendingTestAfterOsd) {
                root.pendingTestAfterOsd = false;
                testAfterOsdTimer.restart();
            }
        }
        function onVisualProgressChanged() {
            root._advanceOsdTestDrain();
        }
        function onVisualAnimatingChanged() {
            root._advanceOsdTestDrain();
        }
    }

    Connections {
        target: typeof Config !== "undefined" ? Config : null
        function onSettingsLoaded() {
            root.configRevision++;
        }
        function onRawSettingsChanged() {
            root.configRevision++;
        }
    }

    Connections {
        target: typeof ShellSurfaces !== "undefined" ? ShellSurfaces : null
        function onIsLockedChanged() {
            if (ShellSurfaces.isLocked) {
                startupDelayTimer.stop();
                unlockDelayTimer.stop();
                dueCheckTimer.stop();
                queueGapTimer.stop();
                testAfterOsdTimer.stop();
                bannerHideTimer.stop();
                root.pendingTestAfterOsd = false;
                root.queuedNewOsdTest = false;
                root._launchingNextTest = false;
                root.testOsdPhase = "idle";
                root.bannerVisible = false;
                root.bootReady = true;
                root.unlockReady = false;
            } else {
                startupDelayTimer.stop();
                root.bootReady = true;
                root.unlockReady = false;
                unlockDelayTimer.restart();
            }
        }
    }

    Connections {
        target: typeof DateTime !== "undefined" ? DateTime : null
        function onNowChanged() {
            if (root.canDeliver) {
                root.reschedule();
            }
        }
    }

    IpcHandler {
        target: "noteReminders"

        function checkNow(): void {
            root.checkDueReminders();
        }

        function triggerOsdTest(): void {
            root.triggerOsdTest();
        }

        function triggerTest(title: string): void {
            let t = (title && title.trim() !== "") ? title.trim() : I18n.t("quickactions.notes.new_note_title", "New note");
            root.bootReady = true;
            root.unlockReady = true;
            root.enqueueReminder({
                id: "test_" + Date.now(),
                title: t,
                content: "",
                remindAt: Date.now()
            });
        }
    }

    Component.onCompleted: {
        if (typeof ShellSurfaces !== "undefined" && ShellSurfaces.isLocked) {
            startupDelayTimer.stop();
            root.bootReady = true;
            root.unlockReady = false;
        }
    }
}
