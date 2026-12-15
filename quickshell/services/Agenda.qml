pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root
    property date selected: new Date()
    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property date now: clock.date
    readonly property string today: key(now)
    readonly property string day: key(selected)
    property bool showTasks: true
    property var state: ({items: [], lists: {}, conflicts: [], pending: 0})
    property string error: ""
    property string action: ""
    property string payload: ""
    property bool shell: false
    property bool ready: false
    readonly property bool busy: worker.running
    readonly property var items: state.items
    readonly property var calendar: items.filter(e => e.event || (showTasks && !e.done && e.day))
    readonly property var daily: onDate(day)
    signal saved()

    function key(date) { return Qt.formatDate(date, "yyyy-MM-dd") }
    function offset(date, days) { return new Date(date.getFullYear(), date.getMonth(), date.getDate() + days, 12) }
    function onDate(date) { return calendar.filter(e => e.day <= date && (e.until || e.day) >= date) }
    function request(name, fields = {}) {
        if (busy) { if (name === "list") refresh.restart(); return }
        action = name
        if (name !== "list") error = ""
        payload = JSON.stringify(Object.assign({action: name, day}, fields))
        worker.running = true
    }
    function toggle(item) {
        request("save", {id: item.id, rev: item.rev, entry: {title: item.title, day: item.day, time: item.time || "",
            notes: item.notes || "", event: false, done: !item.done}})
    }
    function completedFromAlert() {
        refresh.restart()
        if (state.account) upload.restart()
    }
    function start() {
        shell = true
        request("import", {path: Quickshell.statePath("agenda.json")})
    }
    onDayChanged: if (ready) refresh.restart()
    FileView {
        path: root.ready ? (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/yozora/calendar.json" : ""
        watchChanges: true
        printErrors: false
        onFileChanged: { reload(); refresh.restart() }
    }
    Timer { id: refresh; interval: 200; onTriggered: root.request("list") }
    Timer { id: upload; interval: 1800; onTriggered: if (!root.busy && root.state.account) root.request("sync") }
    Timer { running: root.shell && !!root.state.account; repeat: true; interval: 300000; onTriggered: if (!root.busy) root.request("sync") }
    Process {
        id: worker
        command: ["python3", "-B", Quickshell.shellDir + "/services/agenda.py"]
        stdinEnabled: true
        onStarted: write(root.payload + "\n")
        stdout: StdioCollector {
            onStreamFinished: {
                let result
                try { result = JSON.parse(text) } catch (e) { root.error = "Could not read calendar data."; return }
                if (result.error) { root.error = result.error; return }
                result.items.sort((a,b) => (a.day + (a.time || "")).localeCompare(b.day + (b.time || "")))
                if (root.action === "list" && result.status !== root.state.status) root.error = ""
                root.state = result
                root.ready = true
                if (["save", "delete", "resolve"].includes(root.action)) root.saved()
                if (root.shell && result.account && (root.action === "import" || (["save", "delete", "resolve"].includes(root.action) && result.pending > result.conflicts.length))) upload.restart()
            }
        }
        onExited: code => { if (code !== 0) root.error = "Agenda helper unavailable." }
    }
}
