import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.components
import qs.services
import qs.theme

Window {
    id: root
    title: "Yozora · Calendar & Reminders"
    color: Colours.surface2
    width: 1080; height: 720
    minimumWidth: 780; minimumHeight: 540
    property int view: 0
    readonly property date selected: Agenda.selected
    readonly property date first: new Date(selected.getFullYear(), selected.getMonth(), 1, 12)
    readonly property date start: view === 2 ? selected : monday(view === 0 ? first : selected)
    function monday(day) { return Agenda.offset(day, -(day.getDay() + 6) % 7) }
    function move(delta) {
        if (view !== 0) Agenda.selected = Agenda.offset(selected, delta * (view === 1 ? 7 : 1))
        else {
            const last = new Date(first.getFullYear(), first.getMonth() + delta + 1, 0)
            Agenda.selected = new Date(last.getFullYear(), last.getMonth(), Math.min(last.getDate(), selected.getDate()), 12)
        }
    }
    function openView(tasks) {
        if (tasks) view = 3
        else if (view === 3) view = 0
        show(); raise(); requestActivate()
    }
    onClosing: editor.close()
    Shortcut { sequence: "Ctrl+N"; enabled: !editor.visible; onActivated: editor.edit(null, root.view !== 3) }
    Shortcut { sequence: "Ctrl+T"; enabled: !editor.visible; onActivated: Agenda.selected = new Date() }
    Shortcut { sequence: "Escape"; enabled: !editor.visible; onActivated: root.close() }
    EntryEditor { id: editor; parent: root.contentItem }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 14
        RowLayout {
            spacing: 10
            TokyoText { text: root.view === 3 ? "予定" : "暦"; color: Colours.magenta; font.pixelSize: 25; font.bold: true }
            TokyoText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: 20; font.weight: Font.DemiBold
                text: root.view === 3 ? "Reminders" : Qt.formatDate(root.selected, root.view === 2 ? "ddd, d MMM yyyy" : "MMMM yyyy")
            }
            RowLayout {
                spacing: 2
                Repeater {
                    model: ["Month", "Week", "Day", "Reminders"]
                    TokyoButton {
                        required property int index
                        required property string modelData
                        text: modelData; highlighted: root.view === index
                        flat: !highlighted
                        onClicked: root.view = index
                    }
                }
            }
            TokyoButton { text: root.view === 3 ? "+ Reminder" : "+ Event"; enabled: Agenda.ready; onClicked: editor.edit(null, root.view !== 3) }
        }
        TokyoText { visible: !Agenda.ready; text: "Local agenda unavailable. Changes cannot be saved."; color: Colours.red }
        RowLayout {
            visible: root.view !== 3
            TokyoButton { text: "‹"; Accessible.name: "Previous period"; onClicked: root.move(-1) }
            TokyoButton { text: "Today"; onClicked: Agenda.selected = new Date() }
            TokyoButton { text: "›"; Accessible.name: "Next period"; onClicked: root.move(1) }
            TokyoText {
                Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; font.pixelSize: 13
                visible: root.view !== 2
                text: root.view === 1 ? Qt.formatDate(root.start, "d MMM") + " – " + Qt.formatDate(Agenda.offset(root.start, 6), "d MMM") : Qt.formatDate(root.selected, "dddd, d MMMM")
            }
            Item { visible: root.view === 2; Layout.fillWidth: true }
            TokyoButton { text: Agenda.showTasks ? "✓  Reminders" : "Show reminders"; flat: true; onClicked: Agenda.showTasks = !Agenda.showTasks }
            TokyoButton { text: "+ Reminder"; enabled: Agenda.ready; onClicked: editor.edit(null, false) }
        }
        TokyoText {
            visible: !editor.visible && (!!Agenda.error || Agenda.state.pending > 0)
            text: Agenda.error || (Agenda.state.conflicts.length ? "Conflicting edits · resolve in Settings → CalDAV" : Agenda.state.pending + " pending · Settings → CalDAV")
            color: Colours.orange; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.Wrap
        }
        Loader {
            Layout.fillWidth: true; Layout.fillHeight: true
            sourceComponent: root.view === 3 ? tasks : root.view === 0 ? month : timeline
        }
    }
    Component {
        id: tasks
        Reminders { onEdit: item => editor.edit(item, false) }
    }
    Component {
        id: month
        ColumnLayout {
            spacing: 4
            Row {
                Layout.fillWidth: true
                Repeater {
                    model: 7
                    TokyoText {
                        required property int index
                        width: parent.width / 7; font.pixelSize: 12; color: Colours.cyan
                        text: Qt.formatDate(Agenda.offset(root.start, index), "ddd").toUpperCase()
                    }
                }
            }
            Grid {
                id: grid
                Layout.fillWidth: true; Layout.fillHeight: true
                columns: 7; spacing: 3
                Repeater {
                    model: 42
                    Rectangle {
                        id: cell
                        required property int index
                        readonly property date date: Agenda.offset(root.start, index)
                        readonly property string day: Agenda.key(date)
                        readonly property var rows: Agenda.onDate(day)
                        readonly property int capacity: Math.max(1, Math.floor((height - 27) / 20))
                        width: (grid.width - 18) / 7; height: (grid.height - 15) / 6
                        color: hover.hovered || day === Agenda.day ? Colours.surface0 : Colours.surface1
                        radius: 9; clip: true
                        border.color: day === Agenda.day || activeFocus ? Colours.blue : "transparent"
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: date.toDateString()
                        function openDay() { Agenda.selected = date; root.view = 2 }
                        Accessible.onPressAction: openDay()
                        Keys.onReturnPressed: openDay()
                        MouseArea { anchors.fill: parent; onClicked: cell.openDay() }
                        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                        Rectangle {
                            x: 5; y: 3; width: 24; height: 23; radius: 12
                            color: cell.day === Agenda.today ? Colours.red : "transparent"
                            TokyoText {
                                anchors.centerIn: parent; text: cell.date.getDate(); font.pixelSize: 13
                                color: cell.day === Agenda.today ? Colours.surface2 : Colours.text
                                opacity: cell.date.getMonth() === root.selected.getMonth() ? 1 : 0.55
                            }
                        }
                        TokyoText {
                            anchors.right: parent.right; anchors.rightMargin: 7; y: 6; font.pixelSize: 12; color: Colours.cyan
                            text: cell.rows.length > cell.capacity ? "+" + (cell.rows.length - cell.capacity) : ""
                        }
                        Column {
                            x: 5; y: 28; width: parent.width - 10; spacing: 2
                            Repeater {
                                model: cell.rows.slice(0, cell.capacity)
                                AgendaChip { required property var modelData; entry: modelData; width: parent.width; height: 18; onClicked: editor.edit(entry, entry.event) }
                            }
                        }
                    }
                }
            }
        }
    }
    Component {
        id: timeline
        Timeline {
            start: root.start; days: root.view === 1 ? 7 : 1
            onEdit: item => editor.edit(item, item.event)
            onCreate: (date, time) => { Agenda.selected = date; editor.edit(null, true, time) }
            onPick: date => { Agenda.selected = date; root.view = 2 }
        }
    }
}
