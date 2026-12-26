import QtQuick
import Jellyflix

/// An album or artist: a square (round for artists) picture with the name under it.
Item {
    id: tile
    property var item
    readonly property bool artist: !!item && item.Type === "MusicArtist"
    width: 180; height: 234
    Rectangle {
        width: 180; height: 180; radius: tile.artist ? 90 : Theme.radius; color: Theme.card; clip: true
        border.width: hit.containsMouse ? 2 : 0; border.color: "white"
        Text { anchors.centerIn: parent; width: parent.width - 20; visible: art.status !== Image.Ready; text: tile.item ? tile.item.Name : ""; color: Theme.muted; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter }
        Avatar { anchors.fill: parent; visible: tile.artist && art.status === Image.Ready; round: true; name: tile.item ? tile.item.Name : ""; url: art.source }
        Image { id: art; anchors.fill: parent; anchors.margins: 0; visible: !tile.artist && status === Image.Ready; asynchronous: true; fillMode: Image.PreserveAspectCrop; sourceSize.width: 360
            source: tile.item && tile.item.ImageTags && tile.item.ImageTags.Primary ? Api.image(tile.item.Id, tile.item.ImageTags.Primary, 360) : "" }
    }
    Text { y: 188; width: 180; text: tile.item ? tile.item.Name : ""; color: "white"; font.pixelSize: 14; font.bold: true; elide: Text.ElideRight; horizontalAlignment: tile.artist ? Text.AlignHCenter : Text.AlignLeft }
    Text { y: 208; width: 180; visible: !tile.artist; text: tile.item ? (tile.item.AlbumArtist || "") : ""; color: Theme.muted; font.pixelSize: 12; elide: Text.ElideRight }
    Press { id: hit; anchors.fill: parent; hoverEnabled: true; onClicked: Nav.navigate(tile.artist ? "artist" : "album", { id: tile.item.Id, name: tile.item.Name }) }
}
