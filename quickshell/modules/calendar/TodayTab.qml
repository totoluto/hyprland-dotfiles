import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import qs.theme

RowLayout {
    id: root
    signal openReminders()
    function reset() { calendar.resetToToday() }
    spacing: 16
    CalendarCard {
        id: calendar
        Layout.fillHeight: true
        Layout.preferredWidth: 370
        onSelectedChanged: Agenda.selected = selected
    }
    ColumnLayout {
        Layout.fillHeight: true
        Layout.fillWidth: true
        spacing: 12
        TokyoText { text: Qt.formatDate(calendar.selected, "dddd, d MMMM"); font.pixelSize: 18; font.weight: Font.DemiBold }
        TokyoText { text: "予定   /   Agenda"; color: Colours.cyan; font.pixelSize: 14 }
        ListView {
            Layout.fillHeight: true
            Layout.fillWidth: true
            clip: true
            spacing: 8
            model: Agenda.daily
            delegate: TokyoText {
                required property var modelData
                width: ListView.view.width
                text: (modelData.event ? "●  " : "○  ") + modelData.title
                textFormat: Text.PlainText
                color: modelData.event ? Colours.blue : Colours.text
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: 14
                wrapMode: Text.Wrap
            }
            TokyoText {
                visible: !parent.count
                text: "Nothing scheduled"
                color: "#a1aed3"
                font.pixelSize: 14
            }
        }
        CalendarButton { text: "Reminders & events   →"; onClicked: root.openReminders() }
    }
}
