.pragma library
// Numbers for the graphics card, as a small picture (BMP) in a data: address.
const abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
function base64(b) {
    let out = ""
    for (let i = 0; i < b.length; i += 3) {
        const n = b[i] << 16 | (b[i + 1] || 0) << 8 | (b[i + 2] || 0)
        out += abc[n >> 18] + abc[n >> 12 & 63] + (i + 1 < b.length ? abc[n >> 6 & 63] : "=") + (i + 2 < b.length ? abc[n & 63] : "=")
    }
    return out
}
// rows[y][x] = [r, g, b]; what is missing is black.
function picture(w, h, rows) {
    const line = Math.ceil(w * 3 / 4) * 4, size = 54 + line * h, b = new Uint8Array(size)
    const put = (at, n) => { for (let i = 0; i < 4; ++i) b[at + i] = n >> 8 * i & 255 }
    b[0] = 66; b[1] = 77; put(2, size); put(10, 54); put(14, 40); put(18, w); put(22, h); b[26] = 1; b[28] = 24; put(34, line * h)
    for (let y = 0; y < h; ++y) for (let x = 0; x < Math.min(w, rows[y].length); ++x) {
        const c = rows[y][x], at = 54 + (h - 1 - y) * line + x * 3
        if (c) { b[at] = c[2]; b[at + 1] = c[1]; b[at + 2] = c[0] }
    }
    return "data:image/bmp;base64," + base64(b)
}
function three(n) { n = Math.max(0, Math.min(16777215, Math.round(n))); return [n >> 16, n >> 8 & 255, n & 255] }
function lon(d) { return three((((d + 180) % 360 + 360) % 360) / 360 * 16777215) }
function lat(d) { return three((d + 90) / 180 * 16777215) }
function byte(f) { return Math.max(0, Math.min(255, Math.round(f * 255))) }
// Bytes in a second, as 0 to 1: a letter is little, a film is much.
function level(b) { return b > 1 ? Math.min(1, 0.06 + Math.log(1 + b / 200) / Math.log(10) / 4.6) : 0 }
