import QtQuick
import Jellyflix

/// One album: its songs, or one artist: their albums.
PageBase {
    id: page
    objectName: "album"
    property string itemId
    property string name
    property bool artist: false
    property var albums: []
    property var tracks: []
    property bool loaded: false
    property string error: ""
    Component.onCompleted: {
        var q = artist ? { types: ["Audio"], albumArtistIds: [itemId], sortBy: "Album,ParentIndexNumber,IndexNumber", limit: 500 }
                       : { parentId: itemId, types: ["Audio"], sortBy: "ParentIndexNumber,IndexNumber,SortName" }
        Api.items(q, r => { tracks = r.items; error = r.error || ""; loaded = true })
        if (artist) Api.items({ types: ["MusicAlbum"], albumArtistIds: [itemId], sortBy: "ProductionYear,SortName", sortOrder: "Descending" }, r => albums = r.items)
    }
    Row {
        spacing: 24; bottomPadding: 22
        Image { visible: !page.artist && status === Image.Ready; width: 200; height: 200; fillMode: Image.PreserveAspectCrop; asynchronous: true; source: page.artist ? "" : Api.image(page.itemId, "", 400) }
        Column {
            spacing: 10; anchors.verticalCenter: parent.verticalCenter
            Text { text: page.name; color: "white"; font.pixelSize: 34; font.bold: true }
            Text { visible: page.loaded; text: page.tracks.length + (page.tracks.length === 1 ? " song" : " songs"); color: Theme.muted; font.pixelSize: 14 }
            Row {
                spacing: 10
                Btn { objectName: "playAlbum"; primary: true; glyph: "play"; text: "Play"; enabled: page.tracks.length > 0; onClicked: Music.play(page.tracks, 0, false) }
                Btn { text: "Shuffle"; enabled: page.tracks.length > 0; onClicked: Music.play(page.tracks, 0, true) }
                Btn { text: "Add to queue"; enabled: page.tracks.length > 0; onClicked: Music.add(page.tracks) }
            }
        }
    }
    LoadError { message: page.error; what: "these songs" }
    Flow { visible: page.artist; width: parent.width; spacing: 18; bottomPadding: 24
        Repeater { model: page.albums; delegate: AlbumTile { item: modelData } } }
    TrackList { tracks: page.tracks; numbered: !page.artist }
}
