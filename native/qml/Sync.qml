pragma Singleton
import QtQuick
import Jellyflix

/// Watching together (Jellyfin's SyncPlay). In a group, play, pause and seek are asked of the server, which tells every
/// member to do them at the same moment.
QtObject {
    id: sync
    property string groupId: ""
    property string groupName: ""
    property var members: []
    readonly property bool active: groupId !== ""
    property string playlistItemId: ""
    property real offset: 0          // server clock minus ours, in ms
    property bool waiting: false     // loaded a new video or a new place; the server hasn't been told we are ready
    property bool shared: false      // a group opened with "Let others join": it ends when you stop watching
    property bool requested: false   // a video has been asked of the group and is on its way
    property var offered: null       // the video to hand to the group "Let others join" is opening
    property string keep: ""         // that video, until the group says it is playing it

    function post(path, body) { Api.call("POST", "/SyncPlay/" + path, body || null, function (r) { if (!r.ok) Toast.show("Watching together: the server said no (" + Api.why(r) + ").") }) }
    function groups(cb) { Api.get("/SyncPlay/List", r => cb(r.ok ? r.data : [], Api.why(r))) }
    function create(name) { measureClock(); post("New", { GroupName: name }) }
    function join(id) { shared = false; measureClock(); post("Join", { GroupId: id }) }
    /// Opens a group around what is playing here, so others can come in without it starting over.
    function share(item) {
        measureClock()
        offered = item
        var name = (Api.session ? Api.session.userName : "Someone") + " · " + (item.Type === "Episode" && item.SeriesName ? item.SeriesName : item.Name)
        Api.call("POST", "/SyncPlay/New", { GroupName: name }, function (r) { if (!r.ok) { offered = null; Toast.show("Watching together: the server said no (" + Api.why(r) + ").") } })
    }
    function leave() { if (active) post("Leave"); reset() }
    function reset() { groupId = ""; groupName = ""; members = []; playlistItemId = ""; waiting = false; shared = false; requested = false; offered = null; keep = ""; when.stop() }

    // the offset between the clocks, from the quickest of three tries
    function measureClock() {
        var best = 1e12, left = 3
        var one = function () {
            var sent = Date.now()
            Api.get("/GetUtcTime", function (r) {
                var got = Date.now()
                if (r.ok && got - sent < best) {
                    best = got - sent
                    offset = ((Date.parse(r.data.RequestReceptionTime) - sent) + (Date.parse(r.data.ResponseTransmissionTime) - got)) / 2
                }
                if (--left > 0) one(); else if (best < 1e12) Api.call("POST", "/SyncPlay/Ping", { Ping: Math.round(best / 2) }, function () {})
            })
        }
        one()
    }

    // ---- what you do ----
    function play(item, seconds) { requested = true; post("SetNewQueue", { PlayingQueue: [item.Id], PlayingItemPosition: 0, StartPositionTicks: Math.floor((seconds || 0) * 1e7) }) }
    function requestPause(paused) { post(paused ? "Pause" : "Unpause") }
    function requestSeek(seconds) { post("Seek", { PositionTicks: Math.floor(Math.max(0, seconds) * 1e7) }) }
    function ready(buffering) {
        if (!active || !playlistItemId) return
        post(buffering ? "Buffering" : "Ready", { When: new Date(Date.now() + offset).toISOString(), PositionTicks: Math.floor(Nav.video.position * 1e7), IsPlaying: !Nav.video.paused, PlaylistItemId: playlistItemId })
    }

    // ---- what the server says ----
    function update(u) {
        if (!u) return
        var d = u.Data
        if (u.Type === "GroupJoined") {
            groupId = u.GroupId || d.GroupId; groupName = d.GroupName || ""; members = d.Participants || []
            var item = offered
            offered = null
            if (!item) Toast.show("Watching together: " + groupName)
            else if (Remote.player.active && Remote.player.item.Id === item.Id) { shared = true; keep = item.Id; play(item, Nav.video.position); Toast.show("Others can join you now") }
            else leave()   // you stopped watching before the group was ready
        } else if (u.Type === "GroupLeft" || u.Type === "NotInGroup" || u.Type === "GroupDoesNotExist") reset()
        else if (u.Type === "UserJoined") { members = members.concat([d]); Toast.show(d + " joined") }
        else if (u.Type === "UserLeft") { members = members.filter(m => m !== d); Toast.show(d + " left") }
        else if (u.Type === "PlayQueue" && d && d.Playlist && d.Playlist.length) queue(d)
    }
    function queue(d) {
        var entry = d.Playlist[d.PlayingItemIndex] || d.Playlist[0]
        requested = false
        if (entry.PlaylistItemId === playlistItemId && Remote.player.active) return
        // "Let others join": the group now plays what was already playing here. Hold still and say when ready.
        if (keep === entry.ItemId && Remote.player.active && Remote.player.item.Id === keep) { keep = ""; playlistItemId = entry.PlaylistItemId; Nav.video.paused = true; settle.restart(); return }
        keep = ""
        // another member asked for the very video that is already opening here: keep it, and just report ready
        if (Remote.player.active && Remote.player.item.Id === entry.ItemId && Nav.video.position < 5 && (d.StartPositionTicks || 0) < 5e7) { playlistItemId = entry.PlaylistItemId; ready(false); return }
        playlistItemId = entry.PlaylistItemId
        Api.items({ ids: [entry.ItemId], lean: true }, function (r) {
            if (!r.items.length || !active) return
            if (Remote.player.active) Remote.player.leave()
            waiting = true
            Nav.play(r.items[0], { start: (d.StartPositionTicks || 0) / 1e7, fromSync: true })
        })
    }
    // the video is open and paused at the right place
    function loaded() { if (waiting) { waiting = false; ready(false) } }

    property var pending: null
    property var when: Timer { onTriggered: sync.run(sync.pending) }
    function command(c) {
        if (!c || !active || (c.PlaylistItemId && playlistItemId && c.PlaylistItemId !== playlistItemId)) return
        pending = c
        var wait = Date.parse(c.When) - offset - Date.now()
        when.stop()
        if (wait > 5) { when.interval = wait; when.start() } else run(c)
    }
    function run(c) {
        var player = Remote.player, video = Nav.video
        if (!player.active) return
        var at = (c.PositionTicks || 0) / 1e7
        if (c.Command === "Unpause") {
            var late = Math.max(0, (Date.now() + offset - Date.parse(c.When)) / 1000)
            if (Math.abs(video.position - at - late) > 0.6) video.seek(at + late)
            video.paused = false
        } else if (c.Command === "Pause") {
            video.paused = true
            if (Math.abs(video.position - at) > 0.6) video.seek(at)
        } else if (c.Command === "Seek") {
            video.paused = true
            video.seek(at)
            settle.restart()
        } else if (c.Command === "Stop") player.leave()
    }
    // after a seek the server waits to hear that everyone has got there
    property var settle: Timer { interval: 600; onTriggered: { if (Nav.video.buffering) restart(); else sync.ready(false) } }
    // a member whose video stalls holds the others up until it has caught up
    property var buffers: Connections {
        target: Nav.video
        function onBufferingChanged() { if (sync.active && Remote.player.active && !sync.waiting) sync.ready(Nav.video.buffering) }
    }
}
