import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.components
import qs.theme

ColumnLayout {
    id: root
    spacing: 10
    property var rows: []
    property int editing: -1
    property string error: ""
    readonly property var apps: Array.from(DesktopEntries.applications.values).sort((a, b) => a.name.localeCompare(b.name))
    readonly property bool command: kind.currentIndex === 1
    enabled: !worker.running

    function edit(index) {
        editing = index
        const row = rows[index]
        kind.currentIndex = row?.kind === "command" ? 1 : 0
        app.currentIndex = row ? apps.findIndex(a => a.id === row.target) : -1
        program.text = command ? row.target : ""
        workspace.currentIndex = row?.workspace ?? 0
        classes.text = row?.classes || (app.currentIndex >= 0 ? apps[app.currentIndex].startupClass || row.target : "")
    }
    function save(index, remove) {
        const next = rows.slice()
        if (remove) next.splice(index, 1)
        else next[index] = {
            kind: command ? "command" : "app",
            target: command ? program.text.trim() : apps[app.currentIndex].id,
            workspace: workspace.currentIndex,
            classes: workspace.currentIndex ? classes.text.split(",").map(c => c.trim()).join(",") : ""
        }
        worker.payload = JSON.stringify({rows: next, previous: rows})
        worker.running = true
    }
    Process {
        id: worker
        property string payload: "{}"
        command: ["/usr/bin/python3", "-B", Quickshell.shellDir + "/services/autostart.py"]
        running: true
        stdinEnabled: true
        onStarted: write(payload + "\n")
        stdout: StdioCollector {
            onStreamFinished: {
                let result
                try { result = JSON.parse(text) } catch (e) { root.error = "Could not read Autostart."; return }
                root.error = result.error || ""
                if (!root.error) {
                    root.rows = result.rows
                    root.edit(-1)
                }
            }
        }
        onExited: code => { if (code !== 0) root.error = "Autostart helper unavailable." }
    }
    FileDialog {
        id: picker
        title: "Choose an executable script"
        onAccepted: {
            const url = selectedFile.toString()
            if (!url.startsWith("file:///")) { root.error = "Choose a local file."; return }
            program.text = '"' + decodeURIComponent(url.slice(7)).replace(/["\\]/g, "\\$&") + '"'
        }
    }
    component Input: TextField {
        id: field
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 36
        leftPadding: 12
        color: Colours.text
        placeholderTextColor: "#a1aed3"
        background: Rectangle { radius: 11; color: Colours.surface1; border.color: field.activeFocus ? Colours.cyan : Colours.muted }
    }
    RowLayout {
        TokyoText { text: "自動起動"; font.pixelSize: 24; color: Colours.magenta; font.bold: true }
        TokyoText { text: "Autostart"; font.pixelSize: 16 }
    }
    TokyoText {
        Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; wrapMode: Text.Wrap
        font.pixelSize: 13; color: root.error ? Colours.orange : Colours.cyan; textFormat: Text.PlainText
        text: root.error || "Starts once at login. Changes take effect next session."
    }
    RowLayout {
        TokyoSelect {
            id: kind
            model: ["Application", "Script / command"]
            Layout.preferredWidth: 158
            Accessible.name: "Entry type"
            onActivated: { classes.clear(); app.currentIndex = -1 }
        }
        TokyoSelect {
            id: app
            visible: !root.command
            Layout.fillWidth: true; Layout.preferredWidth: 1
            model: root.apps
            textRole: "name"
            currentIndex: -1
            displayText: currentIndex < 0 ? "Choose an application" : currentText
            Accessible.name: "Application"
            onActivated: i => classes.text = root.apps[i].startupClass || root.apps[i].id
        }
        Input { id: program; visible: root.command; placeholderText: "Executable and arguments"; Accessible.name: placeholderText }
        TokyoButton { visible: root.command; text: "Browse…"; onClicked: picker.open() }
    }
    RowLayout {
        TokyoText { text: "Workspace"; font.pixelSize: 13 }
        TokyoSelect {
            id: workspace
            Accessible.name: "Workspace"
            model: ["Default", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10"]
            Layout.preferredWidth: 114
        }
        Input {
            id: classes
            visible: workspace.currentIndex > 0
            Accessible.name: "Window classes"
            placeholderText: "Window classes, separated by commas"
        }
        Item { visible: !classes.visible; Layout.fillWidth: true }
    }
    TokyoText {
        Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; wrapMode: Text.Wrap
        font.pixelSize: 12; color: "#a9b5d7"
        text: classes.visible ? "Match every new window by class, including splash screens. Separate classes with commas. You can still move windows."
            : root.command ? "Use a trusted executable. Quote paths containing spaces. No shell expansion."
            : "Default leaves window placement to Hyprland."
    }
    RowLayout {
        Item { Layout.fillWidth: true }
        TokyoButton { visible: root.editing >= 0; flat: true; text: "Cancel"; onClicked: { root.error = ""; root.edit(-1) } }
        TokyoButton {
            text: root.editing < 0 ? "Add to autostart" : "Save changes"
            highlighted: true
            enabled: (root.command ? !!program.text.trim() : app.currentIndex >= 0) && (!classes.visible || !!classes.text.trim())
            onClicked: root.save(root.editing < 0 ? root.rows.length : root.editing, false)
        }
    }
    ListView {
        id: list
        Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 6
        model: root.rows
        TokyoText { visible: !list.count; anchors.centerIn: parent; text: "No startup entries"; color: Colours.muted; font.pixelSize: 14 }
        delegate: Rectangle {
            id: row
            required property int index
            required property var modelData
            width: list.width; height: 64; radius: 12; color: Colours.surface1
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 6
                ColumnLayout {
                    Layout.fillWidth: true; Layout.preferredWidth: 1
                    TokyoText {
                        Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; font.pixelSize: 14
                        textFormat: Text.PlainText; elide: Text.ElideMiddle
                        text: row.modelData.kind === "app" ? root.apps.find(a => a.id === row.modelData.target)?.name || row.modelData.target : row.modelData.target
                    }
                    TokyoText {
                        Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; font.pixelSize: 12; color: Colours.cyan; elide: Text.ElideRight
                        text: row.modelData.workspace ? "Workspace " + row.modelData.workspace + "  ·  " + row.modelData.classes : "Default placement"
                    }
                }
                TokyoButton { text: "Edit"; onClicked: root.edit(row.index) }
                TokyoButton { text: "Remove"; flat: true; onClicked: root.save(row.index, true) }
            }
        }
    }
}
