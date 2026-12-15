import QtQuick
import QtQuick.Templates as T
import qs.theme

Rectangle {
    required property T.Control control
    implicitHeight: 34
    radius: 11
    color: control.hovered ? Colours.surface0 : Colours.surface2
    border.color: control.activeFocus ? Colours.cyan : control.hovered ? Colours.blue : Qt.alpha(Colours.muted, 0.65)
    Behavior on border.color { ColorAnimation { duration: Animations.fast } }
}
