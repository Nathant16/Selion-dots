pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

RefCountedService {
    id: root

    property bool isRecording: false
    property int recSeconds: 0
    property real recStartEpoch: 0
    property bool recDirReady: false
    property bool _checkPending: false
    readonly property string recTimeFormatted: String(Math.floor(recSeconds / 60)).padStart(2, "0") + ":" + String(recSeconds % 60).padStart(2, "0")
    readonly property string recCacheDir: Caching.xdgRuntimeDir !== "" ? Caching.getRunDir("recording") : (Caching.cacheDir ? Caching.getCacheDir("recording") : "")
    readonly property bool watching: active && recCacheDir !== ""

    function _runCheck() {
        if (!watching || !recCacheDir) return;
        if (recCheckProc.running) {
            _checkPending = true;
            return;
        }
        recCheckProc.running = true;
    }

    function ensureReadyAndCheck() {
        if (!watching || !recCacheDir) return;
        if (!recDirReady) {
            if (!recDirProc.running) {
                recDirProc.running = true;
            }
            return;
        }
        _runCheck();
    }

    function checkRecording() {
        ensureReadyAndCheck();
    }

    onIsRecordingChanged: {
        if (!isRecording) {
            recSeconds = 0;
            recStartEpoch = 0;
        }
    }

    onRecCacheDirChanged: {
        recDirReady = false;
        if (watching) ensureReadyAndCheck();
    }

    onWatchingChanged: {
        if (watching) {
            ensureReadyAndCheck();
        } else {
            _checkPending = false;
            recDirProc.running = false;
            recCheckProc.running = false;
            recDirReady = false;
        }
    }

    Component.onCompleted: {
        if (watching) ensureReadyAndCheck();
    }

    IpcHandler {
        target: "recording"
        function refresh(): void {
            root.ensureReadyAndCheck();
        }
    }

    // Create the runtime directory before binding FileView.path so inotify attaches reliably.
    Process {
        id: recDirProc
        command: root.recCacheDir ? ["mkdir", "-p", root.recCacheDir] : []
        onExited: exitCode => {
            if (exitCode === 0 && root.watching && root.recCacheDir !== "") {
                root.recDirReady = true;
                root._runCheck();
            }
        }
    }

    Process {
        id: recCheckProc
        command: root.recCacheDir ? [
            "bash", "-c",
            "d=\"$1\"; if [ -f \"$d/rec_pid\" ] && [ -f \"$d/rec_start_epoch\" ]; then p=$(cat \"$d/rec_pid\" 2>/dev/null); if [ -n \"$p\" ] && kill -0 \"$p\" 2>/dev/null; then cat \"$d/rec_start_epoch\" 2>/dev/null; else echo 'NONE'; fi; else echo 'NONE'; fi",
            "_", root.recCacheDir
        ] : []
        stdout: StdioCollector {
            id: recCheckOut
            onStreamFinished: {
                let txt = recCheckOut.text.trim();
                let epoch = parseInt(txt);
                if (!isNaN(epoch) && epoch > 0) {
                    root.recStartEpoch = epoch;
                    root.recSeconds = Math.max(0, Math.floor(Date.now() / 1000 - epoch));
                    root.isRecording = true;
                } else {
                    root.isRecording = false;
                }
            }
        }
        onExited: {
            if (root._checkPending) {
                root._checkPending = false;
                if (root.watching && root.recCacheDir !== "") {
                    running = true;
                }
            }
        }
    }

    FileView {
        id: recPidView
        path: (root.watching && root.recDirReady && root.recCacheDir) ? (root.recCacheDir + "/rec_pid") : ""
        watchChanges: root.watching && root.recDirReady
        printErrors: false
        onFileChanged: root.checkRecording()
    }

    Timer {
        interval: 1000
        running: root.watching && root.isRecording
        repeat: true
        onTriggered: {
            root.recSeconds = Math.max(0, Math.floor(Date.now() / 1000 - root.recStartEpoch));
            if (root.recSeconds % 5 === 0) root.checkRecording();
        }
    }
}
