import QtQuick
import QtQuick.Controls.Basic
import Jellyflix
import "Util.js" as Util

/// The bar along the bottom while music plays.
Rectangle {
    id: bar
    objectName: "miniPlayer"
    height: 76; color: "#f2101010"
    Rectangle { width: parent.width; height: 1; color: Theme.line }
    MouseArea { anchors.fill: parent }   // clicks on the bar don't reach the page under it
    Column {
        x: 16; anchors.verticalCenter: parent.verticalCenter; width: parent.width * 0.26; spacing: 3
        Text { width: parent.width; elide: Text.ElideRight; color: "white"; font.pixelSize: 14; font.bold: true; text: Music.current ? Music.current.Name : "" }
        Text { width: parent.width; elide: Text.ElideRight; color: Theme.muted; font.pixelSize: 12; text: Music.artist }
    }
    Row {
        id: buttons
        x: parent.width * 0.28; anchors.verticalCenter: parent.verticalCenter; spacing: 8
        Btn { small: true; text: "⏮"; onClicked: Music.previous() }
        Btn { small: true; glyph: Music.playing ? "" : "play"; text: Music.playing ? "⏸" : ""; onClicked: Music.toggle() }
        Btn { small: true; text: "⏭"; onClicked: Music.next() }
    }
    Text { id: now; anchors.left: buttons.right; anchors.leftMargin: 16; anchors.verticalCenter: parent.verticalCenter; color: Theme.muted; font.pixelSize: 12; text: Util.clock(Nav.video ? Nav.video.position : 0) }
    Slider {
        id: seek
        anchors.left: now.right; anchors.right: length.left; anchors.margins: 10; anchors.verticalCenter: parent.verticalCenter
        from: 0; to: Math.max(1, Nav.video ? Nav.video.duration : 1)
        value: pressed ? value : (Nav.video ? Nav.video.position : 0)
        onMoved: Nav.video.seek(value)
    }
    Text { id: length; anchors.right: stop.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; color: Theme.muted; font.pixelSize: 12; text: Util.clock(Nav.video ? Nav.video.duration : 0) }
    Btn { id: stop; anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; small: true; text: "✕"; onClicked: Music.stop() }
}
