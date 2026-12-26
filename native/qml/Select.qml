import QtQuick
import QtQuick.Controls.Basic
import Jellyflix

/// A drop-down: shows the chosen option, opens a list. `options` is [{value, label}].
Item {
    id: sel
    property var options: []
    property var value
    property string label: ""
    signal picked(var value)
    implicitWidth: Math.max(140, text.implicitWidth + 44)
    implicitHeight: 36
    width: implicitWidth; height: implicitHeight
    readonly property string current: { var o = options.find(x => x.value === value); return o ? o.label : "" }
    activeFocusOnTab: true
    TextMetrics { id: measure; font.pixelSize: 14; font.bold: true }
    property real widest: 0
    function remeasure() { var w = 0; for (var i = 0; i < options.length; i++) { measure.text = options[i].label; w = Math.max(w, measure.advanceWidth) } widest = w }
    onOptionsChanged: remeasure()
    Component.onCompleted: remeasure()

    Rectangle {
        anchors.fill: parent; radius: Theme.btnRadius; color: Theme.surface; border.width: sel.activeFocus || pop.opened ? 2 : 1
        border.color: sel.activeFocus || pop.opened ? Theme.accent : Theme.line
    }
    Text { id: text; anchors.verticalCenter: parent.verticalCenter; x: 12; width: parent.width - 36; text: sel.current; color: "white"; font.pixelSize: 14; elide: Text.ElideRight }
    Icon { anchors.verticalCenter: parent.verticalCenter; anchors.right: parent.right; anchors.rightMargin: 10; name: "chevron"; size: 14; color: Theme.muted }
    MouseArea { objectName: "open"; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pop.opened ? pop.close() : pop.open() }
    Keys.onReturnPressed: pop.open()
    Keys.onEnterPressed: pop.open()
    Keys.onSpacePressed: pop.open()

    Popup {
        id: pop
        focus: true   // the arrows move in the list, not on the page behind it
        y: sel.height + 4
        onAboutToShow: list.currentIndex = Math.max(0, sel.options.findIndex(x => x.value === sel.value))
        onOpened: { list.forceActiveFocus(); list.positionViewAtIndex(list.currentIndex, ListView.Contain) }
        width: Math.max(sel.width, sel.widest + 36)   // measured from the labels, not from the list: the list's own width follows this one
        height: Math.min(360, list.contentHeight + 12)
        padding: 6
        background: Rectangle { color: "#f2080808"; radius: Theme.radius; border.color: Theme.line }
        contentItem: ListView {
            id: list
            focus: true; clip: true; model: sel.options
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
            function choose() { var o = sel.options[currentIndex]; pop.close(); if (o) sel.picked(o.value) }
            Keys.onReturnPressed: choose()
            Keys.onEnterPressed: choose()
            Keys.onSpacePressed: choose()
            delegate: Rectangle {
                width: ListView.view.width; height: 34; color: hover.containsMouse || (ListView.isCurrentItem && ListView.view.activeFocus) ? Qt.rgba(1, 1, 1, 0.1) : "transparent"
                Text { anchors.verticalCenter: parent.verticalCenter; x: 10; text: modelData.label; color: modelData.value === sel.value ? Theme.accent : "#ddd"; font.pixelSize: 14; font.bold: modelData.value === sel.value }
                MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { sel.picked(modelData.value); pop.close() } }
            }
        }
    }
}
