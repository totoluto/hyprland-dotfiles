import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.services
import qs.theme

Scope {
    id: root

    property var targetScreen: null
    required property real originX
    property var notification: null
    property bool windowVisible: false
    property bool popupVisible: false
    property bool suppressed: false
    onSuppressedChanged: if (suppressed && windowVisible) hidePopup()

    function timeoutFor(item) {
        if (item && item.expireTimeout > 0) {
            return Math.max(1500, Math.min(item.expireTimeout * 1000, 10000));
        }

        return Metrics.notificationToastDuration;
    }

    function showNotification(item) {
        // Clean up a previous transient toast.

        if (!item || root.suppressed) {
            return;
        }

        if (root.notification && root.notification !== item && root.notification.transient) {
            root.notification.expire();
        }

        closeTimer.stop();
        root.notification = item;
        root.windowVisible = true;
        Qt.callLater(function() {
            if (root.suppressed || root.notification !== item) return
            root.popupVisible = true;
            hideTimer.interval = root.timeoutFor(item);
            hideTimer.restart();
        });
    }

    function hidePopup() {
        hideTimer.stop();
        root.popupVisible = false;
        closeTimer.restart();
    }

    Connections {
        function onRemindersChanged() {
            if (root.notification?.token && !NotificationService.reminders.some(a => a.token === root.notification.token && a.rev === root.notification.rev)) root.hidePopup()
        }
        function onReceived(notification) {
            root.showNotification(notification);
        }

        target: NotificationService
    }

    Timer {
        id: hideTimer

        repeat: false
        onTriggered: {
            if (root.notification && root.notification.transient){
                root.notification.expire();
            }

            root.hidePopup();
        }
    }

    Timer {
        id: closeTimer

        interval: Animations.fast
        repeat: false
        onTriggered: {
            root.windowVisible = false;
            root.notification = null;
        }
    }

    PanelWindow {
        id: popupWindow

        screen: root.targetScreen
        visible: root.windowVisible && root.targetScreen !== null
        implicitWidth: Metrics.notificationToastWidth
        implicitHeight: popupCard.implicitHeight
        color: "transparent"
        aboveWindows: true
        exclusionMode: ExclusionMode.Ignore

        anchors {
            right: true
            top: true
        }

        margins {
            right: 14
            top: Metrics.notificationToastTopOffset
        }

        BackgroundEffect.blurRegion: Region { item: Appearance.blurActive ? growth : null; radius: Metrics.notificationCardRadius }
        WidgetReveal {
            id: growth
            open: root.popupVisible
            originX: Math.max(0, root.originX - ((root.targetScreen?.width ?? 0) - popupWindow.width - popupWindow.margins.right))

            NotificationCard {
                id: popupCard

                implicitWidth: parent.width
                notification: root.notification
                popup: true
                color: Appearance.widgetColor
                onDismissRequested: {
                    if (root.notification)
                        root.notification.dismiss();

                    root.hidePopup();
                }
                onActionRequested: (action) => {
                    if (action) {
                        action.invoke();
                    }

                    root.hidePopup();
                }

            }

        }

    }

}
