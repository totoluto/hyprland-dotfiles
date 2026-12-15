import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import qs.components
import qs.theme

ColumnLayout {
    id: root
    spacing: 12
    property var saved: ({names: []})
    property string mode: "default"
    property string selected: ""
    property string custom: ""
    property string message: ""
    property bool failed: false
    readonly property string helper: Quickshell.shellDir + "/services/terminal_logo.py"
    readonly property var matches: saved.names.filter(n => n.toLowerCase().includes(filter.text.trim().toLowerCase()))
    readonly property bool changed: mode !== saved.mode || (mode === "builtin" && selected !== saved.value) || (mode === "image" && custom !== saved.image)
    function request(action) {
        message = ""
        worker.exec(["/usr/bin/python3", "-B", helper, action, mode, mode === "image" ? custom : selected, saved.revision || ""])
    }
    Component.onCompleted: request("list")
    Process {
        id: worker
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    if (data.error) throw new Error(data.error)
                    root.saved = data
                    root.mode = data.mode
                    root.custom = data.image
                    filter.clear()
                    root.selected = data.mode === "builtin" ? data.value : data.names.includes("CachyOS") ? "CachyOS" : data.names[0] || ""
                    root.failed = false
                    if (worker.command[3] === "apply") root.message = "Saved · run fastfetch again to see the change."
                } catch (error) { root.failed = true; root.message = error.message }
            }
        }
    }
    Timer {
        id: render; interval: 120
        onTriggered: {
            if (art.running) { restart(); return }
            if (root.mode === "builtin" && root.selected)
                art.exec(["/usr/bin/python3", "-B", root.helper, "preview", root.selected])
        }
    }
    onSelectedChanged: { ascii.text = ""; render.restart() }
    onModeChanged: render.restart()
    Process {
        id: art
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text)
                    if (result.error) throw new Error(result.error)
                    if (result.name === root.selected) ascii.text = result.art
                } catch (error) { ascii.text = "Preview unavailable" }
            }
        }
    }
    FileDialog {
        id: picker; title: "Choose a Fastfetch logo"
        nameFilters: ["Images (*.png *.jpg *.jpeg *.webp *.PNG *.JPG *.JPEG *.WEBP)"]
        onAccepted: { root.custom = selectedFile.toString(); root.mode = "image" }
    }
    RowLayout {
        TokyoText { text: "端末"; font.pixelSize: 24; color: Colours.magenta; font.bold: true }
        TokyoText { text: "Terminal"; font.pixelSize: 17 }
        Item { Layout.fillWidth: true }
        TokyoButton { text: "Reload"; flat: true; enabled: !worker.running; onClicked: root.request("list") }
    }
    Rectangle {
        Layout.fillWidth: true; Layout.fillHeight: true; radius: 16; color: "#151824"; clip: true
        ColumnLayout {
            anchors.fill: parent; anchors.margins: 18; spacing: 12
            RowLayout {
                Repeater {
                    model: [Colours.red, Colours.yellow, Colours.green]
                    Rectangle { required property color modelData; width: 10; height: 10; radius: 5; color: modelData }
                }
                Item { Layout.fillWidth: true }
                TokyoText { text: "KITTY    /    FASTFETCH PREVIEW"; font.pixelSize: 11; color: Colours.text }
            }
            RowLayout {
                Layout.preferredWidth: Math.min(710, root.width - 36); Layout.alignment: Qt.AlignHCenter; Layout.fillHeight: true; spacing: 24
                Item {
                    visible: root.mode !== "off"; Layout.preferredWidth: Math.min(280, (root.width - 36) * 0.42); Layout.fillHeight: true
                    Image {
                        id: logo; anchors.fill: parent; fillMode: Image.PreserveAspectFit; asynchronous: true; sourceSize.width: 640
                        source: root.mode === "image" ? root.custom : root.mode === "default" ? root.saved.original || "" : ""
                    }
                    Text {
                        id: ascii; visible: root.mode === "builtin"; anchors.fill: parent; font.family: "monospace"
                        font.pixelSize: 18; minimumPixelSize: 3; fontSizeMode: Text.Fit; textFormat: Text.PlainText; color: Colours.cyan
                        verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignLeft
                    }
                    TokyoText { visible: logo.status === Image.Error || (root.mode === "image" && !root.custom); anchors.centerIn: parent; text: "Choose an image"; font.pixelSize: 13 }
                }
                ColumnLayout {
                    Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 7
                    TokyoText { text: "❯  fastfetch"; color: Colours.magenta; font.family: "monospace"; font.pixelSize: 15; font.bold: true }
                    Repeater {
                        model: (root.saved.info || "").split("\n")
                        RowLayout {
                            required property string modelData
                            TokyoText { text: modelData.split(": ")[0]; font.family: "monospace"; font.pixelSize: 12; color: Colours.blue }
                            TokyoText { text: modelData.split(": ").slice(1).join(": "); Layout.fillWidth: true; Layout.minimumWidth: 0; textFormat: Text.PlainText; elide: Text.ElideRight; horizontalAlignment: Text.AlignLeft; font.family: "monospace"; font.pixelSize: 12 }
                        }
                    }
                    Row {
                        Layout.topMargin: 6
                        Repeater {
                            model: [Colours.surface0, Colours.red, Colours.green, Colours.yellow, Colours.blue, Colours.magenta, Colours.cyan, Colours.text]
                            Rectangle { required property color modelData; width: 18; height: 12; color: modelData }
                        }
                    }
                }
            }
        }
    }
    RowLayout {
        enabled: !worker.running && !!root.saved.revision
        Repeater {
            model: ["default", "image", "builtin", "off"]
            TokyoButton {
                required property string modelData
                required property int index
                Layout.fillWidth: true; Layout.preferredWidth: 100; text: ["Yozora", "Image", "Built-in", "Off"][index]; highlighted: root.mode === modelData
                onClicked: {
                    if (modelData === "image" && !root.custom) picker.open()
                    else root.mode = modelData
                }
            }
        }
    }
    RowLayout {
        Layout.preferredHeight: 38; enabled: !worker.running
        TextField {
            id: filter; visible: root.mode === "builtin"; placeholderText: "Find a logo"; Accessible.name: placeholderText
            Layout.fillWidth: true; implicitHeight: 36; leftPadding: 12; color: Colours.text; placeholderTextColor: "#a1aed3"
            background: Rectangle { color: Colours.surface0; radius: 10; border.color: filter.activeFocus ? Colours.blue : "transparent" }
            onTextEdited: if (root.matches.length) root.selected = root.matches[0]
        }
        TokyoSelect {
            visible: root.mode === "builtin"; Layout.preferredWidth: 210; Accessible.name: "Built-in logo"
            model: root.matches; currentIndex: root.matches.indexOf(root.selected); onActivated: i => root.selected = root.matches[i]
            displayText: currentIndex < 0 ? "No matches" : root.selected
        }
        TokyoText {
            visible: root.mode !== "builtin"; Layout.fillWidth: true; font.pixelSize: 13; horizontalAlignment: Text.AlignLeft; wrapMode: Text.Wrap
            text: root.mode === "off" ? "Hide the logo and keep system information." : root.mode === "image" ? "A local PNG copy is saved on Apply." : "Bundled logo · Kitty graphics"
        }
        TokyoButton { visible: root.mode === "image"; text: "Choose image…"; onClicked: picker.open() }
    }
    TokyoText {
        Layout.fillWidth: true; text: root.message; textFormat: Text.PlainText; visible: !!text && (root.failed || !root.changed)
        color: root.failed ? Colours.orange : Colours.cyan; font.pixelSize: 13; wrapMode: Text.Wrap
    }
    RowLayout {
        enabled: !worker.running && !!root.saved.revision
        TokyoButton { text: "Restore default"; enabled: root.mode !== "default"; onClicked: root.mode = "default" }
        Item { Layout.fillWidth: true }
        TokyoButton {
            text: "Apply"; highlighted: true
            enabled: root.changed && (root.mode === "off" || (root.mode === "builtin" ? root.matches.includes(root.selected) : logo.status === Image.Ready))
            onClicked: root.request("apply")
        }
    }
}
