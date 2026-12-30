# Sourced by tests/claude.py inside tests/shell.sh with an isolated Claude profile.
mouse="$ROOT/build/mouse/release/mouse"
click() { "$mouse" click "$1" "$2"; sleep .25; }
press quickshell:sidebarLeftToggle
sleep .8
click 137 147
shot overview .55
key r; sleep .6  # Only an explicit refresh should start the local CLI
click 172 516  # Sonnet
click 377 647  # Extra
shot pending .35
jq -e '.model == "opus"' "$CLAUDE_CONFIG_DIR/settings.json"
click 385 731  # Save
shot saved .5
click 365 688  # Launch Max without persisting it
click 330 1048 # Ask Claude Code for /usage
key 2; shot activity .4
key 3; shot models .4
key 4; shot health .4
click 322 302
click 380 302
click 320 265
ui sidebarLeft close
sleep .55
click $(part claude)
shot bar .8
ui sidebarLeft usage
sleep .4
ui sidebarLeft claude
shot returned .5
key e; shot editor .55
click 330 264  # Hide the first Health card on Claude alone
sleep .3
jq -e '(.sidebar.claudeCards.health.hidden | index("sessions")) != null and .sidebar.codexCards == {}' "$HOME/.config/furarchy/shell/config.json"
ui sidebarLeft close
sleep .4
den panel set claude style model
den panel set claude budget 1
den widget add claude .5 .5 gamebar
den widget check
