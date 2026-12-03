-- Responsive layout adaptation, OSD margins, and window controls coordination test.
local mp = require("mp")
local utils = require("mp.utils")

local out_path = mp.get_opt("test_out")
local sample_path = mp.get_opt("test_sample")
local http_base = mp.get_opt("test_http_base")

local report = {
    scenario = "window_adaptation.lua",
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
        return not s.idle_active and s.osd and (s.osd.w or 0) > 0 and (s.osd.playresx or 0) > 0
    end, function()
        mp.commandv("script-message-to", "liquid_glass", "osc-show")
        wait_until(function(s)
            return s.osc_visible and s.panel_rect ~= nil and s.elements.play_pause ~= nil
        end, function(s1)
            check("window_1280x720_osd_positive", s1.osd.w > 0 and s1.osd.h > 0)
            check("bottom_margin_positive", s1.margins and s1.margins.b > 0 and s1.margins.b < 0.5, tostring(s1.margins and s1.margins.b))
            check("panel_inside_frame", s1.panel_rect.x1 >= 0 and s1.panel_rect.x2 <= s1.osd.playresx)

            if http_base and http_base ~= "" then
                local res = mp.command_native({
                    name = "subprocess",
                    args = { "curl", "-fsS", http_base .. "/inspect" },
                    capture_stdout = true,
                    capture_stderr = true,
                })
                if res and res.status == 0 and res.stdout then
                    local geom = utils.parse_json(res.stdout)
                    check("win32_window_found", geom and geom.found == true)
                    if geom and geom.client_size then
                        check("client_width_positive", geom.client_size[1] > 400 and geom.client_size[2] > 200)
                    end
                end
            end

            mp.set_property_bool("fullscreen", true)
            mp.add_timeout(0.35, function()
                mp.commandv("script-message-to", "liquid_glass", "osc-show")
                mp.add_timeout(0.25, function()
                    take_snapshot(function(s_fs)
                        check("fullscreen_panel_preserved", s_fs and s_fs.panel_rect ~= nil)
                        if s_fs and s_fs.wc then
                            check("fullscreen_wc_visible_on_windows", s_fs.wc.visible == true and s_fs.wc.buttons == true)
                        end
                        mp.set_property_bool("fullscreen", false)
                        mp.add_timeout(0.35, function()
                            mp.commandv("script-message-to", "liquid_glass", "osc-show")
                            mp.add_timeout(0.2, function()
                                take_snapshot(function(s_win)
                                    check("restored_panel_present", s_win and s_win.panel_rect ~= nil)
                                    finish()
                                end)
                            end)
                        end)
                    end)
                end)
            end)
        end)
    end)
end)
