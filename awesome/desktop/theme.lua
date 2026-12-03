local beautiful = require("beautiful")
local config = require("desktop.config")
local state = require("desktop.state")

local palettes = {
    ["tokyo-night"] = {
        name = "Tokyo Night", base = "#151723", panel = "#181b29", surface = "#232738", raised = "#30364c",
        line = "#343a50", fg = "#e2e8fa", muted = "#a4aec9", dim = "#7884a4",
        accent = "#91aaff", cyan = "#86cde1", green = "#9dd4ab", yellow = "#f0c78e", red = "#f18da6",
        sky = "#17172d", horizon = "#56456c", far = "#353356", middle = "#242742", near = "#161b30",
    },
    ["catppuccin-mocha"] = {
        name = "Catppuccin Mocha", base = "#181825", panel = "#1e1e2e", surface = "#252536", raised = "#38384e",
        line = "#44445b", fg = "#cdd6f4", muted = "#a6adc8", dim = "#838ba7",
        accent = "#cba6f7", cyan = "#89dceb", green = "#a6e3a1", yellow = "#f9e2af", red = "#f38ba8",
        sky = "#171629", horizon = "#674667", far = "#413653", middle = "#302744", near = "#1e1d32",
    },
    everforest = {
        name = "Everforest", base = "#232a2e", panel = "#272e33", surface = "#303a3d", raised = "#3b4849",
        line = "#465553", fg = "#d3c6aa", muted = "#a7b4a4", dim = "#85948a",
        accent = "#a7c080", cyan = "#7fbbb3", green = "#a7c080", yellow = "#dbbc7f", red = "#e67e80",
        sky = "#182b32", horizon = "#626d59", far = "#3b5554", middle = "#2c4243", near = "#1e3137",
    },
}

local id = state.get("theme") or config.theme
local theme = palettes[id] or palettes["tokyo-night"]
theme.id = palettes[id] and id or "tokyo-night"
theme.font = config.font
theme.bg_normal, theme.fg_normal = theme.panel, theme.fg
theme.bg_focus, theme.fg_focus = theme.raised, theme.fg
theme.bg_urgent, theme.fg_urgent = theme.red, theme.base
theme.titlebar_bg_normal, theme.titlebar_bg_focus = theme.panel, theme.surface
theme.border_normal, theme.border_focus = theme.line, theme.accent
theme.border_width = config.windows.border_width
theme.useless_gap = config.windows.gap
theme.menu_height, theme.menu_width = 29, 238
theme.notification_bg, theme.notification_fg = theme.surface, theme.fg
theme.notification_border_color = theme.line
beautiful.init(theme)

return { palette = theme, palettes = palettes }
