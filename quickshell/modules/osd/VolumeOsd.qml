import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import qs.components
import qs.services
import qs.theme

Scope {
    id: root

    required property bool suppressed
    property bool armed: false
    required property var mainScreen

    function reveal() {
        hideTimer.restart();
    }

    Timer {
        interval: 1200
        running: true
        repeat: false
        onTriggered: root.armed = true
    }

    Timer {
        id: hideTimer

        interval: Metrics.osdTimeout
        repeat: false
    }

    Connections {
        function onVolumeChanged() {
            if (root.armed) {
                root.reveal();
            }
        }

        function onMutedChanged() {
            if (root.armed) {
                root.reveal();
            }
        }

        target: Audio
    }

    Connections {
        function onValueChanged() {
            if (root.armed && Brightness.available) {
                root.reveal();
            }
        }

        target: Brightness
    }

    PanelWindow {
        id: drawer
        readonly property bool expanded: !root.suppressed && (hover.hovered || grace.running || hideTimer.running || volume.pressed || brightness.pressed)

        screen: root.mainScreen
        visible: root.mainScreen !== null
        anchors.bottom: true
        exclusiveZone: Metrics.drawerHandleHeight
        implicitWidth: 392
        implicitHeight: controls.implicitHeight + Metrics.drawerHandleHeight + 12
        color: "transparent"
        focusable: false
        mask: Region { item: root.suppressed ? null : hitArea }

        Timer {
            id: grace
            interval: Metrics.drawerHoverCloseDelay
        }

        TopIsland {
            id: island
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            rotation: 180
            width: drawer.expanded ? parent.width : 144
            height: drawer.expanded ? parent.height : Metrics.drawerHandleHeight
            shoulderWidth: drawer.expanded ? 42 : 22
            Behavior on width { NumberAnimation { duration: Animations.fast; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: Animations.fast; easing.type: Easing.OutCubic } }
        }

        Item {
            id: hitArea
            anchors.fill: island
            clip: true
            HoverHandler {
                id: hover
                enabled: !root.suppressed
                onHoveredChanged: if (!hovered) grace.restart()
            }
            TapHandler { enabled: !root.suppressed; onTapped: root.reveal() }

            ColumnLayout {
                id: controls
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Metrics.drawerHandleHeight
                width: drawer.width - 104
                spacing: 4
                enabled: drawer.expanded
                opacity: drawer.expanded ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Animations.fast } }

                Level {
                    id: volume
                    name: "Volume"
                    icon: Audio.icon
                    label: Audio.muted ? "M" : Audio.percent + "%"
                    enabled: Audio.available
                    level: Audio.muted ? 0 : Math.min(Audio.volume, 1)
                    onEdited: value => Audio.setVolume(value)
                }
                Level {
                    id: brightness
                    name: "Brightness"
                    icon: "󰃠"
                    visible: Brightness.available
                    level: Brightness.value
                    onEdited: value => Brightness.setBrightness(value)
                }
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 7
                width: 72
                height: 4
                radius: 2
                color: "white"
            }
        }
    }

    component Level: RowLayout {
        id: row
        required property string name
        required property string icon
        required property real level
        property string label: Math.round(level * 100) + "%"
        readonly property bool pressed: slider.pressed
        signal edited(real value)
        Layout.fillWidth: true
        spacing: 10
        opacity: enabled ? 1 : 0.45

        TokyoIcon { text: row.icon; Layout.preferredWidth: 24; font.pixelSize: 19 }
        Slider {
            id: slider
            Accessible.name: row.name
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            padding: 0
            value: row.level
            wheelEnabled: true
            stepSize: 0.05
            onMoved: row.edited(value)
            handle: null
            background: Rectangle {
                y: (slider.height - height) / 2
                height: 8
                radius: 4
                color: Colours.surface0
                Rectangle {
                    width: parent.width * slider.position
                    height: parent.height
                    radius: 4
                    color: Colours.blue
                }
            }
        }
        TokyoText { text: row.label; Layout.preferredWidth: 46; font.pixelSize: 13; horizontalAlignment: Text.AlignRight }
    }
}
