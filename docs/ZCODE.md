# ZCode usage and reset cards

Open **AI → ZCode** or click the ZCode logo on the bar. The local GLM catalog,
new chat defaults, recent chats and activity work while ZCode is closed.

## Live limits with ZCode closed

Select **Connect API** on **Overview** or **Health → Coding Plan API**. Enter an
individual Coding Plan key for the same account you use with ZCode. Mirai
verifies it with the selected provider before saving it in the desktop keyring.
The dialog requires `zenity`, `secret-tool` and a running Secret Service.
**Change key** verifies a replacement first. **Remove… → Remove key** deletes
the existing FurArchy keyring entry. Only an empty opt-in flag lives under
`~/.config/furarchy/`. Removing the entry leaves the provider key active.

Alternatively, set `ZAI_API_KEY` or `ZHIPUAI_API_KEY` in the shell process's
environment before launch. An environment key takes precedence over the keyring
for that region. Team and Start plans use the desktop reader.

The [Z.AI usage plugin](https://github.com/zai-org/zai-coding-plugins/blob/main/plugins/glm-plan-usage/skills/usage-query-skill/scripts/query-usage.mjs)
uses the same read-only request. Mirai sends `GET /api/monitor/usage/quota/limit`
to `api.z.ai` for Z.AI or `open.bigmodel.cn` for BigModel over HTTPS. It checks
the response body for authentication failures even when HTTP reports success.
It never follows redirects. Only quota values and times go to the dashboard.

**R** checks both configured sources. **Overview** prefers a usable desktop
reading and shows **API** when the key supplies the limits. **Health** shows
the API reading separately. Compare it there if you have several accounts.
Only reported windows appear. Local activity always comes from this computer.

## Live limits and reset cards through ZCode

1. Quit any existing ZCode instance. In **Overview**, click **Launch ZCode**.
2. Sign in to your Coding Plan inside ZCode. Reopen the sidebar and press **R**.
3. The ring shows the first available model quota, normally the five-hour window.
   Weekly and monthly MCP limits appear separately when available. The bar badge counts unexpired
   reset cards. A missing reading is distinct from a confirmed zero.

The launcher uses the installed Linux AppImage at `~/.local/bin/zcode.AppImage`
or `zcode.AppImage` on PATH. It starts Electron with a private debugging pipe.
The app owns authentication. The adapter reads the selected plan through ZCode's
own renderer services. It projects only model metadata, limit values and card
expiry times. The shell connects through a user-only Unix socket in
`$XDG_RUNTIME_DIR`. No debugging port or login file is needed. Ordinary launches
remain independent. Launch from the card each time you want that connection.

Checks run every five seconds with the dashboard open or every 30 seconds with
a meter. Plan readings are reused for up to two minutes between checks. Refresh
requests a new reading. Failed API checks wait five minutes before automatic
retry. Locking the screen, disabling AI or hiding all usage
views stops the reader. The desktop app can stay open across shell reloads.

## Free resets

**Check in ZCode** and **Review in ZCode** open **Settings → Usage Stats → Coding Plan**.
ZCode checks the current offer when its quota panel is active. If a card is available,
choose **Reset** on the desired quota. Check the pool and expiry before confirming.
ZCode uses the oldest received card in that pool. The action is irreversible.
Return to Mirai and press **R** to check the new allowance.

The [Coding Plan FAQ](https://docs.z.ai/devpack/faq) explains that a weekly
reset also fills the five-hour quota without spending a second card. The
affected cycle restarts when you use the card.

The [official reset-card guide](https://zcode.z.ai/en/docs/usage-stats#quota-reset-cards)
describes three conditions for off-peak five-hour awards. The account must be
inside the current window, usage must exceed the current threshold and the daily
issuance cap must still allow a grant. The window and threshold can change. Seeing
two resets or crossing 50% on one day does not establish a daily entitlement.
Campaigns can also grant weekly cards. Signing in to a Coding Plan is required.
API-key-only connections do not receive cards. Each card expires independently.

Mirai sorts the available cards by expiry so the most urgent ones appear first.
Polling and refresh only read status. The sidebar leaves grant requests, confirmation,
redemption and history to ZCode. It never retries a reset.

## Models and local activity

The live picker uses the enabled GLM models on the active Z.AI or BigModel
connection. Offline it uses the newest installed `zcode-builtin.json` under
`~/.zcode/v2/runtime/provider`, the connection in `setting.json` and personal
provider rules. ZCode can change the catalog or account eligibility while offline.
Refresh after changing plans. The latest live list takes precedence.

**Save** validates the chosen model and reasoning level and replaces just
`config.defaultModelSelection` in the version 1 `~/.zcode/v2/provider_config.json`.
A new chat can use the saved default. Existing tasks keep their own selections.
Health can open a recent chat when its task is visible in the connected ZCode
window. Expand its project first if necessary.

The sidebar reads GLM accounting rows from `~/.zcode/cli/db/db.sqlite` in read-only
mode. Token totals include cached inputs and subagents. A turn can have many
requests. Project and daily charts count each turn once. Activity covers the
last 30 local calendar days. Health also lists older unarchived chats. The
reader skips prompt-derived titles and does not read transcripts.

## Compatibility notes for maintainers

The desktop integration was checked against ZCode 4.2.1 for Linux. These renderer
services and file formats are internal and can change. The
[quota field reference](https://github.com/zai-org/ZCode/blob/main/docs/coding-plan-quota-remaining-api.md)
defines the window identifiers and reports percentages used. Mirai converts
these to remaining fractions and drops expired windows.

| Evidence | Observation |
| --- | --- |
| REA packaged app analysis `ev_ee8f84fed6a77cfd6c1ffe9c2ec8b1b59456c98bb44be3fbe95c660b8f8aa693` | The installed app has separate Electron host and renderer bundles. Inspection of the settings navigation found a usage section with a Coding Plan tab. |
| REA focused analysis `ev_cfb9d790e14f9acf10f4e4c94ee018c104c5c1dfa6b13e930321b20d26822bc0` | Formatted host and renderer excerpts show separate status, opportunity and use operations. Status supplies five-hour and weekly expiry lists. The opportunity coordinator respects a server retry time. The default selector validates each model's reasoning levels. |
| Network-isolated AppImage test | An unsigned profile opened Usage Stats through the settings intent. Live plan results and reset eligibility need a signed-in account. |
| Offline fixture tests | Mock services exercise model changes, card expiry, plan changes and navigation. No card is claimed or spent. |
| `python3 -I tests/zcode-api.py` | Simulated HTTPS and keyring responses exercise window selection, source priority, rejection, rate limiting and key removal. |

The local app exposes no fixed server threshold or guaranteed daily count. Testing
a real reset would consume a card and was excluded from verification.
