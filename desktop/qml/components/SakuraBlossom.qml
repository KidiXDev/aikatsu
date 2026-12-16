pragma ComponentBehavior: Bound

import QtQuick
import Aikatsu

// Vector 5-petal Aikatsu sakura blossom motif (matches assets/icon.svg and mobile's SakuraBlossom).
Canvas {
    id: root

    property real size: 28
    property color petalColor: Theme.palette.primary
    property color centerColor: Theme.palette.tertiary
    property color innerDotColor: Theme.palette.onPrimary
    property bool showInnerDot: true

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size
    onSizeChanged: requestPaint()
    onPetalColorChanged: requestPaint()
    onCenterColorChanged: requestPaint()
    onInnerDotColorChanged: requestPaint()
    onShowInnerDotChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.clearRect(0, 0, width, height);
        const dim = Math.min(width, height);
        if (dim <= 0)
            return;

        const cx = width / 2;
        const s = dim / 256.0;
        // 5-petal radial symmetry extends further upward (0°) than downward (±144°);
        // match assets/icon.svg's +6 optical offset so the blossom looks visually centered.
        const cy = height / 2 + 6 * s;

        ctx.save();
        ctx.fillStyle = root.petalColor;

        for (let i = 0; i < 5; i++) {
            ctx.save();
            ctx.translate(cx, cy);
            ctx.rotate(i * 72 * Math.PI / 180);
            ctx.scale(s, s);
            ctx.translate(-128, -128);

            ctx.beginPath();
            ctx.moveTo(128, 128);
            ctx.bezierCurveTo(104, 112, 92, 86, 106, 58);
            ctx.bezierCurveTo(110, 52, 115, 50, 119, 54);
            ctx.lineTo(128, 65);
            ctx.lineTo(137, 54);
            ctx.bezierCurveTo(141, 50, 146, 52, 150, 58);
            ctx.bezierCurveTo(164, 86, 152, 112, 128, 128);
            ctx.closePath();
            ctx.fill();
            ctx.restore();
        }

        ctx.fillStyle = root.centerColor;
        ctx.beginPath();
        ctx.arc(cx, cy, 12 * s, 0, Math.PI * 2);
        ctx.fill();

        if (root.showInnerDot) {
            ctx.fillStyle = root.innerDotColor;
            ctx.beginPath();
            ctx.arc(cx, cy, 5 * s, 0, Math.PI * 2);
            ctx.fill();
        }
        ctx.restore();
    }
}
