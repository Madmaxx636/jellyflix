pragma Singleton
import QtQuick
import Jellyflix
import "Util.js" as Util

/// Everything the app asks a Jellyfin server. Each call takes a callback that gets {ok, status, data, error, cert}.
QtObject {
    id: api

    property var session: null // {server, token, userId, userName}
    // Everyone who has signed in on this computer and not signed out, so switching doesn't mean typing the password again.
    property var accounts: []
    function accountKey(a) { return a.server + "|" + a.userId }
    function keepAccounts(list) { accounts = list; Backend.setSetting("accounts", JSON.stringify(list)) }
    function forget(a) { keepAccounts(accounts.filter(x => accountKey(x) !== accountKey(a))) }
    /// Back to the sign-in screen, staying signed in.
    function suspend() { session = null; Backend.removeSetting("session") }
    readonly property string fields: "Overview,Genres,ProductionYear,OfficialRating,CommunityRating,RunTimeTicks"
    readonly property string leanFields: "ProductionYear,OfficialRating,RunTimeTicks"

    signal signedOut(string why)

    function load() {
        try { accounts = JSON.parse(Backend.setting("accounts", "[]")) } catch (e) { accounts = [] }
        var s = Backend.setting("session", "")
        if (s) { try { session = JSON.parse(s) } catch (e) { session = null } }
        if (session) save(session)
    }
    /// Tells the server this sign-in is over (so it doesn't keep a live session and a device entry for it), then forgets it here.
    function signOut() {
        if (session) { call("POST", "/Sessions/Logout", null, function () {}); forget(session) }
        save(null)
    }
    function save(s) {
        session = s
        if (s) keepAccounts([s].concat(accounts.filter(x => accountKey(x) !== accountKey(s))))
        if (s) Backend.setSetting("session", JSON.stringify(s)); else Backend.removeSetting("session")
    }

    // ----- plumbing -----
    function raw(method, url, body, token, cb) {
        Backend.request(method, url, body ? JSON.stringify(body) : "", token || "", function (r) {
            if (r.status === 401 && token && session) { forget(session); save(null); signedOut("The server ended your session. Please sign in again.") }
            // A 2xx that is not JSON is not Jellyfin talking (a proxy's error page, a captive portal). Callers read r.data, so treat it as a failure
            // instead of letting them trip over it and leave a page loading for ever.
            if (r.ok && r.data === undefined && r.text) { r.ok = false; r.error = "The server answered with something that isn't Jellyfin's data." }
            cb(r)
        })
    }
    function call(method, path, body, cb) { raw(method, session.server + path, body, session.token, cb) }
    function get(path, cb) { call("GET", path, null, cb) }

    /// Some routes moved between versions: try the current one, then the older spelling when a server doesn't know it.
    property var worked: ({})
    function firstThatExists(name, paths, cb) {
        var order = []
        var w = worked[session.server + "|" + name]
        if (w !== undefined) order.push(w)
        for (var i = 0; i < paths.length; i++) if (order.indexOf(i) < 0) order.push(i)
        var tryAt = function (n) {
            get(paths[order[n]], function (r) {
                if (r.ok) { worked[session.server + "|" + name] = order[n]; cb(r); return }
                if ((r.status === 404 || r.status === 405) && n + 1 < order.length) { tryAt(n + 1); return }
                cb(r)
            })
        }
        tryAt(0)
    }

    function itemsQuery(q) {
        var p = ["userId=" + session.userId, "Fields=" + (q.fields ? q.fields : (q.lean ? leanFields : fields)),
                 "EnableTotalRecordCount=" + (q.start ? "false" : "true"), "CollapseBoxSetItems=false", "Recursive=true"]
        if (q.parentId) p.push("ParentId=" + q.parentId)
        if (q.types && q.types.length) p.push("IncludeItemTypes=" + q.types.join(","))
        if (q.genres && q.genres.length) p.push("Genres=" + encodeURIComponent(q.genres.join("|")))
        if (q.filters && q.filters.length) p.push("Filters=" + q.filters.join(","))
        if (q.sortBy) { p.push("SortBy=" + q.sortBy); p.push("SortOrder=" + (q.sortOrder || "Ascending")) }
        if (q.start) p.push("StartIndex=" + q.start)
        if (q.limit) p.push("Limit=" + q.limit)
        if (q.search) p.push("SearchTerm=" + encodeURIComponent(q.search))
        if (q.noImages) p.push("EnableImages=false")
        if (q.ids && q.ids.length) p.push("Ids=" + q.ids.join(","))
        if (q.tags && q.tags.length) p.push("Tags=" + encodeURIComponent(q.tags.join("|")))
        if (q.albumArtistIds && q.albumArtistIds.length) p.push("AlbumArtistIds=" + q.albumArtistIds.join(","))
        if (q.years && q.years.length) p.push("Years=" + q.years.join(","))
        if (q.rating) p.push("OfficialRatings=" + encodeURIComponent(q.rating))
        if (q.resolution === "4k") p.push("Is4K=true"); else if (q.resolution === "hd") p.push("IsHD=true"); else if (q.resolution === "sd") p.push("IsHD=false")
        if (q.letter === "#") p.push("NameLessThan=A"); else if (q.letter) p.push("NameStartsWith=" + encodeURIComponent(q.letter))
        return p.join("&")
    }

    // ----- signing in -----
    function findServer(input, cb) {
        var tried = Util.addressCandidates(input)
        if (!tried.length) { cb({ error: "“" + String(input).trim() + "” doesn't look like a server address. Try something like 192.168.1.10:8096 or https://jellyfin.example.com" }); return }
        var results = new Array(tried.length), left = tried.length
        tried.forEach(function (base, i) {
            raw("GET", base + "/System/Info/Public", null, "", function (r) {
                var info = r.ok && r.data && (r.data.ServerName || r.data.Version || r.data.ProductName) ? r.data : null
                results[i] = { base: base, info: info, cert: r.cert }
                if (--left === 0) {
                    var hit = results.find(x => x.info)
                    if (hit) { cb({ server: hit.base, info: hit.info, tried: tried }); return }
                    var untrusted = results.find(x => x.cert)
                    if (untrusted) { cb({ cert: untrusted.cert, server: untrusted.base, tried: tried }); return }
                    cb({ server: tried[0], info: null, tried: tried })
                }
            })
        })
    }

    function login(serverInput, user, password, cb) {
        findServer(serverInput, function (found) {
            if (found.error) { cb({ error: found.error }); return }
            if (found.cert) { cb({ cert: found.cert }); return }
            raw("POST", found.server + "/Users/AuthenticateByName", { Username: user, Pw: password }, "", function (r) {
                if (r.ok && r.data && r.data.AccessToken) {
                    cb({ session: { server: found.server, token: r.data.AccessToken, userId: r.data.User.Id, userName: r.data.User.Name, avatarTag: r.data.User.PrimaryImageTag || "" } })
                    return
                }
                cb({ error: explain(r, found) })
            })
        })
    }

    function explain(r, found) {
        var where = found.server + (found.info && found.info.Version ? ", Jellyfin " + found.info.Version : "")
        var said = r.text ? " The server said: “" + r.text.replace(/<[^>]+>/g, " ").replace(/\s+/g, " ").trim().slice(0, 160) + "”." : ""
        if (r.status === 401) return "Wrong username or password."
        if (r.cert) return "The server's certificate isn't trusted."
        if (!found.info) return "That address answered, but not like Jellyfin does" + (r.status ? " (" + r.status + ")" : "") + ". Check the address, and any proxy or sub-path in front of Jellyfin. (" + found.server + ")"
        if (r.status === 400) return "The server refused the sign-in request (400 Bad Request)." + said + " (" + where + ")"
        if (r.status === 403) return "Access denied (403)." + said + " (" + where + ")"
        if (r.status === 404) return "Jellyfin didn't find the sign-in address (404). If it lives under a sub-path such as example.com/jellyfin, include that in the address. (" + where + ")"
        if (!r.status) return "Couldn't reach the server. Tried " + found.tried.join(", ") + ". Check the address, that the server is running, and that this computer can reach it."
        return "Sign-in failed (" + r.status + ")." + said + " (" + where + ")"
    }

    // ----- the library -----
    function browsable(v) { return ["movies", "tvshows", "boxsets", "homevideos", "mixed", "music", "livetv", ""].indexOf((v.CollectionType || "").toLowerCase()) >= 0 }
    /// What went wrong, in words, for a page to show; "" when nothing did.
    function why(r) { return r.ok ? "" : (r.status ? "the server answered " + r.status : (r.error || "no answer")) }
    function views(cb) { firstThatExists("views", ["/UserViews?userId=" + session.userId, "/Users/" + session.userId + "/Views"], r => cb(r.ok ? r.data.Items.filter(browsable) : [], why(r))) }
    /// Continue Watching is the canary: if even that fails it's a sign-in or connection problem worth showing.
    function probe(cb) { firstThatExists("resume", ["/UserItems/Resume?userId=" + session.userId + "&Limit=1", "/Users/" + session.userId + "/Items/Resume?Limit=1"], r => cb(r.ok ? "" : (r.status ? "the server answered " + r.status : (r.error || "no answer")))) }
    function resume(cb) { firstThatExists("resume", ["/UserItems/Resume?userId=" + session.userId + "&Limit=20&MediaTypes=Video&Fields=" + leanFields, "/Users/" + session.userId + "/Items/Resume?Limit=20&MediaTypes=Video&Fields=" + leanFields], r => cb(r.ok ? r.data.Items : [])) }
    function nextUp(cb) { get("/Shows/NextUp?UserId=" + session.userId + "&Limit=20&Fields=" + leanFields, r => cb(r.ok ? r.data.Items : [])) }
    function latest(type, cb) { firstThatExists("latest", ["/Items/Latest?userId=" + session.userId + "&Limit=20&IncludeItemTypes=" + type + "&GroupItems=false&Fields=" + fields, "/Users/" + session.userId + "/Items/Latest?Limit=20&IncludeItemTypes=" + type + "&GroupItems=false&Fields=" + fields], r => cb(r.ok ? r.data : [])) }
    function items(q, cb) { get("/Items?" + itemsQuery(q), r => cb(r.ok ? { items: r.data.Items, total: r.data.TotalRecordCount === undefined ? r.data.Items.length : r.data.TotalRecordCount } : { items: [], total: 0, error: why(r) })) }
    function item(id, cb) { firstThatExists("item", ["/Items/" + Util.seg(id) + "?userId=" + session.userId, "/Users/" + session.userId + "/Items/" + Util.seg(id)], r => cb(r.ok ? r.data : null, r)) }
    function episodes(seriesId, cb) { get("/Shows/" + Util.seg(seriesId) + "/Episodes?UserId=" + session.userId + "&Fields=Overview,RunTimeTicks", r => cb(r.ok ? r.data.Items : [])) }
    function similar(id, cb) { get("/Items/" + Util.seg(id) + "/Similar?UserId=" + session.userId + "&Limit=12", r => cb(r.ok ? r.data.Items : [])) }
    function search(term, cb) { items({ types: ["Movie", "Series"], search: term, limit: 60, lean: true }, r => cb(r.items)) }
    function setFavorite(id, on, cb) { call(on ? "POST" : "DELETE", "/UserFavoriteItems/" + Util.seg(id) + "?userId=" + session.userId, null, r => { if (r.status === 404 || r.status === 405) call(on ? "POST" : "DELETE", "/Users/" + session.userId + "/FavoriteItems/" + Util.seg(id), null, x => cb && cb(x.ok)); else if (cb) cb(r.ok) }) }
    function setPlayed(id, on, cb) { call(on ? "POST" : "DELETE", "/UserPlayedItems/" + Util.seg(id) + "?userId=" + session.userId, null, r => { if (r.status === 404 || r.status === 405) call(on ? "POST" : "DELETE", "/Users/" + session.userId + "/PlayedItems/" + Util.seg(id), null, x => cb && cb(x.ok)); else if (cb) cb(r.ok) }) }

    /// The years and age ratings that exist among these titles, for the filter lists.
    function filterValues(opts, cb) {
        var p = ["userId=" + session.userId, "IncludeItemTypes=" + opts.types.join(",")]
        if (opts.parentId) p.push("ParentId=" + opts.parentId)
        get("/Items/Filters?" + p.join("&"), r => cb(r.ok ? { years: r.data.Years || [], ratings: r.data.OfficialRatings || [] } : { years: [], ratings: [] }))
    }

    function artists(parentId, start, limit, cb) {
        get("/Artists/AlbumArtists?userId=" + session.userId + "&ParentId=" + parentId + "&SortBy=SortName&StartIndex=" + start + "&Limit=" + limit,
            r => cb(r.ok ? { items: r.data.Items, total: r.data.TotalRecordCount } : { items: [], total: 0, error: why(r) }))
    }
    function audioUrl(id) { return session.server + "/Audio/" + Util.seg(id) + "/stream?static=true&DeviceId=" + encodeURIComponent(Backend.deviceId) + "&ApiKey=" + encodeURIComponent(session.token) }

    // ----- Live TV -----
    function channels(cb) { get("/LiveTv/Channels?userId=" + session.userId + "&AddCurrentProgram=true&EnableImages=true", r => cb(r.ok ? r.data.Items : [], why(r))) }
    function programs(channelId, cb) { get("/LiveTv/Programs?userId=" + session.userId + "&ChannelIds=" + Util.seg(channelId) + "&HasAired=false&SortBy=StartDate&Limit=40&Fields=Overview", r => cb(r.ok ? r.data.Items : [])) }
    function recordings(cb) { get("/LiveTv/Recordings?userId=" + session.userId + "&Fields=" + leanFields, r => cb(r.ok ? r.data.Items : [])) }
    function timers(cb) { get("/LiveTv/Timers", r => cb(r.ok ? r.data.Items : [])) }
    function record(programId, cb) {
        get("/LiveTv/Timers/Defaults?programId=" + Util.seg(programId), function (d) {
            if (!d.ok) { cb(false, why(d)); return }
            call("POST", "/LiveTv/Timers", d.data, r => cb(r.ok, why(r)))
        })
    }
    function cancelTimer(id, cb) { call("DELETE", "/LiveTv/Timers/" + Util.seg(id), null, r => cb(r.ok, why(r))) }
    function closeLive(liveStreamId) { if (session) call("POST", "/LiveStreams/Close?liveStreamId=" + encodeURIComponent(liveStreamId), null, function () {}) }

    function genres(opts, cb) {
        var p = ["userId=" + session.userId, "SortBy=SortName", "SortOrder=Ascending", "IncludeItemTypes=" + ((opts && opts.types) || ["Movie", "Series"]).join(",")]
        if (opts && opts.parentId) p.push("ParentId=" + opts.parentId)
        get("/Genres?" + p.join("&"), r => cb(r.ok ? r.data.Items.map(g => g.Name) : [], why(r)))
    }
    /// (Newest first: asking the server for a random sample of a big library is slow.)
    function byGenre(genre, cb) { items({ types: ["Movie", "Series"], genres: [genre], sortBy: "DateCreated", sortOrder: "Descending", limit: 20, lean: true }, r => cb(r.items)) }
    function recommendations(cb) { get("/Movies/Recommendations?userId=" + session.userId + "&categoryLimit=3&itemLimit=14&Fields=" + leanFields, r => cb(r.ok ? r.data : [])) }
    function extras(id, cb) {
        var out = [], left = 2
        var done = function () { if (--left === 0) cb(out) }
        get("/Items/" + Util.seg(id) + "/LocalTrailers?userId=" + session.userId, r => { if (r.ok) out = r.data.concat(out); done() })
        get("/Items/" + Util.seg(id) + "/SpecialFeatures?userId=" + session.userId, r => { if (r.ok) out = out.concat(r.data); done() })
    }
    function searchPeople(term, cb) { items({ types: ["Person"], search: term, limit: 24 }, r => cb(r.items)) }
    function publicInfo(cb) { raw("GET", session.server + "/System/Info/Public", null, "", r => cb(r.ok ? r.data : null)) }
    function publicUsers(server, cb) { raw("GET", server + "/Users/Public", null, "", r => cb(r.ok && Array.isArray(r.data) ? r.data.filter(u => u.Id && u.Name) : [])) }
    function segments(id, cb) { get("/MediaSegments/" + Util.seg(id), r => cb(r.ok && r.data.Items ? r.data.Items.map(x => ({ type: String(x.Type), start: x.StartTicks / 1e7, end: x.EndTicks / 1e7 })) : [])) }

    // ----- pictures -----
    function image(id, tag, w, type) { if (!session) return ""; return session.server + "/Items/" + Util.seg(id) + "/Images/" + (type || "Primary") + "?maxWidth=" + w + (tag ? "&tag=" + encodeURIComponent(tag) : "") }
    function poster(it, w) {
        w = w || 400
        if (!session) return ""
        if (it.Type === "Episode" && it.SeriesId) return session.server + "/Items/" + Util.seg(it.SeriesId) + "/Images/Primary?maxWidth=" + w
        return it.ImageTags && it.ImageTags.Primary ? image(it.Id, it.ImageTags.Primary, w) : ""
    }
    function thumb(it, w) {
        w = w || 600
        if (!session) return ""
        if (it.ImageTags && it.ImageTags.Thumb) return image(it.Id, it.ImageTags.Thumb, w, "Thumb")
        if (it.BackdropImageTags && it.BackdropImageTags.length) return image(it.Id, it.BackdropImageTags[0], w, "Backdrop")
        if (it.ParentBackdropItemId && it.ParentBackdropImageTags && it.ParentBackdropImageTags.length) return image(it.ParentBackdropItemId, it.ParentBackdropImageTags[0], w, "Backdrop")
        return it.ImageTags && it.ImageTags.Primary ? image(it.Id, it.ImageTags.Primary, w) : ""
    }
    /// An episode's own picture first (its still), then the wide art of the title.
    function still(it, w) {
        w = w || 400
        if (!session) return ""
        if (it.ImageTags && it.ImageTags.Primary) return image(it.Id, it.ImageTags.Primary, w)
        return thumb(it, w)
    }
    function backdrop(it, w) {
        w = w || 1920
        if (!session) return ""
        if (it.BackdropImageTags && it.BackdropImageTags.length) return image(it.Id, it.BackdropImageTags[0], w, "Backdrop")
        if (it.SeriesId) return session.server + "/Items/" + Util.seg(it.SeriesId) + "/Images/Backdrop?maxWidth=" + w
        if (it.ParentBackdropItemId && it.ParentBackdropImageTags && it.ParentBackdropImageTags.length) return image(it.ParentBackdropItemId, it.ParentBackdropImageTags[0], w, "Backdrop")
        return ""
    }
    function trickplayUrl(id, mediaSourceId, width, tile) { return session.server + "/Videos/" + Util.seg(id) + "/Trickplay/" + width + "/" + tile + ".jpg?MediaSourceId=" + encodeURIComponent(mediaSourceId) + "&ApiKey=" + encodeURIComponent(session.token) }
    function openTarget(it) { return it.Type === "Episode" && it.SeriesId ? it.SeriesId : it.Id }

    // ----- playing -----
    /// What this player can play: everything. mpv decodes any codec, container, audio and subtitle format itself, so the file is
    /// played as it is and the server converts nothing, unless a lower quality was chosen in Settings.
    readonly property var deviceProfile: ({
        Name: "Jellyflix", MaxStreamingBitrate: 400000000, MaxStaticBitrate: 400000000,
        DirectPlayProfiles: [{ Type: "Video" }, { Type: "Audio" }],
        TranscodingProfiles: [], CodecProfiles: [], ContainerProfiles: [],
        SubtitleProfiles: ["srt", "subrip", "ass", "ssa", "vtt", "pgssub", "dvdsub", "dvbsub", "sub", "idx", "smi"].map(f => ({ Format: f, Method: "External" }))
    })

    // A lower quality, for a slow connection or for keeping smaller copies: the server is told the most to send, and converts to fit.
    readonly property var qualities: ({ "1080": { bitrate: 10000000, width: 1920, height: 1080 }, "720": { bitrate: 4000000, width: 1280, height: 720 }, "480": { bitrate: 1500000, width: 854, height: 480 } })
    function cappedProfile(cap) {
        var fits = [{ Condition: "LessThanEqual", Property: "Width", Value: String(cap.width), IsRequired: false }, { Condition: "LessThanEqual", Property: "Height", Value: String(cap.height), IsRequired: false }]
        return Object.assign({}, deviceProfile, { MaxStreamingBitrate: cap.bitrate, MaxStaticBitrate: cap.bitrate, CodecProfiles: [{ Type: "Video", Conditions: fits }],
            TranscodingProfiles: [{ Type: "Video", Protocol: "hls", Container: "ts", VideoCodec: "h264", AudioCodec: "aac", Context: "Streaming" }] })
    }

    // The copy to play when the server has several and you didn't choose one (Settings > Preferred version).
    function pickSource(sources) {
        var want = Settings.preferredVersion
        if (want === "server" || sources.length < 2) return sources[0]
        // by width as much as height: a wide film in 1080p is only 800 or so lines tall
        var lines = s => { var v = (s.MediaStreams || []).find(m => m.Type === "Video"); return v ? Math.max(v.Height || 0, Math.round((v.Width || 0) * 9 / 16)) : 0 }
        var sorted = sources.slice().sort((a, b) => lines(b) - lines(a))
        if (want === "highest") return sorted[0]
        return sorted.find(s => lines(s) <= Number(want) * 1.02) || sorted[sorted.length - 1]
    }
    // an address handed to the player, which sends no sign-in header, has to carry the token itself
    function withKey(url) { return /[?&]api_?key=/i.test(url) ? url : url + (url.indexOf("?") < 0 ? "?" : "&") + "ApiKey=" + encodeURIComponent(session.token) }
    // Subtitle files kept beside the video aren't inside the stream, so the player is given each one's address. A converted
    // stream carries no subtitles at all, so then the server hands over the ones inside the file as well.
    function sidecars(id, src, converted) {
        return (src.MediaStreams || []).filter(m => m.Type === "Subtitle" && (m.IsExternal || (!!converted && m.DeliveryMethod === "External" && !!m.DeliveryUrl))).map(function (m) {
            var path = m.DeliveryUrl || "/Videos/" + Util.seg(id) + "/" + Util.seg(src.Id) + "/Subtitles/" + m.Index + "/0/Stream." + (m.Codec === "subrip" ? "srt" : (m.Codec || "srt"))
            var url = withKey(/^https?:/i.test(path) ? path : session.server + path)
            return { index: m.Index, url: url, title: m.Title || m.DisplayTitle || "Subtitles", lang: m.Language || "", text: m.IsTextSubtitleStream !== false }
        })
    }
    // ---- finding subtitles through the server (needs a subtitle plugin there) ----
    function searchSubtitles(id, lang, cb) { get("/Items/" + Util.seg(id) + "/RemoteSearch/Subtitles/" + Util.seg(lang), r => cb(r.ok ? r.data : [], why(r))) }
    function downloadSubtitle(id, subtitleId, cb) { call("POST", "/Items/" + Util.seg(id) + "/RemoteSearch/Subtitles/" + Util.seg(subtitleId), null, r => cb(r.ok, why(r))) }

    // A channel that the server can't hand over as it is may be repackaged by it; nothing else is ever converted.
    function liveProfile() {
        return Object.assign({}, deviceProfile, { TranscodingProfiles: [{ Type: "Video", Protocol: "hls", Container: "ts", VideoCodec: "h264,hevc,mpeg2video", AudioCodec: "aac,ac3,mp3", Context: "Streaming" }] })
    }
    // Asks the server how a title can be had within `cap` (null: exactly as it is). cb gets { source, playSessionId, converted, audio }
    // or { error }. A version of the file that already fits the cap is taken as it is. A converted stream holds one sound track,
    // so the wanted one (a track number or a language) is asked for.
    function negotiate(id, cap, sourceId, live, audio, cb) {
        var send = function (source, index, again) {
            call("POST", "/Items/" + Util.seg(id) + "/PlaybackInfo", {
                UserId: session.userId, DeviceProfile: live ? liveProfile() : cap ? cappedProfile(cap) : deviceProfile, EnableDirectPlay: true, EnableDirectStream: true,
                EnableTranscoding: !!live || !!cap, MaxStreamingBitrate: cap ? cap.bitrate : undefined, AudioStreamIndex: index,
                SubtitleStreamIndex: cap && source ? -1 : undefined, AutoOpenLiveStream: !!live, MediaSourceId: source || undefined
            }, function (r) {
                var sources = r.ok && r.data.MediaSources ? r.data.MediaSources : []
                var src = sources.find(s => s.Id === source) || (cap ? sources.find(s => s.SupportsDirectPlay) : undefined) || pickSource(sources)
                if (!src) { cb({ error: r.ok ? "The server has nothing to play for this title." : "Couldn't ask the server how to play this (" + (r.status || r.error) + ")." }); return }
                var converted = !!cap && !src.SupportsDirectPlay && !!src.TranscodingUrl
                // the server only heeds the sound and subtitle tracks when told which version they belong to, so then it is asked
                // again: otherwise it may draw its own choice of subtitles into the picture
                if (converted && !again && (!source || index === undefined)) {
                    var wanted = index !== undefined ? index : soundTrack(src, audio)
                    send(src.Id, wanted !== undefined ? wanted : src.DefaultAudioStreamIndex, true); return
                }
                cb({ source: src, playSessionId: r.data.PlaySessionId || "", converted: converted,
                     audio: converted ? (index !== undefined ? index : src.DefaultAudioStreamIndex) : undefined })
            })
        }
        send(sourceId, typeof audio === "number" ? audio : undefined)
    }
    // the sound track in the language chosen for this show, or else the one in Settings
    function soundTrack(src, want) {
        var lang = typeof want === "string" && want ? want : Settings.audioLang
        if (!lang) return undefined
        var m = (src.MediaStreams || []).find(s => s.Type === "Audio" && String(s.Language || "").indexOf(lang.slice(0, 2)) === 0)
        return m ? m.Index : undefined
    }
    // the server stops converting when told to, rather than carrying on for nobody
    function stopConverting(playSessionId) { if (session && playSessionId) call("DELETE", "/Videos/ActiveEncodings?deviceId=" + encodeURIComponent(Backend.deviceId) + "&playSessionId=" + encodeURIComponent(playSessionId), null, function () {}) }

    function playback(id, cb, sourceId, live, audio) {
        // a downloaded copy plays from disk, with no need to ask the server anything
        var kept = !sourceId && Downloads.ready(id)
        if (kept) { Qt.callLater(cb, { url: kept.file, source: { Id: id, RunTimeTicks: kept.item.RunTimeTicks, MediaStreams: [] }, playSessionId: "offline", subtitles: Downloads.subtitles(kept), live: false, liveStreamId: "", offline: true }); return }
        negotiate(id, live ? null : qualities[Settings.streamQuality] || null, sourceId, live, audio, function (n) {
            if (n.error) { cb(n); return }
            var src = n.source, sid = n.playSessionId
            var url = session.server + "/Videos/" + Util.seg(id) + "/stream?static=true&MediaSourceId=" + encodeURIComponent(src.Id) + "&PlaySessionId=" + encodeURIComponent(sid) +
                      "&DeviceId=" + encodeURIComponent(Backend.deviceId) + (src.ETag ? "&Tag=" + encodeURIComponent(src.ETag) : "") + "&ApiKey=" + encodeURIComponent(session.token)
            if (live && src.LiveStreamId) url += "&LiveStreamId=" + encodeURIComponent(src.LiveStreamId)
            if (n.converted || (live && !src.SupportsDirectPlay && !src.SupportsDirectStream && src.TranscodingUrl)) url = withKey(session.server + src.TranscodingUrl)
            cb({ url: url, source: src, playSessionId: sid, subtitles: sidecars(id, src, n.converted), live: !!live, liveStreamId: src.LiveStreamId || "",
                 converted: n.converted, quality: n.converted ? Settings.streamQuality : "", audio: n.audio })
        })
    }

    function report(kind, id, plan, seconds, paused, done) {
        call("POST", "/Sessions/Playing" + (kind === "Playing" ? "" : "/" + kind), {
            ItemId: id, MediaSourceId: plan.source.Id, LiveStreamId: plan.liveStreamId || undefined, PlaySessionId: plan.playSessionId, PositionTicks: Math.floor(seconds * 1e7), IsPaused: paused, PlayMethod: plan.converted ? "Transcode" : "DirectPlay", AudioStreamIndex: plan.audio, CanSeek: true
        }, function (r) { if (done) done(r.ok) })
    }
}
