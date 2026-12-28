pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Weather from wttr.in for every place in bar.weather.places, each
// { "name": "shown name", "query": "City, State", "note": "optional" }.
// Nothing is requested while the list is empty.
Singleton {
    id: root
    readonly property var places: Config.ready ? Config.options.bar.weather.places : []
    readonly property bool useUSCS: Config.options.bar.weather.useUSCS
    readonly property int current: places.length ? Math.min(Config.options.bar.weather.selected, places.length - 1) : 0
    property var raw: ({})  // query -> last answer
    readonly property var all: places.map(p => refine(p, raw[p.query]))
    readonly property var data: all[current] ?? refine({ name: "" }, null)

    function next() { if (places.length) Config.options.bar.weather.selected = (current + 1) % places.length }
    function getData() { for (let i = 0; i < fetchers.count; ++i) fetchers.objectAt(i)?.go() }

    function refine(place, got) {
        const us = useUSCS, c = got?.current ?? {}, d = got?.today ?? {}, a = d.astronomy?.[0] ?? {}, deg = us ? "°F" : "°C"
        return {
            where: got?.where ?? null,
            ready: !!got, city: place.name, note: place.note ?? "",
            description: (c.weatherDesc?.[0]?.value ?? "").trim(),
            wCode: c.weatherCode ?? "113", uv: c.uvIndex ?? "–", humidity: (c.humidity ?? "–") + "%",
            sunrise: a.sunrise ?? "–", sunset: a.sunset ?? "–", windDir: c.winddir16Point ?? "",
            temp: (c[us ? "temp_F" : "temp_C"] ?? "--") + deg,
            tempFeelsLike: (c[us ? "FeelsLikeF" : "FeelsLikeC"] ?? "--") + deg,
            high: (d[us ? "maxtempF" : "maxtempC"] ?? "--") + "°", low: (d[us ? "mintempF" : "mintempC"] ?? "--") + "°",
            wind: us ? (c.windspeedMiles ?? "–") + " mph" : (c.windspeedKmph ?? "–") + " km/h",
            precip: us ? (c.precipInches ?? "–") + " in" : (c.precipMM ?? "–") + " mm",
            visib: us ? (c.visibilityMiles ?? "–") + " mi" : (c.visibility ?? "–") + " km",
            press: us ? (c.pressureInches ?? "–") + " inHg" : (c.pressure ?? "–") + " hPa",
            lastRefresh: got?.at ?? "never"
        }
    }

    Instantiator {
        id: fetchers
        model: ScriptModel { values: root.places.map(p => p.query) }
        delegate: Scope {
            id: one
            required property string modelData
            function go() { curl.running = true }
            Component.onCompleted: go()
            Process {
                id: curl
                command: ["curl", "-sf", "-m", "20", "https://wttr.in/" + encodeURIComponent(one.modelData) + "?format=j1"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        let ok = false
                        try {
                            const j = JSON.parse(text)
                            root.raw = Object.assign({}, root.raw, { [one.modelData]: { current: j.current_condition[0], today: j.weather[0], at: DateTime.time, where: [Number(j.nearest_area?.[0]?.latitude), Number(j.nearest_area?.[0]?.longitude)] } })
                            ok = true
                        } catch (e) {}
                        // Old readings stay up; a failed request tries again sooner.
                        again.interval = ok ? Math.max(10, Config.options.bar.weather.fetchInterval) * 60000 : 120000
                        again.restart()
                    }
                }
            }
            Timer { id: again; onTriggered: one.go() }
        }
    }
}
