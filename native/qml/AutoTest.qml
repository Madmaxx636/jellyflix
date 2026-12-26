import QtQuick
import Jellyflix
import "Util.js" as Util
import "Seasonal.js" as Seasonal

/// Drives the app against a made-up server and reports PASS or FAIL for each thing, then quits. Only runs when the test rig asks.
Item {
    id: test
    property var app
    property int failures: 0
    property int passes: 0
    property bool updatesDone: false

    function check(name, ok, detail) {
        console.log((ok ? "PASS  " : "FAIL  ") + name + (detail ? " — " + detail : ""))
        if (ok) passes++; else failures++
    }
    // Waits (checking every 100 ms) for [condition], then runs [then]; fails the named check after [ms].
    function until(name, condition, then, ms) {
        var waited = 0, t = Qt.createQmlObject('import QtQuick; Timer { interval: 100; repeat: true; running: true }', test)
        t.triggered.connect(function () {
            waited += 100
            var ok = false
            try { ok = condition() } catch (e) { ok = false }
            if (ok) { t.stop(); t.destroy(); check(name, true); then() }
            else if (waited >= (ms || 15000)) { t.stop(); t.destroy(); check(name, false, "timed out"); finish() }
        })
    }
    function finish() {
        console.log("===== " + passes + "/" + (passes + failures) + " checks passed =====")
        Qt.exit(failures === 0 ? 0 : 1)
    }
    function child(name) { return Backend.testFind(app.loginPage, name) }

    Component.onCompleted: Qt.callLater(signIn)

    function signIn() {
        check("login: the sign-in page is showing when nobody is signed in", app.loginPage.visible && Api.session === null)
        // settings outlive a run on Windows and macOS, so a second run there starts with the server box already filled
        until("keys: the sign-in page starts in the first box to fill in", () => app.activeFocusItem === child(child("server").text ? "user" : "server"), signInByKeys, 3000)
    }
    function signInByKeys() {
        child("server").text = Backend.testServer
        child("user").text = "demo"
        child("password").text = "demo"
        child("user").forceActiveFocus(Qt.TabFocusReason); press(Qt.Key_Down)
        check("keys: the arrows move between the sign-in fields", app.activeFocusItem === child("password"), "" + app.activeFocusItem)
        app.loginPage.submit()
        until("login: signing in with a username and password works", () => Api.session !== null && app.signedIn, home)
    }
    // ---- pictures of the pages (JELLYFLIX_SHOTS=<folder>) ----
    function later(ms, fn) { var t = Qt.createQmlObject('import QtQuick; Timer { interval: ' + ms + '; running: true }', test); t.triggered.connect(function () { t.destroy(); fn() }) }
    function shoot(name, next, item) {
        (item || app.uiItem).grabToImage(function (r) { r.saveToFile(Backend.shotsDir + "/" + name + ".png"); console.log("SHOT " + name); next() })
    }
    function findCards(item, out) {
        for (var i = 0; i < item.children.length; i++) {
            var c = item.children[i]
            if (c.lit !== undefined && c.label !== undefined) out.push(c)
            findCards(c, out)
        }
        return out
    }
    // brings a tile into view in the page's own (vertical) scrolling area, a little below the top
    function scrollTo(card) {
        var f = card.parent
        while (f && !(f.contentY !== undefined && f.contentHeight > f.height + 20 && f.contentWidth <= f.width + 2)) f = f.parent
        if (f) f.contentY = Math.max(0, card.mapToItem(f.contentItem, 0, 0).y - f.height * 0.3)
    }
    function shots() {
        var looks = ["netflix", "hulu", "hbo", "disney"], li = 0
        var pages = [["home", {}], ["movies", {}], ["settings", {}], ["search", {}], ["libraries", {}], ["new", {}], ["others", {}]]
        var nextLook = function () {
            if (li >= looks.length) { finish(); return }
            Theme.lookId = looks[li++]
            var pi = 0
            var nextPage = function () {
                if (pi >= pages.length) {
                    // the title page of the first movie
                    var h = Api; Api.items({ types: ["Movie"], limit: 1, sortBy: "SortName" }, function (r) {
                        Nav.openTitle(r.items[0])
                        later(2200, function () { shoot("details-" + Theme.lookId, function () {
                            // and a show, for its episode list
                            Api.items({ types: ["Series"], limit: 1, sortBy: "SortName" }, function (sr) {
                                Nav.openTitle(sr.items[0])
                                later(2600, function () { shoot("series-" + Theme.lookId, Theme.netflix ? playerShot : nextLook) })
                            })
                        }) })
                    })
                    return
                }
                var p = pages[pi++]
                Nav.navigate(p[0], p[1])
                later(p[0] === "home" ? 3500 : 2200, function () { shoot(p[0] + "-" + Theme.lookId, function () {
                    if (p[0] !== "home") { nextPage(); return }
                    // the same page with one tile focused (what hovering shows)
                    var cards = findCards(app.uiItem, [])
                    if (cards.length > 0) { cards[0].forceActiveFocus(); scrollTo(cards[0]) }
                    later(700, function () { shoot("homefocus-" + Theme.lookId, nextPage) })
                }) })
            }
            nextPage()
        }
        // the player with its settings open (the video itself is not drawn without a screen)
        var playerShot = function () {
            Api.items({ types: ["Movie"], limit: 1, sortBy: "SortName" }, function (r) {
                Nav.play(r.items[0], { start: 0 })
                later(2500, function () {
                    app.playerPage.wake()
                    find(app.playerPage, "button-settings").activated()
                    later(600, function () { shoot("player-" + Theme.lookId, function () { app.playerPage.leave(); nextLook() }, app.playerPage) })
                })
            })
        }
        nextLook()
    }
    function page(name) { return app.stackView.currentItem && app.stackView.currentItem.objectName === name ? app.stackView.currentItem : null }
    function home() {
        var t0 = Date.now()
        until("home: the first rows are on screen", () => page("home") && page("home").anyRows, function () {
            console.log("TIMING first rows after " + (Date.now() - t0) + " ms")
            until("home: the home page loads", () => page("home") && page("home").ready, function () {
            console.log("TIMING first screen complete after " + (Date.now() - t0) + " ms")
            var h = page("home")
            var pic = Qt.createQmlObject('import QtQuick; Image { asynchronous: true; cache: false }', test)
            pic.source = Api.poster(h.movies[0], 300)
            until("pictures: a real JPEG poster loads (the JPEG support is in the package)", () => pic.status === Image.Ready || pic.status === Image.Error, function () {
                check("pictures: it decodes to a picture", pic.status === Image.Ready && pic.implicitWidth > 0, "status " + pic.status + ", " + pic.implicitWidth + "x" + pic.implicitHeight)
            }, 15000)
            check("home: it has recently added movies and shows", h.movies.length > 0 && h.shows.length > 0, h.movies.length + " movies, " + h.shows.length + " shows")
            check("home: it has Continue Watching", h.resume.length > 0, h.resume.length + " titles")
            check("home: it has a banner", h.heroItems.length > 0, h.heroItems.length + " slides")
            check("home: it lists the libraries, music included", h.views.some(v => v.CollectionType === "music"), h.views.map(v => v.Name).join(", "))
            // every tile carries its name, with touch controls off and on (a tile's picture may still be loading)
            var tiles = findCards(app.uiItem, []).filter(c => c.item)
            var tilesOff = tiles.length > 0 && tiles.every(c => c.nameShown)
            var touchWas = Settings.touchMode
            Settings.touchMode = "on"
            var tilesOn = tiles.every(c => c.nameShown)
            Settings.touchMode = touchWas
            check("tiles: every tile shows its name, with touch controls off and on", tilesOff && tilesOn, tiles.length + " tiles")
            if (Backend.shotsDir !== "") { shots(); return }
            until("home: the genre rows follow, after the first screen", () => h.genreRows.length > 0, function () {
                if (Seasonal.seasonsFor(new Date()).length > 0) until("home: the holiday banner says what it found", () => Nav.holidayReport !== "" && h.heroItems.length > 0 && Object.keys(h.heroLabels).length > 0, function () {
                    console.log("REPORT " + Nav.holidayReport)
                    var names = h.holiday.items.map(i => i.Name)
                    check("holiday: it finds the library's classics (movies) and leaves out bad horror with a Christmas tag", names.indexOf("Home Alone") >= 0 && names.indexOf("It's a Wonderful Life") >= 0 && names.indexOf("Santa's Slay") < 0 && names.indexOf("Frosty Fright Night") < 0, names.join(", "))
                    check("holiday: it finds the Twilight Zone Christmas episode", h.holiday.items.some(i => i.Type === "Episode" && i.Name === "The Night of the Meek"), h.holiday.items.filter(i => i.Type === "Episode").map(i => i.Name).join(", "))
                    check("holiday: the banner shows them, labelled", h.heroItems.length > 0 && h.heroItems.every(i => h.heroLabels[i.Id] !== undefined), h.heroItems.map(i => i.Name).join(", "))
                }, 30000)
                Nav.openTitle({ Id: "no-such-title", Type: "Movie" })
                until("details: a title that can't be loaded says so", () => page("details") && page("details").error !== "", function () {
                check("details: the failure has a message to show", page("details").error.indexOf("Couldn't load") === 0, page("details").error)
                Nav.back()
                Api.items({ types: ["BoxSet"], limit: 1, lean: true }, function (r) {
                    var box = r.items[0]
                    check("collection: the server has one to open", !!box)
                    if (!box) { Nav.openTitle(h.movies[0]); details(h.movies[0]); return }
                    Nav.openTitle(box)
                    until("collection: its page lists what is in it", () => page("details") && page("details").data !== null && page("details").data.Id === box.Id && page("details").membersLoaded, function () {
                        var d = page("details")
                        check("collection: it shows the titles inside", d.members.length > 0 && d.members.every(m => m.Type === "Movie" || m.Type === "Series"), d.members.length + " titles")
                        Nav.openTitle(h.movies[0])
                        details(h.movies[0])
                    })
                })
                })
            })
            })
        })
    }
    function details(movie) {
        until("details: a title's page opens", () => page("details") && page("details").data !== null && page("details").data.Id === movie.Id, function () {
            var d = page("details")
            check("details: it shows the title", d.data.Name === movie.Name, d.data.Name)
            check("details: it has tabs in a look that has them, and a play button", d.playTarget !== null, Theme.lookId)
            check("details: a trailer button when the title has a trailer", (d.trailer !== "") === !!(d.data.RemoteTrailers && d.data.RemoteTrailers.length), d.trailer)
            check("details: a title with two versions lets you choose", d.versions.length === 2, d.versions.map(v => v.Name).join(", "))
            d.version = "ms2"
            // opening the player and leaving at once must not leave a video loading behind the page
            Nav.play(d.data, {})
            app.playerPage.leave()
            later(1500, function () {
                check("player: leaving before the server has answered starts nothing", !app.playerPage.active && app.playerPage.plan === null && app.videoItem.duration === 0, "duration " + app.videoItem.duration)
                play(d.data)
            })
        })
    }
    function play(movie) {
        Nav.play(movie, { sourceId: "ms2" })
        until("player: it starts playing the file as it is, with mpv", () => app.playerPage.active && app.playerPage.plan !== null && app.videoItem.position > 1.5, function () {
            check("player: the file is asked for as it is (no conversion)", /\/Videos\/[^/]+\/stream\?static=true/.test(app.playerPage.plan.url) && app.playerPage.plan.url.indexOf("master.m3u8") < 0, app.playerPage.plan.url.replace(/ApiKey=[^&]+/, "ApiKey=…"))
            check("player: the length is known", app.videoItem.duration > 8, app.videoItem.duration + " s")
            check("player: it finds the audio track", app.playerPage.tracksOf("audio").length > 0, JSON.stringify(app.videoItem.tracks.map(t => t.type + ":" + t.codec)))
            check("player: the version you chose is the one played", app.playerPage.plan.source.Id === "ms2" && app.playerPage.plan.url.indexOf("MediaSourceId=ms2") > 0, app.playerPage.plan.source.Id)
            var copies = [{ Id: "a", MediaStreams: [{ Type: "Video", Width: 1280, Height: 720 }] }, { Id: "b", MediaStreams: [{ Type: "Video", Width: 3840, Height: 1600 }] }, { Id: "c", MediaStreams: [{ Type: "Video", Width: 1920, Height: 800 }] }]
            var was = Settings.preferredVersion, picks = ["server", "highest", "1080", "720"].map(w => { Settings.preferredVersion = w; return Api.pickSource(copies).Id })
            Settings.preferredVersion = was
            check("player: your preferred version is the one picked", picks.join("") === "abca", picks.join(""))
            app.playerPage.readStats()
            check("player: playback information reads the file", app.playerPage.stats[0][1].indexOf("640×360") >= 0, app.playerPage.stats[0][1])
            app.playerPage.setSleep(15); var armed = app.playerPage.sleepMinutes === 15
            app.playerPage.sleepNow()
            check("player: the sleep timer can be set and fires once", armed && app.playerPage.sleepMinutes === 0)
            until("player: the sleep timer pauses the video", () => app.videoItem.paused, function () { app.videoItem.paused = false })
            check("player: a sound output can be chosen from the devices found", app.videoItem.audioDevices().length > 0, app.videoItem.audioDevices().length + " devices")
            check("player: a subtitle file beside the video is loaded", app.playerPage.plan.subtitles.length === 1 && app.playerPage.tracksOf("sub").some(t => t.external), app.playerPage.tracksOf("sub").length + " subtitle tracks")
            app.playerPage.findSubtitles()
            until("player: subtitles can be searched for through the server", () => app.playerPage.found.length === 2, function () {
                app.playerPage.getSubtitle(app.playerPage.found[0])
                until("player: a downloaded subtitle is added while playing", () => app.playerPage.searchNote === "Added." && app.playerPage.tracksOf("sub").filter(t => t.external).length === 2, function () {})
            })
            check("player: chapters are read", app.playerPage.chapters.length === 3, app.playerPage.chapters.map(c => c.name).join(", "))
            app.playerPage.nudgeSubtitles(0.1); app.playerPage.nudgeSubtitles(0.1); app.playerPage.toggleFill()
            check("player: subtitle delay and zoom can be changed for this file", app.playerPage.subDelay === 0.2 && app.playerPage.zoomFill, app.playerPage.subDelay + " s")
            app.playerPage.chooseSubtitle(null)
            var two = [{ lang: "eng", title: "Full" }, { lang: "eng", title: "SDH" }]
            check("player: your subtitle choice is kept for the next episode", app.playerPage.choices[app.playerPage.choiceKey].sub === null && app.playerPage.likeChoice(two, { lang: "eng", title: "SDH" }).title === "SDH" && app.playerPage.likeChoice(two, { lang: "fre", title: "" }) === undefined)
            check("player: the intro and credits markers are read", app.playerPage.segments.length > 0, app.playerPage.segments.length + " markers")
            check("screen: it is kept on while a video plays", MediaSession.keepAwake)
            app.videoItem.paused = true
            until("player: pausing works", () => app.videoItem.paused, function () {
                check("screen: it is let go of when the video is paused", !MediaSession.keepAwake)
                app.videoItem.seek(5)
                until("player: seeking works", () => Math.abs(app.videoItem.position - 5) < 1.5, function () {
                    app.playerPage.jumpChapter(1)
                    until("player: skipping to the next chapter works", () => Math.abs(app.videoItem.position - 8) < 1.5, function () {
                    app.videoItem.paused = false
                    until("screen: it is kept on again when the video plays on", () => MediaSession.keepAwake, function () {
                        // the end card and the error screen are not a picture that is moving: the screen may sleep there
                        app.playerPage.ended = true
                        var onEndCard = MediaSession.keepAwake
                        app.playerPage.ended = false
                        app.playerPage.failure = "Test error"
                        var onErrorScreen = MediaSession.keepAwake
                        app.playerPage.failure = ""
                        check("screen: it is let go of on the end card and on the error screen, and kept on when they go", !onEndCard && !onErrorScreen && MediaSession.keepAwake)
                        var reported = false
                        var mark = function () { reported = true; Nav.progressed.disconnect(mark) }
                        Nav.progressed.connect(mark)
                        app.playerPage.leave()
                        until("player: what was watched is reported, so lists can refresh", () => reported, function () { check("player: the pages are told when progress was reported", reported) }, 5000)
                        check("player: leaving closes it", !app.playerPage.active)
                        check("screen: it is let go of when the player closes", !MediaSession.keepAwake)
                        season()
                    })
                })
                })
            })
        }, 25000)
    }
    function season() {
        Api.items({ types: ["Series"], limit: 1, lean: true }, function (r) {
            var show = r.items[0]
            Nav.openTitle(show)
            until("season: a show's page lists its episodes", () => page("details") && page("details").data !== null && page("details").data.Id === show.Id && page("details").seasonEpisodes.length > 0, function () {
                var d = page("details"), n = d.season
                d.markSeason()
                check("season: marking it watched ticks every episode at once", d.seasonSeen)
                later(700, function () {
                    Api.episodes(show.Id, function (list) {
                        var mine = list.filter(e => (e.ParentIndexNumber || 0) === n)
                        check("season: the server has them watched too", mine.length > 0 && mine.every(e => e.UserData.Played), mine.length + " episodes")
                        Nav.back()
                        queueing(show)
                    })
                })
            })
        })
    }
    function seasonList(then) {
        app.playerPage.menu = "episodes"
        later(600, function () {
            find(find(app.playerPage, "season"), "open").clicked(null)
            later(500, function () {
                press(Qt.Key_Escape)
                later(500, function () {
                    check("keys: after its season list the player still has the keyboard", app.playerPage.activeFocus, "" + app.activeFocusItem)
                    app.playerPage.menu = ""
                    then()
                })
            })
        })
    }
    function queueing(show) {
        Queue.clear()
        Api.episodes(show.Id, function (eps) {
            Queue.playAll(show, false)
            until("queue: Play all starts the first video and lines up the rest", () => app.playerPage.active && app.playerPage.plan !== null && Queue.list.length === eps.length - 1, function () {
                check("queue: the next one comes from the list", app.playerPage.upNext !== null && app.playerPage.upNext.Id === eps[1].Id, Queue.list.length + " waiting")
                app.playerPage.playNext()
                until("queue: Next plays it", () => app.playerPage.plan !== null && app.playerPage.item.Id === eps[1].Id, function () { seasonList(function () {
                    app.playerPage.leave()
                    check("queue: leaving a Play all empties it", Queue.list.length === 0)
                    Queue.add([eps[2]]); Queue.addNext([eps[3]])
                    check("queue: Play next goes in front of what is queued", Queue.list.length === 2 && Queue.list[0].Id === eps[3].Id)
                    Queue.clear()
                    var menu = Qt.createQmlObject('import Jellyflix; CardMenu {}', app.contentItem)
                    menu.forItem = eps[4]; menu.popup()
                    check("queue: right-clicking a card gives its menu", menu.visible && menu.count === 7, menu.count + " entries")
                    menu.actionAt(4).trigger(); menu.close()
                    check("queue: the menu's Add to queue adds it", Queue.list.length === 1 && Queue.list[0].Id === eps[4].Id)
                    Queue.clear(); menu.destroy()
                    Queue.expand({ Type: "Series", Id: show.Id }, function (videos) {
                        check("queue: shuffling keeps every video", Queue.shuffled(videos).map(v => v.Id).sort().join() === videos.map(v => v.Id).sort().join(), videos.length + " videos")
                        closing()
                    })
                }) })
            })
        })
    }
    // closing the window during a video reports the position before the app goes
    function closing() {
        Api.items({ types: ["Movie"], sortBy: "SortName", limit: 1, lean: true }, function (r) {
            var movie = r.items[0], gone = false, real = app.quitNow
            Nav.play(movie, { start: 3 })
            until("close: a video is playing", () => app.playerPage.plan !== null && app.videoItem.position > 3.5, function () {
                app.quitNow = function () { gone = true }
                app.close()
                until("close: the app goes once the position is reported", () => gone, function () {
                    Backend.request("GET", Api.session.server + "/__state?id=" + movie.Id, "", "", function (s) {
                        check("close: the server knows where you were", s.ok && s.data.stoppedAt > 3e7, JSON.stringify(s.data))
                        app.quitting = false; app.quitNow = real
                        loadErrors()
                    })
                }, 5000)
            })
        })
    }
    function loadErrors() {
        Backend.request("GET", Api.session.server + "/__fail?match=/Genres&status=500", "", "", function () {
            Nav.navigate("genres", {})
            until("errors: a page the server can't fill says so", () => page("genres") && page("genres").loaded, function () {
                check("errors: with the reason", page("genres").error.indexOf("500") >= 0, page("genres").error)
                Backend.request("GET", Api.session.server + "/__fail?match=/Genres", "", "", function () {
                    Nav.reload()
                    until("errors: Try again loads it", () => page("genres") && page("genres").names.length > 0, function () { finding() })
                })
            })
        })
    }
    function finding() {
        Nav.navigate("search", {})
        until("search: the search page opens", () => page("search"), function () {
            page("search").q = "the"
            until("search: it finds episodes too", () => page("search") && page("search").settled && page("search").episodes.length > 0, function () {
                Nav.navigate("movies", {})
                until("filters: the movies page has years and ratings to choose from", () => page("browse") && page("browse").total > 0 && page("browse").decades.length > 1 && page("browse").values.ratings.length > 1, function () {
                    var b = page("browse"), all = b.total
                    b.rating = "R"; b.decade = b.decades[0]; b.reload()
                    until("filters: rating and years narrow the list", () => !b.loading && b.total >= 0 && b.total < all && b.items.every(i => i.OfficialRating === "R" && Math.floor(i.ProductionYear / 10) * 10 === Number(b.decade)), function () {
                        b.rating = ""; b.decade = ""; b.letter = "S"; b.reload()
                        until("filters: a letter jumps to names starting with it", () => !b.loading && b.items.length > 0 && b.items.every(i => i.Name.charAt(0) === "S"), function () { arrows() })
                    })
                })
            })
        })
    }
    // the arrow keys reach things on a page, and Enter opens them
    function arrows() {
        Nav.navigate("genres", {})
        until("keys: a page of tiles", () => page("genres") && page("genres").names.length > 1, function () {
            later(400, function () {
                app.reclaimFocus()
                app.moveFocus("down")
                var first = app.activeFocusItem
                app.moveFocus("right")
                var second = app.activeFocusItem
                check("keys: the arrows move between things on the page", first && second && first !== second, "" + first + " → " + second)
                app.moveFocus("left")
                check("keys: and back again", app.activeFocusItem === first)
                second.forceActiveFocus(); second.clicked(null)
                until("keys: Enter opens what has the focus", () => page("browse") !== null, function () { keyboardMenus() })
            })
        })
    }
    // drop-downs and the menus in the top bar work from the keyboard too
    function press(key) { Backend.testKey(app, key) }
    function find(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        for (var i = 0; i < item.children.length; i++) { var hit = find(item.children[i], name); if (hit) return hit }
        return null
    }
    function inside(item, name) {
        for (var p = item; p; p = p.parent) if (p.objectName === name) return true
        return false
    }
    function keyboardMenus() {
        Nav.navigate("movies", {})
        until("keys: a page with drop-downs", () => page("browse") && page("browse").values.ratings.length > 1 && !page("browse").loading && findCards(page("browse"), []).length > 0, function () {
            Queue.clear()
            var card = findCards(page("browse"), [])[0]
            card.forceActiveFocus(Qt.TabFocusReason)
            press(Qt.Key_Menu)
            later(400, function () {
                for (var i = 0; i < 9 && !(app.activeFocusItem && app.activeFocusItem.text === "Add to queue"); i++) press(Qt.Key_Down)
                press(Qt.Key_Return)
                later(500, function () {
                    check("keys: a card's menu works from the keyboard", Queue.list.length === 1 && Queue.list[0].Id === card.item.Id, Queue.list.length + " queued")
                    Queue.clear()
                    dropDownByKeys()
                })
            })
        })
    }
    function dropDownByKeys() {
        var sel = find(page("browse"), "rating")
        sel.forceActiveFocus(Qt.TabFocusReason)
        press(Qt.Key_Return)
        later(400, function () {
            press(Qt.Key_Down); press(Qt.Key_Return)
            later(600, function () {
                var b = page("browse")
                check("keys: a drop-down choice can be made with the arrows and Enter", b.rating === b.values.ratings[0], "chose '" + b.rating + "'")
                check("keys: the focus goes back to the drop-down", app.activeFocusItem === sel, "" + app.activeFocusItem)
                sel.forceActiveFocus(Qt.TabFocusReason)
                press(Qt.Key_Return)
                later(400, function () {
                    press(Qt.Key_Escape)
                    later(400, function () {
                        check("keys: Escape closes a drop-down and leaves the page where it was", app.activeFocusItem === sel && page("browse") !== null, "" + app.activeFocusItem)
                        profileByKeys()
                    })
                })
            })
        })
    }
    function profileByKeys() {
        var me = find(app.uiItem, "profileButton")
        me.forceActiveFocus(Qt.TabFocusReason)
        press(Qt.Key_Return)
        later(400, function () {
            press(Qt.Key_Down); press(Qt.Key_Down); press(Qt.Key_Return)   // Settings, My List, Downloads
            later(700, function () {
                check("keys: the profile menu can be used with the arrows and Enter", page("downloads") !== null, app.stackView.currentItem.objectName)
                certificateByKeys()
            })
        })
    }
    function certificateByKeys() {
        var box = Qt.createQmlObject('import Jellyflix; CertDialog {}', app.contentItem), trusted = false
        box.trusted.connect(function () { trusted = true })
        box.cert = { fingerprint: "AB:CD", subject: "test", issuer: "test" }
        box.open()
        later(500, function () {
            var start = app.activeFocusItem.objectName
            press(Qt.Key_Right)
            var over = app.activeFocusItem.objectName
            press(Qt.Key_Left); press(Qt.Key_Return)
            later(500, function () {
                check("keys: the certificate question starts on Cancel", start === "cancel", start)
                check("keys: the arrows move between its buttons, and Enter presses one", over === "trust" && !box.visible && !trusted, over)
                box.destroy()
                settingsByKeys()
            })
        })
    }
    function settingsByKeys() {
        Nav.navigate("settings", {})
        until("keys: the settings page opens", () => page("settings"), function () {
            later(400, function () {
                var t = find(page("settings"), "toggle-autoplayNext"), was = Settings.autoplayNext
                t.forceActiveFocus(Qt.TabFocusReason)
                press(Qt.Key_Return)
                later(300, function () {
                    check("keys: Enter flips a setting", Settings.autoplayNext === !was)
                    press(Qt.Key_Down)
                    check("keys: and the arrows carry on from there", app.activeFocusItem !== null && app.activeFocusItem !== t && app.activeFocusItem.activeFocusOnTab === true, "" + app.activeFocusItem)
                    Settings.autoplayNext = was
                    soundByKeys()
                })
            })
        })
    }
    // choosing a sound output redraws the settings list, which must not leave the keyboard with nowhere to be
    function soundByKeys() {
        var before = Settings.audioDevice
        Settings.audioDevice = "test-output"   // so the list has a second entry wherever this runs
        later(400, function () {
            find(page("settings"), "choice-audioDevice").forceActiveFocus(Qt.TabFocusReason)
            press(Qt.Key_Return)
            later(400, function () {
                press(Qt.Key_Up); press(Qt.Key_Return)
                later(600, function () {
                    check("keys: a setting's drop-down works", Settings.audioDevice !== "test-output" && Settings.audioDevice !== "true", "" + Settings.audioDevice)
                    check("keys: the keyboard stays on a setting when choosing it redraws the list", app.activeFocusItem !== null && app.activeFocusItem.objectName === "choice-audioDevice", "" + app.activeFocusItem)
                    press(Qt.Key_Down)
                    check("keys: and the next arrow goes to the next setting", app.activeFocusItem !== null && app.activeFocusItem.objectName === "choice-audioLang", "" + app.activeFocusItem)
                    Settings.audioDevice = before
                    accounts()
                })
            })
        })
    }
    function accounts() {
        var me = Api.session
        check("accounts: signing in remembers the account", Api.accounts.length === 1 && Api.accounts[0].userId === me.userId)
        Nav.navigate("switch", {})
        until("accounts: switching shows the sign-in page without signing out", () => !app.signedIn && Api.session === null && Api.accounts.length === 1, function () {
            app.loginPage.use(Api.accounts[0])
            until("accounts: one click signs back in", () => app.signedIn && Api.session !== null && page("home") && page("home").anyRows, function () {
                check("accounts: with the same sign-in", Api.session.token === me.token)
                music()
            })
        })
    }
    // presses a key until [done], a moment apart as a person would, so newly shown rows have been laid out
    function pressUntil(key, done, left, then) {
        if (done() || left === 0) return then()
        press(key)
        later(80, function () { pressUntil(key, done, left - 1, then) })
    }
    function musicBarByKeys(then) {
        later(600, function () {
            findCards(page("home"), [])[0].forceActiveFocus(Qt.TabFocusReason)
            pressUntil(Qt.Key_Down, () => inside(app.activeFocusItem, "miniPlayer"), 40, function () {
                check("keys: the arrows reach the music bar", inside(app.activeFocusItem, "miniPlayer"), "" + app.activeFocusItem)
                press(Qt.Key_Up)
                check("keys: and leave it again", app.activeFocusItem !== null && !inside(app.activeFocusItem, "miniPlayer"), "" + app.activeFocusItem)
                then()
            })
        })
    }
    function music() {
        Nav.navigate("library", { view: { Id: "lib-music", Name: "Music", CollectionType: "music" } })
        until("music: a music library lists its albums", () => page("music") && page("music").items.length === 6, function () {
            page("music").tab = "artists"; page("music").reload()
            until("music: and its artists", () => page("music").items.length === 3 && page("music").items[0].Type === "MusicArtist", function () {
                Nav.navigate("album", { id: "al0-1", name: "The Mockers Vol. 1" })
                until("music: an album lists its songs", () => page("album") && page("album").tracks.length === 4, function () {
                    Music.play(page("album").tracks, 0, false)
                    until("music: a song plays", () => Music.playing && app.videoItem.position > 0.5 && app.videoItem.duration > 10, function () {
                        Nav.navigate("home", {})
                        until("music: it keeps playing while you browse", () => page("home") && Music.playing && !app.playerPage.active && findCards(page("home"), []).length > 0, function () {
                            musicBarByKeys(function () {
                            app.videoItem.seek(11.5)
                            until("music: the next song follows on its own", () => Music.index === 1, function () {
                                Music.toggle()
                                until("music: pause works", () => app.videoItem.paused, function () {
                                    Music.stop()
                                    check("music: stopping clears it", !Music.active)
                                    liveTv()
                                })
                            })
                            })
                        })
                    })
                })
            })
        })
    }
    // ---- moving on, ending, and backing out before it has begun ----
    function nextEpisode() {
        Queue.clear()
        Api.items({ ids: ["s2e1x1"] }, function (r) {
            app.visibility = Window.FullScreen
            Nav.play(r.items[0], { start: 0 })
            until("player: an episode is playing, with the next one known", () => app.playerPage.active && app.videoItem.position > 0.3 && app.playerPage.upNext !== null, function () {
                app.playerPage.playNext()
                until("player: the next episode starts, still in full screen", () => app.playerPage.active && app.playerPage.item.Id === "s2e1x2" && app.videoItem.duration > 0 && app.videoItem.position > 0.3 && app.visibility === Window.FullScreen, function () {
                    app.playerPage.leave()
                    until("player: closing the player leaves full screen", () => app.visibility !== Window.FullScreen, replaying)
                })
            })
        })
    }
    function replaying() {
        Queue.clear()
        Api.items({ types: ["Movie"], sortBy: "SortName", start: 5, limit: 1 }, function (r) {
            Nav.play(r.items[0], { start: 0 })
            until("player: a film is playing", () => app.playerPage.active && app.videoItem.duration > 0 && app.videoItem.position > 0.3, function () {
                var gear = find(app.playerPage, "button-settings")
                if (gear) gear.activated()
                check("player: the Netflix look has a settings button, for the sleep timer and playback information", Theme.netflix && gear !== null && app.playerPage.menu === "settings", Theme.lookId)
                app.playerPage.menu = ""
                app.videoItem.seek(app.videoItem.duration - 0.5)
                until("player: it reaches the end", () => app.playerPage.ended, function () {
                    Backend.testFind(app.playerPage, "replay").clicked()
                    until("player: Replay plays it again from the start", () => app.playerPage.active && !app.playerPage.ended && !app.videoItem.paused && app.videoItem.position > 0.5 && app.videoItem.position < 6, function () {
                        app.playerPage.leave()
                        channelEnds()
                    })
                })
            })
        })
    }
    function channelEnds() {
        var channel = { Id: "ch0", Type: "TvChannel", Name: "Mock One" }, server = Api.session.server
        var streams = then => Backend.request("GET", server + "/__state", "", "", s => then(s.data.live))
        Nav.play(channel, {})
        until("live tv: a channel is playing", () => app.playerPage.live && app.videoItem.duration > 0 && app.videoItem.position > 0.5, function () {
            app.videoItem.seek(app.videoItem.duration - 0.5)   // the pretend channel is a short file, so it can stop
            until("live tv: a channel that stops offers to try again", () => app.playerPage.ended && Backend.testFind(app.playerPage, "replay").text === "Try again", function () {
                Backend.testFind(app.playerPage, "replay").clicked()
                until("live tv: and that tunes it afresh", () => app.playerPage.live && !app.playerPage.ended && app.videoItem.position > 0.5 && app.videoItem.position < 6, function () {
                    app.playerPage.leave()
                    later(500, function () {
                        Nav.play(channel, {})
                        later(300, function () {   // the server is still tuning
                            app.playerPage.leave()
                            later(1500, function () {
                                streams(live => {
                                    check("live tv: backing out while a channel tunes still closes it on the server", live.opened === live.closed && live.opened === 4, JSON.stringify(live))
                                    downloads()
                                })
                            })
                        })
                    })
                })
            })
        })
    }
    function liveTv() {
        Nav.navigate("library", { view: { Id: "lib-livetv", Name: "Live TV", CollectionType: "livetv" } })
        until("live tv: the channels and what is on are listed", () => page("livetv") && page("livetv").channels.length === 2 && page("livetv").programs.length === 3 && page("livetv").recordings.length === 1, function () {
            var t = page("livetv")
            t.record(t.programs[1])
            until("live tv: a programme can be set to record", () => t.timerFor(t.programs[1]) !== undefined, function () {
                t.cancel(t.timerFor(t.programs[1]))
                until("live tv: and cancelled", () => t.timers.length === 0, function () {
                    Nav.openTitle(t.channels[0])
                    until("live tv: a channel plays", () => app.playerPage.live && app.videoItem.position > 0.5, function () {
                        check("live tv: with no length or seek bar", app.playerPage.duration === 0 && app.playerPage.plan.url.indexOf("LiveStreamId=ls1") > 0)
                        app.playerPage.leave()
                        later(700, function () {
                            Backend.request("GET", Api.session.server + "/__state", "", "", function (s) {
                                check("live tv: leaving closes the channel on the server", s.ok && s.data.live.opened === 1 && s.data.live.closed === 1, JSON.stringify(s.data.live))
                                nextEpisode()
                            })
                        })
                    })
                })
            })
        })
    }
    function downloads() {
        Api.items({ types: ["Movie"], sortBy: "SortName", start: 1, limit: 1 }, function (r) {
            var movie = r.items[0]
            Downloads.add([movie])
            until("downloads: a film is saved to this computer", () => Downloads.ready(movie.Id) !== null, function () {
                var file = Downloads.ready(movie.Id).file
                Nav.navigate("downloads", {})
                until("downloads: and listed", () => page("downloads") && page("downloads").entries.length === 1, function () {
                    Backend.request("GET", Api.session.server + "/__fail?match=&status=500", "", "", function () {
                        Nav.play(movie, {})
                        until("downloads: it plays from disk when the server is not answering", () => app.playerPage.plan !== null && app.playerPage.plan.url === file && app.videoItem.position > 1, function () {
                            app.playerPage.leave()
                            later(700, function () {
                                check("downloads: where you got to is kept for the server", Downloads.entry(movie.Id).unsent === true)
                                Backend.request("GET", Api.session.server + "/__fail?match=", "", "", function () {
                                    Downloads.sendUnsent()
                                    until("downloads: and sent once it answers", () => Downloads.entry(movie.Id).unsent === false, function () {
                                        Downloads.remove(Downloads.entry(movie.Id))
                                        check("downloads: deleting removes the file", Downloads.mine().length === 0 && !Backend.fileExists(file))
                                        remoteControl()
                                    })
                                })
                            })
                        })
                    })
                })
            })
        })
    }
    function remoteState(cb) { Backend.request("GET", Api.session.server + "/__remote", "", "", r => cb(r.data)) }
    function push(type, data) { Backend.request("GET", Api.session.server + "/__push?message=" + encodeURIComponent(JSON.stringify({ MessageType: type, Data: data })), "", "", function () {}) }
    function remoteControl() {
        Api.items({ types: ["Movie"], sortBy: "SortName", start: 2, limit: 1 }, function (r) {
            var movie = r.items[0]
            until("remote: the live connection to the server is up", () => Remote.connected, function () {
                later(500, function () {
                    remoteState(s => check("remote: the server is told this app can be controlled", s.capabilities && s.capabilities.SupportsMediaControl === true && s.sockets >= 1, s.sockets + " connection(s)"))
                    push("Play", { ItemIds: [movie.Id], PlayCommand: "PlayNow", StartPositionTicks: 20000000 })
                    until("remote: another device can start a film here", () => app.playerPage.active && app.videoItem.position > 2.3, function () {
                        push("Playstate", { Command: "Pause" })
                        until("remote: and pause it", () => app.videoItem.paused, function () {
                            push("Playstate", { Command: "Seek", SeekPositionTicks: 80000000 })
                            until("remote: and seek", () => Math.abs(app.videoItem.position - 8) < 1, function () {
                                push("GeneralCommand", { Name: "SetVolume", Arguments: { Volume: "40" } })
                                until("remote: and set the volume", () => app.videoItem.volume === 40, function () {
                                    push("Playstate", { Command: "Stop" })
                                    until("remote: and stop", () => !app.playerPage.active, function () { app.videoItem.volume = 100; together(movie) })
                                })
                            })
                        })
                    })
                })
            })
        })
    }
    function together(movie) {
        Sync.create("Test group")
        until("together: starting a group joins it", () => Sync.active && Sync.groupName === "Test group", function () {
            Nav.play(movie, { start: 1 })
            until("together: playing asks the server, then starts for everyone", () => app.playerPage.active && !app.videoItem.paused && app.videoItem.position > 1.5, function () {
                app.playerPage.toggle()
                until("together: pause is agreed with the server", () => app.videoItem.paused && Math.abs(app.videoItem.position - 3) < 1, function () {
                    app.playerPage.seekTo(6)
                    until("together: so is skipping, and it resumes when everyone is there", () => !app.videoItem.paused && app.videoItem.position > 6, function () {
                        remoteState(function (s) {
                            var asked = s.sync.map(x => x.what)
                            check("together: the server is told when this computer is ready", asked.indexOf("SetNewQueue") >= 0 && asked.indexOf("Ready") >= 0 && asked.indexOf("Seek") >= 0, asked.join(", "))
                            Sync.leave()
                            app.playerPage.leave()
                            check("together: leaving the group", !Sync.active)
                            others()
                        })
                    })
                })
            })
        })
    }
    // what other people on the server watch (on the pretend server: guest is watching something, sam isn't)
    function others() {
        var server = Api.session.server
        // a button by name among what is on screen (rows made by a Repeater aren't the page's own children)
        var onScreen = function (item, name) {
            if (item.objectName === name && item.visible) return item
            for (var i = 0; i < item.children.length; i++) { var hit = onScreen(item.children[i], name); if (hit) return hit }
            return null
        }
        var asAdmin = (on, then) => Backend.request("GET", server + "/__admin?set=" + (on ? 1 : 0), "", "", function () { Others.clear(); Others.refresh(); then() })
        Nav.navigate("home", {})
        until("others: someone watching shows up on Home, with their name", () => page("home") && findCards(page("home"), []).some(c => c.item && c.item.badge === "guest is watching"), function () {
            Nav.navigate("others", {})
            until("others: an administrator sees who is watching, not themselves or anyone idle", () => page("others") && Others.now.length === 1 && Others.now[0].userName === "guest", function () {
                check("others: and how far they are", Others.now[0].item.Id === "m45" && Others.now[0].position === 5, Others.now[0].item.Id + " at " + Others.now[0].position)
                until("others: their watch together group can be joined", () => onScreen(page("others"), "joinThem") !== null, function () {
                    until("others: what each person has watched most is listed", () => Others.people.length === 2 && Others.popular.length > 0, function () {
                        var guest = Others.people[0], ids = Others.popular.map(t => t.Id).join()
                        check("others: a show counts all its episodes, and a disabled account is left out", guest.name === "guest" && guest.titles[0].Id === "s9", guest.name + ": " + guest.titles.map(t => t.Id).join())
                        check("others: suggestions start with what most people watch and leave out what you have seen", ids === "m43,m41", ids)
                        joinThem()
                    })
                })
            })
        })
        function joinThem() {
            onScreen(page("others"), "fromThere").clicked()
            until("others: watching from where they are starts there", () => app.playerPage.active && app.videoItem.duration > 0 && !app.videoItem.paused && app.videoItem.position >= 5, function () {
                var was = app.videoItem.position
                Sync.share(app.playerPage.item)
                until("others: letting others join keeps the video going, in a group", () => Sync.shared && !app.videoItem.paused && app.videoItem.position > was + 1, function () {
                    remoteState(function (s) {
                        var asked = s.sync.map(x => x.what), from = asked.lastIndexOf("New"), made = s.sync[from] || {}
                        check("others: the group is named after the title, given the video and told when ready",
                              made.GroupName === "demo · " + app.playerPage.item.Name && asked.indexOf("SetNewQueue", from) > from && asked.indexOf("Ready", from) > from, made.GroupName + ": " + asked.slice(from).join())
                        app.playerPage.leave()
                        until("others: that group closes when you stop watching", () => !Sync.active, function () {
                            asAdmin(false, ordinary)
                        })
                    })
                })
            })
        }
        function ordinary() {
            until("others: an ordinary account is shown the open groups and nobody's viewing", () => Others.known && !Others.admin && Others.openGroups.length === 1 && Others.now.length === 0 && Others.nowCards.length === 0 && Others.people.length === 0, function () {
                asAdmin(true, browse)
            })
        }
    }
    function browse() {
        Nav.navigate("movies", {})
        until("browse: Movies lists titles", () => page("browse") && page("browse").items.length > 0, function () {
            var b = page("browse")
            check("browse: it has a count and the first page", b.total > 0 && b.items.length > 0, b.items.length + " of " + b.total)
            b.sort = "added"; b.reload(); b.sort = "released"; b.reload()   // changing the sort while a list is still loading must not strand it
            until("browse: changing the sort twice quickly still ends with the list", () => b.items.length > 0 && !b.loading, function () {
            check("browse: the list is back after quick changes", b.total > 0 && b.items.length > 0, b.items.length + " of " + b.total)
            Nav.navigate("genres", {})
            until("genres: the genres load", () => page("genres") && page("genres").names.length > 0, function () {
                Nav.navigate("libraries", {})
                until("libraries: the libraries load", () => page("libraries") && page("libraries").views.length > 0, function () {
                    Nav.navigate("new", {})
                    until("new: New & Popular has rows", () => page("new") && page("new").added.length > 0, search)
                })
            })
            })
        })
    }
    function search() {
        Nav.navigate("search", {})
        until("search: the page opens", () => page("search") !== null, function () {
            page("search").q = "Silent"
            until("search: typing finds titles", () => page("search").movies.length + page("search").shows.length > 0, looks)
        })
    }
    function looks() {
        var ids = ["hulu", "hbo", "disney", "netflix"], accents = { hulu: "#1ce783", hbo: "#8b5cf6", disney: "#2bbcff", netflix: "#e50914" }, ok = true
        ids.forEach(function (id) { Theme.lookId = id; if (Theme.accent.toString().toLowerCase() !== accents[id]) ok = false })
        check("looks: every look has its own colours", ok)
        check("updates: a checksum is found in a listing by file name", Updates.checksumFor("aaa " + "b".repeat(61) + "\n" + "c".repeat(64) + "  Jellyflix-1.0.0-linux-amd64.deb\n", "Jellyflix-1.0.0-linux-amd64.deb") === "c".repeat(64) && Updates.checksumFor("x", "y") === "")
        Updates.check(true)
        until("updates: it finds the newer release", () => Updates.newest === "9.9.9" && Updates.assets.length === 5, function () {
            if (Backend.updateKind === "") { check("updates: a copy that was not installed from one of our packages is only pointed at the release page", !Updates.canInstall && Updates.url !== ""); test.updatesDone = true; return }
            check("updates: it picks the package for this system", Updates.canInstall && Updates.pkgAsset !== null, Backend.updateKind + " -> " + (Updates.pkgAsset ? Updates.pkgAsset.name : "none"))
            Updates.install()
            until("updates: it downloads, checks and installs it (a dry run: nothing is really installed)", () => !Updates.installing && Updates.progress < 0 && Updates.message.indexOf("would run") === 0, function () {
                check("updates: the install command is the system's own package tool", /pkexec (env|pacman|dnf|zypper)|\.exe/.test(Updates.lastCommand), Updates.lastCommand)
                // a download that doesn't match its checksum is thrown away
                Backend.downloadUpdate("http://127.0.0.1" + ":" + Backend.testServer.split(":").pop() + "/updates/file?name=x", "x.bin", "0".repeat(64), function () {}, function (d) {
                    check("updates: a download that does not match its checksum is refused", !d.ok && /checksum/.test(d.error), d.error)
                    test.updatesDone = true
                })
            }, 20000)
        }, 20000)
        check("updates: a later version is newer, an earlier or equal one is not", Updates.isNewer("1.0.0", "1.0.1") && Updates.isNewer("0.9.9", "v0.10.0") && !Updates.isNewer("1.0.1", "1.0.1") && !Updates.isNewer("1.0.1", "1.0.0"))
        check("icon: the window icon loaded", Backend.windowIconOk, Backend.iconReport)
        MediaSession.update("Playing", "Test film", "Test series", "", 120, 5, true, true)
        var mk = MediaSession.selfCheck()
        check("media keys: the desktop can read the status and send play/pause", mk === "OK" || mk.indexOf("SKIP") === 0, mk)
        var aw = MediaSession.awakeCheck()
        check("screen: the system accepts the request to keep it on (where it has a way to ask)", aw === "OK" || aw.indexOf("SKIP") === 0, aw)
        MediaSession.clear()
        check("screen: it is let go of when nothing plays", !MediaSession.keepAwake)
        Settings.touchMode = "off"; Settings.touched = true
        var offOk = !Nav.touch
        Settings.touchMode = "auto"; Settings.touched = false
        var mouseOk = !Nav.touch
        Settings.touched = true
        var a6 = Util.addressCandidates("[::1]:8096"), a4 = Util.addressCandidates("jelly.example.com"), a8 = Util.addressCandidates("http://192.168.1.10:8096/web/index.html")
        check("login: server addresses are understood (IPv6 in brackets, a bare name, a pasted web address)", a6[0] === "http://[::1]:8096" && a4[0] === "https://jelly.example.com" && a8.length === 1 && a8[0] === "http://192.168.1.10:8096", a6[0] + " | " + a4[0] + " | " + a8.join(","))
        var junk = ({ scale: 99, speed: "fast", subSize: "tiny", hoverControls: "narrow", controlsHide: 5 })
        Backend.setSetting("settings", JSON.stringify(junk)); var keepScale = Settings.scale, keepSize = Settings.subSize, keepHide = Settings.controlsHide
        Settings.load()
        check("settings: a saved value this version can't use is ignored, the others are kept", Settings.scale === keepScale && Settings.subSize === keepSize && Settings.speed === 1 && Settings.controlsHide === 5, "scale " + Settings.scale + ", subSize " + Settings.subSize + ", speed " + Settings.speed)
        Settings.reset()
        var touchOk = Nav.touch
        Settings.touchMode = "on"
        check("touch: Auto follows what was used last, On and Off are fixed", offOk && mouseOk && touchOk && Nav.touch)
        Settings.touchMode = "auto"; Settings.touched = false
        Nav.navigate("settings", {})
        until("settings: the page opens with its sections", () => page("settings") !== null, function () {
            check("settings: the options are there", page("settings").sections.length === 5 && page("settings").sections.reduce((n, s) => n + s.rows.length, 0) > 30, page("settings").sections.reduce((n, s) => n + s.rows.length, 0) + " options")
            Settings.rowSeasonal = true
            history()
        })
    }
    function history() {
        var depth = app.stackView.depth
        check("history: Back is possible and Forward is not yet", app.canBack && !app.canForward, "depth " + depth)
        Nav.back()
        until("history: Back leaves the page", () => page("settings") === null && app.stackView.depth === depth - 1, function () {
            check("history: Forward is now possible", app.canForward)
            check("history: the top bar highlights the page you are back on", app.route === app.stackView.currentItem.navSpec.route, app.route)
            Nav.forward()
            until("history: Forward brings the page back", () => page("settings") !== null && app.stackView.depth === depth, function () {
                check("history: nothing is left to go forward to", !app.canForward)
                Nav.back()
                Nav.navigate("movies", {})   // a new page ends the forward list
                until("history: a new page clears Forward", () => page("browse") !== null && !app.canForward && app.stackView.depth === depth, function () {
                    Nav.navigate("movies", {})
                    check("history: asking for the page you are on adds nothing", app.stackView.depth === depth)
                    Nav.navigate("home", {})
                    until("history: Home opens", () => page("home") !== null && app.atHome, function () {
                        check("history: Home is one step on", app.stackView.depth === depth + 1)
                        signOut()
                    })
                })
            })
        })
    }
    function signOut() {
        until("updates: the whole update path ran", () => updatesDone, function () { signOutNow() }, 40000)
    }
    function signOutNow() {
        var server = Api.session ? Api.session.server : ""
        Nav.navigate("signout", {})
        until("account: signing out shows the sign-in page again", () => !app.signedIn && app.loginPage.visible, function () {
            Backend.request("GET", server + "/__state?id=none", "", "", function (r) {
                check("account: signing out tells the server", r.ok && r.data.logouts === 1, JSON.stringify(r.data))
                finish()
            })
        })
    }
}
