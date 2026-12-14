import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.components
import qs.services
import qs.theme

ColumnLayout {
    id: root
    signal back()
    function focusInput() { input.forceActiveFocus() }
    function submit() {
        if (Agenda.ready && input.text.trim()) {
            Agenda.add(input.text, event.checked)
            input.clear()
        }
    }
    spacing: 10
    RowLayout {
        CalendarButton { text: "‹  " + Qt.formatDate(Agenda.selected, "ddd, d MMM"); onClicked: root.back() }
        Item { Layout.fillWidth: true }
        TokyoText { text: "All-day event"; font.pixelSize: 13 }
        TokyoSwitch { id: event; onToggled: value => checked = value }
    }
    RowLayout {
        TextField {
            id: input
            Layout.fillWidth: true
            leftPadding: 12
            Layout.preferredHeight: 38
            placeholderText: event.checked ? "Add a local event" : "Add a local reminder"
            placeholderTextColor: "#a1aed3"
            color: Colours.text
            background: Rectangle { radius: 10; color: Colours.surface0 }
            onAccepted: root.submit()
        }
        CalendarButton { text: "Add"; enabled: Agenda.ready && input.text.trim().length > 0; onClicked: root.submit() }
    }
    ListView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        model: Agenda.items
        delegate: RowLayout {
            required property var modelData
            required property int index
            width: ListView.view.width
            height: 45
            CalendarButton { text: modelData.done ? "✓" : modelData.event ? "●" : "○"; onClicked: Agenda.toggle(index) }
            TokyoText {
                Layout.fillWidth: true
                text: modelData.title
                textFormat: Text.PlainText
                font.pixelSize: 14
                font.strikeout: modelData.done
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignLeft
            }
            TokyoText { text: modelData.day; font.pixelSize: 12; color: Colours.cyan }
        }
    }
    TokyoText { text: Agenda.ready ? "Stored on this device" : "Local calendar unavailable"; font.pixelSize: 12; color: Colours.magenta }
}
