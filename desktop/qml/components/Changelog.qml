import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Aikatsu

// Markdown release notes, scrolling past a few lines.
StyledFlickable {
    id: root

    property string text

    Layout.fillWidth: true
    Layout.preferredHeight: Math.min(notes.implicitHeight, 260)
    visible: text !== ""
    clip: true
    contentHeight: notes.implicitHeight
    ScrollBar.vertical: StyledScrollBar {}

    StyledText {
        id: notes

        width: root.width
        text: root.text
        textFormat: Text.MarkdownText
        wrapMode: Text.Wrap
        color: Theme.palette.onSurfaceVariant
        onLinkActivated: link => Qt.openUrlExternally(link)
    }
}
