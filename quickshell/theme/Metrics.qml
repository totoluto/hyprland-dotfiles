import QtQuick
import Quickshell

pragma Singleton

Singleton {
    //
    // Attached top bar
    //
    readonly property int attachedBarHeight: 49

    //
    // Original Waybar-derived content sizing.
    //
    readonly property int pillHeight: 32
    readonly property int pillRadius: 28

    readonly property int pillHorizontalPadding: 12
    readonly property int pillVerticalPadding: 6

    readonly property int textSize: 18
    readonly property int iconSize: 21

    readonly property int notificationIconSize: 22

    readonly property int textOpticalOffsetY: -1

    readonly property int workspaceSpacing: 4
    readonly property int workspaceWidth: 28
    readonly property int workspaceActiveWidth: 40
    readonly property int workspaceRadius: 16

    readonly property int traySpacing: 6

    //
    // Bottom island
    //
    readonly property int drawerHandleHeight: 18
    readonly property int drawerHoverCloseDelay: 240
    readonly property int osdTimeout: 1500

    //
    // Shell Hub
    //
    readonly property int hubSearchHeight: 50
    readonly property int hubSearchRadius: 15

    readonly property int hubResultHeight: 60
    readonly property int hubResultRadius: 14
    readonly property int hubResultIconSize: 36
    readonly property int hubResultSpacing: 5

    //
    // Media tab
    //
    readonly property int mediaArtSize: 190
    readonly property int mediaArtRadius: 18

    readonly property int mediaControlSize: 44
    readonly property int mediaPlaySize: 54

    readonly property int mediaProgressHeight: 7

    readonly property int mediaPlayerChipHeight: 34

    //
    // Notifications
    //
    readonly property int notificationToastWidth: 360
    readonly property int notificationToastTopOffset: 58
    readonly property int notificationToastDuration: 5000

    readonly property int notificationCardRadius: 15
    readonly property int notificationCardSpacing: 8

    // Calendar
    readonly property int calendarPopupWidth: 360
    readonly property int calendarPopupHeight: 356
    readonly property int calendarPopupRadius: 18
    readonly property int calendarPopupSideMargin: 14
}
