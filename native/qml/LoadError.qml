import QtQuick
import Jellyflix

/// Shown where a page's content would be when the server didn't give it.
Column {
    property string message: ""
    property string what: "this page"
    visible: message !== ""
    width: Math.min(640, parent ? parent.width : 640); spacing: 10; topPadding: 20; bottomPadding: 20
    Text { width: parent.width; wrapMode: Text.Wrap; color: "#ff6b6b"; font.pixelSize: 17; text: "Couldn't load " + parent.what + ": " + parent.message }
    Btn { text: "Try again"; onClicked: Nav.reload() }
}
