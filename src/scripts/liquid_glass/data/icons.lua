-- Vector icon resolution, scaling cache, and runtime custom icon registration.
local icons_mod = {}

local icon_cache = {}
local custom_glyphs = {}

local icon_themes = {
    fluent   = { prefix = "fluent_" },
    material = { prefix = "material_" },
}

function icons_mod.register_icon(name, ass_path)
    if type(name) ~= "string" or name == "" or type(ass_path) ~= "string" then
        return false
    end
    custom_glyphs[name] = ass_path
    -- Bust scaled cache for this icon name
    for k in pairs(icon_cache) do
        if k:sub(1, #name + 1) == (name .. "@") then
            icon_cache[k] = nil
        end
    end
    return true
end

function icons_mod.icon_marker(name)
    return "\1" .. name .. "\2"
end

function icons_mod.icon_path(ctx, name)
    if custom_glyphs[name] then return custom_glyphs[name] end
    local glyphs = ctx.icon_glyphs
    local icon_names = glyphs.icon_names
    local glyph = icon_names[name]
        or icon_names[(name:gsub("_filled$", ""))]
        or icon_names[(name:gsub("^%a+_", ""))]
    return glyph and glyphs.icon_glyphs[glyph] or nil
end

function icons_mod.icon_drawing(ctx, name, size)
    local key = name .. "@" .. size
    local drawing = icon_cache[key]
    if not drawing then
        local path = icons_mod.icon_path(ctx, name)
        if not path then return "" end
        local unit = size / 24
        local pair = "(%-?%d+%.?%d*)%s+(%-?%d+%.?%d*)"
        local scale, dx, dy = 1, 0, 0
        if not custom_glyphs[name] then
            local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
            for x, y in path:gmatch(pair) do
                x, y = tonumber(x), tonumber(y)
                left, right = math.min(left, x), math.max(right, x)
                top, bottom = math.min(top, y), math.max(bottom, y)
            end
            -- The invisible 24-unit frame stays fixed. Only the ink inside it moves.
            local play = name:find("play_arrow", 1, true) or name == "v2_play"
            -- Rounded triangle tips sit inside their Bezier controls.
            local extent = play and 19 or (name:find("pause", 1, true) and 18 or 20)
            scale = extent / math.max(1, right - left, bottom - top)
            dx = 12 + (play and 0.9 or 0) - (left + right) * scale / 2
            dy = 12 - (top + bottom) * scale / 2
        end
        local ink = path:gsub(pair, function(x, y)
            return string.format("%.2f %.2f", (tonumber(x) * scale + dx) * unit, (tonumber(y) * scale + dy) * unit)
        end)
        local frame = ctx.icon_glyphs.ICON_FRAME:gsub("%d+", function(n) return tostring(tonumber(n) * unit) end)
        drawing = "{\\p1}" .. ink .. frame .. "{\\p0}"
        icon_cache[key] = drawing
    end
    return drawing
end

function icons_mod.render_icons(ctx, text, style)
    if not text or not text:find("\1", 1, true) then return text end
    local size = tonumber((style or ""):match(".*\\fs([%d%.]+)")) or 24
    return (text:gsub("\1([%w_]+)\2", function(name)
        return icons_mod.icon_drawing(ctx, name, size)
    end))
end

function icons_mod.build_icons(theme_name, style)
    local theme = icon_themes[theme_name] or icon_themes["fluent"]
    local p = theme.prefix

    local filled_suffix  = (style ~= "outline") and "_filled" or ""
    local outline_suffix = (style == "filled")  and "_filled" or ""

    local function f(name) return icons_mod.icon_marker(p .. name .. filled_suffix) end
    local function o(name) return icons_mod.icon_marker(p .. name .. outline_suffix) end

    return {
        check    = icons_mod.icon_marker("menu_check"),
        more     = icons_mod.icon_marker("menu_more"),
        chevron  = icons_mod.icon_marker("menu_chevron"),
        back     = icons_mod.icon_marker("menu_back"),
        chapters = icons_mod.icon_marker("menu_chapters"),
        pin           = icons_mod.icon_marker("menu_pin"),
        timeline      = icons_mod.icon_marker("menu_persistent_progress"),
        keep_on_pause = icons_mod.icon_marker("menu_keep_on_pause"),
        stats         = icons_mod.icon_marker("menu_stats"),
        window = {
            maximize   = icons_mod.icon_marker("window_maximize"),
            unmaximize = icons_mod.icon_marker("window_unmaximize"),
            minimize   = icons_mod.icon_marker("window_minimize"),
            close      = icons_mod.icon_marker("window_close"),
        },

        play     = icons_mod.icon_marker("v2_play"),
        pause    = icons_mod.icon_marker("v2_pause"),
        replay   = f("replay"),
        previous = icons_mod.icon_marker("v2_skip_previous"),
        next     = icons_mod.icon_marker("v2_skip_next"),
        rewind   = f("fast_rewind"),
        forward  = f("fast_forward"),
        jump = {
            [5]     = { f("replay_5"),   f("forward_5")   },
            [10]    = { icons_mod.icon_marker("v2_replay_10"), icons_mod.icon_marker("v2_forward_10") },
            [30]    = { f("replay_30"),  f("forward_30")  },
            default = { f("skip_back"),  f("skip_forward") },
        },

        audio        = icons_mod.icon_marker("v2_audio"),
        subtitle     = icons_mod.icon_marker("v2_subtitle"),
        playlist     = icons_mod.icon_marker("v2_playlist"),
        menu         = icons_mod.icon_marker("v2_more"),
        volume_mute  = icons_mod.icon_marker("v2_volume_mute"),
        volume_quiet = icons_mod.icon_marker("v2_volume_quiet"),
        volume_low   = icons_mod.icon_marker("v2_volume_low"),
        volume_high  = icons_mod.icon_marker("v2_volume_high"),

        download        = o("download"),
        downloading     = o("downloading"),
        speed           = o("speed"),
        shuffle_on      = o("shuffle_on"),
        shuffle_off     = o("shuffle"),
        loop_on         = icons_mod.icon_marker("v2_repeat"),
        loop_off        = icons_mod.icon_marker("v2_repeat"),
        screenshot      = icons_mod.icon_marker("v2_screenshot"),
        ontop_on        = icons_mod.icon_marker("menu_pin"),
        ontop_off       = icons_mod.icon_marker("menu_pin"),
        info            = icons_mod.icon_marker("v2_info"),
        fullscreen      = icons_mod.icon_marker("v2_fullscreen"),
        fullscreen_exit = icons_mod.icon_marker("v2_fullscreen_exit"),

        zoom_in         = o("zoom_in"),
        zoom_out        = o("zoom_out"),
    }
end

function icons_mod.set_icon_theme(ctx)
    ctx.icons = icons_mod.build_icons(ctx.user_opts.icon_theme, ctx.user_opts.icon_style)
end

return icons_mod
