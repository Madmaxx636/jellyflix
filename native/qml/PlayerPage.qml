import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Jellyflix
import "Util.js" as Util

/// What is drawn over the picture while something plays. The look decides which controls there are, where they sit, where the
/// title and the clocks go, and how the pop-ups look (see `player` in Theme.qml).
FocusScope {
    id: player
    objectName: "player"
    property var video
    property var window
    property bool active: false
    property var item: null
    property var plan: null
    property string failure: ""
    property bool shown: true
    property bool hovering: false
    property string menu: ""            // tracks, speed, settings, episodes
    property real menuAnchor: 0
    property var episodes: []
    property var segments: []
    property var skipped: ({})
    property bool nextDismissed: false
    property bool ended: false
    property bool pausedAWhile: false
    property int countdown: -1
    property var asking: null           // {at, go} while "carry on or start again?" is up
    property bool stillThere: false     // "Are you still watching?" is up
    property int unattended: 0          // episodes the countdown has started since anyone last did anything
    readonly property int skip: Settings.skipSeconds
    // a converted stream holds one sound track, so the others are offered from what the server knows about the file
    readonly property var serverSound: plan && plan.converted ? (plan.source.MediaStreams || []).filter(m => m.Type === "Audio") : []
    property real startAt: 0
    readonly property var layout: Theme.player
    readonly property bool narrow: width < 900
    readonly property bool hoverShows: Settings.hoverControls === "always" || (Settings.hoverControls === "narrow" && narrow)
    readonly property bool keepShown: video.paused || menu !== "" || (hoverShows && hovering) || failure !== "" || video.error !== ""
    readonly property bool uiVisible: shown || keepShown
    readonly property real pad: layout.pad < 1 ? width * layout.pad : layout.pad
    readonly property real cs: Settings.controlsScale * (Nav.touch ? 1.3 : 1)
    readonly property bool live: !!plan && !!plan.live       // a channel: no length, no seek bar, nothing to resume
    readonly property real duration: live ? 0 : video.duration > 0 ? video.duration : (plan ? (plan.source.RunTimeTicks || 0) / 1e7 : 0)
    readonly property var nextEp: { var at = item ? episodes.findIndex(e => e.Id === item.Id) : -1; return at >= 0 ? episodes[at + 1] || null : null }
    property bool fromList: false       // playing through "Play all" or "Shuffle": the list decides what is next, not the show
    readonly property var upNext: Queue.list.length > 0 ? Queue.list[0] : (fromList ? null : nextEp)
    readonly property var skippable: segments.find(s => ["Intro", "Recap", "Preview", "Commercial"].indexOf(s.type) >= 0 && video.position >= s.start - 0.05 && video.position < s.end - 0.3) || null
    readonly property var outro: segments.find(s => s.type === "Outro") || null
    readonly property bool showNext: upNext !== null && !nextDismissed && ((outro !== null && video.position >= outro.start) || ended || (outro === null && duration > 0 && duration - video.position < 20))
    visible: active
    focus: active

    // ---- starting and stopping ----
    // Answers from the server arrive later. One that belongs to a title you have since left (or replaced with the next episode)
    // must not load a video, so every start has a number and leave() moves it on.
    property int attempt: 0
    function start(it, options) {
        options = options || {}
        var mine = ++attempt
        fromList = !!options.fromList
        item = it; plan = null; failure = ""; episodes = []; found = []; searchNote = ""; segments = []; skipped = ({}); nextDismissed = false; ended = false; pausedAWhile = false; countdown = -1; menu = ""
        subDelay = 0; audioDelay = 0; zoomFill = false
        asking = null; stillThere = false
        if (!options.auto) attend()
        Downloads.started(it.Id)
        video.setOption("vid", "auto")
        active = true; shown = true; wake(); forceActiveFocus()
        var open = function (from) {
            var kept = choices[item.SeriesId || item.Id]
            Api.playback(it.Id, function (p) {
                // backed out (or moved on) before the answer came: a channel the server opened for us still has to be closed
                if (mine !== attempt) { if (p.liveStreamId) Api.closeLive(p.liveStreamId); return }
                if (p.error) { failure = p.error; return }
                plan = p
                startAt = p.live ? 0 : from
                applyVideoOptions()
                video.setDeinterlace(p.live)
                if (!Settings.rememberVolume) video.volume = 100
                video.paused = !!options.fromSync
                video.load(p.url, startAt)
                video.setSpeed(options.fromSync ? 1 : Settings.speed)
                sidecarsDue = true
                Api.report("Playing", it.Id, p, startAt, false)
            }, options.sourceId, item.Type === "TvChannel", kept && kept.audio ? kept.audio.lang : undefined)
        }
        var begin = function (full) {
            if (mine !== attempt) return
            if (full) item = full
            if (item.Type === "Episode" && item.SeriesId) Api.episodes(item.SeriesId, e => { if (mine === attempt) episodes = e.length ? e : Downloads.episodesOf(item.SeriesId) })
            Api.segments(it.Id, s => { if (mine === attempt) segments = s })
            // where to start: a start that was asked for, or else what Settings says about something part watched
            var seen = item.UserData && item.UserData.PlaybackPositionTicks ? item.UserData.PlaybackPositionTicks / 1e7 : 0
            var part = options.resumeAt !== undefined ? options.resumeAt : seen
            part = part > 5 && item.Type !== "TvChannel" ? part : 0
            var mode = options.resume ? "resume" : Settings.resumeMode
            if (mode === "ask" && options.auto) mode = "resume"     // the countdown must not stop at a question
            if (options.start !== undefined) open(options.start)
            else if (part && mode === "ask") asking = { at: part, go: open }
            else open(mode === "start" ? 0 : part)
        }
        // a downloaded video doesn't wait for a server that may be slow to answer, or not there at all
        if (Downloads.ready(it.Id)) Qt.callLater(begin, null); else Api.item(it.Id, begin)
    }
    // watched to the end (or into the credits): what "Keep next episodes" goes by. A file cut short doesn't count.
    function watchedThrough() {
        if (!plan || live || failure !== "" || video.error !== "") return false
        var full = (plan.source.RunTimeTicks || 0) / 1e7 || duration
        return full > 0 && (video.position >= full * 0.9 || ((ended || (outro !== null && video.position >= outro.start)) && video.position >= full * 0.75))
    }
    function answer(from) { var q = asking; asking = null; if (q) { forceActiveFocus(); q.go(from) } }
    function leave(keepQueue) {
        if (!keepQueue) setSleep(0)
        if (fromList && !keepQueue) Queue.clear()   // leaving a "Play all" ends it; what you queued yourself stays
        attempt++
        asking = null; stillThere = false
        if (item && active) Downloads.stopped(item.Id, watchedThrough())
        if (plan) {
            var was = item.Id, at = video.position, offline = !!plan.offline
            if (plan.liveStreamId) Api.closeLive(plan.liveStreamId)
            if (offline) Downloads.watched(was, at, false)     // kept as not yet told until the server answers
            Api.report("Stopped", was, plan, video.position, video.paused, function (sent) {
                if (offline) Downloads.watched(was, at, sent)
                Nav.progressed()
                // ticks and progress bars already on screen follow
                Api.item(was, full => { if (full && full.UserData) Flags.set(full, { played: !!full.UserData.Played, pct: full.UserData.PlayedPercentage || 0 }) })
            })
        }
        video.stop(); plan = null; active = false; menu = ""
        // out of full screen once the player has really closed, not between one episode and the next
        if (window.visibility === Window.FullScreen) Qt.callLater(function () { if (!player.active && !Sync.requested) window.visibility = Window.Windowed })
        if (Settings.rememberVolume) Backend.setSetting("volume", video.volume)
    }
    // ---- the desktop's media controls (keys, headphones, the media widget) ----
    readonly property string nowTitle: item ? (item.Type === "Episode" ? item.Name : item.Name) : ""
    readonly property string nowSub: item ? (item.Type === "Episode" ? (item.SeriesName || "") : "") : ""
    function publish() {
        if (!active || !item) { if (!Music.active) MediaSession.clear(); return }
        // "Playing" is also what keeps the screen from going to sleep, so it means a picture that is moving: not paused, no
        // error showing, and not sitting on the end card (the next episode, when there is one, starts through leave() and start()).
        const moving = !video.paused && failure === "" && video.error === "" && !ended && asking === null
        MediaSession.update(moving ? "Playing" : "Paused", nowTitle, nowSub, Api.still(item, 600), duration, video.position, upNext !== null, true)
    }
    Connections {
        target: video
        function onPausedChanged() { player.publish() }
        function onErrorChanged() { player.publish() }
    }
    onActiveChanged: publish()
    onItemChanged: publish()
    onDurationChanged: publish()
    onEndedChanged: publish()
    onFailureChanged: publish()
    onAskingChanged: publish()
    Timer { interval: 2000; repeat: true; running: player.active; onTriggered: player.publish() }
    Connections {
        target: MediaSession
        enabled: player.active
        function onPlay() { player.setPaused(false) }
        function onPause() { player.setPaused(true) }
        function onPlayPause() { player.toggle() }
        function onStop() { player.leave() }
        function onNext() { if (player.upNext) player.playNext(); else player.bump(30) }
        function onPrevious() { player.bump(-30) }
        function onSeekBy(s) { player.bump(s) }
        function onSeekTo(s) { player.seekTo(s); player.publish() }
        function onRaise() { player.window.show(); player.window.raise(); player.window.requestActivate() }
    }
    function wake() { shown = true; hideTimer.restart() }
    // What you do to the video. In a "watch together" group it is asked of the server, which does it for everyone.
    function attend() { unattended = 0 }      // somebody is there
    function setPaused(p) { attend(); if (stillThere && !p) carryOn(); else if (Sync.active) Sync.requestPause(p); else video.paused = p }
    function seekTo(seconds, quick) {
        attend()
        if (Sync.active) { if (!quick) Sync.requestSeek(seconds); return }
        if (quick) video.seekQuick(seconds); else video.seek(seconds)
    }
    function bump(by) { attend(); if (Sync.active) Sync.requestSeek(video.position + by); else video.seek(by, true); wake() }
    function toggle() { setPaused(!video.paused); wake() }
    function toggleFullscreen() { window.visibility = window.visibility === Window.FullScreen ? Window.Windowed : Window.FullScreen }
    // the file is closed once it has ended, so playing it again means opening it again (a channel is tuned afresh)
    function replay() { var again = item; leave(true); Nav.play(again, { start: 0 }) }
    function playNext(auto) {
        if (!upNext) return
        var n = Queue.list.length > 0 ? Queue.take() : nextEp, list = fromList
        leave(true)
        Nav.play(n, list ? { fromList: true, start: 0, auto: !!auto } : { auto: !!auto })
    }
    // the countdown ran out. After a few of those with nobody touching anything, ask before going on.
    function advance() {
        if (Settings.stillWatching > 0 && unattended + 1 >= Settings.stillWatching && !Sync.active) { stillThere = true; countdown = -1; video.paused = true; wake(); return }
        unattended++
        playNext(true)
    }
    function carryOn() { stillThere = false; attend(); playNext() }
    // a converted stream has one sound track; choosing another asks the server again, from where you are
    function useSound(stream) {
        var mine = attempt, was = plan, at = video.position, id = item.Id
        remember("audio", { lang: stream.Language, title: stream.Title })
        menu = ""
        Api.playback(id, function (p) {
            if (mine !== attempt || p.error) return
            Api.report("Stopped", id, was, at, false)
            plan = p
            video.load(p.url, at)
            video.setSpeed(Settings.speed)
            sidecarsDue = true
            Api.report("Playing", id, p, at, false)
        }, was.source.Id, false, stream.Index)
    }
    function tracksOf(type) { return (video.tracks || []).filter(t => t.type === type) }
    function trackLabel(t) {
        var name = t.title || (t.lang ? t.lang.toUpperCase() : "") || ("Track " + t.id)
        var extra = t.type === "audio" ? [t.codec ? String(t.codec).toUpperCase() : "", t["demux-channel-count"] ? t["demux-channel-count"] + "ch" : ""].filter(x => x).join(" ") : (t.codec ? String(t.codec).toUpperCase() : "")
        return extra && name.indexOf(extra) < 0 ? name + " · " + extra : name
    }
    function applyVideoOptions() {
        video.setOption("hwdec", Settings.hwdec)
        var size = { small: 36, medium: 46, large: 60, huge: 76 }[Settings.subSize]
        var color = { white: "#FFFFFF", yellow: "#FFE44D", cyan: "#5CE6FF", green: "#7DFF8A" }[Settings.subColor]
        video.setOption("sub-font-size", String(size))
        video.setOption("sub-color", color)
        video.setOption("sub-pos", String({ bottom: 100, raised: 88, middle: 55, top: 8 }[Settings.subPosition]))
        video.setOption("sub-font", Settings.subFont)
        applySound()
        var bg = Settings.subBackground
        video.setOption("sub-border-style", bg === "solid" ? "opaque-box" : (bg === "dark" ? "background-box" : "outline-and-shadow"))
        video.setOption("sub-back-color", bg === "solid" ? "#FF000000" : "#B3000000")
        video.setOption("sub-border-size", bg === "none" ? "0" : "3")
        video.setOption("sub-shadow-offset", bg === "shadow" ? "1" : "0")
        applyAdjustments()
        video.setOption("alang", Settings.audioLang ? Settings.audioLang : "")
        video.setOption("slang", Settings.subtitleLang)
    }
    // ---- sound ----
    function applySound() {
        video.setOption("audio-spdif", Settings.passthrough ? "ac3,eac3,dts-hd,truehd" : "")
        video.setOption("af", Settings.nightMode && !Settings.passthrough ? "lavfi=[dynaudnorm=f=250:g=15:p=0.9]" : "")
        video.setOption("audio-device", Settings.audioDevice)
    }

    // ---- subtitle files beside the video, and ones found through the server ----
    function addSidecars(list, selectIndex) {
        list.forEach(function (s) { video.addSubtitle(s.url, s.title, s.lang, s.index === selectIndex) })
    }
    property var found: []             // results of a subtitle search
    property string searchNote: ""
    function findSubtitles() {
        var mine = attempt
        searchNote = "Searching…"; found = []
        Api.searchSubtitles(item.Id, { en: "eng", es: "spa", fr: "fre", de: "ger", it: "ita", pt: "por", ja: "jpn", ko: "kor", zh: "chi", nl: "dut", sv: "swe", pl: "pol", ru: "rus" }[Settings.subtitleLang.slice(0, 2)] || Settings.subtitleLang || "eng", function (r, e) {
            if (mine !== attempt) return
            found = r.slice(0, 8)
            searchNote = e ? "Couldn't search: " + e : (r.length ? "" : "Nothing found. The server needs a subtitle plugin for this.")
        })
    }
    function getSubtitle(result) {
        var mine = attempt, id = item.Id, before = plan.subtitles.map(s => s.index)
        searchNote = "Downloading…"; found = []
        Api.downloadSubtitle(id, result.Id, function (ok, e) {
            if (mine !== attempt) return
            if (!ok) { searchNote = "Couldn't download it: " + e; return }
            Api.playback(id, function (p) {
                if (mine !== attempt || p.error) return
                var added = p.subtitles.filter(s => before.indexOf(s.index) < 0)
                if (!added.length) { searchNote = "Downloaded. It will be there the next time you play this."; return }
                addSidecars(added, added[0].index)
                plan.subtitles = p.subtitles
                searchNote = "Added."
            }, plan.source.Id)
        })
    }

    // ---- what is being played, for the curious ----
    property bool statsShown: false
    property var stats: []
    function readStats() {
        var v = video, mbit = s => Number(s) > 0 ? (Number(s) / 1e6).toFixed(1) + " Mbit/s" : "–"
        var w = v.info("video-params/w"), h = v.info("video-params/h"), fps = Number(v.info("container-fps"))
        stats = [["Picture", (v.info("video-codec") || "–") + (w ? " · " + w + "×" + h : "") + (fps ? " · " + fps.toFixed(2).replace(/\.00$/, "") + " fps" : "")],
                 ["Picture bitrate", mbit(v.info("video-bitrate"))],
                 ["Sound", (v.info("audio-codec-name") || "–") + " · " + (v.info("audio-params/channel-count") || "–") + " ch · " + mbit(v.info("audio-bitrate"))],
                 ["Container", v.info("file-format") || "–"],
                 ["Decoding", v.hwdec && v.hwdec !== "no" ? "Hardware (" + v.hwdec + ")" : "Processor"],
                 ["Frames dropped", (v.info("frame-drop-count") || "0") + " shown late, " + (v.info("decoder-frame-drop-count") || "0") + " not decoded"],
                 ["Buffered ahead", Number(v.info("demuxer-cache-duration") || 0).toFixed(0) + " s"],
                 ["Source", plan && plan.converted ? "Converted by the server, " + plan.quality + "p" : "Direct play, as the file is"]]
    }
    Timer { interval: 1000; repeat: true; running: player.active && player.statsShown; triggeredOnStart: true; onTriggered: player.readStats() }

    // ---- sleep timer: pauses after a while, or at the end of this video ----
    property int sleepMinutes: 0       // 0 off, -1 at the end of this video
    function setSleep(minutes) {
        sleepMinutes = minutes
        if (minutes > 0) { sleepTimer.interval = minutes * 60000; sleepTimer.restart() } else sleepTimer.stop()
        if (minutes < 0) nextTimer.stop()
    }
    function sleepNow() { sleepMinutes = 0; video.paused = true; wake() }
    Timer { id: sleepTimer; onTriggered: player.sleepNow() }

    // ---- small corrections for the file at hand; back to normal with the next title ----
    property real subDelay: 0      // seconds; positive shows subtitles later
    property real audioDelay: 0
    property bool zoomFill: false  // crop the sides or top and bottom so the picture fills the window
    function applyAdjustments() {
        video.setOption("sub-delay", subDelay.toFixed(1))
        video.setOption("audio-delay", audioDelay.toFixed(1))
        video.setOption("panscan", zoomFill ? "1.0" : "0.0")
    }
    function nudgeSubtitles(by) { subDelay = Math.round((subDelay + by) * 10) / 10; applyAdjustments(); wake() }
    function nudgeAudio(by) { audioDelay = Math.round((audioDelay + by) * 10) / 10; applyAdjustments(); wake() }
    function toggleFill() { zoomFill = !zoomFill; applyAdjustments(); wake() }

    // ---- chapters ----
    readonly property var chapters: item && item.Chapters && item.Chapters.length > 1 ? item.Chapters.map(c => ({ start: c.StartPositionTicks / 1e7, name: c.Name || "" })) : []
    function jumpChapter(by) {
        if (!chapters.length) return
        // going back within the first seconds of a chapter goes to the one before, otherwise to the start of this one
        var found = by > 0 ? chapters.find(c => c.start > video.position + 1) : chapters.slice().reverse().find(c => c.start < video.position - 3)
        if (found) seekTo(found.start); else if (by < 0) seekTo(0)
        wake()
    }

    // ---- a track you choose yourself carries on to the next episode of the same show (until the app is closed) ----
    property var choices: ({})
    readonly property string choiceKey: item ? (item.SeriesId || item.Id) : ""
    function remember(what, track) {
        var mine = Object.assign({}, choices[choiceKey])
        mine[what] = track ? { lang: track.lang || "", title: track.title || "" } : null
        choices[choiceKey] = mine
    }
    function chooseAudio(t) { remember("audio", t); video.setAudioTrack(t.id) }
    function chooseSubtitle(t) { lateSubs = false; remember("sub", t); video.setSubtitleTrack(t ? t.id : 0) }
    function likeChoice(tracks, choice) {
        return tracks.find(t => (t.lang || "") === choice.lang && (t.title || "") === choice.title) || (choice.lang ? tracks.find(t => t.lang === choice.lang) : undefined)
    }

    // pick the first audio and subtitle tracks the way the settings say, once the file's tracks are known
    property bool defaultsApplied: false
    property bool sidecarsDue: false
    property bool lateSubs: false      // subtitle files are still on their way into the player
    function pickSubtitle(sound) {
        var subs = tracksOf("sub"), chosen = sound || tracksOf("audio").find(t => t.selected), mine = choices[choiceKey] || {}
        if (mine.sub === null) { video.setSubtitleTrack(0); return }
        var wantedSub = mine.sub ? likeChoice(subs, mine.sub) : undefined
        if (wantedSub) { video.setSubtitleTrack(wantedSub.id); return }
        var same = chosen && chosen.lang && Settings.subtitleLang && String(chosen.lang).indexOf(Settings.subtitleLang.slice(0, 2)) === 0
        var want = Settings.subtitleMode === "always" || (Settings.subtitleMode === "foreign" && !same)
        if (!want) { video.setSubtitleTrack(0); return }
        var match = subs.find(t => t.lang && String(t.lang).indexOf(Settings.subtitleLang.slice(0, 2)) === 0 && !t.forced) || subs.find(t => t.lang && String(t.lang).indexOf(Settings.subtitleLang.slice(0, 2)) === 0)
        video.setSubtitleTrack(match ? match.id : 0)
    }
    // a converted stream or a smaller copy has all its subtitles in files beside it: choose again once they are in
    function settleSubtitles() { lateSubs = false; if (!tracksOf("sub").some(t => t.selected)) pickSubtitle() }
    Timer { id: lateTimer; interval: 5000; onTriggered: if (player.lateSubs && player.plan) player.settleSubtitles() }
    Connections {
        target: player.video
        // subtitle files can only be added once the video itself is open
        function onStarted() {
            if (Sync.active) Sync.loaded()
            if (player.sidecarsDue && player.plan) {
                player.sidecarsDue = false
                player.lateSubs = player.plan.subtitles.length > 0
                if (player.lateSubs) lateTimer.restart()
                player.addSidecars(player.plan.subtitles)
            }
        }
        function onTracksChanged() {
            if (!player.plan) return
            if (player.lateSubs && player.defaultsApplied && player.tracksOf("sub").filter(t => t.external).length >= player.plan.subtitles.length) player.settleSubtitles()
            if (player.defaultsApplied) return
            var audio = player.tracksOf("audio")
            if (!audio.length) return
            player.defaultsApplied = true
            var mine = player.choices[player.choiceKey] || {}
            var wantedAudio = mine.audio ? player.likeChoice(audio, mine.audio) : undefined
            if (wantedAudio) player.video.setAudioTrack(wantedAudio.id)
            player.pickSubtitle(wantedAudio)
        }
        function onEnded() { player.ended = true; if (player.sleepMinutes < 0) player.sleepMinutes = 0 }
    }
    onPlanChanged: { defaultsApplied = false; lateSubs = false }
    onSkippableChanged: if (skippable && !Sync.active && Settings.skipIntro === "auto" && !skipped[skippable.start]) { skipped[skippable.start] = true; video.seek(skippable.end) }
    onShowNextChanged: { if (showNext && Settings.autoplayNext && sleepMinutes >= 0) { countdown = Settings.nextCountdown; nextTimer.restart() } else { nextTimer.stop(); countdown = -1 } }
    Timer { id: nextTimer; interval: 1000; repeat: true; onTriggered: { player.countdown--; if (player.countdown <= 0) { stop(); player.advance() } } }
    Timer { id: hideTimer; interval: Math.max(1, Settings.controlsHide) * 1000; running: Settings.controlsHide > 0; onTriggered: if (!player.keepShown) player.shown = false }
    Timer { id: leaveTimer; interval: 700; onTriggered: if (!player.hovering && !player.keepShown) player.shown = false }
    Timer { id: pauseTimer; interval: 3000; running: player.video.paused && player.active; onTriggered: player.pausedAWhile = true }
    Connections { target: player.video; function onPausedChanged() { player.pausedAWhile = false } }
    Timer { interval: 10000; repeat: true; running: player.active && player.plan !== null; onTriggered: Api.report("Progress", player.item.Id, player.plan, player.video.position, player.video.paused) }

    // ---- input ----
    property point pointer
    HoverHandler { id: hover; onHoveredChanged: { player.hovering = hovered; if (hovered) player.wake(); else leaveTimer.restart() }
        onPointChanged: { var at = point.scenePosition; if (Math.abs(at.x - player.pointer.x) + Math.abs(at.y - player.pointer.y) > 6) player.attend(); player.pointer = at; player.wake() } }
    MouseArea {
        anchors.fill: parent; acceptedButtons: Qt.LeftButton; hoverEnabled: true
        cursorShape: player.uiVisible ? Qt.ArrowCursor : Qt.BlankCursor
        onClicked: mouse => player.tapped(mouse.x)
        onDoubleClicked: if (!Nav.touch) player.toggleFullscreen()
    }
    // Touch: a tap shows hidden controls. With the controls showing, a tap in the middle pauses or plays and a tap at the sides hides
    // them; two quick taps at a side skip back (left third) or forward (right third).
    property double lastTap: 0
    property string flashSide: ""
    function tapped(x) {
        attend()
        if (!Nav.touch) { if (menu !== "") menu = ""; else toggle(); return }
        var side = x < width / 3 ? "left" : (x > width * 2 / 3 ? "right" : "center")
        if (menu !== "") { menu = ""; lastTap = 0; return }
        var now = Date.now()
        if (side !== "center" && now - lastTap < 300) {
            sideHide.stop(); lastTap = 0
            bump(side === "left" ? -skip : skip); flashSide = side; flashTimer.restart()
            return
        }
        if (!shown) { wake(); lastTap = side === "center" ? 0 : now; return }
        if (side === "center") { lastTap = 0; toggle(); return }
        lastTap = now; sideHide.restart()
    }
    Timer { id: sideHide; interval: 300; onTriggered: if (!player.keepShown) player.shown = false }
    Timer { id: flashTimer; interval: 700; onTriggered: player.flashSide = "" }
    Rectangle {
        visible: player.flashSide !== ""
        x: player.flashSide === "left" ? parent.width * 0.08 : parent.width * 0.92 - width; anchors.verticalCenter: parent.verticalCenter
        width: Math.min(parent.width, parent.height) * 0.18; height: width; radius: width / 2; color: Qt.rgba(0, 0, 0, 0.55)
        Text { anchors.centerIn: parent; text: (player.flashSide === "left" ? "−" : "+") + player.skip + " s"; color: "white"; font.pixelSize: 22; font.bold: true }
    }
    Keys.onPressed: event => {
        player.wake(); player.attend()
        // while a question is up its buttons have the keyboard, and only leaving is left to the player
        if (player.asking !== null || player.stillThere) { if (event.key === Qt.Key_Escape) leave(); event.accepted = true; return }
        switch (event.key) {
        case Qt.Key_Space: case Qt.Key_K: if (!event.isAutoRepeat) player.toggle(); break
        case Qt.Key_Right: case Qt.Key_L: bump(skip); break
        case Qt.Key_Left: case Qt.Key_J: bump(-skip); break
        case Qt.Key_PageDown: bump(60); break
        case Qt.Key_PageUp: bump(-60); break
        case Qt.Key_Home: seekTo(0); wake(); break
        case Qt.Key_Up: video.volume = Math.min(130, video.volume + 5); break
        case Qt.Key_Down: video.volume = Math.max(0, video.volume - 5); break
        case Qt.Key_M: video.muted = !video.muted; break
        case Qt.Key_F: toggleFullscreen(); break
        case Qt.Key_C: { var subs = tracksOf("sub"); chooseSubtitle(subs.some(t => t.selected) || !subs.length ? null : subs[0]); break }
        case Qt.Key_I: statsShown = !statsShown; break
        case Qt.Key_Comma: jumpChapter(-1); break
        case Qt.Key_Period: jumpChapter(1); break
        case Qt.Key_Z: nudgeSubtitles(-0.1); break
        case Qt.Key_X: nudgeSubtitles(0.1); break
        case Qt.Key_A: toggleFill(); break
        case Qt.Key_N: playNext(); break
        case Qt.Key_MediaPlay: setPaused(false); break
        case Qt.Key_MediaPause: setPaused(true); break
        case Qt.Key_MediaTogglePlayPause: if (!event.isAutoRepeat) player.toggle(); break
        case Qt.Key_MediaNext: if (upNext) playNext(); else bump(30); break
        case Qt.Key_MediaPrevious: bump(-30); break
        case Qt.Key_MediaStop: leave(); break
        case Qt.Key_Escape: if (menu !== "") menu = ""; else if (window.visibility === Window.FullScreen) window.visibility = Window.Windowed; else leave(); break
        default: return
        }
        event.accepted = true
    }

    // ---- the pause panel (Netflix) ----
    Rectangle {
        objectName: "pausePanel"
        visible: player.layout.pausePanel && player.pausedAWhile && player.video.paused && !player.ended && player.menu === "" && player.asking === null && !player.stillThere
        anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.62)
        Column {
            anchors.verticalCenter: parent.verticalCenter; x: parent.width * 0.12; width: Math.min(640, parent.width * 0.7); spacing: 10
            Text { text: Theme.words.nowWatching; color: "#b3b3b3"; font.pixelSize: 18 }
            Text { width: parent.width; text: player.item ? (player.item.Type === "Episode" ? (player.item.SeriesName || player.item.Name) : player.item.Name) : ""; color: "white"; font.pixelSize: Math.min(58, player.width * 0.044); font.bold: true; wrapMode: Text.Wrap }
            Text { visible: player.item && player.item.Type === "Episode"; text: player.item ? Theme.episodeLine(player.item.ParentIndexNumber, player.item.IndexNumber, player.item.Name) : ""; color: "white"; font.pixelSize: 24 }
            Text { width: parent.width; text: player.item && player.item.Overview ? player.item.Overview : ""; color: "#d2d2d2"; font.pixelSize: 18; wrapMode: Text.Wrap; maximumLineCount: 5; elide: Text.ElideRight; lineHeight: 1.25 }
        }
    }

    // ---- the top bar ----
    Item {
        id: topWrap
        width: parent.width / player.cs; scale: player.cs; transformOrigin: Item.TopLeft
        height: 110
        opacity: player.uiVisible ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
        Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(Theme.disney ? 0.016 : 0, Theme.disney ? 0.027 : 0, Theme.disney ? 0.08 : 0, Theme.netflix ? 0.55 : 0.85) } GradientStop { position: 1; color: "transparent" } } }
        Row {
            x: player.pad / player.cs; y: 22; spacing: 14
            PlayerButton { iconName: "left"; size: Theme.netflix ? 40 : player.layout.icon; label: Theme.words.back; onActivated: player.leave() }
            Column {
                visible: player.layout.title === "top"; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                Text { text: player.item ? Theme.upper(player.item.Type === "Episode" ? (player.item.SeriesName || player.item.Name) : player.item.Name) : ""; color: "white"; font.pixelSize: Theme.hbo ? 18 : (Theme.disney ? 22 : 19); font.weight: Theme.hbo ? Font.Light : Font.Bold; font.letterSpacing: Theme.hbo ? 4 : 0 }
                Text { visible: player.item && player.item.Type === "Episode"; text: player.item ? Theme.episodeLine(player.item.ParentIndexNumber, player.item.IndexNumber, player.item.Name) : ""; color: Qt.rgba(1, 1, 1, 0.75); font.pixelSize: Theme.hbo ? 13 : 15 }
            }
        }
    }

    // ---- state ----
    BusyIndicator { anchors.centerIn: parent; running: player.active && player.failure === "" && player.video.error === "" && player.asking === null && (player.plan === null || player.video.buffering); visible: running }
    ColumnLayout {
        visible: player.failure !== "" || player.video.error !== ""
        anchors.centerIn: parent; width: Math.min(620, parent.width - 48); spacing: 14
        Text { objectName: "playerError"; Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: "#ff6b6b"; font.pixelSize: 17; text: player.failure || player.video.error }
        Btn { Layout.alignment: Qt.AlignHCenter; text: "Back"; onClicked: player.leave() }
    }
    Row {
        visible: player.ended && !player.upNext && player.failure === ""
        anchors.centerIn: parent; spacing: 14
        Btn { objectName: "replay"; primary: true; glyph: "play"; text: player.live ? "Try again" : "Replay"; onClicked: player.replay() }
        Btn { text: "Back"; onClicked: player.leave() }
    }

    // playback information (I)
    Rectangle {
        visible: player.statsShown && player.plan !== null
        x: player.pad; y: 90; width: statsColumn.implicitWidth + 28; height: statsColumn.implicitHeight + 24
        radius: Theme.radius; color: Qt.rgba(0, 0, 0, 0.78)
        Column {
            id: statsColumn
            x: 14; y: 12; spacing: 4
            Repeater { model: player.stats
                delegate: Row { spacing: 12
                    Text { width: 120; text: modelData[0]; color: Theme.muted; font.pixelSize: 13 }
                    Text { text: modelData[1]; color: "white"; font.pixelSize: 13 } } }
        }
    }

    // skip
    Rectangle {
        visible: player.skippable !== null && Settings.skipIntro === "button"
        anchors.right: parent.right; anchors.rightMargin: player.pad; anchors.bottom: parent.bottom; anchors.bottomMargin: (player.uiVisible ? 150 * player.cs : 40)
        width: skipLabel.implicitWidth + 52; height: 48; radius: Theme.btnRadius
        color: Theme.disney ? "#f9f9f9" : (skipHover.hovered ? "white" : Qt.rgba(0.08, 0.08, 0.08, 0.82)); border.width: Theme.disney ? 0 : 2; border.color: Qt.rgba(1, 1, 1, 0.7)
        Text { id: skipLabel; anchors.centerIn: parent; text: player.skippable ? ({ Intro: "Skip Intro", Recap: "Skip Recap", Preview: "Skip Preview", Commercial: "Skip" }[player.skippable.type]) : ""
            color: Theme.disney || skipHover.hovered ? "black" : "white"; font.pixelSize: 17; font.bold: true; font.capitalization: Theme.hbo || Theme.disney ? Font.AllUppercase : Font.MixedCase; font.letterSpacing: Theme.hbo ? 2 : (Theme.disney ? 1.5 : 0) }
        HoverHandler { id: skipHover }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: player.seekTo(player.skippable.end) }
    }

    // next episode
    Rectangle {
        visible: player.showNext && !player.stillThere
        anchors.right: parent.right; anchors.rightMargin: player.pad; anchors.bottom: parent.bottom; anchors.bottomMargin: (player.uiVisible ? 150 * player.cs : 40)
        width: Math.min(380, parent.width - 2 * player.pad); height: 80; radius: Theme.radius; color: Qt.rgba(0.06, 0.06, 0.06, 0.94); border.color: Qt.rgba(1, 1, 1, 0.2)
        Row {
            anchors.fill: parent; anchors.margins: 10; spacing: 12
            Rectangle { width: 120; height: 68; radius: 4; color: Theme.card; clip: true
                Image { anchors.fill: parent; source: player.upNext ? Api.still(player.upNext, 320) : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true } }
            Column { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 132 - 20; spacing: 2
                Text { text: Theme.nextCard(player.countdown >= 0 ? player.countdown : null); color: Theme.muted; font.pixelSize: 13 }
                Text { width: parent.width; text: player.upNext ? Theme.episodeLine(player.upNext.ParentIndexNumber, player.upNext.IndexNumber, player.upNext.Name) : ""; color: "white"; font.pixelSize: 14; font.bold: true; elide: Text.ElideRight } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: player.playNext() }
        Item { width: 28; height: 28; anchors.top: parent.top; anchors.right: parent.right; Icon { anchors.centerIn: parent; name: "x"; size: 16 }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: player.nextDismissed = true } }
    }

    // ---- the bottom bar ----
    Item {
        id: bottomWrap
        anchors.bottom: parent.bottom
        width: parent.width / player.cs; scale: player.cs; transformOrigin: Item.BottomLeft
        height: 150
        opacity: player.uiVisible ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
        Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(Theme.disney ? 0.016 : 0, Theme.disney ? 0.027 : 0, Theme.disney ? 0.08 : 0, Theme.hbo ? 0.95 : 0.88) } } }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton }

        Column {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.leftMargin: player.pad / player.cs; anchors.rightMargin: player.pad / player.cs; anchors.bottomMargin: 16; spacing: 4

            Row {
                width: parent.width; spacing: 14; height: 28
                Text { visible: player.layout.clocks === "both"; width: 56; height: parent.height; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignRight; text: Util.clock(player.video.position); color: "white"; font.pixelSize: Theme.netflix ? 18 : (Theme.hbo ? 13 : 15) }
                Scrubber { id: scrub; visible: !player.live; width: parent.width - (player.layout.clocks === "both" ? 56 : 0) - 70 - 28; height: parent.height; player: player }
                Text { width: 56; height: parent.height; verticalAlignment: Text.AlignVCenter; text: player.live ? "LIVE" : Util.clock(Math.max(0, player.duration - player.video.position)); color: "white"; font.pixelSize: Theme.netflix ? 18 : (Theme.hbo ? 13 : 15) }
            }

            Item {
                width: parent.width; height: 56
                Row { id: leftRow; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                    Repeater { model: player.layout.left; delegate: ControlLoader { controlId: modelData } } }
                Row { id: midRow; anchors.centerIn: parent; spacing: 10; visible: player.layout.middle.length > 0
                    Repeater { model: player.layout.middle; delegate: ControlLoader { controlId: modelData } } }
                Text { visible: player.layout.title === "bar"; anchors.verticalCenter: parent.verticalCenter; anchors.left: leftRow.right; anchors.right: rightRow.left; anchors.leftMargin: 18; anchors.rightMargin: 18
                    horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; color: "white"; font.pixelSize: 22
                    text: player.item ? (player.item.Type === "Episode" ? (player.item.SeriesName || player.item.Name) + "   " + Theme.episodeLine(player.item.ParentIndexNumber, player.item.IndexNumber, player.item.Name) : player.item.Name) : "" }
                Row { id: rightRow; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                    Repeater { model: player.layout.right; delegate: ControlLoader { controlId: modelData } } }
            }
        }
    }

    // the two questions the player can ask, over the controls
    Rectangle {
        visible: player.asking !== null || player.stillThere
        anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.82)
        MouseArea { anchors.fill: parent }
        Column {
            anchors.centerIn: parent; width: Math.min(420, parent.width - 48); spacing: 12
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: "white"; font.pixelSize: 24; font.bold: true; bottomPadding: 8
                text: player.stillThere ? "Are you still watching?" : player.item ? (player.item.Type === "Episode" ? Theme.episodeLine(player.item.ParentIndexNumber, player.item.IndexNumber, player.item.Name) : player.item.Name) : "" }
            Btn { id: first; objectName: "askFirst"; anchors.horizontalCenter: parent.horizontalCenter; primary: true; glyph: "play"
                text: player.stillThere ? "Keep watching" : player.asking ? "Resume from " + Util.clock(player.asking.at) : ""
                onVisibleChanged: if (visible) Qt.callLater(function () { first.forceActiveFocus(Qt.TabFocusReason) })
                KeyNavigation.down: second
                onClicked: if (player.stillThere) player.carryOn(); else player.answer(player.asking.at) }
            Btn { id: second; objectName: "askSecond"; anchors.horizontalCenter: parent.horizontalCenter; text: player.stillThere ? "Stop" : "Start from the beginning"
                KeyNavigation.up: first
                onClicked: if (player.stillThere) player.leave(); else player.answer(0) }
            Btn { anchors.horizontalCenter: parent.horizontalCenter; visible: !player.stillThere; text: "Back"; onClicked: player.leave() }
        }
    }

    // ---- pop-ups ----
    PlayerMenus { id: menus; player: player; anchors.fill: parent }

    // ---- small pieces ----
    component PlayerButton: Item {
        id: pb
        property string iconName
        property int size: player.layout.icon
        property string label: ""
        property bool pressed: false
        objectName: "button-" + iconName
        signal activated()
        width: size + 16; height: size + 16
        Rectangle { anchors.fill: parent; radius: Theme.hbo ? 2 : width / 2; color: pbHover.hovered && !Theme.netflix ? Qt.rgba(1, 1, 1, 0.14) : "transparent" }
        Icon { anchors.centerIn: parent; name: pb.iconName; size: pb.size; scale: pbHover.hovered && Theme.netflix ? 1.15 : 1; Behavior on scale { NumberAnimation { duration: 150 } } }
        HoverHandler { id: pbHover }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pb.activated() }
        ToolTip.visible: pbHover.hovered && label !== ""; ToolTip.text: label; ToolTip.delay: 600
    }
    component ControlLoader: Loader {
        id: cl
        property string controlId
        // in a small window the speed button makes way (the settings have the speed too)
        active: (controlId !== "next" || player.upNext !== null) && (controlId !== "speed" || player.width >= 620)
        visible: active
        sourceComponent: ({
            play: playC, back10: back10C, fwd10: fwd10C, volume: volumeC, next: nextC, episodes: episodesC, tracks: tracksC,
            speed: speedC, settings: settingsC, fullscreen: fullC
        })[controlId]
    }
    Component { id: playC; PlayerButton { iconName: player.video.paused ? "play" : "pause"; size: Theme.disney ? 50 : player.layout.icon; label: player.video.paused ? "Play" : "Pause"; onActivated: player.toggle() } }
    Component { id: back10C; PlayerButton { iconName: "back10"; size: Theme.disney ? 40 : player.layout.icon; label: "Back " + player.skip + " seconds"; onActivated: player.bump(-player.skip) } }
    Component { id: fwd10C; PlayerButton { iconName: "fwd10"; size: Theme.disney ? 40 : player.layout.icon; label: "Forward " + player.skip + " seconds"; onActivated: player.bump(player.skip) } }
    Component { id: nextC; PlayerButton { iconName: "next"; label: Theme.words.next; onActivated: player.playNext() } }
    Component { id: episodesC; PlayerButton { id: b; iconName: "episodes"; label: Theme.words.episodes; onActivated: { player.menuAnchor = b.mapToItem(player, b.width / 2, 0).x; player.menu = player.menu === "episodes" ? "" : "episodes" } } }
    Component { id: tracksC; PlayerButton { id: b; iconName: "speech"; label: Theme.words.audioSubtitles; onActivated: { player.menuAnchor = b.mapToItem(player, b.width / 2, 0).x; player.menu = player.menu === "tracks" ? "" : "tracks" } } }
    Component { id: speedC; PlayerButton { id: b; iconName: "speed"; label: Theme.words.speed; onActivated: { player.menuAnchor = b.mapToItem(player, b.width / 2, 0).x; player.menu = player.menu === "speed" ? "" : "speed" } } }
    Component { id: settingsC; PlayerButton { id: b; iconName: "settings"; label: Theme.words.playerSettings; onActivated: { player.menuAnchor = b.mapToItem(player, b.width / 2, 0).x; player.menu = player.menu === "settings" ? "" : "settings" } } }
    Component { id: fullC; PlayerButton { iconName: player.window && player.window.visibility === Window.FullScreen ? "exit-fullscreen" : "fullscreen"; label: "Full screen"; onActivated: player.toggleFullscreen() } }
    Component {
        id: volumeC
        Row {
            id: vol
            PlayerButton { iconName: player.video.muted || player.video.volume === 0 ? "mute" : "volume"; label: player.video.muted ? "Unmute" : "Mute"; onActivated: player.video.muted = !player.video.muted }
            Slider {
                id: vs; anchors.verticalCenter: parent.verticalCenter
                width: volHover.hovered || vs.pressed || volGrow.hovered ? 90 : 0; opacity: width > 0 ? 1 : 0; height: 24; from: 0; to: 130
                value: player.video.muted ? 0 : player.video.volume; onMoved: { player.video.muted = false; player.video.volume = value }
                Behavior on width { NumberAnimation { duration: 200 } }
                background: Rectangle { x: vs.leftPadding; y: vs.topPadding + vs.availableHeight / 2 - 2; width: vs.availableWidth; height: 4; radius: 2; color: "#55ffffff"
                    Rectangle { width: vs.visualPosition * parent.width; height: parent.height; radius: 2; color: Theme.netflix ? "white" : Theme.accent } }
                handle: Rectangle { x: vs.leftPadding + vs.visualPosition * (vs.availableWidth - width); y: vs.topPadding + vs.availableHeight / 2 - height / 2; width: 12; height: 12; radius: 6; color: "white" }
            }
            HoverHandler { id: volHover }
            Item { id: volGrow; property bool hovered: volHover.hovered; width: 0; height: 0; HoverHandler { id: vh2 } }
        }
    }
}
