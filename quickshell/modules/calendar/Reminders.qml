import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import qs.theme

RowLayout {
    id: root
    signal edit(var item)
    property int filter: 0
    readonly property var tasks: Agenda.items.filter(e => !e.event)
    readonly property var groups: ["All", "Today", "Scheduled", "Inbox", "Completed"]
    readonly property var sources: ["", ...Object.keys(Agenda.state.lists).filter(k => Agenda.state.lists[k].kinds.includes("VTODO"))]
    function shown(e, index) {
        if (index === 4) return e.done
        if (e.done) return false
        switch (index) {
        case 0: return true
        case 1: return e.day && e.day <= Agenda.today
        case 2: return !!e.day
        case 3: return !e.day
        default: return sources[index - groups.length] === e.collection
        }
    }
    spacing: 22
    Rectangle {
        Layout.preferredWidth: 205; Layout.fillHeight: true; radius: 18; color: Colours.surface1
        ListView {
            id: lists
            anchors.fill: parent; anchors.margins: 12; spacing: 5; clip: true
            model: root.groups.concat(root.sources.map(k => k ? Agenda.state.lists[k].name : "On this device"))
            delegate: TokyoButton {
                required property int index
                required property string modelData
                width: lists.width; height: 40; highlighted: index === root.filter
                flat: !highlighted; text: modelData + "    " + root.tasks.filter(e => root.shown(e,index)).length
                contentItem: TokyoText { text: parent.text; textFormat: Text.PlainText; horizontalAlignment: Text.AlignLeft; color: parent.highlighted ? Colours.surface2 : Colours.text; elide: Text.ElideRight; font.pixelSize: 14 }
                onClicked: root.filter = index
            }
        }
    }
    ColumnLayout {
        Layout.fillWidth: true; Layout.fillHeight: true
        TokyoText { text: lists.model[root.filter] || "All"; textFormat: Text.PlainText; font.pixelSize: 26; font.bold: true; color: Colours.blue; Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; elide: Text.ElideRight }
        ListView {
            id: tasks
            Layout.fillWidth: true; Layout.fillHeight: true; clip: true
            model: root.tasks.filter(e => root.shown(e, root.filter))
            TokyoText { anchors.centerIn: parent; visible: !tasks.count; text: "No reminders"; color: "#a1aed3" }
            delegate: RowLayout {
                id: row
                required property var modelData
                width: tasks.width; height: 67
                TokyoButton {
                    flat: true; text: row.modelData.done ? "✓" : "◯"
                    Accessible.name: (row.modelData.done ? "Reopen " : "Complete ") + row.modelData.title
                    enabled: !Agenda.busy && !row.modelData.locked
                    onClicked: Agenda.toggle(row.modelData)
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    TokyoText {
                        Layout.fillWidth: true; text: row.modelData.title; textFormat: Text.PlainText
                        horizontalAlignment: Text.AlignLeft; font.strikeout: row.modelData.done; elide: Text.ElideRight
                    }
                    TokyoText {
                        Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; font.pixelSize: 12; elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: [row.modelData.day, row.modelData.time, row.modelData.source, row.modelData.pending ? "Pending" : ""].filter(Boolean).join("  ·  ")
                        color: row.modelData.day && row.modelData.day < Agenda.today && !row.modelData.done ? Colours.orange : "#a1aed3"
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: Colours.surface0 }
                    TapHandler { onTapped: root.edit(row.modelData) }
                }
                TokyoButton { flat: true; text: row.modelData.locked ? "View" : "Edit"; onClicked: root.edit(row.modelData) }
            }
        }
    }
}
