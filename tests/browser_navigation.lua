-- File browser hierarchy, nested folder navigation, and drives menu test.
local mp = require("mp")
local utils = require("mp.utils")

local out_path = mp.get_opt("test_out")
local media_dir = mp.get_opt("test_media_dir")

local report = {
    scenario = "browser_navigation.lua",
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

local function click_box(s, rect)
    local sx = s.osd.w / math.max(1, s.osd.playresx)
    local sy = s.osd.h / math.max(1, s.osd.playresy)
    local cx = math.floor(((rect.x1 + rect.x2) / 2) * sx + 0.5)
    local cy = math.floor(((rect.y1 + rect.y2) / 2) * sy + 0.5)
    mp.commandv("mouse", cx, cy)
    mp.add_timeout(0.03, function()
        mp.commandv("mouse", cx + 1, cy)
        mp.add_timeout(0.04, function()
            mp.commandv("keydown", "MBTN_LEFT")
            mp.add_timeout(0.04, function()
                mp.commandv("keyup", "MBTN_LEFT")
            end)
        end)
    end)
end

local function find_item(menu, exact)
    for _, it in ipairs(menu and menu.items or {}) do
        if it.label == exact then return it end
    end
    return nil
end

local function wait_until(pred, fn, timeout_sec)
    local deadline = mp.get_time() + (timeout_sec or 8)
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
    wait_until(function(s)
        return s.osd and (s.osd.playresx or 0) > 0 and s.idle_active
    end, function()
        mp.commandv("script-message-to", "liquid_glass", "test-browse-root", media_dir)
        mp.add_timeout(0.05, function()
            mp.commandv("script-message-to", "liquid_glass", "open-menu", "browse")

            wait_until(function(s)
                return s.menu and s.menu.kind == "browse" and s.menu.geo ~= nil
            end, function(s_root)
                local nested_it = find_item(s_root.menu, "nested")
                local sample_it = find_item(s_root.menu, "sample")
                local wav_it = find_item(s_root.menu, "test")
                local glsl_it = find_item(s_root.menu, "unrelated")
                check("browse_shows_nested_dir", nested_it ~= nil and nested_it.submenu)
                check("browse_shows_sample_video", sample_it ~= nil)
                check("browse_shows_wav_audio", wav_it ~= nil)
                check("browse_ignores_glsl_non_media", glsl_it == nil)

                if nested_it and nested_it.rect then
                    click_box(s_root, nested_it.rect)
                end
                wait_until(function(s)
                    return s.menu and s.menu.kind == "browse" and s.menu.arg and s.menu.arg:find("nested", 1, true) ~= nil
                end, function(s_nested)
                    local rem_it = find_item(s_nested.menu, "remove_me")
                    check("nested_shows_remove_me", rem_it ~= nil)

                    mp.commandv("script-message-to", "liquid_glass", "open-menu", "drives")
                    wait_until(function(s)
                        return s.menu and s.menu.kind == "drives"
                    end, function(s_drv)
                        check("drives_has_entries", #s_drv.menu.items >= 2)
                        mp.commandv("script-message-to", "liquid_glass", "close-menu")
                        mp.add_timeout(0.15, function()
                            take_snapshot(function(s_end)
                                check("drives_closed", s_end and s_end.menu == nil)
                                finish()
                            end)
                        end)
                    end)
                end)
            end)
        end)
    end)
end)
