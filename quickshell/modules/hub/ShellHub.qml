import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

import QtQuick
import QtQuick.Layouts

import qs.components
import qs.config
import qs.theme

import qs.modules.hub.apps
import qs.modules.hub.media
import qs.modules.hub.performance
import qs.modules.hub.controls

import qs.modules.bar
import qs.modules.calendar
import qs.modules.activity.notifications

Scope {
    id: root

    property string page: ""
    property string pendingPowerAction: ""
    readonly property bool expanded: page !== ""
    readonly property var mainScreen: {
        const screens = Quickshell.screens
        const preferred = screens.find(s => s.name === Settings.mainScreenName)
        if (preferred) return preferred
        return screens.find(s => {
            const monitor = Hyprland.monitorFor(s)
            return monitor && monitor.x === 0 && monitor.y === 0
        }) || screens[0] || null
    }

    readonly property var launcherScreen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) || mainScreen
    property var widgetScreen: mainScreen

    Timer {
        id: applyBlur
        interval: 100
        running: true
        onTriggered: {
            if (!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")) return
            const size = Math.max(1, Math.min(10, Appearance.blurStrength))
            Quickshell.execDetached(Hyprland.usingLua
                ? ["hyprctl", "eval", "hl.config({decoration={blur={size=" + size + "}}})"]
                : ["hyprctl", "keyword", "decoration:blur:size", String(size)])
        }
    }
    Connections {
        target: Appearance
        function onBlurStrengthChanged() { applyBlur.restart() }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded") applyBlur.restart()
        }
    }

    function show(name) {
        widgetScreen = name === "Apps" ? launcherScreen : mainScreen
        bar.closeUpdates()
        pendingPowerAction = ""
        if (name === "Today" && page !== "Reminders") today.reset()
        page = name
        if (name === "Apps") apps.reset()
        if (name === "Media") media.selectBestPlayer()
        Qt.callLater(() => {
            if (page !== name) return
            if (name === "Apps") apps.focusSearch()
            else if (name === "Reminders") reminders.focusInput()
            else panel.contentItem.forceActiveFocus()
        })
    }

    function hide() {
        page = ""
        pendingPowerAction = ""
    }

    function toggle(name) {
        if (name === "Updates" || (page === name && (name !== "Apps" || widgetScreen === launcherScreen))) hide()
        else show(name)
    }

    function openSettings() {
        hide()
        bar.closeUpdates()
        Quickshell.execDetached(["qs", "--no-duplicate", "-p", Quickshell.shellDir + "/settings.qml"])
    }

    function requestPowerAction(action) {
        if (action === "lock") {
            root.hide()

            Quickshell.execDetached([
                "hyprlock"
            ])

            return
        }

        root.pendingPowerAction = action
    }

    function executePowerAction() {
        const action = root.pendingPowerAction

        root.pendingPowerAction = ""

        if (action === "restart") {
            Quickshell.execDetached([
                "systemctl",
                "reboot"
            ])
        } else if (action === "poweroff") {
            Quickshell.execDetached([
                "systemctl",
                "poweroff"
            ])
        } else if (action === "hibernate") {
            Quickshell.execDetached([
                "systemctl",
                "hibernate"
            ])
        }
    }

    IpcHandler {
        target: "hub"
        function toggle(): void { root.toggle("Apps") }
        function show(): void { root.show("Apps") }
        function hide(): void { root.hide() }
        function controls(): void { root.show("Sound") }
        function network(): void { root.show("Network") }
        function bluetooth(): void { root.show("Bluetooth") }
        function power(): void { root.show("Power") }
        function performance(): void { root.show("Performance") }
        function media(): void { root.show("Media") }
        function settings(): void { root.openSettings() }
    }

    IpcHandler {
        target: "activity"
        function toggle(): void { root.toggle("Today") }
        function notifications(): void { root.show("Notifications") }
        function reminders(): void { root.show("Reminders") }
        function hide(): void { root.hide() }
    }

    NotificationPopup {
        targetScreen: root.mainScreen
        suppressed: Appearance.quiet || root.page === "Notifications"
    }

    PanelWindow {
        screen: root.mainScreen
        visible: root.mainScreen !== null
        anchors { top: true; left: true; right: true }
        implicitHeight: Metrics.attachedBarHeight
        exclusiveZone: Metrics.attachedBarHeight
        color: "transparent"
        focusable: false
        Bar {
            id: bar
            screen: root.mainScreen
            width: parent.width
            height: Metrics.attachedBarHeight
            onOpenPage: name => root.toggle(name)
            onSettingsRequested: root.openSettings()
        }
    }

    PanelWindow {
        id: panel
        screen: root.widgetScreen || root.mainScreen
        visible: root.mainScreen !== null
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        focusable: root.expanded
        mask: Region { item: root.expanded ? backdrop : null }
        BackgroundEffect.blurRegion: Region { item: Appearance.widgetColor.a === 1 ? null : cards.current; radius: 22 }
        Shortcut {
            enabled: root.expanded
            sequence: "Escape"
            onActivated: {
                if (root.pendingPowerAction) root.pendingPowerAction = ""
                else root.hide()
            }
        }
        MouseArea {
            id: backdrop
            anchors.fill: parent
            anchors.topMargin: panel.screen === root.mainScreen ? bar.height : 0
            enabled: root.expanded
            onClicked: root.hide()
        }
        Item {
            id: cards
            anchors.fill: parent
            readonly property var current: children.find(item => item.name === root.page) ?? null

            component Widget: Rectangle {
                id: card
                required property string name
                required property string kanji
                property bool centered: false
                property bool alignRight: false
                readonly property bool active: root.page === name
                default property alias contents: content.data
                enabled: active
                visible: opacity > 0
                opacity: active ? 1 : 0
                width: Math.min(implicitWidth, parent.width - 28)
                height: Math.min(implicitHeight, parent.height - bar.height - 24)
                x: alignRight ? parent.width - width - 14 : (parent.width - width) / 2
                y: centered ? (parent.height - height) / 2 : bar.height + 10
                layer.enabled: opacity > 0 && opacity < 1
                radius: 22
                color: Appearance.widgetColor
                border.color: "#60565f89"
                Behavior on opacity { NumberAnimation { duration: Animations.fast; easing.type: Easing.OutCubic } }
                data: [
                    Rectangle {
                        anchors.fill: parent
                        anchors.topMargin: 6
                        anchors.bottomMargin: -6
                        z: -1
                        radius: 22
                        color: "#24060918"
                    },
                    MouseArea { anchors.fill: parent },
                    Row {
                        x: 22; y: 14; spacing: 10
                        TokyoText { text: card.kanji; font.pixelSize: 21; color: Colours.magenta; font.weight: Font.Bold }
                        TokyoText { anchors.verticalCenter: parent.verticalCenter; text: card.name; font.pixelSize: 12; color: "#969db5" }
                    },
                    CalendarButton { anchors.right: parent.right; anchors.rightMargin: 18; y: 14; text: "×"; onClicked: root.hide() },
                    Item { id: content; anchors.fill: parent; anchors.margins: 18; anchors.topMargin: 56 }
                ]
            }
            Widget {
                name: "Apps"; kanji: "起動"; centered: true
                implicitWidth: 610; implicitHeight: 488
                AppsTab { id: apps; anchors.fill: parent; onRequestClose: root.hide() }
            }
            Widget {
                name: "Today"; kanji: "今日"
                implicitWidth: 710; implicitHeight: 450
                TodayTab { id: today; anchors.fill: parent; onOpenReminders: root.show("Reminders") }
            }
            Widget {
                name: "Reminders"; kanji: "予定"
                implicitWidth: 470; implicitHeight: 440
                Reminders { id: reminders; anchors.fill: parent; onBack: root.show("Today") }
            }
            Widget {
                name: "Media"; kanji: "音楽"
                implicitWidth: 600; implicitHeight: 390
                MediaTab { id: media; anchors.fill: parent; active: root.page === "Media" }
            }
            Widget {
                name: "Notifications"; kanji: "通知"; alignRight: true
                implicitWidth: 402; implicitHeight: 550
                NotificationsTab { anchors.fill: parent; active: root.page === "Notifications" }
            }
            Widget {
                name: "Performance"; kanji: "性能"; alignRight: true
                implicitWidth: 620; implicitHeight: 400
                PerformanceTab { anchors.fill: parent; active: root.page === "Performance" }
            }
            Widget {
                name: "Power"; kanji: "電源"; centered: true
                implicitWidth: 340; implicitHeight: 268
                HubFooter {
                    anchors.fill: parent
                    pendingAction: root.pendingPowerAction
                    onActionRequested: action => root.requestPowerAction(action)
                    onCancelRequested: root.pendingPowerAction = ""
                    onConfirmRequested: root.executePowerAction()
                }
            }
            Widget {
                name: "Network"; kanji: "通信"; alignRight: true
                implicitWidth: 460; implicitHeight: 480
                NetworkPanel { anchors.fill: parent; active: root.page === "Network" }
            }
            Widget {
                name: "Bluetooth"; kanji: "接続"; alignRight: true
                implicitWidth: 460; implicitHeight: 480
                BluetoothPanel { anchors.fill: parent; active: root.page === "Bluetooth" }
            }
            Widget {
                name: "Sound"; kanji: "音量"; alignRight: true
                implicitWidth: 460; implicitHeight: 480
                SoundPanel { anchors.fill: parent; active: root.page === "Sound" }
            }
        }
    }
}
