-- Idle Home window layout & action verification for mpv-liquid-glass.
local mp = require("mp")
local utils = require("mp.utils")

local out_path = mp.get_opt("test_out")
local media_dir = mp.get_opt("test_media_dir")

local report = {
    scenario = "home_window.lua",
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

local function inside(inner, outer)
    if not inner or not outer then return false end
    return inner.x1 >= outer.x1 - 1 and inner.y1 >= outer.y1 - 1
       and inner.x2 <= outer.x2 + 1 and inner.y2 <= outer.y2 + 1
end

local function wait_until(pred, on_ready, timeout_sec)
    local deadline = mp.get_time() + (timeout_sec or 8)
    local function poll()
        take_snapshot(function(s)
            if type(s) == "table" and pred(s) then
                on_ready(s)
            elseif mp.get_time() >= deadline then
                check("home_ready_timeout", false, "expected launcher or playback state was not reached")
                finish()
            else
                mp.add_timeout(0.06, poll)
            end
        end)
    end
    poll()
end

local function check_loading()
    mp.commandv("loadfile", mp.get_opt("test_http_base") .. "/slow.mp4", "replace")
    wait_until(function(s)
        return not s.idle_active and s.load_state == "loading" and s.elements.home_open
            and s.elements.home_open.content == "取消加载"
    end, function(s)
        check("loading_keeps_cancel_action_on_card", inside(s.elements.home_open.hitbox, s.panel_rect))
        mp.commandv("script-message-to", "liquid_glass", "home-primary")
        wait_until(function(v) return v.idle_active and not v.load_state and v.elements.home_open end, function(v)
            check("cancel_returns_to_open_file", v.elements.home_open.content == "打开文件")
            mp.commandv("loadfile", mp.get_opt("test_sample"), "replace")
            wait_until(function(p) return not p.load_state and p.elements.play_pause and not p.idle_active end, function(p)
                check("ready_media_replaces_launcher", not p.elements.home_open and p.elements.play_pause.visible)
                finish()
            end)
        end)
    end)
end

mp.add_timeout(0.4, function()
    wait_until(function(s)
        return s.osd and (s.osd.playresx or 0) > 0 and not s.resize_active and s.osc_visible
            and s.idle_active and s.panel_rect ~= nil and s.elements and s.elements.home_open ~= nil
    end, function(s)
        check("home_idle_active", s.idle_active == true)
        local layout_prop = mp.get_property_native("user-data/liquid-glass/layout")
        check("home_layout_name", type(layout_prop) == "table" and layout_prop.name == "home")
        check("home_logo_present", s.home and s.home.logo ~= nil)
        check("home_stage_present", s.home and s.home.stage ~= nil)
        check("home_open_visible", s.elements.home_open and s.elements.home_open.visible)
        check("home_online_visible", s.elements.home_online and s.elements.home_online.visible)
        check("home_recent_visible", s.elements.home_recent and s.elements.home_recent.visible)

        local pr = s.panel_rect
        check("home_open_inside_card", inside(s.elements.home_open.hitbox, pr))
        check("home_online_inside_card", inside(s.elements.home_online.hitbox, pr))
        check("home_recent_inside_card", inside(s.elements.home_recent.hitbox, pr))

        local onl = s.elements.home_online.hitbox
        local rec = s.elements.home_recent.hitbox
        check("home_secondary_non_overlapping", onl and rec and (onl.x2 < rec.x1 or onl.y2 < rec.y1))
        local wc = s.wc.wc_rect
        check("home_card_clears_capsule", wc and pr.y1 >= wc.y2 + 6)
        check("home_heading_above_actions", inside(s.elements.home_heading.hitbox, pr)
            and s.elements.home_heading.hitbox.y2 < s.elements.home_open.hitbox.y1)
        check("home_capsule_encloses_controls", inside(s.elements.lang_toggle.hitbox, wc) and inside(s.elements.close.hitbox, wc))
        check("home_capsule_has_fill_and_rim", s.elements.wc_panel_bg.fill_alpha < 255 and s.elements.wc_panel_edge.fill_alpha < 255)
        check("home_primary_icon_matches_label", s.elements.home_open_icon.style == s.elements.home_open.style)

        local cx = (pr.x1 + pr.x2) / 2
        check("home_centered", math.abs(cx - s.osd.playresx / 2) <= 2)

        if media_dir and media_dir ~= "" then
            mp.commandv("script-message-to", "liquid_glass", "test-browse-root", media_dir)
        end
        local primary = s.elements.home_open.hitbox
        mp.commandv("mouse", math.floor((primary.x1 + primary.x2) / 2 * s.osd.w / s.osd.playresx),
            math.floor((primary.y1 + primary.y2) / 2 * s.osd.h / s.osd.playresy))
        mp.add_timeout(0.08, function() mp.commandv("keydown", "MBTN_LEFT") end)
        mp.add_timeout(0.14, function() mp.commandv("keyup", "MBTN_LEFT") end)
        mp.add_timeout(0.40, function()
            take_snapshot(function(s2)
                check("home_primary_opens_browse", s2 and s2.menu_open and s2.menu and s2.menu.kind == "browse")
                mp.commandv("script-message-to", "liquid_glass", "close-menu")
                mp.add_timeout(0.15, function()
                    take_snapshot(function(s3)
                        check("home_menu_closed", s3 and s3.menu == nil)
                        check_loading()
                    end)
                end)
            end)
        end)
    end)
end)
