pragma Singleton
import QtQuick

/// How pages ask the app to go somewhere. Main.qml listens.
QtObject {
    /// Touch controls: always, never, or (automatically) while a touch screen was the last thing used.
    readonly property bool touch: Settings.touchMode === "on" || (Settings.touchMode === "auto" && Settings.touched)
    property string holidayReport: ""   // what the holiday banner found (shown in Settings > About)
    property double rowScrolledAt: 0   // a row has just been scrolled sideways, so a trackpad swipe isn't a back swipe
    signal openTitle(var item)
    signal play(var item, var options)
    property var video: null       // the player's video, for what Settings needs to ask it
    signal navigate(string route, var params)
    signal back()
    signal forward()
    signal progressed()   // what you watched has just been reported to the server: lists that show progress can ask again
    signal reload()    // build the page you are on again
}
