import QtQuick
import QtQuick.Controls
import QtQuick.Effects

Item {
    id: root
    width: 1920
    height: 1080

    property date now: new Date()
    property int currentUserIndex: (typeof userModel !== "undefined" && userModel.lastIndex >= 0) ? userModel.lastIndex : 0
    property int currentSessionIndex: (typeof sessionModel !== "undefined" && sessionModel.lastIndex >= 0) ? sessionModel.lastIndex : 0
    property string currentUserName: (typeof userModel !== "undefined" && userModel.lastUser) ? userModel.lastUser : ""
    property string currentSessionName: "Hyprland"
    property bool authenticating: false
    property bool authFailed: false
    property int failAttempts: 0
    property bool sessionMenuOpen: false

    readonly property string fontFamily: (typeof config !== "undefined" && config.font) ? config.font : "JetBrainsMono Nerd Font"
    readonly property var enLocale: Qt.locale("en_US")

    // Dynamic HyprArc theme palette (read from theme.conf, Moss defaults)
    readonly property color colBg0:    (typeof config !== "undefined" && config.bg0)    ? config.bg0    : "#2b3330"
    readonly property color colBg1:    (typeof config !== "undefined" && config.bg1)    ? config.bg1    : "#36403c"
    readonly property color colBg2:    (typeof config !== "undefined" && config.bg2)    ? config.bg2    : "#404c47"
    readonly property color colBorder: (typeof config !== "undefined" && config.border) ? config.border : "#4b5953"
    readonly property color colFg0:    (typeof config !== "undefined" && config.fg0)    ? config.fg0    : "#e3e5dc"
    readonly property color colFg1:    (typeof config !== "undefined" && config.fg1)    ? config.fg1    : "#f2f4ec"
    readonly property color colAccent: (typeof config !== "undefined" && config.accent) ? config.accent : "#9cc5a1"
    readonly property color colGreen:  (typeof config !== "undefined" && config.green)  ? config.green  : "#9cc5a1"
    readonly property color colRed:    (typeof config !== "undefined" && config.red)    ? config.red    : "#d98284"
    readonly property color colYellow: (typeof config !== "undefined" && config.yellow) ? config.yellow : "#e5cb90"

    function syncUserName() {
        var item = userRepeater.itemAt(currentUserIndex)
        if (item && item.userName) {
            currentUserName = item.userName
        } else if (typeof userModel !== "undefined" && userModel.lastUser) {
            currentUserName = userModel.lastUser
        }
    }

    function syncSessionName() {
        var item = sessionRepeater.itemAt(currentSessionIndex)
        if (item && item.sessionName) {
            currentSessionName = item.sessionName
        }
    }

    onCurrentUserIndexChanged: syncUserName()
    onCurrentSessionIndexChanged: syncSessionName()

    function submitLogin() {
        if (authenticating || passwordInput.text.length === 0)
            return
        authenticating = true
        authFailed = false
        sessionMenuOpen = false
        if (typeof sddm !== "undefined") {
            sddm.login(currentUserName, passwordInput.text, currentSessionIndex)
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    Repeater {
        id: userRepeater
        model: typeof userModel !== "undefined" ? userModel : 0
        Item {
            property string userName: model.name || ""
            Component.onCompleted: {
                if (index === root.currentUserIndex && userName)
                    root.currentUserName = userName
            }
        }
    }

    Repeater {
        id: sessionRepeater
        model: typeof sessionModel !== "undefined" ? sessionModel : 0
        Item {
            property string sessionName: model.name || ""
            Component.onCompleted: {
                if (index === root.currentSessionIndex && sessionName)
                    root.currentSessionName = sessionName
            }
        }
    }

    Connections {
        target: typeof sddm !== "undefined" ? sddm : null
        function onLoginFailed() {
            root.authenticating = false
            root.authFailed = true
            root.failAttempts += 1
            passwordInput.text = ""
            passwordInput.forceActiveFocus()
        }
        function onLoginSucceeded() {
            root.authenticating = false
            root.authFailed = false
        }
    }

    // Solid theme fallback background
    Rectangle {
        anchors.fill: parent
        color: root.colBg0
    }

    // Live wallpaper + real-time blur (matches Hyprlock)
    Image {
        id: bgImage
        anchors.fill: parent
        source: (typeof config !== "undefined" && config.background) ? ("file://" + config.background) : ""
        fillMode: Image.PreserveAspectCrop
        smooth: true
        asynchronous: false
        visible: false
    }

    MultiEffect {
        source: bgImage
        anchors.fill: bgImage
        blurEnabled: true
        blurMax: 32
        blur: 0.65
        brightness: -0.14
        visible: bgImage.status === Image.Ready
    }

    // Dismiss session popup on outside click
    MouseArea {
        anchors.fill: parent
        onClicked: {
            root.sessionMenuOpen = false
            passwordInput.forceActiveFocus()
        }
    }

    // Clock shadow + Clock
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -148
        text: Qt.formatDateTime(root.now, "HH:mm")
        color: Qt.rgba(0, 0, 0, 0.38)
        font.family: root.fontFamily
        font.pixelSize: 76
        font.bold: true
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -150
        text: Qt.formatDateTime(root.now, "HH:mm")
        color: root.colFg1
        font.family: root.fontFamily
        font.pixelSize: 76
        font.bold: true
    }

    // Date
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -75
        text: root.enLocale.toString(root.now, "dddd, MMMM dd")
        color: Qt.rgba(root.colAccent.r, root.colAccent.g, root.colAccent.b, 0.95)
        font.family: root.fontFamily
        font.pixelSize: 18
    }

    // Password input box
    Rectangle {
        id: inputBox
        width: 280
        height: 54
        radius: 10
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 25
        color: Qt.rgba(root.colBg1.r, root.colBg1.g, root.colBg1.b, 0.90)
        border.width: 2
        border.color: {
            if (root.authenticating)
                return root.colGreen
            if (root.authFailed)
                return root.colRed
            if (typeof keyboard !== "undefined" && keyboard.capsLock)
                return root.colYellow
            return root.colAccent
        }

        Behavior on border.color {
            ColorAnimation { duration: 150 }
        }

        Text {
            anchors.centerIn: parent
            visible: passwordInput.text.length === 0
            text: root.authFailed
                ? ("󰌾 Authentication failed (" + root.failAttempts + ")")
                : "Password..."
            color: root.authFailed ? root.colRed : Qt.rgba(root.colFg0.r, root.colFg0.g, root.colFg0.b, 0.85)
            font.family: root.fontFamily
            font.pixelSize: root.authFailed ? 13 : 14
            font.italic: true
        }

        TextInput {
            id: passwordInput
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            verticalAlignment: TextInput.AlignVCenter
            horizontalAlignment: TextInput.AlignHCenter
            echoMode: TextInput.Password
            passwordCharacter: "●"
            passwordMaskDelay: 0
            color: root.colFg0
            selectionColor: root.colAccent
            selectedTextColor: root.colBg0
            cursorVisible: false
            font.family: root.fontFamily
            font.pixelSize: 14
            font.letterSpacing: 4
            focus: true
            enabled: !root.authenticating

            onTextEdited: {
                if (root.authFailed)
                    root.authFailed = false
            }

            Keys.onReturnPressed: root.submitLogin()
            Keys.onEnterPressed: root.submitLogin()
            Keys.onEscapePressed: {
                text = ""
                root.authFailed = false
                root.sessionMenuOpen = false
            }
        }
    }

    // Bottom-center user label
    Text {
        id: userLabel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 40
        text: "󰀄  " + root.currentUserName
        color: Qt.rgba(root.colFg0.r, root.colFg0.g, root.colFg0.b, 0.85)
        font.family: root.fontFamily
        font.pixelSize: 15

        MouseArea {
            anchors.fill: parent
            cursorShape: (typeof userModel !== "undefined" && userModel.count > 1) ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: {
                if (typeof userModel !== "undefined" && userModel.count > 1) {
                    root.currentUserIndex = (root.currentUserIndex + 1) % userModel.count
                }
                passwordInput.forceActiveFocus()
            }
        }
    }

    // Minimal Session Selector (bottom-left)
    Item {
        id: sessionContainer
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 28
        anchors.bottomMargin: 28
        width: sessionPill.width
        height: sessionPill.height

        Rectangle {
            id: sessionPopup
            visible: root.sessionMenuOpen
            anchors.left: parent.left
            anchors.bottom: sessionPill.top
            anchors.bottomMargin: 8
            width: 240
            height: sessionColumn.implicitHeight + 12
            radius: 10
            color: Qt.rgba(root.colBg0.r, root.colBg0.g, root.colBg0.b, 0.96)
            border.width: 1
            border.color: root.colBorder

            Column {
                id: sessionColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 6
                spacing: 4

                Repeater {
                    model: typeof sessionModel !== "undefined" ? sessionModel : 0
                    Rectangle {
                        id: sessionOption
                        width: sessionColumn.width
                        height: 34
                        radius: 6
                        property bool isSelected: index === root.currentSessionIndex
                        property bool isHovered: optionMouse.containsMouse

                        color: isHovered ? root.colAccent : (isSelected ? root.colBg1 : "transparent")

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            elide: Text.ElideRight
                            text: model.name
                            color: sessionOption.isHovered ? root.colBg0 : (sessionOption.isSelected ? root.colAccent : root.colFg0)
                            font.family: root.fontFamily
                            font.pixelSize: 13
                            font.bold: sessionOption.isSelected || sessionOption.isHovered
                        }

                        MouseArea {
                            id: optionMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.currentSessionIndex = index
                                root.sessionMenuOpen = false
                                passwordInput.forceActiveFocus()
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            id: sessionPill
            height: 36
            width: sessionPillRow.implicitWidth + 24
            radius: 8
            color: pillMouse.containsMouse || root.sessionMenuOpen
                ? Qt.rgba(root.colBg2.r, root.colBg2.g, root.colBg2.b, 0.92)
                : Qt.rgba(root.colBg1.r, root.colBg1.g, root.colBg1.b, 0.82)
            border.width: 1
            border.color: root.sessionMenuOpen ? root.colAccent : root.colBorder

            Row {
                id: sessionPillRow
                anchors.centerIn: parent
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰍹"
                    color: root.colAccent
                    font.family: root.fontFamily
                    font.pixelSize: 14
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.currentSessionName
                    color: root.colFg0
                    font.family: root.fontFamily
                    font.pixelSize: 13
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.sessionMenuOpen ? "▴" : "▾"
                    color: Qt.rgba(root.colFg0.r, root.colFg0.g, root.colFg0.b, 0.65)
                    font.family: root.fontFamily
                    font.pixelSize: 11
                }
            }

            MouseArea {
                id: pillMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.sessionMenuOpen = !root.sessionMenuOpen
                    if (!root.sessionMenuOpen)
                        passwordInput.forceActiveFocus()
                }
            }
        }
    }

    Component.onCompleted: {
        syncUserName()
        syncSessionName()
        passwordInput.forceActiveFocus()
    }
}
