// Says what core/Style.qml makes of each case in STYLE_CASES, for tests/style.sh
// to hold against den_core::style. Run with a configuration folder of its own.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

ShellRoot {
    FileView {
        path: Quickshell.env("STYLE_CASES"); blockLoading: true
        onLoaded: {
            const cases = JSON.parse(text()), usual = {};
            const known = ["hologram", "holoStyle", "styleShape", "styleLight", "styleGrid", "styleGlass", "styleMotion", "styleType", "holoDots", "holoFrame", "holoLine", "holoGlow", "holoReveal", "holoDuration"];
            Settings.o.motion = false; // it would glide
            for (const k of known) usual[k] = Settings.o[k];
            for (const c of cases) {
                for (const k of known) Settings.o[k] = c[k] ?? usual[k];
                const out = {}, fonts = {};
                for (const k of ["at", "name", "radius", "cut", "line", "glow", "icon", "grid", "body", "shade", "shadow", "duration", "track", "caps", "reveal", "heavy", "ticks", "hologram"]) out[k] = Style[k];
                for (const k of ["mono", "main", "title", "reading", "numbers", "label"]) fonts[k] = Style.fonts[k];
                out.fonts = fonts;
                console.info("STYLE " + JSON.stringify(out));
            }
            console.info("STYLE done");
        }
    }
}
