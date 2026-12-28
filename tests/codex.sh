# Sourced in the invisible desktop by tests/codex.py with a private helper.
mouse="$ROOT/build/mouse/release/mouse"
ctrl() { hyprctl eval "hl.dispatch(hl.dsp.send_shortcut({ mods = 'CTRL', key = '$1' }))" >>"$OUT/keys.log" 2>&1; }
# A normal first open must select AI and load Usage without a tab click.
press quickshell:sidebarLeftToggle
shot offline 1.5
key r
shot overview 1.5
"$mouse" click 218 562  # Astra 6.2
"$mouse" click 185 626  # Medium
"$mouse" click 320 698  # Fast
shot pending .4
"$mouse" click 390 736  # Save
shot saved .6
key 2; shot activity .4
key 3; shot models .4
key 4; shot health .4
"$mouse" click 324 304  # Read
"$mouse" click 386 304  # Resume
"$mouse" click 332 268  # New CLI
"$mouse" click 335 84  # Anime
shot anime .5
ui sidebarLeft close
sleep .9
"$mouse" click 78 18  # Open Usage from the bar gauge
shot reopened 1.5
key e; shot layout .6
key Escape; sleep .5
key e; sleep .4
"$mouse" click 220 84  # Translator
shot translator .5
"$mouse" click 78 18  # The gauge must leave the editor and return to Health
shot returned .6
"$mouse" click 324 304  # Read again

"$mouse" click 335 84
sleep .5
"$mouse" click 108 84  # AI, then Chat without waiting for a slide
"$mouse" click 264 147
sleep 1
key d
"$mouse" click 264 147  # Repeated click should keep typing in the draft
key r
"$mouse" click 108 84  # Same for the selected main tab
key a; key f
shot chat .5
ctrl Tab; sleep .4
"$mouse" click 76 147  # Reselecting Usage must leave its shortcuts working
key r; shot toggled .6
ctrl Tab; sleep .4
key t
ui sidebarLeft usage
sleep .4
"$mouse" click 264 147
shot draft .5
ctrl a; ctrl c; sleep .2
timeout 3 wl-paste --no-newline >"$OUT/draft.txt"
