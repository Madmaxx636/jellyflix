import QtQuick
import QtQuick.Controls.Basic
import Jellyflix

/// A sortable, filterable grid that loads more as you scroll (movies, shows, a library, a genre, My List, a person's titles...).
PageBase {
    id: page
    objectName: "browse"
    property string title
    property var base: ({ types: ["Movie", "Series"] })    // {parentId, types, personId}
    property var lockedFilters: []
    property string lockedGenre: ""
    property bool genreScope: false
    property var genreTypes: ["Movie", "Series"]
    property bool typeSwitch: false
    property bool hideFilter: false
    property string defaultSort: "name"
    property string empty: "Nothing here yet."
    property bool dropUnfavorited: false
    property Component header: null

    property string sort: defaultSort
    property string genre: lockedGenre
    property string filter: "all"
    property string kind: "all"
    property var items: []
    property int total: -1
    property bool loading: false
    property string error: ""
    property var genreList: []
    property string decade: ""
    property string rating: ""
    property string resolution: ""
    property string letter: ""
    property var values: ({ years: [], ratings: [] })
    readonly property bool byName: sort === "name" || sort === "name-desc"
    readonly property var decades: { var seen = {}; values.years.forEach(y => seen[Math.floor(y / 10) * 10] = true); return Object.keys(seen).sort().reverse() }
    property int serial: 0
    readonly property var sorts: [
        { value: "name", label: "Name (A–Z)", by: "SortName", order: "Ascending" }, { value: "name-desc", label: "Name (Z–A)", by: "SortName", order: "Descending" },
        { value: "added", label: "Recently added", by: "DateCreated", order: "Descending" }, { value: "released", label: "Release date", by: "PremiereDate", order: "Descending" },
        { value: "rating", label: "Rating", by: "CommunityRating", order: "Descending" }, { value: "random", label: "Shuffle", by: "Random", order: "Ascending" }
    ]

    function query(start) {
        var s = sorts.find(x => x.value === sort) || sorts[0]
        var types = typeSwitch && kind !== "all" ? [kind === "movies" ? "Movie" : "Series"] : base.types
        var filters = lockedFilters.slice()
        if (filter === "unplayed") filters.push("IsUnplayed"); else if (filter === "played") filters.push("IsPlayed"); else if (filter === "fav") filters.push("IsFavorite")
        var q = { parentId: base.parentId, types: types, genres: genre ? [genre] : [], filters: filters, sortBy: s.by, sortOrder: s.order, start: start, limit: s.by === "Random" ? 60 : 48, lean: true }
        if (base.personId) q.personId = base.personId
        if (decade) q.years = values.years.filter(y => Math.floor(y / 10) * 10 === Number(decade))
        q.rating = rating; q.resolution = resolution
        if (byName) q.letter = letter
        return q
    }
    function reload() { serial++; loading = false; items = []; total = -1; error = ""; more() }   // (an answer still on its way is for the old list and is ignored)
    function more() {
        if (loading) return
        if (total >= 0 && items.length >= total) return
        if (sort === "random" && items.length > 0) return
        loading = true
        var mine = serial, start = items.length
        Api.items(query(start), function (r) {
            if (mine !== serial) return
            loading = false
            if (r.error) { error = r.error; return }
            if (start === 0) total = r.total
            items = items.concat(r.items)
        })
    }
    Component.onCompleted: {
        reload()
        if (!hideFilter && !base.personId) Api.filterValues({ types: base.types, parentId: base.parentId }, v => values = v)
        if (genreScope) Api.genres({ types: genreTypes, parentId: base.parentId }, r => genreList = r)
    }
    Connections { target: Flags; function onVersionChanged() { if (page.dropUnfavorited) page.items = page.items.filter(i => Flags.fav(i)) } }
    onContentYChanged: if (contentY + height > contentHeight - 900) more()

    Item {
        width: parent.width; height: head.height + 16
        Flow {
            id: head
            width: parent.width; spacing: 20
            Text {
                text: Theme.hbo ? page.title.toUpperCase() : page.title; color: "white"
                font.pixelSize: Theme.hbo ? 26 : 32; font.weight: Theme.hbo ? Font.Light : Font.Bold; font.letterSpacing: Theme.hbo ? 4 : 0
                height: 40; verticalAlignment: Text.AlignVCenter
            }
            Flow {
                width: head.width; spacing: 14
                Select { objectName: "decade"; visible: page.decades.length > 1; value: page.decade; onPicked: v => { page.decade = v; page.reload() }
                    options: [{ value: "", label: "Any year" }].concat(page.decades.map(d => ({ value: d, label: d + "s" }))) }
                Select { objectName: "rating"; visible: page.values.ratings.length > 1; value: page.rating; onPicked: v => { page.rating = v; page.reload() }
                    options: [{ value: "", label: "Any rating" }].concat(page.values.ratings.map(r => ({ value: r, label: r }))) }
                Select { objectName: "resolution"; visible: !page.hideFilter; value: page.resolution; onPicked: v => { page.resolution = v; page.reload() }
                    options: [{ value: "", label: "Any quality" }, { value: "4k", label: "4K" }, { value: "hd", label: "HD" }, { value: "sd", label: "Standard definition" }] }
                Row { visible: page.genreScope && page.lockedGenre === ""; spacing: 8
                    Text { text: Theme.words.genres; color: Theme.muted; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                    Select { options: [{ value: "", label: "All genres" }].concat(page.genreList.map(g => ({ value: g, label: g }))); value: page.genre; onPicked: v => { page.genre = v; page.reload() } } }
                Seg { visible: page.typeSwitch; options: [{ value: "all", label: "All" }, { value: "movies", label: "Movies" }, { value: "shows", label: "Shows" }]; value: page.kind; onPicked: v => { page.kind = v; page.reload() } }
                Row { visible: !page.hideFilter; spacing: 8
                    Text { text: "Show"; color: Theme.muted; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                    Select { options: [{ value: "all", label: "Everything" }, { value: "unplayed", label: "Unwatched" }, { value: "played", label: "Watched" }, { value: "fav", label: "In " + Theme.words.myList }]; value: page.filter; onPicked: v => { page.filter = v; page.reload() } } }
                Row { spacing: 8
                    Text { text: "Sort"; color: Theme.muted; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                    Select { options: page.sorts.map(s => ({ value: s.value, label: s.label })); value: page.sort; onPicked: v => { page.sort = v; page.reload() } } }
            }
        }
    }
    Loader { width: parent.width; sourceComponent: page.header }
    Flow {
        visible: page.byName && !page.base.personId && (page.total > 30 || page.letter !== "")
        width: parent.width; spacing: 2; bottomPadding: 4
        Repeater {
            model: ["All", "#"].concat("ABCDEFGHIJKLMNOPQRSTUVWXYZ".split(""))
            delegate: Rectangle {
                readonly property bool on: page.letter === (modelData === "All" ? "" : modelData)
                width: modelData === "All" ? 40 : 26; height: 28; radius: 4; color: on ? Theme.accent : (hit.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : "transparent")
                Text { anchors.centerIn: parent; text: modelData; color: on ? Theme.onAccent : Theme.muted; font.pixelSize: 13; font.bold: true }
                Press { id: hit; anchors.fill: parent; hoverEnabled: true; onClicked: { page.letter = modelData === "All" ? "" : modelData; page.reload() } }
            }
        }
    }

    Column {
        visible: page.error !== ""
        width: Math.min(640, parent.width); spacing: 8; topPadding: 30
        Text { width: parent.width; wrapMode: Text.Wrap; color: "#ff6b6b"; font.pixelSize: 16; text: "Couldn't load this list: " + page.error }
        Btn { text: "Try again"; onClicked: page.reload() }
    }
    Flow {
        id: grid
        width: parent.width; spacing: 12; topPadding: 10
        // placeholders until the first page arrives
        Repeater { model: page.items.length === 0 && page.loading ? 16 : 0
            delegate: Shimmer { width: Theme.landscape ? Theme.cardWideW : Theme.cardW; height: Theme.landscape ? Theme.cardWideW * 9 / 16 : Theme.cardW * 1.5 } }
        Repeater {
            model: page.items
            delegate: Item {
                id: cell
                width: (Theme.landscape ? Theme.cardWideW : Theme.cardW); height: (Theme.landscape ? Theme.cardWideW * 9 / 16 : Theme.cardW * 1.5) + 18
                // only the cards on (or near) the screen are built: hundreds of live cards with pictures made scrolling sticky
                readonly property bool near: { var top = cell.mapToItem(page.contentItem, 0, 0).y + 0 * y; var d = top - page.contentY; return d > -900 && d < page.height + 900 }
                Loader { active: cell.near; sourceComponent: Card { item: modelData } }
            }
        }
    }
    Text { visible: !page.loading && page.error === "" && page.items.length === 0 && page.total === 0; topPadding: 30; text: page.empty; color: Theme.muted; font.pixelSize: 18 }
    Text { visible: page.loading && page.items.length > 0; topPadding: 16; text: "Loading…"; color: Theme.muted; font.pixelSize: 14 }
    Text { visible: !page.loading && page.total > 0; topPadding: 16; text: page.total + (page.total === 1 ? " title" : " titles"); color: Theme.muted; font.pixelSize: 14 }
}
