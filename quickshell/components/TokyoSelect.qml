import QtQuick
import QtQuick.Controls.Basic
import qs.theme

ComboBox {
    id: controlBox
    leftPadding: 12
    rightPadding: 34
    opacity: enabled ? 1 : 0.55
    background: TokyoField { control: controlBox }
    contentItem: TokyoText {
        text: controlBox.displayText
        textFormat: Text.PlainText
        font.pixelSize: 13
        horizontalAlignment: Text.AlignLeft
        elide: Text.ElideRight
    }
    indicator: TokyoText {
        x: controlBox.width - width - 12
        anchors.verticalCenter: parent.verticalCenter
        text: "⌄"
        bottomPadding: 5
        font.pixelSize: 17
        color: Colours.cyan
        rotation: controlBox.down ? 180 : 0
    }
    palette.mid: "transparent"
    popup.padding: 5
    popup.height: Math.min(popup.contentItem.implicitHeight + 10, 266, controlBox.Window.height - 12)
    popup.background: Rectangle { radius: 12; color: Colours.surface1; border.color: Colours.muted }
    delegate: ItemDelegate {
        id: option
        required property int index
        width: ListView.view.width
        implicitHeight: 32
        text: controlBox.textAt(index)
        highlighted: controlBox.highlightedIndex === index
        contentItem: TokyoText {
            text: option.text
            textFormat: Text.PlainText
            font.pixelSize: 13
            horizontalAlignment: Text.AlignLeft
            elide: Text.ElideRight
            color: option.index === controlBox.currentIndex ? Colours.cyan : Colours.text
        }
        background: Rectangle {
            radius: 8
            color: option.highlighted || option.hovered ? Colours.surface0 : "transparent"
        }
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
}