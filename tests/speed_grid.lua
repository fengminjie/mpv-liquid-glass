-- Exercise the responsive deck and speed picker through mpv's real input bindings.
local mp = require("mp")
local utils = require("mp.utils")
local tests_dir = debug.getinfo(1, "S").source:match("^@?(.*[/\\])") or ""
local timer = dofile(tests_dir .. "support/harness.lua").attach_timer(mp)
local report = { assertions = {}, failures = {}, views = {} }
local task

local function check(name, ok)
    table.insert(report.assertions, { name = name, ok = ok == true })
    if not ok then table.insert(report.failures, name) end
end

local function finish()
    report.status = #report.failures == 0 and "ok" or "fail"
    report.timings = timer:export()
    local f = assert(io.open(mp.get_opt("test_out"), "w"))
    f:write(utils.format_json(report))
    f:close()
    mp.commandv("quit")
end

local function resume()
    local ok, err = coroutine.resume(task)
    if not ok then
        table.insert(report.failures, tostring(err))
        finish()
    end
end

local function wait(seconds)
    mp.add_timeout(seconds, resume)
    coroutine.yield()
end

local function snapshot()
    mp.commandv("script-message-to", "liquid_glass", "test-snapshot")
    wait(0.07)
    return mp.get_property_native("user-data/liquid-glass/test")
end

local function until_view(predicate)
    local deadline = mp.get_time() + 5
    repeat
        local s = snapshot()
        if s and predicate(s) then return s end
    until mp.get_time() > deadline
    error("Timed out waiting for the requested view", 2)
end

local function pointer(s, x, y, click)
    mp.commandv("mouse", math.floor(x * s.osd.w / s.osd.playresx + 0.5),
        math.floor(y * s.osd.h / s.osd.playresy + 0.5))
    wait(0.06)
    if click then
        mp.commandv("keydown", "MBTN_LEFT")
        wait(0.04)
        mp.commandv("keyup", "MBTN_LEFT")
        wait(0.12)
    end
end

local function point_at(s, r, click)
    pointer(s, (r.x1 + r.x2) / 2, (r.y1 + r.y2) / 2, click)
end

local function key(name)
    mp.commandv("keypress", name)
    wait(0.09)
end

local function capture(name)
    timer:capture(name)
end

local function show_deck()
    mp.commandv("script-message-to", "liquid_glass", "osc-show")
    return until_view(function(s) return s.osc_visible and s.elements.speed and not s.menu end)
end

local function open_speed()
    local s = show_deck()
    point_at(s, s.elements.speed.hitbox, true)
    return until_view(function(v) return v.menu and v.menu.kind == "speed" end)
end

local function row_value(s)
    return s.menu.items[1].slider.value
end

local function rail_point(s, fraction)
    local track = assert(s.menu.items[1].track)
    pointer(s, track.x1 + (track.x2 - track.x1) * fraction, (track.y1 + track.y2) / 2)
end

local function fs(style)
    return tonumber(style:match(".*\\fs([%d.]+)"))
end

local function verify_timeline(s)
    local rail = s.elements.seekbar.hitbox
    mp.commandv("seek", 45, "absolute-percent+exact")
    pointer(s, (rail.x1 + rail.x2) / 2, s.panel_rect.y1 - 30)
    s = until_view(function(v) return v.elements.seekbar and v.elements.seekbar.thumb
        and mp.get_property_number("percent-pos") and not mp.get_property_bool("seeking") end)
    local dot = s.elements.seekbar.thumb
    check("timeline_round_marker_visible_at_rest", dot.w == 10 and dot.h == 10)
    local volume = s.elements.volumebar and s.elements.volumebar.thumb
    if s.inline_volume then check("inline_volume_round_marker", volume and volume.w == 10 and volume.h == 10) end
    report.views.timeline = {osd = s.osd, panel = s.panel_rect, rail = rail, dot = dot, volume = volume}
    capture("timeline-and-controls")

    local original, before = mp.get_property_number("percent-pos"), s.calls.seek
    pointer(s, dot.x + 3, dot.y)
    mp.commandv("keydown", "MBTN_LEFT")
    s = until_view(function(v) return v.seek_preview ~= nil end)
    check("grabbing_dot_off_centre_keeps_time", math.abs(s.seek_preview - original) < 0.05)
    key("ESC")
    mp.commandv("keyup", "MBTN_LEFT")

    pointer(s, rail.x1 + 1, rail.y1 + 1)
    mp.commandv("keydown", "MBTN_LEFT")
    s = until_view(function(v) return v.seek_preview ~= nil end)
    dot = s.elements.seekbar.thumb
    check("whole_rail_accepts_start", s.seek_preview == 0 and math.abs(dot.x - dot.w / 2 - rail.x1) < 0.01)
    pointer(s, rail.x2 - 1, rail.y2 - 1)
    s = snapshot()
    dot = s.elements.seekbar.thumb
    check("end_preview_contains_whole_dot", s.seek_preview == 100 and dot.w == 10 and dot.h == 10
        and math.abs(dot.x + dot.w / 2 - rail.x2) < 0.01 and s.calls.seek == before)
    key("ESC")
    mp.commandv("keyup", "MBTN_LEFT")
    s = snapshot()
    check("endpoint_drag_cancel_keeps_time", not s.seek_preview and s.calls.seek == before
        and math.abs(mp.get_property_number("percent-pos") - original) < 0.05)
end

local function verify_enlarged_playhead()
    local opts = mp.get_property_native("options/script-opts")
    local hover_key = "liquid_glass-slider_hover_size"
    local previous = opts[hover_key]
    opts[hover_key] = "200"
    mp.set_property_native("options/script-opts", opts)
    mp.commandv("seek", 0, "absolute+exact")
    mp.commandv("script-message-to", "liquid_glass", "osc-show")
    local s = until_view(function(v) return v.osc_visible and v.elements.seekbar and v.elements.seekbar.thumb
        and not mp.get_property_bool("seeking") end)
    local dot = s.elements.seekbar.thumb
    local original = mp.get_property_number("percent-pos")
    pointer(s, dot.x, dot.y)
    until_view(function(v) return v.elements.seekbar.thumb.w == 20 end)
    mp.commandv("keydown", "MBTN_LEFT")
    s = until_view(function(v) return v.seek_preview ~= nil end)
    check("enlarged_dot_press_keeps_start_time", math.abs(s.seek_preview - original) < 0.05)
    key("ESC")
    mp.commandv("keyup", "MBTN_LEFT")
    opts[hover_key] = previous
    mp.set_property_native("options/script-opts", opts)
end

local function verify_view(s, tag)
    local m, g, p = s.menu, s.menu.geo, s.panel_rect
    local item = m.items[1]
    check(tag .. "_one_track", #m.items == 1 and g.columns == 1 and g.rows == 1 and not g.scrolls)
    check(tag .. "_eight_stops", item.slider.property == "speed" and #item.slider.stops == 8)
    check(tag .. "_speed_capsule", math.abs(item.track.half_w - 15) < 0.1 and math.abs(item.track.half_h - 8) < 0.1)
    check(tag .. "_above_deck", g.y >= 0 and g.y + g.h < p.y1 and g.x >= 0 and g.x + g.w <= s.osd.playresx)
    check(tag .. "_track_bounds", item.track.x1 >= g.x and item.track.x2 <= g.x + g.w and
        item.track.y1 >= g.top - 1 and item.track.y2 <= g.y + g.h + 1)
    report.views[tag] = { osd = s.osd, menu = g, panel = p, theme = s.theme, font = s.font,
        hidpi = mp.get_property_number("display-hidpi-scale") }
end

task = coroutine.create(function()
    local s = until_view(function(v) return v.idle_active and v.elements.home_open end)
    check("home_primary_and_body_sizes", fs(s.elements.home_open.style) == 18 and
        fs(s.elements.home_recent.style) == 16 and fs(s.elements.home_online.style) == 16)
    mp.commandv("script-message-to", "liquid_glass", "test-browse-root", mp.get_opt("test_media_dir"))
    for _, action in ipairs({ {"home_open", "browse"}, {"home_online", "online"}, {"home_recent", "recent"} }) do
        point_at(s, s.elements[action[1]].hitbox, true)
        local v = until_view(function(view) return view.online_form or view.menu end)
        check(action[1] .. "_click", (v.online_form and action[2] == "online") or (v.menu and v.menu.kind == action[2]))
        key("ESC")
        s = until_view(function(view) return not view.menu and not view.online_form and view.elements.home_open end)
    end

    mp.set_property_bool("pause", true)
    mp.commandv("loadfile", mp.get_opt("test_sample"), "replace")
    s = show_deck()
    local e = s.elements
    local title, time, play = e.title.hitbox, e.time_pos.hitbox, e.play_pause.hitbox
    local function uses_face(element, size, face)
        local style = element.style
        return fs(style) == size and style:find("\\fnNunito " .. face, 1, true) ~= nil
    end
    check("deck_type_roles", uses_face(e.title, 16, "Medium\\b500") and uses_face(e.time_pos, 14, "Medium\\b500")
        and uses_face(e.time_end, 14, "Medium\\b500") and uses_face(e.speed, 16, "SemiBold\\b700")
        and (not e.volume_read or uses_face(e.volume_read, 16, "SemiBold\\b700"))
        and uses_face(e.lang_toggle, 14, "SemiBold\\b700"))
    check("play_centered", math.abs(play.x1 + play.x2 - s.panel_rect.x1 - s.panel_rect.x2) <= 2)
    if s.osd.playresy <= 336 then
        check("compact_title_and_seek_share_row", title.x2 < time.x1 and math.abs(title.y1 + title.y2 - time.y1 - time.y2) < 2)
    else
        check("wide_title_seek_controls_in_order", title.y2 < time.y1 and time.y2 < play.y1)
    end
    check("time_track_targets_separated", time.x2 < e.seekbar.hitbox.x1 and e.seekbar.hitbox.x2 < e.time_end.hitbox.x1)
    local original_title = mp.get_property("force-media-title", "")
    local window_template = mp.get_property("title")
    local opts = mp.get_property_native("options/script-opts")
    local title_key = "liquid_glass-show_window_title"
    local original_setting = opts[title_key]
    opts[title_key] = "yes"
    mp.set_property_native("options/script-opts", opts)
    mp.set_property("title", "${media-title}")
    local short_title = "山湖 4K 第 10 集.mkv"
    mp.set_property("force-media-title", short_title)
    s = until_view(function(v) return v.elements.windowtitle and v.elements.windowtitle.content == short_title end)
    check("window_title_expands_and_fits", uses_face(s.elements.windowtitle, 18, "Medium\\b500")
        and s.elements.windowtitle.hitbox.x2 < s.elements.lang_toggle.hitbox.x1)
    mp.set_property("force-media-title", string.rep("长片名 A12 山间日落 ", 12))
    s = until_view(function(v)
        return v.elements.title and v.elements.title.content:find("长片名", 1, true) == 1
            and v.elements.windowtitle and v.elements.windowtitle.content:find("长片名", 1, true) == 1
    end)
    check("long_mixed_title_ellipsized", s.elements.title.content:sub(-#"…") == "…")
    check("long_window_title_ellipsized", s.elements.windowtitle.content:sub(-#"…") == "…"
        and s.elements.windowtitle.hitbox.x2 < s.elements.lang_toggle.hitbox.x1)
    mp.set_property("force-media-title", original_title)
    mp.set_property("title", window_template)
    opts[title_key] = original_setting
    mp.set_property_native("options/script-opts", opts)

    verify_timeline(s)
    s = open_speed()
    s = until_view(function(v) return v.menu and v.menu.settled and v.menu.items[1].track end)
    verify_view(s, "window")
    check("normal_speed_matches_deck", row_value(s) == 1 and s.elements.speed.content == "1×")
    rail_point(s, 1)
    check("hover_preserves_speed", mp.get_property_number("speed") == 1)
    capture("speed-hover")
    for i, speed in ipairs({0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2}) do
        rail_point(s, (i - 1) / 7)
        mp.commandv("keydown", "MBTN_LEFT")
        wait(0.04)
        mp.commandv("keyup", "MBTN_LEFT")
        s = snapshot()
        check("pointer_stop_" .. i, row_value(s) == speed and mp.get_property_number("speed") == speed
            and s.elements.speed.content == string.format("%g×", speed))
    end
    mp.set_property_number("speed", 1.1)
    s = until_view(function(v) return v.menu and row_value(v) == 1.1 end)
    check("external_between_stops", row_value(s) == 1.1 and s.elements.speed.content == "1.1×")
    key("RIGHT")
    check("direction_from_custom_speed", mp.get_property_number("speed") == 1.25)
    mp.set_property_number("speed", 2.25)
    s = until_view(function(v) return v.menu and row_value(v) == 2.25 end)
    check("out_of_range_readback", row_value(s) == 2.25)
    key("LEFT")
    check("step_in_from_outside", mp.get_property_number("speed") == 2)
    key("HOME")
    key("PGUP")
    check("page_crosses_two_stops", mp.get_property_number("speed") == 0.75)
    rail_point(s, 1)
    mp.commandv("keydown", "MBTN_LEFT")
    wait(0.05)
    key("ESC")
    mp.commandv("keyup", "MBTN_LEFT")
    s = snapshot()
    check("escape_rolls_back_and_keeps_menu", s.menu and row_value(s) == 0.75 and mp.get_property_number("speed") == 0.75)
    rail_point(s, 0)
    mp.commandv("keydown", "MBTN_LEFT")
    wait(0.06)
    mp.set_property_number("speed", 1.1)
    wait(0.12)
    rail_point(s, 1)
    mp.commandv("keyup", "MBTN_LEFT")
    s = snapshot()
    check("external_write_wins_over_release", row_value(s) == 1.1 and mp.get_property_number("speed") == 1.1)
    mp.set_property_number("speed", 1.5)
    wait(0.09)
    key("RIGHT")
    capture("speed-focus")
    mp.set_property_bool("fullscreen", true)
    wait(0.45)
    s = until_view(function(v) return v.menu and v.menu.settled and not v.resize_active end)
    verify_view(s, "fullscreen")
    check("focus_survives_resize", s.menu.keyboard and s.menu.hover == 1 and row_value(s) == 1.75)
    capture("speed-fullscreen")
    mp.set_property_bool("fullscreen", false)
    s = until_view(function(v) return v.osd.w == report.views.window.osd.w and v.menu and not v.resize_active end)
    verify_view(s, "restored")
    key("ESC")
    s = show_deck()
    check("escape_preserves_speed", s.elements.speed.content == "1.75×")

    mp.commandv("script-message-to", "liquid_glass", "open-menu", "context")
    s = until_view(function(v) return v.menu and v.menu.kind == "context" end)
    local parent_index
    for i, item in ipairs(s.menu.items) do
        if item.submenu_kind == "speed" then parent_index = i; break end
    end
    assert(parent_index, "speed submenu missing from context menu")
    for _ = 1, #s.menu.items + 1 do
        if s.menu.hover == parent_index then break end
        key("DOWN")
        s = snapshot()
    end
    key("RIGHT")
    s = snapshot()
    check("submenu_focus_on_speed_track", s.menu.kind == "speed" and s.menu.keyboard and s.menu.hover == 1 and row_value(s) == 1.75)
    key("BS")
    s = snapshot()
    check("back_restores_parent_focus", s.menu.kind == "context" and s.menu.keyboard and s.menu.hover == parent_index)
    key("ESC")

    mp.commandv("audio-add", mp.get_opt("test_media_dir") .. "/test.wav", "auto")
    for _, kind in ipairs({"audio", "sub", "recent"}) do
        mp.commandv("script-message-to", "liquid_glass", "open-menu", kind)
        s = until_view(function(v) return v.menu and v.menu.kind == kind end)
        check(kind .. "_uses_vertical_list", s.menu.geo.columns == 1)
        if kind == "recent" then
            s = until_view(function(v) return v.menu and v.menu.settled end)
            local rect, count = s.menu.items[2].rect, #s.menu.items
            local label_x = rect.x1 + 46
            for _, from_delete in ipairs({ true, false }) do
                pointer(s, from_delete and rect.del_x or label_x, rect.del_y)
                mp.commandv("keydown", "MBTN_LEFT")
                wait(0.05)
                pointer(s, from_delete and label_x or rect.del_x, rect.del_y)
                mp.commandv("keyup", "MBTN_LEFT")
                wait(0.1)
                s = snapshot()
                check(from_delete and "release_off_delete_cancels" or "release_off_label_cancels",
                    s.menu and s.menu.kind == "recent" and #s.menu.items == count)
            end
        end
        key("ESC")
    end
    until_view(function(v) return not v.menu end)
    pointer(s, 3, 3)
    mp.commandv("script-message-to", "liquid_glass", "open-menu", "more")
    s = until_view(function(v) return v.menu and v.menu.kind == "more" and v.menu.settled end)
    local seg_idx
    for idx, it in ipairs(s.menu.items) do if it.segmented then seg_idx = idx; break end end
    assert(seg_idx, "Missing segmented theme item in more menu")
    for _ = 1, #s.menu.items + 1 do
        if s.menu.hover == seg_idx then break end
        mp.commandv("keypress", (s.menu.hover or 0) < seg_idx and "DOWN" or "UP")
        wait(0.08)
        s = snapshot()
    end
    mp.commandv("keypress", "RIGHT")
    wait(0.15)
    s = snapshot()
    check("theme_label_keeps_more_open", s.theme == "frosted-dark" and s.menu and s.menu.kind == "more")
    key("ESC")
    s = open_speed()
    wait(0.6)
    capture("speed-frosted")
    check("same_track_under_frosted", s.menu.geo.columns == report.views.window.menu.columns and row_value(s) == 1.75)
    key("ESC")
    mp.set_property_number("sub-delay", -0.1)
    mp.commandv("script-message-to", "liquid_glass", "open-menu", "sub_delay")
    s = until_view(function(v) return v.menu and v.menu.settled end)
    key("RIGHT")
    key("RIGHT")
    s = snapshot()
    check("subtitle_numeric_track", row_value(s) == 0.1 and math.abs(mp.get_property_number("sub-delay") - 0.1) < 0.0001)
    key("ESC")
    s = show_deck()
    local seek = s.elements.seekbar.hitbox
    local y = (seek.y1 + seek.y2) / 2
    local before = s.calls.seek
    pointer(s, seek.x1 + 0.3 * (seek.x2 - seek.x1), y)
    mp.commandv("keydown", "MBTN_LEFT")
    pointer(s, seek.x1 + 0.7 * (seek.x2 - seek.x1), y)
    s = snapshot()
    check("seek_preview_only", s.seek_preview and s.seek_preview > 60 and s.calls.seek == before)
    local preview = s.seek_preview
    mp.commandv("keyup", "MBTN_LEFT")
    s = until_view(function(v) return not v.seek_preview and v.calls.seek == before + 1 end)
    check("seek_single_commit", s.calls.seek == before + 1 and not s.seek_preview and mp.get_property_bool("pause"))
    check("seek_commits_displayed_marker", math.abs(s.calls.seek_target - preview) < 0.001)
    pointer(s, seek.x1 + 0.4 * (seek.x2 - seek.x1), y)
    mp.commandv("keydown", "MBTN_LEFT")
    until_view(function(v) return v.seek_preview ~= nil end)
    key("ESC")
    mp.commandv("keyup", "MBTN_LEFT")
    s = snapshot()
    check("seek_cancel_discards_preview", not s.seek_preview and s.calls.seek == before + 1)

    key("F6")
    s = snapshot()
    check("keyboard_enters_playback_controls", s.focus == "play_pause")
    key("RIGHT")
    s = snapshot()
    check("keyboard_moves_visible_focus", s.focus ~= nil and s.focus ~= "play_pause")
    key("ESC")
    s = snapshot()
    check("keyboard_returns_to_video", s.focus == nil)
    verify_enlarged_playhead()
    finish()
end)
mp.add_timeout(0.4, resume)
