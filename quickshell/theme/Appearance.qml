pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    property alias reducedMotion: options.reducedMotion
    property alias opaque: options.opaque
    property alias transparency: options.transparency
    property alias widgetBlur: options.widgetBlur
    readonly property bool blurActive: widgetBlur && widgetColor.a < 1
    readonly property color widgetColor: Qt.alpha(Colours.surface2, opaque ? 1 : 1 - Math.max(0, Math.min(100, transparency)) / 100)
    property alias seconds: options.seconds
    property alias twelveHour: options.twelveHour
    property alias nowPlaying: options.nowPlaying
    property alias quiet: options.quiet
    readonly property string clockFormat: (twelveHour ? "h:mm" : "HH:mm") + (seconds ? ":ss" : "") + (twelveHour ? " AP" : "")
    property bool failed: false
    id: root

    FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/yozora/appearance.json"
        printErrors: false
        watchChanges: true
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) Qt.callLater(writeAdapter)
            else root.failed = true
        }
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        onSaveFailed: root.failed = true
        onSaved: {
            root.failed = false
            if (!loaded) Qt.callLater(reload)
        }
        JsonAdapter {
            id: options
            property bool reducedMotion: false
            property bool opaque: false
            property int transparency: 5
            property bool widgetBlur: true
            property bool seconds: false
            property bool twelveHour: false
            property bool nowPlaying: true
            property bool quiet: false
        }
    }
}
