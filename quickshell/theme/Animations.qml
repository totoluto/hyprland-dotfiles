pragma Singleton

import Quickshell
import QtQuick

Singleton {
    readonly property int fast: Appearance.reducedMotion ? 0 : 150
    readonly property int normal: Appearance.reducedMotion ? 0 : 300
    readonly property int slow: Appearance.reducedMotion ? 0 : 380
}
