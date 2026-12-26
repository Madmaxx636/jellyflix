import QtQuick
import Jellyflix

/// A music library: its albums, artists and songs.
PageBase {
    id: page
    objectName: "music"
    property var view
    property string tab: "albums"
    property var items: []
    property int total: -1
    property bool loading: false
    property string error: ""
    property int serial: 0
    function reload() { serial++; loading = false; items = []; total = -1; error = ""; more() }
    function more() {
        if (loading || (total >= 0 && items.length >= total)) return
        loading = true
        var mine = serial, start = items.length
        var done = function (r) {
            if (mine !== serial) return
            loading = false
            if (r.error) { error = r.error; return }
            if (start === 0) total = r.total
            items = items.concat(r.items)
        }
        if (tab === "artists") Api.artists(view.Id, start, 60, done)
        else Api.items({ parentId: view.Id, types: [tab === "albums" ? "MusicAlbum" : "Audio"], sortBy: tab === "albums" ? "SortName" : "Album,ParentIndexNumber,IndexNumber,SortName", start: start, limit: 100 }, done)
    }
    Component.onCompleted: reload()
    onContentYChanged: if (contentY + height > contentHeight - 900) more()

    Text { text: page.view ? page.view.Name : ""; color: "white"; font.pixelSize: 32; font.bold: true; bottomPadding: 14 }
    Row {
        spacing: 14
        Seg { options: [{ value: "albums", label: "Albums" }, { value: "artists", label: "Artists" }, { value: "songs", label: "Songs" }]; value: page.tab; onPicked: v => { page.tab = v; page.reload() } }
        Btn { small: true; visible: page.tab === "songs" && page.items.length > 0; text: "Shuffle"; onClicked: Music.play(page.items, 0, true) }
    }
    Item { width: 1; height: 18 }
    LoadError { message: page.error; what: "your music" }
    Flow {
        visible: page.tab !== "songs"; width: parent.width; spacing: 18
        Repeater { model: page.tab !== "songs" ? page.items : []; delegate: AlbumTile { item: modelData } }
    }
    TrackList { visible: page.tab === "songs"; tracks: page.tab === "songs" ? page.items : [] }
    Text { visible: !page.loading && page.error === "" && page.total === 0; text: "Nothing here yet."; color: Theme.muted; font.pixelSize: 18 }
    Text { visible: page.loading; text: "Loading…"; color: Theme.muted; font.pixelSize: 14 }
}
