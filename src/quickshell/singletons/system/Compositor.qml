pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../"

Item {
    id: root

    property string detectedName: {
        const sessionDesktop = (Quickshell.env("XDG_SESSION_DESKTOP") || Quickshell.env("DESKTOP_SESSION") || "").toLowerCase();
        const desktop = ((typeof SystemInfo !== "undefined" && SystemInfo.desktopEnv) ? SystemInfo.desktopEnv : (Quickshell.env("XDG_CURRENT_DESKTOP") || "")).toLowerCase();
        const combined = sessionDesktop + " " + desktop;
        if (combined.indexOf("drift") !== -1) return "driftwm";
        if (combined.indexOf("umbriel") !== -1) return "umbriel";
        if (combined.indexOf("mango") !== -1) return "mango";
        if (combined.indexOf("sway") !== -1) return "sway";
        if (combined.indexOf("niri") !== -1) return "niri";
        if (combined.indexOf("hypr") !== -1) return "hyprland";
        if (Quickshell.env("DRIFTWM_SOCKET")) return "driftwm";
        if (Quickshell.env("UMBRIEL_SOCKET")) return "umbriel";
        if (Quickshell.env("MANGO_INSTANCE_SIGNATURE")) return "mango";
        if (Quickshell.env("SWAYSOCK")) return "sway";
        if (Quickshell.env("NIRI_SOCKET")) return "niri";
        if (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")) return "hyprland";
        return "unknown";
    }

    readonly property string name: detectedName

    Process {
        id: compDetector
        running: root.detectedName === "unknown"
        command: [
            "bash",
            "-c",
            "uid=$(id -u); " +
            "rdir=\"${XDG_RUNTIME_DIR:-/run/user/$uid}\"; " +
            "if [ -n \"$DRIFTWM_SOCKET\" ] && [ -S \"$DRIFTWM_SOCKET\" ]; then echo driftwm; exit 0; fi; " +
            "if [ -n \"$HYPRLAND_INSTANCE_SIGNATURE\" ] && [ -S \"$rdir/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket.sock\" ]; then echo hyprland; exit 0; fi; " +
            "if [ -n \"$NIRI_SOCKET\" ] && [ -S \"$NIRI_SOCKET\" ]; then echo niri; exit 0; fi; " +
            "if [ -n \"$SWAYSOCK\" ] && [ -S \"$SWAYSOCK\" ]; then echo sway; exit 0; fi; " +
            "if [ -n \"$MANGO_INSTANCE_SIGNATURE\" ]; then echo mango; exit 0; fi; " +
            "if [ -n \"$UMBRIEL_SOCKET\" ] && [ -S \"$UMBRIEL_SOCKET\" ]; then echo umbriel; exit 0; fi; " +
            "if pgrep -x driftwm >/dev/null 2>&1; then echo driftwm; exit 0; fi; " +
            "if pgrep -x Hyprland >/dev/null 2>&1; then echo hyprland; exit 0; fi; " +
            "if pgrep -x niri >/dev/null 2>&1; then echo niri; exit 0; fi; " +
            "if pgrep -x sway >/dev/null 2>&1; then echo sway; exit 0; fi; " +
            "if pgrep -x mango >/dev/null 2>&1; then echo mango; exit 0; fi; " +
            "if pgrep -x umbriel >/dev/null 2>&1; then echo umbriel; exit 0; fi; " +
            "if ls \"$rdir\"/driftwm/*.sock >/dev/null 2>&1; then echo driftwm; exit 0; fi; " +
            "if ls \"$rdir\"/hypr/*/.socket.sock >/dev/null 2>&1; then echo hyprland; exit 0; fi; " +
            "if ls \"$rdir\"/niri*.sock >/dev/null 2>&1; then echo niri; exit 0; fi; " +
            "if ls \"$rdir\"/sway-ipc*.sock >/dev/null 2>&1; then echo sway; exit 0; fi; " +
            "if ls \"$rdir\"/mango*.sock >/dev/null 2>&1; then echo mango; exit 0; fi; " +
            "if ls \"$rdir\"/umbriel*.sock >/dev/null 2>&1; then echo umbriel; exit 0; fi; " +
            "echo unknown"
        ]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                let s = data.trim();
                if (s && s.length > 0 && s !== "unknown") {
                    root.detectedName = s;
                }
            }
        }
    }

    readonly property int interactiveKeyboardFocus: name === "mango" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    readonly property bool requiresBottomExclusionLayer: name === "mango"
    readonly property bool supportsPerMonitorWorkspaceNumbering: name === "hyprland"
    readonly property bool hasOverviewBackdrop: name === "niri"

    property int workspacesRevision: 0
    property int _fullscreenRevision: 0
    property bool _wsBumpQueued: false
    property bool _fsBumpQueued: false

    function _bumpWorkspaces() {
        if (root._wsBumpQueued) return;
        root._wsBumpQueued = true;
        Qt.callLater(root._flushWorkspacesBump);
    }

    function _flushWorkspacesBump() {
        root._wsBumpQueued = false;
        root.workspacesRevision++;
    }

    function _bumpFullscreen() {
        if (root._fsBumpQueued) return;
        root._fsBumpQueued = true;
        Qt.callLater(root._flushFullscreenBump);
    }

    function _flushFullscreenBump() {
        root._fsBumpQueued = false;
        root._fullscreenRevision++;
    }
    property bool _ready: false
    property int _screenCount: 0
    property double _suppressMonitorSyncUntilMs: 0
    signal monitorRecoveryCompleted()

    function refreshScreenCount() {
        root._screenCount = root._screensList().length;
    }

    function suppressMonitorSyncUntil(durationMs) {
        let dur = Math.max(0, Number(durationMs) || 0);
        let target = Date.now() + dur;
        if (target > root._suppressMonitorSyncUntilMs) {
            root._suppressMonitorSyncUntilMs = target;
        }
        if (monitorSyncDebounceTimer.running) {
            monitorSyncDebounceTimer.stop();
        }
    }

    function scheduleMonitorSync(delayMs) {
        if (!root._ready) return;
        if (Date.now() < root._suppressMonitorSyncUntilMs) return;
        monitorSyncDebounceTimer.interval = delayMs !== undefined ? delayMs : 650;
        monitorSyncDebounceTimer.restart();
    }

    function runMonitorSync() {
        if (!root._ready) return;
        if (Date.now() < root._suppressMonitorSyncUntilMs) return;
        if (!monitorSyncProc.running) {
            monitorSyncProc._didSync = false;
            monitorSyncProc.running = true;
        }
    }

    function scheduleEnsureActiveMonitor() {
        if (!root._ready) return;
        let prevCount = root._screenCount;
        root.refreshScreenCount();
        if (root._screenCount === 0) {
            ensureActiveDebounceTimer.restart();
        } else if (root._screenCount !== prevCount) {
            root.scheduleMonitorSync(650);
        }
    }

    function runEnsureActiveMonitor() {
        if (!ensureActiveMonitorProc.running) {
            ensureActiveMonitorProc._didRecover = false;
            ensureActiveMonitorProc.running = true;
        }
    }

    Timer {
        id: monitorSyncDebounceTimer
        interval: 650
        repeat: false
        onTriggered: root.runMonitorSync()
    }

    Process {
        id: monitorSyncProc
        property bool _didSync: false
        command: {
            let script = (typeof Caching !== "undefined" && Caching.serpantinumDir)
                ? (Caching.serpantinumDir + "/scripts/system/monitor_manager.py")
                : "";
            if (!script) return ["true"];
            let cmd = ["python3", script, "repair", "--apply"];
            if (root.name && root.name !== "unknown") {
                cmd.push("--compositor", root.name);
            }
            return cmd;
        }
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                let line = data.trim();
                if (!line) return;
                try {
                    let parsed = JSON.parse(line);
                    if (parsed) {
                        let hasApplied = parsed.applied_outputs && parsed.applied_outputs.length > 0;
                        let hasCfg = parsed.repaired_configs && Object.keys(parsed.repaired_configs).length > 0;
                        let hasSettings = parsed.repaired_settings && Object.keys(parsed.repaired_settings).length > 0;
                        if (hasApplied || hasCfg || hasSettings) {
                            monitorSyncProc._didSync = true;
                        }
                    }
                } catch (e) {}
            }
        }
        onExited: {
            if (monitorSyncProc._didSync) {
                monitorSyncProc._didSync = false;
                root.monitorRecoveryCompleted();
            }
        }
    }

    Timer {
        id: ensureActiveDebounceTimer
        interval: 250
        repeat: false
        onTriggered: {
            root.refreshScreenCount();
            if (root._screenCount === 0) {
                root.runEnsureActiveMonitor();
            }
        }
    }

    Timer {
        id: zeroScreensWatchdog
        interval: 1500
        repeat: true
        running: root._ready && root._screenCount === 0
        onTriggered: root.runEnsureActiveMonitor()
    }

    Process {
        id: ensureActiveMonitorProc
        property bool _didRecover: false
        command: {
            let script = (typeof Caching !== "undefined" && Caching.serpantinumDir)
                ? (Caching.serpantinumDir + "/scripts/system/monitor_manager.py")
                : "";
            if (!script) return ["true"];
            let cmd = ["python3", script, "ensure-active"];
            if (root.name && root.name !== "unknown") {
                cmd.push("--compositor", root.name);
            }
            return cmd;
        }
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                let line = data.trim();
                if (!line) return;
                try {
                    let parsed = JSON.parse(line);
                    if (parsed && parsed.recovered) {
                        ensureActiveMonitorProc._didRecover = true;
                    }
                } catch (e) {}
            }
        }
        onExited: {
            if (ensureActiveMonitorProc._didRecover) {
                ensureActiveMonitorProc._didRecover = false;
                root.monitorRecoveryCompleted();
            }
        }
    }

    Component.onCompleted: {
        root.refreshScreenCount();
        root._ready = true;
        root._syncActiveToplevelTarget();
        if (root._screenCount === 0) {
            ensureActiveDebounceTimer.restart();
        }
        root.scheduleMonitorSync(1200);
    }

    Component.onDestruction: {
        activeToplevelConn.target = null;
    }

    function _syncActiveToplevelTarget() {
        let raw = (root._ready && typeof ToplevelManager !== "undefined") ? ToplevelManager.activeToplevel : null;
        let t = (raw !== undefined && raw !== null) ? raw : null;
        if (activeToplevelConn.target !== t) activeToplevelConn.target = t;
    }

    function _stateSingleton() {
        if (root.name === "niri") return NiriState;
        if (root.name === "driftwm" && typeof DriftState !== "undefined") return DriftState;
        if (root.name === "sway") return SwayState;
        if (root.name === "mango") return MangoState;
        if (root.name === "umbriel") return UmbrielState;
        return null;
    }

    function _screensList() {
        let out = [];
        try {
            let screens = Quickshell.screens;
            if (!screens) return out;
            let len = screens.length !== undefined ? screens.length : (screens.count !== undefined ? screens.count : 0);
            for (let i = 0; i < len; i++) {
                let s = screens[i] !== undefined ? screens[i] : (typeof screens.get === "function" ? screens.get(i) : null);
                if (s) out.push(s);
            }
        } catch (e) {}
        return out;
    }

    function _sanitizeName(screenName) {
        return String(screenName || "").trim().replace(/[^a-zA-Z0-9_-]/g, "_");
    }

    function compareMonitorNames(aName, bName) {
        let aText = String(aName || "").trim();
        let bText = String(bName || "").trim();
        let aParts = aText.toLowerCase().match(/\d+|\D+/g) || [];
        let bParts = bText.toLowerCase().match(/\d+|\D+/g) || [];
        let len = Math.min(aParts.length, bParts.length);
        for (let i = 0; i < len; i++) {
            let ap = aParts[i];
            let bp = bParts[i];
            let aIsNum = /^\d+$/.test(ap);
            let bIsNum = /^\d+$/.test(bp);
            if (aIsNum && bIsNum) {
                let diff = parseInt(ap, 10) - parseInt(bp, 10);
                if (diff !== 0) return diff;
            } else if (aIsNum !== bIsNum) {
                return aIsNum ? -1 : 1;
            } else if (ap !== bp) {
                return ap < bp ? -1 : 1;
            }
        }
        if (aParts.length !== bParts.length) return aParts.length - bParts.length;
        if (aText === bText) return 0;
        return aText < bText ? -1 : 1;
    }

    function sortMonitors(list) {
        if (!Array.isArray(list)) return [];
        return list.slice().sort(function(a, b) {
            let aName = (typeof a === "string") ? a : (a && a.name ? a.name : "");
            let bName = (typeof b === "string") ? b : (b && b.name ? b.name : "");
            return root.compareMonitorNames(aName, bName);
        });
    }

    function _shellQuote(val) {
        return "'" + String(val || "").replace(/'/g, "'\\''") + "'";
    }

    function subscribe() {
        let s = _stateSingleton();
        if (s) s.subscribe();
    }

    function unsubscribe() {
        let s = _stateSingleton();
        if (s) s.unsubscribe();
    }

    function screenByName(screenName) {
        if (screenName === undefined || screenName === null) return null;
        let raw = String(screenName).trim();
        if (raw === "") return null;
        let safeRaw = _sanitizeName(raw);
        let screens = _screensList();

        for (let i = 0; i < screens.length; i++) {
            let s = screens[i];
            if (!s || !s.name) continue;
            let nm = String(s.name).trim();
            let safeNm = _sanitizeName(nm);
            if (nm === raw || safeNm === raw || safeNm === safeRaw) return s;
        }

        let rawLower = raw.toLowerCase();
        let safeLower = safeRaw.toLowerCase();
        for (let i = 0; i < screens.length; i++) {
            let s = screens[i];
            if (!s || !s.name) continue;
            let nmLower = String(s.name).trim().toLowerCase();
            let safeNmLower = _sanitizeName(nmLower).toLowerCase();
            if (nmLower === rawLower || safeNmLower === rawLower || safeNmLower === safeLower) return s;
        }

        return null;
    }

    function focusedScreen() {
        try {
            if (root.name === "hyprland" && typeof Hyprland !== "undefined") {
                let monName = "";
                if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) {
                    monName = Hyprland.focusedMonitor.name;
                } else if (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.monitor && Hyprland.focusedWorkspace.monitor.name) {
                    monName = Hyprland.focusedWorkspace.monitor.name;
                }
                if (monName !== "") {
                    let s = screenByName(monName);
                    if (s) return s;
                }
            }
        } catch (e) {}

        try {
            if (root.name === "umbriel" && UmbrielState.focusedOutput) {
                let s = screenByName(UmbrielState.focusedOutput);
                if (s) return s;
            }
        } catch (e) {}

        try {
            if (root.name === "driftwm" && typeof DriftState !== "undefined" && DriftState.activeOutputName !== "") {
                let s = screenByName(DriftState.activeOutputName);
                if (s) return s;
            }
        } catch (e) {}

        try {
            if (root.name === "mango" && MangoState.focusedOutput) {
                let s = screenByName(MangoState.focusedOutput);
                if (s) return s;
            }
        } catch (e) {}

        try {
            if (root.name === "niri") {
                let wsMap = NiriState.workspacesMap || {};
                for (let id in wsMap) {
                    let ws = wsMap[id];
                    if (ws && ws.is_focused && ws.output) {
                        let s = screenByName(ws.output);
                        if (s) return s;
                    }
                }
            }
        } catch (e) {}

        try {
            if (typeof ToplevelManager !== "undefined" && ToplevelManager.activeToplevel && ToplevelManager.activeToplevel.screens && ToplevelManager.activeToplevel.screens.length > 0) {
                let s = ToplevelManager.activeToplevel.screens[0];
                if (s) return s;
            }
        } catch (e) {}

        let screens = _screensList();
        return screens.length > 0 ? screens[0] : null;
    }

    function resolveTargetScreen(preferred) {
        if (preferred === undefined || preferred === null || preferred === "") {
            return focusedScreen();
        }

        let screens = _screensList();

        if (typeof preferred === "object") {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i] === preferred) return screens[i];
            }
            if (preferred.name) {
                let byName = screenByName(preferred.name);
                if (byName) return byName;
            }
            return preferred;
        }

        if (typeof preferred === "number") {
            let idx = Math.floor(preferred);
            if (idx >= 0 && idx < screens.length) return screens[idx];
            return focusedScreen();
        }

        if (typeof preferred === "string") {
            let byName = screenByName(preferred);
            if (byName) return byName;
        }

        return focusedScreen();
    }

    function isFullscreenOn(screen) {
        let rev = root._fullscreenRevision + root.workspacesRevision;
        if (rev < 0) return false;

        let target = (typeof screen === "object" && screen !== null) ? screen : (typeof screen === "string" ? screenByName(screen) : null);
        let targetName = (target && target.name) ? String(target.name) : (typeof screen === "string" ? String(screen).trim() : "");

        try {
            if (typeof ToplevelManager !== "undefined") {
                let active = ToplevelManager.activeToplevel;
                if (active && active.fullscreen) {
                    if (active.screens && active.screens.length > 0) {
                        if (!target && targetName === "") return true;
                        for (let i = 0; i < active.screens.length; i++) {
                            let s = active.screens[i];
                            if (s === target || (targetName !== "" && s && s.name === targetName)) {
                                return true;
                            }
                        }
                    } else {
                        if (!target && targetName === "") return true;
                        let allScreens = _screensList();
                        if (allScreens.length <= 1) return true;
                        let foc = focusedScreen();
                        if (foc && (foc === target || (targetName !== "" && foc.name === targetName))) {
                            return true;
                        }
                    }
                }
            }
        } catch (e) {}

        try {
            if (root.name === "hyprland" && typeof Hyprland !== "undefined") {
                let mon = null;
                if (targetName !== "" && Hyprland.monitors && Hyprland.monitors.values) {
                    let mons = Hyprland.monitors.values;
                    for (let i = 0; i < mons.length; i++) {
                        if (mons[i] && mons[i].name === targetName) {
                            mon = mons[i];
                            break;
                        }
                    }
                }
                if (mon) {
                    if (mon.activeWorkspace && mon.activeWorkspace.hasFullscreen) return true;
                    let actTop = Hyprland.activeToplevel;
                    if (actTop && actTop.fullscreen) {
                        let topMon = "";
                        if (actTop.monitor && actTop.monitor.name) topMon = actTop.monitor.name;
                        else if (actTop.workspace && actTop.workspace.monitor && actTop.workspace.monitor.name) topMon = actTop.workspace.monitor.name;
                        if (topMon === targetName) return true;
                    }
                    return false;
                }
                if (targetName === "") {
                    if (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen) return true;
                    if (Hyprland.activeToplevel && Hyprland.activeToplevel.fullscreen) return true;
                }
            }
        } catch (e) {}

        return false;
    }

    function activeWorkspaceIndexFor(outputName) {
        let rev = root.workspacesRevision;
        if (rev < 0) return -1;

        if (root.name === "niri") {
            let idx = NiriState.activeIndexFor(outputName);
            let existing = NiriState.existingMap || {};
            let valid = (existing[idx] || Object.keys(existing).length === 0) ? idx : -1;
            return valid >= 0 ? valid : -1;
        }
        if (root.name === "driftwm" && typeof DriftState !== "undefined") {
            let idx = DriftState.activeIndexFor(outputName);
            return idx >= 0 ? idx : 0;
        }
        if (root.name === "sway") {
            let idx = SwayState.activeIndexFor(outputName);
            return idx >= 0 ? idx : -1;
        }
        if (root.name === "mango") {
            let idx = MangoState.activeIndexFor(outputName);
            return idx >= 0 ? idx : -1;
        }
        if (root.name === "umbriel") {
            let idx = UmbrielState.activeIndexFor(outputName);
            return idx >= 0 ? idx : -1;
        }
        if (root.name === "hyprland" && typeof Hyprland !== "undefined") {
            let mon = null;
            if (outputName && Hyprland.monitors && Hyprland.monitors.values) {
                mon = Hyprland.monitors.values.find(m => m && m.name === outputName) || null;
            }
            let ws = (mon && mon.activeWorkspace) ? mon.activeWorkspace : Hyprland.focusedWorkspace;
            return (ws && ws.id !== undefined && ws.id > 0) ? (ws.id - 1) : -1;
        }
        return -1;
    }

    function isWorkspaceOccupied(outputName, index) {
        let rev = root.workspacesRevision;
        if (rev < 0 || index < 0) return false;

        if (root.name === "niri") {
            let existing = NiriState.existingMap || {};
            let occupied = NiriState.occupiedMap || {};
            if (Object.keys(existing).length > 0) return Boolean(existing[index] && occupied[index]);
            return Boolean(occupied[index]);
        }
        if (root.name === "driftwm" && typeof DriftState !== "undefined") {
            return Boolean(DriftState.occupiedMap && DriftState.occupiedMap[index]);
        }
        if (root.name === "sway") {
            return Boolean(SwayState.occupiedMap && SwayState.occupiedMap[index]);
        }
        if (root.name === "mango") {
            return MangoState.isOccupied(outputName, index);
        }
        if (root.name === "umbriel") {
            return UmbrielState.isOccupied(outputName, index);
        }
        if (root.name === "hyprland" && typeof Hyprland !== "undefined" && Hyprland.workspaces && Hyprland.workspaces.values) {
            let wsId = index + 1;
            let ws = Hyprland.workspaces.values.find(w => w && w.id === wsId) || null;
            if (!ws) return false;
            if (ws.toplevels && ws.toplevels.values) return ws.toplevels.values.length > 0;
            if (ws.windows !== undefined) return ws.windows > 0;
            return false;
        }
        return false;
    }

    function workspaceCountFor(outputName, fallbackCount) {
        let rev = root.workspacesRevision;
        if (rev < 0) return 2;

        let base = (fallbackCount !== undefined && fallbackCount !== null && Number(fallbackCount) > 0) ? Math.floor(Number(fallbackCount)) : 8;
        let act = activeWorkspaceIndexFor(outputName);
        let count = base;
        if (act >= count) count = act + 1;
        if (root.name === "niri" && NiriState.maxWorkspaceIndex >= count) count = NiriState.maxWorkspaceIndex + 1;
        if (root.name === "driftwm" && typeof DriftState !== "undefined" && DriftState.occupiedMap) {
            let occupied = DriftState.occupiedMap;
            for (let key in occupied) {
                let idx = Number(key);
                if (occupied[key] && idx >= count) count = idx + 1;
            }
        }
        if (root.name === "hyprland" && typeof Hyprland !== "undefined" && Hyprland.workspaces && Hyprland.workspaces.values) {
            for (let ws of Hyprland.workspaces.values) {
                if (!ws || ws.id <= count) continue;
                if (outputName && (!ws.monitor || ws.monitor.name !== outputName)) continue;
                if (root.isWorkspaceOccupied(outputName, ws.id - 1)) count = ws.id;
            }
        }
        if (root.name === "sway") {
            let occupied = SwayState.occupiedMap || {};
            for (let key in occupied) {
                let idx = Number(key);
                if (occupied[key] && idx >= count) count = idx + 1;
            }
        }
        if (root.name === "mango" && MangoState.tagCount > 0) count = Math.min(count, MangoState.tagCount);
        if (root.name === "umbriel") {
            let uc = UmbrielState.countFor(outputName);
            if (uc >= count) count = uc;
        }
        return Math.max(2, count);
    }

    function focusWorkspace(outputName, index) {
        let wsId = Math.floor(Number(index)) + 1;
        if (isNaN(wsId) || wsId < 1) return;

        if (root.name === "niri") {
            Quickshell.execDetached(["niri", "msg", "action", "focus-workspace", String(wsId)]);
        } else if (root.name === "driftwm" && typeof DriftState !== "undefined") {
            DriftState.focusWorkspace(wsId - 1);
        } else if (root.name === "sway") {
            SwayState.focusWorkspace(wsId - 1);
        } else if (root.name === "mango") {
            Quickshell.execDetached(["mmsg", "dispatch", "view," + wsId]);
        } else if (root.name === "umbriel") {
            UmbrielState.focusWorkspace(wsId, outputName);
        } else if (root.name === "hyprland") {
            if (typeof Hyprland !== "undefined") {
                if (Hyprland.usingLua !== false) {
                    Hyprland.dispatch("hl.dsp.focus({ workspace = " + wsId + " })");
                } else {
                    Hyprland.dispatch("workspace " + wsId);
                }
            } else {
                Quickshell.execDetached(["sh", "-c", "[ \"$(hyprctl dispatch 'hl.dsp.focus({ workspace = " + wsId + " })' 2>/dev/null)\" = ok ] || hyprctl dispatch workspace " + wsId]);
            }
        }
    }

    function stepWorkspace(outputName, delta, count) {
        if (!delta) return;
        let step = delta > 0 ? 1 : -1;
        if (root.name === "niri") {
            Quickshell.execDetached(["niri", "msg", "action", step > 0 ? "focus-workspace-down" : "focus-workspace-up"]);
            return;
        }
        let total = (count !== undefined && count !== null && Number(count) > 0) ? Math.floor(Number(count)) : workspaceCountFor(outputName, 8);
        if (total <= 1) return;
        let cur = activeWorkspaceIndexFor(outputName);
        let nextIndex = 0;
        if (cur < 0) {
            nextIndex = step > 0 ? 0 : (total - 1);
        } else {
            nextIndex = (cur + step + total) % total;
        }
        if (nextIndex !== cur) {
            focusWorkspace(outputName, nextIndex);
        }
    }

    function dpmsCommand(enabled) {
        if (root.name === "niri") {
            return enabled ? "niri msg action power-on-monitors" : "niri msg action power-off-monitors";
        }
        if (root.name === "driftwm") {
            return enabled
                ? "command -v wlopm >/dev/null 2>&1 && wlopm --on '*' || true"
                : "command -v wlopm >/dev/null 2>&1 && wlopm --off '*' || true";
        }
        if (root.name === "sway") {
            return enabled ? 'swaymsg "output * power on"' : 'swaymsg "output * power off"';
        }
        if (root.name === "mango") {
            return enabled
                ? "mmsg get all-monitors 2>/dev/null | jq -r '.monitors[]?.name' | while read -r mon; do mmsg dispatch \"wakeup_monitor,$mon\"; done"
                : "mmsg get all-monitors 2>/dev/null | jq -r '.monitors[]?.name' | while read -r mon; do mmsg dispatch \"sleep_monitor,$mon\"; done";
        }
        if (root.name === "umbriel") {
            return enabled ? "umbriel msg dpms-on" : "umbriel msg dpms-off";
        }
        if (root.name === "hyprland") {
            let luaAction = enabled ? "on" : "off";
            let legacyAction = enabled ? "on" : "off";
            return "out=$(hyprctl dispatch 'hl.dsp.dpms({ action = \"" + luaAction + "\" })' 2>/dev/null || true); case \"$out\" in ok*) ;; *Invalid*) hyprctl dispatch dpms " + legacyAction + " ;; esac";
        }
        return "";
    }

    function setDpms(enabled) {
        let cmd = dpmsCommand(enabled);
        if (cmd !== "") {
            Quickshell.execDetached(["sh", "-c", cmd]);
        }
    }

    function wakeDisplays(forceToggleCheck) {
        if (root.name === "hyprland") {
            let fallbackCmd = dpmsCommand(true);
            // Avoid redundant DPMS modeset/atomic commits on active NVIDIA CRTCs if dpmsStatus is already true
            let script =
                "if command -v jq >/dev/null 2>&1; then " +
                "mons=$(hyprctl monitors -j 2>/dev/null || true); " +
                "if [ -z \"$mons\" ] || echo \"$mons\" | jq -e 'length == 0 or any(.[]; .disabled == false and .dpmsStatus == false)' >/dev/null 2>&1; then " +
                fallbackCmd + "; " +
                "elif " + (forceToggleCheck ? "true" : "false") + " && echo \"$mons\" | jq -e 'any(.[]; .disabled == false and (has(\"dpmsStatus\") | not))' >/dev/null 2>&1; then " +
                fallbackCmd + "; " +
                "fi; " +
                "else " +
                fallbackCmd + "; " +
                "fi";
            Quickshell.execDetached(["sh", "-c", script]);
            return;
        }
        setDpms(true);
    }

    function outputQueryCommand() {
        if (root.name === "niri") return "niri msg -j outputs 2>/dev/null";
        if (root.name === "driftwm") return "(command -v wlr-randr >/dev/null 2>&1 && wlr-randr --json 2>/dev/null) || (driftwm msg state --json 2>/dev/null | jq -c '.Ok.State.outputs // []' 2>/dev/null)";
        if (root.name === "sway") return "swaymsg -t get_outputs -r 2>/dev/null";
        if (root.name === "mango") return "mmsg get all-monitors 2>/dev/null | jq -c '.monitors' 2>/dev/null";
        if (root.name === "umbriel") return "umbriel outputs --json 2>/dev/null";
        if (root.name === "hyprland") return "hyprctl monitors all -j 2>/dev/null || hyprctl monitors -j 2>/dev/null";
        return "echo '[]'";
    }

    function outputEnableCommand(name, enabled, modeStr, scaleVal, posX, posY) {
        if (!name) return "";
        if (root.name === "niri") {
            return "niri msg output " + _shellQuote(name) + (enabled ? " on" : " off");
        }
        if (root.name === "driftwm") {
            return "command -v wlr-randr >/dev/null 2>&1 && wlr-randr --output " + _shellQuote(name) + (enabled ? " --on" : " --off") + " || true";
        }
        if (root.name === "sway") {
            return "swaymsg output " + _shellQuote(name) + (enabled ? " enable" : " disable");
        }
        if (root.name === "mango") {
            let act = enabled ? "enable_monitor," : "disable_monitor,";
            return "(command -v wlr-randr >/dev/null 2>&1 && wlr-randr --output " + _shellQuote(name) + (enabled ? " --on" : " --off") + ") || mmsg dispatch " + _shellQuote(act + name);
        }
        if (root.name === "umbriel") {
            let cfgVal = enabled ? "true" : "false";
            let act = enabled ? "output-enable" : "output-disable";
            return "umbriel config set " + _shellQuote('output."' + name + '".enabled') + " " + cfgVal + " 2>/dev/null; umbriel msg " + act + " " + _shellQuote(name) + " 2>/dev/null || true";
        }
        if (root.name === "hyprland") {
            let safeName = String(name).replace(/"/g, '\\"');
            if (enabled) {
                let mode = modeStr || "preferred";
                let sc = (scaleVal !== undefined && scaleVal !== null) ? Number(scaleVal) : 1.0;
                let hasPos = (posX !== undefined && posX !== null && posY !== undefined && posY !== null);
                let posStr = hasPos ? (Math.round(Number(posX)) + "x" + Math.round(Number(posY))) : "auto";
                let safeMode = String(mode).replace(/"/g, '\\"');
                let luaCmd = 'hl.monitor({ output = "' + safeName + '", mode = "' + safeMode + '", position = "' + posStr + '", scale = ' + sc.toString() + ', disabled = false }); return "ok"';
                return "out=$(hyprctl eval " + _shellQuote(luaCmd) + " 2>/dev/null); case \"$out\" in *error*|*unknown*|*invalid*) hyprctl keyword monitor " + _shellQuote(name + "," + mode + "," + posStr + "," + sc.toString()) + " ;; *ok*) ;; *) hyprctl keyword monitor " + _shellQuote(name + "," + mode + "," + posStr + "," + sc.toString()) + " ;; esac";
            }
            let luaCmd = 'hl.monitor({ output = "' + safeName + '", disabled = true }); return "ok"';
            return "out=$(hyprctl eval " + _shellQuote(luaCmd) + " 2>/dev/null); case \"$out\" in *error*|*unknown*|*invalid*) hyprctl keyword monitor " + _shellQuote(name + ",disable") + " ;; *ok*) ;; *) hyprctl keyword monitor " + _shellQuote(name + ",disable") + " ;; esac";
        }
        return "";
    }

    function outputScaleCommand(name, scale, modeStr) {
        if (!name || !scale) return "";
        let sc = String(scale);
        if (root.name === "niri") {
            return "niri msg output " + _shellQuote(name) + " scale " + _shellQuote(sc);
        }
        if (root.name === "sway") {
            return "swaymsg output " + _shellQuote(name) + " scale " + _shellQuote(sc);
        }
        if (root.name === "umbriel") {
            return "umbriel config set " + _shellQuote('output."' + name + '".scale') + " " + _shellQuote(sc);
        }
        if (root.name === "hyprland") {
            let mode = modeStr || "preferred";
            let safeName = String(name).replace(/"/g, '\\"');
            let safeMode = String(mode).replace(/"/g, '\\"');
            let luaCmd = 'hl.monitor({ output = "' + safeName + '", mode = "' + safeMode + '", position = "auto", scale = ' + sc + ' }); return "ok"';
            return "out=$(hyprctl eval " + _shellQuote(luaCmd) + " 2>/dev/null); case \"$out\" in *error*|*unknown*|*invalid*) hyprctl keyword monitor " + _shellQuote(name + "," + mode + ",auto," + sc) + " ;; *ok*) ;; *) hyprctl keyword monitor " + _shellQuote(name + "," + mode + ",auto," + sc) + " ;; esac";
        }
        return "";
    }

    function switchKeyboardLayout() {
        if (root.name === "niri") {
            Quickshell.execDetached(["niri", "msg", "action", "switch-layout", "next"]);
        } else if (root.name === "driftwm" && typeof DriftState !== "undefined") {
            DriftState.switchLayout();
        } else if (root.name === "sway") {
            Quickshell.execDetached(["swaymsg", "input", "type:keyboard", "xkb_switch_layout", "next"]);
        } else if (root.name === "mango") {
            Quickshell.execDetached(["mmsg", "dispatch", "switch_keyboard_layout"]);
        } else if (root.name === "umbriel") {
            Quickshell.execDetached(["umbriel", "msg", "keyboard-layout-next"]);
        } else if (root.name === "hyprland") {
            Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"]);
        }
    }

    Connections {
        target: (root._ready && root.name === "driftwm" && typeof DriftState !== "undefined") ? DriftState : null
        function onActiveIndexChanged() { root.workspacesRevision++; }
        function onActiveIndicesByOutputChanged() { root.workspacesRevision++; }
        function onOccupiedMapChanged() { root.workspacesRevision++; }
        function onWindowsUpdated() { root.workspacesRevision++; root._fullscreenRevision++; }
    }

    Connections {
        target: root._ready && root.name === "niri" ? NiriState : null
        function onActiveIndexChanged() { root.workspacesRevision++; }
        function onActiveIndicesByOutputChanged() { root.workspacesRevision++; }
        function onOccupiedMapChanged() { root.workspacesRevision++; }
        function onExistingMapChanged() { root.workspacesRevision++; }
        function onMaxWorkspaceIndexChanged() { root.workspacesRevision++; }
        function onWorkspacesMapChanged() { root.workspacesRevision++; }
    }

    Connections {
        target: root._ready && root.name === "sway" ? SwayState : null
        function onActiveIndexChanged() { root.workspacesRevision++; }
        function onActiveIndicesByOutputChanged() { root.workspacesRevision++; }
        function onOccupiedMapChanged() { root.workspacesRevision++; }
    }

    Connections {
        target: root._ready && root.name === "mango" ? MangoState : null
        function onActiveIndexChanged() { root.workspacesRevision++; }
        function onActiveIndicesByOutputChanged() { root.workspacesRevision++; }
        function onOccupiedMapChanged() { root.workspacesRevision++; }
        function onOccupiedByOutputChanged() { root.workspacesRevision++; }
        function onTagCountChanged() { root.workspacesRevision++; }
    }

    Connections {
        target: root._ready && root.name === "umbriel" ? UmbrielState : null
        function onActiveIndexChanged() { root.workspacesRevision++; }
        function onActiveIndicesByOutputChanged() { root.workspacesRevision++; }
        function onOccupiedMapChanged() { root.workspacesRevision++; }
        function onOccupiedByOutputChanged() { root.workspacesRevision++; }
        function onCountByOutputChanged() { root.workspacesRevision++; }
        function onWorkspaceCountChanged() { root.workspacesRevision++; }
        function onFocusedOutputChanged() { root.workspacesRevision++; }
    }

    Connections {
        target: (root._ready && root.name === "hyprland" && typeof Hyprland !== "undefined") ? Hyprland : null
        function onFocusedWorkspaceChanged() { root._bumpWorkspaces(); root._bumpFullscreen(); }
        function onFocusedMonitorChanged() { root._bumpWorkspaces(); root._bumpFullscreen(); }
        function onActiveToplevelChanged() { root._bumpFullscreen(); }
        function onRawEvent(event) {
            if (!event || !event.name) return;
            let n = event.name;
            if (n === "workspace" || n === "workspacev2" || n === "createworkspace" || n === "destroyworkspace" || n === "moveworkspace" || n === "openwindow" || n === "closewindow" || n === "movewindow" || n === "focusedmon" || n === "activespecial") {
                root._bumpWorkspaces();
            }
            if (n === "fullscreen" || n === "activewindow" || n === "activewindowv2" || n === "workspace" || n === "workspacev2" || n === "focusedmon") {
                root._bumpFullscreen();
            }
            if (n === "monitorremoved" || n === "monitorremovedv2" || n === "monitoradded" || n === "monitoraddedv2") {
                root.scheduleEnsureActiveMonitor();
                if (n === "monitoradded" || n === "monitoraddedv2") {
                    root.scheduleMonitorSync(650);
                }
            }
        }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            root.scheduleEnsureActiveMonitor();
        }
    }

    Connections {
        target: (root._ready && root.name === "hyprland" && typeof Hyprland !== "undefined" && Hyprland.workspaces) ? Hyprland.workspaces : null
        function onValuesChanged() { root._bumpWorkspaces(); }
    }

    Connections {
        target: (root._ready && root.name === "hyprland" && typeof Hyprland !== "undefined" && Hyprland.monitors) ? Hyprland.monitors : null
        function onValuesChanged() { root._bumpWorkspaces(); root._bumpFullscreen(); }
    }

    Connections {
        target: (root._ready && root.name === "hyprland" && typeof Hyprland !== "undefined" && Hyprland.toplevels) ? Hyprland.toplevels : null
        function onValuesChanged() { root._bumpWorkspaces(); root._bumpFullscreen(); }
    }

    Connections {
        target: (root._ready && typeof ToplevelManager !== "undefined") ? ToplevelManager : null
        function onActiveToplevelChanged() {
            root._syncActiveToplevelTarget();
            root._bumpFullscreen();
        }
    }

    Connections {
        id: activeToplevelConn
        target: null
        ignoreUnknownSignals: true
        function onFullscreenChanged() { root._bumpFullscreen(); }
        function onScreensChanged() { root._bumpFullscreen(); }
    }
}
