import QtQuick
import QtQuick.Controls.Basic
import qs.theme

SpinBox {
    id: spin
    implicitWidth: 132
    font.family: Typography.textFamily
    font.pixelSize: 13
    opacity: enabled ? 1 : 0.55
    background: TokyoField { control: spin }
    component Step: TokyoText {
        width: 32
        height: parent.height
        font.pixelSize: 18
        color: !enabled ? Colours.muted : hover.hovered ? Colours.text : Colours.cyan
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    }
    down.indicator: Step { text: "−"; x: spin.mirrored ? spin.width - width : 0 }
    up.indicator: Step { text: "+"; x: spin.mirrored ? 0 : spin.width - width }
}
