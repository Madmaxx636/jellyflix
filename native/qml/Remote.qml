pragma Singleton
import QtQuick
import Jellyflix
import "Util.js" as Util

/// The live connection to the server: lets a phone or another Jellyfin client control this one, and carries the
/// messages for watching together.
QtObject {
    id: remote
    property var window: null
    property var player: null
    readonly property bool connected: socket.open
    readonly property var session: Api.session
    onSessionChanged: restart()

    function restart() {
        socket.close()
        if (!session) return
        socket.connectTo(session.server.replace(/^http/i, "ws") + "/socket?ApiKey=" + encodeURIComponent(session.token) + "&deviceId=" + encodeURIComponent(Backend.deviceId), Backend.authorizationFor(session.token))
    }
    property var socket: Socket {
        onOpenChanged: if (open) remote.announce()
        onClosed: if (remote.session) retry.restart()
        onMessage: text => { var m; try { m = JSON.parse(text) } catch (e) { return } remote.handle(m.MessageType, m.Data) }
    }
    property var retry: Timer { id: retry; interval: 8000; onTriggered: if (!remote.socket.open) remote.restart() }
    property var keepAlive: Timer { repeat: true; onTriggered: remote.socket.send(JSON.stringify({ MessageType: "KeepAlive" })) }

    function announce() {
        Api.call("POST", "/Sessions/Capabilities/Full", {
            PlayableMediaTypes: ["Video", "Audio"], SupportsMediaControl: Settings.remoteControl, SupportsPersistentIdentifier: true,
            SupportedCommands: Settings.remoteControl ? ["SetVolume", "Mute", "Unmute", "ToggleMute", "SetAudioStreamIndex", "SetSubtitleStreamIndex", "DisplayMessage", "ToggleFullscreen", "PlayState", "PlayNext", "PlayMediaSource", "GoHome"] : []
        }, function () {})
    }

    function handle(kind, data) {
        if (kind === "ForceKeepAlive") { keepAlive.interval = Math.max(5, Number(data) / 2) * 1000; keepAlive.restart(); return }
        if (kind === "SyncPlayCommand") { Sync.command(data); return }
        if (kind === "SyncPlayGroupUpdate") { Sync.update(data); return }
        if (!Settings.remoteControl || !data) return
        if (kind === "Play") play(data)
        else if (kind === "Playstate") playstate(data)
        else if (kind === "GeneralCommand") general(data.Name, data.Arguments || {})
    }

    function play(data) {
        Api.items({ ids: data.ItemIds || [], lean: true }, function (r) {
            // the server answers in its own order
            var items = (data.ItemIds || []).map(id => r.items.find(i => i.Id === id)).filter(i => !!i)
            if (!items.length) return
            if (data.PlayCommand === "PlayNext" || data.PlayCommand === "PlayLast") {
                if (items[0].Type === "Audio") Music.add(items)
                else if (data.PlayCommand === "PlayNext") Queue.addNext(items); else Queue.add(items)
                return
            }
            var from = Math.max(0, Math.min(items.length - 1, data.StartIndex || 0))
            if (items[from].Type === "Audio") { if (player.active) player.leave(); Music.play(items, from, false); return }
            var seconds = data.StartPositionTicks ? data.StartPositionTicks / 1e7 : undefined
            if (player.active) player.leave()
            Queue.list = items.slice(from + 1)
            Nav.play(items[from], { start: seconds, fromList: items.length > 1, sourceId: data.MediaSourceId || undefined })
        })
    }

    function playstate(data) {
        var c = data.Command, to = (data.SeekPositionTicks || 0) / 1e7
        if (Music.active) {
            if (c === "Stop") Music.stop(); else if (c === "Pause") Nav.video.paused = true; else if (c === "Unpause") Nav.video.paused = false
            else if (c === "PlayPause") Music.toggle(); else if (c === "NextTrack") Music.next(); else if (c === "PreviousTrack") Music.previous(); else if (c === "Seek") Nav.video.seek(to)
            return
        }
        if (!player.active) return
        if (c === "Stop") player.leave()
        else if (c === "Pause") player.setPaused(true)
        else if (c === "Unpause") player.setPaused(false)
        else if (c === "PlayPause") player.toggle()
        else if (c === "Seek") player.seekTo(to)
        else if (c === "Rewind") player.bump(-player.skip)
        else if (c === "FastForward") player.bump(player.skip)
        else if (c === "NextTrack") player.playNext()
        else if (c === "PreviousTrack") player.seekTo(0)
    }

    function general(name, args) {
        var v = Nav.video
        if (name === "DisplayMessage") Toast.show((args.Header ? args.Header + ": " : "") + (args.Text || ""))
        else if (name === "SetVolume") v.volume = Math.max(0, Math.min(100, Number(args.Volume)))
        else if (name === "Mute") v.muted = true
        else if (name === "Unmute") v.muted = false
        else if (name === "ToggleMute") v.muted = !v.muted
        else if (name === "ToggleFullscreen") player.toggleFullscreen()
        else if (name === "GoHome") { if (player.active) player.leave(); Nav.navigate("home", {}) }
        else if ((name === "SetAudioStreamIndex" || name === "SetSubtitleStreamIndex") && player.active) {
            // the server counts the file's streams; the player knows each track's place in the file too
            var audio = name === "SetAudioStreamIndex", index = Number(args.Index)
            if (!audio && index < 0) { player.chooseSubtitle(null); return }
            var t = player.tracksOf(audio ? "audio" : "sub").find(t => t["ff-index"] === index && !t.external)
            if (t) { if (audio) player.chooseAudio(t); else player.chooseSubtitle(t) }
        }
    }
}
