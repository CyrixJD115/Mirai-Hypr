.pragma library
// The little language of parts people build themselves: `CPU {cpu}` and
// `cpu > 80 and not muted`. It only looks names up; nothing in a text is ever run.
// `src` answers for a name: known(name), text(name, format), number(name).
// Den checks the same (den-core, settings/panels/made.rs), and tests/made.json
// holds both to the same cases.

const NAME = /^[a-z][A-Za-z0-9._-]*$/;
const SIGNS = ["<", ">", "<=", ">=", "=", "==", "!="];
const WORDS = ["and", "or", "not"];
const NOTHING = "–";

/// [{ text } or { name, format }]
function split(text) {
    const out = [];
    const say = t => { const last = out[out.length - 1]; if (last && last.text !== undefined) last.text += t; else out.push({ text: t }) };
    let rest = String(text);
    for (;;) {
        const i = rest.search(/[{}]/);
        if (i < 0) { if (rest) say(rest); return out }
        if (i > 0) say(rest.slice(0, i));
        const sign = rest[i], after = rest.slice(i + 1);
        if (after[0] === sign) { say(sign); rest = after.slice(1); continue }
        const end = after.indexOf("}");
        if (sign === "}" || end < 0) throw Error(`a lone ${sign}; write ${sign}${sign} to show one`);
        const inside = after.slice(0, end), colon = inside.indexOf(":");
        const name = colon < 0 ? inside : inside.slice(0, colon);
        if (!NAME.test(name)) throw Error(`{${inside}} is no name`);
        out.push({ name: name, format: colon < 0 ? "" : inside.slice(colon + 1) });
        rest = after.slice(end + 1);
    }
}

/// [[{ not, name, sign, to, quoted }]]: one of the lists has to hold, all of it.
function ask(text) {
    const words = [];
    let rest = String(text).trim();
    while (rest) {
        const c = rest[0];
        let n;
        if (c === '"' || c === "'") { n = rest.indexOf(c, 1) + 1; if (!n) throw Error("a quote is not closed") }
        else if ("<>=!".includes(c)) n = rest[1] === "=" ? 2 : 1;
        else { n = rest.search(/[\s<>=!"']/); if (n < 0) n = rest.length }
        words.push(rest.slice(0, n));
        rest = rest.slice(n).trim();
    }
    const out = [[]];
    let i = 0;
    for (;;) {
        const one = { not: false, name: "", sign: "", to: "", quoted: false };
        if (words[i] === "not") { one.not = true; i++ }
        const name = words[i++];
        if (name === undefined) throw Error("something is missing at the end");
        if (!NAME.test(name) || WORDS.includes(name)) throw Error(`${name} is no name`);
        one.name = name;
        if (SIGNS.includes(words[i])) {
            one.sign = words[i++];
            const to = words[i++];
            if (to === undefined) throw Error("there is nothing to compare with");
            if (SIGNS.includes(to) || to === "!" || WORDS.includes(to)) throw Error(`${to} is nothing to compare with`);
            one.quoted = /^["']/.test(to);
            one.to = one.quoted ? to.slice(1, -1) : to;
        }
        out[out.length - 1].push(one);
        const next = words[i++];
        if (next === undefined) return out;
        if (next === "or") out.push([]);
        else if (next !== "and") throw Error(`${next} does not belong there`);
    }
}

/// The names a text of this option looks up. Throws where it makes no sense.
function names(key, text) {
    const t = String(text ?? "").trim();
    if (!t) return [];
    switch (key) {
    case "words": case "file": case "tip": return split(text).filter(p => p.name !== undefined).map(p => p.name);
    case "value": if (!NAME.test(t)) throw Error(`${t} is no name`); return [t];
    case "if": case "alarm": { const all = []; for (const list of ask(t)) for (const one of list) all.push(one.name); return all }
    }
    return [];
}

/// What is wrong with it, or "". `there` says whether a name is one.
function trouble(key, text, there) {
    try {
        for (const n of names(key, text)) if (!there(n)) return `there is no ${n}`;
        return "";
    } catch (e) { return e.message }
}

function words(text, src) {
    let out = "";
    try { for (const p of split(text)) out += p.name === undefined ? p.text : src.known(p.name) ? src.text(p.name, p.format) : NOTHING } catch (e) { return String(text) }
    return out;
}

const UNITS = { "%": 1, k: 1e3, M: 1e6, G: 1e9 };
function amount(word) {
    const m = /^(-?\d+(?:\.\d+)?)([%kMG]?)$/.exec(word);
    return m ? Number(m[1]) * (UNITS[m[2]] ?? 1) : NaN;
}

function holds(one, src) {
    if (!src.known(one.name)) return false;
    const text = String(src.text(one.name, "")).trim().toLowerCase();
    if (!one.sign) { const n = src.number(one.name); return isNaN(n) ? !["", "no", "false", "off"].includes(text) : n > 0 }
    const to = one.quoted ? NaN : amount(one.to);
    if (isNaN(to)) {
        const same = text === one.to.trim().toLowerCase();
        return one.sign === "!=" ? !same : (one.sign === "=" || one.sign === "==") && same;
    }
    const n = src.number(one.name);
    if (isNaN(n)) return false;
    switch (one.sign) {
    case "<": return n < to;
    case ">": return n > to;
    case "<=": return n <= to;
    case ">=": return n >= to;
    case "!=": return n !== to;
    }
    return n === to;
}
/// Nothing asked holds. What is not known does not, and `not` turns that round.
function test(text, src) {
    if (!String(text ?? "").trim()) return true;
    try { return ask(text).some(list => list.every(one => holds(one, src) !== one.not)) } catch (e) { return false }
}

/// What a command printed: { lines, json }.
function answer(text) {
    const t = String(text).slice(0, 65536).trim();
    let json = null;
    if (t[0] === "{" || t[0] === "[") try { json = JSON.parse(t) } catch (e) {}
    return { lines: t ? t.split("\n", 200).map(l => l.trim().slice(0, 400)) : [], json: json };
}
/// `out`, `out.2` (its second line) or `out.a.0.b` (in JSON). undefined: not there.
function pick(out, name) {
    if (!out) return undefined;
    const path = name.split(".").slice(1);
    if (path.length === 0) return out.lines[0];
    if (path.length === 1 && /^\d+$/.test(path[0]) && !Array.isArray(out.json)) return out.lines[Number(path[0]) - 1];
    let at = out.json;
    for (const key of path) {
        if (at === null || typeof at !== "object" || !Object.prototype.hasOwnProperty.call(at, key)) return undefined;
        at = at[key];
    }
    return at === null || typeof at === "object" ? undefined : String(at).slice(0, 400);
}
/// The number a text begins with: 17 of "17% used".
function numberOf(text) { const m = /^\s*(-?\d+(?:\.\d+)?)/.exec(String(text ?? "")); return m ? Number(m[1]) : NaN }

/// What Den takes as a whole, for the editor. "" or what is wrong.
function commands(set) {
    const out = [];
    for (const k of ["reads", "click", "right", "up", "down"]) if (typeof set[k] === "string" && set[k].trim()) out.push(set[k].trim());
    for (const p of Array.from(set.pieces ?? [])) if (typeof p?.run === "string" && p.run.trim()) out.push(p.run.trim());
    return out;
}
