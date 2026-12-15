import QtQuick
import Quickshell
import qs.components
import qs.theme

Item {
    id: root

    property var targetScreen: null
    required property real originX
    signal opening()
    function closePopup() { if (popup.windowVisible) popup.hide() }

    implicitWidth: Metrics.iconSize
    implicitHeight: Metrics.iconSize

    UpdatePopup {
        id: popup

        targetScreen: root.targetScreen
        originX: root.originX
        packages: Updates.packages
        checking: Updates.checking
        updating: Updates.updating
        checkError: Updates.checkError

        onRefreshRequested: Updates.refresh()
        onUpdateRequested: Updates.startUpdate()
    }

    Item {
        anchors.fill: parent

        TokyoIcon {
            anchors.centerIn: parent

            text: "󰏖"
            font.pixelSize: 17

            color: Updates.checkError.length > 0
                ? Colours.red
                : Updates.packages.length > 0
                    ? Colours.blue
                    : iconHover.hovered
                        ? Colours.blue
                        : Colours.text

            Behavior on color {
                ColorAnimation {
                    duration: Animations.fast
                }
            }
        }

        Rectangle {
            visible: Updates.packages.length > 0

            anchors {
                top: parent.top
                right: parent.right
                topMargin: -1
                rightMargin: -3
            }

            width: Updates.packages.length > 99
                ? 23
                : Updates.packages.length > 9
                    ? 19
                    : 14
            height: 13
            radius: 7

            color: Colours.red

            TokyoText {
                anchors.centerIn: parent

                text: Updates.packages.length > 99
                    ? "99+"
                    : String(Updates.packages.length)

                font.pixelSize: 8
                font.weight: Font.DemiBold
                color: Colours.base
            }
        }

        HoverHandler {
            id: iconHover
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            onTapped: { root.opening(); popup.toggle() }
        }
    }

}
