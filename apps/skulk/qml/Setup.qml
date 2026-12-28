import QtQuick
import "."

Flickable {
    id: root
    required property var app
    required property var store
    property string error: ""
    readonly property var o: app.ask || ({})
    contentHeight: all.height; clip: true; boundsBehavior: Flickable.StopAtBounds
    component Choice: Column {
        property string name; property string help
        default property alias taps: row.data
        width: all.width; spacing: 4
        Words { text: parent.name; font.pixelSize: 15; font.weight: Font.DemiBold }
        Words { width: parent.width; text: parent.help; wrapMode: Text.WordWrap; elide: Text.ElideNone; font.pixelSize: 12; color: Look.dim }
        Row { id: row; spacing: 6 }
    }
    Column {
        id: all
        width: root.width; spacing: 13
        Words { title: true; text: "Setup" }
        Choice {
            name: "Deep capture"
            help: "Counts UDP (QUIC, calls, games) for each address, and reads the names in DNS answers and TLS greetings. A small helper sees the packets and keeps nothing. Switching it asks for your password, once."
            Tap { text: "On"; on: root.store.net.deep; tone: Look.warm; onTapped: root.store.ask({ ask: "capture", value: true }, v => root.error = v.error || "") }
            Tap { text: "Off"; on: !root.store.net.deep; onTapped: if (root.store.net.deep) root.store.ask({ ask: "capture", value: false }, v => root.error = v.error || "") }
        }
        Choice {
            name: "Keep running"
            help: "The engine keeps its history and warns you even with no window or widget open."
            Tap { text: "Always"; on: !!root.o.always; onTapped: root.store.ask({ ask: "always", value: true }, v => { root.error = v.error || ""; root.app.ask = Object.assign({}, root.o, { always: v.always }) }) }
            Tap { text: "Only when open"; on: !root.o.always; onTapped: root.store.ask({ ask: "always", value: false }, v => { root.error = v.error || ""; root.app.ask = Object.assign({}, root.o, { always: v.always }) }) }
        }
        Choice {
            name: "Route changes"; help: "How many of RIPE's listening posts to hear. More means more traffic: about 30 kB/s, 60 kB/s, or 130 kB/s and up."
            Repeater { model: [["light", "Two"], ["wide", "More"], ["everything", "All"]]; Tap { required property var modelData; text: modelData[1]; on: root.o.routes === modelData[0]; onTapped: root.app.set_("routes", modelData[0]) } }
        }
        Choice { name: "Remember places"; help: "Keeps the addresses you were connected to, on this computer only."; Tap { text: "Yes"; on: root.o.history === true; onTapped: root.app.set_("history", true) } Tap { text: "No"; on: root.o.history === false; onTapped: root.app.set_("history", false) } }
        Choice { name: "Ask for names"; help: "Asks your name server what an address is called."; Tap { text: "Yes"; on: root.o.reverse === true; onTapped: root.app.set_("reverse", true) } Tap { text: "No"; on: root.o.reverse === false; onTapped: root.app.set_("reverse", false) } }
        Choice { name: "Warnings"; help: "A notification when something on a list of dangerous addresses is contacted."; Tap { text: "Yes"; on: root.o.notify === true; onTapped: root.app.set_("notify", true) } Tap { text: "No"; on: root.o.notify === false; onTapped: root.app.set_("notify", false) } }
        Choice {
            name: "Your place"; help: root.o.home ? "Set by you." : "Guessed from your public address: " + (root.store.home ? root.store.home.name : "unknown") + ". Click your real place on the globe, then press Set."
            Tap { text: "Set to the marked place"; enabled: !!root.app.lastSpot; onTapped: root.app.set_("home", { lat: root.app.lastSpot[0], lon: root.app.lastSpot[1], name: "Home" }) }
            Tap { text: "Guess"; on: !root.o.home; onTapped: root.app.set_("home", null) }
        }
        Words { width: parent.width; visible: root.error !== ""; text: root.error; color: Look.danger; wrapMode: Text.WordWrap; elide: Text.ElideNone }
        Words { width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone; font.pixelSize: 11; color: Look.dim; text: "Places of addresses: DB-IP. Cities: GeoNames. Sea cables: TeleGeography. Routes and pings: RIPE NCC. Outages: IODA. Weather: Open-Meteo, RainViewer, EUMETSAT and NOAA. Quakes: USGS. Storms: NASA EONET. Lights and view from space: NASA. Map: © OpenStreetMap contributors, OpenMapTiles, OpenFreeMap. The places of your addresses are looked up on this computer." }
    }
}
