import QtQuick
import Jellyflix

/// What has been downloaded to this computer, and what is still on its way.
PageBase {
    id: page
    objectName: "downloads"
    readonly property var entries: { Downloads.version; return Downloads.mine().slice() }
    // rows are only made again when something is added or taken away: remaking them on every bit of progress loses clicks
    readonly property string ids: entries.map(e => e.id).join()
    function size(b) { return b > 1e9 ? (b / 1e9).toFixed(1) + " GB" : Math.round(b / 1e6) + " MB" }
    // what the line under a title says: how big, or how far along, and whether it is a smaller copy
    function status(e) {
        var smaller = e.quality && e.quality !== "original" ? " · " + e.quality + "p" : ""
        if (e.error) return e.error
        if (e.done) return size(e.total || e.got) + smaller
        if (e.got > 0) return size(e.got) + (e.total > 0 ? " of " + (smaller ? "about " : "") + size(Math.max(e.got, e.total)) : "") + smaller
        return (smaller && Downloads.fetching === Downloads.key(e) ? "Converting…" : "Waiting…") + smaller
    }
    Text { text: "Downloads"; color: "white"; font.pixelSize: 32; font.bold: true; bottomPadding: 16 }
    Text { visible: page.entries.length === 0; width: parent.width; wrapMode: Text.Wrap; color: Theme.muted; font.pixelSize: 18
        text: "Nothing downloaded. Use Download on a title's page, or right-click a poster." }
    Repeater {
        model: page.ids === "" ? [] : page.ids.split(",")
        delegate: Item {
            width: parent.width; height: 68
            readonly property var e: { Downloads.version; return Object.assign({ item: {}, error: "", got: 0, total: 0 }, Downloads.entry(modelData)) }
            Text { x: 10; y: 12; width: parent.width - 260; elide: Text.ElideRight; color: "white"; font.pixelSize: 15; font.bold: true
                text: e.item.Type === "Episode" ? (e.item.SeriesName || "") + " · " + Theme.episodeLine(e.item.ParentIndexNumber, e.item.IndexNumber, e.item.Name) : e.item.Name }
            Text { x: 10; y: 36; color: e.error ? "#ff6b6b" : Theme.muted; font.pixelSize: 13
                text: (Downloads.version, page.status(e)) }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                Btn { small: true; primary: true; glyph: "play"; text: "Play"; visible: e.done; onClicked: Nav.play(e.item, e.position > 5 ? { resumeAt: e.position } : {}) }
                Btn { objectName: "downloadRetry"; small: true; text: "Try again"; visible: e.error !== ""; onClicked: Downloads.retry(e) }
                Btn { objectName: "downloadRemove"; small: true; text: e.done ? "Delete" : "Cancel"; onClicked: Downloads.remove(e) }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
            Rectangle { visible: !e.done && e.total > 0; anchors.bottom: parent.bottom; height: 3; color: Theme.accent; width: parent.width * Math.min(1, e.got / Math.max(1, e.total)) }
        }
    }
}
