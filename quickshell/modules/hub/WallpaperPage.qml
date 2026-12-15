import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import qs.components
import qs.theme

ColumnLayout {
    id: root
    spacing: 10
    property var dataSet: ({images: [], prefs: {}, screens: []})
    property string choice: ""
    property string message: ""
    readonly property string target: dataSet.screens[outputs.currentIndex - 1]?.id || "default"
    readonly property string applied: dataSet.prefs[target] || dataSet.prefs.default || "wallpaper.png"
    function request(action, value = "") {
        message = ""
        worker.exec(["/usr/bin/python3", "-B", Quickshell.shellDir + "/services/wallpaper.py", action, target, value])
    }
    Component.onCompleted: request("list")
    Process {
        id: worker
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text)
                    if (result.error) { root.message = result.error; return }
                    const previous = root.target
                    root.dataSet = result
                    outputs.currentIndex = result.screens.findIndex(m => m.id === previous) + 1
                    root.choice = result.imported || root.applied
                } catch (error) { root.message = "Could not load wallpapers." }
            }
        }
    }
    FileDialog {
        id: picker
        title: "Import wallpaper"
        nameFilters: ["Images (*.png *.jpg *.jpeg *.webp *.PNG *.JPG *.JPEG *.WEBP)"]
        onAccepted: root.request("import", selectedFile.toString())
    }
    RowLayout {
        TokyoText { text: "壁紙"; font.pixelSize: 24; color: Colours.magenta; font.bold: true }
        TokyoText { text: "Wallpaper"; font.pixelSize: 16 }
        Item { Layout.fillWidth: true }
        TokyoSelect {
            id: outputs; Accessible.name: "Display"; enabled: !worker.running
            model: ["All displays", ...root.dataSet.screens.map(m => m.name)]
            onActivated: root.choice = root.applied
        }
        TokyoButton { text: "Refresh"; flat: true; enabled: !worker.running; onClicked: root.request("list") }
    }
    Rectangle {
        id: stage
        Layout.fillWidth: true; Layout.preferredHeight: Math.min(260, root.height * 0.43); Layout.minimumHeight: 120
        color: Colours.surface1; radius: 14
        readonly property var output: Quickshell.screens.find(s => s.name === outputs.currentText)
        readonly property real ratio: output ? output.width / output.height : 16/9
        Image {
            id: preview
            anchors.centerIn: parent
            width: Math.min(stage.width, stage.height * stage.ratio); height: width / stage.ratio
            fillMode: Image.PreserveAspectCrop; clip: true; asynchronous: true; sourceSize.width: 1000
            source: root.dataSet.images.find(m => m.name === root.choice)?.url || ""
        }
    }
    RowLayout {
        TokyoText {
            Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; font.pixelSize: 13
            text: root.target === "default" ? "Default · individual overrides stay in place" : root.dataSet.prefs[root.target] ? "Custom wallpaper" : "Using default"
        }
        TokyoButton { text: "+ Import"; enabled: !worker.running; onClicked: picker.open() }
    }
    GridView {
        id: gallery
        Layout.fillWidth: true; Layout.fillHeight: true; clip: true
        cellWidth: width / Math.max(2, Math.floor(width / 180)); cellHeight: Math.min(126, cellWidth * 0.61)
        model: root.dataSet.images
        delegate: Rectangle {
            id: tile
            required property var modelData
            required property int index
            width: gallery.cellWidth - 6; height: gallery.cellHeight - 6; radius: 10
            color: Colours.surface0; border.width: 2; border.color: activeFocus || root.choice === modelData.name ? Colours.blue : "transparent"
            Image { anchors.fill: parent; anchors.margins: 5; source: tile.modelData.url; sourceSize.width: 390; fillMode: Image.PreserveAspectCrop; clip: true; asynchronous: true }
            Rectangle {
                visible: root.choice === tile.modelData.name; color: Colours.blue; radius: 11; width: 22; height: 22
                anchors { right: parent.right; bottom: parent.bottom; margins: 10 }
                TokyoText { anchors.centerIn: parent; text: "✓"; color: Colours.surface2 }
            }
            activeFocusOnTab: true; Accessible.role: Accessible.Button; Accessible.name: index ? "Wallpaper " + index : "Bundled wallpaper"
            Accessible.onPressAction: root.choice = modelData.name
            Keys.onReturnPressed: root.choice = modelData.name
            TapHandler { onTapped: root.choice = tile.modelData.name }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
        }
    }
    TokyoText { visible: !!root.message; text: root.message; font.pixelSize: 13; color: Colours.red; Layout.fillWidth: true; wrapMode: Text.Wrap }
    RowLayout {
        enabled: !worker.running
        TokyoButton { text: root.target === "default" ? "Restore original" : "Use default"; onClicked: root.request("reset") }
        Item { Layout.fillWidth: true }
        TokyoButton { text: "Apply"; highlighted: true; enabled: preview.status === Image.Ready; onClicked: root.request("apply", root.choice) }
    }
}
