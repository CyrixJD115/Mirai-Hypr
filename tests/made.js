// The parser of parts people build, against the cases that Den is held to as well.
// node tests/made.js
const fs = require("fs"), path = require("path");
const root = path.join(__dirname, "..");
const code = fs.readFileSync(path.join(root, "shell/panel/Made.js"), "utf8").replace(/^\.pragma.*$/m, "");
const M = new Function(code + "\nreturn { words, test, names, trouble, answer, pick, numberOf, commands, split }")();
const catalog = JSON.parse(fs.readFileSync(path.join(root, "shell/panel/catalog.json"), "utf8"));
const out = M.answer("first line\n17.5\n");
const now = { cpu: [42, "42%"], memory: [90, "90%"], down: [2500000, "2.5 MB/s"], song: [NaN, "Blue {x}"], app: [NaN, "kitty"], playing: [NaN, "yes"], muted: [NaN, "no"], time: [NaN, ""], "own.city": [NaN, "Oslo"] };
const src = {
    known: n => n.startsWith("out") ? M.pick(out, n) !== undefined : Object.hasOwn(now, n),
    number: n => n.startsWith("out") ? M.numberOf(M.pick(out, n)) : now[n][0],
    text: (n, f) => n === "time" ? `T[${f}]` : n.startsWith("out") ? M.pick(out, n) : /^\d$/.test(f) ? now[n][0].toFixed(+f) : now[n][1],
};
const there = n => n === "out" || n.startsWith("out.") || n === "own.city" || catalog.sources.some(s => s.name === n);
let bad = 0;
const check = (what, got, want) => { if (JSON.stringify(got) !== JSON.stringify(want)) { bad++; console.log(`BAD ${what}: ${JSON.stringify(got)}, not ${JSON.stringify(want)}`) } };
const cases = JSON.parse(fs.readFileSync(path.join(__dirname, "made.json"), "utf8"));
for (const c of cases) {
    const why = M.trouble(c.key, c.text, there);
    check(`${c.key} "${c.text}" (${why})`, why !== "", c.bad === true);
    if (c.bad || !("is" in c)) continue;
    check(`${c.key} "${c.text}"`, ["if", "alarm"].includes(c.key) ? M.test(c.text, src) : c.key === "value" ? src.number(c.text.trim()) : M.words(c.text, src), c.is);
}
for (const c of cases.filter(c => c.bad)) { M.words(c.text, src); if (["if", "alarm"].includes(c.key)) check(`"${c.text}" holds`, M.test(c.text, src), false) } // never throws
const j = M.answer('{"a": {"b": [1, {"c": "x"}]}, "n": null, "t": true}');
check("a key of JSON", ["out.a.b.0", "out.a.b.1.c", "out.t", "out.n", "out.a", "out.a.b.length", "out.hasOwnProperty", "out.a.b.7"].map(n => M.pick(j, n)), ["1", "x", "true", undefined, undefined, "2", undefined, undefined].map(v => v ?? null).map((v, i) => v === null ? undefined : v));
check("a list", M.pick(M.answer("[5, 6]"), "out.1"), "6");
check("half of it", M.pick(M.answer('{"a": '), "out"), '{"a":');
check("nothing", M.pick(M.answer(""), "out"), undefined);
check("numbers", ["17%", " -3.5 C", "x1", ""].map(M.numberOf).map(String), ["17", "-3.5", "NaN", "NaN"]);
check("commands", M.commands({ reads: " a ", click: "", pieces: [{ kind: "button", run: "b" }, null, { kind: "icon" }] }), ["a", "b"]);
console.log(`${cases.length} cases, BAD: ${bad}`);
process.exit(bad ? 1 : 0);
