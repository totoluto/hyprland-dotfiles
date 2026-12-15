import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components

ColumnLayout {
    id: root
    property var rows: []
    property string recording: ""
    property var modifiers: []
    readonly property var modifierNames: ["SUPER", "CTRL", "ALT", "SHIFT"]
    property string message: ""
    spacing: 10
    function request(...args) {
        message = ""
        recording = ""
        worker.exec(["/usr/bin/python3", "-B", Quickshell.shellDir + "/services/shortcuts.py", ...args])
    }
    Component.onCompleted: request()
    Process {
        id: worker
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text)
                    if (result.error) root.message = result.error
                    else root.rows = result.rows
                } catch (error) { root.message = "Cannot load shortcuts." }
            }
        }
    }
    RowLayout {
        TokyoText { text: "操作"; font.pixelSize: 24; color: Colours.magenta; font.bold: true }
        TokyoText { text: "Keyboard shortcuts"; font.pixelSize: 16 }
        Item { Layout.fillWidth: true }
        TokyoButton { text: "Refresh"; flat: true; enabled: !worker.running; onClicked: root.request() }
    }
    TokyoText {
        Layout.fillWidth: true; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignLeft; font.pixelSize: 13
        color: root.message ? Colours.orange : Colours.cyan
        text: root.message || (root.recording ? "Choose modifiers, then press the final key · Esc cancels" : root.rows.length ? "Select a shortcut to record a replacement. Changes reload Hyprland." : "No managed shortcuts. Personal Lua bindings remain unchanged.")
    }
    RowLayout {
        visible: !!root.recording
        Repeater {
            model: root.modifierNames
            TokyoButton {
                required property string modelData
                text: modelData; highlighted: root.modifiers.includes(text)
                focusPolicy: Qt.NoFocus
                onClicked: root.modifiers = highlighted ? root.modifiers.filter(m => m !== text) : [...root.modifiers, text]
            }
        }
        TokyoButton { text: "Cancel"; flat: true; onClicked: root.recording = "" }
    }
    TextField {
        id: filter
        Layout.fillWidth: true; implicitHeight: 38; leftPadding: 12; placeholderText: "Search actions or keys"
        Accessible.name: placeholderText; color: Colours.text; placeholderTextColor: "#a1aed3"
        background: Rectangle { radius: 10; color: Colours.surface0; border.color: filter.activeFocus ? Colours.blue : "transparent" }
    }
    ListView {
        id: list
        Layout.fillHeight: true; Layout.fillWidth: true; spacing: 5; clip: true
        model: root.rows.filter(r => (r.name + " " + r.chord).toLowerCase().includes(filter.text.toLowerCase()))
        delegate: Rectangle {
            id: row
            required property var modelData
            width: list.width; height: 49; color: Colours.surface1; radius: 12
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 6
                TokyoText { text: row.modelData.name; Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; font.pixelSize: 14 }
                TokyoButton {
                    id: record
                    readonly property bool listening: root.recording === row.modelData.name
                    enabled: !worker.running; highlighted: listening
                    text: listening ? "Press keys…" : row.modelData.chord
                    Accessible.name: "Change " + row.modelData.name + ": " + text
                    onClicked: {
                        root.message = ""
                        root.modifiers = row.modelData.chord.split(" + ").slice(0, -1)
                        root.recording = row.modelData.name
                        forceActiveFocus()
                    }
                    contentItem: Row {
                        spacing: 5
                        Repeater {
                            model: record.listening ? ["Press key…"] : row.modelData.chord.split(" + ")
                            Rectangle {
                                required property string modelData
                                height: 24; width: cap.implicitWidth + 14; radius: 6
                                color: record.listening ? Colours.blue : Colours.surface0
                                TokyoText { id: cap; anchors.centerIn: parent; text: parent.modelData; color: record.listening ? Colours.surface2 : Colours.text; font.pixelSize: 12 }
                            }
                        }
                    }
                    flat: true; horizontalPadding: 5
                    onActiveFocusChanged: if (!activeFocus && listening) root.recording = ""
                    Keys.onShortcutOverride: event => { if (listening) event.accepted = true }
                    Keys.onPressed: event => {
                        if (!listening) return
                        event.accepted = true
                        const key = event.key
                        if (key === Qt.Key_Escape) { root.recording = ""; return }
                        if (event.isAutoRepeat || [Qt.Key_Control, Qt.Key_Shift, Qt.Key_Meta, Qt.Key_Alt].includes(key)) return
                        const parts = []
                        for (const pair of [[Qt.MetaModifier,"SUPER"],[Qt.ControlModifier,"CTRL"],[Qt.AltModifier,"ALT"],[Qt.ShiftModifier,"SHIFT"]])
                            if (event.modifiers & pair[0]) parts.push(pair[1])
                        if (!parts.length) parts.push(...root.modifierNames.filter(m => root.modifiers.includes(m)))
                        parts.push(key === Qt.Key_Return ? "Return" : key === Qt.Key_Space ? "space" : key === Qt.Key_Tab ? "Tab" : key >= Qt.Key_F1 && key <= Qt.Key_F12 ? "F" + (key - Qt.Key_F1 + 1) : key < 128 ? String.fromCharCode(key) : "?")
                        root.request(row.modelData.name, parts.join(" + "))
                    }
                }
                TokyoButton {
                    text: "Reset"; flat: true; enabled: !worker.running && row.modelData.chord !== row.modelData.default
                    Accessible.name: "Reset " + row.modelData.name; onClicked: root.request(row.modelData.name, "")
                }
            }
        }
    }
}