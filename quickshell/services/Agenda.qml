pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root
    property date selected: new Date()
    readonly property string day: Qt.formatDate(selected, "yyyy-MM-dd")
    readonly property var items: store.entries
    readonly property var daily: items.filter(e => e.day === day && !e.done)
    property bool ready: false

    function add(title, event) {
        if (!ready || !title.trim()) return
        store.entries = [...items, {title: title.trim(), day: day, event: event, done: false}]
    }
    function toggle(index) {
        if (ready) store.entries = items.map((e, i) => i === index ? Object.assign({}, e, {done: !e.done}) : e)
    }
    FileView {
        id: file
        path: Quickshell.statePath("agenda.json")
        printErrors: false
        onLoaded: root.ready = true
        onLoadFailed: error => root.ready = error === FileViewError.FileNotFound
        onSaveFailed: root.ready = false
        onAdapterUpdated: writeAdapter()
        JsonAdapter {
            id: store
            property var entries: []
        }
    }
}
