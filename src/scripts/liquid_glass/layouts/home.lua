-- Idle launcher. Larger centered Logo above one clean glass card with simple, uncluttered actions.
return function(ctx)
    local state, osc, locale = ctx.state, ctx.osc_param, ctx.locale
    local ui = ctx.elem_mod
    local W, H = osc.playresx, osc.playresy
    local w = math.min(368, W - 32)
    local pad, gap = 18, 8
    local row = 44
    local stacked = w < 312
    local primary_h = 62

    local loading = state.load_state == "loading"
    local failed = state.load_state == "error"
    local retry = failed and state.last_target
    local edit = retry and state.last_target:find("://", 1, true)
    local show_status = loading or failed
    local status_h = show_status and 30 or 0

    local h = 2 * pad + status_h + primary_h + gap + row + (stacked and row + gap or 0)
    local has_logo = ctx.user_opts.idlescreen == true
    local logo_size = has_logo and 88 or 0
    local logo_gap = has_logo and 24 or 0
    local total_h = logo_size + logo_gap + h

    local x = math.floor((W - w) / 2)
    local safe_top = ctx.win_ctrl.window_controls_enabled(ctx) and ctx.win_ctrl.capsule_bottom(ctx) + 10 or 10
    local block_y = math.floor(math.max(safe_top, math.min(H - total_h - 10, (H - total_h) / 2)))
    local y = block_y + logo_size + logo_gap
    local inner = w - 2 * pad

    state.glass_ui = true
    state.panel_rect = { x1 = x, y1 = y, x2 = x + w, y2 = y + h, r = 24 }
    state.home_stage = { x = x, y = y, w = w, h = h }
    state.home_logo = has_logo and { x = W / 2, y = block_y + logo_size / 2, size = logo_size } or nil

    osc.areas = {}
    ctx.math.add_area(ctx, "input", x, y, x + w, y + h)
    ctx.math.add_area(ctx, "showhide", x, y, x + w, y + h)
    ctx.surface.glass_panel(ctx, "home", x, y, w, h, 24, "bottom")

    local heading = ctx.elements.home_heading
    heading.visible = show_status
    if show_status then
        heading.content = failed and locale.cannot_play or locale.opening_ellipsis
        local head = ui.add_layout(ctx, heading.name)
        head.geometry = { x = x + w / 2, y = y + pad + 10, an = 5, w = inner, h = 24 }
        head.style = ctx.osc_styles.glass_heading .. "{\\fs16}"
    end

    local function action(name, label, glyph, bx, by, bw, bh, primary, sub_hint)
        local radius = primary and 16 or 13
        local bg = ui.new_element(ctx, name .. "_bg", "box")
        local base = ui.add_layout(ctx, bg.name)
        base.geometry = { x = bx, y = by, an = 7, w = bw, h = bh }
        base.layer, base.box.radius = 45, radius
        base.style = "{\\bord0\\shad0\\1c&H" .. (primary and ctx.glass_look.primary_btn_bgr or "FFFFFF") .. "&}"
        base.alpha[1] = primary and 0x04 or 0xE4

        local cx, cy = bx + bw / 2, by + bh / 2
        local has_sub = sub_hint ~= nil and sub_hint ~= ""
        local text_oy = has_sub and -9 or 0
        local icon_size = primary and 20 or 18
        local e = ctx.elements[name]
        e.content, e.styledown = label, false
        e.hover_radius, e.hover_pad = radius, 0
        e.hover_color = primary and "#18191C" or "#FFFFFF"
        local l = ui.add_layout(ctx, name)
        l.geometry = { x = cx, y = cy, an = 5, w = bw, h = bh }
        l.style = primary
            and ("{\\bord0\\shad0\\1c&H211E1C&\\fs17\\fn" .. ctx.ui_font.medium .. ctx.ui_font.medium_b .. "}")
            or ctx.osc_styles.glass_action
        l.button.hoverstyle = "{}"
        l.button.text_offset_x = (icon_size + gap) / 2
        l.button.text_offset_y = text_oy

        local icon = ui.new_element(ctx, name .. "_icon", "button")
        icon.content, icon.no_hover = ctx.icons_mod.icon_drawing(ctx, glyph, icon_size), true
        local il = ui.add_layout(ctx, icon.name)
        local label_w = ctx.math.estimate_text_width(ctx, label, l.style)
        il.geometry = { x = cx - (label_w + gap) / 2, y = cy + text_oy, an = 5, w = icon_size, h = icon_size }
        il.layer = 51
        il.style = primary and "{\\bord0\\shad0\\1c&H211E1C&}" or ctx.osc_styles.glass_icon

        if has_sub then
            local sub = ui.new_element(ctx, name .. "_sub", "button")
            sub.content, sub.no_hover = sub_hint, true
            local sl = ui.add_layout(ctx, sub.name)
            sl.geometry = { x = cx, y = cy + 13, an = 5, w = bw - 16, h = 18 }
            sl.layer = 51
            sl.style = "{\\bord0\\shad0\\b0\\1c&H585450&\\fs12\\fn" .. ctx.ui_font.regular .. "}"
        end
    end

    local primary_y = y + pad + status_h
    local drop_hint = (not loading and not failed) and (locale.home_drop_hint or "或将文件拖动到此处") or nil
    action("home_open", loading and locale.cancel_loading or failed and locale.reopen_ellipsis or locale.open_file,
        loading and "window_close" or "menu_folder", x + pad, primary_y, inner, primary_h, true, drop_hint)
    local secondary_y = primary_y + primary_h + gap
    local sw = stacked and inner or (inner - gap) / 2
    action("home_online", retry and locale.retry or locale.online_play, retry and "fluent_replay" or "menu_link",
        x + pad, secondary_y, sw, row, false, nil)
    action("home_recent", edit and locale.edit_link or locale.recent_play, edit and "menu_link" or "menu_history",
        x + pad + (stacked and 0 or sw + gap), secondary_y + (stacked and row + gap or 0), sw, row, false, nil)
end
