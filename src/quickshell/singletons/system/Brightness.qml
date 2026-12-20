pragma Singleton
import QtQuick
import Quickshell.Io
import "../../"

Item {
    id: root

    property int value: 0
    property string backend: ""
    property bool initialized: false
    readonly property bool isDdc: backend === "ddc"
    readonly property bool isBacklight: backend === "backlight"
    readonly property bool available: backend !== "none"

    property int _pendingPercent: -1
    property bool suppressNextOsd: false
    property bool _silentRefreshPending: false

    function _dispatchPending() {
        if (root._pendingPercent < 0 || setProc.running) return;
        let pct = root._pendingPercent;
        root._pendingPercent = -1;
        setProc.command = ["serpantinum-core", "brightness", "set", String(pct)];
        setProc.running = true;
    }

    function set(percent) {
        let pct = Math.max(0, Math.min(100, Math.round(Number(percent) || 0)));
        root.value = pct;
        root._pendingPercent = pct;
        if (!throttleTimer.running && !setProc.running) throttleTimer.start();
    }

    function flush() {
        if (root._pendingPercent >= 0) {
            throttleTimer.stop();
            root._dispatchPending();
        }
    }

    function toggle() {
        throttleTimer.stop();
        let target = root.value > 0 ? 0 : 100;
        root.value = target;
        root._pendingPercent = target;
        root._dispatchPending();
    }

    function refresh(silent) {
        if (throttleTimer.running || setProc.running || root._pendingPercent >= 0) return;
        if (!refreshProc.running) {
            root._silentRefreshPending = Boolean(silent);
            refreshProc.running = true;
        } else if (silent) {
            root._silentRefreshPending = true;
        }
    }

    Timer {
        id: throttleTimer
        interval: 120
        repeat: false
        onTriggered: root._dispatchPending()
    }

    Process {
        id: setProc
        running: false
        onRunningChanged: {
            if (!running && root._pendingPercent >= 0) {
                Qt.callLater(root._dispatchPending);
            }
        }
    }

    JsonStreamProcess {
        id: watcher
        active: true
        command: ["serpantinum-core", "watch", "brightness"]
        onMessage: json => {
            let state = JSON.parse(json);
            root.backend = state.backend || "";
            let val = state.percent;
            if (typeof val !== "number" || val < 0) return;
            if (!root.initialized) root.initialized = true;
            if (!throttleTimer.running && !setProc.running && root._pendingPercent < 0) {
                root.value = val;
            }
        }
    }

    Process {
        id: refreshProc
        running: false
        command: ["serpantinum-core", "brightness", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                let wasSilent = root._silentRefreshPending;
                root._silentRefreshPending = false;
                let val = parseInt(this.text.trim());
                if (!isNaN(val) && val >= 0) {
                    if (!throttleTimer.running && !setProc.running && root._pendingPercent < 0) {
                        if (wasSilent) root.suppressNextOsd = true;
                        if (!root.initialized) root.initialized = true;
                        root.value = val;
                        root.suppressNextOsd = false;
                    }
                }
            }
        }
    }
}
