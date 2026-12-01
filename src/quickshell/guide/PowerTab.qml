import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Io
import "../"
import "../reusables"
import "../reusables/guide"
import "../reusables/inputs"

GuideTab {
    id: powerTabRoot

    property bool hasBattery: false
    property bool isDesktop: typeof SysData !== "undefined" ? SysData.isDesktop : false
    property bool hasBacklight: SystemInfo.hasBacklight
    property int capacity: 0
    property string status: "Unknown"
    property real powerWatts: 0.0
    property string timeRemainingStr: ""
    property int timeSeconds: 0
    property string activeProfile: "balanced"
    property int thresholdEnd: 100
    property bool hasThresholdSupport: false
    property bool conservationMode: false
    property real healthPct: 100.0
    property var optimizationsModel: []

    property bool cpuFreqSupported: false
    property var cpuFreqOptions: []
    property var cpuFreqLabels: []
    property int cpuFreqCurrentIndex: 0
    property int cpuFreqCurrentKhz: 0
    property string cpuFreqMode: "auto"

    property bool autoBrightnessEnabled: true
    property int powerSaverBrightness: 60

    property bool displayRefreshSupported: false
    property bool displayRefreshEnabled: true
    property var displayRefreshOptions: []
    property var displayRefreshLabels: []
    property int displayRefreshCurrentIndex: 0
    property int displayRefreshCurrentRate: 60
    property int displayRefreshTargetRate: 48

    onThresholdEndChanged: {
        let target = Math.max(70, Math.min(95, thresholdEnd < 100 ? thresholdEnd : 80));
        if (typeof limitSelector !== "undefined" && limitSelector && limitSelector.value !== target) {
            limitSelector.value = target;
        }
    }

    readonly property string batteryScriptPath: (typeof Caching !== "undefined" && Caching.serpantinumDir)
        ? (Caching.serpantinumDir + "/scripts/system/battery")
        : "battery"

    function formatTimeSeconds(sec) {
        if (!sec || sec <= 0 || sec > 86400 * 2) return "";
        let h = Math.floor(sec / 3600);
        let m = Math.floor((sec % 3600) / 60);
        let hUnit = I18n.t("guide.power.hours_short", "h");
        let mUnit = I18n.t("guide.power.minutes_short", "m");
        if (h > 0) {
            return h + hUnit + " " + (m < 10 ? "0" + m : m) + mUnit;
        }
        return m + mUnit;
    }

    function getTimeRemainingText() {
        if (powerTabRoot.timeSeconds <= 0) return "";
        let formatted = formatTimeSeconds(powerTabRoot.timeSeconds);
        if (!formatted) return "";
        if (powerTabRoot.status === "Discharging") {
            return I18n.t("guide.power.time_remaining", "~%1 remaining").arg(formatted);
        } else if (powerTabRoot.status === "Charging") {
            return I18n.t("guide.power.time_until_full", "~%1 until full").arg(formatted);
        }
        return "";
    }

    Connections {
        target: typeof PowerProfiles !== "undefined" ? PowerProfiles : null
        function onProfileChanged() {
            powerTabRoot.refresh();
        }
    }

    function refresh() {
        if (!statusProc.running) {
            statusProc.running = true;
        }
    }

    function setProfile(prof) {
        powerTabRoot.activeProfile = prof;
        cmdProc.command = [powerTabRoot.batteryScriptPath, "profile", prof];
        cmdProc.running = true;
    }

    function setLimit(limitVal) {
        if (cmdProc.running) {
            cmdProc.running = false;
        }
        cmdProc.command = [powerTabRoot.batteryScriptPath, "limit", String(limitVal)];
        cmdProc.running = true;
    }

    function setConservation(enabled) {
        powerTabRoot.conservationMode = enabled;
        if (enabled) {
            let target = (powerTabRoot.thresholdEnd < 100 && powerTabRoot.thresholdEnd >= 70) ? powerTabRoot.thresholdEnd : 80;
            powerTabRoot.thresholdEnd = target;
            setLimit(target);
        } else {
            setLimit(100);
        }
    }

    function toggleConservation() {
        setConservation(!powerTabRoot.conservationMode);
    }

    function setCpuFreqMode(mode) {
        powerTabRoot.cpuFreqMode = mode;
        cmdProc.command = [powerTabRoot.batteryScriptPath, "set-freq-mode", mode];
        cmdProc.running = true;
    }

    function setCpuFreqLimit(khz) {
        powerTabRoot.cpuFreqCurrentKhz = khz;
        cmdProc.command = [powerTabRoot.batteryScriptPath, "set-freq", String(khz)];
        cmdProc.running = true;
    }

    function setAutoBrightness(enabled) {
        powerTabRoot.autoBrightnessEnabled = enabled;
        cmdProc.command = [powerTabRoot.batteryScriptPath, "set-auto-brightness", enabled ? "true" : "false"];
        cmdProc.running = true;
    }

    function setSaverBrightness(val) {
        powerTabRoot.powerSaverBrightness = val;
        cmdProc.command = [powerTabRoot.batteryScriptPath, "set-saver-brightness", String(val)];
        cmdProc.running = true;
    }

    function setDisplayRefreshEnabled(enabled) {
        powerTabRoot.displayRefreshEnabled = enabled;
        cmdProc.command = [powerTabRoot.batteryScriptPath, "set-display-rate-enabled", enabled ? "true" : "false"];
        cmdProc.running = true;
    }

    function setDisplayRefreshRate(rate) {
        powerTabRoot.displayRefreshTargetRate = rate;
        cmdProc.command = [powerTabRoot.batteryScriptPath, "set-display-rate", String(rate)];
        cmdProc.running = true;
    }

    function setOptimization(optId, enabled) {
        let list = [];
        for (let i = 0; i < powerTabRoot.optimizationsModel.length; i++) {
            let item = Object.assign({}, powerTabRoot.optimizationsModel[i]);
            if (item.id === optId) item.enabled = enabled;
            list.push(item);
        }
        powerTabRoot.optimizationsModel = list;
        cmdProc.command = [powerTabRoot.batteryScriptPath, "set-opt", optId, enabled ? "true" : "false"];
        cmdProc.running = true;
    }

    Process {
        id: statusProc
        command: [powerTabRoot.batteryScriptPath, "json"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let d = JSON.parse(this.text);
                    powerTabRoot.hasBattery = Boolean(d.has_battery);
                    if (d.hardware_profile !== undefined) {
                        powerTabRoot.isDesktop = (String(d.hardware_profile) === "desktop");
                    } else {
                        powerTabRoot.isDesktop = !powerTabRoot.hasBattery;
                    }
                    if (d.has_backlight !== undefined) {
                        powerTabRoot.hasBacklight = Boolean(d.has_backlight);
                    }
                    powerTabRoot.capacity = Number(d.capacity) || 0;
                    powerTabRoot.status = String(d.status || "Unknown");
                    powerTabRoot.powerWatts = Number(d.power_w) || 0.0;
                    powerTabRoot.timeRemainingStr = String(d.time_str || "");
                    powerTabRoot.timeSeconds = Number(d.time_seconds) || 0;
                    
                    let prof = String(d.profile || "").toLowerCase();
                    if (prof === "low-power") prof = "power-saver";
                    powerTabRoot.activeProfile = prof || "balanced";

                    powerTabRoot.thresholdEnd = Number(d.threshold_end) || 100;
                    powerTabRoot.hasThresholdSupport = Boolean(d.has_threshold_support);
                    powerTabRoot.conservationMode = Boolean(d.is_conservation_mode || powerTabRoot.thresholdEnd < 100);
                    powerTabRoot.healthPct = Number(d.health_pct) || 100.0;
                    powerTabRoot.optimizationsModel = d.optimizations || [];

                    if (d.cpu_freq) {
                        powerTabRoot.cpuFreqSupported = Boolean(d.cpu_freq.supported);
                        powerTabRoot.cpuFreqOptions = d.cpu_freq.options || [];
                        let labels = [];
                        for (let i = 0; i < powerTabRoot.cpuFreqOptions.length; i++) {
                            labels.push(powerTabRoot.cpuFreqOptions[i].label);
                        }
                        powerTabRoot.cpuFreqLabels = labels;
                        powerTabRoot.cpuFreqCurrentIndex = Number(d.cpu_freq.current_index) || 0;
                        powerTabRoot.cpuFreqCurrentKhz = Number(d.cpu_freq.current_khz) || 0;
                        powerTabRoot.cpuFreqMode = String(d.cpu_freq.mode || "auto");
                    }

                    if (d.auto_brightness !== undefined) {
                        powerTabRoot.autoBrightnessEnabled = Boolean(d.auto_brightness);
                    }
                    if (d.power_saver_brightness !== undefined) {
                        powerTabRoot.powerSaverBrightness = Number(d.power_saver_brightness) || 60;
                    }

                    if (d.display_refresh) {
                        powerTabRoot.displayRefreshSupported = Boolean(d.display_refresh.supported);
                        powerTabRoot.displayRefreshEnabled = Boolean(d.display_refresh.enabled);
                        powerTabRoot.displayRefreshOptions = d.display_refresh.options || [];
                        let rLabels = [];
                        for (let i = 0; i < powerTabRoot.displayRefreshOptions.length; i++) {
                            rLabels.push(powerTabRoot.displayRefreshOptions[i].label);
                        }
                        powerTabRoot.displayRefreshLabels = rLabels;
                        powerTabRoot.displayRefreshCurrentIndex = Number(d.display_refresh.current_index) || 0;
                        powerTabRoot.displayRefreshCurrentRate = Number(d.display_refresh.current_rate) || 60;
                        powerTabRoot.displayRefreshTargetRate = Number(d.display_refresh.target_rate) || 48;
                    }
                } catch(e) {}
            }
        }
    }

    Process {
        id: cmdProc
        running: false
        onExited: {
            powerTabRoot.refresh();
        }
    }

    Timer {
        id: pollTimer
        interval: 3000
        repeat: true
        running: powerTabRoot.visible
        onTriggered: powerTabRoot.refresh()
    }

    onVisibleChanged: {
        if (visible) {
            powerTabRoot.refresh();
        } else {
            if (profileDropdown && profileDropdown.isOpen) profileDropdown.closePopup();
            if (cpuFreqDropdown && cpuFreqDropdown.isOpen) cpuFreqDropdown.closePopup();
            if (displayRefreshDropdown && displayRefreshDropdown.isOpen) displayRefreshDropdown.closePopup();
        }
    }

    Component.onCompleted: {
        powerTabRoot.refresh();
    }

    Flickable {
        anchors.fill: parent
        anchors.topMargin: rootObj.s(8)
        anchors.leftMargin: rootObj.s(8)
        anchors.rightMargin: rootObj.s(8)
        anchors.bottomMargin: rootObj.s(8)
        contentHeight: settingsCol.implicitHeight + rootObj.s(16)
        contentWidth: width
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            active: parent.moving || parent.movingVertically
            width: rootObj.s(4)
            policy: ScrollBar.AsNeeded
            contentItem: Rectangle {
                implicitWidth: rootObj.s(4)
                radius: rootObj.s(2)
                color: ThemeBackend.surface2
            }
        }

        ColumnLayout {
            id: settingsCol
            width: parent.width - (parent.contentHeight > parent.height ? rootObj.s(6) : 0)
            spacing: rootObj.s(6)

            // 1. Power Profiles Section
            SettingsBlob {
                SettingsRow {
                    id: profileRow
                    settingId: "power_profile"
                    searchKeywords: "power profile battery saver balanced performance governor mode"
                    rootObj: powerTabRoot.rootObj
                    icon: (powerTabRoot.activeProfile === "power-saver" || powerTabRoot.activeProfile === "low-power") ? "󰌪" : (powerTabRoot.activeProfile === "performance" ? "󰓅" : "󰗑")
                    title: I18n.t("guide.power.profile.title", "Power profile")
                    description: I18n.t("guide.power.profile.desc", "Adjust performance and energy consumption")

                    Dropdown {
                        id: profileDropdown
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitWidth: rootObj.s(180)
                        implicitHeight: rootObj.s(32)
                        options: [
                            I18n.t("guide.power.profiles.saver_title", "Power Saver"),
                            I18n.t("guide.power.profiles.balanced_title", "Balanced"),
                            I18n.t("guide.power.profiles.perf_title", "Performance")
                        ]
                        currentIndex: {
                            if (powerTabRoot.activeProfile === "power-saver" || powerTabRoot.activeProfile === "low-power") return 0;
                            if (powerTabRoot.activeProfile === "performance") return 2;
                            return 1;
                        }
                        accentColor: ThemeBackend.mauve
                        baseColor: ThemeBackend.surface0
                        hoverColor: ThemeBackend.surface1
                        dropdownColor: ThemeBackend.surface0
                        borderColor: Qt.alpha(ThemeBackend.surface2, 0.6)
                        textColor: ThemeBackend.text
                        activeTextColor: ThemeBackend.crust
                        fontPixelSize: rootObj.s(11)
                        onValueChanged: function(index, value) {
                            let prof = "balanced";
                            if (index === 0) prof = "power-saver";
                            else if (index === 2) prof = "performance";
                            powerTabRoot.setProfile(prof);
                        }
                    }
                }
            }

            readonly property bool showCpuFreqOption: powerTabRoot.cpuFreqSupported && powerTabRoot.cpuFreqLabels.length > 0
            readonly property bool showAutoBrightnessOption: !powerTabRoot.isDesktop && powerTabRoot.hasBattery && powerTabRoot.hasBacklight
            readonly property bool showDisplayRefreshOption: !powerTabRoot.isDesktop && powerTabRoot.displayRefreshSupported && powerTabRoot.displayRefreshLabels.length > 0
            readonly property bool hasPowerSaverOptions: showCpuFreqOption || showAutoBrightnessOption || showDisplayRefreshOption || (!powerTabRoot.isDesktop && powerTabRoot.optimizationsModel.length > 0)

            // 2. Power Saver Settings Section (smoothly expands ONLY when Power Saver profile is active)
            CollapsibleSection {
                id: saverSection
                visible: settingsCol.hasPowerSaverOptions
                open: settingsCol.hasPowerSaverOptions && (powerTabRoot.activeProfile === "power-saver" || powerTabRoot.activeProfile === "low-power")
                row: saverBlob

                SettingsBlob {
                    id: saverBlob
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right

                    // CPU Frequency Cap (SettingsGroup with Switch and Dropdown subSetting)
                    SettingsGroup {
                        id: cpuFreqGroup
                        visible: settingsCol.showCpuFreqOption
                        searchable: settingsCol.showCpuFreqOption
                        settingId: "power_cpu_freq"
                        searchKeywords: "cpu frequency limit clock speed underclock downclock eco max freq"
                        rootObj: powerTabRoot.rootObj
                        icon: "󰍛"
                        title: I18n.t("guide.power.cpu_freq.title", "CPU Frequency Limit")
                        description: I18n.t("guide.power.cpu_freq.desc", "Cap maximum core frequency for power saving mode")
                        expanded: powerTabRoot.cpuFreqMode === "manual"

                        Switch {
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            implicitWidth: rootObj.s(170)
                            implicitHeight: rootObj.s(32)
                            options: [I18n.t("guide.power.cpu_mode_auto", "Auto"), I18n.t("guide.power.cpu_mode_manual", "Manual")]
                            currentIndex: powerTabRoot.cpuFreqMode === "manual" ? 1 : 0
                            accentColor: ThemeBackend.mauve
                            baseColor: ThemeBackend.surface0
                            textColor: ThemeBackend.subtext0
                            activeTextColor: ThemeBackend.crust
                            cornerRadius: ThemeBackend.borderRadius
                            fontPixelSize: rootObj.s(11)
                            onToggled: function(index) {
                                let newMode = (index === 1) ? "manual" : "auto";
                                powerTabRoot.setCpuFreqMode(newMode);
                            }
                        }

                        subSettings: [
                            SettingsRow {
                                id: cpuFreqSubRow
                                rootObj: powerTabRoot.rootObj
                                baseColor: "transparent"
                                showIcon: false
                                title: I18n.t("guide.power.cpu_freq_value.title", "Maximum Frequency")
                                description: I18n.t("guide.power.cpu_freq_value.desc", "Chosen frequency limit for power saving mode")

                                Dropdown {
                                    id: cpuFreqDropdown
                                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                    implicitWidth: rootObj.s(130)
                                    implicitHeight: rootObj.s(32)
                                    options: powerTabRoot.cpuFreqLabels
                                    currentIndex: powerTabRoot.cpuFreqCurrentIndex
                                    accentColor: ThemeBackend.mauve
                                    baseColor: ThemeBackend.surface0
                                    hoverColor: ThemeBackend.surface1
                                    dropdownColor: ThemeBackend.surface0
                                    borderColor: Qt.alpha(ThemeBackend.surface2, 0.6)
                                    textColor: ThemeBackend.text
                                    activeTextColor: ThemeBackend.crust
                                    fontPixelSize: rootObj.s(11)
                                    onValueChanged: function(index, value) {
                                        if (powerTabRoot.cpuFreqOptions && powerTabRoot.cpuFreqOptions[index]) {
                                            let khz = powerTabRoot.cpuFreqOptions[index].khz;
                                            powerTabRoot.setCpuFreqLimit(khz);
                                        }
                                    }
                                }
                            }
                        ]
                    }

                    // Auto-reduce brightness (SettingsGroup with Toggle and NumberSelector subSetting)
                    SettingsGroup {
                        id: autoBrightnessGroup
                        visible: settingsCol.showAutoBrightnessOption
                        searchable: settingsCol.showAutoBrightnessOption
                        settingId: "power_auto_brightness"
                        searchKeywords: "auto brightness reduce drop dim battery saver"
                        rootObj: powerTabRoot.rootObj
                        icon: "󰃟"
                        title: I18n.t("guide.power.auto_brightness.title", "Auto Lower Brightness")
                        description: I18n.t("guide.power.auto_brightness.desc", "Lower screen brightness when entering power saving mode")
                        expanded: powerTabRoot.autoBrightnessEnabled

                        Toggle {
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            checked: powerTabRoot.autoBrightnessEnabled
                            accentColor: ThemeBackend.mauve
                            baseColor: ThemeBackend.surface1
                            handleColor: ThemeBackend.crust
                            handleOffColor: ThemeBackend.text
                            onToggled: function(val) {
                                powerTabRoot.setAutoBrightness(val);
                            }
                        }

                        subSettings: [
                            SettingsRow {
                                id: targetBriRow
                                searchable: autoBrightnessGroup.visible
                                rootObj: powerTabRoot.rootObj
                                baseColor: "transparent"
                                showIcon: false
                                title: I18n.t("guide.power.saver_brightness.title", "Target Brightness Level")
                                description: I18n.t("guide.power.saver_brightness.desc", "Screen brightness level in power saving mode")

                                NumberSelector {
                                    id: saverBriSelector
                                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                    implicitWidth: rootObj.s(150)
                                    implicitHeight: rootObj.s(32)
                                    from: 50
                                    to: 95
                                    stepSize: 5
                                    decimals: 0
                                    suffix: "%"
                                    value: Math.max(50, Math.min(95, powerTabRoot.powerSaverBrightness))
                                    baseColor: ThemeBackend.surface0
                                    accentColor: ThemeBackend.mauve
                                    buttonColor: ThemeBackend.surface1
                                    buttonTextColor: ThemeBackend.text
                                    textColor: ThemeBackend.text
                                    subTextColor: ThemeBackend.subtext0
                                    borderColor: Qt.alpha(ThemeBackend.surface2, 0.6)
                                    cornerRadius: ThemeBackend.borderRadius
                                    fontFamily: ThemeBackend.fontFamily
                                    fontPixelSize: rootObj.s(11)
                                    onValueChanged: {
                                        let rounded = Math.round(value / 5) * 5;
                                        if (!isNaN(rounded) && rounded >= 50 && rounded <= 95 && powerTabRoot.powerSaverBrightness !== rounded) {
                                            powerTabRoot.setSaverBrightness(rounded);
                                        }
                                    }
                                    onTriggered: {
                                        let rounded = Math.round(saverBriSelector.value / 5) * 5;
                                        powerTabRoot.setSaverBrightness(rounded);
                                    }
                                }
                            }
                        ]
                    }

                    // Display Refresh Rate Reduction (SettingsGroup with Toggle and Dropdown subSetting)
                    SettingsGroup {
                        id: displayRefreshGroup
                        visible: settingsCol.showDisplayRefreshOption
                        searchable: settingsCol.showDisplayRefreshOption
                        settingId: "power_display_refresh"
                        searchKeywords: "display screen refresh rate hz 48 60 120 144 hertz monitor eco saver"
                        rootObj: powerTabRoot.rootObj
                        icon: "󰍹"
                        title: I18n.t("guide.power.display_refresh.title", "Reduce Screen Refresh Rate")
                        description: I18n.t("guide.power.display_refresh.desc", "Lower display refresh rate in power saving mode")
                        expanded: powerTabRoot.displayRefreshEnabled

                        Toggle {
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            checked: powerTabRoot.displayRefreshEnabled
                            accentColor: ThemeBackend.mauve
                            baseColor: ThemeBackend.surface1
                            handleColor: ThemeBackend.crust
                            handleOffColor: ThemeBackend.text
                            onToggled: function(val) {
                                powerTabRoot.setDisplayRefreshEnabled(val);
                            }
                        }

                        subSettings: [
                            SettingsRow {
                                id: displayRefreshSubRow
                                searchable: displayRefreshGroup.visible
                                rootObj: powerTabRoot.rootObj
                                baseColor: "transparent"
                                showIcon: false
                                title: I18n.t("guide.power.display_refresh_target.title", "Target Refresh Rate")
                                description: I18n.t("guide.power.display_refresh_target.desc", "Screen refresh rate to apply in power saving mode")

                                Dropdown {
                                    id: displayRefreshDropdown
                                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                    implicitWidth: rootObj.s(130)
                                    implicitHeight: rootObj.s(32)
                                    options: powerTabRoot.displayRefreshLabels
                                    currentIndex: powerTabRoot.displayRefreshCurrentIndex
                                    accentColor: ThemeBackend.mauve
                                    baseColor: ThemeBackend.surface0
                                    hoverColor: ThemeBackend.surface1
                                    dropdownColor: ThemeBackend.surface0
                                    borderColor: Qt.alpha(ThemeBackend.surface2, 0.6)
                                    textColor: ThemeBackend.text
                                    activeTextColor: ThemeBackend.crust
                                    fontPixelSize: rootObj.s(11)
                                    onValueChanged: function(index, value) {
                                        if (powerTabRoot.displayRefreshOptions && powerTabRoot.displayRefreshOptions[index]) {
                                            let rate = powerTabRoot.displayRefreshOptions[index].rate;
                                            powerTabRoot.setDisplayRefreshRate(rate);
                                        }
                                    }
                                }
                            }
                        ]
                    }

                    // Power saving optimizations repeater
                    Repeater {
                        model: powerTabRoot.isDesktop ? [] : powerTabRoot.optimizationsModel

                        delegate: SettingsRow {
                            id: optRow
                            required property var modelData
                            required property int index

                            settingId: "power_opt_" + modelData.id
                            searchKeywords: "power optimization " + modelData.id + " battery save tweak"
                            rootObj: powerTabRoot.rootObj
                            icon: modelData.icon || "󰚥"
                            title: I18n.t("guide.power.optimizations." + modelData.id + "_title", modelData.title)
                            description: I18n.t("guide.power.optimizations." + modelData.id + "_desc", modelData.desc)

                            Toggle {
                                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                checked: Boolean(modelData.enabled)
                                accentColor: ThemeBackend.mauve
                                baseColor: ThemeBackend.surface1
                                handleColor: ThemeBackend.crust
                                handleOffColor: ThemeBackend.text
                                onToggled: function(val) {
                                    powerTabRoot.setOptimization(modelData.id, val);
                                }
                            }
                        }
                    }
                }
            }

            // 3. Battery Conservation Mode & Charge Limit
            SettingsBlob {
                visible: powerTabRoot.hasBattery

                SettingsGroup {
                    id: conservationGroup
                    searchable: powerTabRoot.hasBattery
                    settingId: "power_conservation"
                    searchKeywords: "battery conservation protection limit 80 health prolong"
                    rootObj: powerTabRoot.rootObj
                    icon: "󰂄"
                    title: I18n.t("guide.power.threshold.conservation_title", "Conservation mode")
                    description: I18n.t("guide.power.threshold.conservation_desc", "Limit charging to 80% to prolong battery lifespan")
                    expanded: powerTabRoot.conservationMode && powerTabRoot.hasThresholdSupport

                    Toggle {
                        id: conservationToggle
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        checked: powerTabRoot.conservationMode
                        accentColor: ThemeBackend.mauve
                        baseColor: ThemeBackend.surface1
                        handleColor: ThemeBackend.crust
                        handleOffColor: ThemeBackend.text
                        onToggled: function(val) {
                            powerTabRoot.setConservation(val);
                        }
                    }

                    subSettings: [
                        SettingsRow {
                            id: limitRow
                            searchable: powerTabRoot.hasBattery
                            rootObj: powerTabRoot.rootObj
                            baseColor: "transparent"
                            showIcon: false
                            title: I18n.t("guide.power.threshold.custom_label", "Charge limit")
                            description: I18n.t("guide.power.threshold.custom_desc", "Maximum battery charge percentage")

                            NumberSelector {
                                id: limitSelector
                                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                implicitWidth: rootObj.s(150)
                                implicitHeight: rootObj.s(32)
                                from: 70
                                to: 95
                                stepSize: 5
                                decimals: 0
                                suffix: "%"
                                value: Math.max(70, Math.min(95, powerTabRoot.thresholdEnd < 100 ? powerTabRoot.thresholdEnd : 80))
                                baseColor: ThemeBackend.surface0
                                accentColor: ThemeBackend.mauve
                                buttonColor: ThemeBackend.surface1
                                buttonTextColor: ThemeBackend.text
                                textColor: ThemeBackend.text
                                subTextColor: ThemeBackend.subtext0
                                borderColor: Qt.alpha(ThemeBackend.surface2, 0.6)
                                cornerRadius: ThemeBackend.borderRadius
                                fontFamily: ThemeBackend.fontFamily
                                fontPixelSize: rootObj.s(11)
                                onTriggered: {
                                    if (!powerTabRoot.conservationMode) return;
                                    let rounded = Math.round(limitSelector.value / 5) * 5;
                                    if (rounded >= 70 && rounded <= 95 && powerTabRoot.thresholdEnd !== rounded) {
                                        powerTabRoot.thresholdEnd = rounded;
                                        powerTabRoot.setLimit(rounded);
                                    }
                                }
                            }
                        }
                    ]
                }
            }
        }
    }
}
