import Quickshell
import Quickshell.Io
import QtQuick
import qs.theme
import Quickshell.Services.Notifications
pragma Singleton

Singleton {
    id: root

    property var reminders: []
    property var upcoming: []
    Timer {
        id: nextPopup
        interval: 10500
        onTriggered: root.presentNext()
    }
    function presentNext() {
        while (upcoming.length) {
            const token = upcoming.shift()
            const alert = reminders.find(item => item.token === token)
            if (alert) {
                received(alert)
                if (upcoming.length) nextPopup.restart()
                return
            }
        }
    }
    property var pending: []
    property string failure: ""
    property var current: null

    Connections {
        target: Appearance
        function onQuietChanged() { if (Appearance.quiet) root.upcoming = [] }
    }
    function enqueue(action, items, minutes = 0) {
        pending.push({action, tokens: items.map(item => item.token), rev: items[0]?.rev, minutes})
        pump()
    }
    function pump() {
        if (worker.running || !Agenda.ready || !Agenda.shell) return
        current = pending.shift() || {action: "alerts"}
        worker.running = true
    }
    function notificationFor(item) {
        const when = item.day + (item.time ? " · " + item.time : " · All day")
        const overdue = Date.now() >= (item.start + 60) * 1000
        const actions = [10, 60].map(minutes => ({text: minutes === 10 ? "10 min" : "1 hour",
            invoke: () => root.enqueue("snooze", [item], minutes)}))
        if (item.canComplete) actions.push({text: "Complete", invoke: () => root.enqueue("complete", [item])})
        return {token: item.token, rev: item.rev, transient: false, appIcon: "", urgency: 1, expireTimeout: 10,
            appName: item.event ? "Calendar" : "Reminders", summary: item.title,
            body: (item.event ? "Starts " : overdue ? "Overdue · " : "Due · ") + when,
            actions, dismiss: () => root.enqueue("dismiss", [item])}
    }
    Connections {
        target: Agenda
        function onStateChanged() { check.restart() }
    }
    Timer { id: check; interval: 400; onTriggered: root.pump() }
    Timer { running: Agenda.shell && Agenda.ready; interval: 30000; repeat: true; onTriggered: root.pump() }
    Process {
        id: worker
        command: ["python3", "-B", Quickshell.shellDir + "/services/agenda.py"]
        stdinEnabled: true
        onStarted: write(JSON.stringify(root.current) + "\n")
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text)
                    if (result.error) throw new Error(result.error)
                    const updated = result.alerts.map(item => root.notificationFor(item))
                    if (JSON.stringify(updated) !== JSON.stringify(root.reminders)) root.reminders = updated
                    if (root.current.action !== "alerts") root.failure = ""
                    if (root.current.action === "complete") Agenda.completedFromAlert()
                    const fresh = result.alerts.filter(item => item.fresh)
                    if (!Appearance.quiet && fresh.length) {
                        // Keep large overdue backlogs in history instead of interrupting for minutes.
                        root.upcoming.push(...fresh.slice(0, 3).map(item => item.token))
                        if (!nextPopup.running) root.presentNext()
                    }
                } catch (error) {
                    if (root.current.action !== "alerts") root.failure = error.message
                    else console.warn("Calendar alert check failed:", error.message)
                }
            }
        }
        onExited: if (root.pending.length) check.restart()
    }

    readonly property var notifications: {
        const source = server.trackedNotifications.values;
        const result = [];
        for (let i = source.length - 1; i >= 0; --i) {
            const notification = source[i];
            if (notification && !notification.transient) {
                result.push(notification);
            }

        }
        return root.reminders.concat(result);
    }
    
    readonly property int count: root.notifications.length

    signal received(var notification)

    function dismissAll() {
        if (reminders.length) enqueue("dismiss", reminders)
        const source = server.trackedNotifications.values;
        const copy = [];
        for (let i = 0; i < source.length; ++i) {
            copy.push(source[i]);
        }
        for (let i = 0; i < copy.length; ++i) {
            if (copy[i])
                copy[i].dismiss();

        }
    }

    NotificationServer {
        id: server

        bodySupported: true
        actionsSupported: true
        imageSupported: true
        bodyImagesSupported: true
        persistenceSupported: true
        bodyMarkupSupported: false
        bodyHyperlinksSupported: false
        inlineReplySupported: false
        keepOnReload: true
        onNotification: (notification) => {
            notification.tracked = true;
            root.received(notification);
        }
    }
}
