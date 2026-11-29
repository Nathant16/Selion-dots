pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

CompositorStateBase {
    id: root

    property var windows: []
    signal windowsUpdated()

    property string keyboardLayout: ""
    property string shortKeyboardLayout: "US"
    property bool keyboardReady: false

    property int workspaceSubscribers: 0
    property int windowSubscribers: 0
    property int keyboardSubscribers: 0
    property int minimapSubscribers: 0

    property real cameraX: 0
    property real cameraY: 0
    property real zoom: 1.0
    property real screenWidth: 1920
    property real screenHeight: 1080
    property var outputsList: []
    property var outputsByName: ({})
    property string activeOutputName: ""
    property int outputsRevision: 0
    property var bookmarks: ({ "1": [0, 0], "2": [2500, 0], "3": [5000, 0], "4": [7500, 0], "5": [10000, 0], "6": [12500, 0], "7": [15000, 0], "8": [17500, 0], "9": [20000, 0] })
    property int bookmarksRevision: 0

    signal bookmarksUpdated()
    signal outputsUpdated()
    signal cameraMoved(real cx, real cy, real zoom)
    signal outputCameraMoved(string outputName, real cx, real cy, real zoom)

    readonly property bool needsWatch: Compositor.name === "driftwm" && (workspaceSubscribers + windowSubscribers + keyboardSubscribers + minimapSubscribers) > 0

    // Keep base.watching false so serpantinum-core is not executed for driftwm
    watching: false

    function subscribe() {
        workspaceSubscribers++;
    }

    function unsubscribe() {
        workspaceSubscribers = Math.max(0, workspaceSubscribers - 1);
    }

    function subscribeWindows() {
        windowSubscribers++;
    }

    function unsubscribeWindows() {
        windowSubscribers = Math.max(0, windowSubscribers - 1);
    }

    function subscribeKeyboard() {
        keyboardSubscribers++;
    }

    function unsubscribeKeyboard() {
        keyboardSubscribers = Math.max(0, keyboardSubscribers - 1);
    }

    function subscribeMinimap() {
        minimapSubscribers++;
    }

    function unsubscribeMinimap() {
        minimapSubscribers = Math.max(0, minimapSubscribers - 1);
    }

    function focusWorkspace(index) {
        Quickshell.execDetached(["driftwm", "msg", "action", "go-to-bookmark", String(index + 1)]);
    }

    function setCamera(x, y) {
        Quickshell.execDetached(["driftwm", "msg", "camera", String(Math.round(x)), String(Math.round(y))]);
    }

    function setZoom(level) {
        let clamped = Math.max(0.1, Math.min(1.0, level));
        Quickshell.execDetached(["driftwm", "msg", "zoom", clamped.toFixed(2)]);
    }

    function zoomIn() {
        Quickshell.execDetached(["driftwm", "msg", "action", "zoom-in"]);
    }

    function zoomOut() {
        Quickshell.execDetached(["driftwm", "msg", "action", "zoom-out"]);
    }

    function zoomReset() {
        Quickshell.execDetached(["driftwm", "msg", "action", "zoom-reset"]);
    }

    function zoomToFit() {
        Quickshell.execDetached(["driftwm", "msg", "action", "zoom-to-fit"]);
    }

    function moveWindowToWorkspace(index) {
        Quickshell.execDetached(["driftwm", "msg", "action", "move-to-bookmark", String(index + 1)]);
    }

    function moveWindow(id, x, y) {
        if (id === undefined || id === null) return;
        Quickshell.execDetached(["driftwm", "msg", "move", "--id", String(id), String(Math.round(x)), String(Math.round(y))]);
    }

    function focusWindow(id) {
        if (id === undefined || id === null) return;
        Quickshell.execDetached(["driftwm", "msg", "focus", "--id", String(id)]);
    }

    function relaunchWindow(id) {
        if (id === undefined || id === null) return;
        Quickshell.execDetached(["driftwm", "msg", "relaunch", "--id", String(id)]);
    }

    function closeWindow(id) {
        if (id === undefined || id === null) return;
        Quickshell.execDetached(["driftwm", "msg", "close", "--id", String(id)]);
    }

    function switchLayout() {
        Quickshell.execDetached(["driftwm", "msg", "action", "switch-layout", "next"]);
    }

    property real lastBookmarkInitAt: 0

    function linearBookmarks() {
        let bms = ({});
        for (let i = 1; i <= 9; i++) bms[String(i)] = [(i - 1) * 2500, 0];
        return bms;
    }

    function initBookmarks() {
        // Throttle writes so a failing direct call cannot spawn a process storm
        // through the periodic refresh timer.
        let now = Date.now();
        if (now - lastBookmarkInitAt < 2000) return;
        lastBookmarkInitAt = now;

        // Update the local copy immediately so the minimap and the bar snap to
        // the linear layout while the compositor commands are in flight.
        root.bookmarks = linearBookmarks();
        root.bookmarksRevision++;
        root.bookmarksUpdated();

        let script = "for i in 1 2 3 4 5 6 7 8 9; do driftwm msg bookmark \$i \$(( (i-1)*2500 )) 0 >/dev/null 2>&1; done";
        Quickshell.execDetached(["sh", "-c", script]);
        bookmarkRefreshTimer.restart();
    }

    function _nearestBookmarkIndex(px, py, bms) {
        let bestDist = Infinity;
        let bestIdx = 0;
        let map = bms || root.bookmarks;
        for (let i = 1; i <= 9; i++) {
            let key = String(i);
            let bx = (map && map[key] && Array.isArray(map[key])) ? (Number(map[key][0]) || 0) : ((i - 1) * 2500);
            let by = (map && map[key] && Array.isArray(map[key])) ? (Number(map[key][1]) || 0) : 0;
            let d = Math.hypot(px - bx, py - by);
            if (d < bestDist) {
                bestDist = d;
                bestIdx = i - 1;
            }
        }
        return bestIdx;
    }

    function _bookmarkIndexFrom(bookmarkVal, camArr, bms) {
        if (bookmarkVal !== null && bookmarkVal !== undefined) {
            let parsed = parseInt(bookmarkVal, 10);
            if (!isNaN(parsed) && parsed >= 1 && parsed <= 9) {
                return parsed - 1;
            }
        }
        if (camArr && Array.isArray(camArr) && camArr.length >= 2) {
            return _nearestBookmarkIndex(Number(camArr[0]) || 0, Number(camArr[1]) || 0, bms);
        }
        return -1;
    }

    function outputState(outputName) {
        if (outputName && root.outputsByName && root.outputsByName[outputName]) {
            return root.outputsByName[outputName];
        }
        if (root.activeOutputName && root.outputsByName && root.outputsByName[root.activeOutputName]) {
            return root.outputsByName[root.activeOutputName];
        }
        return {
            name: outputName || root.activeOutputName || "",
            camera: [root.cameraX, root.cameraY],
            zoom: root.zoom,
            size: [root.screenWidth || 1920, root.screenHeight || 1080],
            active: true,
            active_bookmark: String(root.activeIndex + 1)
        };
    }

    function handleDriftState(state) {
        if (!state) return;

        let bms = root.bookmarks;
        let rawOuts = (state.outputs && Array.isArray(state.outputs)) ? state.outputs : [];
        let nextOutputsList = [];
        let nextOutputsByName = {};
        let nextIndicesByOutput = {};
        let movedOutputs = [];
        let activeOut = null;

        for (let i = 0; i < rawOuts.length; i++) {
            let o = rawOuts[i];
            if (!o || !o.name) continue;
            let oName = String(o.name);
            let ocx = (o.camera && Array.isArray(o.camera) && o.camera.length >= 2 && !isNaN(Number(o.camera[0]))) ? Number(o.camera[0]) : 0;
            let ocy = (o.camera && Array.isArray(o.camera) && o.camera.length >= 2 && !isNaN(Number(o.camera[1]))) ? Number(o.camera[1]) : 0;
            let oz = (o.zoom !== undefined && o.zoom !== null && !isNaN(Number(o.zoom)) && Number(o.zoom) > 0) ? Number(o.zoom) : 1.0;
            let osw = (o.size && Array.isArray(o.size) && o.size.length >= 2 && Number(o.size[0]) > 0) ? Number(o.size[0]) : 1920;
            let osh = (o.size && Array.isArray(o.size) && o.size.length >= 2 && Number(o.size[1]) > 0) ? Number(o.size[1]) : 1080;
            let isAct = Boolean(o.active || o.focused);
            let oBmIdx = _bookmarkIndexFrom(o.active_bookmark, [ocx, ocy], bms);
            if (oBmIdx < 0) oBmIdx = 0;

            let normOut = {
                name: oName,
                camera: [ocx, ocy],
                zoom: oz,
                size: [osw, osh],
                active: isAct,
                active_bookmark: String(oBmIdx + 1)
            };
            nextOutputsList.push(normOut);
            nextOutputsByName[oName] = normOut;
            nextIndicesByOutput[oName] = oBmIdx;
            if (isAct && !activeOut) activeOut = normOut;

            let prevOut = root.outputsByName ? root.outputsByName[oName] : null;
            if (prevOut && prevOut.camera) {
                let pcx = Number(prevOut.camera[0]) || 0;
                let pcy = Number(prevOut.camera[1]) || 0;
                let pz = Number(prevOut.zoom) || 1.0;
                if (Math.abs(ocx - pcx) > 0.05 || Math.abs(ocy - pcy) > 0.05 || Math.abs(oz - pz) > 0.001) {
                    movedOutputs.push(normOut);
                }
            }
        }

        if (!activeOut && nextOutputsList.length > 0) {
            activeOut = nextOutputsList[0];
        }

        let nextActiveName = activeOut ? activeOut.name : "";
        if (root.activeOutputName !== nextActiveName) {
            root.activeOutputName = nextActiveName;
        }
        root.assign("activeIndicesByOutput", nextIndicesByOutput);
        let outputsChanged = root.assign("outputsList", nextOutputsList);
        if (outputsChanged) {
            root.outputsByName = nextOutputsByName;
            root.outputsRevision++;
        }

        // 1. Active Workspace / Bookmark (for the active output, not hardcoded outputs[0])
        let actIdx = activeOut
            ? _bookmarkIndexFrom(activeOut.active_bookmark, activeOut.camera, bms)
            : _bookmarkIndexFrom(state.active_bookmark, state.camera, bms);
        if (actIdx < 0) actIdx = 0;
        if (root.activeIndex !== actIdx) {
            root.activeIndex = actIdx;
            root.refreshBookmarks();
        }

        // Occupied workspaces based on window positions relative to saved bookmarks
        let rawWins = Array.isArray(state.windows) ? state.windows : [];
        let wins = [];
        let occ = {};

        for (let i = 0; i < rawWins.length; i++) {
            let w = rawWins[i];
            if (!w || w.is_widget) continue;
            wins.push(w);
            if (w.position && Array.isArray(w.position)) {
                let wx = Number(w.position[0]) || 0;
                let wy = Number(w.position[1]) || 0;
                occ[_nearestBookmarkIndex(wx, wy, bms)] = true;
            }
        }

        root.assign("occupiedMap", occ);

        // 2. Windows list
        if (root.assign("windows", wins)) {
            root.windowsUpdated();
        }

        // 3. Keyboard Layout
        let rawFull = (state.layout !== undefined && state.layout !== null) ? String(state.layout).trim() : "";
        let rawShort = (state.layout_short !== undefined && state.layout_short !== null) ? String(state.layout_short).trim().toUpperCase() : "";
        if (rawFull !== "" || rawShort !== "") {
            let nextFull = rawFull !== "" ? rawFull : rawShort;
            let nextShort = rawShort !== "" ? rawShort : nextFull.substring(0, 2).toUpperCase();
            // Assign full layout before short code so listeners reading keyboardLayout
            // on shortKeyboardLayoutChanged never observe the previous layout.
            if (root.keyboardLayout !== nextFull) root.keyboardLayout = nextFull;
            if (root.shortKeyboardLayout !== nextShort) root.shortKeyboardLayout = nextShort;
            if (!root.keyboardReady) root.keyboardReady = true;
        }

        // 4. Camera & Zoom for active output
        let cx = root.cameraX;
        let cy = root.cameraY;
        let z = root.zoom;
        if (activeOut) {
            root.screenWidth = activeOut.size[0];
            root.screenHeight = activeOut.size[1];
            cx = activeOut.camera[0];
            cy = activeOut.camera[1];
            z = activeOut.zoom;
        } else {
            if (state.camera && Array.isArray(state.camera) && state.camera.length >= 2) {
                let scx = Number(state.camera[0]);
                let scy = Number(state.camera[1]);
                if (!isNaN(scx)) cx = scx;
                if (!isNaN(scy)) cy = scy;
            }
            if (state.zoom !== undefined && state.zoom !== null) {
                let sz = Number(state.zoom);
                if (!isNaN(sz) && sz > 0) z = sz;
            }
        }

        let moved = (Math.abs(cx - root.cameraX) > 0.05 || Math.abs(cy - root.cameraY) > 0.05 || Math.abs(z - root.zoom) > 0.001);
        root.cameraX = cx;
        root.cameraY = cy;
        root.zoom = z;
        if (outputsChanged) {
            root.outputsUpdated();
        }
        for (let m = 0; m < movedOutputs.length; m++) {
            let mo = movedOutputs[m];
            root.outputCameraMoved(mo.name, mo.camera[0], mo.camera[1], mo.zoom);
        }
        if (moved) {
            root.cameraMoved(cx, cy, z);
        }
    }

    function applyBookmarkList(raw) {
        let str = raw ? String(raw).trim() : "";
        if (!str) return;
        let obj;
        try {
            obj = JSON.parse(str);
        } catch (e) {
            return;
        }
        if (!obj || !obj.Ok || !obj.Ok.Bookmarks) return;
        let bms = obj.Ok.Bookmarks;
        let broken = false;
        for (let i = 1; i <= 9; i++) {
            let expectedX = (i - 1) * 2500;
            let expectedY = 0;
            let bm = bms[String(i)];
            if (!bm || !Array.isArray(bm) || Number(bm[0]) !== expectedX || Number(bm[1]) !== expectedY) {
                broken = true;
                break;
            }
        }
        if (broken) {
            root.initBookmarks();
        } else {
            root.bookmarks = bms;
            root.bookmarksRevision++;
            root.bookmarksUpdated();
        }
    }

    Process {
        id: bookmarksProc
        command: ["driftwm", "msg", "bookmark", "--json"]
        // `driftwm msg ... --json` prints pretty-printed JSON, so the reply must
        // be collected whole. SplitParser (line-by-line) always failed here and
        // left the four-corner default bookmarks in place.
        stdout: StdioCollector {
            id: bookmarksOut
            onStreamFinished: root.applyBookmarkList(bookmarksOut.text)
        }
    }

    function refreshBookmarks() {
        if (Compositor.name === "driftwm" && !bookmarksProc.running) {
            bookmarksProc.running = true;
        }
    }

    Process {
        id: driftProc
        running: root.needsWatch
        command: ["driftwm", "msg", "subscribe", "--json"]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                let str = data ? data.trim() : "";
                if (!str) return;
                let obj;
                try {
                    obj = JSON.parse(str);
                } catch (e) {
                    return;
                }
                if (!obj) return;
                let state = obj.State || (obj.Ok && obj.Ok.State);
                if (state) root.handleDriftState(state);
            }
        }
        onExited: {
            if (root.needsWatch) driftRestart.restart();
        }
    }

    Timer {
        id: driftRestart
        interval: 1000
        repeat: false
        onTriggered: {
            if (root.needsWatch && !driftProc.running) driftProc.running = true;
        }
    }

    Timer {
        id: bookmarkRefreshTimer
        interval: 300
        repeat: false
        onTriggered: refreshBookmarks()
    }

    Timer {
        id: periodicBookmarkTimer
        running: root.needsWatch && root.minimapSubscribers > 0
        interval: 1500
        repeat: true
        onTriggered: root.refreshBookmarks()
    }

    Component.onCompleted: {
        if (Compositor.name === "driftwm") {
            refreshBookmarks();
        }
    }
}
