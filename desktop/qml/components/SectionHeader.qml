pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Aikatsu

// Unified section header: tonal icon squircle, title, optional pill count badge, and trailing slot.
RowLayout {
    id: root

    property string icon: "info"
    property string title: ""
    property string badge: ""
    property int count: -1
    property font titleFont: Theme.font.title.large
    default property alias trailing: trail.data

    readonly property string resolvedBadge: badge !== "" ? badge : count >= 0 ? String(count) : ""

    Layout.fillWidth: true
    spacing: Theme.spacing.medium

    StyledRect {
        implicitWidth: 34
        implicitHeight: 34
        radius: Theme.rounding.medium
        color: Theme.palette.secondaryContainer
        border.width: 1
        border.color: Qt.alpha(Theme.palette.primary, Theme.dark ? 0.22 : 0.16)

        MaterialIcon {
            anchors.centerIn: parent
            text: root.icon
            fill: 1
            size: 16
            color: Theme.palette.onSecondaryContainer
        }
    }

    StyledText {
        text: root.title
        font: root.titleFont
        elide: Text.ElideRight
    }

    StyledRect {
        visible: root.resolvedBadge !== ""
        implicitWidth: Math.max(24, badgeLabel.implicitWidth + 14)
        implicitHeight: 22
        radius: Theme.rounding.full
        color: Theme.palette.surfaceContainerHigh
        border.width: 1
        border.color: Qt.alpha(Theme.palette.outlineVariant, 0.45)

        StyledText {
            id: badgeLabel

            anchors.centerIn: parent
            text: root.resolvedBadge
            font: Theme.font.label.medium
            color: Theme.palette.onSurfaceVariant
        }
    }

    Item {
        Layout.fillWidth: true
    }

    RowLayout {
        id: trail

        spacing: Theme.spacing.small
    }
}
