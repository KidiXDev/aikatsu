pragma ComponentBehavior: Bound

import QtQuick
import Aikatsu

// Soft multi-point warm sakura/lavender ambient surface aura (desktop twin of mobile's Ambient).
// Painted into a Canvas only when resized or theme-switched so idle scrolling costs zero CPU.
Canvas {
    id: root

    property color primaryColor: Theme.palette.primary
    property color tertiaryColor: Theme.palette.tertiary
    property color secondaryColor: Theme.palette.secondary
    property real strength: Theme.dark ? 0.085 : 0.13

    anchors.fill: parent
    onPrimaryColorChanged: requestPaint()
    onTertiaryColorChanged: requestPaint()
    onSecondaryColorChanged: requestPaint()
    onStrengthChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.clearRect(0, 0, width, height);
        if (width <= 0 || height <= 0)
            return;

        const longest = Math.max(width, height);
        const fields = [
            { x: -width * 0.08, y: -height * 0.12, r: longest * 0.66, c: root.primaryColor, a: root.strength },
            { x: width * 1.06, y: height * 0.12, r: longest * 0.56, c: root.tertiaryColor, a: root.strength * 0.78 },
            { x: width * 0.16, y: height * 1.08, r: longest * 0.62, c: root.secondaryColor, a: root.strength * 0.72 }
        ];

        for (let i = 0; i < fields.length; i++) {
            const f = fields[i];
            const g = ctx.createRadialGradient(f.x, f.y, 0, f.x, f.y, f.r);
            g.addColorStop(0.0, Qt.alpha(f.c, f.a));
            g.addColorStop(0.25, Qt.alpha(f.c, f.a * 0.62));
            g.addColorStop(0.5, Qt.alpha(f.c, f.a * 0.28));
            g.addColorStop(0.75, Qt.alpha(f.c, f.a * 0.08));
            g.addColorStop(1.0, Qt.alpha(f.c, 0));
            ctx.fillStyle = g;
            ctx.beginPath();
            ctx.arc(f.x, f.y, f.r, 0, Math.PI * 2);
            ctx.fill();
        }
    }
}
