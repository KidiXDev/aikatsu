pragma ComponentBehavior: Bound

import QtQuick
import Aikatsu

// Material 3 Expressive scalloped flower-cookie seal (desktop twin of mobile's ScallopBadge).
// Geometry: r(θ) = R * (1 - depth + depth * cos(lobes * θ))
Item {
    id: root

    property real size: 46
    property int lobes: 8
    property real depth: 0.095
    property real angle: 0
    property color color: Theme.palette.secondaryContainer
    property color borderColor: "transparent"
    property real borderWidth: 1
    default property alias content: slot.data

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    Behavior on color {
        CAnim {}
    }
    Behavior on borderColor {
        CAnim {}
    }

    Canvas {
        id: canvas

        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        Connections {
            target: root
            function onColorChanged(): void { canvas.requestPaint(); }
            function onBorderColorChanged(): void { canvas.requestPaint(); }
            function onBorderWidthChanged(): void { canvas.requestPaint(); }
            function onLobesChanged(): void { canvas.requestPaint(); }
            function onDepthChanged(): void { canvas.requestPaint(); }
            function onAngleChanged(): void { canvas.requestPaint(); }
        }

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            if (width <= 0 || height <= 0)
                return;

            const hasBorder = root.borderColor.a > 0 && root.borderWidth > 0;
            const inset = hasBorder ? root.borderWidth * 0.75 : 0.5;
            const cx = width / 2;
            const cy = height / 2;
            const rx = Math.max(1, width / 2 - inset);
            const ry = Math.max(1, height / 2 - inset);
            const steps = Math.max(64, root.lobes * 14);

            ctx.beginPath();
            for (let i = 0; i <= steps; i++) {
                const a = (i / steps) * Math.PI * 2 + root.angle;
                const r = 1 - root.depth + root.depth * Math.cos(root.lobes * (a - root.angle));
                const x = cx + rx * r * Math.cos(a);
                const y = cy + ry * r * Math.sin(a);
                if (i === 0)
                    ctx.moveTo(x, y);
                else
                    ctx.lineTo(x, y);
            }
            ctx.closePath();
            ctx.fillStyle = root.color;
            ctx.fill();

            if (hasBorder) {
                ctx.strokeStyle = root.borderColor;
                ctx.lineWidth = root.borderWidth;
                ctx.stroke();
            }
        }
    }

    Item {
        id: slot

        function centerChildren(): void {
            for (let i = 0; i < children.length; i++)
                children[i].anchors.centerIn = slot;
        }

        anchors.fill: parent
        Component.onCompleted: centerChildren()
        onChildrenChanged: centerChildren()
    }
}
