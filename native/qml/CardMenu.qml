import QtQuick
import QtQuick.Controls.Basic
import Jellyflix

/// What you can do with a title without opening it (right-click or hold a card).
Menu {
    id: menu
    property var forItem
    readonly property bool isSeen: { Flags.version; return forItem ? Flags.played(forItem) : false }
    readonly property bool inList: { Flags.version; return forItem ? Flags.fav(forItem) : false }
    width: 230; padding: 6
    background: Rectangle { color: "#f5101010"; border.color: Theme.line; radius: Theme.radius }
    delegate: MenuItem {
        id: entry
        implicitHeight: visible ? 36 : 0
        contentItem: Text { text: entry.text; color: "#eee"; font.pixelSize: 14; verticalAlignment: Text.AlignVCenter; leftPadding: 6 }
        background: Rectangle { color: entry.highlighted ? Qt.rgba(1, 1, 1, 0.12) : "transparent"; radius: 4 }
    }
    Action { text: menu.forItem && (menu.forItem.Type === "Series" || menu.forItem.Type === "BoxSet") ? "Play all" : "Play"; onTriggered: { if (menu.forItem.Type === "Series" || menu.forItem.Type === "BoxSet") Queue.playAll(menu.forItem, false); else Nav.play(menu.forItem, {}) } }
    Action { text: "Shuffle"; enabled: !!menu.forItem && (menu.forItem.Type === "Series" || menu.forItem.Type === "BoxSet"); onTriggered: Queue.playAll(menu.forItem, true) }
    Action { text: "Download"; enabled: !!menu.forItem && menu.forItem.Type !== "BoxSet"; onTriggered: Queue.expand(menu.forItem, videos => Downloads.add(videos)) }
    Action { text: "Play next"; onTriggered: Queue.queue(menu.forItem, true) }
    Action { text: "Add to queue"; onTriggered: Queue.queue(menu.forItem, false) }
    Action { text: menu.isSeen ? "Mark as unwatched" : "Mark as watched"; onTriggered: Flags.togglePlayed(menu.forItem) }
    Action { text: (menu.inList ? "Remove from " : "Add to ") + Theme.words.myList; onTriggered: Flags.toggleFavorite(menu.forItem) }
}
