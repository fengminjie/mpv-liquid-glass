-- Default floating Liquid Glass playback panel layout.
return function(ctx)
    local osc_param = ctx.osc_param
    local user_opts = ctx.user_opts
    local state = ctx.state
    local elements = ctx.elements
    local osc_styles = ctx.osc_styles
    local elem_mod = ctx.elem_mod
    local surface = ctx.surface
    local M = ctx.math
    local menu = ctx.menu_state.active

    local W, H = osc_param.playresx, osc_param.playresy
    local margin = user_opts.panel_margin
    local panel_w = W - 2 * margin
    if user_opts.panel_max_width > 0 then panel_w = math.min(panel_w, user_opts.panel_max_width) end
    local px = math.floor((W - panel_w) / 2)

    local btn = 44
    local radius = math.max(8, user_opts.panel_radius)
    local inset = math.max(6, radius - btn / 2)
    local pad_x = math.max(18, inset + 8)
    local show_title = user_opts.show_title
    local title_fs = user_opts.title_font_size
    local compact = H <= 336 or not show_title
    local seek_off = compact and 24 or (32 + title_fs)
    local panel_h = seek_off + 32 + inset + btn / 2
    local py = H - margin - panel_h
    local x0, x1 = px + pad_x, px + panel_w - pad_x
    local inner_w = x1 - x0
    local seek_cy = py + seek_off
    local cy = py + panel_h - inset - btn / 2

    state.glass_ui = true
    state.tooltip_y = py - 9
    state.panel_rect = { x1 = px, y1 = py, x2 = px + panel_w, y2 = py + panel_h, r = radius }

    osc_param.areas = {}
    osc_param.video_margins.b = (panel_h + margin) / H
    M.add_area(ctx, "input", px, py, px + panel_w, py + panel_h)
    M.add_area(ctx, "showhide", math.max(0, px - 12), py - 12, math.min(W, px + panel_w + 12), H)

    surface.glass_panel(ctx, "panel", px, py, panel_w, panel_h, radius, "bottom")

    local lo, ne

    -- In a short window the file actions and timeline share the first row.
    local file_cy = compact and seek_cy or py + 12 + title_fs / 2
    local show_shot = user_opts.screenshot_button and elements["screenshot"] ~= nil and not compact
    for _, name in ipairs({ "file_menu", "file_playlist" }) do
        local e = elements[name]
        e.visible = true
        local l = elem_mod.add_layout(ctx, name)
        l.geometry = { x = name == "file_menu" and x0 + 14 or x1 - 14, y = file_cy, an = 5, w = 36, h = 36 }
        l.style = osc_styles.glass_icon
        e.hover_radius, e.hover_pad, e.hover_alpha = 18, 0, 0xE6
    end
    if elements["screenshot"] then
        elements["screenshot"].visible = show_shot
        if show_shot then
            local e = elements["screenshot"]
            local l = elem_mod.add_layout(ctx, "screenshot")
            -- Same row as file info, 8px left of playlist (36x36 hitbox, 20px icon, no persistent border)
            l.geometry = { x = x1 - 14 - 36 - 8, y = file_cy, an = 5, w = 36, h = 36 }
            l.style = osc_styles.glass_icon
            e.hover_radius, e.hover_pad, e.hover_alpha = 18, 0, 0xE6
        end
    end

    if elements["chapter_title"] then
        elements["chapter_title"].visible = false
    end

    -- Seek row: elapsed | seekbar | duration/remaining
    local function time_sample(sec)
        local has_h = sec >= 3600 or user_opts.time_format == "fixed"
        local base = has_h and (sec >= 36000 and "88" or "8") .. ":88:88" or (sec >= 600 and "88" or "8") .. ":88"
        return base .. (state.tc_ms and ".888" or "")
    end
    local sample = time_sample(math.max(state.duration or 600, M.frame_number(ctx, "playback-time", 0) or 0))
    local tw = math.ceil(M.estimate_text_width(ctx, "-" .. sample, osc_styles.glass_time)) + 2
    if tw <= 2 then tw = 44 end

    local time_l, time_r = x0, x1
    local title_x, title_w = x0 + 40, inner_w - (show_shot and 124 or 80)
    if compact then
        time_l, time_r = x0 + 40, x1 - 40
        -- Reserve the times, their gutters and at least 100 units of seek track.
        title_w = math.min(128, time_r - time_l - 2 * tw - 36 - 100)
        show_title = show_title and title_w >= 3 * title_fs
        if show_title then time_l = time_l + title_w + 12 end
    end
    elements["title"].visible = show_title
    if show_title then
        lo = elem_mod.add_layout(ctx, "title")
        lo.geometry = { x = title_x, y = file_cy, an = 4, w = title_w, h = title_fs + 4 }
        lo.layer = 48
        lo.style = string.format("%s{\\clip(%f,%f,%f,%f)}", osc_styles.glass_title,
            title_x, py, title_x + title_w, file_cy + title_fs)
        state.title_max_w = title_w
    end

    elements["time_pos"].visible = true
    elements["time_end"].visible = true
    lo = elem_mod.add_layout(ctx, "time_pos")
    lo.geometry = { x = time_l, y = seek_cy, an = 4, w = tw, h = user_opts.time_font_size }
    lo.layer = 48
    lo.style = osc_styles.glass_time

    lo = elem_mod.add_layout(ctx, "time_end")
    lo.geometry = { x = time_r, y = seek_cy, an = 6, w = tw, h = user_opts.time_font_size }
    lo.layer = 48
    lo.style = osc_styles.glass_time_muted

    local sx0, sx1 = time_l + tw + 12, time_r - tw - 12
    local seek_w = math.max(10, sx1 - sx0)
    local seekbar_height_style = ctx.seekbar_height_style

    ne = elem_mod.new_element(ctx, "seekbarbg", "box")
    ne.visible = user_opts.nibbles_style ~= "gap"
    lo = elem_mod.add_layout(ctx, "seekbarbg")
    local seekbar_bg_h = seekbar_height_style.height
    lo.geometry = { x = sx0 + seek_w / 2, y = seek_cy, an = 5, w = seek_w, h = seekbar_bg_h }
    lo.layer = 15
    lo.style = osc_styles.seekbar_bg
    lo.box.radius = user_opts.slider_rounded_corners and seekbar_height_style.radius or 0
    lo.alpha[1] = 0xB4

    lo = elem_mod.add_layout(ctx, "seekbar")
    local seekbar_h = 18
    lo.geometry = { x = sx0 + seek_w / 2, y = seek_cy, an = 5, w = seek_w, h = seekbar_h }
    lo.layer = 49
    lo.style = osc_styles.seekbar_fg
    lo.slider.handle_color = user_opts.seek_handle_color
    lo.slider.handle_border = user_opts.seek_handle_border_color
    lo.slider.gap = (seekbar_h - seekbar_bg_h) / 2.0
    lo.slider.radius = user_opts.slider_rounded_corners and seekbar_height_style.radius or 0
    lo.slider.tooltip_an = 2

    if user_opts.persistent_progress or state.persistent_progress_toggle then
        lo = elem_mod.add_layout(ctx, "persistent_seekbar")
        lo.geometry = { x = W / 2, y = H, an = 5, w = W, h = user_opts.persistent_progress_height }
        lo.style = osc_styles.seekbar_fg
        lo.slider.gap = (seekbar_h - seekbar_bg_h) / 2.0
        lo.slider.tooltip_an = 0
    end

    -- Controls row: left auxiliaries | centered transport | right auxiliaries
    local audio_track = state.audio_track_count > 0
    local subtitle_track = state.sub_track_count > 0
    local have_pl = state.playlist_count > 1
    local nextprev = user_opts.track_nextprev_buttons
    local icon, transport = osc_styles.glass_icon, osc_styles.glass_transport

    local sound = audio_track and user_opts.volume_control
    local left = {
        { "vol_ctrl", btn, 96, icon, sound },
        { "volumebar", 82, 62, osc_styles.volumebar_fg, sound and W > 650 },
        { "volume_read", 50, 86, osc_styles.glass_speed, sound and W <= 650, 0 },
        { "speed", 50, 80, osc_styles.glass_speed, user_opts.speed_button, 8 },
    }
    local center = {
        { "playlist_prev", btn, 10, transport, nextprev and have_pl },
        { "jump_backward", btn, 92, transport, user_opts.jump_buttons },
        { "play_pause", btn, 100, osc_styles.glass_play, true },
        { "jump_forward", btn, 92, transport, user_opts.jump_buttons },
        { "playlist_next", btn, 10, transport, nextprev and have_pl },
    }
    local right = {
        { "audio_track", btn, 44, icon, W > 650 and (audio_track or subtitle_track) and user_opts.audio_tracks_button },
        { "enhance", btn, 33, icon, true },
        { "more", btn, 100, icon, true },
        { "fullscreen", btn, 32, icon, W > 455 and user_opts.fullscreen_button },
    }
    local groups = { left, center, right }
    local gaps = { 4, 4, 4 }
    center[1].pair, center[5].pair = "playlist", "playlist"
    center[2].pair, center[4].pair = "jump", "jump"

    for _, name in ipairs({ "chapter_prev", "chapter_next", "sub_track", "cache_info", "volumebar" }) do
        if elements[name] then elements[name].visible = false end
    end
    for gi, list in ipairs(groups) do
        for _, it in ipairs(list) do
            it.keep = (it[5] and elements[it[1]] ~= nil) and true or false
            it.gap = it[6] or gaps[gi]
        end
    end

    local function width(list)
        local sum, any = 0, false
        for _, it in ipairs(list) do
            if it.keep then sum = sum + it[2] + (any and it.gap or 0); any = true end
        end
        return sum
    end

    local row_x0, row_x1 = px + inset, px + panel_w - inset
    while true do
        local side_room = (row_x1 - row_x0 - width(center)) / 2 - 4
        local left_full, right_full = width(left) > side_room, width(right) > side_room
        if not left_full and not right_full then break end
        local victim
        for _, list in ipairs(groups) do
            if list == center or (list == left and left_full) or (list == right and right_full) then
                for _, it in ipairs(list) do
                    if it.keep and it[3] < 100 and (not victim or it[3] < victim[3]) then victim = it end
                end
            end
        end
        if not victim then break end
        victim.keep = false
        if victim[1] == "volumebar" then left[3].keep = true end
        if victim.pair then
            for _, list in ipairs(groups) do
                for _, it in ipairs(list) do
                    if it.pair == victim.pair then it.keep = false end
                end
            end
        end
    end

    state.inline_volume = left[2].keep
    if state.inline_volume then state.volume_expanded, state.volume_pinned = false, false end

    local function place(it, x)
        local name, w, _, style = it[1], it[2], it[3], it[4]
        lo = elem_mod.add_layout(ctx, name)
        if name == "cache_info" then
            lo.geometry = { x = x + 4, y = cy, an = 4, w = w - 8, h = user_opts.cache_info_font_size }
            lo.layer = 48
        else
            lo.geometry = { x = x + w / 2, y = cy, an = 5, w = w, h = btn }
        end
        lo.style = style
        local e = elements[name]
        e.hover_radius, e.hover_pad, e.hover_alpha = btn / 2, 0, 0xE6
        if name == "volumebar" then
            local bg = elem_mod.new_element(ctx, "volume_rail_bg", "box")
            local base = elem_mod.add_layout(ctx, bg.name)
            base.geometry = { x = x + w / 2, y = cy, an = 5, w = w, h = 6 }
            base.style, base.alpha[1], base.box.radius, base.layer = "{\\1c&HFFFFFF&}", 0x68, 3, 46
            lo.geometry.h = 18
            lo.style = "{\\1c&H" .. ctx.glass_look.accent_bgr .. "&}"
            lo.slider.gap, lo.slider.radius, lo.slider.handle_color = 6, 3, "#FFFFFF"
        elseif name == "play_pause" then
            local bg = elem_mod.new_element(ctx, "play_primary_bg", "box")
            local base = elem_mod.add_layout(ctx, bg.name)
            base.geometry = { x = x + w / 2, y = cy, an = 5, w = 40, h = 40 }
            base.layer, base.box.radius = 46, 20
            if ctx.glass_look.contrast then
                base.style = "{\\1c&H" .. ctx.glass_look.primary_btn_bgr .. "&}"
                lo.style = osc_styles.glass_play .. "{\\1c&H29211A&\\fs24}"
                e.hover_radius, e.hover_color, e.hover_pad, e.styledown = 20, "#1A2129", 0, false
            else
                -- Single clean translucent glass disc (exact 40x40 match with play_pause hover to prevent double circles)
                local rim_w = math.max(0.85, ctx.theme.glass_edge_width(ctx))
                base.style = string.format("{\\bord%g\\shad0\\blur0\\1c&HFFFFFF&\\3c&HFFFFFF&}", rim_w)
                base.alpha = { 0xC6, 255, 0x48, 255 }
                lo.style = osc_styles.glass_play .. "{\\bord0\\xshad0\\yshad1.0\\4c&H000000&\\4a&H38&\\1c&HFFFFFF&\\fs24}"
                e.hover_radius, e.hover_color, e.hover_alpha, e.hover_pad, e.styledown = 20, "#FFFFFF", 0xDC, 0, false
            end
            lo.button.hoverstyle = "{}"
            lo.geometry.w, lo.geometry.h = 40, 40
        elseif name == "cache_info" then
            e.hover_radius, e.hover_pad = 10, 4
        end
    end

    local visible_controls = {}
    local function lay(list, x)
        local any = false
        for _, it in ipairs(list) do
            if elements[it[1]] then elements[it[1]].visible = it.keep end
            if it.keep then
                visible_controls[#visible_controls + 1] = it[1]
                if any then x = x + it.gap end
                place(it, x)
                x = x + it[2]
                any = true
            end
        end
        return x
    end

    lay(left, row_x0)
    lay(center, px + panel_w / 2 - width(center) / 2)
    lay(right, row_x1 - width(right))
    state.deck_controls = table.concat(visible_controls, " ")

    -- Floating vertical Liquid Glass volume capsule above vol_ctrl
    state.volume_rect = nil
    state.volume_hover_rect = nil
    if left[1].keep and not state.inline_volume and state.volume_expanded and not menu then
        local vc = elements[left[3].keep and "volume_read" or "vol_ctrl"].layout.geometry
        local vw, vh = 48, 124
        local vx, vy = math.max(8, vc.x - vw / 2), math.max(8, py - 10 - vh)
        surface.glass_panel(ctx, "volume_popup", vx, vy, vw, vh, 24, "bottom")
        state.volume_rect = { x1 = vx, y1 = vy, x2 = vx + vw, y2 = vy + vh, r = 24 }
        state.volume_hover_rect = {
            x1 = math.min(vx - 4, vc.x - btn / 2 - 2),
            y1 = vy - 6,
            x2 = math.max(vx + vw + 4, vc.x + btn / 2 + 2),
            y2 = vc.y + btn / 2 + 6,
        }
        elem_mod.new_element(ctx, "volumebarbg", "box")
        lo = elem_mod.add_layout(ctx, "volumebarbg")
        lo.geometry = { x = vx + vw / 2, y = vy + vh / 2, an = 5, w = 6, h = 92 }
        lo.layer, lo.alpha[1] = 48, 0x68
        lo.style, lo.box.radius = "{\\1c&HFFFFFF&}", 3

        elements["volumebar"].visible = true
        lo = elem_mod.add_layout(ctx, "volumebar")
        lo.geometry = { x = vx + vw / 2, y = vy + vh / 2, an = 5, w = 32, h = 96 }
        lo.style = "{\\1c&H" .. (ctx.glass_look.accent_bgr or "FF8800") .. "&}"
        lo.layer = 49
        lo.slider.vertical = true
        lo.slider.handle_color = "#FFFFFF"
        lo.slider.gap, lo.slider.radius, lo.slider.tooltip_an = 13, 3, 2
        M.add_area(ctx, "input", vx, vy, vx + vw, py + panel_h)
        osc_param.areas.showhide[1].y1 = vy - 8
    end
end
