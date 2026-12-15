import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

import QtQuick
import QtQuick.Layouts

import qs.components
import qs.services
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
    readonly property var mainScreen: Displays.primary
    readonly property var focused: Displays.independent.find(s => s.name === Hyprland.focusedMonitor?.name)
        || mainScreen || Displays.independent[0] || null
    property var widgetScreen: mainScreen
    readonly property var currentBar: bars.instances.find(w => w.modelData === panel.screen)?.barItem ?? null
    readonly property var primaryBar: bars.instances.find(w => w.modelData === mainScreen)?.barItem ?? null
    readonly property string settingsPath: Quickshell.shellDir + "/settings.qml"

    Component.onCompleted: { Agenda.start(); Displays.shell = true; Displays.refresh() }
    function closeUpdates(except = null) {
        for (const win of bars.instances) if (win.modelData !== except) win.barItem.closeUpdates()
    }
    function show(name, screen = focused) {
        if (!screen) { openSettings(true); return }
        widgetScreen = screen
        closeUpdates()
        promptTimer.stop()
        if (name === "Displays") Displays.refresh()
        pendingPowerAction = ""
        if (name === "Today") { today.reset(); Agenda.request("list") }
        page = name
        if (name === "Apps") apps.reset()
        if (name === "Media") media.selectBestPlayer()
        Qt.callLater(() => {
            if (page !== name) return
            if (name === "Apps") apps.focusSearch()
            else panel.contentItem.forceActiveFocus()
        })
    }

    function hide() {
        page = ""
        pendingPowerAction = ""
    }

    function toggle(name, screen = focused) {
        if (name === "Updates") { closeUpdates(screen); hide() }
        else if (page === name && widgetScreen === screen) hide()
        else show(name, screen)
    }

    function openSettings(displays = false) {
        hide()
        closeUpdates()
        if (displays) displaySettings.running = true
        else Quickshell.execDetached(["qs", "--no-duplicate", "-p", settingsPath])
    }
    Process {
        id: displaySettings
        command: ["qs", "-d", "--no-duplicate", "-p", root.settingsPath]
        onExited: Quickshell.execDetached(["qs", "ipc", "-p", root.settingsPath, "call", "settings", "displays"])
    }

    function requestPowerAction(action) {
        if (action === "lock") {
            root.hide()

            Quickshell.execDetached(["sh", "-c", 'python3 -B "$1" lock || exec hyprlock',
                "yozora-lock", Quickshell.shellDir + "/services/wallpaper.py"])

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
        function screenshot(): void {
            const index = Qt.application.screens.findIndex(s => s.name === root.focused?.name)
            root.hide()
            root.closeUpdates()
            Quickshell.execDetached(index < 0 ? ["flameshot", "gui"]
                : ["flameshot", "screen", "--number", String(index), "--edit"])
        }
        function displays(): void { root.toggle("Displays") }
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
        function reminders(): void { root.openCalendar(true) }
        function calendar(): void { root.openCalendar(false) }
        function hide(): void { root.hide() }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() { restorePaper.restart() }
    }
    Timer {
        id: restorePaper
        running: true; interval: 1800
        onTriggered: paper.running = true
    }
    Process {
        id: paper
        command: ["/usr/bin/python3", "-B", Quickshell.shellDir + "/services/wallpaper.py", "restore"]
        stdout: StdioCollector { onStreamFinished: if (text.includes('"error"')) console.warn("Wallpaper restore failed:", text) }
    }

    function openCalendar(tasks) {
        hide()
        closeUpdates()
        Agenda.request("list")
        calendarWindow.openView(tasks)
    }
    CalendarWindow { id: calendarWindow }
    NotificationPopup {
        targetScreen: root.mainScreen
        originX: root.primaryBar?.originX("Notifications") ?? 0
        suppressed: Appearance.quiet || root.page === "Notifications"
    }

    Variants {
        id: bars
        model: Displays.islands
        PanelWindow {
            required property var modelData
            property alias barItem: bar
            screen: modelData
            anchors { top: true; left: true; right: true }
            implicitHeight: Metrics.attachedBarHeight
            exclusiveZone: Metrics.attachedBarHeight
            color: "transparent"
            focusable: false
            Bar {
                id: bar
                screen: modelData
                width: parent.width
                height: Metrics.attachedBarHeight
                onOpenPage: name => root.toggle(name, screen)
                onSettingsRequested: root.openSettings()
            }
        }
    }
    Connections {
        target: Displays
        function onConnected(connector) { promptTimer.restart() }
        function onChanged() {
            if (!Displays.outputs.some(m => m.name === Displays.suggested)) promptTimer.stop()
            if (!Displays.independent.includes(root.widgetScreen)) root.widgetScreen = root.focused
            if (!root.focused) root.hide()
        }
    }
    Timer { id: promptTimer; interval: 8500 }
    PanelWindow {
        screen: root.mainScreen
        visible: root.mainScreen !== null && promptTimer.running && !root.expanded
        focusable: false
        anchors { top: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        margins { top: Metrics.notificationToastTopOffset; right: 14 }
        implicitWidth: 342; implicitHeight: 58
        color: "transparent"
        Rectangle {
            anchors.fill: parent
            radius: 16; color: Colours.surface2; border.color: Colours.blue
            TokyoText { anchors.centerIn: parent; text: Displays.suggested + " connected · Present  Super+P"; font.pixelSize: 14 }
            TapHandler { onTapped: root.show("Displays", root.mainScreen) }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
        }
    }

    PanelWindow {
        id: panel
        screen: Displays.independent.includes(root.widgetScreen) ? root.widgetScreen : root.focused
        visible: root.focused !== null
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        Component.onCompleted: {
            if (!Quickshell.env("WAYLAND_DISPLAY")) {
                panel.focusable = Qt.binding(() => root.expanded)
                return
            }
            panel.WlrLayershell.layer = Qt.binding(() => launcher.active || launcher.reveal.visible || root.page === "Displays" ? WlrLayer.Overlay : WlrLayer.Top)
            panel.WlrLayershell.keyboardFocus = Qt.binding(() => launcher.active ? WlrKeyboardFocus.Exclusive
                : root.expanded ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None)
        }
        mask: Region { item: root.expanded ? backdrop : null }
        BackgroundEffect.blurRegion: Region { item: Appearance.blurActive ? cards.current?.reveal ?? null : null; radius: 22 }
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
            anchors.topMargin: root.currentBar ? Metrics.attachedBarHeight : 0
            enabled: root.expanded
            onClicked: root.hide()
        }
        Item {
            id: cards
            anchors.fill: parent
            readonly property var current: children.find(item => item.name === root.page) ?? null

            component Widget: Item {
                id: card
                required property string name
                required property string kanji
                property bool centered: false
                property bool alignRight: false
                readonly property bool active: root.page === name
                default property alias contents: content.data
                width: Math.min(implicitWidth, parent.width - 28)
                height: Math.min(implicitHeight, parent.height - Metrics.attachedBarHeight - 24)
                x: alignRight ? parent.width - width - 14 : (parent.width - width) / 2
                y: centered ? (parent.height - height) / 2 : Metrics.attachedBarHeight + 10
                property alias reveal: growth
                data: WidgetReveal {
                    id: growth
                    open: card.active
                    originX: card.centered ? card.width / 2 : (root.currentBar?.originX(card.name) ?? (card.x + card.width / 2)) - card.x
                    originY: card.centered ? card.height / 2 : -10
                    Rectangle {
                        anchors.fill: parent
                        radius: 22
                        color: Appearance.widgetColor
                        border.color: "#60565f89"
                        Rectangle {
                            anchors.fill: parent
                            anchors.topMargin: 6
                            anchors.bottomMargin: -6
                            z: -1
                            radius: 22
                            color: "#24060918"
                        }
                        MouseArea { anchors.fill: parent }
                        Row {
                            x: 22; y: 14; spacing: 10
                            TokyoText { text: card.kanji; font.pixelSize: 21; color: Colours.magenta; font.weight: Font.Bold }
                            TokyoText { anchors.verticalCenter: parent.verticalCenter; text: card.name; font.pixelSize: 12; color: "#969db5" }
                        }
                        CalendarButton { anchors.right: parent.right; anchors.rightMargin: 18; y: 14; text: "×"; onClicked: root.hide() }
                        Item { id: content; anchors.fill: parent; anchors.margins: 18; anchors.topMargin: 56 }
                    }
                }
            }
            Widget {
                id: launcher
                name: "Apps"; kanji: "起動"; centered: true
                implicitWidth: 610; implicitHeight: 488
                AppsTab { id: apps; anchors.fill: parent; onRequestClose: root.hide() }
            }
            Widget {
                name: "Today"; kanji: "今日"
                implicitWidth: 710; implicitHeight: 450
                TodayTab { id: today; anchors.fill: parent; onOpenCalendar: tasks => root.openCalendar(tasks) }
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
                name: "Displays"; kanji: "画面"; alignRight: true
                implicitWidth: 440; implicitHeight: (Displays.pending ? 162 : Displays.available.length > 1 ? 230 : 150) + (Displays.error ? 40 : 0)
                DisplayControls { anchors.fill: parent; onConfigure: root.openSettings(true) }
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