-- Top-right Liquid Glass window control capsule (language switch, ontop, minimize, maximize, close).
local win_ctrl = {}

function win_ctrl.window_controls_enabled(ctx)
    local val = ctx.user_opts.window_top_bar
    local state = ctx.state
    if val == "auto" then
        if ctx.platform and ctx.platform.is_macos and ctx.platform.is_macos() then
            -- Keep top-right utility capsule (language/ontop) in windowed macOS; yield to macOS top bar in fullscreen.
            return not state.fullscreen
        end
        return not state.border or not state.title_bar or state.fullscreen
    else
        return val ~= "no"
    end
end

-- Shared lower edge of the 40-unit window capsule, also reserved by the idle launcher.
function win_ctrl.capsule_bottom(ctx)
    return math.max(8, math.floor(ctx.user_opts.panel_margin * 0.75 + 0.5)) + 40
end

function win_ctrl.glass_window_controls(ctx)
    local osc_param = ctx.osc_param
    local user_opts = ctx.user_opts
    local state = ctx.state
    local elements = ctx.elements
    local osc_styles = ctx.osc_styles
    local M = ctx.math
    local elem_mod = ctx.elem_mod
    local surface = ctx.surface

    local W, H = osc_param.playresx, osc_param.playresy
    local bw, bh, pad = 36, 32, 4
    local m = win_ctrl.capsule_bottom(ctx) - (bh + 2 * pad)
    local lo
    local is_mac_native_bar = ctx.platform and ctx.platform.is_macos and ctx.platform.is_macos()
        and state.border and state.title_bar
    local show_win_btns = user_opts.window_controls and not is_mac_native_bar
    local ontop_active = user_opts.ontop_button and win_ctrl.window_controls_enabled(ctx) and user_opts.ontop_in_topbar and state.ontop
    local has_lang = elements["lang_toggle"] ~= nil
    local right_count = (show_win_btns and 3 or 0) + (ontop_active and 1 or 0)

    local count = right_count + (has_lang and 1 or 0)
    local div_w = (has_lang and right_count > 0) and 7 or 0
    local box_w = count > 0 and (count * bw + div_w + 2 * pad) or 0
    local box_h = bh + 2 * pad
    local r = box_h / 2
    local bx, by = W - m - box_w, m
    local cy = by + box_h / 2

    local size_hover = ctx.hover_effects.size and
        string.format("\\fscx%s\\fscy%s", user_opts.button_hover_size, user_opts.button_hover_size) or ""

    local function wc_button(name, x, hoverstyle, style_override)
        lo = elem_mod.add_layout(ctx, name)
        lo.geometry = { x = x, y = cy, an = 5, w = bw, h = bh }
        lo.style = style_override or osc_styles.glass_window_control
        lo.group = "top"
        lo.button.hoverstyle = hoverstyle
        elements[name].hover_radius = bh / 2
        elements[name].hover_pad = 0
    end

    local function tinted(color)
        return "{\\c&H" .. M.osc_color_convert(color) .. "&" .. size_hover .. "}"
    end

    if count > 0 then
        surface.glass_panel(ctx, "wc_panel", bx, by, box_w, box_h, r, "top")
        state.wc_rect = { x1 = bx, y1 = by, x2 = bx + box_w, y2 = by + box_h, r = r }
        local x = bx + pad + bw / 2

        if has_lang then
            elements["lang_toggle"].visible = true
            wc_button("lang_toggle", x, osc_styles.element_hover, osc_styles.glass_window_label)
            elements["lang_toggle"].hover_color = nil
            x = x + bw
            if div_w > 0 then
                elem_mod.new_element(ctx, "wc_lang_div", "box")
                lo = elem_mod.add_layout(ctx, "wc_lang_div")
                lo.geometry = { x = x - bw / 2 + div_w / 2, y = cy, an = 5, w = 1, h = 16 }
                lo.layer = 15
                lo.group = "top"
                lo.style = "{\\blur0\\bord0\\shad0\\1c&HFFFFFF&}"
                lo.alpha[1] = 0xD2
                x = x + div_w
            end
        end

        if ontop_active then
            elements["ontop"].visible = true
            wc_button("ontop", x, osc_styles.element_hover)
            x = x + bw
        end

        if show_win_btns then
            wc_button("minimize", x, tinted(user_opts.windowcontrols_min_hover))
            wc_button("maximize", x + bw, tinted(user_opts.windowcontrols_max_hover))
            wc_button("close", x + 2 * bw, "{}")
            elements["minimize"].hover_color, elements["maximize"].hover_color = nil, nil
            elements["close"].hover_alpha = 0x38
        else
            for _, name in ipairs({ "minimize", "maximize", "close" }) do
                if elements[name] then elements[name].visible = false end
            end
        end
    end

    if user_opts.show_window_title then
        local left_x = m
        local max_w = math.max(0, bx - 12 - left_x)
        local text = elements.windowtitle.content(true)
        local text_w = math.min(max_w - 32, math.ceil(M.estimate_text_width(ctx, text, osc_styles.glass_window_title)) + 2)
        if text ~= "" and max_w >= 52 then
            surface.glass_panel(ctx, "wc_title_panel", left_x, by, text_w + 32, box_h, r, "top")
            state.wt_rect = { x1 = left_x, y1 = by, x2 = left_x + text_w + 32, y2 = by + box_h, r = r }
            lo = elem_mod.add_layout(ctx, "windowtitle")
            lo.geometry = { x = left_x + 16, y = cy, an = 4, w = text_w, h = box_h }
            lo.group = "top"
            lo.style = string.format("%s{\\clip(%f,%f,%f,%f)}", osc_styles.glass_window_title, left_x + 16, by, left_x + 16 + text_w, by + box_h)
            state.windowtitle_max_w = text_w
        end
    end

    if user_opts.show_window_title or count > 0 then
        local sh_area_y1 = by + box_h + M.get_align(1 - (2 * user_opts.deadzonesize), H - (by + box_h), 0, 0)
        local wc_x0 = user_opts.show_window_title and 0 or math.max(0, bx - 120)
        M.add_area(ctx, "showhide_wc", wc_x0, 0, W, sh_area_y1)
        if count > 0 then M.add_area(ctx, "window-controls", bx, by, bx + box_w, by + box_h) end
        M.add_area(ctx, "window-controls-title", 0, 0, bx, by + box_h)
        osc_param.video_margins.t = (by + box_h) / H
    end
end

function win_ctrl.window_controls(ctx)
    if ctx.state.glass_ui then
        return win_ctrl.glass_window_controls(ctx)
    end

    local osc_param = ctx.osc_param
    local user_opts = ctx.user_opts
    local state = ctx.state
    local elements = ctx.elements
    local osc_styles = ctx.osc_styles
    local M = ctx.math
    local elem_mod = ctx.elem_mod

    local wc_geo = { x = 0, y = 50, an = 1, w = osc_param.playresx, h = 50 }
    local lo
    local ontop_active = user_opts.ontop_button and win_ctrl.window_controls_enabled(ctx) and user_opts.ontop_in_topbar and state.ontop
    local controlbox_w = (user_opts.window_controls and ctx.window_control_box_width or 0)
    local controlbox_left = wc_geo.w - controlbox_w
    local titlebox_left = ontop_active and 50 or wc_geo.x
    local button_y = wc_geo.y - (wc_geo.h / 2)
    local first_geo  = { x = controlbox_left + 25,  y = button_y, an = 5, w = 50, h = wc_geo.h }
    local second_geo = { x = controlbox_left + 75,  y = button_y, an = 5, w = 49, h = wc_geo.h }
    local third_geo  = { x = controlbox_left + 125, y = button_y, an = 5, w = 50, h = wc_geo.h }

    if user_opts.window_controls then
        local size_hover = ctx.hover_effects.size and
            string.format("\\fscx%s\\fscy%s", user_opts.button_hover_size, user_opts.button_hover_size) or ""
        local function wc_hoverstyle(color)
            return "{\\c&H" .. M.osc_color_convert(color) .. "&" .. size_hover .. "}"
        end
        local function wc_button(name, geom, hover_color)
            lo = elem_mod.add_layout(ctx, name)
            lo.geometry = geom
            lo.style = osc_styles.window_control
            lo.group = "top"
            lo.button.hoverstyle = wc_hoverstyle(hover_color)
        end
        wc_button("close", third_geo, user_opts.windowcontrols_close_hover)
        wc_button("maximize", second_geo, user_opts.windowcontrols_max_hover)
        wc_button("minimize", first_geo, user_opts.windowcontrols_min_hover)
    end

    if ontop_active then
        elements["ontop"].visible = osc_param.playresx >= controlbox_w + 35
        elements["ontop"].hover_radius = 0
        elements["ontop"].hover_pad = 0
        lo = elem_mod.add_layout(ctx, "ontop")
        lo.geometry = { x = 25, y = button_y, an = 5, w = 50, h = wc_geo.h }
        lo.style = osc_styles.window_control
        lo.group = "top"
        lo.button.hoverstyle = osc_styles.element_hover
    end

    if user_opts.show_window_title then
        lo = elem_mod.add_layout(ctx, "windowtitle")
        lo.geometry = { x = math.max(20, titlebox_left + 4), y = button_y + 14, an = 1, w = osc_param.playresx - 50, h = wc_geo.h }
        lo.group = "top"
        lo.alpha[3] = 0
        lo.style = string.format("%s{\\clip(%f,%f,%f,%f)}", osc_styles.window_title, titlebox_left, wc_geo.y - wc_geo.h, controlbox_left, wc_geo.y + wc_geo.h)
        state.windowtitle_max_w = controlbox_left - math.max(20, titlebox_left + 4)
    end

    if user_opts.show_window_title or user_opts.window_controls or ontop_active then
        local sh_area_y1 = wc_geo.y + M.get_align(1 - (2 * user_opts.deadzonesize), osc_param.playresy - wc_geo.y, 0, 0)
        M.add_area(ctx, "showhide_wc", wc_geo.x, 0, wc_geo.w, sh_area_y1)
        M.add_area(ctx, "window-controls", M.get_hitbox_coords(controlbox_left, wc_geo.y, wc_geo.an, controlbox_w, wc_geo.h))
        if ontop_active then M.add_area(ctx, "window-controls-ontop", 0, 0, 50, wc_geo.h) end
        M.add_area(ctx, "window-controls-title", titlebox_left, 0, controlbox_left, wc_geo.h)
        osc_param.video_margins.t = wc_geo.h / osc_param.playresy
    end
end

return win_ctrl
