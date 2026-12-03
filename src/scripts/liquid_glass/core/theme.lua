-- Theme Registry, built-in optical presets, per-theme tuning overrides, and visual token resolver.
local theme = {}
local slider = require("ui.slider")

theme.builtin_names = { "liquid-glass", "sheer-glass", "frosted-dark" }

-- Internal optical material presets mapped cleanly to the 3 user-facing modes:
--   liquid-glass (Liquid): High-clarity original liquid glass + Dual-Layer Control Glass
--   sheer-glass  (Sheer):  Multi-scale true Gaussian soft-focus + vibrant refraction (Scheme A-)
--   frosted-dark (Frosted): Heavy frosted dark surface without refraction
theme.MATERIALS = {
    liquid_clear = {
        blur_sigma_osd = 1.0,
        tint_opacity = 0.12,
        vibrancy = 1.15,
        refraction = 1.00,
        dispersion = 0.35,
        fresnel = 0.65,
        acc_enabled = true,
        micro_frost = false,
    },
    liquid_regular = {
        blur_sigma_osd = 2.5,
        tint_opacity = 0.24,
        vibrancy = 1.20,
        refraction = 1.00,
        dispersion = 0.35,
        fresnel = 0.65,
        acc_enabled = true,
        micro_frost = false,
    },
    frosted_dark = {
        use_legacy_blur = true,
        tint_opacity = 0.52,
        vibrancy = 1.00,
        refraction = 0.0,
        dispersion = 0.0,
        fresnel = 0.0,
    },
}

theme.COMPONENT_MATERIALS = {
    dock = "liquid_clear",
    volume = "liquid_clear",
    window = "liquid_clear",
    menu = "liquid_regular",
}

local registry = {
    ["liquid-glass"] = {
        label_zh = "液态",
        label_en = "Liquid",
        glass_color = "#17181C",
        glass_opacity = 0,
        menu_glass_opacity = 0,
        glass_blur_amount = 14,
        soft_focus = 0,
        control_glass = 0,
        blur_sigma_clear = 1.2,
        blur_sigma_regular = 1.2,
        vibrancy_clear = 1.00,
        vibrancy_regular = 1.00,
        glass_refraction_strength = 100,
        glass_dispersion = 35,
        glass_fresnel = 70,
        glass_aurora = 0,
        glass_tone = 1,
        light_mode = 0,
        glass_border_opacity = 10,
        accent_color = "#0088FF",
        aurora_primary = "#7C3AED",
        aurora_secondary = "#38BDF8",
        aurora_glow = "#6366F1",
        primary_btn_bg = "#F1F2F4",
        highlight_color = "#FFFFFF",
    },
    ["sheer-glass"] = {
        label_zh = "柔雾",
        label_en = "Sheer",
        glass_color = "#17181C",
        glass_opacity = 12,
        menu_glass_opacity = 24,
        glass_blur_amount = 0,
        soft_focus = 1,
        control_glass = 0,
        blur_sigma_clear = 1.0,
        blur_sigma_regular = 2.5,
        vibrancy_clear = 1.15,
        vibrancy_regular = 1.20,
        glass_refraction_strength = 100,
        glass_dispersion = 35,
        glass_fresnel = 70,
        glass_aurora = 0,
        glass_tone = 1,
        light_mode = 0,
        glass_border_opacity = 10,
        accent_color = "#0088FF",
        aurora_primary = "#7C3AED",
        aurora_secondary = "#38BDF8",
        aurora_glow = "#6366F1",
        primary_btn_bg = "#F1F2F4",
        highlight_color = "#FFFFFF",
    },
    ["frosted-dark"] = {
        label_zh = "磨砂",
        label_en = "Frosted",
        glass_color = "#202226",
        glass_opacity = 52,
        menu_glass_opacity = 52,
        glass_blur_amount = 75,
        soft_focus = 0,
        control_glass = 0,
        blur_sigma_clear = 1.0,
        blur_sigma_regular = 2.5,
        vibrancy_clear = 1.0,
        vibrancy_regular = 1.0,
        glass_refraction_strength = 0,
        glass_dispersion = 0,
        glass_fresnel = 0,
        glass_aurora = 0,
        glass_tone = 1,
        light_mode = 0,
        glass_border_opacity = 12,
        accent_color = "#0088FF",
        aurora_primary = "#536475",
        aurora_secondary = "#82939E",
        aurora_glow = "#637283",
        primary_btn_bg = "#F1F2F4",
        highlight_color = "#FFFFFF",
    },
}

local active_name = "liquid-glass"

local function percent(value)
    value = tonumber(value)
    if not value or value ~= value then return nil end
    return math.max(0, math.min(100, math.floor(value + 0.5)))
end

function theme.resolve_name(name)
    if not registry[name] and (name == "aurora" or name == "clear-light") then
        return "liquid-glass"
    end
    return name
end

local function hex_to_rgb01(hex)
    if type(hex) ~= "string" then return 0.09, 0.094, 0.11 end
    local s = hex:gsub("^#", "")
    if #s == 3 then
        s = s:sub(1, 1):rep(2) .. s:sub(2, 2):rep(2) .. s:sub(3, 3):rep(2)
    end
    if #s ~= 6 or not s:match("^%x+$") then return 0.09, 0.094, 0.11 end
    return tonumber(s:sub(1, 2), 16) / 255,
           tonumber(s:sub(3, 4), 16) / 255,
           tonumber(s:sub(5, 6), 16) / 255
end

function theme.register(name, tokens)
    if type(name) ~= "string" or name == "" or type(tokens) ~= "table" then
        return false
    end
    local base = registry["liquid-glass"]
    local merged = {}
    for k, v in pairs(base) do merged[k] = v end
    merged.label_zh = nil
    merged.label_en = nil
    for k, v in pairs(tokens) do merged[k] = v end
    registry[name] = merged
    return true
end

function theme.get(name)
    return registry[name or active_name] or registry["liquid-glass"]
end

function theme.get_active()
    return active_name
end

function theme.list()
    local names = {}
    for k in pairs(registry) do names[#names + 1] = k end
    table.sort(names)
    return names
end

function theme.display_name(ctx, name)
    name = name or active_name
    local tok = theme.get(name)
    local is_zh = ctx and ctx.user_opts and ctx.user_opts.language == "zh"
    return (is_zh and tok.label_zh) or tok.label_en or name
end

function theme.transparency(ctx, name)
    -- Built-in 3-mode presets own their calibrated optical opacities; ignore stale saved transparency overrides.
    if name == "liquid-glass" or name == "sheer-glass" or name == "frosted-dark" then
        return 100 - (percent(theme.get(name).glass_opacity) or 0)
    end
    local saved = ctx.theme_transparency and ctx.theme_transparency[name]
    return saved or (100 - (percent(theme.get(name).glass_opacity) or 18))
end

function theme.set_transparency(ctx, name, value)
    value = percent(value)
    if not value then return end
    ctx.theme_transparency[name] = value
end

local function copy_look(src)
    if type(src) ~= "table" then return nil end
    local out = {}
    for k, v in pairs(src) do out[k] = v end
    return out
end

function theme.step_animation(ctx)
    local anim = ctx and ctx.theme_anim
    if not anim or not ctx.mp or not ctx.mp.get_time then
        return false
    end
    local look = ctx.glass_look
    if not look then
        ctx.theme_anim = nil
        return false
    end
    local p = (ctx.mp.get_time() - anim.t0) / (anim.dur or 0.20)
    if p >= 1 or not anim.to.motion then
        for k, v in pairs(anim.to) do look[k] = v end
        ctx.theme_anim = nil
        return false
    end
    local t = ctx.math.ease_out(math.max(0, p))
    local a, b = anim.from, anim.to
    local function lerp(x, y) return x + (y - x) * t end
    look.opacity = lerp(a.opacity, b.opacity)
    look.menu_opacity = lerp(a.menu_opacity or a.opacity, b.menu_opacity or b.opacity)
    look.blur_amount = lerp(a.blur_amount, b.blur_amount)
    look.soft_focus = lerp(a.soft_focus or 0, b.soft_focus or 0)
    look.control_glass = lerp(a.control_glass or 0, b.control_glass or 0)
    look.blur_sigma_clear = lerp(a.blur_sigma_clear or 1.0, b.blur_sigma_clear or 1.0)
    look.blur_sigma_regular = lerp(a.blur_sigma_regular or 2.5, b.blur_sigma_regular or 2.5)
    look.vibrancy_clear = lerp(a.vibrancy_clear or 1.0, b.vibrancy_clear or 1.0)
    look.vibrancy_regular = lerp(a.vibrancy_regular or 1.0, b.vibrancy_regular or 1.0)
    look.refraction_strength = lerp(a.refraction_strength, b.refraction_strength)
    look.dispersion = lerp(a.dispersion, b.dispersion)
    look.fresnel = lerp(a.fresnel, b.fresnel)
    look.tone = lerp(a.tone or 0, b.tone or 0)
    look.tint_r = lerp(a.tint_r, b.tint_r)
    look.tint_g = lerp(a.tint_g, b.tint_g)
    look.tint_b = lerp(a.tint_b, b.tint_b)
    look.solid = b.solid == true
    local allow_refr = (not ctx.user_opts or ctx.user_opts.glass_refraction ~= false) and not look.solid
    look.refraction = allow_refr and look.refraction_strength > 0.5
    return true
end

function theme.set_active(ctx, name)
    name = theme.resolve_name(name)
    if type(name) ~= "string" or not registry[name] then
        return false
    end
    local prev_name = active_name
    local prev_look = ctx and ctx.glass_look and copy_look(ctx.glass_look)
    active_name = name
    if ctx and ctx.user_opts then
        ctx.user_opts.theme = name
    end
    if ctx then
        ctx.theme_anim = nil
        theme.update_glass_look(ctx)
        if ctx.mp and ctx.mp.get_time and prev_look and prev_look.motion and prev_name ~= name and ctx.glass_look then
            ctx.theme_anim = {
                from = prev_look,
                to = copy_look(ctx.glass_look),
                t0 = ctx.mp.get_time(),
                dur = 0.20,
            }
            theme.step_animation(ctx)
            if ctx.events and ctx.events.request_tick then
                ctx.events.request_tick()
            end
        end
    end
    return true
end

function theme.update_glass_look(ctx)
    local user_opts = ctx.user_opts
    local M = ctx.math
    user_opts.theme = theme.resolve_name(user_opts.theme)
    if user_opts.theme and registry[user_opts.theme] then
        active_name = user_opts.theme
    end
    local tok = theme.get(active_name)

    local contrast = user_opts.glass_increase_contrast
    local solid = contrast or user_opts.glass_reduce_transparency
    local opacity = 100 - theme.transparency(ctx, active_name)
    local base_tok_op = tonumber(tok.glass_opacity) or 12
    local menu_tok_op = tonumber(tok.menu_glass_opacity) or base_tok_op
    local menu_opacity
    if base_tok_op > 0 then
        menu_opacity = math.max(0, math.min(100, math.floor(opacity * (menu_tok_op / base_tok_op) + 0.5)))
    else
        menu_opacity = opacity
    end
    if solid then
        opacity = math.max(opacity, contrast and 92 or 86)
        menu_opacity = math.max(menu_opacity, opacity)
    end

    local blur_amount = math.max(0, math.min(100, tonumber(tok.glass_blur_amount) or 0))
    local soft_focus = math.max(0, math.min(1, tonumber(tok.soft_focus) or 0))
    local control_glass = math.max(0, math.min(1, tonumber(tok.control_glass) or 0))
    local blur_sigma_clear = math.max(0.2, math.min(6.0, tonumber(tok.blur_sigma_clear) or 1.0))
    local blur_sigma_regular = math.max(blur_sigma_clear, math.min(10.0, tonumber(tok.blur_sigma_regular) or 2.5))
    local vibrancy_clear = math.max(0.8, math.min(1.6, tonumber(tok.vibrancy_clear) or 1.0))
    local vibrancy_regular = math.max(0.8, math.min(1.6, tonumber(tok.vibrancy_regular) or 1.0))
    local refr_strength = math.max(0, math.min(180, tonumber(tok.glass_refraction_strength) or 0))
    local dispersion = math.max(0, math.min(200, tonumber(tok.glass_dispersion) or 0))
    local fresnel = math.max(0, math.min(150, tonumber(tok.glass_fresnel) or 0))
    local aurora_amt = math.max(0, math.min(100, tonumber(tok.glass_aurora) or 0))
    local tone = math.max(0, math.min(1, tonumber(tok.glass_tone) or 0))

    local base_color = contrast and "#000000" or (tok.glass_color or user_opts.glass_color)
    local tr, tg, tb = hex_to_rgb01(base_color)
    local base_edge = tok.glass_border_opacity ~= nil and tok.glass_border_opacity or user_opts.glass_border_opacity
    local accent = tok.accent_color or "#0088FF"
    local aurora1 = tok.aurora_primary or "#7C3AED"
    local aurora2 = tok.aurora_secondary or "#38BDF8"
    local aurora3 = tok.aurora_glow or "#6366F1"
    local prim_btn = tok.primary_btn_bg or "#F1F2F4"
    local refr_enabled = user_opts.glass_refraction and not solid and refr_strength > 0

    ctx.glass_look = {
        name = active_name,
        color = base_color,
        tint_r = tr,
        tint_g = tg,
        tint_b = tb,
        opacity = opacity,
        menu_opacity = menu_opacity,
        blur_amount = blur_amount,
        soft_focus = solid and 0 or soft_focus,
        control_glass = solid and 0 or control_glass,
        blur_sigma_clear = blur_sigma_clear,
        blur_sigma_regular = blur_sigma_regular,
        vibrancy_clear = vibrancy_clear,
        vibrancy_regular = vibrancy_regular,
        refraction_strength = refr_strength,
        dispersion = dispersion,
        fresnel = fresnel,
        aurora = aurora_amt,
        tone = tone,
        light_mode = (not contrast and tonumber(tok.light_mode)) or 0,
        edge = contrast and 55 or base_edge,
        refraction = refr_enabled,
        solid = solid,
        motion = not user_opts.reduce_motion,
        contrast = contrast,
        accent_color = accent,
        accent_bgr = M.osc_color_convert(accent),
        focus_bgr = M.osc_color_convert(tok.focus_color or "#9BCDFF"),
        selected_bgr = contrast and "F6F2EE" or "FFFFFF",
        selected_ink_bgr = contrast and "29211A" or "FFFFFF",
        selected_focus_bgr = contrast and "954600" or "9BCDFF",
        selected_alpha = contrast and 0 or 0xC4,
        aurora_primary_bgr = M.osc_color_convert(aurora1),
        aurora_secondary_bgr = M.osc_color_convert(aurora2),
        aurora_glow_bgr = M.osc_color_convert(aurora3),
        primary_btn_bgr = M.osc_color_convert(prim_btn),
    }

    if ctx.theme_anim then
        ctx.theme_anim.to = copy_look(ctx.glass_look)
        theme.step_animation(ctx)
    end

    ctx.mp.set_property("user-data/liquid-glass/theme", active_name)
    ctx.mp.set_property_native("user-data/liquid-glass/material", {
        color_bgr = M.osc_color_convert(base_color), opacity = opacity,
        accent_bgr = ctx.glass_look.accent_bgr, focus_bgr = ctx.glass_look.focus_bgr, edge = ctx.glass_look.edge,
        thumb_width = slider.thumb_width, thumb_height = slider.thumb_height,
        refraction = refr_enabled, solid = solid, font = ctx.ui_font and ctx.ui_font.regular,
    })
    return ctx.glass_look
end

function theme.glass_edge_width(ctx)
    local osd_h = ctx.state.osd_dimensions and ctx.state.osd_dimensions.h or 0
    local ppu = (osd_h > 0 and ctx.osc_param.playresy > 0) and (osd_h / ctx.osc_param.playresy) or 1
    return math.max(0.5, 1.25 / ppu)
end

function theme.glass_lit(ctx)
    local blur_active = ctx.shader and ctx.shader.active(ctx) or false
    return blur_active and (ctx.glass_look and ctx.glass_look.refraction or false)
end

function theme.glass_fill_alpha(ctx, reading_floor)
    local opacity = ctx.glass_look.opacity
    -- Without video sampling, protect white ink while allowing tint to follow the slider.
    local floor = reading_floor or 68
    return ctx.math.opacity_alpha(floor + (100 - floor) * opacity / 100)
end

function theme.shader_fill_alpha(ctx, is_menu)
    local gl = ctx.glass_look
    if gl.solid then
        return ctx.math.opacity_alpha(gl.opacity)
    end
    -- Pure Liquid Glass keeps zero dark ASS backdrop on both dock and menu.
    if gl.refraction and (gl.soft_focus or 0) < 0.5 then
        return 0xFF
    end
    return is_menu and 0xF0 or 0xFF
end

return theme
