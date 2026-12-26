import QtQuick
import Jellyflix

/// Live TV: what is on each channel now, the guide for one channel (with recording), and what has been recorded.
PageBase {
    id: page
    objectName: "livetv"
    property string tab: "channels"
    property var channels: []
    property var programs: []
    property var recordings: []
    property var timers: []
    property string channel: ""
    property bool loaded: false
    property string error: ""

    Component.onCompleted: {
        Api.channels((list, e) => {
            channels = list; error = e; loaded = true
            if (list.length) { channel = list[0].Id; loadGuide() }
        })
        loadRecordings()
    }
    function loadGuide() { var want = channel; Api.programs(want, list => { if (want === page.channel) programs = list }) }
    function loadRecordings() {
        Api.recordings(list => recordings = list)
        Api.timers(list => timers = list)
    }
    function timerFor(program) { return timers.find(t => t.ProgramId === program.Id) }
    function record(program) {
        Api.record(program.Id, function (ok, why) {
            if (!ok) Toast.show("Couldn't set up the recording: " + why)
            page.loadRecordings()
        })
    }
    function cancel(timer) {
        Api.cancelTimer(timer.Id, function (ok, why) {
            if (!ok) Toast.show("Couldn't cancel the recording: " + why)
            page.loadRecordings()
        })
    }
    function when(iso) { return iso ? Qt.formatDateTime(new Date(iso), "ddd h:mm ap") : "" }
    function clockTime(iso) { return iso ? Qt.formatDateTime(new Date(iso), "h:mm ap") : "" }

    Text { text: "Live TV"; color: "white"; font.pixelSize: 32; font.bold: true; bottomPadding: 14 }
    Seg { options: [{ value: "channels", label: "On now" }, { value: "guide", label: "Guide" }, { value: "recordings", label: "Recordings" }]; value: page.tab
        onPicked: v => { page.tab = v; if (v === "recordings") page.loadRecordings() } }
    Item { width: 1; height: 18 }
    LoadError { message: page.error; what: "the channels" }
    Text { visible: page.loaded && page.error === "" && page.channels.length === 0; text: "The server has no channels."; color: Theme.muted; font.pixelSize: 18 }

    Column {
        visible: page.tab === "channels"; width: parent.width; spacing: 4
        Repeater {
            model: page.channels
            delegate: Item {
                id: row
                readonly property var on: modelData.CurrentProgram || null
                width: parent.width; height: 74
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: hit.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : Theme.card }
                Image { x: 10; width: 90; height: 54; anchors.verticalCenter: parent.verticalCenter; fillMode: Image.PreserveAspectFit; asynchronous: true
                    source: modelData.ImageTags && modelData.ImageTags.Primary ? Api.image(modelData.Id, modelData.ImageTags.Primary, 180) : "" }
                Column {
                    x: 116; width: parent.width - 130; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                    Text { text: (modelData.ChannelNumber ? modelData.ChannelNumber + "  " : "") + modelData.Name; color: "white"; font.pixelSize: 15; font.bold: true }
                    Text { width: parent.width; elide: Text.ElideRight; color: Theme.muted; font.pixelSize: 13
                        text: row.on ? row.on.Name + (row.on.EndDate ? "  ·  until " + page.clockTime(row.on.EndDate) : "") : "No guide information" }
                    Rectangle {
                        visible: !!row.on && !!row.on.StartDate && !!row.on.EndDate
                        width: Math.min(360, parent.width); height: 3; color: Qt.rgba(1, 1, 1, 0.18)
                        Rectangle { height: parent.height; color: Theme.accent
                            width: parent.visible ? parent.width * Math.max(0, Math.min(1, (Date.now() - Date.parse(row.on.StartDate)) / (Date.parse(row.on.EndDate) - Date.parse(row.on.StartDate)))) : 0 }
                    }
                }
                Press { id: hit; anchors.fill: parent; hoverEnabled: true; onClicked: Nav.play(modelData, {}) }
            }
        }
    }

    Column {
        visible: page.tab === "guide" && page.channels.length > 0; width: parent.width; spacing: 4
        Select { value: page.channel; options: page.channels.map(c => ({ value: c.Id, label: (c.ChannelNumber ? c.ChannelNumber + "  " : "") + c.Name })); onPicked: v => { page.channel = v; page.programs = []; page.loadGuide() } }
        Item { width: 1; height: 8 }
        Repeater {
            model: page.programs
            delegate: Item {
                id: slot
                readonly property var timer: page.timerFor(modelData)
                width: parent.width; height: 56
                Text { x: 10; width: 130; anchors.verticalCenter: parent.verticalCenter; text: page.when(modelData.StartDate); color: Theme.muted; font.pixelSize: 13 }
                Column {
                    x: 150; width: parent.width - 320; anchors.verticalCenter: parent.verticalCenter
                    Text { width: parent.width; elide: Text.ElideRight; text: modelData.Name + (modelData.EpisodeTitle ? " · " + modelData.EpisodeTitle : ""); color: "white"; font.pixelSize: 15 }
                    Text { width: parent.width; elide: Text.ElideRight; text: modelData.Overview || ""; color: Theme.muted; font.pixelSize: 12 }
                }
                Btn { anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; small: true
                    text: slot.timer ? "Cancel recording" : "Record"; onClicked: slot.timer ? page.cancel(slot.timer) : page.record(modelData) }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
            }
        }
    }

    Column {
        visible: page.tab === "recordings"; width: parent.width; spacing: 12
        Text { visible: page.timers.length > 0; text: "Scheduled"; color: "white"; font.pixelSize: 21; font.bold: true }
        Repeater {
            model: page.timers
            delegate: Item {
                width: parent.width; height: 40
                Text { x: 10; anchors.verticalCenter: parent.verticalCenter; color: "white"; font.pixelSize: 14; text: modelData.Name + "  ·  " + page.when(modelData.StartDate) }
                Btn { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; small: true; text: "Cancel"; onClicked: page.cancel(modelData) }
            }
        }
        Text { visible: page.recordings.length > 0; text: "Recorded"; color: "white"; font.pixelSize: 21; font.bold: true }
        Flow {
            width: parent.width; spacing: 12
            Repeater { model: page.recordings; delegate: Item { width: Theme.cardWideW; height: Theme.cardWideW * 9 / 16 + 18
                Card { item: modelData; wide: true } } }
        }
        Text { visible: page.recordings.length === 0 && page.timers.length === 0; text: "Nothing recorded or scheduled."; color: Theme.muted; font.pixelSize: 18 }
    }
}
