import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.components
import qs.services
import qs.theme

ColumnLayout {
    id: root
    spacing: 10
    property var draft: []
    property int selected: 0
    readonly property var output: draft[selected] ?? null
    property string primary: ""
    property var excluded: []
    property bool allBars: false
    readonly property bool locked: !!Displays.pending || Displays.busy
    readonly property bool closed: !!output?.internal && Displays.state.closed
    readonly property var boxes: draft.map(m => Object.assign({}, m, Displays.dimensions(m)))
    readonly property var active: boxes.filter(m => !m.disabled && !m.mirror)
    readonly property real minX: active.length ? Math.min(...active.map(m => m.x)) : 0
    readonly property real minY: active.length ? Math.min(...active.map(m => m.y)) : 0
    readonly property real spanX: Math.max(1, ...active.map(m => m.x + m.width - minX))
    readonly property real spanY: Math.max(1, ...active.map(m => m.y + m.height - minY))
    readonly property real factor: Math.min((map.width - 28) / spanX, (map.height - 24) / spanY)

    component IslandOption: CheckBox {
        id: option
        font.family: Typography.textFamily
        font.pixelSize: 13
        spacing: 9
        indicator: TokyoSwitch {
            y: (option.height - height) / 2
            checked: option.checked
            border.color: option.visualFocus ? Colours.cyan : Colours.muted
            // Let the parent handle clicks and keyboard toggles.
            containmentMask: QtObject { function contains(point: point): bool { return false } }
        }
    }

    function reset() {
        draft = Displays.outputs.map(m => Object.assign({}, m))
        primary = Displays.state.primary || Displays.primary?.name || active[0]?.name || ""
        if (!active.some(m => m.name === primary)) primary = active[0]?.name || ""
        excluded = Displays.state.excluded
        allBars = !!Displays.state.allBars
        selected = Math.max(0, draft.findIndex(m => m.name === primary))
    }
    function edit(values) {
        draft = draft.map((m, i) => i === selected ? Object.assign({}, m, values) : m)
        if (!active.some(m => m.name === primary)) primary = active[0]?.name || ""
    }
    function place(x, y) {
        const box = boxes[selected]
        const snap = 14 / factor
        const others = active.filter(m => m.name !== box.name)
        let dx = snap, dy = snap
        for (const other of others) {
            for (const edge of [other.x - box.width, other.x, other.x + other.width, other.x + other.width - box.width]) {
                if (Math.abs(edge - x) < Math.abs(dx)) dx = edge - x
            }
            for (const edge of [other.y - box.height, other.y, other.y + other.height, other.y + other.height - box.height]) {
                if (Math.abs(edge - y) < Math.abs(dy)) dy = edge - y
            }
        }
        x = Math.round(x + (dx === snap ? 0 : dx))
        y = Math.round(y + (dy === snap ? 0 : dy))
        const free = (a, b) => others.every(m => a >= m.x + m.width || a + box.width <= m.x
                                             || b >= m.y + m.height || b + box.height <= m.y)
        if (free(x, y)) { edit({x, y}); return }
        let best = Infinity, position
        for (const m of others) {
            for (const [a, b] of [[m.x - box.width, y], [m.x + m.width, y], [x, m.y - box.height], [x, m.y + m.height]]) {
                const distance = Math.abs(a - x) + Math.abs(b - y)
                if (distance < best && free(a, b)) {
                    best = distance
                    position = {x: a, y: b}
                }
            }
        }
        edit(position)
    }
    Component.onCompleted: { Displays.editing = true; reset(); Displays.refresh() }
    Component.onDestruction: Displays.editing = false
    Connections { target: Displays; function onChanged() { root.reset() } }

    RowLayout {
        palette: quick.palette
        TokyoText { text: "画面"; font.pixelSize: 23; font.weight: Font.Bold; color: Colours.magenta }
        TokyoText { text: "Displays"; color: Colours.text; font.pixelSize: 15; Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft }
        TokyoButton { text: "Identify"; onClicked: Displays.identify() }
        TokyoButton { text: "Apply"; highlighted: true; enabled: !!root.primary && !root.locked; onClicked: Displays.apply(root.draft, root.primary, root.allBars, root.excluded) }
    }
    DisplayControls { id: quick; settings: true; Layout.fillWidth: true }
    ScrollView {
        id: scroll
        palette: quick.palette
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: availableWidth
        enabled: !Displays.pending && !!root.output
        ColumnLayout {
            width: scroll.availableWidth - 10
            spacing: 8
            TokyoText { text: "Drag screens to arrange · edges snap"; font.pixelSize: 12; color: Colours.text }
            Rectangle {
                id: map
                Layout.fillWidth: true
                Layout.preferredHeight: 150
                radius: 14
                color: Colours.surface1
                clip: true
                Repeater {
                    model: root.boxes
                    Rectangle {
                        id: tile
                        required property int index
                        required property var modelData
                        visible: !modelData.disabled && !modelData.mirror
                        x: (map.width - root.spanX * root.factor) / 2 + (modelData.x - root.minX) * root.factor + drag.activeTranslation.x
                        y: (map.height - root.spanY * root.factor) / 2 + (modelData.y - root.minY) * root.factor + drag.activeTranslation.y
                        width: modelData.width * root.factor
                        height: modelData.height * root.factor
                        radius: 5
                        z: index === root.selected ? 1 : 0
                        border.color: index === root.selected ? Colours.cyan : Colours.muted
                        color: index === root.selected ? "#334765" : Colours.surface0
                        TokyoText {
                            anchors.centerIn: parent
                            font.pixelSize: Math.max(8, Math.min(16, parent.height - 2))
                            text: (tile.index + 1) + (tile.width > 98 && tile.height > 22 ? "  " + tile.modelData.name : "")
                        }
                        TapHandler { onTapped: root.selected = tile.index }
                        DragHandler {
                            id: drag
                            target: null
                            xAxis.enabled: true
                            yAxis.enabled: true
                            onActiveChanged: {
                                if (active) root.selected = tile.index
                                else root.place(tile.modelData.x + persistentTranslation.x / root.factor,
                                                tile.modelData.y + persistentTranslation.y / root.factor)
                            }
                        }
                    }
                }
            }
            RowLayout {
                TokyoSelect {
                    Layout.fillWidth: true
                    Accessible.name: "Selected screen"
                    model: root.draft.map((m,i) => (i+1) + " · " + m.name + "   " + m.model)
                    currentIndex: root.selected
                    onActivated: i => root.selected = i
                }
                TokyoButton {
                    text: root.closed ? "Lid closed" : root.output?.disabled ? "Enable" : root.output?.mirror ? "Unmirror" : "Disable"
                    enabled: !root.closed && (!!root.output?.disabled || !!root.output?.mirror || root.active.length > 1)
                    onClicked: root.edit({disabled: !root.output.disabled && !root.output.mirror, mirror: ""})
                }
            }
            GridLayout {
                columns: 2
                Layout.fillWidth: true
                enabled: !root.closed && !root.output?.disabled && !root.output?.mirror
                TokyoText { text: "Mode / refresh"; font.pixelSize: 13 }
                TokyoSelect {
                    Layout.fillWidth: true
                    Accessible.name: "Resolution and refresh rate"
                    model: root.output?.modes ?? []
                    currentIndex: model.indexOf(root.output?.mode)
                    onActivated: root.edit({mode: currentText})
                }
                TokyoText { text: "Scale / rotation"; font.pixelSize: 13 }
                RowLayout {
                    TokyoSpinBox {
                        Accessible.name: "Scale percent"
                        from: 25; to: 400; stepSize: 5; editable: true
                        value: Math.round((root.output?.scale ?? 1) * 100)
                        onValueModified: root.edit({scale: value / 100})
                    }
                    TokyoText { text: "%"; font.pixelSize: 13 }
                    TokyoSelect {
                        Layout.fillWidth: true
                        Accessible.name: "Rotation"
                        model: ["0°", "90°", "180°", "270°", "Flip 0°", "Flip 90°", "Flip 180°", "Flip 270°"]
                        currentIndex: root.output?.transform ?? 0
                        onActivated: i => root.edit({transform: i})
                    }
                }
                TokyoText { text: "Position X / Y"; font.pixelSize: 13 }
                RowLayout {
                    TokyoSpinBox { Accessible.name: "X"; from: -65535; to: 65535; editable: true; value: root.output?.x ?? 0; onValueModified: root.edit({x: value}) }
                    TokyoSpinBox { Accessible.name: "Y"; from: -65535; to: 65535; editable: true; value: root.output?.y ?? 0; onValueModified: root.edit({y: value}) }
                }
                TokyoText { text: "Default workspace"; font.pixelSize: 13 }
                TokyoSelect {
                    Layout.fillWidth: true
                    Accessible.name: "Default workspace"
                    model: ["Auto", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10"]
                    currentIndex: root.output?.workspace ?? 0
                    onActivated: i => root.edit({workspace: i})
                }
                TokyoText { text: "Islands"; font.pixelSize: 13 }
                RowLayout {
                    TokyoButton { text: root.output?.name === root.primary ? "Primary" : "Set primary"; enabled: root.output?.name !== root.primary; onClicked: root.primary = root.output.name }
                    IslandOption {
                        text: "Exclude screen"
                        checked: root.excluded.includes(root.output?.name)
                        onToggled: root.excluded = checked ? [...root.excluded, root.output.name] : root.excluded.filter(n => n !== root.output.name)
                    }
                }
            }
            IslandOption { text: "Show islands on every eligible screen"; checked: root.allBars; onToggled: root.allBars = checked }
            TokyoText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignLeft
                wrapMode: Text.Wrap
                font.pixelSize: 12; color: Colours.text
                text: "Auto gives the primary screen workspace 1 unless assigned elsewhere. Islands need 960 × 640 logical pixels. Mirrored screens copy the source. Only extended layouts are restored automatically."
            }
        }
    }
}