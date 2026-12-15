import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import qs.components
import qs.services
import qs.theme

ScrollView {
    id: root
    clip: true; contentWidth: availableWidth
    readonly property var account: Agenda.state.account
    property bool confirm: false
    onAccountChanged: if (account) { url.text = account.url; user.text = account.user }
    Component.onCompleted: Agenda.request("list")
    Connections {
        target: Agenda
        function onSaved() { if (Agenda.state.pending > Agenda.state.conflicts.length) retry.restart() }
    }
    Timer { id: retry; interval: 600; onTriggered: Agenda.request("sync") }
    component LabelLine: TokyoText {
        Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; wrapMode: Text.Wrap
        font.pixelSize: 13; textFormat: Text.PlainText
    }
    component Field: TextField {
        Layout.fillWidth: true; implicitHeight: 38; leftPadding: 12
        readOnly: !!root.account || Agenda.busy
        color: Colours.text; placeholderTextColor: "#a1aed3"; font.pixelSize: 14
        background: Rectangle { radius: 10; color: Colours.surface0; border.color: parent.activeFocus ? Colours.blue : "transparent" }
    }
    ColumnLayout {
        width: root.availableWidth - 12; spacing: 11
        LabelLine { text: "同期   CalDAV"; color: Colours.magenta; font.bold: true; font.pixelSize: 22 }
        LabelLine { text: "Use the direct HTTPS CalDAV URL from ownCloud or another provider. All accessible calendars and task lists are cached locally. Your app password goes to the desktop keyring." }
        Field { id: url; text: root.account?.url ?? ""; placeholderText: "https://cloud.example.org/remote.php/dav/"; Accessible.name: "CalDAV URL" }
        Field { id: user; text: root.account?.user ?? ""; placeholderText: "Username"; Accessible.name: "Username" }
        RowLayout {
            enabled: !Agenda.busy
            TokyoButton {
                text: root.account ? "Update password" : "Connect…"; highlighted: !root.account
                enabled: url.text.startsWith("https://") && !!user.text.trim()
                onClicked: Agenda.request("connect", {account: root.account || {url: url.text.trim(), user: user.text.trim()}})
            }
            TokyoButton { visible: !!root.account; text: "Sync now"; highlighted: true; onClicked: Agenda.request("sync") }
            TokyoButton {
                visible: !!root.account; text: root.confirm ? "Confirm removal" : "Disconnect"; flat: true
                onClicked: { if (root.confirm) Agenda.request("disconnect"); root.confirm = !root.confirm }
            }
        }
        LabelLine { visible: root.confirm; color: Colours.orange; text: "Remove cached account items and credentials from this device? Local items and server data stay intact." }
        LabelLine { visible: !!Agenda.error; color: Colours.red; text: Agenda.error }
        LabelLine {
            text: Agenda.busy ? "Working…" : root.account ? Agenda.state.status + "  ·  " + Agenda.state.pending + " pending" : "Not connected · local entries stay on this device."
            color: Colours.cyan
        }
        Repeater {
            model: Agenda.state.conflicts
            ColumnLayout {
                id: conflict
                required property var modelData
                LabelLine { text: "Conflict · " + conflict.modelData.source; color: Colours.orange }
                LabelLine { text: "Local: " + conflict.modelData.local + "\nServer: " + conflict.modelData.remote }
                RowLayout {
                    enabled: !Agenda.busy
                    TokyoButton { text: "Keep local"; onClicked: conflict.resolve(false) }
                    TokyoButton { text: "Use server"; onClicked: conflict.resolve(true) }
                }
                function resolve(server) { Agenda.request("resolve", {id: modelData.id, rev: modelData.rev, useServer: server}) }
            }
        }
        Repeater {
            model: Object.values(Agenda.state.lists)
            LabelLine {
                required property var modelData
                text: modelData.name + "   ·   " + modelData.kinds.map(k => k === "VEVENT" ? "Events" : "Reminders").join(" + ") + (modelData.edit ? "" : "   ·   Read only")
            }
        }
    }
}
