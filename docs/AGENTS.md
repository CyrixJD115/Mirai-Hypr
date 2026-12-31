# Agents on the Mirai desktop

Agents see and change the desktop through Den. Every change they make shows at
once, has their name in the history and can be undone. Mirai is an alpha:
commands and tool names may still change.

## Connect an agent

    den agent list                 # what is installed, and what knows the desktop
    den agent connect              # all that are here; or a name: claude, codex, zcode, opencode
    den agent disconnect claude

This adds `den mcp` to the agent's own MCP servers, and links the guide
[skills/mirai](../skills/mirai/SKILL.md) to where it looks for skills, so that it knows
how this desktop works. It has both from its next start. A skill `mirai` of your own is
left alone. Without a name, Hermes is left out, for the reason below.

Local models need no connection: Den gives them the tools for each task.

An agent can also do it by itself. Paste this into one that has a terminal:

    Set yourself up for my Mirai desktop. Run `den agent list`, then `den agent connect`
    with your name from that list. Read the guide it names. Then tell me in a few lines
    what you can do here, and ask me before you change anything.

### Any other agent

One that speaks the Model Context Protocol starts the server `den` by itself. Many
read it from a file such as this:

    { "mcpServers": { "den": { "command": "den", "args": ["mcp"] } } }

Use the full path of `~/.local/bin/den` if it is not found. One that only has a
terminal can use the command `den`; `den help` lists everything. Give it the guide, too.

### What to know about some

ZCode's command line has its own default model, apart from the one in its window.
Until one is chosen, a task for ZCode ends with the command that signs it in.

**opencode** must be version 2. For a task it gets a server of its own instead of its
shared one, which could not tell Den whose task it is. Without full trust it ignores the
settings of the folder it works in, as those could give it a shell.

**Hermes** runs all its chats in one service. Once connected, every one of them has
the desktop, also those from a messenger such as Telegram. Den cannot tell them
apart: all are "Hermes" in **Den → Agents**, and that is where you set what it may
do. For the same reason a task cannot be given to Hermes with the trust `ask`.

## Give an agent a task

    den agent run "Make the corners a little rounder"
    den agent run --with codex --trust ask "Why is the fan loud?"
    den agent run --with ollama --model NAME --minutes 20 "Sort my shortcuts"
    den agent runs                 # tasks and their answers

`--json` tells each step as a line: `start` with the chat's id, `say`, `tool`
and `end`. `--resume ID` goes on with a chat and `--in FOLDER` works there.
Without a folder it works in an empty one of its own. A task ends after 10
minutes unless told otherwise, together with everything it started.

### At a time

    den agent plan 14:30 "Tell me what is left to do today"
    den agent plan "mon-fri 9:00" --with codex --trust ask "What failed last night?"
    den agent plan "every 2h" "…"          den agent plan "2027-01-30 9:00" "…"
    den agent plans | off ID | on ID | now ID | forget ID

Each plan has its own agent, trust and time limit. With nobody there to say yes, a
`safe` or `ask` task gets no for what it has to ask. A task whose time passed while
the computer slept or was off starts late, up to 12 hours; after that the page says
that it was missed. It never starts twice for one time, nor while it still runs.

Plans are reactions to the event `time`, so they are in **Den → Reactions** as well,
and agents can make them with `add_reaction`. Any reaction can give a task. Its step is

    {"do": "agent", "task": "…", "with": "codex", "trust": "safe", "minutes": 5}

No more than two such tasks run at once. A planned one waits for a free place.

### The Agents page

**Left sidebar → AI → Agents** shows all of it in one place, for every agent:

- what waits for your yes, with the same answers as the notification
- who is at work, its latest step, and **Stop**
- a form for a task now or at a time, and the plans
- what agents changed, each with **Undo**, also when it was not the latest change
- the tasks that are done, and each step that agents took

**Den → Agents** has the same beside the rules, connects agents and takes them away again. Whatever
would become free there without a press on **Allow**, such as more trust as a whole, asks first.

`den agent board` prints the same as JSON, and `board follow` a line for each change.
`den agent stop ID` and `den agent answer ID yes|always|no` act on it.

    qs -p shell ipc call sidebarLeft agents

**The sidebar chat** (AI → Chat) has the agents beside the API and local
models. `/model claude` chooses one, `/tool safe|ask|trust` says how far to
trust it, `/stop` ends an answer. API models get the same tools and also
`run_shell_command`, which waits for you to approve each command.

    qs -p shell ipc call sidebarLeft chat
    qs -p shell ipc call ai ask "What is playing?"

## Panels

An agent can build and arrange panels, which is what bars and docks are:

| tool | |
| --- | --- |
| `list_panels` | panels, their parts with ids, and every kind of part with its options |
| `add_panel`, `change_panel` | a new one with its parts; its edge, screens, size, shape and hiding |
| `add_panel_part`, `change_panel_part`, `move_panel_part` | each part has options of its own; widgets, and parts built from pieces, too |
| `remove_from_panels` | a part or a whole panel; the last button of a sidebar stays |

They count as changes and as deleting. An option that holds a command, such as `click`
or `reads` of a button, counts as running one, so `safe` asks you first. That goes for commands
in the pieces of a part you build and in the options of a widget, too, and for allowing a part from
somebody else to run its own.
`open_panel` with `panel_editor` lets you go on with the mouse. In a terminal the same
is `den panel`; see [Panels](PANELS.md).

## How far to trust it

| | Looks, changes settings, moves windows | Reads private things, runs, builds, closes, deletes |
| --- | --- | --- |
| `safe` (usual) | freely | Den asks you in a notification |
| `ask` | looks freely, asks for the rest | Den asks you |
| `trust` | freely | freely |

Private things are pictures, screen text, notifications, the clipboard, file
names and network connections. Text marked as a password is never read. When
nobody answers within 90 seconds the answer is no. What you set to **never** in
**Den → Agents** stays never, also with full trust.

What an agent can do *without* Den depends on its own program:

| | `safe` and `ask` | `trust` |
| --- | --- | --- |
| Claude Code | no shell, no other MCP servers, files only in its folder | everything |
| Codex | read-only sandbox: it can still read your files | everything |
| ZCode | guarded mode, without its shell and file writing | everything |
| opencode | only Den's tools, and reading files in its folder | everything |
| Hermes | only Den's tools (no `ask`) | everything; Den still asks as set for "Hermes" |
| Local model | only Den's tools | only Den's tools, without asking |

This is guidance and a log, not a cage. An agent you started yourself in a
terminal has whatever its own settings allow. `den agents` shows what agents
did, `den history` what changed, and `den undo` takes the last change back.

## For developers

- `den-core/src/runner.rs` starts agents and understands what they say. It has
  no window code, so any interface can use it.
- `den/src/mcp.rs` has the tools for the desktop, `den/src/reach.rs` those for
  the computer, the apps and work on Mirai. A new tool needs its line in
  `tools()`, its weight in `weigh()` and a call in `tests/mcp.py`.
- `den-core/src/board.rs` knows what goes on now and what is planned, `when.rs` reads
  times. Settings may be saved by several programs at once: `settings/merge.rs` joins them.
- Weigh by what it amounts to. A setting that runs a command is `Run`, not
  `Change`. Keep trust itself out of the settings catalog: agents change those.
- What opencode may do is in `opencode_rules()`. Its permissions can be widened by an agent of
  the user's; its policies cannot, so both are set.
- Work on the shell can be tried with the tool `test_shell`, or `tests/shell.sh`.

Tests, none of which needs an account or the network:

    python3 -I tests/agents.py apps/target/release/den   # runner, trust, calling off
    tests/agents-page.sh build/t-agents                  # the Agents page and a planned task
    python3 -I tests/chat.py build/t-chat                # the sidebar chat, jq and wtype
    PART=run RUN="python3 -I tests/mcp.py DEN OUT" tests/shell.sh OUT   # every tool

`tests/mcp.py` trusts itself and has a stand-in for the trash.
