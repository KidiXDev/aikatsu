pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Aikatsu

// Warm empty/error state with sculpted scalloped sakura medallion, kaomoji pill, and message.
// Extra children (e.g. a retry button) stack underneath.
ColumnLayout {
    id: root

    property string face: "(｡•́︿•̀｡)"
    property string title
    property string message
    property string details // raw error text, small and selectable
    property color tint: Theme.palette.primary
    readonly property bool isError: Qt.colorEqual(tint, Theme.palette.error)

    spacing: Theme.spacing.medium

    ScallopBadge {
        Layout.alignment: Qt.AlignHCenter
        size: 72
        lobes: 8
        depth: 0.095
        color: root.isError
            ? Qt.alpha(Theme.palette.errorContainer, Theme.dark ? 0.48 : 0.55)
            : Qt.alpha(Theme.palette.secondaryContainer, Theme.dark ? 0.48 : 0.58)
        borderColor: Qt.alpha(root.tint, 0.34)
        borderWidth: 1.25

        SakuraBlossom {
            visible: !root.isError
            size: 46
            petalColor: root.tint
            centerColor: Theme.palette.tertiary
            innerDotColor: Theme.palette.onPrimary
        }

        MaterialIcon {
            visible: root.isError
            text: "sentiment_dissatisfied"
            fill: 1
            size: 24
            color: root.tint
        }
    }

    StyledRect {
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: faceText.implicitWidth + Theme.padding.largeIncreased * 2
        implicitHeight: faceText.implicitHeight + Theme.padding.small * 2
        radius: Theme.rounding.full
        color: Theme.palette.surfaceContainerHigh
        border.width: 1
        border.color: Qt.alpha(root.tint, 0.3)

        StyledText {
            id: faceText

            anchors.centerIn: parent
            text: root.face
            font: Theme.font.title.large
            color: root.tint
        }
    }

    StyledText {
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: Theme.spacing.extraSmall
        visible: text !== ""
        text: root.title
        font: Theme.font.headline.small
    }

    StyledText {
        Layout.alignment: Qt.AlignHCenter
        Layout.maximumWidth: 420
        visible: text !== ""
        text: root.message
        color: Theme.palette.onSurfaceVariant
        font: Theme.font.body.large
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        lineHeight: 1.2
    }

    StyledRect {
        Layout.alignment: Qt.AlignHCenter
        Layout.maximumWidth: 480
        visible: root.details !== ""
        implicitWidth: Math.min(480, detailEdit.implicitWidth + Theme.padding.large * 2)
        implicitHeight: detailEdit.implicitHeight + Theme.padding.small * 2
        radius: Theme.rounding.medium
        color: Theme.palette.surfaceContainerHigh
        border.width: 1
        border.color: Qt.alpha(Theme.palette.outlineVariant, 0.45)

        TextEdit {
            id: detailEdit

            anchors.fill: parent
            anchors.leftMargin: Theme.padding.large
            anchors.rightMargin: Theme.padding.large
            anchors.topMargin: Theme.padding.small
            anchors.bottomMargin: Theme.padding.small
            text: root.details
            readOnly: true
            selectByMouse: true
            color: Qt.alpha(Theme.palette.onSurfaceVariant, 0.85)
            selectionColor: Theme.palette.secondaryContainer
            font: Theme.font.body.small
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
        }
    }
}
