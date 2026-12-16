pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Aikatsu

// Tinted status band at the top of a room or page: shows what is true right now + primary actions,
// framed with a warm sakura border and clipped corner blossom watermark.
StyledRect {
    id: root

    default property alias content: bandRow.data
    property alias spacing: bandRow.spacing
    property real blossomSize: 118
    property real backdropStrength: 1.0

    Layout.fillWidth: true
    implicitHeight: bandRow.implicitHeight + Theme.padding.largeIncreased * 2
    radius: Theme.rounding.largeIncreased
    color: Qt.alpha(Theme.palette.secondaryContainer, Theme.dark ? 0.36 : 0.48)
    border.width: 1
    border.color: Qt.alpha(Theme.palette.primary, Theme.dark ? 0.24 : 0.2)

    SakuraBackdrop {
        clipRadius: root.radius
        blossomSize: root.blossomSize
        strength: root.backdropStrength
    }

    RowLayout {
        id: bandRow

        anchors.fill: parent
        anchors.margins: Theme.padding.largeIncreased
        spacing: Theme.spacing.large
    }
}
