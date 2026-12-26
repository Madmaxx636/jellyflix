import QtQuick
import QtQuick.Controls.Basic
import Jellyflix
import "Arrows.js" as Arrows

/// One of the top bar's little menus. While it is open it has the keyboard: the arrows move through it rather than the
/// page behind, Escape closes it, and the focus goes back where it was.
Popup {
    id: pop
    default property alias rows: column.data
    property bool fromKeys: false
    padding: 8
    focus: true
    /// `mouse` is what the click passed on: nothing when it was Enter or Space, and then the first entry is highlighted
    function show(mouse) { fromKeys = !mouse; open() }
    function step(dir) { Arrows.move(column, [column], column.Window.activeFocusItem, dir, 0) }
    onOpened: { column.forceActiveFocus(); if (fromKeys) step("down") }
    contentItem: Column {
        id: column
        focus: true
        Keys.onUpPressed: pop.step("up")
        Keys.onDownPressed: pop.step("down")
    }
}
