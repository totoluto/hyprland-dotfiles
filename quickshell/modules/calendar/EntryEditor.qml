import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import qs.components
import qs.services
import qs.theme

Popup {
    id: root
    anchors.centerIn: parent
    width: 456; padding: 22; modal: true; focus: true
    closePolicy: Popup.CloseOnEscape
    background: Rectangle { color: Colours.surface1; radius: 20; border.color: Colours.muted }
    property var original: null
    property bool event: true
    property string target: ""
    property bool deleting: false
    readonly property bool locked: !!original?.locked
    readonly property var destinations: ["", ...Object.keys(Agenda.state.lists).filter(k => {
        const list = Agenda.state.lists[k]
        return list.create && list.kinds.includes(event ? "VEVENT" : "VTODO")
    })]
    function edit(item, isEvent, time = "") {
        original = item
        event = isEvent
        deleting = false
        title.text = item?.title ?? ""
        day.text = item?.day ?? Agenda.day
        start.text = item?.time ?? time
        end.text = item?.end ?? ""
        notes.text = item?.notes ?? ""
        target = ""
        open()
        title.forceActiveFocus()
    }
    function submit() {
        if (!locked && title.text.trim() && !Agenda.busy)
            Agenda.request("save", {id: original?.id, rev: original?.rev, collection: target,
                entry: {event, title: title.text.trim(), day: day.text.trim(), time: start.text.trim(),
                    end: event ? end.text.trim() : "", notes: notes.text, done: !!original?.done}})
    }
    Connections { target: Agenda; function onSaved() { root.close() } }
    component Field: TextField {
        Layout.fillWidth: true; implicitHeight: 38; leftPadding: 12
        color: Colours.text; placeholderTextColor: "#a1aed3"; font.pixelSize: 14
        readOnly: root.locked
        background: Rectangle { radius: 10; color: Colours.surface2; border.color: parent.activeFocus ? Colours.blue : "transparent" }
    }
    contentItem: ColumnLayout {
        spacing: 10
        TokyoText { text: (root.original ? "" : "New ") + (root.event ? "Event" : "Reminder"); font.pixelSize: 21; font.bold: true; color: root.event ? Colours.blue : Colours.magenta }
        Field { id: title; placeholderText: "Title"; Accessible.name: "Title"; onAccepted: root.submit() }
        TokyoText { text: root.event ? "Date · leave times blank for all day" : "Due · leave blank for Inbox"; font.pixelSize: 13 }
        RowLayout {
            Field { id: day; placeholderText: "YYYY-MM-DD"; Accessible.name: "Date"; Layout.preferredWidth: 150 }
            Field { id: start; placeholderText: "HH:MM"; Accessible.name: "Start or due time"; Layout.preferredWidth: 95 }
            Field { id: end; visible: root.event; placeholderText: "End"; Accessible.name: "End time"; Layout.preferredWidth: 95 }
        }
        ScrollView {
            Layout.fillWidth: true; Layout.preferredHeight: 76; clip: true
            TextArea {
                id: notes
                readOnly: root.locked; wrapMode: Text.Wrap; padding: 12; textFormat: TextEdit.PlainText
                color: Colours.text; placeholderText: "Notes"; placeholderTextColor: "#a1aed3"; Accessible.name: "Notes"
                background: Rectangle { color: Colours.surface2; radius: 10 }
            }
        }
        TokyoSelect {
            id: destination; visible: !root.original; Layout.fillWidth: true
            Accessible.name: root.event ? "Calendar" : "Task list"
            currentIndex: root.destinations.indexOf(root.target)
            onActivated: i => root.target = root.destinations[i]
            model: root.destinations.map(k => k ? Agenda.state.lists[k].name : "On this device")
        }
        TokyoText {
            visible: !!root.original; Layout.fillWidth: true; font.pixelSize: 13; textFormat: Text.PlainText; wrapMode: Text.Wrap
            text: (root.original?.source ?? "") + (root.locked ? " · Read-only: check access, conflicts or edit this series in the original app." : "")
        }
        TokyoText { visible: !!Agenda.error; text: Agenda.error; font.pixelSize: 13; color: Colours.red; Layout.fillWidth: true; wrapMode: Text.Wrap }
        RowLayout {
            TokyoButton {
                visible: !!root.original?.canDelete && !root.locked; enabled: !Agenda.busy
                text: root.deleting ? "Confirm delete" : "Delete"
                onClicked: {
                    if (root.deleting) Agenda.request("delete", {id: root.original.id, rev: root.original.rev})
                    else root.deleting = true
                }
            }
            Item { Layout.fillWidth: true }
            TokyoButton { text: root.locked ? "Close" : "Cancel"; flat: true; onClicked: root.close() }
            TokyoButton { visible: !root.locked; text: "Save"; highlighted: true; enabled: !!title.text.trim() && !Agenda.busy; onClicked: root.submit() }
        }
    }
}
