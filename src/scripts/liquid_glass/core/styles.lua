-- Typography resolution and ASS style string construction.
local styles = {}

styles.size = { primary = 18, heading = 17, body = 16, filename = 15, time = 14, meta = 13 }

local function scan_static_noto_sc(ctx, dirs)
    local utils = ctx and ctx.utils
    if not utils or not utils.readdir then return nil end
    local found = { any = false, medium = false, semibold = false, bold = false }
    for _, d in ipairs(dirs) do
        if d and d ~= "" then
            local entries = utils.readdir(d, "files")
            if entries then
                for _, name in ipairs(entries) do
                    local low = name:lower()
                    local is_font = low:sub(-4) == ".otf" or low:sub(-4) == ".ttf" or low:sub(-4) == ".ttc"
                    local is_vf = low:find("-vf", 1, true) or low:find("variable", 1, true) or low:find("[wght]", 1, true)
                    if is_font and not is_vf and (low:find("notosanssc", 1, true) or low:find("noto-sans-sc", 1, true)) then
                        found.any = true
                        if low:find("medium", 1, true) then found.medium = true end
                        if low:find("semibold", 1, true) then found.semibold = true end
                        if low:find("bold", 1, true) and not low:find("semibold", 1, true) then found.bold = true end
                    end
                end
            end
        end
    end
    return found.any and found or nil
end

local function ui_font_search_dirs(ctx)
    local os_name = ctx.platform_name
    if not os_name and ctx.platform and type(ctx.platform.name) == "function" then
        os_name = ctx.platform.name()
    end
    os_name = os_name or "windows"
    local dirs = {}
    if ctx.mp and ctx.mp.command_native then
        local osd_dir = ctx.mp.get_property and ctx.mp.get_property("osd-fonts-dir", "") or ""
        if osd_dir ~= "" then dirs[#dirs + 1] = ctx.mp.command_native({ "expand-path", osd_dir }) end
        dirs[#dirs + 1] = ctx.mp.command_native({ "expand-path", "~~/fonts" })
    end
    if os_name == "windows" then
        dirs[#dirs + 1] = "C:\\Windows\\Fonts"
        local localapp = os.getenv("LOCALAPPDATA")
        if localapp and localapp ~= "" then
            dirs[#dirs + 1] = localapp .. "\\Microsoft\\Windows\\Fonts"
        end
    elseif os_name == "darwin" then
        dirs[#dirs + 1] = "/Library/Fonts"
        local home = os.getenv("HOME")
        if home and home ~= "" then dirs[#dirs + 1] = home .. "/Library/Fonts" end
    else
        dirs[#dirs + 1] = "/usr/share/fonts"
        dirs[#dirs + 1] = "/usr/share/fonts/noto-cjk"
        dirs[#dirs + 1] = "/usr/share/fonts/opentype/noto"
        local home = os.getenv("HOME")
        if home and home ~= "" then dirs[#dirs + 1] = home .. "/.local/share/fonts" end
    end
    return dirs, os_name
end

local function detect_smart_ui_font(ctx)
    local dirs, os_name = ui_font_search_dirs(ctx)
    -- Prefer official static Noto Sans SC (variable NotoSansSC-VF.ttf renders as Thin 100 in libass)
    local noto = scan_static_noto_sc(ctx, dirs)
    if noto then
        return "Noto Sans SC", noto
    end
    if os_name == "darwin" then
        return "PingFang SC", nil
    elseif os_name == "linux" then
        return "Noto Sans CJK SC", nil
    end
    return "Microsoft YaHei UI", nil
end

function styles.resolve_fonts(ctx)
    local f = ctx.user_opts.font
    local noto = nil
    if not f or f == "" or f == "auto" then
        f, noto = detect_smart_ui_font(ctx)
    elseif f == "Noto Sans SC" then
        noto = scan_static_noto_sc(ctx, ui_font_search_dirs(ctx))
    end
    -- Static Noto Sans SC exposes "Noto Sans SC Medium" (nameID 1) as a separate face in libass;
    -- legacy embedded static faces (Nunito/Inter) also use named Medium/SemiBold families.
    if f == "Noto Sans SC" and noto then
        ctx.ui_font = {
            regular = "Noto Sans SC",
            medium = noto.medium and "Noto Sans SC Medium" or "Noto Sans SC",
            semibold = noto.semibold and "Noto Sans SC SemiBold" or "Noto Sans SC",
            regular_b = "\\b400",
            medium_b = noto.medium and "\\b0" or "\\b500",
            semibold_b = noto.semibold and "\\b0" or (noto.bold and "\\b700" or "\\b600"),
        }
        return
    end
    local named_faces = f == "Nunito" or f == "Inter"
    ctx.ui_font = {
        regular = f,
        medium = named_faces and (f .. " Medium") or f,
        semibold = named_faces and (f .. " SemiBold") or f,
        regular_b = "\\b400",
        medium_b = f == "Inter" and "\\b0" or "\\b500",
        semibold_b = f == "Inter" and "\\b0" or "\\b600",
    }
end

function styles.set_osc_styles(ctx)
    styles.resolve_fonts(ctx)
    local user_opts = ctx.user_opts
    local ui_font = ctx.ui_font
    local medium = "\\fn" .. ui_font.medium .. ui_font.medium_b
    local semibold = "\\fn" .. ui_font.semibold .. ui_font.semibold_b
    local M = ctx.math
    local c = M.osc_color_convert

    ctx.hover_effects = {
        size  = M.contains(user_opts.hover_effect, "size"),
        color = M.contains(user_opts.hover_effect, "color"),
        glow  = M.contains(user_opts.hover_effect, "glow"),
        box   = M.contains(user_opts.hover_effect, "box"),
    }

    local seekbar_presets = {
        small  = { radius = 1, height = 2 },
        medium = { radius = 2, height = 4 },
        large  = { radius = 3, height = 6 },
        xlarge = { radius = 4, height = 8 },
    }
    ctx.seekbar_height_style = seekbar_presets[user_opts.seekbar_height] or seekbar_presets.medium

    local hover_effects = ctx.hover_effects
    ctx.osc_styles = {
        osc_fade_bg = "{\\blur" .. user_opts.fade_blur_strength .. "\\bord" .. user_opts.osc_fade_strength .. "\\1c&H0&\\3c&H" .. c(user_opts.osc_color) .. "&}",
        window_fade_bg = "{\\blur" .. user_opts.window_fade_blur_strength .. "\\bord" .. user_opts.window_fade_strength .. "\\1c&H0&\\3c&H" .. c(user_opts.osc_color) .. "&}",
        window_control = "{\\1c&H" .. c(user_opts.window_controls_color) .. "&\\fs25}",
        window_title = "{\\bord1\\1c&H" .. c(user_opts.window_title_color) .. "&\\3c&H0&\\fs" .. user_opts.window_title_font_size .. "\\q2\\fn" .. ui_font.regular .. "}",
        title = "{\\bord1\\1c&H" .. c(user_opts.title_color) .. "&\\3c&H0&\\fs" .. user_opts.title_font_size .. "\\q2\\fn" .. ui_font.regular .. "}",
        chapter_title = "{\\bord1\\1c&H" .. c(user_opts.chapter_title_color) .. "&\\3c&H0&\\fs" .. user_opts.chapter_title_font_size .. "\\q2\\fn" .. ui_font.regular .. "}",
        seekbar_bg = "{\\1c&H" .. c(user_opts.seekbarbg_color) .. "&}",
        seekbar_fg = "{\\blur1\\bord1\\1c&H" .. c(user_opts.seekbarfg_color) .. "&}",
        thumbnail = "{\\bord" .. user_opts.thumbnail_box_outline_size .. "\\1c&H" .. c(user_opts.thumbnail_box_color) .. "&\\3c&H" .. c(user_opts.thumbnail_box_outline) .. "&}",
        time = "{\\bord1\\1c&H" .. c(user_opts.time_color) .. "&\\3c&H0&\\fs" .. user_opts.time_font_size .. "\\fn" .. ui_font.regular .. "}",
        cache = "{\\bord1\\1c&H" .. c(user_opts.cache_info_color) .. "&\\3c&H0&\\fs" .. user_opts.cache_info_font_size .. "\\fn" .. ui_font.regular .. "}",
        tooltip = "{\\bord1\\1c&HFFFFFF&\\3c&H0&\\fs" .. user_opts.tooltip_font_size .. "\\b0\\fn" .. ui_font.regular .. "}",
        tooltip_box = "{\\1c&H" .. c(user_opts.osc_color) .. "&}",
        speed = "{\\bord1\\1c&H" .. c(user_opts.side_buttons_color) .. "&\\3c&H0&\\fs" .. user_opts.speed_font_size .. "\\fn" .. ui_font.regular .. "}",
        volumebar_bg = "{\\1c&H999999&}",
        volumebar_fg = "{\\blur1\\bord1\\1c&H" .. c(user_opts.side_buttons_color) .. "&}",
        control_1 = "{\\1c&H" .. c(user_opts.playpause_color) .. "&\\fs" .. user_opts.playpause_size .. "}",
        control_2 = "{\\1c&H" .. c(user_opts.middle_buttons_color) .. "&\\fs" .. user_opts.midbuttons_size .. "}",
        control_3 = "{\\1c&H" .. c(user_opts.side_buttons_color) .. "&\\fs" .. user_opts.sidebuttons_size .. "}",
        control_mini = "{\\1c&H" .. c(user_opts.side_buttons_color) .. "&\\fs16}",
        element_down = "{\\1c&H" .. c(user_opts.held_element_color) .. "&" .. string.format("\\fscx%s\\fscy%s", user_opts.button_held_size, user_opts.button_held_size) .. "}",
        element_hover = "{" .. (hover_effects.color and "\\1c&H" .. c(user_opts.hover_effect_color) .. "&" or "") .. (hover_effects.size and string.format("\\fscx%s\\fscy%s", user_opts.button_hover_size, user_opts.button_hover_size) or "") .. "}",
        hover_bg = "{\\1c&H" .. c(user_opts.hover_effect_color) .. "&}",

        glass_title = "{\\bord0.20\\3c&H000000&\\3a&H78&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H38&\\1c&H" .. c(user_opts.title_color) .. "&\\fs" .. user_opts.title_font_size .. "\\q2" .. medium .. "}",
        glass_heading = "{\\bord0.20\\3c&H000000&\\3a&H78&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H38&\\1c&H" .. c(user_opts.title_color) .. "&\\fs" .. styles.size.heading .. semibold .. "}",
        glass_chapter = "{\\bord0.20\\3c&H000000&\\3a&H80&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H48&\\1c&H" .. c(user_opts.muted_text_color) .. "&\\fs" .. user_opts.chapter_title_font_size .. "\\q2\\fn" .. ui_font.regular .. "}",
        glass_time = "{\\bord0.20\\3c&H000000&\\3a&H78&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H38&\\1c&H" .. c(user_opts.time_color) .. "&\\fs" .. user_opts.time_font_size .. medium .. "}",
        glass_text = "{\\bord0.20\\3c&H000000&\\3a&H78&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H38&\\b0\\1c&H" .. c(user_opts.side_buttons_color) .. "&\\fs" .. styles.size.body .. "\\fn" .. ui_font.regular .. "}",
        glass_action = "{\\bord0.20\\3c&H000000&\\3a&H78&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H38&\\1c&H" .. c(user_opts.side_buttons_color) .. "&\\fs" .. styles.size.body .. medium .. "}",
        glass_speed = "{\\bord0.20\\3c&H000000&\\3a&H78&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H38&\\1c&H" .. c(user_opts.side_buttons_color) .. "&\\fs" .. user_opts.speed_font_size .. medium .. "}",
        glass_cache = "{\\bord0.20\\3c&H000000&\\3a&H80&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H48&\\1c&H" .. c(user_opts.cache_info_color) .. "&\\fs" .. user_opts.cache_info_font_size .. "\\fn" .. ui_font.regular .. "}",
        glass_window_control = "{\\bord0\\xshad0\\yshad1.0\\4c&H000000&\\4a&H38&\\1c&H" .. c(user_opts.window_controls_color) .. "&\\fs18}",
        glass_window_label = "{\\bord0.20\\3c&H000000&\\3a&H78&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H38&\\1c&H" .. c(user_opts.window_controls_color) .. "&\\fs" .. styles.size.meta .. medium .. "}",
        glass_play = "{\\1c&H" .. c(user_opts.playpause_color) .. "&\\fs30}",
        glass_icon = "{\\bord0\\xshad0\\yshad1.0\\4c&H000000&\\4a&H38&\\1c&H" .. c(user_opts.side_buttons_color) .. "&\\fs24}",
        glass_transport = "{\\bord0\\xshad0\\yshad1.0\\4c&H000000&\\4a&H38&\\1c&H" .. c(user_opts.middle_buttons_color) .. "&\\fs24}",
        glass_time_muted = "{\\bord0.20\\3c&H000000&\\3a&H80&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H48&\\1c&H" .. c(user_opts.muted_text_color) .. "&\\fs" .. user_opts.time_font_size .. medium .. "}",
        glass_window_title = "{\\bord0.20\\3c&H000000&\\3a&H78&\\xshad0\\yshad0.8\\4c&H000000&\\4a&H38&\\1c&H" .. c(user_opts.window_title_color) .. "&\\fs" .. math.min(user_opts.window_title_font_size, styles.size.primary) .. "\\q2" .. medium .. "}",
    }
end

function styles.set_time_styles(ctx, timecurrent_changed, timems_changed)
    if timecurrent_changed then
        ctx.state.tc_left_rem = not ctx.user_opts.timecurrent
    end
    if timems_changed then
        ctx.state.tc_ms = ctx.user_opts.timems
    end
end

return styles
