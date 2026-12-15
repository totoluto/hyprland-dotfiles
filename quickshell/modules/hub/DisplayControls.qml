import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.components
import qs.services
import qs.theme

ColumnLayout {
    id: root
    palette.button: Colours.surface0
    palette.buttonText: Colours.text
    palette.window: Colours.surface1
    palette.windowText: Colours.text
    palette.base: Colours.surface2
    palette.text: Colours.text
    palette.highlight: Colours.blue
    palette.highlightedText: Colours.surface2
    spacing: 10
    readonly property var screens: Displays.available
    readonly property bool confirming: !!Displays.pending
    readonly property string source: screens[from.currentIndex]?.name ?? ""
    readonly property var targets: screens.filter(m => m.name !== source)
    readonly property string target: targets[to.currentIndex]?.name ?? ""
    property bool settings: false
    signal configure()

    function reset() {
        const laptop = screens.find(m => m.internal)
        const selected = laptop || screens.find(m => m.name === Displays.state.primary && m.name !== Displays.suggested)
                         || screens.find(m => m.name !== Displays.suggested && !m.mirror && !m.disabled) || screens[0]
        from.currentIndex = Math.max(0, screens.indexOf(selected))
        to.currentIndex = Math.max(0, targets.findIndex(m => m.name === Displays.suggested))
    }
    onVisibleChanged: if (visible) reset()
    Component.onCompleted: reset()
    Connections { target: Displays; function onChanged() { root.reset() } }

    TokyoText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        wrapMode: Text.Wrap
        font.pixelSize: 13
        color: root.confirming ? Colours.yellow : Colours.text
        text: root.confirming ? "Keep these display settings?  " + Displays.state.remaining + " s"
            : !root.targets.length ? (Displays.state.closed ? "Laptop closed · external display only" : "Connect another screen to present.")
            : root.targets[to.currentIndex]?.mirror === root.source ? "Duplicating " + root.source + " on " + root.target
            : "Duplicate shares everything on the source screen."
    }
    RowLayout {
        visible: !root.confirming && root.targets.length > 0
        Layout.fillWidth: true
        TokyoSelect {
            id: from
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Accessible.name: "Source display"
            model: root.screens
            textRole: "name"
            onActivated: to.currentIndex = 0
        }
        TokyoText { text: "→"; color: Colours.cyan }
        TokyoSelect {
            id: to
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Accessible.name: "Destination display"
            model: root.targets
            textRole: "name"
        }
    }
    RowLayout {
        visible: !root.confirming && root.targets.length > 0
        enabled: !Displays.busy && !!root.target && !!root.source
        TokyoButton { text: "Duplicate"; highlighted: true; Layout.fillWidth: true; onClicked: Displays.project("duplicate", root.source, root.target) }
        TokyoButton { text: "Extend"; Layout.fillWidth: true; onClicked: Displays.project("extend", root.source, root.target) }
        TokyoButton { text: root.target + " only"; Layout.fillWidth: true; onClicked: Displays.project("only", root.source, root.target) }
    }
    RowLayout {
        visible: root.confirming
        enabled: !Displays.busy
        TokyoButton { text: "Revert"; Layout.fillWidth: true; onClicked: Displays.request("revert") }
        TokyoButton { text: "Keep changes"; highlighted: true; Layout.fillWidth: true; onClicked: Displays.request("keep") }
    }
    TokyoButton {
        visible: !root.settings && !root.confirming
        text: "Display settings…"
        flat: true
        onClicked: root.configure()
    }
    TokyoText {
        visible: !!Displays.error
        text: Displays.error
        Layout.fillWidth: true
        font.pixelSize: 12
        color: Colours.red
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }
    Item { Layout.fillHeight: true; visible: !root.settings }
}