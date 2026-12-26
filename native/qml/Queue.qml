pragma Singleton
import QtQuick
import Jellyflix

/// What plays after the current video: titles added with "Play next" or "Add to queue", or the rest of a "Play all" / "Shuffle".
QtObject {
    id: q
    property var list: []

    function addNext(items) { list = items.concat(list) }
    function add(items) { list = list.concat(items) }
    function take() { var first = list[0]; list = list.slice(1); return first || null }
    function removeAt(i) { var l = list.slice(); l.splice(i, 1); list = l }
    function clear() { list = [] }
    function shuffled(items) {
        var out = items.slice()
        for (var i = out.length - 1; i > 0; i--) { var j = Math.floor(Math.random() * (i + 1)); var t = out[i]; out[i] = out[j]; out[j] = t }
        return out
    }

    /// The videos behind a title: a show's episodes, a collection's films and shows, or the title itself. `done` gets a list.
    function expand(item, done) {
        if (item.Type === "Series") { Api.episodes(item.Id, done); return }
        if (item.Type !== "BoxSet") { done([item]); return }
        Api.items({ parentId: item.Id, types: ["Movie", "Series"], sortBy: "ProductionYear,SortName", lean: true }, function (r) {
            var parts = new Array(r.items.length), left = r.items.length
            if (!left) { done([]); return }
            r.items.forEach(function (it, i) { expand(it, function (videos) { parts[i] = videos; if (--left === 0) done([].concat.apply([], parts)) }) })
        })
    }
    /// Plays these in order (or shuffled); what was queued before is replaced.
    function play(items, shuffle) {
        if (!items.length) { Toast.show("There is nothing here to play."); return }
        var order = shuffle ? shuffled(items) : items.slice()
        list = order.slice(1)
        Nav.play(order[0], { fromList: true, start: 0 })
    }
    function playAll(item, shuffle) { expand(item, videos => play(videos, shuffle)) }
    function queue(item, next) {
        expand(item, function (videos) {
            if (!videos.length) { Toast.show("There is nothing here to queue."); return }
            if (next) addNext(videos); else add(videos)
            Toast.show(videos.length === 1 ? "“" + videos[0].Name + "” " + (next ? "plays next" : "was added to the queue") : videos.length + " videos added to the queue")
        })
    }
}
