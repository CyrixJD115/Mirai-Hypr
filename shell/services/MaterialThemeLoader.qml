pragma Singleton
import QtQuick
import Quickshell
import qs.core
import qs.modules.common

// Feeds the Mirai palette to the widgets that came from illogical-impulse,
// in place of colours generated from the wallpaper.
Singleton {
    id: root
    function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1) }
    readonly property var map: {
        const T = Theme, layer = t => mix(T.bg, T.steel, t), box = (c, t) => mix(T.bg, c, t)
        const out = {
            background: T.bg, onBackground: T.fg, surface: T.bg, surfaceDim: T.ink, surfaceBright: layer(0.5),
            surfaceContainerLowest: mix(T.bg, T.ink, 0.5), surfaceContainerLow: layer(0.13), surfaceContainer: layer(0.21),
            surfaceContainerHigh: layer(0.31), surfaceContainerHighest: layer(0.42), surfaceVariant: layer(0.42),
            onSurface: T.fg, onSurfaceVariant: mix(T.dim, T.fg, 0.4), inverseSurface: layer(0.55), inverseOnSurface: T.fg,
            outline: T.dim, outlineVariant: T.steel, surfaceTint: T.neon,
            primary: T.neon, onPrimary: T.ink, primaryContainer: box(T.neon, 0.24), onPrimaryContainer: mix(T.neon, T.fg, 0.35), inversePrimary: box(T.neon, 0.6),
            secondary: T.peri, onSecondary: T.ink, secondaryContainer: box(T.peri, 0.26), onSecondaryContainer: mix(T.peri, T.fg, 0.6),
            tertiary: T.violet, onTertiary: T.ink, tertiaryContainer: box(T.violet, 0.28), onTertiaryContainer: mix(T.violet, T.fg, 0.6),
            error: T.rose, onError: T.ink, errorContainer: box(T.rose, 0.3), onErrorContainer: mix(T.rose, T.fg, 0.6),
            success: T.mint, onSuccess: T.ink, successContainer: box(T.mint, 0.26), onSuccessContainer: mix(T.mint, T.fg, 0.6)
        }
        for (const [n, c] of [["primary", T.neon], ["secondary", T.peri], ["tertiary", T.violet]]) {
            const N = n[0].toUpperCase() + n.slice(1)
            out[n + "Fixed"] = mix(c, T.fg, 0.4); out[n + "FixedDim"] = c
            out["on" + N + "Fixed"] = T.ink; out["on" + N + "FixedVariant"] = box(c, 0.4)
        }
        return out
    }
    onMapChanged: reapplyTheme()
    function reapplyTheme() { for (const k in map) Appearance.m3colors["m3" + k] = map[k] }
    function toggleLightDark() {}
    Component.onCompleted: reapplyTheme()
}
