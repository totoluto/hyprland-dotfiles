import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle {
    id: root
    color: "#1b1e2d"
    property date now: new Date()
    property bool waiting: false
    property bool failed: false
    property string confirm: ""
    Timer { running: primaryScreen; repeat: true; interval: 1000; onTriggered: root.now = new Date() }
    Timer { id: cancelPower; interval: 4000; onTriggered: root.confirm = "" }
    Image { anchors.fill: parent; source: "fuji.jpg"; fillMode: Image.PreserveAspectCrop; clip: true }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#70101527" }
            GradientStop { position: 0.6; color: "#48101527" }
            GradientStop { position: 1; color: "#aa101527" }
        }
    }
    function login() {
        if (!primaryScreen || waiting || !user.editText.trim() || sessions.currentIndex < 0) return
        failed = false
        waiting = true
        sddm.login(user.editText.trim(), password.text, sessions.currentIndex)
        password.clear()
    }
    Connections {
        enabled: primaryScreen
        target: sddm
        function onLoginFailed() {
            root.waiting = false
            root.failed = true
            password.forceActiveFocus()
        }
    }
    component Caption: Text {
        color: "#f5f7ff"; font.family: "Noto Sans"; font.pixelSize: 15
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText; elide: Text.ElideRight
    }
    component Action: Button {
        id: button
        padding: 12; implicitHeight: 38
        contentItem: Caption { text: button.text; font.pixelSize: 14 }
        background: Rectangle {
            radius: 19; color: button.hovered ? "#b8565f89" : "#901b1e2d"
            border.color: button.visualFocus ? "#bb9af7" : "transparent"
        }
    }
    component Picker: ComboBox {
        id: picker
        textRole: "name"; implicitHeight: 38; leftPadding: 12; rightPadding: 30
        palette.window: "#1f2335"; palette.text: "#f5f7ff"; palette.highlight: "#414868"
        palette.buttonText: "#f5f7ff"; palette.highlightedText: "white"; palette.base: "#1f2335"
        indicator: Caption { x: picker.width - 25; height: picker.height; text: "⌄" }
        background: Rectangle { radius: 19; color: "#901b1e2d"; border.color: picker.activeFocus ? "#7aa2f7" : "transparent" }
        contentItem: TextField {
            text: picker.editable ? picker.editText : picker.displayText
            readOnly: !picker.editable; enabled: picker.editable; autoScroll: picker.editable
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            font.pixelSize: 15; color: "#f5f7ff"; background: null
            placeholderText: "Username"; placeholderTextColor: "#c0caf5"
            onAccepted: password.forceActiveFocus()
        }
    }
    Column {
        visible: primaryScreen
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -height / 2 - 10
        Caption {
            width: parent.width; font.pixelSize: 21; font.weight: Font.Medium
            text: root.now.toLocaleDateString(Qt.locale(), "M月d日   ·   dddd")
        }
        Caption {
            font.pixelSize: Math.min(112, root.height * 0.16, root.width * 0.27); font.weight: Font.DemiBold
            text: Qt.formatTime(root.now, "HH:mm")
        }
    }
    Column {
        id: form
        visible: primaryScreen
        width: Math.min(292, root.width - 32); spacing: 10
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height / 2 + 6
        enabled: !root.waiting
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter; visible: root.height >= 640
            width: 54; height: 54; radius: 27; color: "#d0292e42"; border.color: "#9d7cd8"
            Caption { anchors.centerIn: parent; text: user.editText.charAt(0).toUpperCase() || "夜"; font.pixelSize: 24 }
        }
        Picker {
            id: user
            width: 188; anchors.horizontalCenter: parent.horizontalCenter
            model: userModel; currentIndex: userModel.lastIndex; editable: true; Accessible.name: "User"
            onEditTextChanged: { if (password) password.clear(); root.failed = false }
        }
        TextField {
            id: password
            width: parent.width; height: 48; leftPadding: 18; rightPadding: 49
            echoMode: TextInput.Password; color: "white"; font.pixelSize: 16
            placeholderText: "Password"; placeholderTextColor: "#c0caf5"; Accessible.name: "Password"
            onAccepted: root.login()
            background: Rectangle { radius: 24; color: "#cc1b1e2d"; border.width: 2; border.color: root.failed ? "#f7768e" : password.activeFocus ? "#7aa2f7" : "#565f89" }
            Action {
                anchors.right: parent.right; anchors.rightMargin: 5; anchors.verticalCenter: parent.verticalCenter
                width: 38; padding: 0; text: "→"; Accessible.name: "Sign in"; onClicked: root.login()
            }
        }
        Caption {
            width: parent.width; font.pixelSize: 14
            text: root.failed ? "Sign-in failed. Try again." : root.waiting ? "Signing in…" : keyboard.capsLock ? "Caps Lock is on" : sessions.count === 0 ? "No session available" : ""
        }
    }
    RowLayout {
        visible: primaryScreen
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right; margins: 18 }
        spacing: 8
        Picker { id: sessions; Layout.preferredWidth: Math.min(330, root.width * 0.48); model: sessionModel; currentIndex: Math.max(0, sessionModel.lastIndex); Accessible.name: "Desktop session" }
        Item { Layout.fillWidth: true }
        Repeater {
            model: ["Restart", "Power off"]
            Action {
                required property string modelData
                visible: modelData === "Restart" ? sddm.canReboot : sddm.canPowerOff
                text: root.confirm === modelData ? "Confirm " + modelData.toLowerCase() : modelData
                onClicked: {
                    if (root.confirm !== modelData) { root.confirm = modelData; cancelPower.restart(); return }
                    if (modelData === "Restart") sddm.reboot()
                    else sddm.powerOff()
                }
            }
        }
    }
    Component.onCompleted: {
        if (!primaryScreen) return
        if (!user.editText && userModel.lastUser) user.editText = userModel.lastUser
        if (user.editText) password.forceActiveFocus()
        else user.forceActiveFocus()
    }
}
