.pragma library

var DEVICE_ICONS = [
    { icon: "󰋋", keywords: ["headphone", "buds", "pods"] },
    { icon: "󰋎", keywords: ["headset"] },
    { icon: "󰓃", keywords: ["audio", "speaker", "card"] },
    { icon: "󰄜", keywords: ["phone", "iphone", "android"] },
    { icon: "󰍽", keywords: ["mouse"] },
    { icon: "󰌌", keywords: ["keyboard"] },
    { icon: "󰖺", keywords: ["controller", "gamepad"] }
];

/** Maps BlueZ icon metadata and device name to a Serpantinum Nerd Font glyph. */
function deviceIcon(iconType, name, fallbackIcon) {
    var haystack = (String(iconType || "") + " " + String(name || "")).toLowerCase();
    for (var i = 0; i < DEVICE_ICONS.length; i++) {
        var entry = DEVICE_ICONS[i];
        for (var j = 0; j < entry.keywords.length; j++) {
            if (haystack.indexOf(entry.keywords[j]) !== -1) {
                return entry.icon;
            }
        }
    }
    return fallbackIcon !== undefined ? fallbackIcon : "󰂯";
}

/** Resolves a PulseAudio Bluetooth profile token to a localized label and Nerd Font icon. */
function profileNode(rawProfile, deviceIconGlyph, translate) {
    var raw = String(rawProfile || "");
    if (raw === "Hi-Fi (A2DP)") {
        return {
            name: translate("network.bt.profile_a2dp", "Hi-Fi (A2DP)"),
            icon: "󰓃"
        };
    }
    if (raw === "Headset (HFP)") {
        return {
            name: translate("network.bt.profile_hfp", "Headset (HFP)"),
            icon: "󰋎"
        };
    }
    if (raw === "None") {
        return {
            name: translate("network.bt.profile_none", "None"),
            icon: deviceIconGlyph || "󰂯"
        };
    }
    return {
        name: translate("network.status.connected", "Connected"),
        icon: deviceIconGlyph || "󰂯"
    };
}
