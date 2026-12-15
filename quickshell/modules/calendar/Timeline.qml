import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import qs.theme

ColumnLayout {
    id: root
    required property date start
    required property int days
    signal edit(var item)
    signal create(date date, string time)
    signal pick(date date)
    readonly property real columnWidth: (width - 56) / days
    readonly property var dates: Array.from({length: days}, (_, i) => Agenda.offset(start, i))
    function minutes(time) { return Number(time.slice(0, 2)) * 60 + Number(time.slice(3)) }
    function arrange(rows) {
        const placed = []
        let group = [], end = 0
        for (const item of rows) {
            const top = minutes(item.time)
            const bottom = Math.max(top + 21, item.end ? minutes(item.end) : top + 25)
            if (top >= end) group = []
            let lane = 0
            while (group.some(e => e.lane === lane && e.bottom > top)) ++lane
            const block = {item, top, bottom, lane, count: 1}
            group.push(block)
            const count = Math.max(group[0].count, lane + 1)
            for (const other of group) other.count = count
            end = Math.max(bottom, end)
            placed.push(block)
        }
        return placed
    }
    Row {
        Layout.leftMargin: 56; Layout.fillWidth: true
        Repeater {
            model: root.dates
            Column {
                id: header
                required property date modelData
                width: root.columnWidth; spacing: 2
                TokyoButton {
                    visible: root.days > 1
                    width: parent.width - 3; horizontalPadding: 3
                    text: Qt.formatDate(header.modelData, "ddd d")
                    highlighted: Agenda.key(header.modelData) === Agenda.today
                    flat: !highlighted
                    onClicked: root.pick(header.modelData)
                }
                ListView {
                    width: parent.width - 3; height: Math.min(76, contentHeight); clip: true; spacing: 2
                    model: Agenda.onDate(Agenda.key(header.modelData)).filter(e => !e.time)
                    delegate: AgendaChip { required property var modelData; entry: modelData; width: ListView.view.width; onClicked: root.edit(entry) }
                }
            }
        }
    }
    Flickable {
        Layout.fillWidth: true; Layout.fillHeight: true
        contentHeight: 24 * 60 + 26; clip: true; boundsBehavior: Flickable.StopAtBounds
        Component.onCompleted: contentY = 7 * 60
        Repeater {
            model: 24
            Item {
                required property int index
                y: index * 60; width: root.width; height: 60
                TokyoText { text: String(parent.index).padStart(2, "0") + ":00"; font.pixelSize: 12; color: "#a1aed3" }
                Rectangle { x: 56; y: 7; height: 1; width: parent.width - 56; color: Colours.surface0 }
            }
        }
        Repeater {
            model: root.dates
            Item {
                id: column
                required property int index
                required property date modelData
                readonly property string day: Agenda.key(modelData)
                x: 56 + index * root.columnWidth; y: 7; width: root.columnWidth; height: 24 * 60
                Rectangle { width: 1; height: parent.height; color: Colours.surface0 }
                MouseArea {
                    anchors.fill: parent
                    onClicked: mouse => root.create(column.modelData, String(Math.floor(mouse.y / 60)).padStart(2, "0") + (mouse.y % 60 < 30 ? ":00" : ":30"))
                }
                Repeater {
                    model: root.arrange(Agenda.onDate(column.day).filter(e => e.time))
                    AgendaChip {
                        required property var modelData
                        entry: modelData.item
                        width: Math.max(1, column.width / modelData.count - 4)
                        x: 2 + modelData.lane * (width + 4); y: modelData.top
                        height: modelData.bottom - modelData.top - 2
                        onClicked: root.edit(entry)
                    }
                }
                Rectangle {
                    visible: column.day === Agenda.today
                    y: Agenda.now.getHours() * 60 + Agenda.now.getMinutes()
                    color: Colours.red; width: parent.width; height: 1
                    Rectangle { width: 7; height: 7; radius: 4; y: -3; color: Colours.red }
                }
            }
        }
    }
}
