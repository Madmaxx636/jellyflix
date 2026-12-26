import QtQuick
import QtQuick.Controls.Basic
import Jellyflix

/// Watch together: start a group or join one; after that, whatever anyone plays, everyone watches.
PageBase {
    id: page
    objectName: "watchTogether"
    property var list: []
    property string error: ""
    function refresh() { Sync.groups((g, e) => { list = g; error = e }) }
    Component.onCompleted: refresh()
    Timer { interval: 4000; repeat: true; running: page.visible && !Sync.active; onTriggered: page.refresh() }

    Text { text: "Watch together"; color: "white"; font.pixelSize: 32; font.bold: true; bottomPadding: 12 }
    Text { width: Math.min(700, parent.width); wrapMode: Text.Wrap; color: Theme.muted; font.pixelSize: 14; bottomPadding: 18
        text: "Everyone in a group sees the same thing at the same time: play, pause and skipping apply to all. The server has to allow SyncPlay for your account." }
    Column {
        visible: Sync.active; spacing: 10
        Text { text: "You are in “" + Sync.groupName + "”"; color: "white"; font.pixelSize: 20; font.bold: true }
        Text { text: Sync.members.join(", "); color: Theme.muted; font.pixelSize: 14 }
        Text { text: "Pick something and press Play."; color: Theme.muted; font.pixelSize: 14 }
        Btn { text: "Leave the group"; onClicked: { Sync.leave(); page.refresh() } }
    }
    Column {
        visible: !Sync.active; width: Math.min(700, parent.width); spacing: 10
        LoadError { message: page.error; what: "the groups" }
        Repeater {
            model: page.list
            delegate: Item {
                width: parent.width; height: 52
                Column { anchors.verticalCenter: parent.verticalCenter
                    Text { text: modelData.GroupName; color: "white"; font.pixelSize: 15; font.bold: true }
                    Text { text: (modelData.Participants || []).join(", "); color: Theme.muted; font.pixelSize: 12 } }
                Btn { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; small: true; text: "Join"; onClicked: Sync.join(modelData.GroupId) }
            }
        }
        Btn { objectName: "newGroup"; primary: true; text: "Start a group"; onClicked: Sync.create((Api.session ? Api.session.userName : "My") + "'s group") }
    }
}
