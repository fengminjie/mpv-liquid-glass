-- Position, snapping and keyboard stepping for ordered native controls.
local slider = {thumb_width = 30, thumb_height = 16, track_height = 6, dot_diameter = 10}

function slider.thumb_path(ass, cx, cy, half_width, half_height)
    ass:round_rect_cw(cx - half_width, cy - half_height, cx + half_width, cy + half_height, half_height)
end

function slider.handle_size(ctx, element)
    local available = math.max(0, element.layout.geometry.w - 1)
    if element.name == "seekbar" then
        local diameter = math.min(available, slider.dot_diameter * ctx.user_opts.seek_handle_size / 0.8)
        return diameter, diameter
    elseif element.name == "volumebar" then
        local diameter = math.min(available, slider.dot_diameter)
        return diameter, diameter
    end
    local width = math.min(available, slider.thumb_width)
    return width, width * slider.thumb_height / slider.thumb_width
end

local function clamp(x, low, high)
    return math.max(low, math.min(high, x))
end

function slider.fraction(s, value)
    local v = clamp(value, s.min, s.max)
    local stops = s.stops
    if not stops then return (v - s.min) / (s.max - s.min) end
    for i = 2, #stops do
        if v <= stops[i] then
            return (i - 2 + (v - stops[i-1]) / (stops[i] - stops[i-1])) / (#stops - 1)
        end
    end
    return 1
end

function slider.at(s, fraction)
    local f = clamp(fraction, 0, 1)
    if s.stops then return s.stops[1 + math.floor(f * (#s.stops - 1) + 0.5)] end
    local step = s.step or 1
    local v = s.min + step * math.floor(f * (s.max - s.min) / step + 0.5)
    return clamp(tonumber(string.format("%.8f", v)), s.min, s.max)
end

function slider.next(s, dir, count)
    local v, stops = s.value, s.stops
    if stops then
        local i = dir > 0 and 1 or #stops
        while stops[i] and dir * (stops[i] - v) <= 0.000001 do i = i + dir end
        return stops[clamp(i + dir * (count - 1), 1, #stops)]
    end
    local step = s.step or 1
    local pos = (v - s.min) / step
    local slot = dir > 0 and math.floor(pos + 0.000001) or math.ceil(pos - 0.000001)
    return slider.at(s, (slot + dir * count) * step / (s.max - s.min))
end

return slider
