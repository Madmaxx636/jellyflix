import QtQuick
import Jellyflix
import "Util.js" as Util

/// A poster or wide tile. The whole card opens the title; hovering shows Play, the list button and a hint to open it.
FocusScope {
    id: card
    property var item
    property bool wide: Theme.landscape
    property bool ranked: false
    property int rank: 0
    readonly property real cw: wide ? Theme.cardWideW : Theme.cardW
    readonly property real ch: wide ? cw * 9 / 16 : cw * 1.5
    readonly property bool lit: mouse.containsMouse || activeFocus
    // no picture to show: none exists on the server, or it could not be loaded (the name stands in for it)
    readonly property bool noPicture: art.status !== Image.Ready && (art.status === Image.Error || art.source == "" || (item && !(item.ImageTags && (item.ImageTags.Primary || item.ImageTags.Thumb)) && !(item.BackdropImageTags && item.BackdropImageTags.length)))
    readonly property bool titled: wide || Settings.posterTitles
    // The name stays on the tile while its picture is still loading, and (touch) while its buttons are showing.
    readonly property bool stripShown: titled && (Nav.touch || !lit) && !noPicture
    readonly property bool nameShown: stripShown || (lit && !Nav.touch) || noPicture
    readonly property bool playable: item && ["Movie", "Episode", "Video", "MusicVideo"].indexOf(item.Type) >= 0
    width: ranked ? cw + rankSize * 0.55 : cw
    height: ch
    z: lit ? 3 : 0
    activeFocusOnTab: true
    readonly property real rankSize: cw * 0.95
    readonly property string label: item ? (item.Type === "Episode" ? (item.SeriesName || item.Name) + (item.ParentIndexNumber !== undefined && item.IndexNumber !== undefined ? " · S" + item.ParentIndexNumber + "E" + item.IndexNumber : "") : item.Name) : ""
    readonly property string meta: item ? [item.ProductionYear, item.OfficialRating, item.RunTimeTicks ? Math.round(item.RunTimeTicks / 600000000) + " min" : ""].filter(x => x).join(" · ") : ""

    Text {
        visible: card.ranked
        text: card.rank
        x: 6; anchors.bottom: parent.bottom; anchors.bottomMargin: -card.rankSize * 0.1
        font.pixelSize: card.rankSize; font.weight: Font.Black; color: Theme.bg
        style: Text.Outline; styleColor: "#666"
    }

    Rectangle {
        id: face
        x: card.ranked ? card.width - card.cw : 0
        width: card.cw; height: card.ch
        radius: Theme.radius; color: Theme.card; clip: false
        border.width: Theme.disney ? 3 : (card.activeFocus ? 3 : 0)
        border.color: card.activeFocus ? "white" : (card.lit ? Qt.rgba(0.98, 0.98, 0.98, 0.8) : Qt.rgba(0.98, 0.98, 0.98, 0.1))
        scale: card.lit && !Settings.reduceMotion && !Nav.touch ? (Theme.netflix ? 1.08 : Theme.hulu ? 1.02 : Theme.hbo ? 1.04 : 1.05) : 1
        y: card.lit && Theme.hulu && !Settings.reduceMotion ? -4 : 0
        Behavior on scale { NumberAnimation { duration: 200 } }
        Behavior on y { NumberAnimation { duration: 200 } }

        Item {
            anchors.fill: parent
            anchors.margins: Theme.disney ? 0 : 0
            clip: true
            Rectangle { anchors.fill: parent; radius: Theme.radius; color: Theme.card }
            Image {
                id: art
                anchors.fill: parent
                source: card.item ? (card.wide ? Api.thumb(card.item, Math.round(card.cw * 2)) : Api.poster(card.item, Math.round(card.cw * 2))) : ""
                fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: true; smooth: true
                sourceSize.width: Math.round(card.cw * 2)
                visible: status === Image.Ready
            }
            Text {
                visible: card.noPicture
                anchors.fill: parent; anchors.margins: 10; text: card.item ? card.item.Name : ""; color: Theme.muted; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }
            // the name along the bottom of the picture (wide tiles, or every tile with Settings > Titles on posters).
            // Touch: it stays while the buttons show, and makes room for them (beside them on wide tiles, above them on tall ones).
            Rectangle {
                visible: card.stripShown
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: Nav.touch && !card.wide ? 92 : 44
                gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.85) } }
                Text {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 10
                    anchors.bottomMargin: Nav.touch && !card.wide ? 56 : 8
                    anchors.rightMargin: Nav.touch && card.wide ? (card.playable ? 100 : 54) : 10
                    text: card.label; color: "white"; font.pixelSize: 14; font.weight: Font.DemiBold; elide: Text.ElideRight
                }
            }
            // hover: name, facts, buttons
            Rectangle {
                opacity: card.lit || Nav.touch ? 1 : 0
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: Nav.touch ? 52 : info.implicitHeight + 46
                // touch: no darkening, only the buttons (the name is on the strip)
                gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 0.55; color: Qt.rgba(0, 0, 0, Nav.touch ? 0 : 0.94) } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, Nav.touch ? 0 : 0.94) } }
                Behavior on opacity { NumberAnimation { duration: 150 } }
                Column {
                    id: info
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: Nav.touch ? 6 : 10; spacing: 5
                    Text { visible: !Nav.touch; width: parent.width; text: card.label; color: "white"; font.pixelSize: 14; font.bold: true; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
                    Text { visible: card.meta !== "" && !Nav.touch; width: parent.width; text: card.meta; color: Theme.muted; font.pixelSize: 12; elide: Text.ElideRight }
                    Row {
                        spacing: 6
                        x: Nav.touch ? info.width - width : 0
                        Rectangle {
                            visible: card.playable; width: Nav.touch ? 40 : 30; height: width; radius: width / 2; color: "white"
                            Icon { anchors.centerIn: parent; name: "play"; size: Nav.touch ? 20 : 16; color: "black" }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Nav.play(card.item, {}) }
                        }
                        Rectangle {
                            id: listBtn
                            readonly property bool fav: { Flags.version; return card.item ? Flags.fav(card.item) : false }
                            width: Nav.touch ? 40 : 30; height: width; radius: width / 2; color: fav ? Theme.accent : (Nav.touch ? Qt.rgba(0, 0, 0, 0.65) : Qt.rgba(0.08, 0.08, 0.08, 0.75)); border.width: 2; border.color: fav ? Theme.accent : Qt.rgba(1, 1, 1, 0.6)
                            Icon { anchors.centerIn: parent; name: listBtn.fav ? "check" : "plus"; size: Nav.touch ? 20 : 16; color: listBtn.fav ? Theme.onAccent : "white" }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Flags.toggleFavorite(card.item) }
                        }
                    }
                }
            }
            // who is watching it (the "Watching now" row)
            Rectangle {
                visible: !!(card.item && card.item.badge)
                anchors.left: parent.left; anchors.top: parent.top; anchors.margins: 6; width: Math.min(badge.implicitWidth + 16, parent.width - 40); height: 22; radius: 4; color: Qt.rgba(0, 0, 0, 0.78)
                Text { id: badge; anchors.centerIn: parent; width: parent.width - 16; elide: Text.ElideRight; text: card.item && card.item.badge ? card.item.badge : ""; color: "white"; font.pixelSize: 12; font.weight: Font.DemiBold }
            }
            Rectangle {
                id: progress
                readonly property real pct: { Flags.version; return card.item ? Flags.percent(card.item) : 0 }
                visible: pct > 0 && pct < 100
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 4; color: Qt.rgba(0, 0, 0, 0.6)
                Rectangle { height: parent.height; width: parent.width * progress.pct / 100; color: Theme.accent }
            }
            Rectangle {
                visible: { Flags.version; return !!card.item && ["Movie", "Series", "Episode"].indexOf(card.item.Type) >= 0 && Flags.played(card.item) }
                anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 6; width: 22; height: 22; radius: 11; color: Qt.rgba(0, 0, 0, 0.72)
                Icon { anchors.centerIn: parent; name: "check"; size: 14 }
            }
        }
    }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; z: -1
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: event => { card.forceActiveFocus(); if (event.button === Qt.RightButton) card.openMenu(); else Nav.openTitle(card.item) }
        onPressAndHold: card.openMenu() }
    Keys.onMenuPressed: openMenu()
    // built only when asked for: there are hundreds of cards
    function openMenu() { menu.active = true; menu.item.popup() }
    Loader {
        id: menu
        active: false
        sourceComponent: CardMenu { forItem: card.item }
    }
    Keys.onReturnPressed: Nav.openTitle(card.item)
    Keys.onEnterPressed: Nav.openTitle(card.item)
    Keys.onSpacePressed: Nav.openTitle(card.item)
}
