import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.components
import qs.theme
import qs.modules.bar

Window {
    id: root
    title: "Yozora Settings"
    color: Colours.surface2
    width: 880; height: 610
    minimumWidth: 740; minimumHeight: 560
    property int section: 0
    readonly property var categories: ["Appearance", "Clock & media", "Notifications", "Displays", "CalDAV", "Wallpaper", "Shortcuts", "Terminal", "Autostart"]
    readonly property var headings: ["外観", "時計と音楽", "通知", "画面", "同期", "壁紙", "操作", "端末", "自動起動"]
    readonly property bool autostartPage: query ? query.length > 2 && "autostart auto start startup login apps applications scripts commands workspace".includes(query) : section === 8
    readonly property bool terminalPage: query ? query.length > 2 && "terminal kitty fastfetch logo ascii".includes(query) : section === 7
    readonly property bool wallpaperPage: query ? query.length > 2 && "wallpaper background gallery".includes(query) : section === 5
    readonly property bool keysPage: query ? query.length > 2 && "shortcuts keyboard keybinds hotkeys".includes(query) : section === 6
    readonly property bool caldavPage: query ? query.length > 2 && "caldav owncloud accounts sync calendar tasks reminders".includes(query) : section === 4
    readonly property bool displayPage: query ? "displays screens monitor duplicate extend resolution refresh rotation scale projector".includes(query) : section === 3
    IpcHandler {
        target: "settings"
        function displays(): void { search.clear(); root.section = 3; root.show(); root.raise(); root.requestActivate() }
    }
    readonly property var options: [
        {group: 0, key: "transparency", title: "Widget transparency", note: "0% is solid. Text stays opaque.", slider: true},
        {group: 0, key: "widgetBlur", title: "Widget blur", note: "Blur behind translucent widgets and the launcher."},
        {group: 0, key: "reducedMotion", title: "Reduce motion", note: "Skip widget and workspace transitions."},
        {group: 0, key: "opaque", title: "Opaque widgets", note: "Use solid surfaces instead of background blur."},
        {group: 1, key: "seconds", title: "Show seconds", note: "Include seconds in the center clock."},
        {group: 1, key: "twelveHour", title: "12-hour clock", note: "Use AM and PM instead of 24-hour time."},
        {group: 1, key: "nowPlaying", title: "Now playing", note: "Show the active track beside the clock."},
        {group: 2, key: "quiet", title: "Do not disturb", note: "Silence popups without clearing notification history."}
    ]
    readonly property string query: search.text.trim().toLowerCase()
    readonly property var results: options.filter(o => query
        ? (o.title + " " + o.note + " " + categories[o.group]).toLowerCase().includes(query)
        : o.group === section)
    Shortcut { sequence: "Ctrl+F"; onActivated: search.forceActiveFocus() }
    Shortcut { sequence: "Escape"; onActivated: search.text ? search.clear() : root.close() }

    RowLayout {
        anchors.fill: parent
        spacing: 0
        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 225
            color: Colours.surface1
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 10
                TokyoText { text: "夜空  Yozora"; font.pixelSize: 22; color: Colours.magenta; font.weight: Font.Bold }
                TextField {
                    id: search
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    Layout.topMargin: 14
                    Layout.bottomMargin: 12
                    leftPadding: 12
                    color: Colours.text
                    placeholderTextColor: "#acb8db"
                    placeholderText: "Search settings"
                    background: Rectangle { radius: 12; color: Colours.surface0; border.color: search.activeFocus ? Colours.blue : "transparent" }
                }
                Repeater {
                    model: root.categories
                    Button {
                        id: nav
                        required property int index
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(44, (root.height - 248) / root.categories.length)
                        text: modelData
                        leftPadding: 12
                        onClicked: { search.clear(); root.section = index }
                        contentItem: TokyoText {
                            text: nav.text
                            color: root.section === nav.index ? Colours.cyan : Colours.text
                            horizontalAlignment: Text.AlignLeft
                            font.pixelSize: 14
                        }
                        background: Rectangle {
                            radius: 12
                            border.color: nav.visualFocus ? Colours.blue : "transparent"
                            color: !root.query && root.section === nav.index ? Colours.surface0 : nav.hovered ? Colours.base : "transparent"
                        }
                    }
                }
                Item { Layout.fillHeight: true }
                TokyoText { text: "東京   /   Tokyo Night"; color: Colours.blue; font.pixelSize: 13 }
            }
        }
        Loader {
            id: extraPage
            active: root.autostartPage || root.displayPage || root.caldavPage || root.wallpaperPage || root.keysPage || root.terminalPage
            visible: active
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 22
            sourceComponent: root.autostartPage ? autostart : root.terminalPage ? terminal : root.wallpaperPage ? wallpaper : root.keysPage ? keys : root.caldavPage ? dav : displays
            Component { id: autostart; AutostartPage {} }
            Component { id: terminal; TerminalPage {} }
            Component { id: wallpaper; WallpaperPage {} }
            Component { id: keys; ShortcutsPage {} }
            Component { id: dav; CalDavPage {} }
            Component { id: displays; DisplaysPage {} }
        }
        ColumnLayout {
            visible: !extraPage.active
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 30
            spacing: 14
            TokyoText { text: root.query ? "検索" : root.headings[root.section]; font.pixelSize: 26; font.weight: Font.Bold; color: Colours.magenta }
            TokyoText { text: root.query ? "Search results" : root.categories[root.section]; font.pixelSize: 17 }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 144
                visible: !root.query
                color: Colours.surface1
                Image {
                    anchors.fill: parent
                    source: "file://" + Quickshell.shellDir + "/../hypr/images/wallpaper.png"
                    sourceSize.width: 1100
                    fillMode: Image.PreserveAspectCrop
                    clip: true
                }
                TopIsland {
                    anchors.horizontalCenter: parent.horizontalCenter
                    Clock {}
                }
                Rectangle {
                    width: 218; height: 67; radius: 16
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 24
                    color: Appearance.widgetColor
                    Column {
                        anchors.centerIn: parent
                        spacing: 3
                        TokyoText { text: "夜空   /   Yozora"; color: Colours.magenta; font.pixelSize: 15 }
                        TokyoText { text: Appearance.quiet ? "Do not disturb" : "Notifications on"; font.pixelSize: 13 }
                    }
                    Behavior on color { ColorAnimation { duration: Animations.normal } }
                }
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8
                clip: true
                model: root.results
                TokyoText { visible: !parent.count; text: "No matching settings"; font.pixelSize: 14 }
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isSlider: modelData.slider === true
                    width: ListView.view.width
                    height: 64
                    radius: 14
                    color: Colours.base
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 15
                        ColumnLayout {
                            Layout.fillWidth: true
                            TokyoText { text: modelData.title; font.pixelSize: 15; font.weight: Font.DemiBold }
                            TokyoText { text: modelData.note; color: "#a9b5d7"; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignLeft }
                        }
                        Slider {
                            id: slider
                            visible: isSlider
                            Layout.preferredWidth: 148
                            Accessible.name: modelData.title
                            to: 100
                            stepSize: 1
                            snapMode: Slider.SnapAlways
                            value: Appearance.opaque ? 0 : Appearance.transparency
                            onMoved: {
                                Appearance.transparency = value
                                Appearance.opaque = false
                            }
                            palette.highlight: Colours.blue
                        }
                        TokyoText {
                            visible: isSlider
                            Layout.preferredWidth: 42
                            font.pixelSize: 13
                            color: Colours.cyan
                            text: Math.round(slider.value) + "%"
                        }
                        TokyoSwitch {
                            visible: !isSlider
                            activeFocusOnTab: true
                            Accessible.role: Accessible.CheckBox
                            Accessible.name: modelData.title
                            Accessible.checked: checked
                            Accessible.onPressAction: toggled(!checked)
                            Keys.onSpacePressed: toggled(!checked)
                            border.color: activeFocus ? Colours.cyan : Colours.muted
                            checked: !isSlider && Appearance[modelData.key]
                            onToggled: value => Appearance[modelData.key] = value
                        }
                    }
                }
            }
            TokyoText { visible: Appearance.failed; text: "Could not save settings"; color: Colours.red; font.pixelSize: 14 }
        }
    }
}