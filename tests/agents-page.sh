#!/bin/bash
# The Agents page and planned tasks, with stand-ins for the agents: no account and no network.
# usage: tests/agents-page.sh <output dir>
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd); OUT=$(realpath -m "$1")
mkdir -p "$OUT/bin"; cargo build --release --quiet --manifest-path "$ROOT/tests/mouse/Cargo.toml" --target-dir "$ROOT/build/mouse"
cat >"$OUT/bin/claude" <<'S'
#!/usr/bin/python3 -I
import json, sys, time
if sys.argv[1:2] == ["mcp"]: sys.exit(1)
task = sys.stdin.read()
def say(v): print(json.dumps(v), flush=True)
say({"type": "system", "subtype": "init", "session_id": "s1"})
for t in ("look_at_desktop", "find_settings"): say({"type": "assistant", "session_id": "s1", "message": {"content": [{"type": "tool_use", "name": "mcp__den__" + t}]}})
if "long" in task: time.sleep(120)
say({"type": "result", "subtype": "success", "is_error": False, "result": "Did it: " + task.splitlines()[0], "session_id": "s1"})
S
chmod +x "$OUT/bin/claude"
cat >"$OUT/run.sh" <<'S'
set -e; trap 'echo "Failed at line $LINENO: $BASH_COMMAND"' ERR
export PATH="$OUT/bin:$PATH"; mouse="$ROOT/build/mouse/release/mouse"; state="$HOME/.local/state/furarchy"
rm -f "$state"/agent-runs.jsonl "$state"/agents.jsonl "$state"/plans.json; echo '[]' >"$HOME/.config/furarchy/reactions.json"
board() { den agent board | jq -r "$1"; }
until_() { for _ in $(seq "${2:-50}"); do [ "$(board "$1")" = true ] && return; sleep .2; done; echo "never: $1"; board .; return 1; }
qs -p "$SH" kill; sleep 1; qs -p "$SH" --no-color >"$OUT/shell2.log" 2>&1 & sleep 6 # with the stand-ins on its path
"$mouse" hover 1200 600 200 & sleep .5

echo "a task from the page"
ui sidebarLeft agents; sleep 1.5; wtype "a long look around"; sleep .3; wtype -k Return
until_ '.working | length == 1'; until_ '.working[0].steps == 2'; [ "$(board '.working[0].with + .working[0].trust')" = claudesafe ]
echo "a question"
(printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"codex"}}}' '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"change_settings","arguments":{"changes":[{"id":"desktop:motionFps","value":50}]}}}' '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"delete_theme","arguments":{"name":"nothing"}}}'; sleep 14) | den mcp >"$OUT/mcp.out" 2>&1 &
until_ '.asks | length == 1'; den agent plan "mon-fri 9:00" --trust ask "Tell me what is new" >/dev/null; shot working 1.5
den agent answer "$(board '.asks[0].id')" no; until_ '.asks | length == 0'
den agent stop "$(board '.working[0].id')"; until_ '.working | length == 0'; [ "$(board '.runs[0].words')" = "you stopped it" ]

echo "a plan comes by itself"
den watch >"$OUT/watch.log" 2>&1 & sleep 2
den agent plan "$(date -d '+1 minute' +%H:%M)" "Say hello" >/dev/null; until_ '.runs[0].words == "Did it: Say hello"' 420; [ "$(board '.runs[0].by')" = "Say hello" ]
sleep 3; [ "$(board '[.runs[] | select(.by == "Say hello")] | length')" = 1 ]; shot planned 1

echo "still and flat"
den set desktop:hologram false; shot flat 1.5; den set desktop:hologram true; den set desktop:motion false; sleep .5; ui sidebarLeft close; sleep .4; ui sidebarLeft agents; shot still .4
ui sidebarLeft chat; shot chat 1.5; ui sidebarLeft usage; shot usage 1; ui sidebarLeft close; sleep 1
echo "nothing is asked of Den while nobody looks"; ! pgrep -f 'den agent board follow'
echo "Agents page checks passed"
S
PART=run RUN="source $OUT/run.sh" "$ROOT/tests/shell.sh" "$OUT" 2>&1 | tee "$OUT/run.log"
grep -q "Agents page checks passed" "$OUT/run.log"
! grep -E 'TypeError|ReferenceError|is not a type|Unable to assign|Failed to load|Binding loop' "$OUT/shell.log" "$OUT/shell2.log"
