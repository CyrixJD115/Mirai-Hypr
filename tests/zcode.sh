# Sourced by tests/zcode.py against a simulated ZCode connection.
mouse="$ROOT/build/mouse/release/mouse"
click() { "$mouse" click "$1" "$2"; sleep .3; }
press quickshell:sidebarLeftToggle
sleep .8
click 201 147
shot overview .7
click 344 743  # Flash
click 228 800  # High
shot pending .3
click 390 839  # Save
shot saved .45
click 337 562  # Only open the native review screen
sleep .5
click 153 18   # Reopen from the ZCode meter
shot bar .8
key r; sleep .3
key 2; shot activity .4
key 3; shot models .4
key 4; shot health .4
click 385 303  # Open this ZCode task in the desktop
sleep .55
ui sidebarLeft zcode
sleep .65
key 1; key e; shot editor .45
click 330 264
jq -e '(.sidebar.zcodeCards.overview.hidden | index("allowance")) != null and .sidebar.codexCards == {} and .sidebar.claudeCards == {}' "$HOME/.config/furarchy/shell/config.json"
ui sidebarLeft close
sleep .5
den set shell:bar.zcodeMeter model
den set shell:bar.zcodeBudget 2
den widget add zcode .5 .5 gamebar
den widget check
den set shell:bar.vertical true
shot vertical .85
