# Codex, Claude and ZCode usage

Dashboards in the left sidebar and gauges in a panel show what is left of your plans. All of it is read on this
computer. Disabling AI in Den switches all of it off.

## Codex usage

Hover over the Codex logo for limits, reset time and the default model. Click it from
any sidebar tab to open **AI → Codex**. The gauge exits the card editor and
returns to your last usage page. **Chat** keeps your draft when you switch tabs.
The dashboard follows Mirai's theme. Use the settings of its part in **Edit panels** to hide the gauge
or change its display. The optional daily token goal changes the bar reading only.

| Page | Controls |
| --- | --- |
| Overview | Allowance, credits, pace, context and token history. Choose model, reasoning and speed, then **Save** to change new chat defaults. |
| Activity | Change the time range and explore daily, hourly and project totals. |
| Models | Filter usage by model and effort, and inspect recent samples. |
| Health | Check data sources and workspace status, open a transcript, resume a chat or start the CLI. |

Press **1–4** or **← / →** to change page, **R** to refresh and **Ctrl+Tab** to switch
between Usage and Chat. **E** opens the card editor. Reorder, hide or move cards to
another page. Layouts are stored in `sidebar.codexCards` in the shell settings.
**Esc** exits the editor. Add the optional Codex widget from Den or run either command.

    den widget add codex
    den widget add codex .5 .5 gamebar

### Local helper

Mirai reuses the [Codex Usage](https://github.com/CyrixJD115/KDE-Codex-Plasmoid)
Rust helper. An existing installation works directly. **Start helper** starts its
user service if it is stopped. For a fresh install, the following optional command
builds the helper, installs it under `~/.local/libexec`, enables and restarts its
systemd user service. It defaults to the sibling checkout shown here.

    apps/install-codex.sh ../KDE-Plugins/Codex-Usage-Plasmoid

The helper needs Cargo to build, `curl`, and a signed-in Codex CLI for account readings.
It uses Konsole for new and resumed CLI sessions. The shell shares a single snapshot
from `127.0.0.1:47631` across screens and widgets. It checks every five seconds with
Usage open and every 30 seconds with only a meter. Checks pause on lock or when no
view needs the data. Disabling AI in Den also disables the connection.
The helper manages account access and CLI settings. The sidebar requests the chat
keyring only when you select Chat.

## Claude usage

Click the Claude logo in either bar orientation or open **AI → Claude**.
Overview, Activity, Models and Health work like the Codex pages. **Ctrl+Tab**
switches between Chat and the last usage tab. Each dashboard remembers its own
page and filters. **E** edits the Claude layout in `sidebar.claudeCards`.
Use the settings of its part in **Edit panels** for the gauge style, rotating readings and daily goal.

    qs -p shell ipc call sidebarLeft claude
    den widget add claude
    den widget add claude .5 .5 gamebar

**New chat defaults** reads the Claude Code model catalog on this computer.
Choose **Latest** to follow a family alias or a version to pin it. **Save** sets
the user model and its [per-model effort](https://code.claude.com/docs/en/settings-reference#modelsettings)
in `~/.claude/settings.json`. **Auto** clears that model's saved effort. **Extra**
means `xhigh`. On supported models, **Launch Max** starts a single session at
[Max effort](https://code.claude.com/docs/en/model-config#adjust-effort-level)
without changing defaults. Project settings, environment variables and organization
policies can override user defaults.

The built-in Python 3.11+ reader follows `CLAUDE_CONFIG_DIR` and uses Claude Code's
local catalog, cached account readings and project transcripts. It keeps the
activity index in memory, counts each assistant message once and includes cache
reads and writes in token totals. These totals describe local activity. Plan
percentages come from Claude Code. Old readings are marked stale after 15 minutes
and expired windows disappear. If no reading is available, local activity still works.

**R** or the refresh icon asks Claude Code to run its own
[`/usage` command](https://code.claude.com/docs/en/commands) in safe mode.
The **/usage** button opens it in Konsole for interactive checks. Background
polling only reads local files, every five seconds with the dashboard open or
every 30 seconds with a meter. It stops on lock, when AI is disabled or when
no view needs data. **Health** opens new and resumed CLI sessions in Konsole
and shows transcripts with `less`. Tested with Claude Code 2.1.358. Cache formats
can change with CLI updates.

## ZCode usage

Open **AI → ZCode** or click the ZCode logo. Choose a GLM model and reasoning
effort under **New chat defaults**, then **Save**. Local activity and model history
are available while the app is closed.

For live limits while ZCode is closed, select **Connect API** and enter your
individual Coding Plan key in the masked desktop dialog. **Health → Coding Plan API**
shows the last reading and lets you change or remove the key.

For reset cards, quit any open ZCode instance and select **Launch ZCode** on
Overview. Sign in to your Coding Plan in ZCode. The bar badge counts usable
five-hour and weekly reset cards. **Review in ZCode** opens Usage Stats, where
you select a quota and confirm the reset. **R** refreshes the readings. See
[ZCode setup and free reset rules](ZCODE.md) for details.

Use the settings of its part in **Edit panels** for the gauge and daily token goal. **E** edits
the independent layout in `sidebar.zcodeCards`.

    qs -p shell ipc call sidebarLeft zcode
    den widget add zcode
    den widget add zcode .5 .5 gamebar
