// The installed program is never started. A temporary renderer module exposes
// the small subset of ZCode services used by the sidebar.
import assert from "node:assert/strict"
import {mkdtemp, readFile, mkdir, writeFile, rm} from "node:fs/promises"
import {tmpdir} from "node:os"
import {join} from "node:path"
import {pathToFileURL} from "node:url"

const tmp = await mkdtemp(join(tmpdir(), "zcode-renderer-"))
try {
    const app = join(tmp, "resources/app.asar/out/renderer")
    const assets = join(app, "assets")
    await mkdir(assets, {recursive: true})
    const entry = join(assets, "subagentsStore-local.mjs")
    await writeFile(entry, `
        export function store() {}
        store.getState = () => ({baseServices: globalThis.services})
    `)
    const providerId = "account:zai-individual-coding-plan"
    const calls = []
    const access = {accountType: "zai", type: "zhipu-account", mode: "individual-coding-plan", entitled: true}
    const provider = {
        providerId, config: {access, privateSetting: "must stay local"},
        models: ["GLM-5.4", "GLM-disabled", "unrelated"].map(modelId => ({
            modelId, config: {enabled: modelId !== "GLM-disabled", properties: {contextWindow: 500000},
                optionSpecs: {reasoningLevel: {values: ["low", "max"]}}},
        })),
    }
    const usageStatsService = {
        async getEntitlementSnapshot(scope) {
            assert.equal(scope.preferredProviderId, providerId)
            assert.equal(scope.allowEnvApiKey, false)
            assert.deepEqual(scope.accountAccess, access)
            calls.push("limits")
            return {quota: {level: "Pro", limits: [{type:"TOKENS_LIMIT", unit:3, number:5, percentage:70,
                nextResetTime:123000, privateSetting: "must stay local"}]}}
        },
        async getCodingPlanResetStatus(scope) {
            assert.deepEqual(scope.accountAccess, access)
            calls.push("status")
            return {availableFiveHourResets: [{expireAt:456000}, {expireAt:789000}],
                availableWeekResets: [], latestFiveHourResetHistory: {usedAt: 111111}}
        },
        async requestCodingPlanResetOpportunity() {calls.push("grant")},
        async useCodingPlanReset() {calls.push("spent")},
    }
    globalThis.services = {
        settingService: {get: async () => ({providerFamilyDomain:"zai",
            providerFamilyConnectionSelections:{zai:{kind:"individual-coding-plan"}}})},
        modelSelectionService: {getView: async () => ({providers:[provider]})},
        usageStatsService,
    }
    globalThis.location = pathToFileURL(join(app, "index.html"))
    globalThis.CSS = {escape: s => s}
    globalThis.document = {querySelector: selector => {
        if (selector.startsWith("link")) return pathToFileURL(entry)
        if (selector.includes("task-settings-button")) return {click: () => calls.push("settings")}
        return null
    }}
    const intents = new Map()
    globalThis.sessionStorage = {setItem: (key, value) => intents.set(key, value)}
    globalThis.window = {dispatchEvent(event) {
        if (event.type === "zcode:settings-section-intent") calls.push(event.detail.usageTab)
    }}
    const file = process.env.SHELL_DIR ? join(process.env.SHELL_DIR, "scripts/zcode/desktop.js")
        : new URL("../shell/scripts/zcode/desktop.js", import.meta.url)
    const run = Function("return (" + await readFile(file, "utf8") + ")")()
    const data = await run("read")
    assert.equal(data.limits[0].percentage, 70)
    assert.deepEqual(data.cards, {fiveHour:[456000, 789000], weekly:[]})
    assert.deepEqual(data.models, [{id:"GLM-5.4", efforts:["low", "max"], context:500000}])
    assert(!JSON.stringify(data).includes("must stay local"))
    assert.deepEqual((await run("models")).models, data.models)
    assert.equal(await run("use"), null)
    assert.equal(await run("review").then(reply => reply.opened), true)
    assert.equal(intents.get("zcode-settings-section-intent"), "usage")
    assert.equal(intents.get("zcode-settings-usage-tab-intent"), "codingPlan")
    access.entitled = false
    assert.equal((await run("read")).cards, undefined)
    globalThis.location = new URL("https://example.com/")
    assert.equal(await run("review"), null)
    assert.deepEqual(calls, ["limits", "status", "codingPlan", "settings"])
    console.log("PASS Desktop reads projected fields and hands off review without granting or spending cards")
} finally {
    await rm(tmp, {recursive:true})
}
