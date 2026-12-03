-- Exercise player controls and sound modes through the staged mpv window.
local mp = require("mp")
local utils = require("mp.utils")
local tests_dir = debug.getinfo(1, "S").source:match("^@?(.*[/\\])") or ""
local H = dofile(tests_dir .. "support/harness.lua").new({
    report = { assertions = {}, failures = {}, views = {} },
})
local report = H.report
local finish = H.finish
local wait = H.wait
local check = H.check
local view = H.view
local message = H.message
local key = H.key
local mouse = H.mouse
local button = H.button
local click = H.click
local capture = H.capture

local function has_selection_fill(s, box)
    local frame = assert(mp.command_native({"screenshot-raw", "window", "bgr0"}))
    -- Sample inside the button face, clear of its label, icon and focus ring.
    local x = math.floor((box.x1 + 6) * frame.w / s.osd.playresx + 0.5)
    local y = math.floor((box.y1 + box.y2) / 2 * frame.h / s.osd.playresy + 0.5)
    local pos = y * frame.stride + 4 * x + 1
    local b, g, r = frame.data:byte(pos, pos + 2)
    return math.min(r, g, b) >= 195 and math.max(r, g, b) - math.min(r, g, b) < 30
end

local function recent_count()
    local f = assert(io.open(mp.command_native({"expand-path", "~~/recent.json"}), "r"))
    local entries = utils.parse_json(f:read("*a"))
    f:close()
    return #entries
end

local function menu(kind)
    return view(kind, function(v) return v.menu and v.menu.kind == kind and v.menu.settled end)
end

local function filter_graph(label)
    for _, item in ipairs(mp.get_property_native("af", {})) do
        if item.label == label then return item.params.graph end
    end
end

local function deck()
    message("osc-show")
    return view("playback controls", function(v)
        return v.osc_visible and v.elements.play_pause and v.elements.play_pause.hitbox and not v.menu
    end)
end

local function more_menu()
    local s = deck()
    click(s, s.elements.more.hitbox)
    return menu("more")
end

local function row_index(s, field, value)
    for i, item in ipairs(s.menu.items) do
        if item[field] == value then return i end
    end
end

local function find_row(s, field, value)
    return assert(row_index(s, field, value), "Missing menu item " .. value)
end

local function reveal(s, index)
    for _ = 1, #s.menu.items do
        if s.menu.items[index].rect then return s end
        mouse(s, s.menu.items[s.menu.scroll + 1].rect)
        key(index <= s.menu.scroll and "WHEEL_UP" or "WHEEL_DOWN")
        s = menu(s.menu.kind)
    end
    error("Menu row stayed outside the viewport")
end

local function check_menu_clicks()
    local s = more_menu()
    local dock, p = s.elements, s.panel_rect
    local play = dock.play_pause.hitbox
    local direct = dock.speed ~= nil
    local volume = s.inline_volume and dock.volumebar or dock.volume_read
    check("exactly_one_speed_entry", direct ~= (row_index(s, "submenu_kind", "speed") ~= nil))
    check("exactly_one_volume_entry", (volume ~= nil) ~= (row_index(s, "submenu_kind", "volume") ~= nil))
    check("play_stays_at_panel_center", math.abs(play.x1 + play.x2 - p.x1 - p.x2) < 0.01)
    if direct then
        check("speed_follows_volume_with_eight_unit_gap", math.abs(dock.speed.hitbox.x1 - volume.hitbox.x2 - 8) < 0.01)
        check("speed_before_center_transport", dock.speed.hitbox.x2 < dock.jump_backward.hitbox.x1)
    end
    if s.inline_volume then
        local left_width = dock.speed.hitbox.x2 - dock.vol_ctrl.hitbox.x1
        local right_width = dock.fullscreen.hitbox.x2 - dock.audio_track.hitbox.x1
        check("wide_side_groups_both_188_units", left_width == 188 and right_width == left_width)
    end
    report.views.dock = {osd = s.osd, panel = p, play = play, direct_speed = direct,
        inline_volume = s.inline_volume, percent = dock.volume_read ~= nil}
    capture("deck-more")

    local loop = find_row(s, "switch_key", "loop")
    s = reveal(s, loop)
    local was_looping = s.menu.items[loop].active
    mouse(s, s.menu.items[loop].rect, 0.88)
    button(true); button(false)
    s = menu("more")
    check("switch_thumb_toggles_on_first_click", s.menu.items[loop].active ~= was_looping
        and (mp.get_property("loop-file") ~= "no") ~= was_looping)
    click(s, s.menu.items[loop].rect)
    s = menu("more")
    check("switch_label_toggles_back_once", s.menu.items[loop].active == was_looping)

    mouse(s, s.menu.items[loop].rect); button(true)
    mouse(s, s.elements.play_pause.hitbox); button(false)
    s = menu("more")
    check("release_from_menu_does_not_activate_deck", mp.get_property_bool("pause")
        and s.menu.items[loop].active == was_looping)
    click(s, s.elements.more.hitbox)

    s = more_menu()
    if direct then
        click(s, s.elements.speed.hitbox)
        s = menu("speed")
        local g, trigger = s.menu.geo, s.elements.speed.hitbox
        local x = math.max(p.x1, math.min(p.x2 - g.w, (trigger.x1 + trigger.x2 - g.w) / 2))
        check("one_click_from_more_opens_speed_above_left_trigger", s.menu.anchor == "speed" and not s.menu.back
            and math.abs(g.x - x) < 1 and g.y + g.h < p.y1)
        capture("deck-speed")
    else
        local idx = find_row(s, "submenu_kind", "speed")
        s = reveal(s, idx)
        click(s, s.menu.items[idx].rect)
        s = menu("speed")
        check("compact_child_belongs_to_more", s.menu.back and s.menu.anchor == "more")
        key("END")
        check("compact_speed_changes_real_property", mp.get_property_number("speed") == 2)
        key("BS")
        s = menu("more")
        local selected = find_row(s, "switch_key", "loop")
        for _ = 1, #s.menu.items do
            if s.menu.hover == selected then break end
            key((s.menu.hover or 0) < selected and "DOWN" or "UP")
            s = menu("more")
        end
        mp.set_property_bool("fullscreen", true)
        s = view("open More after expansion", function(v)
            return v.menu and v.menu.kind == "more" and v.inline_volume and v.elements.speed and not v.resize_active
        end)
        check("open_more_drops_both_direct_entries", not row_index(s, "submenu_kind", "speed") and not row_index(s, "submenu_kind", "volume"))
        check("more_focus_follows_same_row_after_expansion", s.menu.hover == find_row(s, "switch_key", "loop"))
        mp.set_property_bool("fullscreen", false)
        s = view("open More after contraction", function(v)
            return v.menu and v.menu.kind == "more" and not v.elements.speed and not v.resize_active
        end)
        check("open_more_restores_overflow_on_shrink", row_index(s, "submenu_kind", "speed") and
            ((volume ~= nil) ~= (row_index(s, "submenu_kind", "volume") ~= nil)))
        check("more_focus_follows_same_row_after_contraction", s.menu.hover == find_row(s, "switch_key", "loop"))
        idx = find_row(s, "submenu_kind", "speed")
        s = reveal(s, idx)
        click(s, s.menu.items[idx].rect)
        menu("speed")
        mp.set_property_bool("fullscreen", true)
        s = view("speed shortcut restored under open child", function(v)
            return v.menu and v.menu.kind == "speed" and v.elements.speed and not v.resize_active
        end)
        click(s, s.elements.speed.hitbox)
        s = menu("speed")
        check("same_speed_child_to_direct_in_one_click", s.menu.anchor == "speed" and not s.menu.back)
        mp.set_property_bool("fullscreen", false)
        s = view("direct speed slider after shrinking", function(v)
            return v.menu and v.menu.kind == "speed" and not v.elements.speed and not v.resize_active
        end)
        check("open_speed_highlights_visible_more_after_shrink", has_selection_fill(s, s.elements.more.hitbox))
        key("LEFT")
        check("open_speed_keeps_value_and_keys_on_shrink", mp.get_property_number("speed") == 1.75)
    end
    message("close-menu")
    deck()

    mp.set_property_number("time-pos", 0.4 * mp.get_property_number("duration"))
    if s.elements.audio_track and s.elements.audio_track.hitbox then
        click(s, s.elements.audio_track.hitbox)
    else
        message("open-menu", "tracks")
    end
    s = menu("tracks")
    local sub = find_row(s, "submenu_kind", "sub")
    s = reveal(s, sub)
    click(s, s.menu.items[sub].rect)
    s = menu("sub")
    local seek, seeks = s.elements.seekbar.hitbox, s.calls.seek
    mouse(s, seek, 0.4); button(true)
    mouse(s, seek, 0.7)
    s = view("held seek slider", function() return true end)
    check("first_drag_from_submenu_previews_seek", not s.menu and s.seek_preview
        and s.seek_preview > 60 and s.calls.seek == seeks)
    button(false)
    s = deck()
    check("first_drag_from_submenu_seeks_once", s.calls.seek == seeks + 1 and not s.seek_preview)

    s = more_menu()
    seeks = s.calls.seek
    mp.commandv("mouse", 3, math.floor(s.osd.h / 2))
    wait(); button(true)
    mouse(s, seek); button(false)
    s = deck()
    check("background_dismiss_never_seeks_on_release", s.calls.seek == seeks and mp.get_property_bool("pause"))

    s = more_menu()
    local mute = mp.get_property_bool("mute")
    mouse(s, s.elements.vol_ctrl.hitbox)
    mp.commandv("keydown", "MBTN_LEFT")
    mp.commandv("keyup", "MBTN_LEFT")
    deck()
    check("quick_deck_click_from_menu_toggles_once", mp.get_property_bool("mute") ~= mute)
    mp.set_property_bool("mute", mute)
    if direct then
        key("F6"); key("UP"); key("UP")
        s = view("keyboard before transport", function(v) return v.focus ~= nil end)
        check("focus_before_backward_is_speed", s.focus == "speed")
        key("UP")
        s = view("keyboard at volume", function(v) return v.focus ~= nil end)
        check("focus_before_speed_is_volume", s.focus == (s.inline_volume and "volumebar" or "volume_read"))
        key("DOWN"); key("ENTER")
        s = menu("speed")
        check("keyboard_opens_left_speed_slider", s.menu.keyboard and s.menu.anchor == "speed")
        key("ESC")
        s = deck()
        check("keyboard_returns_to_speed", s.focus == "speed" and s.focus_visible)
        key("ESC")
    end
end

local function check_dock_volume(s, inline)
    if not inline then
        check("compact_volume_percent", s.elements.volume_read.visible and s.elements.volume_read.content == "50%")
        check("closed_volume_readout_has_idle_face", not has_selection_fill(s, s.elements.volume_read.hitbox))
        s = more_menu()
        click(s, s.elements.volume_read.hitbox)
    end
    s = view("volume track", function(v) return v.elements.volumebar and v.elements.volumebar.visible and v.elements.volumebar.hitbox end)
    local r = s.elements.volumebar.hitbox
    local dot = s.elements.volumebar.thumb
    check("volume_white_dot_geometry", dot.w == 10 and dot.h == 10)
    check("volume_hit_area_at_least_44", (inline and r.y2 - r.y1 or r.x2 - r.x1) >= 44)
    report.views.volume = {thumb = dot, hitbox = r}
    check("volume_axis_and_hit_area", inline and r.x2 - r.x1 > r.y2 - r.y1 or not inline and r.y2 - r.y1 > r.x2 - r.x1)
    capture(inline and "volume-wide" or "volume-compact")
    if not inline then
        check("pointer_popup_draws_plain_dot", s.focus == "volumebar" and not s.focus_visible)
        check("pinned_volume_readout_has_selected_face", has_selection_fill(s, s.elements.volume_read.hitbox))
        key("UP")
        s = view("keyboard volume", function(v) return v.focus_visible and v.focus == "volumebar" end)
        check("keyboard_popup_shows_focus_and_steps", mp.get_property_number("volume") == 51)
        key("DOWN")
    end
    local function volume_point(fraction)
        mouse(s, r, inline and fraction or 0.5, inline and 0.5 or 1 - fraction)
    end
    if inline then s = more_menu() end
    volume_point(0.25); button(true)
    local lower = mp.get_property_number("volume")
    volume_point(0.9)
    check("live_volume_increases_along_track", mp.get_property_number("volume") > lower)
    key("ESC"); button(false)
    check("volume_cancel_restores_origin", math.abs(mp.get_property_number("volume") - 50) < 0.01)
    volume_point(0.3); button(true); volume_point(0.8); button(false)
    check("volume_release_keeps_new_value", mp.get_property_number("volume") > 50)
    if not inline then key("ESC") end
end

local function check_menu_volume(s, index)
    s = reveal(s, index)
    click(s, s.menu.items[index].rect)
    s = menu("volume")
    local rail = s.menu.items[1].track
    check("more_volume_round_marker", math.abs(rail.half_w - 5) < 0.1 and math.abs(rail.half_h - 5) < 0.1)
    local max_volume = mp.get_property_number("volume-max")
    local before_volume = mp.get_property_number("volume")
    mouse(s, rail, 0, 0.25); button(true)
    check("menu_volume_min", mp.get_property_number("volume") == 0)
    mouse(s, rail, 1, 0.25)
    check("menu_volume_max", mp.get_property_number("volume") == max_volume)
    key("ESC"); button(false)
    check("menu_volume_cancel", mp.get_property_number("volume") == before_volume)
    capture("volume-menu")
    key("ESC")
end

local function run_suite()
    view("home", function(s) return s.idle_active and s.elements.home_online end)
    message("online-input")
    local s = view("text field", function(v) return v.online.focus == "text" end)
    key("a"); key("b"); key("c"); key("LEFT"); key("BS")
    s = view("edited URL", function(v) return v.online.text == "ac" end)
    check("left_and_backspace_edit_at_caret", s.online.cursor == 1)
    key("TAB"); key("ENTER")
    s = view("invalid input", function(v) return v.online.error and v.online.focus == "play" end)
    check("invalid_url_keeps_text", s.online.text == "ac")
    key("Shift+TAB"); key("END"); key("d")
    s = view("refocused input", function(v) return v.online.text == "acd" and not v.online.error end)
    check("return_to_field_resumes_editing", s.online.cursor == 3)
    local window = mp.command_native({name = "subprocess", capture_stdout = true, args = {
        "curl", "-fsS", mp.get_opt("test_http_base") .. "/inspect?capture=url-edit.png"}})
    if window and window.status == 0 then report.views.url_window = utils.parse_json(window.stdout) end
    key("ESC")

    message("open-menu", "recent")
    s = menu("recent")
    local count = recent_count()
    local function confirmation()
        local items = s.menu.items
        for i = 1, #items + 2 do
            if s.menu.hover == #items and s.menu.items[#items].rect then break end
            key("DOWN")
            s = menu("recent")
        end
        key("ENTER")
        s = menu("recent_clear")
    end
    confirmation()
    check("clear_history_displays_count", count > 0 and s.menu.title:find(tostring(count), 1, true))
    click(s, s.menu.items[1].rect)
    s = menu("recent")
    check("cancel_clear_preserves_history", recent_count() == count)
    confirmation()
    click(s, s.menu.items[2].rect)
    s = menu("recent")
    check("confirmed_clear_updates_file_and_list", recent_count() == 0 and #s.menu.items == 1)
    key("ESC")

    mp.commandv("loadfile", mp.get_opt("test_sample"), "replace")
    mp.set_property_bool("pause", true)
    view("media load", function(v) return not v.idle_active and mp.get_property_native("current-tracks/video") end)
    if not mp.get_property_native("current-tracks/audio") then
        mp.commandv("audio-add", mp.get_opt("test_media_dir") .. "/test.wav", "select")
    end
    mp.set_property_number("volume", 50)
    check_menu_clicks()
    s = deck()
    s = view("sound controls", function(v) return v.elements.vol_ctrl and v.elements.vol_ctrl.hitbox end)
    local inline = s.inline_volume == true
    report.views.player = {osd = s.osd, panel = s.panel_rect, inline_volume = inline, hidpi = mp.get_property_number("display-hidpi-scale")}
    if inline or s.elements.volume_read then check_dock_volume(s, inline) end
    s = more_menu()
    local volume_row = row_index(s, "submenu_kind", "volume")
    if volume_row then check_menu_volume(s, volume_row) else key("ESC") end
    local before_volume = mp.get_property_number("volume")
    s = deck()
    local muted = mp.get_property_bool("mute")
    click(s, s.elements.vol_ctrl.hitbox)
    check("speaker_only_toggles_mute", mp.get_property_bool("mute") ~= muted and mp.get_property_number("volume") == before_volume)
    click(s, s.elements.vol_ctrl.hitbox)

    local other = "volume=0.95,volume=0.90"
    mp.commandv("af", "add", "@workflow:lavfi=[" .. other .. "]")
    mp.commandv("script-message-to", "equalizer", "audio-channel-left")
    key("e")
    s = menu("sound_modes")
    check("shortcut_shows_four_modes", #s.menu.items == 4 and s.menu.items[1].active)
    check("all_four_modes_fit_without_scrolling", not s.menu.geo.scrolls and s.menu.items[4].rect ~= nil)
    local grid = s.menu.geo.columns == 2
    local function assert_mode(index, id, band)
        local v = view(id, function(v)
            return v.menu and v.menu.kind == "sound_modes" and v.menu.items[index].active
                and mp.get_property_native("user-data/equalizer/sound-modes").selected == id
        end)
        local count = 0
        for _, item in ipairs(v.menu.items) do if item.active then count = count + 1 end end
        local graph = filter_graph("eq_gui")
        check("applied_" .. id, count == 1 and ((not band and not graph) or (band and graph and graph:find(band, 1, true))))
        local file = assert(io.open(mp.command_native({"expand-path", "~~/sound-mode.json"}), "r"))
        local saved = utils.parse_json(file:read("*a"))
        file:close()
        check("saved_" .. id, saved.mode == id)
        return v
    end
    click(s, s.menu.items[2].rect)
    s = assert_mode(2, "Vocal", "f=1000.0:width_type=q:w=1.41:g=5.0")
    if grid then key("LEFT") end
    key("DOWN")
    s = menu("sound_modes")
    check("moving_keyboard_focus_keeps_selection", s.menu.keyboard and s.menu.hover == 3
        and s.menu.items[2].active and not s.menu.items[3].active)
    capture("sound-choice-focus")
    key("ENTER")
    s = assert_mode(3, "Cinema", "f=8000.0:width_type=q:w=1.41:g=3.0")
    message("toggle-language")
    s = view("localized sound modes", function(v) return v.menu and v.menu.title == "Sound Mode" end)
    check("english_labels_keep_selection", s.menu.items[1].label == "Original" and s.menu.items[4].label == "Bass Boost" and s.menu.items[3].active)
    message("toggle-language")
    s = menu("sound_modes")
    capture("sound-modes")
    key(grid and "RIGHT" or "DOWN"); key("ENTER")
    assert_mode(4, "BassBoost", "f=31.5:width_type=q:w=1.41:g=8.0")
    key("UP")
    if grid then key("LEFT") else key("UP"); key("UP") end
    key("ENTER")
    assert_mode(1, "Flat")
    check("bypass_preserves_channel_and_other_filters", filter_graph("eq_ch") == "pan=stereo|c0=c0|c1=c0" and filter_graph("workflow") == other)
    key("e")
    s = deck()
    message("open-menu", "tracks")
    menu("tracks")
    mp.commandv("script-message-to", "equalizer", "close-equalizer-gui")
    s = menu("tracks")
    check("legacy_close_leaves_other_menus_open", s.menu.items[find_row(s, "submenu_kind", "sound_modes")].meta == "原声")
    key("ESC")

    local img = mp.command_native({"expand-path", "~~/assets/liquid_glass/mpv_glass_logo.png"})
    mp.commandv("loadfile", img, "replace")
    mp.set_property_bool("pause", true)
    message("osc-show")
    s = view("image controls", function(v) return v.elements.zoom_control or v.elements.zoom_in_icon end)
    if not s.elements.zoom_control then
        local start_zoom = mp.get_property_number("video-zoom", 0)
        click(s, s.elements.zoom_in_icon.hitbox)
        check("compact_image_zoom_button", mp.get_property_number("video-zoom", 0) > start_zoom)
        mp.set_property_number("video-zoom", start_zoom)
        click(s, s.elements.fullscreen.hitbox)
        message("osc-show")
    end
    s = view("image zoom", function(v) return v.elements.zoom_control and v.elements.zoom_control.visible and v.elements.zoom_control.hitbox end)
    local r = s.elements.zoom_control.hitbox
    check("image_zoom_hit_height", r.y2 - r.y1 >= 44)
    mouse(s, r, 0.8); button(true)
    check("image_zoom_live", mp.get_property_number("video-zoom", 0) > 0.5)
    key("ESC"); button(false)
    check("image_zoom_cancel", math.abs(mp.get_property_number("video-zoom")) < 0.01)
    mouse(s, r, 0.65); button(true); button(false)
    check("image_zoom_commit", mp.get_property_number("video-zoom", 0) > 0.5)
    capture("image-zoom")
    finish()
end
mp.add_timeout(0.4, function()
    H.timer:add_wait(0.4)
    H.run(run_suite)
end)
