pragma ComponentBehavior: Bound
import QtQuick
import "../"
import "../reusables"

Item {
    id: decor
    required property var layout
    required property var solidBg
    readonly property var barWin: layout ? layout.barWindow : null

    anchors.fill: solidBg
    visible: !!solidBg && solidBg.visible && Festive.decorations
    enabled: false

    readonly property bool isVertical: layout ? layout.isVertical : false
    readonly property bool barAtBottom: layout ? layout.barAtBottom : false
    readonly property bool barAtRight: layout ? layout.barAtRight : false
    readonly property real u: barWin ? barWin.s(1) : 1
    readonly property bool running: visible && (!barWin || (barWin.visible !== false && barWin.isRevealed))

    readonly property real rTL: solidBg ? solidBg.topLeftRadius : 0
    readonly property real rTR: solidBg ? solidBg.topRightRadius : 0
    readonly property real rBL: solidBg ? solidBg.bottomLeftRadius : 0
    readonly property real rBR: solidBg ? solidBg.bottomRightRadius : 0

    function traceRoundedRect(ctx, x, y, w, h, tl, tr, br, bl) {
        let m = Math.min(w, h) / 2;
        tl = Math.max(0, Math.min(tl, m));
        tr = Math.max(0, Math.min(tr, m));
        br = Math.max(0, Math.min(br, m));
        bl = Math.max(0, Math.min(bl, m));
        ctx.beginPath();
        ctx.moveTo(x + tl, y);
        ctx.lineTo(x + w - tr, y);
        if (tr > 0) ctx.arcTo(x + w, y, x + w, y + tr, tr);
        ctx.lineTo(x + w, y + h - br);
        if (br > 0) ctx.arcTo(x + w, y + h, x + w - br, y + h, br);
        ctx.lineTo(x + bl, y + h);
        if (bl > 0) ctx.arcTo(x, y + h, x, y + h - bl, bl);
        ctx.lineTo(x, y + tl);
        if (tl > 0) ctx.arcTo(x, y, x + tl, y, tl);
        ctx.closePath();
    }

    SettledCanvas {
        id: rimCanvas
        targetWidth: decor.width
        targetHeight: decor.height
        property color snow: Festive.snow
        property color shade: Festive.snowShade
        property color redCol: Festive.red
        property color greenCol: Festive.green
        property real unit: decor.u
        property bool vertical: decor.isVertical
        property bool atBottom: decor.barAtBottom
        property bool atRight: decor.barAtRight
        property real rtl: decor.rTL
        property real rtr: decor.rTR
        property real rbl: decor.rBL
        property real rbr: decor.rBR
        onSnowChanged: requestPaint()
        onShadeChanged: requestPaint()
        onRedColChanged: requestPaint()
        onGreenColChanged: requestPaint()
        onUnitChanged: requestPaint()
        onVerticalChanged: requestPaint()
        onAtBottomChanged: requestPaint()
        onAtRightChanged: requestPaint()
        onRtlChanged: requestPaint()
        onRtrChanged: requestPaint()
        onRblChanged: requestPaint()
        onRbrChanged: requestPaint()
        onPaint: {
            let ctx = getContext("2d");
            ctx.reset();
            let w = width, h = height;
            if (w <= 0 || h <= 0) return;

            ctx.save();
            decor.traceRoundedRect(ctx, 0, 0, w, h, rtl, rtr, rbr, rbl);
            ctx.clip();

            let u = unit;
            // Subtle frosted rim along the desktop-facing edge of the bar
            if (!vertical) {
                let rimY = atBottom ? 0 : h - Math.max(1.5, 1.5 * u);
                let g = ctx.createLinearGradient(0, 0, w, 0);
                g.addColorStop(0.0, Qt.rgba(snow.r, snow.g, snow.b, 0.08));
                g.addColorStop(0.15, Qt.rgba(snow.r, snow.g, snow.b, 0.28));
                g.addColorStop(0.5, Qt.rgba(shade.r, shade.g, shade.b, 0.22));
                g.addColorStop(0.85, Qt.rgba(snow.r, snow.g, snow.b, 0.28));
                g.addColorStop(1.0, Qt.rgba(snow.r, snow.g, snow.b, 0.08));
                ctx.fillStyle = g;
                ctx.fillRect(0, rimY, w, Math.max(1.5, 1.5 * u));
            } else {
                let rimX = atRight ? 0 : w - Math.max(1.5, 1.5 * u);
                let g = ctx.createLinearGradient(0, 0, 0, h);
                g.addColorStop(0.0, Qt.rgba(snow.r, snow.g, snow.b, 0.08));
                g.addColorStop(0.2, Qt.rgba(snow.r, snow.g, snow.b, 0.26));
                g.addColorStop(0.8, Qt.rgba(snow.r, snow.g, snow.b, 0.26));
                g.addColorStop(1.0, Qt.rgba(snow.r, snow.g, snow.b, 0.08));
                ctx.fillStyle = g;
                ctx.fillRect(rimX, 0, Math.max(1.5, 1.5 * u), h);
            }

            // Delicate outer frosted border stroke
            decor.traceRoundedRect(ctx, 0.5, 0.5, Math.max(1, w - 1), Math.max(1, h - 1), Math.max(0, rtl - 0.5), Math.max(0, rtr - 0.5), Math.max(0, rbr - 0.5), Math.max(0, rbl - 0.5));
            ctx.lineWidth = Math.max(1, u * 0.8);
            ctx.strokeStyle = Qt.rgba(snow.r, snow.g, snow.b, 0.14);
            ctx.stroke();

            ctx.restore();
        }
    }
}
