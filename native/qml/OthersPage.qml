import QtQuick
import Jellyflix
import "Util.js" as Util

/// What the others on this server are watching: now, what they watch most, and what is popular with them that you haven't seen.
PageBase {
    id: page
    objectName: "others"
    Component.onCompleted: Others.refresh()
    Timer { interval: 10000; repeat: true; running: page.visible; onTriggered: Others.refresh() }

    function joinable(group) { return !!group && group.GroupId !== Sync.groupId }
    function titleOf(it) {
        if (it.Type !== "Episode" || !it.SeriesName) return it.Name
        return it.SeriesName + (it.ParentIndexNumber !== undefined && it.IndexNumber !== undefined ? " · S" + it.ParentIndexNumber + "E" + it.IndexNumber : "") + " · " + it.Name
    }
    function whereAt(e) {
        var parts = []
        if (e.item.RunTimeTicks) parts.push(Util.clock(e.position) + " of " + Util.clock(e.item.RunTimeTicks / 1e7))
        if (e.device) parts.push("on " + e.device)
        if (e.paused) parts.push("paused")
        return parts.join(" · ")
    }

    Text { text: "Others watching"; color: "white"; font.pixelSize: 32; font.bold: true; bottomPadding: 12 }
    Text {
        visible: Others.known && !Others.admin; width: Math.min(700, parent.width); wrapMode: Text.Wrap; color: Theme.muted; font.pixelSize: 14; bottomPadding: 18
        text: "Jellyfin only tells administrator accounts what other people watch. Watch together groups are open to everyone and show up here: someone who is watching opens one with “Let others join” in the player."
    }
    Text { visible: Others.admin; width: parent.width; wrapMode: Text.Wrap; color: Theme.muted; font.pixelSize: 13; bottomPadding: 14; text: "Adult titles, and accounts hidden from the server's sign-in screen, are left out." }
    LoadError { message: Others.error; what: "who is watching" }
    Text { visible: Others.admin && Others.loaded && Others.now.length === 0 && Others.error === ""; color: Theme.muted; font.pixelSize: 15; bottomPadding: 18; text: "Nobody else is watching anything right now." }

    // (counted, not listed, so a button keeps the keyboard when the positions are refreshed)
    Repeater {
        model: Others.now.length
        delegate: Item {
            id: entry
            readonly property var e: Others.now[index] || null
            width: parent ? parent.width : 800
            height: e ? Math.max(picture.height, words.height) + 22 : 0
            Rectangle {
                id: picture
                width: Math.min(192, entry.width * 0.34); height: width * 9 / 16; radius: Theme.radius; color: Theme.card; clip: true
                Image { anchors.fill: parent; source: entry.e ? Api.thumb(entry.e.item, 384) : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                Rectangle {
                    visible: !!entry.e && entry.e.item.RunTimeTicks > 0
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 4; color: Qt.rgba(0, 0, 0, 0.6)
                    Rectangle { height: parent.height; width: visible && entry.e ? parent.width * Math.min(1, entry.e.position * 1e7 / entry.e.item.RunTimeTicks) : 0; color: Theme.accent }
                }
                Press { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Nav.openTitle(entry.e.item) }
            }
            Column {
                id: words
                x: picture.width + 18; width: entry.width - x; spacing: 5
                Text { text: entry.e ? entry.e.userName + " is watching" : ""; color: Theme.muted; font.pixelSize: 13 }
                Text { width: parent.width; elide: Text.ElideRight; text: entry.e ? page.titleOf(entry.e.item) : ""; color: "white"; font.pixelSize: 18; font.bold: true }
                Text { width: parent.width; elide: Text.ElideRight; text: entry.e ? page.whereAt(entry.e) : ""; color: Theme.muted; font.pixelSize: 13 }
                Flow {
                    width: parent.width; spacing: 8; topPadding: 4
                    Btn { objectName: "joinThem"; small: true; primary: true; visible: !!entry.e && page.joinable(entry.e.group); text: "Join"; onClicked: Sync.join(entry.e.group.GroupId) }
                    Btn { objectName: "fromThere"; small: true; visible: !!entry.e && entry.e.position > 1 && entry.e.item.Type !== "TvChannel"; text: "Watch from " + (entry.e ? Util.clock(entry.e.position) : ""); onClicked: Nav.play(entry.e.item, { start: entry.e.position }) }
                    Btn { small: true; text: entry.e && entry.e.item.Type === "TvChannel" ? "Watch this channel" : "Watch from the start"; onClicked: Nav.play(entry.e.item, { start: 0 }) }
                    Btn { small: true; text: "Details"; onClicked: Nav.openTitle(entry.e.item) }
                }
            }
        }
    }

    Text { visible: Others.openGroups.length > 0; text: "Watching together"; color: "white"; font.pixelSize: 21; font.weight: Font.DemiBold; topPadding: 6; bottomPadding: 8 }
    Repeater {
        model: Others.openGroups.length
        delegate: Item {
            id: group
            readonly property var g: Others.openGroups[index] || null
            width: parent ? Math.min(700, parent.width) : 700; height: 52
            Column {
                anchors.verticalCenter: parent.verticalCenter; width: parent.width - 90
                Text { width: parent.width; elide: Text.ElideRight; text: group.g ? group.g.GroupName : ""; color: "white"; font.pixelSize: 15; font.bold: true }
                Text { width: parent.width; elide: Text.ElideRight; text: group.g ? (group.g.Participants || []).join(", ") : ""; color: Theme.muted; font.pixelSize: 12 }
            }
            Btn { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; small: true; visible: page.joinable(group.g); text: "Join"; onClicked: Sync.join(group.g.GroupId) }
        }
    }
    Text { visible: Others.known && !Others.admin && Others.loaded && Others.openGroups.length === 0; color: Theme.muted; font.pixelSize: 15; text: "No groups are open right now." }

    Text { visible: Others.gathering && Others.people.length === 0; topPadding: 12; color: Theme.muted; font.pixelSize: 15; text: "Looking through what people have watched…" }
    MediaRow { title: "Popular with others"; items: Others.popular; padded: true; width: parent.width }
    Repeater {
        model: Others.people
        delegate: MediaRow { title: modelData.name + "’s most watched"; items: modelData.titles; padded: true }
    }
}
