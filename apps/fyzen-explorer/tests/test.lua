hl.monitor({ output = "", mode = "1920x1080@60", position = "0x0", scale = 1 })
hl.config({ general = { gaps_in = 5, gaps_out = 10, border_size = 2, col = { active_border = "rgba(00E0F0ee)" } },
    decoration = { rounding = 10, blur = { enabled = os.getenv("TEST_BLUR") == "1" } }, misc = { disable_hyprland_logo = true } })
hl.window_rule({ name = "no-maximize", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({ name = "furarchy-apps", match = { class = "^(den|lupus-guard)$" }, float = true, center = true })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 4, bezier = "default", style = "popin 87%" })
hl.bind("SUPER + Return", hl.dsp.exec_cmd("kitty"), { description = "Apps: Terminal" })
hl.bind("SUPER + Q", hl.dsp.window.close(), { description = "Windows: Close" })
-- What Den wrote, in the test's own copy.
pcall(dofile, os.getenv("HOME") .. "/.config/hypr/den.lua")
