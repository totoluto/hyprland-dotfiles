import QtQuick
import QtQuick.Layouts
import qs.components
import qs.theme

Rectangle {
    id: root

    required property string label
    required property string icon
    property color accent: Colours.blue

    signal clicked()
    activeFocusOnTab: true
    Accessible.name: label
    Accessible.role: Accessible.Button
    Accessible.onPressAction: clicked()
    Keys.onSpacePressed: clicked()
    Keys.onReturnPressed: clicked()

    Layout.fillWidth: true
    implicitWidth: 130
    implicitHeight: 38
    radius: 13
    color: activeFocus || hover.hovered ? Colours.surface1 : "transparent"

    RowLayout {
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: 14
        spacing: 8

        TokyoIcon {
            Layout.preferredWidth: 24
            text: root.icon
            font.pixelSize: 17
            color: root.accent
        }

        TokyoText {
            text: root.label
            font.pixelSize: 13
        }

    }

    HoverHandler {
        id: hover

        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        onTapped: root.clicked()
    }

    Behavior on color {
        ColorAnimation {
            duration: Animations.fast
        }

    }

}
