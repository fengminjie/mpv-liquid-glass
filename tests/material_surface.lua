-- Capture same-frame SDR text and control samples through the native shader and ASS paths.
local mp = require("mp")
local utils = require("mp.utils")
local tests_dir = debug.getinfo(1, "S").source:match("^@?(.*[/\\])") or ""
local timer = dofile(tests_dir .. "support/harness.lua").attach_timer(mp)
local report = {assertions = {}, failures = {}, views = {}, deck_views = {}}
local task

local function finish()
    report.status = #report.failures == 0 and "ok" or "fail"
    report.timings = timer:export()
    local file = assert(io.open(mp.get_opt("test_out"), "w"))
    file:write(utils.format_json(report))
    file:close()
    mp.commandv("quit")
end

local function resume()
    local ok, err = coroutine.resume(task)
    if not ok then report.failures[#report.failures + 1] = tostring(err); finish() end
end

local function wait(t)
    mp.add_timeout(t, resume)
    coroutine.yield()
end

local function message(...)
    mp.commandv("script-message-to", "liquid_glass", ...)
end

local function view(predicate)
    local deadline = mp.get_time() + 6
    repeat
        message("test-snapshot")
        wait(0.075)
        local v = mp.get_property_native("user-data/liquid-glass/test")
        if v and predicate(v) then return v end
    until mp.get_time() > deadline
    error("Native view did not reach the requested state")
end

local function panel(kind)
    message("open-menu", kind)
    return view(function(v)
        return v.menu and v.menu.kind == kind and v.menu.settled and (kind ~= "speed" or (v.menu.items[1] and v.menu.items[1].track))
    end)
end

local function capture(name)
    timer:capture(name)
end

task = coroutine.create(function()
    for _, scene in ipairs({{"light", "0xF5F5F5"}, {"dark", "0x181818"}}) do
        mp.set_property_bool("pause", false)
        mp.commandv("loadfile", "av://lavfi:color=c=" .. scene[2] .. ":s=1280x720:r=10", "replace")
        view(function(v) return not v.idle_active and mp.get_property_number("time-pos", 0) > 0.1 end)
        mp.set_property_bool("pause", true)
        mp.commandv("audio-add", mp.get_opt("test_media_dir") .. "/test.wav", "select")
        message("osc-show")
        for _, mode in ipairs({"gpu", "ass"}) do
            message("test-material-render", mode, "visible")
            view(function(v) return v.glass.active == (mode == "gpu") end)
            for index, material in ipairs({"liquid-glass", "frosted-dark"}) do
                local s = panel("more")
                local seg_it
                for _, it in ipairs(s.menu.items) do if it.segmented then seg_it = it; break end end
                assert(seg_it and seg_it.rect, "Missing segmented theme item")
                local r = seg_it.rect
                local px = (r.x1 + (r.x2 - r.x1) * (index == 1 and 0.22 or 0.78)) * s.osd.w / s.osd.playresx
                local py = ((r.y1 + r.y2) * 0.5) * s.osd.h / s.osd.playresy
                mp.commandv("mouse", math.floor(px + 0.5), math.floor(py + 0.5))
                wait(0.08)
                mp.commandv("keydown", "MBTN_LEFT")
                wait(0.08)
                mp.commandv("keyup", "MBTN_LEFT")
                s = view(function(v) return v.theme == material end)
                local prefix = table.concat({scene[1], mode, material}, "-")
                for _, kind in ipairs({"settings", "speed"}) do
                    local view_kind = kind == "settings" and "more" or kind
                    if kind == "speed" then
                        message("close-menu")
                        s = panel("speed")
                        mp.commandv("keypress", "HOME")
                        mp.commandv("keypress", "RIGHT")
                        s = view(function(v) return v.menu.keyboard and v.menu.items[1].slider.value == 0.5 end)
                    end
                    wait(0.16)
                    local name = prefix .. "-" .. kind
                    capture(name)
                    message("test-material-render", mode, "hidden")
                    wait(0.15)
                    capture(name .. "-back")
                    message("test-material-render", mode, "visible")
                    wait(0.08)
                    local visible = {}
                    for i, item in ipairs(s.menu.items) do
                        if item.rect then
                            visible[#visible + 1] = {
                                rect = item.rect,
                                track = item.track,
                                segmented = item.segmented ~= nil,
                                toggle = item.toggle == true,
                            }
                        end
                    end
                    report.views[name] = {osd = s.osd, menu = s.menu.geo, rows = visible, selected = index, selection_style = "fill"}
                    report.assertions[#report.assertions + 1] = {name = name, ok = true}
                end
                message("close-menu")
                local deck = view(function(v) return not v.menu and v.osc_visible and v.elements.play_pause end)
                wait(0.2)
                local name = prefix .. "-deck"
                capture(name)
                message("test-material-render", mode, "deck-hidden")
                wait(0.15)
                capture(name .. "-back")
                message("test-material-render", mode, "visible")
                local bounds = {}
                for _, control in ipairs({"file_menu", "file_playlist", "vol_ctrl", "jump_backward", "play_pause", "jump_forward",
                    "audio_track", "enhance", "more", "fullscreen", "time_pos", "speed"}) do
                    if deck.elements[control] then bounds[control] = deck.elements[control].hitbox end
                end
                report.deck_views[name] = {osd = deck.osd, controls = bounds, measure_icons = true}
                report.assertions[#report.assertions + 1] = {name = name, ok = true}
            end
        end
    end
    finish()
end)
mp.add_timeout(0.4, resume)
