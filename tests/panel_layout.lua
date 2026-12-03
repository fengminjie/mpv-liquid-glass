-- Floating playback panel geometry and reachable controls at each window width.
local mp = require("mp")
local utils = require("mp.utils")

local out_path = mp.get_opt("test_out")
local media_dir = mp.get_opt("test_media_dir")
local sample_path = mp.get_opt("test_sample")

local report = {
    scenario = "panel_layout.lua",
    status = "ok",
    assertions = {},
    failures = {},
}

local function check(name, cond, detail)
    report.assertions[#report.assertions + 1] = { name = name, ok = cond == true, detail = detail }
    if not cond then
        report.failures[#report.failures + 1] = name .. (detail and (": " .. tostring(detail)) or "")
    end
end

local function take_snapshot(cb)
    mp.commandv("script-message-to", "liquid_glass", "test-snapshot")
    mp.add_timeout(0.06, function()
        cb(mp.get_property_native("user-data/liquid-glass/test"))
    end)
end

local function finish()
    if #report.failures > 0 then report.status = "fail" end
    if out_path and out_path ~= "" then
        local f = io.open(out_path, "w")
        if f then f:write(utils.format_json(report) or "{}"); f:close() end
    end
    mp.commandv("quit")
end

local function hover_box(s, rect)
    local sx = s.osd.w / math.max(1, s.osd.playresx)
    local sy = s.osd.h / math.max(1, s.osd.playresy)
    local cx = math.floor(((rect.x1 + rect.x2) / 2) * sx + 0.5)
    local cy = math.floor(((rect.y1 + rect.y2) / 2) * sy + 0.5)
    mp.commandv("mouse", cx, cy)
    mp.add_timeout(0.04, function()
        mp.commandv("mouse", cx + 1, cy)
    end)
end

local function wait_until(pred, fn, timeout_sec)
    local deadline = mp.get_time() + (timeout_sec or 10)
    local function poll()
        take_snapshot(function(s)
            if type(s) == "table" and pred(s) then
                fn(s)
            elseif mp.get_time() >= deadline then
                check("wait_until_timeout", false)
                finish()
            else
                mp.add_timeout(0.06, poll)
            end
        end)
    end
    poll()
end

mp.add_timeout(0.4, function()
    mp.commandv("loadfile", sample_path, "replace")
    mp.set_property_bool("pause", true)

    wait_until(function(s)
        return not s.idle_active and s.osd and (s.osd.playresx or 0) > 0
    end, function()
        if media_dir and media_dir ~= "" then
            mp.commandv("audio-add", media_dir .. "/test.wav", "select")
            mp.commandv("sub-add", media_dir .. "/test.srt", "select")
        end
        mp.add_timeout(0.25, function()
            mp.commandv("script-message-to", "liquid_glass", "osc-show")
            wait_until(function(s)
                return s.osc_visible and s.panel_rect ~= nil and s.elements and s.elements.play_pause ~= nil
            end, function(s)
                local p = s.panel_rect
                check("panel_within_viewport", p.x1 >= 0 and p.y1 >= 0 and p.x2 <= s.osd.playresx and p.y2 <= s.osd.playresy)
                check("panel_centered_x", math.abs((p.x1 + p.x2) / 2 - s.osd.playresx / 2) <= 2)
                check("panel_max_width_respected", (p.x2 - p.x1) <= 602)

                local required = {
                    "file_menu", "file_playlist",
                    "time_pos", "time_end", "seekbar",
                    "vol_ctrl",
                    "jump_backward", "play_pause", "jump_forward",
                    "more",
                }
                if s.osd.playresx >= 500 then required[#required + 1] = "title" end
                for _, name in ipairs(required) do
                    local el = s.elements[name]
                    check("elem_" .. name .. "_visible", el ~= nil and el.visible and el.hitbox ~= nil)
                end

                local pp = s.elements.play_pause.hitbox
                if pp then
                    check("play_pause_centered", math.abs((pp.x1 + pp.x2) / 2 - (p.x1 + p.x2) / 2) <= 2)
                end

                local side_room = (p.x2 - p.x1 - 12 - 140) / 2 - 4
                check("speed_collapses_before_volume_percent", (s.elements.speed ~= nil) == (side_room >= 152))
                local track = s.elements.volumebar
                if s.inline_volume then
                    check("wide_volume_has_own_track", track and track.hitbox and track.hitbox.x1 >= s.elements.vol_ctrl.hitbox.x2)
                elseif side_room >= 94 then
                    local readout = s.elements.volume_read
                    check("compact_volume_readout", readout and readout.visible and readout.hitbox ~= nil
                        and readout.content:match("^%d+%%$") ~= nil)
                else
                    check("minimum_width_keeps_speaker", s.elements.volume_read == nil and s.elements.vol_ctrl ~= nil)
                end
                mp.commandv("script-message-to", "liquid_glass", "open-menu", "more")
                wait_until(function(v) return v.menu and v.menu.kind == "more" end, function(v)
                    local routes = {}
                    local fullscreen_row = false
                    for _, item in ipairs(v.menu.items) do
                        if item.submenu_kind then routes[item.submenu_kind] = true end
                        if item.label == "全屏" or item.label == "Fullscreen" then fullscreen_row = true end
                    end
                    check("tracks_remain_reachable", s.elements.audio_track ~= nil or routes.tracks == true)
                    check("enhancements_remain_reachable", s.elements.enhance ~= nil or routes.enhance == true)
                    check("one_speed_path", (s.elements.speed ~= nil) ~= (routes.speed == true))
                    check("one_volume_path", (s.inline_volume or s.elements.volume_read ~= nil) ~= (routes.volume == true))
                    check("one_fullscreen_path", (s.elements.fullscreen ~= nil) ~= fullscreen_row)
                    finish()
                end)
            end)
        end)
    end)
end)
