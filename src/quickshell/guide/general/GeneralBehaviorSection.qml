import QtQuick
import QtQuick.Layouts
import "../../"
import "../../reusables"
import "../../reusables/guide"

SettingsBlob {
    id: sectionRoot
    required property var tab
    readonly property var rootObj: tab.rootObj

    SettingsRow {
        rootObj: sectionRoot.tab.rootObj
        settingId: "general_uiscale"
        searchKeywords: "quickshell ui scale interface zoom panel bar widgets launcher settings hidpi fractional mango"
        icon: "󰍍"
        title: I18n.t("guide.general.uiscale.title", "Quickshell UI Scale")
        description: I18n.t("guide.general.uiscale.desc", "Scale top bar, widgets, launcher and settings independently of WM display scale")

        Draggable {
            id: shellUiScaleSlider
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            Layout.rightMargin: rootObj.s(8)
            implicitWidth: rootObj.s(220)
            implicitHeight: rootObj.s(18)
            from: 50
            to: 200
            stepSize: 5
            defaultValue: 100
            showValueBubble: true
            valueFormatter: function(v) { return Math.round(v) + "%" }
            value: Math.round(sectionRoot.tab.uiScale * 100)
            backgroundColor: ThemeBackend.surface0
            accentColor: ThemeBackend.mauve
            handleColor: ThemeBackend.text
            handleBorderColor: ThemeBackend.mantle
            onMoved: function(val) {
                let scaleVal = Math.round(val) / 100.0;
                if (Math.abs(sectionRoot.tab.uiScale - scaleVal) > 0.001) {
                    sectionRoot.tab.setGeneralSettingDebounced("uiScale", scaleVal);
                }
            }
            onDragFinished: {
                sectionRoot.tab.flushGeneralSettings();
            }
        }
    }

    SettingsRow {
        rootObj: sectionRoot.tab.rootObj
        settingId: "general_quickactions"
        searchKeywords: "quick actions quickactions floating overlay calculator notes timer draw converter edge"
        icon: "󱓞"
        title: I18n.t("guide.general.quickactions.title") || "Quickactions"
        description: I18n.t("guide.general.quickactions.desc") || "Enable floating quickactions overlay"

        Toggle {
            checked: sectionRoot.tab.quickactions
            accentColor: ThemeBackend.mauve
            baseColor: ThemeBackend.surface1
            handleColor: ThemeBackend.crust
            handleOffColor: ThemeBackend.text
            onToggled: function(c) {
                sectionRoot.tab.setGeneralSetting("quickactions", c);
            }
        }
    }

    SettingsRow {
        rootObj: sectionRoot.tab.rootObj
        hiddenByConfig: !sectionRoot.tab.quickactions
        settingId: "general_quickactions_fullscreen"
        searchKeywords: "quick actions quickactions fullscreen game gaming edge mouse"
        icon: "󰊓"
        title: I18n.t("guide.general.quickactions_fullscreen.title", "Free the edges in fullscreen")
        description: I18n.t("guide.general.quickactions_fullscreen.desc", "Don't open quickactions from the screen edges while a window is fullscreen")

        Toggle {
            checked: sectionRoot.tab.quickactionsFreeFullscreenEdges
            accentColor: ThemeBackend.mauve
            baseColor: ThemeBackend.surface1
            handleColor: ThemeBackend.crust
            handleOffColor: ThemeBackend.text
            onToggled: function(c) {
                sectionRoot.tab.setGeneralSetting("quickactionsFreeFullscreenEdges", c);
            }
        }
    }

    SettingsRow {
        rootObj: sectionRoot.tab.rootObj
        settingId: "general_settings_window"
        searchKeywords: "settings separate window popup panel floating app monitor"
        icon: "󰖲"
        title: I18n.t("guide.general.separatewindow.title", "Make settings a separate window")
        description: I18n.t("guide.general.separatewindow.desc", "Open settings as a regular resizable app window instead of a panel inside the shell")

        Toggle {
            checked: sectionRoot.tab.settingsSeparateWindow
            accentColor: ThemeBackend.mauve
            baseColor: ThemeBackend.surface1
            handleColor: ThemeBackend.crust
            handleOffColor: ThemeBackend.text
            onToggled: function(c) {
                sectionRoot.tab.setGeneralSetting("settingsSeparateWindow", c);
            }
        }
    }

    SettingsRow {
        visible: Updater.kind === "script"
        rootObj: sectionRoot.tab.rootObj
        settingId: "general_auto_update"
        searchKeywords: "update automatic auto updates background download upgrade self update"
        icon: "󰚰"
        title: I18n.t("guide.general.auto_update.title") || "Automatic updates"
        description: I18n.t("guide.general.auto_update.desc") || "Download updates in the background and install them when the shell restarts"

        Toggle {
            checked: sectionRoot.tab.autoUpdate
            accentColor: ThemeBackend.mauve
            baseColor: ThemeBackend.surface1
            handleColor: ThemeBackend.crust
            handleOffColor: ThemeBackend.text
            onToggled: function(c) {
                sectionRoot.tab.setGeneralSetting("autoUpdate", c);
            }
        }
    }

    SettingsRow {
        rootObj: sectionRoot.tab.rootObj
        settingId: "network_bluetooth_pairing_agent"
        searchKeywords: "bluetooth pairing agent passkey pin confirm authorization bluez"
        icon: "󰂯"
        title: I18n.t("guide.general.bluetooth_pairing_agent.title", "Bluetooth pairing agent")
        description: I18n.t("guide.general.bluetooth_pairing_agent.desc", "Show notifications to confirm Bluetooth pairing requests and passkeys")

        Toggle {
            checked: Config.getSetting("network.bluetooth.pairingAgent", true) !== false
            accentColor: ThemeBackend.mauve
            baseColor: ThemeBackend.surface1
            handleColor: ThemeBackend.crust
            handleOffColor: ThemeBackend.text
            onToggled: function(c) {
                Config.setSetting("network.bluetooth.pairingAgent", c);
            }
        }
    }
}
