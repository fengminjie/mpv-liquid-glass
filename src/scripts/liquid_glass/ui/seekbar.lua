-- Seekbar, volume slider, chapter nibbles, cache ranges, A-B loop, and persistent progress rendering.
local seekbar = {}
local slider = require("ui.slider")

local assdraw = require("mp.assdraw")

function seekbar.get_chapter(ctx, possec)
    local cl = ctx.state.chapter_list
    for n = #cl, 1, -1 do
        if possec >= cl[n].time then
            return cl[n]
        end
    end
end

function seekbar.get_handle_pos(ctx, element, pos)
    local M = ctx.math
    pos = pos or element.slider.posF()
    if not pos then return 0, 0, 0, false end

    local geo = element.layout.geometry
    local handle_x = M.get_slider_ele_pos_for(element, pos)
    local width, height = slider.handle_size(ctx, element)
    if element.name ~= "seekbar" then
        return handle_x, width / 2, height / 2, element.state.mbtnleft
    end
    if width == 0 or not element.enabled then return handle_x, 0, 0, false end
    local radius = width / 2
    local center_y = (element.hitbox.y1 + element.hitbox.y2) / 2
    local cx = element.hitbox.x1 + handle_x
    local is_active = element.state.mbtnleft or M.mouse_hit_coords(ctx, cx - radius, center_y - radius, cx + radius, center_y + radius)
    if is_active then
        radius = M.limit_range(0, geo.w / 2, radius * ctx.user_opts.slider_hover_size / 100)
        handle_x = M.limit_range(radius, geo.w - radius, handle_x)
    end
    return handle_x, radius, radius, is_active
end

function seekbar.begin_draw_layer(ctx, element, elem_ass, color, anim_override)
    local M = ctx.math
    elem_ass:draw_stop()
    elem_ass:merge(element.style_ass)
    M.ass_append_alpha(ctx, elem_ass, element.layout.alpha, 0, nil, anim_override)
    elem_ass:append("{\\blur0\\bord0\\1c&H" .. M.osc_color_convert(color) .. "&}")
    elem_ass:merge(element.static_ass)
end

function seekbar.draw_handle(ctx, element, elem_ass, along, half_w, half_h, anim_override, is_active)
    if half_w <= 0 then return end
    local lo = element.layout.slider
    local geo = element.layout.geometry
    local cx = lo.vertical and geo.w / 2 or along
    local cy = lo.vertical and along or geo.h / 2
    local opts = ctx.user_opts
    local border = is_active and opts.seek_handle_border_hover_size or opts.seek_handle_border_size
    if lo.handle_border and lo.handle_border ~= "" and lo.handle_border ~= "disable" and border > 0 then
        seekbar.begin_draw_layer(ctx, element, elem_ass, lo.handle_border, anim_override)
        slider.thumb_path(elem_ass, cx, cy, half_w, half_h)
        half_w, half_h = half_w * (1 - border), half_h * (1 - border)
    end
    local face = lo.handle_color or opts.side_buttons_color
    seekbar.begin_draw_layer(ctx, element, elem_ass, face, anim_override)
    slider.thumb_path(elem_ass, cx, cy, half_w, half_h)
    if half_w > half_h and face == "#FFFFFF" and half_h > 1 then
        seekbar.begin_draw_layer(ctx, element, elem_ass, "#E7E9EC", anim_override)
        slider.thumb_path(elem_ass, cx, cy, half_w - 1, half_h - 1)
    end
end

local function is_drawn_marker(ctx, n, marker)
    if n > 1 then return true end
    local duration = ctx.state.duration or 0
    return duration > 0 and (marker / 100 * duration) >= 1
end

local function collect_gap_cuts(ctx, element)
    local M = ctx.math
    local cuts = {}
    if element.slider.markerF then
        for n, marker in ipairs(element.slider.markerF()) do
            if is_drawn_marker(ctx, n, marker) and marker >= element.slider.min.value and marker <= element.slider.max.value then
                cuts[#cuts + 1] = M.get_slider_ele_pos_for(element, marker)
            end
        end
        table.sort(cuts)
    end
    return cuts
end

local function draw_gap_segments(ctx, elem_ass, element, gap_half, x_max, slider_lo, elem_geo, radius)
    gap_half = gap_half or 1.5
    local cuts = collect_gap_cuts(ctx, element)
    for _, cut in ipairs(cuts) do
        if x_max > cut - gap_half and x_max < cut + gap_half then
            x_max = cut - gap_half
            break
        end
    end
    local seg_start = 0
    for _, cut in ipairs(cuts) do
        if cut >= x_max then break end
        local seg_end = cut - gap_half
        if seg_end > seg_start then
            elem_ass:round_rect_cw(seg_start, slider_lo.gap, seg_end, elem_geo.h - slider_lo.gap,
                (seg_start == 0) and radius or 0, 0)
        end
        seg_start = cut + gap_half
    end
    if x_max > seg_start then
        elem_ass:round_rect_cw(seg_start, slider_lo.gap, x_max, elem_geo.h - slider_lo.gap,
            (seg_start == 0) and radius or 0, (x_max == elem_geo.w) and radius or 0)
    end
end

function seekbar.draw_ranges(ctx, element, elem_ass, xp, rh, override_alpha, inverse)
    local M = ctx.math
    local user_opts = ctx.user_opts
    local handle = xp and rh and rh > 0
    xp = xp or 0
    rh = rh or 0
    local slider_lo = element.layout.slider
    local elem_geo = element.layout.geometry
    local seekRanges = element.slider.seekRangesF()
    if not seekRanges then return end

    elem_ass:draw_stop()
    elem_ass:merge(element.style_ass)
    M.ass_append_alpha(ctx, elem_ass, element.layout.alpha, override_alpha or user_opts.seekrangealpha, inverse)
    elem_ass:append("{\\1c&H" .. M.osc_color_convert(user_opts.seekbar_cache_color) .. "&}")
    elem_ass:merge(element.static_ass)

    local radius = slider_lo.radius
    local gap_half = 1.5
    local cuts = (slider_lo.nibbles_style == "gap" and element.name == "seekbar") and collect_gap_cuts(ctx, element) or {}

    for _, range in pairs(seekRanges) do
        local pstart = math.max(xp, M.get_slider_ele_pos_for(element, range["start"]) - slider_lo.gap)
        local pend = math.min(elem_geo.w, M.get_slider_ele_pos_for(element, range["end"]) + slider_lo.gap)

        local r_left = pstart < element.slider.min.ele_pos and radius or 0
        local r_right = pend > element.slider.max.ele_pos and radius or 0

        local seg_start = pstart
        for _, cut in ipairs(cuts) do
            local gap_l, gap_r = cut - gap_half, cut + gap_half
            if gap_r > pstart and gap_l < pend then
                local sl, sr = seg_start, math.min(gap_l, pend)
                if handle and (sl < xp + rh and sr > xp - rh) then
                    if sl < xp - rh then elem_ass:round_rect_cw(sl, slider_lo.gap, xp - rh, elem_geo.h - slider_lo.gap, sl == pstart and r_left or 0, 0) end
                    if xp + rh < sr then elem_ass:round_rect_cw(xp + rh, slider_lo.gap, sr, elem_geo.h - slider_lo.gap, 0, 0) end
                elseif sr > sl then
                    elem_ass:round_rect_cw(sl, slider_lo.gap, sr, elem_geo.h - slider_lo.gap, sl == pstart and r_left or 0, 0)
                end
                seg_start = math.max(gap_r, pstart)
            end
        end
        local sl, sr = seg_start, pend
        local rl = (sl == pstart) and r_left or 0
        if handle and (sl < xp + rh and sr > xp - rh) then
            if sl < xp - rh then elem_ass:round_rect_cw(sl, slider_lo.gap, xp - rh, elem_geo.h - slider_lo.gap, rl, 0) end
            if xp + rh < sr then elem_ass:round_rect_cw(xp + rh, slider_lo.gap, sr, elem_geo.h - slider_lo.gap, 0, r_right) end
        else
            if sr > sl then elem_ass:round_rect_cw(sl, slider_lo.gap, sr, elem_geo.h - slider_lo.gap, rl, r_right) end
        end
    end
end

function seekbar.draw_ab_loop_range(ctx, element, elem_ass)
    if element.name ~= "seekbar" then return end
    local M = ctx.math
    local duration = ctx.state.duration
    if not duration or duration <= 0 then return end
    local ab_a = M.frame_number(ctx, "ab-loop-a")
    if not ab_a then return end
    local ab_b = M.frame_number(ctx, "ab-loop-b")
    local loop_start = ab_a
    local loop_end = ab_b or duration
    if loop_start > loop_end then
        loop_start, loop_end = loop_end, loop_start
    end
    loop_start = math.max(0, math.min(duration, loop_start))
    loop_end = math.max(0, math.min(duration, loop_end))
    local slider_lo = element.layout.slider
    local elem_geo = element.layout.geometry
    local ax = M.get_slider_ele_pos_for(element, loop_start / duration * 100)
    local bx = M.get_slider_ele_pos_for(element, loop_end / duration * 100)
    if ax >= bx then return end
    seekbar.begin_draw_layer(ctx, element, elem_ass, ctx.user_opts.ab_loop_color)
    elem_ass:rect_cw(ax, slider_lo.gap, bx, elem_geo.h - slider_lo.gap)
end

function seekbar.draw_nibbles(ctx, element, elem_ass)
    local M = ctx.math
    local user_opts = ctx.user_opts
    local state = ctx.state
    local slider_lo = element.layout.slider
    local elem_geo = element.layout.geometry

    if element.slider.markerF == nil or slider_lo.gap <= 0 then
        return
    end

    if slider_lo.nibbles_style == "gap" and element.name == "seekbar" then
        local radius = slider_lo.radius
        local bg_alpha = 128
        elem_ass:draw_stop()
        elem_ass:merge(element.style_ass)
        M.ass_append_alpha(ctx, elem_ass, element.layout.alpha, bg_alpha)
        elem_ass:append("{\\blur0\\bord0\\1c&H" .. M.osc_color_convert(user_opts.seekbarbg_color) .. "&}")
        elem_ass:merge(element.static_ass)
        draw_gap_segments(ctx, elem_ass, element, 1.5, elem_geo.w, slider_lo, elem_geo, radius)
        return
    end

    local markers = element.slider.markerF()
    if #markers == 0 then return end
    local current_chapter = state.chapter or -1

    local function draw_nibble(ass, s)
        if slider_lo.gap >= 5 then
            local bar_h = 3
            if slider_lo.nibbles_top then
                if slider_lo.nibbles_style == "triangle" then
                    ass:move_to(s - 3, slider_lo.gap - 5)
                    ass:line_to(s + 3, slider_lo.gap - 5)
                    ass:line_to(s, slider_lo.gap - 1)
                elseif slider_lo.nibbles_style == "bar" then
                    ass:rect_cw(s - 1, slider_lo.gap - bar_h, s + 1, slider_lo.gap)
                else
                    ass:rect_cw(s - 1, slider_lo.gap - bar_h, s + 1, elem_geo.h - slider_lo.gap)
                end
            end
            if slider_lo.nibbles_bottom then
                if slider_lo.nibbles_style == "triangle" then
                    ass:move_to(s - 3, elem_geo.h - slider_lo.gap + 5)
                    ass:line_to(s, elem_geo.h - slider_lo.gap + 1)
                    ass:line_to(s + 3, elem_geo.h - slider_lo.gap + 5)
                elseif slider_lo.nibbles_style == "bar" then
                    ass:rect_cw(s - 1, elem_geo.h - slider_lo.gap, s + 1, elem_geo.h - slider_lo.gap + bar_h)
                else
                    ass:rect_cw(s - 1, slider_lo.gap, s + 1, elem_geo.h - slider_lo.gap + bar_h)
                end
            end
        else
            if slider_lo.nibbles_top then
                ass:rect_cw(s - 1, 0, s + 1, slider_lo.gap)
            end
            if slider_lo.nibbles_bottom then
                ass:rect_cw(s - 1, elem_geo.h - slider_lo.gap, s + 1, elem_geo.h)
            end
        end
    end

    local has_non_current = false
    for n, marker in ipairs(markers) do
        if is_drawn_marker(ctx, n, marker) and (n - 1) ~= current_chapter and marker >= element.slider.min.value and marker <= element.slider.max.value then
            if not has_non_current then
                seekbar.begin_draw_layer(ctx, element, elem_ass, user_opts.nibble_color)
                has_non_current = true
            end
            draw_nibble(elem_ass, M.get_slider_ele_pos_for(element, marker))
        end
    end

    if current_chapter >= 0 and current_chapter < #markers then
        local marker = markers[current_chapter + 1]
        if is_drawn_marker(ctx, current_chapter + 1, marker) and marker >= element.slider.min.value and marker <= element.slider.max.value then
            seekbar.begin_draw_layer(ctx, element, elem_ass, user_opts.nibble_current_color)
            draw_nibble(elem_ass, M.get_slider_ele_pos_for(element, marker))
        end
    end
end

function seekbar.draw_progress(ctx, element, elem_ass)
    local M = ctx.math
    local pos = element.slider.posF()
    if not pos then return end
    local xp = M.get_slider_ele_pos_for(element, pos)
    local slider_lo = element.layout.slider
    local elem_geo = element.layout.geometry
    local radius = slider_lo.radius

    if slider_lo.vertical then
        local bot = elem_geo.h - 2
        if xp < bot then
            elem_ass:round_rect_cw(slider_lo.gap, xp, elem_geo.w - slider_lo.gap, bot, radius)
        end
    elseif slider_lo.nibbles_style == "gap" and element.name == "seekbar" then
        draw_gap_segments(ctx, elem_ass, element, 1.5, xp, slider_lo, elem_geo, radius)
    else
        elem_ass:round_rect_cw(0, slider_lo.gap, xp, elem_geo.h - slider_lo.gap, radius)
    end
end

function seekbar.build_cache_seek_ranges(ctx)
    local state = ctx.state
    if not ctx.user_opts.seekrange or not (state.demuxer_cache_state and #state.demuxer_cache_state["seekable-ranges"] > 0) then
        return nil
    end
    if not state.duration then return nil end
    local nranges = {}
    for _, range in ipairs(state.demuxer_cache_state["seekable-ranges"]) do
        nranges[#nranges + 1] = {
            ["start"] = 100 * range["start"] / state.duration,
            ["end"]   = 100 * range["end"]   / state.duration,
        }
    end
    return nranges
end

function seekbar.render_persistent_progress(ctx, master_ass)
    local state = ctx.state
    local M = ctx.math
    local element = state.persistent_seekbar_element
    if not element or not element.layout then return end
    local style_ass = assdraw.ass_new()
    style_ass:merge(element.style_ass)
    if state.animation or not state.osc_visible then
        M.ass_append_alpha(ctx, style_ass, element.layout.alpha, 0, true)

        local elem_ass = assdraw.ass_new()
        elem_ass:merge(style_ass)
        elem_ass:merge(element.static_ass)

        local pos = element.slider.posF and element.slider.posF()
        local xp = pos and M.get_slider_ele_pos_for(element, pos) or 0

        seekbar.draw_progress(ctx, element, elem_ass)

        if ctx.user_opts.persistent_buffer then
            seekbar.draw_ranges(ctx, element, elem_ass, xp, 0, nil, true)
        end

        elem_ass:draw_stop()
        master_ass:merge(elem_ass)
    end
end

return seekbar
