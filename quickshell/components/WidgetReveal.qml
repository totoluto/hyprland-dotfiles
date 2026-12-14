import QtQuick
import qs.theme

// Keep layout at full size; the unscaled outer bounds also drive the blur region.
Item {
    id: reveal
    required property bool open
    required property real originX
    property real originY: 0
    property real progress: open ? 1 : 0
    default property alias contents: surface.data

    enabled: open
    visible: progress > 0
    x: originX * (1 - progress)
    y: originY * (1 - progress)
    width: parent.width * progress
    height: parent.height * progress
    Behavior on progress {
        NumberAnimation { duration: Animations.fast; easing.type: Easing.OutCubic }
    }

    data: Item {
        id: surface
        width: reveal.parent.width
        height: reveal.parent.height
        transformOrigin: Item.TopLeft
        scale: reveal.progress
        opacity: reveal.progress
        layer.enabled: reveal.progress > 0 && reveal.progress < 1
    }
}
