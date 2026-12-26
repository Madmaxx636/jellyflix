import QtQuick
import Jellyflix

/// What has been downloaded to this computer, and what is still on its way.
PageBase {
    id: page
    objectName: "downloads"
    readonly property var entries: { Downloads.version; return Downloads.mine().slice() }
    function size(b) { return b > 1e9 ? (b / 1e9).toFixed(1) + " GB" : Math.round(b / 1e6) + " MB" }
    Text { text: "Downloads"; color: "white"; font.pixelSize: 32; font.bold: true; bottomPadding: 16 }
    Text { visible: page.entries.length === 0; width: parent.width; wrapMode: Text.Wrap; color: Theme.muted; font.pixelSize: 18
        text: "Nothing downloaded. Use Download on a title's page, or right-click a poster." }
    Repeater {
        model: page.entries
        delegate: Item {
            width: parent.width; height: 68
            readonly property var e: modelData
            Text { x: 10; y: 12; width: parent.width - 260; elide: Text.ElideRight; color: "white"; font.pixelSize: 15; font.bold: true
                text: e.item.Type === "Episode" ? (e.item.SeriesName || "") + " · " + Theme.episodeLine(e.item.ParentIndexNumber, e.item.IndexNumber, e.item.Name) : e.item.Name }
            Text { x: 10; y: 36; color: e.error ? "#ff6b6b" : Theme.muted; font.pixelSize: 13
                text: e.error ? e.error : e.done ? page.size(e.total || e.got) : (Downloads.version, e.got > 0 ? page.size(e.got) + (e.total > 0 ? " of " + page.size(e.total) : "") : "Waiting…") }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                Btn { small: true; primary: true; glyph: "play"; text: "Play"; visible: e.done; onClicked: Nav.play(e.item, e.position > 5 ? { start: e.position } : {}) }
                Btn { small: true; text: "Try again"; visible: e.error !== ""; onClicked: Downloads.retry(e) }
                Btn { small: true; text: e.done ? "Delete" : "Cancel"; onClicked: Downloads.remove(e) }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
            Rectangle { visible: !e.done && e.total > 0; anchors.bottom: parent.bottom; height: 3; color: Theme.accent; width: (Downloads.version, parent.width * e.got / Math.max(1, e.total)) }
        }
    }
}
