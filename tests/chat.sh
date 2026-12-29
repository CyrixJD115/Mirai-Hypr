# Sourced by tests/chat.py inside tests/shell.sh.
fail=0
ask() { qs -p "$SH" ipc call -- ai "$@"; }
calm() { for _ in $(seq 100); do sleep .1; ask last | jq -e '.busy == false' >/dev/null && return; done; echo "BAD  still busy: $(ask last)"; fail=1; }
is() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "BAD  $1: '$2' is not '$3'"; fail=1; fi; }
words() { ask last | jq -r .words; }
ui sidebarLeft chat; sleep 1.5
ask model stand-in
before=$(den get hypr:decoration:rounding)
ask ask "make the corners round"; sleep .6; calm; sleep .5; calm; sleep .5; calm
is "the model comes to an end" "$(words)" "All done."
is "Den changed the setting" "$(den get hypr:decoration:rounding)" 7
is "and knows who did it" "$(den history --json | jq -r '.[-1].name' | cut -d: -f1)" "Sidebar chat"
shot chat-tools .5
den undo; is "it can be undone" "$(den get hypr:decoration:rounding)" "$before"
ask ask "run a command"; sleep .6; calm; sleep .5
is "a command waits for the user" "$([ -e "$OUT/ran" ] && echo ran || echo waits)" waits
shot chat-command .5
wtype /clear -k Return; sleep .5
ask model claude
ask ask "hello"; sleep .5; calm
is "the agent answers" "$(words | tail -1)" "Hello from **Claude**."
shot chat-agent .5
ask ask "and again"; sleep .5; calm
ask ask "hang"; sleep 1
is "it is busy" "$(ask last | jq .busy)" true
ask ask "impatient"; is "one at a time" "$(ask last | jq -r .role)" interface
ask stop; sleep .5; is "it stops" "$(ask last | jq .busy)" false
is "and leaves nothing behind" "$(pgrep -fc "$OUT/bin/claude")" 0
jq '.ai.tool = "none"' "$HOME/.config/furarchy/shell/config.json" > "$OUT/c.json" && cat "$OUT/c.json" > "$HOME/.config/furarchy/shell/config.json"; sleep 1
shot chat-long .3
ask model stand-in; ask ask "just talk"; sleep .6; calm
is "plain talk" "$(words)" "All done."
ask model claude; ask ask "your turn"; sleep .5; calm
ask model stand-in; ask ask "thanks"; sleep .6; calm

# The other two forms, whose stand-ins are as strict as the real ones.
jq '.ai.tool = "functions"' "$HOME/.config/furarchy/shell/config.json" > "$OUT/c.json" && cat "$OUT/c.json" > "$HOME/.config/furarchy/shell/config.json"; sleep 1
wtype /clear -k Return; sleep .5
ask model gemini; ask ask "make the corners round"; sleep .6; calm; sleep .5; calm
is "Gemini calls two at once and goes on" "$(words)" "All done."
ask model mistral; ask ask "and the corners again"; sleep .6; calm; sleep .5; calm
is "Mistral takes over its chat" "$(words)" "All done."
shot chat-forms .5
chats=$(find "$HOME" -path '*chats/lastSession.json' -printf '%h\n' -quit); cp "$OUT/refused.json" "$chats/refused.json"
wtype "/load refused" -k Return; sleep 1
ask ask "then something else"; sleep .6; calm
is "Mistral goes on after a refused command" "$(words)" "All done."
ask ask "too much"; sleep .6; calm
is "Mistral's errors are shown" "$(words | grep -o 'Out of credit')" "Out of credit"
[ $fail = 0 ]
