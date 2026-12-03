-- mpv-liquid-glass
-- An Apple-inspired Liquid Glass interface for mpv.
--
-- Derived from mpv's osc.lua and community forks (ModernX, ModernZ, ModernGlass),
-- licensed under the GNU Lesser General Public License v2.1 (LGPLv2.1).
-- Full license: see LICENSE in the repository root.

local mp = require("mp")
local assdraw = require("mp.assdraw")
local msg = require("mp.msg")
local opt = require("mp.options")
local utils = require("mp.utils")

mp.set_property("osc", "no")

local script_dir = mp.get_script_directory()
if script_dir and script_dir ~= "" then
    local sep = package.config:sub(1, 1)
    package.path = script_dir .. sep .. "?.lua;"
        .. script_dir .. sep .. "?" .. sep .. "init.lua;"
        .. package.path
end

-- Build shared runtime context (strict Layer 0 -> 1 -> 2 -> 3 -> 4 initialization)
local ctx = {
    version = "0.1.0",
    script_dir = script_dir,
    script_name = mp.get_script_name(),
    platform_name = mp.get_property("platform"),
    is_december = os.date("*t").month == 12,
    UNICODE_MINUS = string.char(0xe2, 0x88, 0x92),

    mp = mp,
    assdraw = assdraw,
    msg = msg,
    opt = opt,
    utils = utils,
}

-- Layer 0: pure data, platform adapter, math, options
ctx.platform    = require("core.platform")
ctx.math        = require("core.math")
ctx.options_mod = require("core.options")
ctx.user_opts   = ctx.options_mod.defaults()
ctx.icon_glyphs = require("data.icon_glyphs")
ctx.locales_data = require("data.locales")
ctx.media_fs    = require("data.media_fs")

-- Layer 1: state, theme registry, i18n, icons, styles, prefs
require("core.state").init(ctx)
ctx.theme     = require("core.theme")
ctx.i18n      = require("core.i18n")
ctx.icons_mod = require("data.icons")
ctx.styles    = require("core.styles")
ctx.prefs     = require("core.prefs")

-- Layer 2: glass surface/shader & UI primitives
ctx.surface     = require("glass.surface")
ctx.acc         = require("glass.acc")
ctx.acc.init(ctx)
ctx.shader      = require("glass.shader")
ctx.shader.init(ctx)
ctx.idle_logo   = require("ui.idle_logo")
ctx.seekbar     = require("ui.seekbar")
ctx.focus       = require("ui.focus")
ctx.elem_mod    = require("ui.elements")
ctx.win_ctrl    = require("ui.window_controls")
ctx.online_form = require("ui.online_form")
ctx.online_form.init(ctx)

-- Layer 3: layout registry + built-in layouts + menu system
ctx.layout_reg = require("layouts.registry")
ctx.layout_reg.register("home",        require("layouts.home"))
ctx.layout_reg.register("online",      require("layouts.online"))
ctx.layout_reg.register("default",     require("layouts.default"))
ctx.layout_reg.register("glass-image", require("layouts.glass_image"))

ctx.menu_reg  = require("menu.registry")
ctx.menu_prov = require("menu.providers")
ctx.menu_rend = require("menu.renderer")
ctx.menu_mgr  = require("menu.manager")
ctx.menu_mgr.init(ctx)

-- Layer 4: event loop & public IPC contract
ctx.events = require("core.events")
ctx.events.init(ctx)
ctx.ipc = require("api.ipc")
ctx.ipc.init(ctx)

-- Read script-opts/liquid_glass.conf and bootstrap runtime
opt.read_options(ctx.user_opts, "liquid_glass", function(changed)
    if changed.language then ctx.i18n.load_locale_file(ctx) end
    ctx.options_mod.validate(ctx)
    if changed.keep_with_cursor then ctx.events.apply_cursor_hide_flag(false) end
    if changed.language then ctx.i18n.set_osc_locale(ctx) end
    if changed.theme then ctx.theme.set_active(ctx, ctx.user_opts.theme) end
    ctx.icons_mod.set_icon_theme(ctx)
    ctx.styles.set_osc_styles(ctx)
    ctx.styles.set_time_styles(ctx, changed.timecurrent, changed.timems)
    if changed.tick_delay or changed.tick_delay_follow_display_fps then
        ctx.events.set_tick_delay("display_fps", mp.get_property_number("display_fps"))
    end
    ctx.events.request_tick()
    if changed.visibility then
        ctx.events.visibility_mode(ctx.user_opts.visibility, true)
    end
    ctx.events.request_init()
end)

ctx.prefs.load(ctx)
ctx.i18n.load_locale_file(ctx)
ctx.options_mod.validate(ctx)
ctx.i18n.set_osc_locale(ctx)
ctx.icons_mod.set_icon_theme(ctx)
ctx.styles.set_osc_styles(ctx)
ctx.styles.set_time_styles(ctx, true, true)
ctx.theme.update_glass_look(ctx)
ctx.events.set_tick_delay()
ctx.events.visibility_mode(ctx.user_opts.visibility, true)

ctx.math.set_virt_mouse_area(ctx, 0, 0, 0, 0, "input")
ctx.math.set_virt_mouse_area(ctx, 0, 0, 0, 0, "input_wheel")
ctx.math.set_virt_mouse_area(ctx, 0, 0, 0, 0, "input_mid")
ctx.math.set_virt_mouse_area(ctx, 0, 0, 0, 0, "window-controls")
ctx.math.set_virt_mouse_area(ctx, 0, 0, 0, 0, "window-controls-title")

-- Optional staging-only test observability hook (never packaged into releases)
local ok, test_hook = pcall(require, "api.test_hook")
if ok and type(test_hook) == "function" then
    test_hook(ctx)
end
