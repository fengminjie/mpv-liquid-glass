-- Plugin Extension API integration test for mpv-liquid-glass.
local mp = require("mp")
local utils = require("mp.utils")

local out_path = mp.get_opt("test_out")
local sample_path = mp.get_opt("test_sample")

local report = {
    scenario = "plugin_api.lua",
    status = "ok",
    assertions = {},
    failures = {},
}

local function check(name, cond, detail)
    report.assertions[#report.assertions + 1] = {
        name = name,
        ok = cond == true,
        detail = detail,
    }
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

local function click_box(s, rect, on_done)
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
                if on_done then mp.add_timeout(0.18, on_done) end
            end)
        end)
    end)
end

local function find_item(menu, label_a, label_b)
    if not menu or not menu.items then return nil end
    for _, it in ipairs(menu.items) do
        if it.label == label_a or (label_b and it.label == label_b) then
            return it
        end
    end
    return nil
end

local function scroll_and_click(s, label_a, label_b, on_done)
    local function step(cur, steps_left)
        local it = find_item(cur and cur.menu, label_a, label_b)
        if not it then
            if on_done then on_done(false) end
            return
        end
        if it.rect then
            click_box(cur, it.rect, function()
                if on_done then on_done(true) end
            end)
            return
        end
        if steps_left <= 0 then
            if on_done then on_done(false) end
            return
        end
        mp.commandv("keypress", "DOWN")
        mp.add_timeout(0.05, function()
            take_snapshot(function(next_s)
                step(next_s, steps_left - 1)
            end)
        end)
    end
    step(s, (s and s.menu and s.menu.items and #s.menu.items or 12) + 2)
end

local function finish()
    if #report.failures > 0 then
        report.status = "fail"
    end
    if out_path and out_path ~= "" then
        local f = io.open(out_path, "w")
        if f then
            f:write(utils.format_json(report) or "{}")
            f:close()
        end
    end
    mp.commandv("quit")
end

local function wait_until(pred, on_ready, timeout_sec)
    local deadline = mp.get_time() + (timeout_sec or 8)
    local function poll()
        take_snapshot(function(s)
            if type(s) == "table" and pred(s) then
                on_ready(s)
            elseif mp.get_time() >= deadline then
                check("wait_until_timeout", false, "timed out waiting for predicate")
                finish()
            else
                mp.add_timeout(0.06, poll)
            end
        end)
    end
    poll()
end

local function run()
    wait_until(function(s)
        return s.osd and s.osd.w > 0 and s.osd.playresx > 0 and s.idle_active
    end, function()
        -- 1. Check user-data contract properties
        local ver = mp.get_property_native("user-data/liquid-glass/version")
        local lang = mp.get_property_native("user-data/liquid-glass/language")
        local theme = mp.get_property_native("user-data/liquid-glass/theme")
        local layout = mp.get_property_native("user-data/liquid-glass/layout")
        check("version_prop", ver == "0.1.0", "got " .. tostring(ver))
        check("language_prop", type(lang) == "string" and lang ~= "", tostring(lang))
        check("theme_prop", theme == "liquid-glass", tostring(theme))
        check("layout_prop", type(layout) == "table" and (layout.name == "home" or layout.name == "default") and (layout.resx or 0) > 0, utils.format_json(layout))

        mp.commandv("loadfile", sample_path, "replace")
        mp.set_property_bool("pause", true)

        wait_until(function(s)
            return not s.idle_active and s.osd and (s.osd.playresx or 0) > 0
        end, function()
            mp.commandv("script-message-to", "liquid_glass", "osc-show")

            -- 2. Register custom menu item in 'more'
            local item_json = utils.format_json({
                id = "test_ext_item",
                section = "more",
                label = "Test Ext Plugin",
                label_zh = "扩展测试项",
                icon = "menu_link",
                command = "set user-data/test-ext-ran yes",
            })
            mp.commandv("script-message-to", "liquid_glass", "register-menu-item", item_json)
            mp.add_timeout(0.2, function()
                mp.commandv("script-message-to", "liquid_glass", "open-menu", "more")
                wait_until(function(s)
                    return s.menu and s.menu.kind == "more" and s.menu.geo ~= nil
                end, function(s_more)
                    local found = find_item(s_more.menu, "扩展测试项", "Test Ext Plugin")
                    check("ext_item_injected", found ~= nil)
                    scroll_and_click(s_more, "扩展测试项", "Test Ext Plugin", function(clicked)
                        check("ext_item_clicked", clicked == true)
                        mp.add_timeout(0.2, function()
                            check("ext_item_executed", mp.get_property_native("user-data/test-ext-ran") == "yes")

                            -- 3. Unregister item and verify removal
                            mp.commandv("script-message-to", "liquid_glass", "unregister-menu-item", "test_ext_item")
                            mp.commandv("script-message-to", "liquid_glass", "open-menu", "more")
                            wait_until(function(s)
                                return s.menu and s.menu.kind == "more"
                            end, function(s_more2)
                                local gone = find_item(s_more2.menu, "扩展测试项", "Test Ext Plugin")
                                check("ext_item_unregistered", gone == nil)
                                mp.commandv("script-message-to", "liquid_glass", "close-menu")

                                -- 4. Open custom menu
                                local custom_json = utils.format_json({
                                    title = "Custom Ext Menu",
                                    items = {
                                        { label = "Alpha Action", meta = "1", command = "set user-data/test-custom-ok yes" },
                                        { label = "Beta Toggle", toggle = true, active = true },
                                    },
                                })
                                mp.commandv("script-message-to", "liquid_glass", "open-custom-menu", custom_json)
                                wait_until(function(s)
                                    return s.menu and s.menu.title == "Custom Ext Menu"
                                end, function(s_custom)
                                    check("custom_menu_items_count", #s_custom.menu.items == 2, tostring(#s_custom.menu.items))
                                    check("custom_menu_alpha", s_custom.menu.items[1].label == "Alpha Action")
                                    check("custom_menu_beta_toggle", s_custom.menu.items[2].toggle and s_custom.menu.items[2].active)
                                    mp.commandv("script-message-to", "liquid_glass", "close-menu")

                                    -- 5. Register & activate custom theme
                                    local theme_json = utils.format_json({
                                        name = "midnight-cyan",
                                        tokens = {
                                            accent_color = "#00FFFF",
                                            primary_btn_bg = "#224466",
                                        },
                                    })
                                    mp.commandv("script-message-to", "liquid_glass", "register-theme", theme_json)
                                    mp.commandv("script-message-to", "liquid_glass", "set-theme", "midnight-cyan")
                                    mp.add_timeout(0.2, function()
                                        take_snapshot(function(s_t)
                                            check("theme_switched_prop", mp.get_property_native("user-data/liquid-glass/theme") == "midnight-cyan")
                                            check("theme_look_updated", s_t and s_t.glass and s_t.glass.look and s_t.glass.look.accent_color == "#00FFFF")

                                            mp.commandv("script-message-to", "liquid_glass", "set-theme", "liquid-glass")
                                            mp.add_timeout(0.2, function()
                                                check("theme_reset", mp.get_property_native("user-data/liquid-glass/theme") == "liquid-glass")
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
        end)
    end)
end

mp.add_timeout(0.4, run)
