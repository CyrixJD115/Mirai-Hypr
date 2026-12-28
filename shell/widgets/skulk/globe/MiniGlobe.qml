import QtQuick

// The globe of Skulk Mini: nothing on it but the net.
Globe {
    id: root
    readonly property string told: {
        const p = places.find(p => isChosen(p)), h = p ? p.list[0] : null
        return h ? [store.nameOf(h) + (p.list.length > 1 ? " and " + (p.list.length - 1) + " more" : ""), store.spotOf(h), h.rtt ? Math.round(h.rtt) + " ms" : "", p.down + p.up > 0 ? "↓ " + store.rate(p.down) + "  ↑ " + store.rate(p.up) : ""].filter(s => s).join("  ·  ") : ""
    }
    property bool found: false
    small: true; labels: false; map: ""; nearest: 2.6; titles: 5
    onPicked: t => { chosen = t && t.kind === "place" ? t.place.list[0].ip || t.place.list[0].name : "" }
    onLooked: chosen = ""
    // At first it turns to where you are.
    Connections { target: root.store; function onNetChanged() { if (!root.found && root.store.home) { root.found = true; root.fly(root.store.home.lat * 0.75, root.store.home.lon, 1) } } }
}
