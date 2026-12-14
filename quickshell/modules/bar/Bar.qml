import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.modules.update
import qs.services
import qs.theme

Item {
    id: root
    required property var screen
    signal openPage(string page)
    signal settingsRequested()
    readonly property var playing: Mpris.players.values.find(p => p.isPlaying) ?? null
    function closeUpdates() { updates.closePopup() }

    component Action: TokyoIcon {
        required property string label
        signal clicked()
        Accessible.name: label
        Accessible.role: Accessible.Button
        Accessible.onPressAction: clicked()
        activeFocusOnTab: true
        Keys.onSpacePressed: clicked()
        Keys.onReturnPressed: clicked()
        color: hover.hovered || activeFocus ? Colours.cyan : Colours.text
        Layout.preferredWidth: 26
        Layout.preferredHeight: 32
        scale: tap.pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: Animations.fast } }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: tap; onTapped: parent.clicked() }
    }

    TopIsland {
        placement: "left"
        anchors.left: parent.left
        contentSpacing: 10
        Action {
            label: "Applications"
            text: "夜空"
            font.family: Typography.textFamily
            font.weight: Font.Bold
            font.pixelSize: 16
            Layout.preferredWidth: 40
            color: Colours.magenta
            onClicked: root.openPage("Apps")
        }
        Workspaces { screen: root.screen }
    }

    TopIsland {
        anchors.horizontalCenter: parent.horizontalCenter
        contentSpacing: 12
        Clock {
            font.weight: Font.DemiBold
            font.pixelSize: 17
            Accessible.name: "Calendar"
            Accessible.role: Accessible.Button
            Accessible.onPressAction: clicked()
            onClicked: root.openPage("Today")
        }
        TokyoText {
            visible: Appearance.nowPlaying && root.playing !== null && root.width > right.width * 2 + 360
            text: "♫  " + (root.playing?.trackTitle || root.playing?.identity || "Media")
            textFormat: Text.PlainText
            Layout.maximumWidth: 162
            elide: Text.ElideRight
            font.pixelSize: 13
            color: Colours.magenta
            TapHandler { onTapped: root.openPage("Media") }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
        }
    }

    TopIsland {
        id: right
        placement: "right"
        anchors.right: parent.right
        contentSpacing: 8
        Tray { visible: implicitWidth > 0 && root.width > 1000 }
        Update { id: updates; targetScreen: root.screen; onOpening: root.openPage("Updates") }
        Action { label: "Performance"; text: "󰓅"; onClicked: root.openPage("Performance") }
        Action { label: "Network"; text: "󰤨"; onClicked: root.openPage("Network") }
        Action { label: "Bluetooth"; text: "󰂯"; onClicked: root.openPage("Bluetooth") }
        Action { label: "Sound"; text: "󰕾"; onClicked: root.openPage("Sound") }
        Battery {}
        Action {
            label: "Notifications"
            text: NotificationService.count ? "󰂞" : "󰂜"
            onClicked: root.openPage("Notifications")
        }
        Action { label: "Settings"; text: ""; onClicked: root.settingsRequested() }
        Action { label: "Power"; text: "󰐥"; onClicked: root.openPage("Power") }
    }
}
