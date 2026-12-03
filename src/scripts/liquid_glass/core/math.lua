-- Pure math, geometry, animation curves, hit-testing, and text-measurement helpers.
local M = {}

function M.contains(list, item)
    local t
    if type(list) == "table" then
        t = list
    else
        t = {}
        for str in string.gmatch(tostring(list or ""), "([^,]+)") do
            t[#t + 1] = str:match("^%s*(.-)%s*$")
        end
    end
    for _, v in ipairs(t) do
        if v == item then return true end
    end
    return false
end

function M.osc_color_convert(color)
    if type(color) ~= "string" or #color < 7 then return "FFFFFF" end
    return color:sub(6, 7) .. color:sub(4, 5) .. color:sub(2, 3)
end

function M.get_virt_scale_factor(ctx)
    local d = ctx.state.osd_dimensions
    if not d or d.w == 0 or d.h == 0 then
        return 0, 0
    end
    return ctx.osc_param.playresx / d.w, ctx.osc_param.playresy / d.h
end

function M.recently_touched(ctx)
    local t = ctx.state.touchtime
    if t == nil then return false end
    return t + 1 >= ctx.mp.get_time()
end

function M.frame_mouse_pos(ctx)
    local fc = ctx.frame_cache
    if not fc then return ctx.mp.get_mouse_pos() end
    if not fc.mouse_x then
        fc.mouse_x, fc.mouse_y = ctx.mp.get_mouse_pos()
    end
    return fc.mouse_x, fc.mouse_y
end

function M.frame_number(ctx, name, default)
    local fc = ctx.frame_cache
    local v
    if fc then
        v = fc[name]
        if v == nil then
            v = ctx.mp.get_property_number(name)
            fc[name] = (v == nil) and false or v
        end
        if v == false then v = nil end
    else
        v = ctx.mp.get_property_number(name)
    end
    if v == nil then return default end
    return v
end

function M.get_virt_mouse_pos(ctx)
    local state = ctx.state
    if M.recently_touched(ctx) then
        local sx, sy = M.get_virt_scale_factor(ctx)
        return state.last_touchX * sx, state.last_touchY * sy
    elseif state.mouse_in_window then
        local sx, sy = M.get_virt_scale_factor(ctx)
        local x, y = M.frame_mouse_pos(ctx)
        return x * sx, y * sy
    else
        return -1, -1
    end
end

function M.set_virt_mouse_area(ctx, x0, y0, x1, y1, name)
    local sx, sy = M.get_virt_scale_factor(ctx)
    if sx == 0 or sy == 0 then
        ctx.mp.set_mouse_area(0, 0, 0, 0, name)
        return
    end
    ctx.mp.set_mouse_area(x0 / sx, y0 / sy, x1 / sx, y1 / sy, name)
end

function M.scale_value(x0, x1, y0, y1, val)
    local m = (y1 - y0) / (x1 - x0)
    local b = y0 - (m * x0)
    return (m * val) + b
end

function M.get_align(align, frame, obj, margin)
    return (frame / 2) + (((frame / 2) - margin - (obj / 2)) * align)
end

local text_measure_osd = nil

function M.estimate_text_width(ctx, text, style)
    if text == nil then return 0 end
    text = tostring(text)
    if #text == 0 then return 0 end

    if not text_measure_osd and ctx.mp.create_osd_overlay then
        text_measure_osd = ctx.mp.create_osd_overlay("ass-events")
        if text_measure_osd then
            text_measure_osd.hidden = true
            text_measure_osd.compute_bounds = true
        end
    end

    local measure_text = text:gsub("%d", "0")
    local cache_key = measure_text .. (style or "")
    local width = 0

    if ctx.text_width_cache[cache_key] then
        return ctx.text_width_cache[cache_key]
    end

    if text_measure_osd and text_measure_osd.update then
        text_measure_osd.res_x = ctx.osc_param.playresx
        text_measure_osd.res_y = ctx.osc_param.playresy
        text_measure_osd.data = (style or "") .. "{\\an7\\pos(0,0)}" .. measure_text

        local bounds = text_measure_osd:update()
        if bounds and bounds.x1 and bounds.x0 then
            local fs = tonumber((style or ""):match("\\fs(%d+%.?%d*)")) or 16
            local bearing_correction = fs * 0.08 * 2
            width = math.max(0, (bounds.x1 - bounds.x0) - bearing_correction)
        end
    end

    ctx.text_width_cache[cache_key] = width
    return width
end

function M.get_time_codes_width(ctx)
    local state = ctx.state
    local user_opts = ctx.user_opts
    local dur = state.duration or 0
    local rt_sec = state.tc_left_rem and M.frame_number(ctx, "playtime-remaining", 0) or M.frame_number(ctx, "playback-time", 0)

    local function time_fmt(s)
        local has_h = (s >= 3600) or user_opts.time_format == "fixed"
        local base = has_h and (s >= 36000 and "88" or "8") .. ":88:88" or (s >= 600 and "88" or "8") .. ":88"
        return base .. (state.tc_ms and ".888" or "")
    end

    local prefix = state.tc_left_rem and (user_opts.unicodeminus and ctx.UNICODE_MINUS or "-") or ""
    local w = M.estimate_text_width(ctx, prefix .. time_fmt(rt_sec) .. " / " .. time_fmt(dur), ctx.osc_styles.time)
    return w ~= 0 and w or 120 + (state.tc_ms and 40 or 0)
end

function M.get_hitbox_coords(x, y, an, w, h)
    local alignments = {
        [1] = function() return x, y - h, x + w, y end,
        [2] = function() return x - (w / 2), y - h, x + (w / 2), y end,
        [3] = function() return x - w, y - h, x, y end,
        [4] = function() return x, y - (h / 2), x + w, y + (h / 2) end,
        [5] = function() return x - (w / 2), y - (h / 2), x + (w / 2), y + (h / 2) end,
        [6] = function() return x - w, y - (h / 2), x, y + (h / 2) end,
        [7] = function() return x, y, x + w, y + h end,
        [8] = function() return x - (w / 2), y, x + (w / 2), y + h end,
        [9] = function() return x - w, y, x, y + h end,
    }
    return alignments[an]()
end

function M.get_element_hitbox(element)
    return element.hitbox.x1, element.hitbox.y1, element.hitbox.x2, element.hitbox.y2
end

function M.mouse_hit_coords(ctx, bX1, bY1, bX2, bY2)
    local mX, mY = M.get_virt_mouse_pos(ctx)
    return (mX >= bX1 and mX <= bX2 and mY >= bY1 and mY <= bY2)
end

function M.mouse_hit(ctx, element)
    return M.mouse_hit_coords(ctx, M.get_element_hitbox(element))
end

function M.mouse_in_area(ctx, names)
    if type(names) == "string" then names = {names} end
    for _, name in ipairs(names) do
        for _, cords in ipairs(ctx.osc_param.areas[name] or {}) do
            if M.mouse_hit_coords(ctx, cords.x1, cords.y1, cords.x2, cords.y2) then
                return true
            end
        end
    end
    return false
end

function M.limit_range(min, max, val)
    return math.max(min, math.min(max, val))
end

function M.get_slider_ele_pos_for(element, val)
    local ele_pos = M.scale_value(
        element.slider.min.value, element.slider.max.value,
        element.slider.min.ele_pos, element.slider.max.ele_pos,
        val
    )
    local lo_p, hi_p = element.slider.min.ele_pos, element.slider.max.ele_pos
    if lo_p > hi_p then lo_p, hi_p = hi_p, lo_p end
    return M.limit_range(lo_p, hi_p, ele_pos)
end

function M.get_slider_value_at(element, glob_pos)
    if element then
        local val = M.scale_value(
            element.slider.min.glob_pos, element.slider.max.glob_pos,
            element.slider.min.value, element.slider.max.value,
            glob_pos
        )
        return M.limit_range(element.slider.min.value, element.slider.max.value, val)
    end
    return 0
end

function M.get_slider_value(ctx, element)
    local mx, my = M.get_virt_mouse_pos(ctx)
    local is_vert = element and element.layout and element.layout.slider and element.layout.slider.vertical
    local along = is_vert and my or mx
    local d = ctx.state.control_drag
    if d and d.element == element and d.grab_offset then along = along - d.grab_offset end
    return M.get_slider_value_at(element, along)
end

function M.mult_alpha(alphaA, alphaB)
    return math.floor(255 - (((1 - (alphaA / 255)) * (1 - (alphaB / 255))) * 255) + 0.5)
end

function M.ease_out(p)
    p = math.max(0, math.min(1, p))
    return 1 - (1 - p) ^ 3
end

function M.spring(t)
    if t <= 0 then return 0 end
    if t >= 0.6 then return 1 end
    local w, z = 17.32, 0.693
    local wd = w * math.sqrt(1 - z * z)
    return 1 - math.exp(-z * w * t) * (math.cos(wd * t) + (z * w / wd) * math.sin(wd * t))
end

function M.add_area(ctx, name, x1, y1, x2, y2)
    if ctx.osc_param.areas[name] == nil then
        ctx.osc_param.areas[name] = {}
    end
    table.insert(ctx.osc_param.areas[name], { x1 = x1, y1 = y1, x2 = x2, y2 = y2 })
end

function M.ass_append_alpha(ctx, ass, alpha, modifier, inverse, anim_override)
    local ar = {}
    for ai, av in ipairs(alpha) do
        av = M.mult_alpha(av, modifier)
        local animpos = anim_override or ctx.state.animation
        if animpos then
            if inverse then animpos = 255 - animpos end
            av = M.mult_alpha(av, animpos)
        end
        ar[ai] = av
    end
    ass:append(string.format("{\\1a&H%X&\\2a&H%X&\\3a&H%X&\\4a&H%X&}", ar[1], ar[2], ar[3], ar[4]))
end

function M.opacity_alpha(percent)
    return math.floor(255 - math.max(0, math.min(100, percent)) * 2.55 + 0.5)
end

function M.format_time(ctx, seconds)
    if not seconds then return "--:--" end
    local hours = math.floor(seconds / 3600)
    local minutes = math.floor((seconds % 3600) / 60)
    local secs = math.floor(seconds % 60)
    local show_hours = hours > 0 or ctx.user_opts.time_format == "fixed"

    if ctx.state.tc_ms then
        local ms = math.floor((seconds % 1) * 1000)
        if show_hours then
            return string.format("%d:%02d:%02d.%03d", hours, minutes, secs, ms)
        else
            return string.format("%d:%02d.%03d", minutes, secs, ms)
        end
    else
        if show_hours then
            return string.format("%d:%02d:%02d", hours, minutes, secs)
        else
            return string.format("%d:%02d", minutes, secs)
        end
    end
end

return M
