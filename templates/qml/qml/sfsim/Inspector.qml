// Simulator helper: lets `sfsim ui`, `sfsim tap-text` and AI tools see which texts and
// controls are on screen and where, and `sfsim copy` / `sfsim paste` reach the clipboard.
// It only does something inside the Sailfish simulator (it checks for
// /usr/libexec/sailfish-sim/sfsim-guest) and is idle on real phones. Keep it in the project.
import QtQuick 2.6
import Sailfish.Silica 1.0
import io.thp.pyotherside 1.5

Item {
    id: inspector

    function topItem() {
        var i = inspector
        while (i.parent) i = i.parent
        return i
    }

    // above: the text of the nearest item listed above this one. A PageHeader's or TextSwitch's
    // own Label, a TextField's placeholder, say the same again: the control alone is listed.
    function describe(item, out, above) {
        if (!item || !item.visible || item.opacity === 0) return
        var label = ""
        if (typeof item.text === "string" && item.text.length > 0) label = item.text
        else if (typeof item.title === "string" && item.title.length > 0) label = item.title
        else if (typeof item.placeholderText === "string" && item.placeholderText.length > 0) label = item.placeholderText
        else if (typeof item.label === "string" && item.label.length > 0 && typeof item.text === "string") label = item.label
        if (label.length > 0 && label === above) label = ""
        if (label.length > 0 && item.width > 0 && item.height > 0) {
            var p = item.mapToItem(null, 0, 0)
            var q = item.mapToItem(null, item.width, item.height)
            var x1 = Math.min(p.x, q.x), y1 = Math.min(p.y, q.y)
            var w = Math.abs(q.x - p.x), h = Math.abs(q.y - p.y)
            var e = { text: label.replace(/\s+/g, " "), type: String(item).split("(")[0].split("_QML")[0],
                      x: Math.round(x1 + w / 2), y: Math.round(y1 + h / 2), w: Math.round(w), h: Math.round(h),
                      field: typeof item.placeholderText === "string" }
            if (typeof item.checked === "boolean") e.checked = item.checked   // TextSwitch, Switch
            out.push(e)
            above = label
        }
        // visibleChildren, not children: Silica components (ContextMenu, ListItem, ...) redefine
        // `children` to point at an inner column, which would hide their menus from us
        var kids = item.visibleChildren !== undefined ? item.visibleChildren : item.children
        for (var i = 0; i < kids.length; i++) describe(kids[i], out, above)
    }

    Python {
        id: py
        property bool enabled: false
        Component.onCompleted: {
            addImportPath(Qt.resolvedUrl("."))
            importModule("sfsim_inspector", function () {
                py.call("sfsim_inspector.enabled", [], function (on) { py.enabled = on })
            })
        }
    }

    Timer {
        interval: 400
        repeat: true
        running: py.enabled && Qt.application.active
        onTriggered: py.call("sfsim_inspector.pending", [], function (req) {
            if (!req) return
            var reply
            if (req.cmd === "clip-get") {
                reply = { text: Clipboard.text }
            } else if (req.cmd === "clip-set") {
                Clipboard.text = req.text
                reply = { ok: true }
            } else {
                reply = []
                inspector.describe(inspector.topItem(), reply)
            }
            py.call("sfsim_inspector.answer", [req.token, JSON.stringify(reply)])
        })
    }
}
