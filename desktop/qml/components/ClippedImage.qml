import QtQuick
import QtQuick.Shapes
import Aikatsu

// Rounded image with a warm sakura blossom placeholder while loading or missing.
Item {
    id: root

    property alias source: img.source
    property alias status: img.status
    property real radius: Theme.rounding.medium
    property color placeholder: Theme.palette.surfaceContainerHigh

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: root.placeholder
        visible: img.status !== Image.Ready

        SakuraBlossom {
            anchors.centerIn: parent
            size: Math.max(20, Math.min(44, Math.min(root.width, root.height) * 0.34))
            petalColor: Theme.palette.primary
            centerColor: Theme.palette.secondary
            innerDotColor: Theme.palette.onPrimary
            opacity: img.status === Image.Error ? 0.14 : 0.26
        }

        MaterialIcon {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Theme.spacing.small
            visible: img.status === Image.Error && root.width >= 64
            text: "broken_image"
            color: Theme.palette.onSurfaceVariant
            opacity: 0.45
            size: 14
        }
    }

    Image {
        id: img

        anchors.fill: parent
        visible: false
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        sourceSize.width: width * Screen.devicePixelRatio
        sourceSize.height: height * Screen.devicePixelRatio
    }

    // Fills from the image's texture directly; a layer mask would cost two offscreen buffers per image.
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        opacity: img.status === Image.Ready ? 1 : 0

        ShapePath {
            // The fill is the whole picture at its texture size over the device pixel ratio, while a raster Image's
            // implicit size is in device pixels, so crop it here as PreserveAspectCrop would.
            readonly property real fillWidth: img.implicitWidth / Screen.devicePixelRatio
            readonly property real fillHeight: img.implicitHeight / Screen.devicePixelRatio
            readonly property real crop: fillWidth > 0 ? Math.max(root.width / fillWidth, root.height / fillHeight) : 1

            strokeWidth: -1
            fillItem: img
            fillTransform: PlanarTransform.fromAffineMatrix(crop, 0, 0, crop, (root.width - fillWidth * crop) / 2, (root.height - fillHeight * crop) / 2)

            PathRectangle {
                width: root.width
                height: root.height
                radius: root.radius
            }
        }

        Behavior on opacity {
            Anim {
                type: Anim.SlowEffects
            }
        }
    }
}
