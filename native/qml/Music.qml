pragma Singleton
import QtQuick
import Jellyflix

/// Music keeps playing while you browse. It uses the same player as video (with the picture off), so starting a video stops it.
QtObject {
    id: music
    property var list: []
    property int index: -1
    property string playSessionId: ""
    readonly property var current: index >= 0 && index < list.length ? list[index] : null
    readonly property bool active: current !== null
    readonly property var video: Nav.video
    readonly property bool playing: active && video !== null && !video.paused
    readonly property string artist: current ? (current.Artists && current.Artists.length ? current.Artists.join(", ") : (current.AlbumArtist || "")) : ""

    function play(tracks, start, shuffle) {
        if (!tracks.length) { Toast.show("There is nothing here to play."); return }
        if (active) report("Stopped")
        list = shuffle ? Queue.shuffled(tracks) : tracks.slice()
        index = start || 0
        load()
    }
    function add(tracks) {
        if (!active) { play(tracks, 0, false); return }
        list = list.concat(tracks)
        Toast.show(tracks.length === 1 ? "“" + tracks[0].Name + "” was added to the queue" : tracks.length + " songs added to the queue")
    }
    function load() {
        playSessionId = "music-" + Date.now()
        video.setOption("vid", "no")
        video.load(Api.audioUrl(current.Id), 0)
        video.paused = false
        video.setSpeed(1)
        report("Playing")
        publish()
    }
    function jump(to) {
        if (to < 0 || to >= list.length) return
        report("Stopped")
        index = to
        load()
    }
    function next() { if (index + 1 < list.length) jump(index + 1); else stop() }
    // like any music player: back to the start of the song first, then to the one before
    function previous() { if (video.position > 3 || index === 0) video.seek(0); else jump(index - 1) }
    function toggle() { video.paused = !video.paused }
    function stop(done) {
        if (!active) { if (done) done(); return }
        report("Stopped", done)
        index = -1; list = []
        video.stop()
        video.setOption("vid", "auto")
        MediaSession.clear()
    }
    function report(kind, done) {
        if (!current || !Api.session) { if (done) done(); return }
        Api.report(kind, current.Id, { source: { Id: current.Id }, playSessionId: playSessionId }, kind === "Playing" ? 0 : video.position, video.paused, done)
    }
    function publish() {
        if (!active) return
        MediaSession.update(video.paused ? "Paused" : "Playing", current.Name, artist, current.AlbumId ? Api.image(current.AlbumId, "", 600) : "", video.duration, video.position, index + 1 < list.length, index > 0)
    }

    property var progress: Timer { interval: 10000; repeat: true; running: music.playing; onTriggered: music.report("Progress") }
    property var publisher: Timer { interval: 2000; repeat: true; running: music.active; onTriggered: music.publish() }
    property var fromVideo: Connections {
        target: music.video
        function onEnded() { if (music.active) music.next() }
        function onPausedChanged() { music.publish() }
        function onErrorChanged() { if (music.active && music.video.error !== "") { Toast.show("Couldn't play “" + music.current.Name + "”."); music.next() } }
    }
    property var fromDesktop: Connections {
        target: MediaSession
        enabled: music.active
        function onPlay() { music.video.paused = false }
        function onPause() { music.video.paused = true }
        function onPlayPause() { music.toggle() }
        function onStop() { music.stop() }
        function onNext() { music.next() }
        function onPrevious() { music.previous() }
        function onSeekBy(s) { music.video.seek(s, true) }
        function onSeekTo(s) { music.video.seek(s, false) }
    }
}
