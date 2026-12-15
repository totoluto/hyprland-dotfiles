-- Yozora Phase 1 baseline. Review overlapping settings and autostarts before including it.
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("GTK_THEME", "Tokyonight-Moon")

hl.on("hyprland.start", function()
    hl.exec_cmd("quickshell --no-duplicate")
    -- Import first: both packaged services require WAYLAND_DISPLAY in the user manager.
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE && " ..
        "systemctl --user start hyprpaper.service hyprpolkitagent.service")
end)

hl.config({
    general = {
        gaps_in = 8,
        gaps_out = 10,
        border_size = 2,
        col = {
            active_border = { colors = { "rgba(7aa2f7ee)", "rgba(836eccee)" }, angle = 45 },
            inactive_border = "rgba(545c7eaa)",
        },
        resize_on_border = false,
        allow_tearing = false,
        layout = "dwindle",
    },
    decoration = {
        rounding = 10,
        rounding_power = 2,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        shadow = { enabled = true, range = 4, render_power = 3, color = "rgba(1a1a1aee)" },
        blur = { enabled = true, size = 3, passes = 1, vibrancy = 0.1696 },
    },
    animations = { enabled = true },
    dwindle = { preserve_split = true },
    master = { new_status = "master" },
    misc = { force_default_wallpaper = -1, disable_hyprland_logo = false },
    input = {
        kb_layout = "ch",
        kb_variant = "de_nodeadkeys",
        follow_mouse = 1,
        sensitivity = 0,
        touchpad = { natural_scroll = false },
    },
})

hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.curve("easeInOutCubic", { type = "bezier", points = { { 0.65, 0.05 }, { 0.36, 1 } } })
hl.curve("linear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 }, { 0.75, 1 } } })
hl.curve("quick", { type = "bezier", points = { { 0.15, 0 }, { 0.1, 1 } } })

hl.animation({ leaf = "global", enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "border", enabled = true, speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows", enabled = true, speed = 4.79, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 4.1, bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.49, bezier = "linear", style = "popin 87%" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 1.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade", enabled = true, speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers", enabled = true, speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 4, bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1.5, bezier = "linear", style = "fade" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.39, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesIn", enabled = true, speed = 1.21, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesOut", enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "zoomFactor", enabled = true, speed = 7, bezier = "quick" })

hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

local bind, dsp = hl.bind, hl.dsp
local shortcut = require("yozora.shortcuts")
shortcut("Terminal", "SUPER + Return", dsp.exec_cmd("kitty"))
bind("SUPER + SHIFT + Q", dsp.window.close())
shortcut("Files", "SUPER + E", dsp.exec_cmd("nautilus"))
shortcut("Float window", "SUPER + V", dsp.window.float({ action = "toggle" }))
shortcut("Launcher", "SUPER + D", dsp.exec_cmd("qs ipc call hub toggle"))
shortcut("Displays", "SUPER + P", dsp.exec_cmd("qs ipc call hub displays"))
shortcut("Settings", "SUPER + I", dsp.exec_cmd("qs ipc call hub settings"))
bind("SUPER + SHIFT + X", dsp.exec_cmd("if command -v hyprshutdown >/dev/null 2>&1; then hyprshutdown; " ..
    "else hyprctl dispatch 'hl.dsp.exit()'; fi"))
shortcut("Pick color", "SUPER + C", dsp.exec_cmd("hyprpicker -a --format=hex"))
shortcut("Screenshot", "SUPER + S", dsp.exec_cmd("flameshot gui"))
shortcut("Fullscreen", "SUPER + F", dsp.window.fullscreen({ action = "toggle", mode = "fullscreen" }))
bind("SUPER + L", dsp.exec_cmd([[python3 -B "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/services/wallpaper.py" lock || exec hyprlock]]))
bind("SUPER + SHIFT + R", dsp.exec_cmd("hyprctl reload"))

for _, direction in ipairs({ "left", "right", "up", "down" }) do
    bind("SUPER + " .. direction, dsp.focus({ direction = direction }))
end

for workspace = 1, 10 do
    local key = workspace % 10
    bind("SUPER + " .. key, dsp.focus({ workspace = workspace }))
    bind("SUPER + SHIFT + " .. key, dsp.window.move({ workspace = workspace, follow = true }))
end

bind("SUPER + mouse_down", dsp.focus({ workspace = "e+1" }))
bind("SUPER + mouse_up", dsp.focus({ workspace = "e-1" }))
bind("SUPER + mouse:272", dsp.window.drag(), { mouse = true })
bind("SUPER + mouse:273", dsp.window.resize(), { mouse = true })

local repeatLocked = { locked = true, repeating = true }
local locked = { locked = true }
bind("XF86AudioRaiseVolume", dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), repeatLocked)
bind("XF86AudioLowerVolume", dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), repeatLocked)
bind("XF86AudioMute", dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), repeatLocked)
bind("XF86AudioMicMute", dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), repeatLocked)
bind("XF86MonBrightnessUp", dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+"), repeatLocked)
bind("XF86MonBrightnessDown", dsp.exec_cmd("brightnessctl -e4 -n2 set 5%-"), repeatLocked)
bind("XF86AudioNext", dsp.exec_cmd("playerctl next"), locked)
bind("XF86AudioPause", dsp.exec_cmd("playerctl play-pause"), locked)
bind("XF86AudioPlay", dsp.exec_cmd("playerctl play-pause"), locked)
bind("XF86AudioPrev", dsp.exec_cmd("playerctl previous"), locked)

hl.window_rule({
    name = "suppress-maximize-events",
    match = { class = ".*" },
    suppress_event = "maximize",
})

hl.window_rule({
    name = "fix-xwayland-drags",
    match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
    no_focus = true,
})

hl.window_rule({
    name = "move-hyprland-run",
    match = { class = "hyprland-run" },
    move = "20 monitor_h-120",
    float = true,
})

hl.window_rule({
    name = "flameshot-multi-display-fix",
    match = { class = "flameshot" },
    animation = "fade",
    rounding = 0,
    border_size = 0,
    fullscreen_state = "0 0",
    float = true,
    pin = true,
    move = "0 0",
})