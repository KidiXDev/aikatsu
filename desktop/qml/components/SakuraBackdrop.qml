pragma ComponentBehavior: Bound

import QtQuick
import Aikatsu

// Static clipped vector corner decoration: sweeping tonal rings, an oversized rotated
// 5-petal sakura watermark, and drifting single petals (desktop twin of mobile's SakuraBackdrop).
Canvas {
    id: root

    property color color: Theme.palette.primary
    property color secondaryColor: Theme.palette.tertiary
    property real blossomSize: 120
    property real strength: 1.0
    property real clipRadius: 0
    property bool bottomRight: false
    property bool alignLeft: false

    anchors.fill: parent
    onColorChanged: requestPaint()
    onSecondaryColorChanged: requestPaint()
    onBlossomSizeChanged: requestPaint()
    onStrengthChanged: requestPaint()
    onClipRadiusChanged: requestPaint()
    onBottomRightChanged: requestPaint()
    onAlignLeftChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        ctx.clearRect(0, 0, width, height);
        if (width <= 0 || height <= 0)
            return;

        if (root.clipRadius > 0) {
            const r = Math.min(root.clipRadius, width / 2, height / 2);
            ctx.beginPath();
            ctx.moveTo(r, 0);
            ctx.lineTo(width - r, 0);
            ctx.arcTo(width, 0, width, r, r);
            ctx.lineTo(width, height - r);
            ctx.arcTo(width, height, width - r, height, r);
            ctx.lineTo(r, height);
            ctx.arcTo(0, height, 0, height - r, r);
            ctx.lineTo(0, r);
            ctx.arcTo(0, 0, r, 0, r);
            ctx.closePath();
            ctx.clip();
        }

        const alphaScale = (Theme.dark ? 1.0 : 0.85) * root.strength;
        const bs = root.blossomSize;
        const anchorX = root.alignLeft ? bs * 0.16 : width - bs * 0.14;
        const anchorY = root.bottomRight ? height - bs * 0.12 : bs * 0.18;
        const hDir = root.alignLeft ? 1.0 : -1.0;
        const vDir = root.bottomRight ? -1.0 : 1.0;

        function clampA(a) {
            return Math.max(0, Math.min(1, a));
        }

        function drawSinglePetal(px, py, size, rot, fill) {
            ctx.save();
            ctx.translate(px, py);
            ctx.rotate(rot);
            const sc = size / 100.0;
            ctx.scale(sc, sc);
            ctx.translate(-50, -52);
            ctx.fillStyle = fill;
            ctx.beginPath();
            ctx.moveTo(50, 96);
            ctx.bezierCurveTo(24, 80, 10, 50, 26, 18);
            ctx.bezierCurveTo(30, 11, 36, 9, 41, 13);
            ctx.lineTo(50, 25);
            ctx.lineTo(59, 13);
            ctx.bezierCurveTo(64, 9, 70, 11, 74, 18);
            ctx.bezierCurveTo(90, 50, 76, 80, 50, 96);
            ctx.closePath();
            ctx.fill();
            ctx.restore();
        }

        // Soft sweeping tonal arcs in the corner
        ctx.fillStyle = Qt.alpha(root.color, clampA(0.065 * alphaScale));
        ctx.beginPath();
        ctx.arc(anchorX - hDir * 10, root.bottomRight ? height + 12 : -14, bs * 0.92, 0, Math.PI * 2);
        ctx.fill();

        ctx.fillStyle = Qt.alpha(root.secondaryColor, clampA(0.055 * alphaScale));
        ctx.beginPath();
        ctx.arc(anchorX + hDir * bs * 0.45, root.bottomRight ? height + 24 : -26, bs * 0.62, 0, Math.PI * 2);
        ctx.fill();

        // Oversized rotated 5-petal sakura watermark
        ctx.save();
        ctx.translate(anchorX, anchorY);
        ctx.rotate(root.alignLeft ? -0.32 : 0.32);
        const s = bs / 256.0;
        ctx.fillStyle = Qt.alpha(root.color, clampA(0.11 * alphaScale));
        for (let i = 0; i < 5; i++) {
            ctx.save();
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
        ctx.fillStyle = Qt.alpha(root.secondaryColor, clampA(0.145 * alphaScale));
        ctx.beginPath();
        ctx.arc(0, 0, 12 * s, 0, Math.PI * 2);
        ctx.fill();
        ctx.restore();

        // Two drifting single petals nearby
        drawSinglePetal(
            anchorX + hDir * bs * 0.78,
            anchorY + vDir * bs * 0.18,
            18,
            -0.65 * hDir,
            Qt.alpha(root.color, clampA(0.15 * alphaScale))
        );
        drawSinglePetal(
            anchorX + hDir * bs * 1.12,
            anchorY + vDir * bs * 0.42,
            13,
            0.85 * hDir,
            Qt.alpha(root.secondaryColor, clampA(0.13 * alphaScale))
        );
    }
}
