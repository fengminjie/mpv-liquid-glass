-- Image viewer Liquid Glass toolbar layout.
return function(ctx)
    local osc_param = ctx.osc_param
    local user_opts = ctx.user_opts
    local state = ctx.state
    local elements = ctx.elements
    local osc_styles = ctx.osc_styles
    local elem_mod = ctx.elem_mod
    local surface = ctx.surface
    local M = ctx.math

    local W, H = osc_param.playresx, osc_param.playresy
    local margin = user_opts.panel_margin
    local btn, gap, pad, bar_h = 44, 4, 10, 60
    local have_pl = state.playlist_count > 1
    local nextprev = user_opts.track_nextprev_buttons and have_pl
    local playlist_button = user_opts.playlist_button and (not user_opts.hide_empty_playlist_button or have_pl)
    local ontop_button = user_opts.ontop_button and not (ctx.win_ctrl.window_controls_enabled(ctx) and user_opts.ontop_in_topbar and state.ontop)
    local zoom = user_opts.zoom_control

    local groups = {
        {
            { "playlist_prev", btn, 60, osc_styles.glass_icon, nextprev },
            { "playlist", btn, 50, osc_styles.glass_icon, playlist_button },
            { "playlist_next", btn, 60, osc_styles.glass_icon, nextprev },
        },
        {
            { "zoom_out_icon", btn, 45, osc_styles.glass_icon, zoom },
            { "zoom_control", 88, 95, nil, zoom },
            { "zoom_in_icon", btn, 45, osc_styles.glass_icon, zoom },
        },
        {
            { "download", btn, 10, osc_styles.glass_icon, state.is_url and user_opts.download_button },
            { "ontop", btn, 20, osc_styles.glass_icon, ontop_button },
            { "info", btn, 35, osc_styles.glass_icon, user_opts.info_button },
            { "fullscreen", btn, 70, osc_styles.glass_icon, user_opts.fullscreen_button },
        },
    }

    local divider_w = 1 + 2 * 8
    local function width()
        local sum, used = 2 * pad, 0
        for _, g in ipairs(groups) do
            local n = 0
            for _, it in ipairs(g) do
                if it.keep then sum = sum + it[2] + (n > 0 and gap or 0); n = n + 1 end
            end
            if n > 0 then used = used + 1 end
        end
        return sum + math.max(0, used - 1) * divider_w
    end

    for _, g in ipairs(groups) do
        for _, it in ipairs(g) do it.keep = (it[5] and elements[it[1]] ~= nil) and true or false end
    end

    while width() > W - 2 * margin do
        local victim
        for _, g in ipairs(groups) do
            for _, it in ipairs(g) do
                if it.keep and (not victim or it[3] < victim[3]) then victim = it end
            end
        end
        if not victim then break end
        victim.keep = false
    end

    if not (groups[2][1].keep and groups[2][3].keep) then groups[2][2].keep = false end

    local bar_w = width()
    local px, py = math.floor((W - bar_w) / 2), H - margin - bar_h
    local radius = bar_h / 2
    local cy = py + bar_h / 2

    state.glass_ui = true
    state.tooltip_y = py - 9
    state.panel_rect = { x1 = px, y1 = py, x2 = px + bar_w, y2 = py + bar_h, r = radius }

    osc_param.areas = {}
    osc_param.video_margins.b = (bar_h + margin) / H
    M.add_area(ctx, "input", px, py, px + bar_w, py + bar_h)
    M.add_area(ctx, "showhide", 0, M.get_align(-1 + (2 * user_opts.deadzonesize), py, 0, 0), W, H)

    surface.glass_panel(ctx, "panel", px, py, bar_w, bar_h, radius, "bottom")

    local lo, ne
    local x = px + pad
    local dividers = 0
    for _, g in ipairs(groups) do
        local any = false
        for _, it in ipairs(g) do any = any or it.keep end
        if any and x > px + pad then
            dividers = dividers + 1
            ne = elem_mod.new_element(ctx, "image_divider" .. dividers, "box")
            lo = elem_mod.add_layout(ctx, "image_divider" .. dividers)
            lo.geometry = { x = x + divider_w / 2, y = cy, an = 5, w = 1, h = 20 }
            lo.layer = 15
            lo.style = "{\\blur0\\bord0\\shad0\\1c&HFFFFFF&}"
            lo.alpha[1] = 0xC8
            x = x + divider_w
        end
        local first = true
        for _, it in ipairs(g) do
            local name, w, _, style = it[1], it[2], it[3], it[4]
            if elements[name] then elements[name].visible = it.keep end
            if it.keep then
                if not first then x = x + gap end
                first = false
                if name == "zoom_control" then
                    ne = elem_mod.new_element(ctx, "zoom_control_bg", "box")
                    lo = elem_mod.add_layout(ctx, "zoom_control_bg")
                    lo.geometry = { x = x + 4, y = cy, an = 4, w = w - 8, h = 6 }
                    lo.layer = 15
                    lo.alpha[1] = 0x68
                    lo.style = "{\\1c&HFFFFFF&}"
                    lo.box.radius = 3

                    lo = elem_mod.add_layout(ctx, "zoom_control")
                    lo.geometry = { x = x + 4, y = cy, an = 4, w = w - 8, h = 18 }
                    lo.style = "{\\1c&H" .. ctx.glass_look.accent_bgr .. "&}"
                    lo.slider.handle_color = user_opts.side_buttons_color
                    lo.slider.gap = 6
                    lo.slider.radius = 3
                    lo.slider.tooltip_an = 2
                else
                    lo = elem_mod.add_layout(ctx, name)
                    lo.geometry = { x = x + w / 2, y = cy, an = 5, w = w, h = btn }
                    lo.style = style
                    local e = elements[name]
                    e.hover_radius, e.hover_pad, e.hover_alpha = btn / 2, 0, 0xE6
                end
                x = x + w
            end
        end
    end
end
