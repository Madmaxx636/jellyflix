import QtQuick

/// Something you can click, and can also reach and use with the keyboard (arrows or Tab to it, then Enter).
MouseArea {
    id: press
    cursorShape: Qt.PointingHandCursor
    activeFocusOnTab: visible && enabled
    Keys.onReturnPressed: press.clicked(null)
    Keys.onEnterPressed: press.clicked(null)
    Keys.onSpacePressed: press.clicked(null)
    Rectangle { anchors.fill: parent; color: "transparent"; border.color: "white"; border.width: 2; radius: 4; visible: press.activeFocus }
}
