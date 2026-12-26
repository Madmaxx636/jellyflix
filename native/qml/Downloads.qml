pragma Singleton
import QtQuick
import Jellyflix
import "Util.js" as Util

/// Videos kept on this computer. One is fetched at a time; a finished one plays from disk, with or without the server.
QtObject {
    id: d
    property var list: []       // {id, server, userId, item, file, done, got, total, error, position, unsent}
    property int version: 0     // bumps on every change, for bindings
    property string fetching: ""

    function load() {
        try { list = JSON.parse(Backend.setting("downloads", "[]")) } catch (e) { list = [] }
        // one that was half way when the app closed starts again
        list.forEach(e => { if (!e.done) { e.got = 0; e.error = "" } else if (!Backend.fileExists(e.file)) { e.done = false; e.error = "The file is gone." } })
        changed()
        pump()
    }
    function changed() { version++; Backend.setSetting("downloads", JSON.stringify(list)) }
    function mine() { version; var s = Api.session; return s ? list.filter(e => e.server === s.server && e.userId === s.userId) : [] }
    function entry(id) { return mine().find(e => e.id === id) || null }
    function ready(id) { var e = entry(id); return e && e.done && Backend.fileExists(e.file) ? e : null }

    function add(items) {
        var s = Api.session, added = 0
        items.forEach(function (it) {
            if (["Movie", "Episode", "Video", "MusicVideo"].indexOf(it.Type) < 0 || entry(it.Id)) return
            var keep = {}
            ;["Id", "Name", "Type", "SeriesName", "SeriesId", "ParentIndexNumber", "IndexNumber", "ProductionYear", "RunTimeTicks", "ImageTags", "UserData"].forEach(k => { if (it[k] !== undefined) keep[k] = it[k] })
            list.push({ id: it.Id, server: s.server, userId: s.userId, item: keep, file: "", done: false, got: 0, total: 0, error: "", position: 0, unsent: false })
            added++
        })
        changed()
        Toast.show(added ? (added === 1 ? "Downloading" : "Downloading " + added + " videos") : "Already in your downloads")
        pump()
    }
    function remove(e) {
        if (fetching === key(e)) { Backend.cancelFile(); fetching = "" }
        if (e.file) Backend.removeFile(e.file)
        list = list.filter(x => x !== e)
        changed()
        pump()
    }
    function retry(e) { e.error = ""; changed(); pump() }
    function key(e) { return e.server + "|" + e.userId + "|" + e.id }
    function pump() {
        if (fetching !== "" || !Api.session) return
        var next = mine().find(e => !e.done && !e.error)
        if (!next) return
        fetching = key(next)
        Backend.saveFile(Api.session.server + "/Items/" + Util.seg(next.id) + "/Download", next.id, Api.session.token)
    }
    property var fromBackend: Connections {
        target: Backend
        function onFileProgress(got, total) {
            var e = d.list.find(x => d.key(x) === d.fetching)
            if (e) { e.got = got; e.total = total; d.version++ }
        }
        function onFileDone(path, error) {
            var e = d.list.find(x => d.key(x) === d.fetching)
            d.fetching = ""
            if (e) {
                e.done = !error; e.file = path; e.error = error
                d.changed()
                if (error) Toast.show("Couldn't download “" + e.item.Name + "”: " + error)
            }
            d.pump()
        }
    }
    // where you got to in a downloaded video, kept until the server has been told
    function watched(id, seconds, sent) {
        var e = entry(id)
        if (!e) return
        e.position = seconds; e.unsent = !sent
        changed()
    }
    function sendUnsent() {
        mine().filter(e => e.unsent).forEach(function (e) {
            Api.report("Stopped", e.id, { source: { Id: e.id }, playSessionId: "offline" }, e.position, true, function (ok) { if (ok) { e.unsent = false; d.changed() } })
        })
    }
}
