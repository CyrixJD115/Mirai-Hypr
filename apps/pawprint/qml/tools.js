.pragma library
// Every tool: its key, its sign, what can be chosen for it (`has`), and how it begins (`is`).
const all = [
    { id: "select", key: "V", glyph: "\u{F01BF}", name: "Select", help: "Move, change, turn and delete marks" },
    { id: "crop", key: "C", glyph: "\u{F019E}", name: "Crop", help: "Keep only a part. It can be changed later" },
    { id: "arrow", key: "A", glyph: "\u{F005C}", name: "Arrow", has: ["ink", "width", "head", "clear", "shadow"], is: { width: 5 } },
    { id: "line", key: "L", glyph: "\u{F0FDF}", name: "Line", has: ["ink", "width", "clear", "shadow"], is: { width: 5 } },
    { id: "box", key: "R", glyph: "\u{F0E5F}", name: "Rectangle", has: ["ink", "width", "fill", "clear", "shadow"], is: { width: 4 } },
    { id: "ellipse", key: "E", glyph: "\u{F0EA1}", name: "Ellipse", has: ["ink", "width", "fill", "clear", "shadow"], is: { width: 4 } },
    { id: "pen", key: "P", glyph: "\u{F0F49}", name: "Pen", has: ["ink", "width", "clear", "shadow"], is: { width: 4 } },
    { id: "marker", key: "H", glyph: "\u{F0652}", name: "Marker", help: "Colours words and leaves them readable. Shift: straight", has: ["ink", "width", "clear"], is: { width: 6, ink: "amber", clear: 0.9 } },
    { id: "text", key: "T", glyph: "\u{F0284}", name: "Words", help: "Click where they begin", has: ["ink", "size", "fill", "clear", "shadow", "mono"], is: { size: 24 } },
    { id: "number", key: "N", glyph: "\u{F0CA0}", name: "Steps", help: "They count themselves", has: ["ink", "size", "clear", "shadow"], is: { size: 20 } },
    { id: "blur", key: "B", glyph: "\u{F00B5}", name: "Blur", help: "Looks soft. Blur can sometimes be undone: for secrets take Cover", has: ["force"], is: { force: 0.5 } },
    { id: "mosaic", key: "M", glyph: "\u{F013A}", name: "Mosaic", help: "Large pixels. A mosaic can sometimes be undone: for secrets take Cover", has: ["force"], is: { force: 0.4 } },
    { id: "cover", key: "X", glyph: "\u{F0764}", name: "Cover", help: "One flat colour. This cannot be undone in the file, unlike blur and mosaic", has: ["ink"], is: { ink: "ink" } },
    { id: "spot", key: "S", glyph: "\u{F04C9}", name: "Spotlight", help: "Everything else gets darker", has: ["force"], is: { force: 0.45 } },
    { id: "lens", key: "G", glyph: "\u{F06ED}", name: "Magnifier", help: "Drag from a place to where it is shown larger", has: ["ink", "force", "size", "width", "clear", "shadow"], is: { force: 0.3, size: 80, width: 4 } },
    { id: "stamp", key: "I", glyph: "\u{F136B}", name: "Stamp", has: ["words", "ink", "size", "clear", "shadow"], is: { size: 56, words: "\u{F012C}" } },
];
const stamps = ["\u{F012C}", "\u{F0156}", "\u{F0026}", "\u{F02D7}", "\u{F04CE}", "\u{F02D1}", "\u{F0513}", "\u{F0238}", "\u{F03E9}", "\u{F01F2}", "\u{F034E}", "\u{F023B}"];
const heads = [["end", "\u{F0054}", "Arrow"], ["both", "\u{F0E73}", "At both ends"], ["open", "\u{F0142}", "Open"], ["dot", "\u{F0765}", "From a dot"]];

function of(id) { return all.find(t => t.id === id) ?? all[0] }
function byKey(key) { return all.find(t => t.key === key) }
/// Of something dragged from corner to corner.
function boxed(id) { return ["box", "ellipse", "blur", "mosaic", "cover", "spot"].includes(id) }
function placed(id) { return ["text", "number", "stamp"].includes(id) }
function drawn(id) { return id === "pen" || id === "marker" }
function turns(id) { return boxed(id) || id === "text" || id === "stamp" }

function rotated(p, c, deg) {
    const r = deg * Math.PI / 180, s = Math.sin(r), k = Math.cos(r), x = p.x - c.x, y = p.y - c.y;
    return { x: c.x + x * k - y * s, y: c.y + x * s + y * k };
}
