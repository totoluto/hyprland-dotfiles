pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.config

Singleton {
    id: root
    property bool shell: false
    property bool editing: false
    property var state: ({outputs: [], excluded: [], pending: "", closed: false})
    property string error: ""
    property string suggested: ""
    property bool reloadRules: false
    property bool busy: false
    property var queued: null
    readonly property var outputs: state.outputs
    readonly property string pending: state.pending
    readonly property var available: outputs.filter(m => !(state.closed && m.internal))
    readonly property var independent: Quickshell.screens.filter(s => {
        const m = outputs.find(o => o.name === s.name)
        return !m || (!m.disabled && !m.mirror && !(state.closed && m.internal))
    })
    readonly property var eligible: independent.filter(s => s.width >= 960 && s.height >= 640
        && !state.excluded.includes(s.name))
    readonly property var primary: eligible.find(s => s.name === (state.primary || Settings.mainScreenName))
        || eligible.find(s => s.x === 0 && s.y === 0) || eligible[0] || null
    readonly property var islands: state.allBars ? eligible : primary ? [primary] : []
    signal connected(string connector)
    signal changed()

    function request(action, fields = {}) {
        const background = action === "sync" || action === "status"
        if (worker.running) {
            if (action === "sync") settle.restart()
            if (!background && !busy) {
                busy = true
                queued = {action, fields: Object.assign({token: pending}, fields)}
            }
            return
        }
        if (!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")) {
            error = "Display controls require Hyprland."
            return
        }
        busy = !background
        if (busy) error = ""
        if (action === "sync" && reloadRules) {
            fields.reload = true
            reloadRules = false
        }
        worker.exec(["python3", "-B", Quickshell.shellDir + "/services/displays.py", JSON.stringify(Object.assign({action, token: pending}, fields))])
    }
    function refresh() { request(shell ? "sync" : "status") }
    function apply(layout, primary, allBars, excluded) {
        request("apply", {outputs: layout, primary, allBars, excluded})
    }
    function project(mode, source, target) {
        const layout = outputs.map(m => Object.assign({}, m))
        const from = layout.find(m => m.name === source)
        const to = layout.find(m => m.name === target)
        if (!from || !to || from === to) return
        const activateSource = from.disabled || !!from.mirror
        from.disabled = false
        from.mirror = ""
        to.disabled = false
        to.mirror = mode === "duplicate" ? source : ""
        if (mode === "only") {
            for (const m of layout) {
                m.disabled = m !== to
                m.mirror = ""
            }
            to.x = 0
            to.y = 0
        } else {
            // Preserve other monitors, including rotated or stacked displays.
            const others = layout.filter(m => m !== from && m !== to && !m.disabled && !m.mirror)
            if (activateSource) {
                from.x = Math.max(0, ...others.map(m => m.x + dimensions(m).width))
                from.y = 0
            }
            to.x = Math.max(from.x + dimensions(from).width, ...others.map(m => m.x + dimensions(m).width))
            to.y = from.y
        }
        apply(layout, mode === "only" ? target : source, state.allBars, state.excluded)
    }
    function dimensions(m) {
        const parts = m.mode.split("@")[0].split("x").map(Number)
        if (m.transform % 2) parts.reverse()
        return {width: Math.round((parts[0] || 1280) / m.scale), height: Math.round((parts[1] || 720) / m.scale)}
    }
    function identify() { labels.restart() }

    Process {
        id: worker
        stdout: StdioCollector {
            onStreamFinished: {
                let next
                try { next = JSON.parse(text) }
                catch (e) { root.error = "Cannot read display state."; return }
                if (next.error) { root.error = next.error; return }
                const changed = JSON.stringify(next.outputs) !== JSON.stringify(root.outputs)
                    || next.pending !== root.pending || next.closed !== root.state.closed
                    || next.primary !== root.state.primary || next.allBars !== root.state.allBars
                    || JSON.stringify(next.excluded) !== JSON.stringify(root.state.excluded)
                if (changed || next.remaining !== root.state.remaining) root.state = next
                if (next.added.length) {
                    root.suggested = next.added[0]
                    root.connected(root.suggested)
                }
                if (changed) root.changed()
            }
        }
        onExited: code => {
            if (code !== 0) root.error = "Display helper failed."
            if (root.queued) {
                const next = root.queued
                root.queued = null
                root.request(next.action, next.fields)
            } else root.busy = false
        }
    }
    Connections {
        target: Hyprland
        enabled: root.shell || root.editing
        function onRawEvent(event) {
            if (event.name === "configreloaded") root.reloadRules = true
            if (event.name.startsWith("monitor") || root.reloadRules) settle.restart()
        }
    }
    Timer { id: settle; interval: 400; onTriggered: root.refresh() }
    Timer {
        running: root.editing || root.shell
        interval: root.pending ? 750 : root.editing || root.outputs.some(m => m.internal) ? 2000 : 10000
        repeat: true
        onTriggered: root.refresh()
    }
    Timer { id: labels; interval: 3000 }
    Variants {
        model: labels.running ? Quickshell.screens : []
        PanelWindow {
            required property var modelData
            screen: modelData
            focusable: false
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: 196; implicitHeight: 82
            color: "#1b1e2d"
            mask: Region {}
            Text {
                anchors.centerIn: parent
                text: (root.outputs.findIndex(m => m.name === modelData.name) + 1) + "   " + modelData.name
                color: "#c0caf5"; font.pixelSize: 22
            }
        }
    }
}