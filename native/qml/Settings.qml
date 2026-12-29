pragma Singleton
import QtQuick
import Jellyflix

/// Every option on the Settings page, kept between runs.
QtObject {
    id: s
    property bool ready: false

    property bool autoplayNext: true
    property int nextCountdown: 5            // seconds before the next episode starts by itself
    property int stillWatching: 0            // ask "Are you still watching?" after this many episodes with nobody touching anything; 0 never
    property string resumeMode: "resume"     // resume, ask, start: what Play does with something part watched
    property int skipSeconds: 10             // how far the back and forward buttons jump
    property string streamQuality: "original" // original, 1080, 720, 480: anything but the first has the server convert
    property string downloadShows: "original"  // the same choices, for downloaded episodes
    property string downloadMovies: "original" // and for downloaded movies
    property int keepNext: 0                 // finishing a downloaded episode swaps it for the next ones, this many; 0 off
    property string skipIntro: "button"      // button, auto, off
    property string audioLang: ""
    property string subtitleMode: "foreign"  // off, foreign, always
    property string subtitleLang: "eng"
    property real speed: 1
    property string cardSize: "medium"
    property bool showHero: true
    property bool rotateHero: true
    property bool reduceMotion: false
    property real scale: 1
    property real controlsScale: 1
    property string hoverControls: "narrow"  // narrow, always, off
    property int controlsHide: 3
    property bool rememberVolume: true
    property string subSize: "medium"
    property string preferredVersion: "server"  // server, highest, 1080, 720: which copy to play when there are several
    property bool passthrough: false            // send Dolby and DTS to a receiver as they are
    property bool nightMode: false              // even out loud and quiet
    property string audioDevice: "auto"
    property string subPosition: "bottom"       // bottom, raised, middle, top
    property string subFont: "sans-serif"
    property bool remoteControl: true           // let a phone or another client control this one
    property string subColor: "white"
    property string subBackground: "shadow"
    property string externalPlayer: "auto"
    property string seasonalStyle: "classics"
    property bool rowContinue: true
    property bool rowNextUp: true
    property bool rowMyList: true
    property bool rowSeasonal: true
    property bool rowRecommended: true
    property bool rowRecent: true
    property bool rowTopRated: true
    property bool rowOthers: true
    property int genreRows: 6
    property string hwdec: "auto-safe"
    property string touchMode: "auto"       // auto, on, off
    property bool autoUpdate: true
    property bool posterTitles: true          // a title on every poster, not only on hover
    property bool touched: false           // the last thing used was a touch screen (not saved)

    readonly property var keys: ["autoplayNext", "skipIntro", "audioLang", "subtitleMode", "subtitleLang", "speed", "cardSize", "showHero", "rotateHero",
        "reduceMotion", "scale", "controlsScale", "hoverControls", "controlsHide", "rememberVolume", "subSize", "subColor", "subBackground", "externalPlayer",
        "seasonalStyle", "touchMode", "autoUpdate", "posterTitles", "rowContinue", "rowNextUp", "rowMyList", "rowSeasonal", "rowRecommended", "rowRecent", "rowTopRated", "rowOthers", "genreRows", "hwdec",
        "preferredVersion", "passthrough", "nightMode", "audioDevice", "subPosition", "subFont", "remoteControl",
        "nextCountdown", "stillWatching", "resumeMode", "skipSeconds", "streamQuality", "downloadShows", "downloadMovies", "keepNext"]
    readonly property var defaults: ({})

    // A saved value that this version doesn't understand (a hand-edited file, or one from another version) is ignored, so a bad number or an
    // unknown word can't leave the window unusable or hand the player an option it doesn't have.
    readonly property var choices: ({
        skipIntro: ["button", "auto", "off"], subtitleMode: ["off", "foreign", "always"], hoverControls: ["narrow", "always", "off"],
        cardSize: ["small", "medium", "large"], touchMode: ["auto", "on", "off"], subSize: ["small", "medium", "large", "huge"],
        subColor: ["white", "yellow", "cyan", "green"], subBackground: ["none", "shadow", "dark", "solid"], seasonalStyle: ["classics", "all"], hwdec: ["auto-safe", "auto", "no"],
        preferredVersion: ["server", "highest", "1080", "720"], subPosition: ["bottom", "raised", "middle", "top"], subFont: ["sans-serif", "serif", "monospace"],
        nextCountdown: [5, 10, 15, 20, 30], stillWatching: [0, 2, 3, 4, 5], resumeMode: ["resume", "ask", "start"], skipSeconds: [5, 10, 15, 30],
        streamQuality: ["original", "1080", "720", "480"], downloadShows: ["original", "1080", "720", "480"], downloadMovies: ["original", "1080", "720", "480"], keepNext: [0, 1, 2, 3, 5]
    })
    readonly property var ranges: ({ scale: [0.5, 3], controlsScale: [0.5, 3], speed: [0.25, 4], controlsHide: [0, 60], genreRows: [0, 40] })
    function sensible(k, v) {
        if (choices[k]) return choices[k].indexOf(v) >= 0
        if (ranges[k]) return isFinite(v) && v >= ranges[k][0] && v <= ranges[k][1]
        return true
    }
    function load() {
        var saved = {}
        try { saved = JSON.parse(Backend.setting("settings", "{}")) } catch (e) { saved = {} }
        keys.forEach(function (k) { defaults[k] = s[k]; if (saved[k] !== undefined && typeof saved[k] === typeof s[k] && sensible(k, saved[k])) s[k] = saved[k] })
        Theme.cards = cardSize
        ready = true
    }
    function save() {
        if (!ready) return
        var out = {}
        keys.forEach(k => out[k] = s[k])
        Backend.setSetting("settings", JSON.stringify(out))
    }
    function reset() { keys.forEach(k => s[k] = defaults[k]); Theme.cards = cardSize; save() }

    onCardSizeChanged: { Theme.cards = cardSize; save() }
    onAutoplayNextChanged: save()
    onSkipIntroChanged: save()
    onAudioLangChanged: save()
    onSubtitleModeChanged: save()
    onSubtitleLangChanged: save()
    onSpeedChanged: save()
    onShowHeroChanged: save()
    onRotateHeroChanged: save()
    onReduceMotionChanged: save()
    onScaleChanged: save()
    onControlsScaleChanged: save()
    onHoverControlsChanged: save()
    onControlsHideChanged: save()
    onRememberVolumeChanged: save()
    onSubSizeChanged: save()
    onSubColorChanged: save()
    onSubBackgroundChanged: save()
    onExternalPlayerChanged: save()
    onSeasonalStyleChanged: save()
    onRowContinueChanged: save()
    onRowNextUpChanged: save()
    onRowMyListChanged: save()
    onRowSeasonalChanged: save()
    onRowRecommendedChanged: save()
    onRowRecentChanged: save()
    onRowTopRatedChanged: save()
    onGenreRowsChanged: save()
    onHwdecChanged: save()
    onTouchModeChanged: save()
    onAutoUpdateChanged: save()
    onPosterTitlesChanged: save()
    onPreferredVersionChanged: save()
    onPassthroughChanged: save()
    onNightModeChanged: save()
    onAudioDeviceChanged: save()
    onSubPositionChanged: save()
    onSubFontChanged: save()
    onRemoteControlChanged: { save(); if (ready && Remote.connected) Remote.announce() }
    onNextCountdownChanged: save()
    onStillWatchingChanged: save()
    onResumeModeChanged: save()
    onSkipSecondsChanged: save()
    onStreamQualityChanged: save()
    onDownloadShowsChanged: save()
    onDownloadMoviesChanged: save()
    onKeepNextChanged: save()
}
