pragma Singleton
import QtQuick
import Jellyflix
import "Util.js" as Util

/// Videos kept on this computer. One is fetched at a time; a finished one plays from disk, with or without the server.
QtObject {
    id: d
    property var list: []       // {id, server, userId, item, file, done, got, total, error, position, unsent, quality, subs, seen}
    property int version: 0     // bumps on every change, for bindings
    property string fetching: ""
    property int run: 0         // each fetch has a number, so an answer for one that was cancelled is ignored
    property var converting: null   // {playSessionId, subtitles} while the server converts the one being fetched
    property string playing: ""     // the one on screen is never deleted under the player
    property var trash: []          // files that couldn't be deleted yet, because something still had them open
    property bool tidying: false

    function load() {
        try { list = JSON.parse(Backend.setting("downloads", "[]")) } catch (e) { list = [] }
        try { trash = JSON.parse(Backend.setting("downloadTrash", "[]")) } catch (e) { trash = [] }
        empty()
        // one that was half way when the app closed starts again
        list.forEach(e => { if (!e.done) { e.got = 0; e.error = "" } else if (!Backend.fileExists(e.file)) { e.done = false; e.error = "The file is gone." } })
        changed()
        pump()
        later.restart()
    }
    function changed() { version++; Backend.setSetting("downloads", JSON.stringify(list)) }
    function mine() { version; var s = Api.session; return s ? list.filter(e => e.server === s.server && e.userId === s.userId) : [] }
    function entry(id) { return mine().find(e => e.id === id) || null }
    function ready(id) { var e = entry(id); return e && e.done && Backend.fileExists(e.file) ? e : null }
    // the subtitle files saved beside a smaller copy, for the player
    function subtitles(e) { return (e.subs || []).filter(s => Backend.fileExists(s.file)).map(s => ({ index: s.index, url: s.file, title: s.title, lang: s.lang })) }
    // a show's downloaded episodes in order: what comes next when there is no server to ask
    function episodesOf(seriesId) {
        return mine().filter(e => e.done && e.item.SeriesId === seriesId).map(e => e.item)
            .sort((a, b) => (a.ParentIndexNumber || 0) - (b.ParentIndexNumber || 0) || (a.IndexNumber || 0) - (b.IndexNumber || 0))
    }

    // TV episodes and films each have their own quality
    function qualityFor(item) { return item.Type === "Episode" ? Settings.downloadShows : Settings.downloadMovies }
    function add(items, note) {
        var s = Api.session, added = 0
        items.forEach(function (it) {
            if (["Movie", "Episode", "Video", "MusicVideo"].indexOf(it.Type) < 0 || entry(it.Id)) return
            var keep = {}
            ;["Id", "Name", "Type", "SeriesName", "SeriesId", "ParentIndexNumber", "IndexNumber", "ProductionYear", "RunTimeTicks", "ImageTags", "UserData"].forEach(k => { if (it[k] !== undefined) keep[k] = it[k] })
            list.push({ id: it.Id, server: s.server, userId: s.userId, item: keep, file: "", done: false, got: 0, total: 0, error: "", position: 0, unsent: false, quality: qualityFor(keep), subs: [], seen: false })
            added++
        })
        changed()
        if (added) Toast.show(note || (added === 1 ? "Downloading" : "Downloading " + added + " videos"))
        else if (!note) Toast.show("Already in your downloads")
        pump()
    }
    // A page hands over a copy of an entry, so the one in the list is found by what it is, never by being the same object.
    function held(e) { return list.find(x => key(x) === key(e)) }
    function remove(e) {
        var real = held(e)
        if (!real) return
        if (fetching === key(real)) stopFetching()
        discard([real.file].concat((real.subs || []).map(s => s.file)))
        list = list.filter(x => x !== real)
        changed()
        pump()
    }
    function discard(paths) {
        var stuck = paths.filter(p => p && !Backend.removeFile(p))
        if (stuck.length) { trash = trash.concat(stuck); Backend.setSetting("downloadTrash", JSON.stringify(trash)) }
    }
    function empty() {
        if (!trash.length) return
        trash = trash.filter(p => !Backend.removeFile(p))
        Backend.setSetting("downloadTrash", JSON.stringify(trash))
    }
    function retry(e) {
        var real = held(e)
        if (!real) return
        real.error = ""; real.quality = qualityFor(real.item); changed(); pump()
    }
    function key(e) { return e.server + "|" + e.userId + "|" + e.id }

    // ---- fetching ----
    function pump() {
        if (fetching !== "" || !Api.session) return
        var next = mine().find(e => !e.done && !e.error)
        if (!next) return
        fetching = key(next); run++
        converting = null
        var cap = Api.qualities[next.quality]
        if (cap) convert(next, cap, run); else asItIs(next, next.id)
    }
    function asItIs(e, sourceId) { Backend.saveFile(Api.session.server + "/Items/" + Util.seg(sourceId) + "/Download", e.id, Api.session.token) }
    // A smaller copy: the server is asked how, and converts it unless it is small enough already.
    function convert(e, cap, mine) {
        var gone = () => {
            if (mine !== run) return true
            if (Api.session && Api.session.server === e.server && Api.session.userId === e.userId) return false
            fetching = ""; pump(); return true     // signed in as someone else since: it waits for its owner
        }
        Api.get("/Users/Me", function (me) {
            if (gone()) return
            // to the server, converting is playing and not downloading, so its rule about downloading is kept here
            if (me.ok && me.data.Policy && me.data.Policy.EnableContentDownloading === false) { failed("This account isn't allowed to download on the server."); return }
            Api.negotiate(e.id, cap, "", false, undefined, function (n) {
                if (gone()) return
                if (n.error) { failed(n.error); return }
                if (n.source.SupportsDirectPlay) { e.quality = "original"; changed(); asItIs(e, n.source.Id); return }
                if (!n.converted) { failed("The server won't convert this one. Set the download quality to Original in Settings, then try again."); return }
                // the converted video has no subtitles in it, so the text ones are saved beside it, your language first
                var first = s => String(s.lang).indexOf(Settings.subtitleLang.slice(0, 2)) === 0 ? 0 : 1
                var subs = Api.sidecars(e.id, n.source, true).filter(s => s.text).sort((a, b) => first(a) - first(b)).slice(0, 8)
                converting = { playSessionId: n.playSessionId, subtitles: subs }
                Backend.saveStream(Api.session.server + n.source.TranscodingUrl, e.id, Api.session.token, subs.map(s => s.url))
            })
        })
    }
    function stopFetching() {
        run++
        Backend.cancelFile()
        if (converting) Api.stopConverting(converting.playSessionId)
        converting = null; fetching = ""
    }
    function failed(why) {
        var e = list.find(x => key(x) === fetching)
        if (converting) Api.stopConverting(converting.playSessionId)
        converting = null; fetching = ""
        if (e) { e.error = why; changed(); Toast.show("Couldn't download “" + e.item.Name + "”: " + why) }
        pump()
    }
    property var fromBackend: Connections {
        target: Backend
        function onFileProgress(got, total) {
            var e = d.list.find(x => d.key(x) === d.fetching)
            if (e) { e.got = got; e.total = total; d.version++ }
        }
        function onFileDone(path, error, saved) {
            if (error) { d.failed(error); return }
            var e = d.list.find(x => d.key(x) === d.fetching), was = d.converting
            if (was) Api.stopConverting(was.playSessionId)
            d.converting = null; d.fetching = ""
            if (e) {
                e.done = true; e.file = path; e.error = ""
                e.subs = was ? was.subtitles.map((s, i) => ({ file: saved[i], index: s.index, title: s.title, lang: s.lang })).filter(s => s.file) : []
                d.changed()
            }
            d.pump()
        }
    }

    // ---- keep the next episodes ready (Settings): a finished episode makes way for the ones after it ----
    function started(id) {
        playing = id
        var e = entry(id)
        if (e && e.seen) { e.seen = false; changed() }     // being watched again, so it stays
    }
    function stopped(id, watchedThrough) {
        playing = ""
        var e = entry(id)
        if (e && watchedThrough && Settings.keepNext > 0 && e.item.Type === "Episode" && e.item.SeriesId) { e.seen = true; changed() }
        later.restart()
    }
    function tidy() {
        empty()
        if (tidying || !Api.session || Settings.keepNext === 0) return
        var e = mine().find(x => x.seen && x.id !== playing)
        if (!e) return
        if (e.unsent) { sendUnsent(); return }      // the server hears where you got to before the file goes
        tidying = true
        Api.get("/Shows/" + Util.seg(e.item.SeriesId) + "/Episodes?UserId=" + Api.session.userId + "&Fields=Overview,RunTimeTicks", function (r) {
            tidying = false
            // no server just now: the episode stays until there is one (a show the server no longer has is simply finished with)
            if ((!r.ok && r.status !== 404) || !held(e) || e.id === playing) return
            var all = ((r.ok && r.data.Items) || []).filter(x => x.LocationType !== "Virtual" && (x.ParentIndexNumber !== 0 || e.item.ParentIndexNumber === 0))
            var at = all.findIndex(x => x.Id === e.id)
            var next = at < 0 ? [] : all.slice(at + 1).filter(x => !(x.UserData && x.UserData.Played) && !(entry(x.Id) || {}).seen).slice(0, Settings.keepNext)
            remove(e)
            add(next, "Downloading the next episode" + (next.length > 1 ? "s" : ""))
            tidy()
        })
    }
    // a moment after the player closes, so that it has let go of the file; then now and again while something is waiting
    property var later: Timer { interval: 2000; onTriggered: d.tidy() }
    property var again: Timer { interval: 300000; repeat: true; running: d.version >= 0 && d.list.some(e => e.seen); onTriggered: d.tidy() }

    // where you got to in a downloaded video, kept until the server has been told
    function watched(id, seconds, sent) {
        var e = entry(id)
        if (!e) return
        e.position = seconds; e.unsent = !sent
        changed()
    }
    function sendUnsent() {
        mine().filter(e => e.unsent).forEach(function (e) {
            Api.report("Stopped", e.id, { source: { Id: e.id }, playSessionId: "offline" }, e.position, true, function (ok) { if (ok) { e.unsent = false; d.changed(); d.tidy() } })
        })
    }
}
