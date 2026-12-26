pragma Singleton
import QtQuick
import Jellyflix

/// What the other people on the server are watching. Jellyfin only tells an administrator account who is watching and what
/// they have watched; watch together groups are open to everyone.
QtObject {
    id: others
    property bool admin: false
    property bool known: false        // whether the server has been asked if this is an administrator
    property bool loaded: false       // "now" has been answered at least once
    property var now: []              // [{ userId, userName, device, paused, position, item, group }]
    property var nowCards: []         // the same titles for a row of cards; only replaced when someone starts or stops
    property var openGroups: []       // watch together groups not already shown beside someone
    property var people: []           // [{ id, name, titles }]: what each person has watched most
    property var popular: []          // what they watch that you haven't started
    property string error: ""
    property bool gathering: false    // watch histories are being read

    property string account: ""       // whose answers these are
    property double historyAt: 0
    property var titles: ({})         // titles by id, as this account sees them
    property string shownNow: ""
    property string shownHistory: ""

    function clear() {
        account = ""; admin = false; known = false; loaded = false; error = ""; gathering = false; historyAt = 0; titles = ({})
        shownNow = ""; shownHistory = ""; now = []; nowCards = []; openGroups = []; people = []; popular = []
    }

    /// Asks again: who is watching each time, watch histories when the ones held are ten minutes old.
    function refresh() {
        if (!Api.session) { clear(); return }
        var mine = Api.accountKey(Api.session)
        if (mine !== account) { clear(); account = mine }
        if (!known) {
            Api.get("/Users/Me", function (r) {
                if (mine !== account || known) return
                if (!r.ok) { error = Api.why(r); return }
                admin = !!(r.data.Policy && r.data.Policy.IsAdministrator)
                known = true
                refresh()
            })
            return
        }
        if (!admin) { Sync.groups(function (list, why) { if (mine === account) { error = why; openGroups = list; loaded = true } }); return }
        readNow(mine)
        if (!gathering && Date.now() - historyAt > 600000) readHistory(mine)
    }

    // ---- who is watching ----
    function readNow(mine) {
        Api.get("/Sessions?activeWithinSeconds=900", function (r) {
            if (mine !== account) return
            error = Api.why(r)
            if (!r.ok) return
            var playing = (r.data || []).filter(s => s.UserId && s.UserId !== Api.session.userId && s.NowPlayingItem && s.NowPlayingItem.MediaType !== "Audio")
            fetch(mine, playing.map(s => s.NowPlayingItem.Id).filter(id => !titles[id]), function () {
                Sync.groups(function (groups) {
                    if (mine !== account) return
                    now = playing.map(function (s) {
                        var state = s.PlayState || {}
                        return { userId: s.UserId, userName: s.UserName || "Someone", device: s.DeviceName || s.Client || "", paused: !!state.IsPaused, position: (state.PositionTicks || 0) / 1e7,
                                 item: titles[s.NowPlayingItem.Id] || s.NowPlayingItem, group: groups.find(g => (g.Participants || []).indexOf(s.UserName) >= 0) || null }
                    })
                    openGroups = groups.filter(g => !now.some(e => e.group && e.group.GroupId === g.GroupId))
                    var key = now.map(e => e.userId + "/" + e.item.Id).join()
                    if (key !== shownNow) { shownNow = key; nowCards = now.map(e => Object.assign({}, e.item, { badge: e.userName + " is watching" })) }
                    loaded = true
                })
            })
        })
    }

    /// Reads these titles (a hundred at a time) into `titles`.
    function fetch(mine, ids, then) {
        if (!ids.length) { then(); return }
        Api.items({ ids: ids.slice(0, 100), lean: true }, function (r) {
            if (mine !== account) return
            r.items.forEach(it => titles[it.Id] = it)
            fetch(mine, ids.slice(100), then)
        })
    }

    // ---- what they have watched ----
    function readHistory(mine) {
        gathering = true
        var query = "&Recursive=true&IncludeItemTypes=Movie,Episode&Filters=IsPlayed&SortBy=DatePlayed&SortOrder=Descending&Limit=500&EnableImages=false&EnableTotalRecordCount=false"
        Api.get("/Users", function (u) {
            if (mine !== account) return
            if (!u.ok) { gathering = false; error = Api.why(u); return }
            var everyone = (u.data || []).filter(p => p.Id !== Api.session.userId && !(p.Policy && p.Policy.IsDisabled))
                .sort((a, b) => String(b.LastActivityDate || "").localeCompare(String(a.LastActivityDate || ""))).slice(0, 20)
            // your own comes first in the list, then everyone's, three requests at a time
            var ids = [Api.session.userId].concat(everyone.map(p => p.Id)), lists = [], next = 0, active = 0, left = ids.length
            var pump = function () {
                while (active < 3 && next < ids.length) (function (i) {
                    active++
                    Api.get("/Items?userId=" + ids[i] + query, function (r) {
                        if (mine !== account) return
                        lists[i] = r.ok ? r.data.Items : []
                        active--
                        if (--left > 0) pump(); else tally(mine, everyone, lists.slice(1), lists[0])
                    })
                })(next++)
            }
            pump()
        })
    }

    /// An episode counts towards its show.
    function titleId(it) { return it.Type === "Episode" && it.SeriesId ? it.SeriesId : it.Id }
    function mostPlayed(a, b) { return b.plays - a.plays || b.last.localeCompare(a.last) }
    function started(it) { var d = it.UserData || {}; return !!d.Played || d.PlaybackPositionTicks > 0 || d.PlayedPercentage > 0 }

    function tally(mine, everyone, lists, own) {
        var seen = {}, all = {}
        own.forEach(it => seen[titleId(it)] = true)
        var each = everyone.map(function (p, i) {
            var t = {}
            lists[i].forEach(function (it) {
                var id = titleId(it), d = it.UserData || {}, x = t[id] || (t[id] = { id: id, plays: 0, last: "" })
                x.plays += Math.max(1, d.PlayCount || 0)
                if (String(d.LastPlayedDate || "") > x.last) x.last = d.LastPlayedDate
            })
            var ranked = Object.keys(t).map(k => t[k]).sort(mostPlayed)
            ranked.forEach(function (x) {
                var a = all[x.id] || (all[x.id] = { id: x.id, watchers: 0, plays: 0, last: "" })
                a.watchers++; a.plays += x.plays
                if (x.last > a.last) a.last = x.last
            })
            return { id: p.Id, name: p.Name, ranked: ranked.slice(0, 20) }
        })
        // liked by the most people first, then played most
        var suggest = Object.keys(all).filter(id => !seen[id]).map(k => all[k]).sort((a, b) => b.watchers - a.watchers || mostPlayed(a, b)).slice(0, 40)
        var want = {}
        each.forEach(p => p.ranked.forEach(x => want[x.id] = true))
        suggest.forEach(x => want[x.id] = true)
        fetch(mine, Object.keys(want), function () {
            var lineUp = each.map(p => ({ id: p.id, name: p.name, titles: p.ranked.map(x => titles[x.id]).filter(Boolean) })).filter(p => p.titles.length)
            var fresh = suggest.map(x => titles[x.id]).filter(it => it && !started(it)).slice(0, 20)
            // the rows on screen are only rebuilt when what is in them changes
            var key = lineUp.map(p => p.id + ":" + p.titles.map(t => t.Id).join()).join(";") + "|" + fresh.map(t => t.Id).join()
            if (key !== shownHistory) { shownHistory = key; people = lineUp; popular = fresh }
            historyAt = Date.now(); gathering = false
        })
    }
}
