// Runs only in our own ZCode window. Read the desktop's selected connection
// and project just the fields the meter needs before crossing the pipe.
async action => {
    if (location.protocol !== "file:" || !location.pathname.endsWith("/resources/app.asar/out/renderer/index.html"))
        return null
    const element = id => document.querySelector('[data-testid="' + CSS.escape(id) + '"]')
    if (action === "review") {
        const settings = element("task-settings-button")
        if ((!settings || settings.disabled) && !element("settings-page")) return null
        const section = "usage", usageTab = "codingPlan"
        sessionStorage.setItem("zcode-settings-section-intent", section)
        sessionStorage.setItem("zcode-settings-usage-tab-intent", usageTab)
        window.dispatchEvent(new CustomEvent("zcode:settings-section-intent", {detail: {section, usageTab}}))
        settings?.click()
        // The desktop owns grant eligibility, confirmation and redemption.
        return {opened: true}
    }
    if (action.startsWith("sess_")) {
        const task = element("task-item-" + action)
        if (!task || task.hasAttribute("data-archive-confirming-task-id")) return null
        task.click()
        return {opened: true}
    }
    if (action !== "read" && action !== "models") return null

    const entry = document.querySelector('link[rel="modulepreload"][href*="subagentsStore-"]')
    if (!entry || !entry.href.startsWith(new URL("./assets/subagentsStore-", location.href).href)) return null
    const stores = Object.values(await import(entry.href))
    const services = stores.filter(x => typeof x === "function" && typeof x.getState === "function")
        .map(s => s.getState()?.baseServices).find(s => s?.usageStatsService)
    if (!services) return null
    const prefs = await services.settingService.get()
    const family = prefs.providerFamilyDomain
    const selection = prefs.providerFamilyConnectionSelections?.[family]
    if (!["zai", "bigmodel"].includes(family) || !selection) return {}
    const provider = "account:" + family + "-" + selection.kind
    const view = await services.modelSelectionService.getView()
    const plan = view.providers.find(p => p.providerId === provider)
    if (!plan) return {}
    const result = {
        provider,
        models: plan.models.filter(m => m.config.enabled !== false && /^glm[-.]/i.test(m.modelId))
            .map(({modelId, config}) => ({id: modelId, efforts: config.optionSpecs.reasoningLevel.values,
                                           context: config.properties.contextWindow})),
    }
    if (action === "models") return result
    let accountAccess = plan.config.access
    if (accountAccess.type !== "zhipu-account" || !accountAccess.entitled ||
        !["individual-coding-plan", "team-coding-plan"].includes(selection.kind)) return result
    if (selection.kind === "team-coding-plan") {
        const {productId, organizationId, projectId} = selection
        accountAccess = {type: "zhipu-account", family, planKind: selection.kind, productId, organizationId, projectId}
    }
    const scope = {preferredProviderId: provider, accountAccess}
    const api = services.usageStatsService
    const [usage, resets] = await Promise.all([
        api.getEntitlementSnapshot({...scope, includeSubscription: true, requirePreferredProvider: true,
                                    allowEnvApiKey: false}).catch(() => null),
        api.getCodingPlanResetStatus(scope).catch(() => null),
    ])
    if (usage?.quota?.limits) {
        result.level = usage.quota.level
        result.limits = usage.quota.limits.map(({type, unit, number, percentage, nextResetTime}) =>
            ({type, unit, number, percentage, nextResetTime}))
    }
    if (resets) {
        result.cards = {
            fiveHour: resets.availableFiveHourResets.map(card => card.expireAt),
            weekly: resets.availableWeekResets.map(card => card.expireAt),
        }
    }
    return result
}
