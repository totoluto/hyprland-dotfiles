pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property var packages: []
    property var repoPackages: []
    property var aurPackages: []

    property bool updating: false
    property bool checking: false
    property bool repoCheckDone: false
    property bool aurCheckDone: false

    property int repoExitCode: -1
    property int aurExitCode: -1
    property string checkError: ""

    function parseUpdates(output) {
        return output.split("\n")
            .map(line => line.trim())
            .filter(line => line.length > 0)
    }

    function refresh() {
        if (root.checking || root.updating)
            return

        root.checking = true
        root.checkError = ""
        root.repoCheckDone = false
        root.aurCheckDone = false
        root.repoExitCode = -1
        root.aurExitCode = -1

        repoProc.running = true
        aurProc.running = true
    }

    function finishRefresh() {
        if (!root.repoCheckDone || !root.aurCheckDone)
            return

        root.checking = false

        const repoOk = root.repoExitCode === 0
            || root.repoExitCode === 2
        const aurOk = root.aurExitCode === 0

        if (!repoOk || !aurOk) {
            if (!repoOk && !aurOk)
                root.checkError = "Repository and AUR checks failed"
            else if (!repoOk)
                root.checkError = "Repository update check failed"
            else
                root.checkError = "AUR update check failed"

            console.warn(root.checkError,
                "repository exit:", root.repoExitCode,
                "AUR exit:", root.aurExitCode)
            return
        }

        root.packages = [
            ...root.repoPackages,
            ...root.aurPackages
        ]

        root.checkError = ""
        console.log("Update check finished:", root.packages.length, "updates")
    }

    function startUpdate() {
        if (root.updating || root.checking)
            return

        root.updating = true
        updateProc.running = true
    }

    Process {
        id: repoProc
        command: ["checkupdates", "--nocolor"]

        stdout: StdioCollector {
            id: repoOutput
        }

        onExited: (exitCode, exitStatus) => {
            root.repoPackages = root.parseUpdates(repoOutput.text)
            root.repoExitCode = exitCode
            root.repoCheckDone = true
            root.finishRefresh()
        }
    }

    Process {
        id: aurProc
        command: ["sh", "-c", "if command -v paru >/dev/null; then exec paru -Qua --color never; fi"]

        stdout: StdioCollector {
            id: aurOutput
        }

        onExited: (exitCode, exitStatus) => {
            root.aurPackages = root.parseUpdates(aurOutput.text)
            root.aurExitCode = exitCode
            root.aurCheckDone = true
            root.finishRefresh()
        }
    }

    Process {
        id: updateProc

        command: [
            "kitty", "-e", "bash", "-lc",
            "if command -v paru >/dev/null; then paru -Syu; else sudo pacman -Syu; fi; echo; read -rp 'Press Enter to close...'"
        ]

        onExited: {
            root.updating = false
            refreshTimer.restart()
        }
    }

    Timer {
        id: refreshTimer
        interval: 30000
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        interval: 1800000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

    Component.onCompleted: root.refresh()
}
