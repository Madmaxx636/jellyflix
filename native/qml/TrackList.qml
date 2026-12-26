import QtQuick
import Jellyflix
import "Util.js" as Util

/// Songs in a list. Clicking one plays the list from there.
Column {
    id: list
    property var tracks: []
    property bool numbered: false
    width: parent ? parent.width : 600
    Repeater {
        model: list.tracks
        delegate: Item {
            width: list.width; height: 46
            readonly property bool current: !!Music.current && Music.current.Id === modelData.Id
            Rectangle { anchors.fill: parent; radius: 4; color: row.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent" }
            Text { x: 10; width: 34; anchors.verticalCenter: parent.verticalCenter; text: list.numbered ? (modelData.IndexNumber || index + 1) : index + 1; color: Theme.muted; font.pixelSize: 14 }
            Text { x: 52; width: parent.width * 0.45; anchors.verticalCenter: parent.verticalCenter; text: modelData.Name; elide: Text.ElideRight; font.pixelSize: 15; color: parent.current ? Theme.accent : "white" }
            Text { x: parent.width * 0.55; width: parent.width * 0.45 - 190; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; color: Theme.muted; font.pixelSize: 13
                text: modelData.Artists && modelData.Artists.length ? modelData.Artists.join(", ") : (modelData.AlbumArtist || "") }
            Text { anchors.right: add.left; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; text: modelData.RunTimeTicks ? Util.clock(modelData.RunTimeTicks / 1e7) : ""; color: Theme.muted; font.pixelSize: 13 }
            Press { id: row; anchors.fill: parent; hoverEnabled: true; onClicked: Music.play(list.tracks, index, false) }
            Btn { id: add; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; small: true; text: "+"; onClicked: Music.add([modelData]) }
        }
    }
}
