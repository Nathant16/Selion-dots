import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../"
import "../"

Notification {
    id: faceRoot
    styleType: "update"

    readonly property string updateIconKind: {
        let ic = model ? String(model.icon || model.iconPath || "").toLowerCase() : "";
        if (ic.indexOf("error") !== -1) return "error";
        if (ic.indexOf("warning") !== -1) return "warning";
        return "update";
    }

    fullSummary: model && model.summary ? model.summary : I18n.t("guide.notifications.style.preview_update_summary", "Update available")
    fullBody: model && model.body !== "" ? model.body : "A new version of Selion is available."
    accentColor: isChristmas
        ? (updateIconKind === "error" || urgency === 2 ? Festive.red : (updateIconKind === "warning" ? Festive.gold : Festive.green))
        : (updateIconKind === "error" || urgency === 2 ? ThemeBackend.red : (updateIconKind === "warning" ? ThemeBackend.peach : ThemeBackend.green))
    overrideClick: true

    onCardClicked: {
        var n = delegateWrapper ? delegateWrapper.realNotif : null;
        if (n && n.actions) {
            for (let i = 0; i < n.actions.length; i++) {
                if (n.actions[i].identifier === "default") {
                    n.actions[i].invoke();
                    break;
                }
            }
        }
        Quickshell.execDetached(["bash", Caching.serpantinumDir + "/scripts/settings.sh", "open", "about"]);
        doClose();
    }

    iconArea: [
        Item {
            anchors.fill: parent

            Text {
                id: updateGlyph
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: Math.round(width / 2 - (updateGlyphMetrics.tightBoundingRect.x + updateGlyphMetrics.tightBoundingRect.width / 2))
                anchors.verticalCenterOffset: Math.round(height / 2 - (baselineOffset + updateGlyphMetrics.tightBoundingRect.y + updateGlyphMetrics.tightBoundingRect.height / 2))
                text: faceRoot.updateIconKind === "error" ? "󰀨" : (faceRoot.updateIconKind === "warning" ? "󰀪" : "󰚰")
                font.family: ThemeBackend.iconFont
                font.pixelSize: s(22)
                color: faceRoot.accentColor

                TextMetrics {
                    id: updateGlyphMetrics
                    font: updateGlyph.font
                    text: updateGlyph.text
                }
            }
        }
    ]

    headerArea: [
        Text {
            Layout.fillWidth: true
            horizontalAlignment: I18n.textAlignment
            text: model ? (model.displayName || model.appName || I18n.t("updater.notification.app_name") || "Selion Updater") : (I18n.t("updater.notification.app_name") || "Selion Updater")
            textFormat: Text.PlainText
            font.family: ThemeBackend.fontFamily
            font.weight: Font.Bold
            font.pixelSize: s(11)
            color: faceRoot.bodyText
            elide: Text.ElideRight
        }
    ]
}
