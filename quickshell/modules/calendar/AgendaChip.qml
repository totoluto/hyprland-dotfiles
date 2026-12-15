import QtQuick
import QtQuick.Controls.Basic
import qs.components
import qs.theme

Button {
    id: chip
    required property var entry
    readonly property color accent: entry.event ? Colours.blue : Colours.magenta
    text: (entry.event ? "" : "○  ") + (entry.time ? entry.time + "  " : "") + entry.title
    implicitHeight: 24
    padding: 0; horizontalPadding: 6
    ToolTip.visible: hovered && label.truncated
    ToolTip.text: "<pre>" + text.replace(/&/g, "&amp;").replace(/</g, "&lt;") + "</pre>"
    background: Rectangle {
        radius: 5
        color: Qt.alpha(chip.accent, chip.hovered ? 0.32 : 0.16)
        border.color: chip.visualFocus ? chip.accent : "transparent"
        Rectangle { width: 3; height: parent.height; radius: 2; color: chip.accent }
    }
    contentItem: TokyoText {
        id: label
        text: chip.height > 36 ? chip.entry.title + "\n" + (chip.entry.time || "") : chip.width < 110 ? chip.entry.title : chip.text
        textFormat: Text.PlainText; elide: Text.ElideRight; wrapMode: Text.Wrap
        maximumLineCount: Math.max(1, Math.floor(chip.height / 15))
        horizontalAlignment: Text.AlignLeft; font.pixelSize: 12; color: chip.accent
    }
}
