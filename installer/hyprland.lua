-- Mirai starter for a new Hyprland profile. Edit this file freely.
local home = os.getenv("HOME")
local config = os.getenv("XDG_CONFIG_HOME")
if not config or config == "" then config = home .. "/.config" end
hl.env("PATH", home .. "/.local/bin:" .. os.getenv("PATH"))
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })
hl.config({
    general = { gaps_in = 5, gaps_out = 10, border_size = 2,
        col = { active_border = "rgba(62f5d6ee)", inactive_border = "rgba(3d5173aa)" } },
    decoration = { rounding = 10, blur = { enabled = true } },
    misc = { disable_hyprland_logo = true }
})

-- Once you choose your own shortcuts in Den they take precedence.
pcall(dofile, config .. "/hypr/den.lua")
if not DEN_HAS_BINDS then
    hl.bind("SUPER + Return", hl.dsp.exec_cmd("kitty"))
    hl.bind("SUPER + E", hl.dsp.exec_cmd('fyzen-explorer --no-dbus "$HOME"'))
    hl.bind("SUPER + comma", hl.dsp.exec_cmd("den"))
    hl.bind("SUPER + Space", hl.dsp.global("furarchy:launcher"))
    hl.bind("SUPER + W", hl.dsp.global("furarchy:themes"))
    hl.bind("SUPER + SHIFT + A", hl.dsp.exec_cmd("lupus-guard"))
    hl.bind("Print", hl.dsp.exec_cmd("pawprint"))
    hl.bind("SUPER + SHIFT + R", hl.dsp.exec_cmd("pawprint record toggle"))
    hl.bind("SUPER + Escape", hl.dsp.global("quickshell:sessionToggle"))
    hl.bind("SUPER + Q", hl.dsp.window.close())
    hl.bind("SUPER + SHIFT + M", hl.dsp.exit())
    hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
    hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })
    for i = 1, 10 do
        hl.bind("SUPER + " .. i % 10, hl.dsp.focus({ workspace = i }))
        hl.bind("SUPER + SHIFT + " .. i % 10, hl.dsp.window.move({ workspace = i }))
    end
end
