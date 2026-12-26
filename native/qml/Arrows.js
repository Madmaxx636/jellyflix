.pragma library
// Moving between things with the arrow keys (or a remote's direction pad): the nearest one in that direction gets the focus,
// and the page scrolls to keep it in view.

// which way an arrow key points, or "" for any other key (or an arrow held with Alt, Ctrl or the system key)
function dirOf(event) {
    if (event.modifiers & (Qt.AltModifier | Qt.ControlModifier | Qt.MetaModifier)) return ""
    return event.key === Qt.Key_Left ? "left" : event.key === Qt.Key_Right ? "right" : event.key === Qt.Key_Up ? "up" : event.key === Qt.Key_Down ? "down" : ""
}

function collect(item, out) {
    if (!item || !item.visible || !item.enabled || item.opacity === 0) return out
    if (item.activeFocusOnTab && item.width > 0 && item.height > 0) out.push(item)
    var kids = item.children
    for (var i = 0; i < kids.length; i++) collect(kids[i], out)
    return out
}

function nearest(from, list, root, dir) {
    var f = from.mapToItem(root, 0, 0, from.width, from.height)
    var fx = f.x + f.width / 2, fy = f.y + f.height / 2
    var best = null, bestCost = 1e12
    for (var i = 0; i < list.length; i++) {
        var it = list[i]
        if (it === from) continue
        var r = it.mapToItem(root, 0, 0, it.width, it.height)
        var dx = r.x + r.width / 2 - fx, dy = r.y + r.height / 2 - fy
        var cost
        if (dir === "left" || dir === "right") {
            // only along the same line
            if (r.y > f.y + f.height - 4 || r.y + r.height < f.y + 4) continue
            if (dir === "right" ? dx <= 1 : dx >= -1) continue
            cost = Math.abs(dx)
        } else {
            if (dir === "down" ? r.y + r.height / 2 <= f.y + f.height - 2 : r.y + r.height / 2 >= f.y + 2) continue
            cost = Math.abs(dy) * 4 + Math.abs(dx)
        }
        if (cost < bestCost) { best = it; bestCost = cost }
    }
    return best
}

// scrolls every scrolling area around the item so that it can be seen
function reveal(item, topRoom, bottomRoom) {
    var low = bottomRoom || 0
    for (var p = item.parent; p; p = p.parent) {
        if (p.contentY === undefined || !p.contentItem) continue
        var r = item.mapToItem(p.contentItem, 0, 0, item.width, item.height)
        if (p.contentHeight > p.height + 1) {
            if (r.y < p.contentY + topRoom) p.contentY = Math.max(p.originY, r.y - topRoom - 20)
            else if (r.y + r.height > p.contentY + p.height - low - 20) p.contentY = Math.min(p.originY + p.contentHeight - p.height, r.y + r.height - p.height + low + 40)
        }
        if (p.contentWidth > p.width + 1) {
            var left = p.leftMargin || 0, right = p.rightMargin || 0
            if (r.x < p.contentX + left) p.contentX = Math.max(p.originX - left, r.x - left)
            else if (r.x + r.width > p.contentX + p.width - right) p.contentX = Math.min(p.originX + p.contentWidth - p.width + right, r.x + r.width - p.width + right)
        }
    }
}

/// `areas` are searched in order: the page first, then what floats over it (the top bar).
function move(root, areas, current, dir, topRoom, bottomRoom) {
    var all = areas.map(a => collect(a, []))
    var known = current && all.some(l => l.indexOf(current) >= 0)
    var next = null
    if (!known) next = all[0][0] || (all[1] && all[1][0]) || null
    else {
        var mine = all.findIndex(l => l.indexOf(current) >= 0)
        next = nearest(current, all[mine], root, dir)
        if (!next) for (var i = 0; i < all.length && !next; i++) if (i !== mine && (dir === "up" || dir === "down")) next = nearest(current, all[i], root, dir)
    }
    if (!next) return false
    next.forceActiveFocus(Qt.TabFocusReason)
    reveal(next, topRoom, bottomRoom)
    return true
}
