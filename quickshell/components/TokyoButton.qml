import QtQuick
import QtQuick.Controls.Basic
import qs.theme

Button {
    id: control
    horizontalPadding: 14
    implicitHeight: 34
    opacity: enabled ? 1 : 0.55
    contentItem: TokyoText {
        text: control.text
        font.pixelSize: 13
        font.weight: Font.DemiBold
        elide: Text.ElideRight
        color: control.highlighted ? Colours.surface2 : control.flat ? Colours.cyan : Colours.text
    }
    background: Rectangle {
        radius: 11
        color: control.highlighted ? (control.hovered ? Colours.cyan : Colours.blue)
            : control.hovered ? Qt.tint(Colours.surface0, Qt.alpha(Colours.blue, 0.15))
            : control.flat ? "transparent" : Colours.surface0
        border.color: control.visualFocus ? Colours.text : "transparent"
        border.width: 2
        opacity: control.down ? 0.72 : 1
        Behavior on color { ColorAnimation { duration: Animations.fast } }
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
}
