-- Keyboard navigation for the home and playback controls. Tab remains the panel shortcut.
local focus = {}
local order = {
    "home_open", "home_online", "home_recent", "file_menu", "screenshot", "file_playlist", "seekbar", "time_end",
    "vol_ctrl", "volume_read", "volumebar", "speed", "playlist_prev", "jump_backward", "play_pause", "jump_forward",
    "playlist_next", "audio_track", "enhance", "more", "zoom_out_icon", "zoom_control", "zoom_in_icon",
    "playlist", "download", "ontop", "info", "fullscreen",
}
local keys = {"LEFT", "RIGHT", "UP", "DOWN", "HOME", "END", "ENTER", "SPACE", "ESC"}

local function controls(ctx)
    local list, by_name = {}, {}
    for _, e in ipairs(ctx.elements) do
        if e.visible and e.enabled and e.hitbox and e.eventresponder then by_name[e.name] = e end
    end
    for _, name in ipairs(order) do
        if by_name[name] then list[#list + 1] = by_name[name] end
    end
    return list, by_name
end

function focus.leave(ctx)
    if not ctx.state.deck_focus then return end
    ctx.state.deck_focus, ctx.state.deck_focus_visible = nil, false
    for _, key in ipairs(keys) do ctx.mp.remove_key_binding("glass-focus-" .. key) end
    ctx.events.request_tick()
end

function focus.restore(ctx)
    local s = ctx.state
    if not s.deck_focus or ctx.menu_state.active or s.online_form then return end
    local list, by_name = controls(ctx)
    if by_name[s.deck_focus] then return end
    local sound = s.deck_focus == "volumebar" or s.deck_focus == "volume_read"
    local target = (sound and (by_name.volume_read or by_name.volumebar)) or by_name.more or list[1]
    if target then s.deck_focus = target.name else focus.leave(ctx) end
end

function focus.enter(ctx, target, show_ring)
    local s, mp = ctx.state, ctx.mp
    if ctx.menu_state.active or s.online_form then return end
    local function respond(key)
        if ctx.menu_state.active or s.online_form then return end
        s.deck_focus_visible = true
        if key == "ESC" then
            if s.volume_pinned then
                s.volume_pinned, s.volume_expanded, s.deck_focus = false, false, "volume_read"
                ctx.events.request_init()
            else focus.leave(ctx) end
            return
        end
        local list, by_name = controls(ctx)
        local e = by_name[s.deck_focus]
        if not e then focus.restore(ctx); return end
        local direction = (key == "LEFT" or key == "UP") and -1 or 1
        local vertical = e.type == "slider" and e.layout.slider.vertical
        local axis_key = vertical and (key == "UP" or key == "DOWN") or (not vertical and (key == "LEFT" or key == "RIGHT"))
        if key == "ENTER" or key == "SPACE" then
            local action = e.eventresponder.mbtn_left_up
            if e.type == "button" and action then action(e, "keyboard") end
        elseif e.type == "slider" and (axis_key or key == "HOME" or key == "END") then
            if vertical then direction = key == "UP" and 1 or -1 end
            local dock = e.name == "seekbar"
            local prop = dock and "time-pos" or (e.name == "volumebar" and "volume" or "video-zoom")
            local lo = dock and 0 or e.slider.min.value
            local hi = dock and (s.duration or 0) or e.slider.max.value
            if prop == "volume" then hi = mp.get_property_number("volume-max", 100) end
            local step = dock and 5 or (prop == "volume" and 1 or 0.05)
            local current = mp.get_property_number(prop, lo)
            local v = key == "HOME" and lo or key == "END" and hi or current + direction * step
            v = math.max(lo, math.min(hi, v))
            if dock then mp.commandv("seek", v, "absolute+exact") else mp.set_property_number(prop, v) end
        elseif key ~= "HOME" and key ~= "END" then
            for i, item in ipairs(list) do
                if item == e then s.deck_focus = list[(i - 1 + direction) % #list + 1].name; break end
            end
        end
        ctx.events.request_tick()
    end
    s.deck_focus = target or (s.home_visible and "home_open" or "play_pause")
    s.deck_focus_visible = show_ring ~= false
    for _, key in ipairs(keys) do
        mp.add_forced_key_binding(key, "glass-focus-" .. key, function() respond(key) end,
            {repeatable = key ~= "ENTER" and key ~= "SPACE" and key ~= "ESC"})
    end
    ctx.events.show_osc()
    ctx.events.request_tick()
end

return focus
