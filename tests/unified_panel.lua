-- End-to-end Liquid Glass UI regression suite covering home, browser, recent, online URL,
-- GLSL blur shader, bilingual switching, tracks/sound modes, video_enhance, and persistent prefs.
local mp = require("mp")
local utils = require("mp.utils")
local tests_dir = debug.getinfo(1, "S").source:match("^@?(.*[/\\])") or ""
local timer = dofile(tests_dir .. "support/harness.lua").create_timer()
local raw_add_timeout = mp.add_timeout
mp.add_timeout = function(seconds, cb)
    local t0 = mp.get_time()
    return raw_add_timeout(seconds, function(...)
        timer:add_wait(mp.get_time() - t0)
        return cb(...)
    end)
end

local out_path = mp.get_opt("test_out")
local art_dir = mp.get_opt("test_art_dir")
local media_dir = mp.get_opt("test_media_dir")
local sample_path = mp.get_opt("test_sample")
local http_base = mp.get_opt("test_http_base")

local report = {
    scenario = "unified_panel.lua",
    status = "ok",
    assertions = {},
    failures = {},
    states = {},
}

local function check(name, cond, detail)
    report.assertions[#report.assertions + 1] = { name = name, ok = cond == true, detail = detail }
    if not cond then
        report.failures[#report.failures + 1] = name .. (detail and (": " .. tostring(detail)) or "")
    end
end

local function record_state(tag, s)
    if tag and s then
        local layout_prop = mp.get_property_native("user-data/liquid-glass/layout")
        report.states[tag] = {
            layout = type(layout_prop) == "table" and layout_prop.name or nil,
            language = s.language,
            idle_active = s.idle_active,
            osc_visible = s.osc_visible,
            menu_kind = s.menu and s.menu.kind or nil,
            menu_count = s.menu and s.menu.items and #s.menu.items or 0,
            glass_loaded = s.glass and s.glass.loaded or false,
        }
    end
end

local function take_snapshot(cb, tag)
    mp.commandv("script-message-to", "liquid_glass", "test-snapshot")
    mp.add_timeout(0.06, function()
        local s = mp.get_property_native("user-data/liquid-glass/test")
        record_state(tag, s)
        cb(s)
    end)
end

local function finish()
    if #report.failures > 0 then report.status = "fail" end
    report.timings = timer:export()
    if out_path and out_path ~= "" then
        local f = io.open(out_path, "w")
        if f then f:write(utils.format_json(report) or "{}"); f:close() end
    end
    mp.commandv("quit")
end

local function click_point(s, vx, vy, on_done)
    local sx = s.osd.w / math.max(1, s.osd.playresx)
    local sy = s.osd.h / math.max(1, s.osd.playresy)
    local px = math.floor(vx * sx + 0.5)
    local py = math.floor(vy * sy + 0.5)
    mp.commandv("mouse", px, py)
    mp.add_timeout(0.03, function()
        mp.commandv("mouse", px + 1, py)
        mp.add_timeout(0.04, function()
            mp.commandv("keydown", "MBTN_LEFT")
            mp.add_timeout(0.04, function()
                mp.commandv("keyup", "MBTN_LEFT")
                if on_done then mp.add_timeout(0.2, on_done) end
            end)
        end)
    end)
end

local function click_box(s, rect, on_done)
    if not rect then
        if on_done then on_done(false) end
        return
    end
    click_point(s, (rect.x1 + rect.x2) / 2, (rect.y1 + rect.y2) / 2, on_done)
end

local function find_item(menu, label_a, label_b)
    for _, it in ipairs(menu and menu.items or {}) do
        if it.label == label_a or (label_b and it.label == label_b) then return it end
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

local function wait_until(pred, fn, timeout_sec)
    local deadline = mp.get_time() + (timeout_sec or 10)
    local function poll()
        take_snapshot(function(s)
            if type(s) == "table" and pred(s) then
                fn(s)
            elseif mp.get_time() >= deadline then
                check("wait_until_timeout", false, "predicate timed out")
                finish()
            else
                mp.add_timeout(0.06, poll)
            end
        end)
    end
    poll()
end

local function read_file_text(path)
    local f = path and io.open(path, "r")
    if not f then return nil end
    local txt = f:read("*all")
    f:close()
    return txt
end

local load_sample_phase, tracks_phase, enhance_phase, more_and_settings_phase, theme_and_tuning_phase

local function run()
    wait_until(function(s)
        return s.idle_active and s.osd and (s.osd.playresx or 0) > 0 and s.elements and s.elements.home_open ~= nil
    end, function(s_home)
        record_state("home", s_home)
        check("home_visible", s_home.elements.home_open.visible and s_home.elements.home_recent.visible)

        if http_base and http_base ~= "" then
            local res = mp.command_native({
                name = "subprocess",
                args = { "curl", "-fsS", http_base .. "/inspect?capture=idle_window.png" },
                capture_stdout = true,
                capture_stderr = true,
            })
            if res and res.status == 0 and res.stdout then
                local g = utils.parse_json(res.stdout) or {}
                report.idle_capture = { captured = g.captured == true, error = g.capture_error }
            end
        end

        if media_dir and media_dir ~= "" then
            mp.commandv("script-message-to", "liquid_glass", "test-browse-root", media_dir)
        end

        mp.commandv("script-message-to", "liquid_glass", "open-menu", "recent")
        wait_until(function(s)
            return s.menu and s.menu.kind == "recent" and s.menu.settled and #s.menu.items >= 2
        end, function(s_rec)
            local del_it = find_item(s_rec.menu, "remove_me")
            check("recent_has_remove_me", del_it ~= nil and del_it.rect ~= nil and del_it.rect.del_x ~= nil)

            local function after_recent()
                mp.commandv("script-message-to", "liquid_glass", "close-menu")

                mp.commandv("script-message-to", "liquid_glass", "online-input")
                wait_until(function(s)
                    return s.online_form == true and s.elements and s.elements.online_text ~= nil
                end, function(s_onl)
                    check("online_no_hover_box", not s_onl.online.hover_box)
                    mp.commandv("script-message-to", "liquid_glass", "test-online-text", "not a valid url")
                    mp.add_timeout(0.1, function()
                        mp.commandv("keypress", "ENTER")
                        mp.add_timeout(0.15, function()
                            take_snapshot(function(s_err)
                                check("online_invalid_url_error", s_err and s_err.online and s_err.online.error ~= nil)

                                if http_base and http_base ~= "" then
                                    mp.commandv("script-message-to", "liquid_glass", "test-online-text", http_base .. "/missing.mp4")
                                    mp.add_timeout(0.1, function()
                                        mp.commandv("keypress", "ENTER")
                                    end)
                                    mp.add_timeout(0.9, function()
                                        take_snapshot(function(s_404)
                                            check("online_404_recovered_to_idle", s_404 and not s_404.online_form)
                                            load_sample_phase()
                                        end, "after_404")
                                    end)
                                else
                                    mp.commandv("script-message-to", "liquid_glass", "close-menu")
                                    load_sample_phase()
                                end
                            end)
                        end)
                    end)
                end)
            end

            if del_it and del_it.rect and del_it.rect.del_x then
                click_point(s_rec, del_it.rect.del_x, del_it.rect.del_y, function()
                    take_snapshot(function(s_rec2)
                        check("recent_removed_in_menu", s_rec2 and s_rec2.menu and find_item(s_rec2.menu, "remove_me") == nil)
                        after_recent()
                    end, "recent_after_delete")
                end)
            else
                after_recent()
            end
        end)
    end)
end

load_sample_phase = function()
    mp.commandv("loadfile", sample_path, "replace")
    mp.set_property_bool("pause", true)

    wait_until(function(s)
        return not s.idle_active and s.osd and (s.osd.w or 0) > 0 and (s.osd.playresx or 0) > 0
    end, function()
        if media_dir and media_dir ~= "" then
            mp.commandv("audio-add", media_dir .. "/test.wav", "select")
            mp.commandv("sub-add", media_dir .. "/test.srt", "select")
        end
        mp.commandv("script-message-to", "liquid_glass", "osc-show")

        wait_until(function(s)
            return s.osc_visible and s.panel_rect ~= nil and s.glass and s.glass.loaded
        end, function(s_play)
            record_state("playback_blur", s_play)
            check("glass_shader_active", s_play.glass.active == true)
            check("glass_shader_loaded", s_play.glass.loaded == true)
            check("glass_shader_filename", type(s_play.glass.path) == "string" and s_play.glass.path:find("liquid-glass.glsl", 1, true) ~= nil)
            local sig = tostring(s_play.glass.sig or "")
            check("glass_shader_physical_params", sig:find("mzg_disp=", 1, true) ~= nil and sig:find("mzg_fresnel=", 1, true) ~= nil and sig:find("mzg_lx=", 1, true) ~= nil, sig)
            local lp = mp.get_property_native("user-data/liquid-glass/layout")
            check("layout_default_active", type(lp) == "table" and lp.name == "default")

            mp.add_timeout(0.3, function()
                if art_dir and art_dir ~= "" then
                    pcall(mp.commandv, "screenshot-to-file", art_dir .. "/liquid-glass-playback.png", "window")
                end
                check("initial_lang_zh", s_play.language == "zh")
                mp.commandv("script-message-to", "liquid_glass", "toggle-language")
                mp.add_timeout(0.2, function()
                    take_snapshot(function(s_en)
                        check("lang_switched_en", s_en and s_en.language == "en" and mp.get_property_native("user-data/liquid-glass/language") == "en")
                        mp.commandv("script-message-to", "liquid_glass", "toggle-language")
                        mp.add_timeout(0.2, function()
                            take_snapshot(function(s_zh)
                                check("lang_restored_zh", s_zh and s_zh.language == "zh")
                                tracks_phase()
                            end, "lang_zh")
                        end)
                    end, "lang_en")
                end)
            end)
        end, 12)
    end)
end

tracks_phase = function()
    mp.commandv("script-message-to", "liquid_glass", "open-menu", "tracks")
    wait_until(function(s)
        return s.menu and s.menu.kind == "tracks" and s.menu.geo ~= nil
    end, function(s_tr)
        record_state("tracks", s_tr)
        check("tracks_six_items", #s_tr.menu.items == 6, tostring(#s_tr.menu.items))
        local sub_it = find_item(s_tr.menu, "字幕")
        local sound = find_item(s_tr.menu, "音效模式")
        check("tracks_has_subtitle_and_sound_mode", sub_it ~= nil and sound and sound.meta == "原声")

        mp.commandv("script-message-to", "liquid_glass", "open-menu", "sub")
        wait_until(function(s)
            return s.menu and s.menu.kind == "sub" and s.menu.geo ~= nil
        end, function(s_sub)
            local off_it = find_item(s_sub.menu, "关闭")
            check("sub_has_off_and_external", off_it ~= nil and #s_sub.menu.items >= 2)
            mp.commandv("script-message-to", "liquid_glass", "open-menu", "tracks")
            wait_until(function(s)
                return s.menu and s.menu.kind == "tracks" and s.menu.geo ~= nil
            end, function(s_tr2)
                scroll_and_click(s_tr2, "音效模式", "Sound Mode", function(clicked)
                    check("sound_modes_clicked", clicked == true)
                    wait_until(function(s) return s.menu and s.menu.kind == "sound_modes" and s.menu.settled end, function(s_modes)
                        check("sound_modes_in_native_menu", s_modes.menu.back and s_modes.glass.loaded and #s_modes.menu.items == 4)
                        check("original_selected", s_modes.menu.items[1].active and s_modes.menu.items[1].label == "原声")
                        mp.commandv("keypress", "BS")
                        wait_until(function(s) return s.menu and s.menu.kind == "tracks" and s.menu.settled end, function(parent)
                            check("sound_modes_back_to_tracks", find_item(parent.menu, "音效模式").meta == "原声")
                            enhance_phase()
                        end)
                    end)
                end)
            end)
        end)
    end)
end

enhance_phase = function()
    mp.commandv("script-message-to", "liquid_glass", "open-menu", "enhance")
    wait_until(function(s)
        return s.menu and s.menu.kind == "enhance" and s.menu.geo ~= nil
    end, function(s_enh)
        record_state("enhance", s_enh)
        check("enhance_six_items", #s_enh.menu.items == 6, tostring(#s_enh.menu.items))
        local interp_it = find_item(s_enh.menu, "动态插帧")
        check("enhance_has_interp", interp_it ~= nil)

        mp.commandv("script-message-to", "liquid_glass", "open-menu", "interp")
        wait_until(function(s)
            return s.menu and s.menu.kind == "interp" and s.menu.geo ~= nil
        end, function(s_in)
            local mov_it = find_item(s_in.menu, "Movie")
            check("interp_has_movie", mov_it ~= nil and mov_it.rect ~= nil)
            scroll_and_click(s_in, "Movie", nil, function(clicked)
                check("interp_movie_clicked", clicked == true)
                mp.add_timeout(0.2, function()
                    check("video_enhance_interp_movie", mp.get_property_native("user-data/video-enhance/interp") == "Movie")
                    mp.commandv("script-message-to", "video_enhance", "interp", "close", "silent")
                    mp.add_timeout(0.15, function()
                        more_and_settings_phase()
                    end)
                end)
            end)
        end)
    end)
end

more_and_settings_phase = function()
    mp.commandv("script-message-to", "liquid_glass", "close-menu")
    mp.commandv("script-message-to", "liquid_glass", "osc-visibility", "always", "yes")
    wait_until(function(s) return not s.menu and s.osc_visible and s.elements.more.hitbox end, function(s)
        click_box(s, s.elements.more.hitbox)
    end)
    wait_until(function(s) return s.menu and s.menu.kind == "more" and s.menu.geo end, function(s_more)
        record_state("more", s_more)
        local more_x = s_more.menu.geo.x
        check("more_has_loop_toggle", find_item(s_more.menu, "循环播放", "Loop") ~= nil)
        local has_seg = false
        for _, it in ipairs(s_more.menu.items) do if it.segmented ~= nil then has_seg = true; break end end
        check("more_has_theme_segmented", has_seg)
        check("more_no_settings_submenu", find_item(s_more.menu, "外观与偏好", "Appearance & Settings") == nil)
        check("more_no_ab_loop", find_item(s_more.menu, "A-B 循环") == nil)
        check("more_no_skip_intro", find_item(s_more.menu, "跳过片头片尾") == nil)
        scroll_and_click(s_more, "始终在最上面", "Keep on top", function(ontop_clicked_1)
            check("more_ontop_clicked_on", ontop_clicked_1 == true)
            wait_until(function(s)
                local item = s.menu and find_item(s.menu, "始终在最上面", "Keep on top")
                return item and item.active == true and mp.get_property_bool("ontop") == true
            end, function(s_ontop_on)
                check("more_ontop_active_synced", true)
                scroll_and_click(s_ontop_on, "始终在最上面", "Keep on top", function(ontop_clicked_2)
                    check("more_ontop_clicked_off", ontop_clicked_2 == true)
                    wait_until(function(s)
                        local item = s.menu and find_item(s.menu, "始终在最上面", "Keep on top")
                        return item and item.active == false and mp.get_property_bool("ontop") == false
                    end, function(s_ontop_off)
                        check("more_ontop_inactive_synced", true)
                        mp.set_property_bool("ontop", true)
                        wait_until(function(s)
                            local item = s.menu and find_item(s.menu, "始终在最上面", "Keep on top")
                            return item and item.active == true
                        end, function(s_ext_on)
                            check("more_ontop_external_on_synced", true)
                            mp.set_property_bool("ontop", false)
                            wait_until(function(s)
                                local item = s.menu and find_item(s.menu, "始终在最上面", "Keep on top")
                                return item and item.active == false
                            end, function(s_ext_off)
                                check("more_ontop_external_off_synced", true)
                                scroll_and_click(s_ext_off, "常驻底边进度条", "Persistent progress bar", function(ok)
                                    check("more_persistent_progress_clicked", ok == true)
                                    take_snapshot(function(s_after)
                                        check("persistent_progress_toggled", s_after.opts.persistent_progress == true)
                                        local parsed = utils.parse_json(read_file_text(s_after.prefs_path))
                                        check("prefs_persisted_on_disk", parsed and parsed.persistent_progress == true)
                                        mp.commandv("script-message-to", "liquid_glass", "close-menu")
                                        wait_until(function(s) return not s.menu end, function()
                                            mp.commandv("script-message-to", "liquid_glass", "open-menu", "enhance")
                                            wait_until(function(s) return s.menu and s.menu.kind == "enhance" and s.menu.settled and s.menu.geo end, function(s_enh)
                                                local enh_x = s_enh.menu.geo.x
                                                scroll_and_click(s_enh, "画质超分", "Super Resolution", function(clicked)
                                                    check("upscale_reached_from_enhance", clicked == true)
                                                    wait_until(function(s) return s.menu and s.menu.kind == "upscale" and s.menu.geo end, function()
                                                        mp.commandv("keypress", "BS")
                                                        wait_until(function(s) return s.menu and s.menu.kind == "enhance" and s.menu.geo end, function(s_back)
                                                            check("enhance_back_keeps_x", math.abs(s_back.menu.geo.x - enh_x) < 0.5)
                                                            theme_and_tuning_phase()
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
            end)
        end)
    end)
end

-- Exercise the same pointer and keyboard bindings as a real mpv window.
theme_and_tuning_phase = function()
    local runner
    local function resume(...)
        local ok, error_text = coroutine.resume(runner, ...)
        if not ok then
            check("theme_interaction_completed", false, tostring(error_text))
            finish()
        end
    end
    local function sleep(seconds)
        mp.add_timeout(seconds, resume)
        coroutine.yield()
    end
    local function snapshot()
        take_snapshot(resume)
        return coroutine.yield()
    end
    local function point(s, x, y)
        mp.commandv("mouse", math.floor(x * s.osd.w / s.osd.playresx + 0.5),
            math.floor(y * s.osd.h / s.osd.playresy + 0.5))
        sleep(0.07)
    end
    local function button(down)
        mp.commandv(down and "keydown" or "keyup", "MBTN_LEFT")
        sleep(0.13)
    end
    local function theme_row(s, id)
        for _, item in ipairs(s.menu.items) do
            if item.theme_id == id then return item end
        end
        error("Missing material row " .. id)
    end
    local function track_point(s, row, percent)
        local b = row.track
        point(s, b.x1 + (b.x2 - b.x1) * percent / 100, (b.y1 + b.y2) / 2)
    end
    local function click_label(s, row)
        point(s, row.rect.x1 + 24, (row.rect.y1 + row.rect.y2) / 2)
        button(true)
        button(false)
        return snapshot()
    end
    local function screenshot(name)
        if art_dir then timer:capture(name) end
    end
    local function menu(open, kind)
        if open then
            mp.commandv("script-message-to", "liquid_glass", "open-menu", kind or "settings")
        else
            mp.commandv("script-message-to", "liquid_glass", "close-menu")
        end
        sleep(0.35)
        return snapshot()
    end
    local function find_segmented(s)
        for _, item in ipairs(s.menu.items) do
            if item.segmented then return item end
        end
        error("Missing segmented theme item in menu")
    end
    local function click_seg(s, row, idx)
        local n = (row.segmented and row.segmented.options and #row.segmented.options) or 3
        local frac = (idx - 0.5) / n
        local rx = row.rect.x1 + (row.rect.x2 - row.rect.x1) * frac
        point(s, rx, (row.rect.y1 + row.rect.y2) / 2)
        button(true)
        button(false)
        return snapshot()
    end
    runner = coroutine.create(function()
        mp.set_property_bool("pause", true)
        mp.commandv("script-message-to", "liquid_glass", "osc-visibility", "always", "yes")
        menu(false)
        local s = menu(true, "more")
        local slider_count = 0
        for _, row in ipairs(s.menu.items) do if row.slider then slider_count = slider_count + 1 end end
        check("more_no_custom_transparency_sliders", slider_count == 0)
        if s.osd.playresy <= 336 then
            local g, wc = s.menu.geo, s.wc.wc_rect
            check("compact_more_clear_window_controls", not wc or g.x + g.w <= wc.x1 or g.y >= wc.y2)
            local pos = mp.get_property_number("sub-pos", 100) / 100 * s.osd.playresy
            local line_h = s.osd.playresy / 720 * mp.get_property_number("sub-font-size", 55) * mp.get_property_number("sub-scale", 1)
            check("compact_more_clear_active_subtitle", mp.get_property_number("sid") ~= nil and g.y + g.h <= pos - line_h)
        end
        screenshot("theme-more")

        -- Switch themes inside More menu via 3-way segmented control (Liquid | Sheer | Frosted)
        local seg = find_segmented(s)
        check("more_segmented_initial_liquid", seg.segmented.active_index == 1 and s.theme == "liquid-glass"
            and s.glass.look.opacity == 6 and s.glass.look.blur_amount == 24 and s.glass.look.control_glass == 1)

        s = click_seg(s, seg, 2)
        for _ = 1, 10 do
            s = snapshot()
            if s.theme == "sheer-glass" and s.glass.look.refraction and s.glass.look.soft_focus == 1 and s.glass.look.opacity == 12 and s.glass.look.menu_opacity == 24 then
                break
            end
            sleep(0.05)
        end
        local seg_m = find_segmented(s)
        check("more_segmented_switch_to_sheer", seg_m.segmented.active_index == 2 and s.theme == "sheer-glass"
            and s.glass.look.refraction and s.glass.look.soft_focus == 1 and s.glass.look.opacity == 12 and s.glass.look.menu_opacity == 24)

        s = click_seg(s, seg_m, 3)
        for _ = 1, 10 do
            s = snapshot()
            if s.theme == "frosted-dark" and not s.glass.look.refraction and s.glass.look.blur_amount == 75 and s.glass.look.opacity == 52 then
                break
            end
            sleep(0.05)
        end
        local seg_r = find_segmented(s)
        check("more_segmented_switch_to_frosted", seg_r.segmented.active_index == 3 and s.theme == "frosted-dark"
            and not s.glass.look.refraction and s.glass.look.blur_amount == 75 and s.glass.look.opacity == 52,
            string.format("idx=%s theme=%s refr=%s blur=%s op=%s", tostring(seg_r.segmented.active_index), tostring(s.theme), tostring(s.glass.look.refraction), tostring(s.glass.look.blur_amount), tostring(s.glass.look.opacity)))
        local saved_r = utils.parse_json(read_file_text(s.prefs_path))
        check("more_segmented_persists_frosted", saved_r and saved_r.theme == "frosted-dark")
        s = menu(false)
        local comparison_time = mp.get_property_number("time-pos")
        screenshot("frosted-default")

        s = menu(true, "more")
        s = click_seg(s, find_segmented(s), 1)
        for _ = 1, 10 do
            s = snapshot()
            if s.theme == "liquid-glass" and s.glass.look.refraction and s.glass.look.blur_amount == 24 and s.glass.look.opacity == 6 and s.glass.look.control_glass == 1 then
                break
            end
            sleep(0.05)
        end
        local seg_l = find_segmented(s)
        check("more_segmented_switch_to_liquid", seg_l.segmented.active_index == 1 and s.theme == "liquid-glass"
            and s.glass.look.refraction and s.glass.look.blur_amount == 24 and s.glass.look.opacity == 6
            and s.glass.look.control_glass == 1)
        s = menu(false)
        check("identical_paused_frame", comparison_time ~= nil and comparison_time == mp.get_property_number("time-pos"))
        screenshot("liquid-default")
        local ceiling = math.floor(s.panel_rect.y1 / s.osd.playresy * 100)
        mp.set_property_number("sub-pos", 99)
        sleep(0.15)
        check("user_subtitle_move_clears_dock", mp.get_property_number("sub-pos") < ceiling)
        mp.set_property("sub-visibility", "no")
        sleep(0.15)
        check("hidden_subtitles_release_position", mp.get_property_number("sub-pos") == 99)
        mp.set_property("sub-visibility", "yes")
        sleep(0.15)
        check("visible_subtitles_clear_dock_again", mp.get_property_number("sub-pos") < ceiling)
        mp.set_property_number("sub-pos", 30)
        sleep(0.15)
        check("already_high_subtitle_position_kept", mp.get_property_number("sub-pos") == 30)
        mp.set_property_number("sub-pos", 97)
        sleep(0.15)
        mp.commandv("script-message-to", "liquid_glass", "osc-visibility", "never", "yes")
        sleep(0.15)
        check("hidden_dock_restores_last_subtitle_position", mp.get_property_number("sub-pos") == 97)
        local sid = mp.get_property_number("sid")
        mp.set_property("sid", "no")
        mp.commandv("script-message-to", "liquid_glass", "osc-visibility", "always", "yes")
        sleep(0.15)
        mp.set_property_number("sid", sid)
        mp.set_property_number("sub-pos", 99)
        sleep(0.15)
        check("track_and_position_change_clear_dock", mp.get_property_number("sub-pos") < ceiling)
        mp.set_property("sid", "no")
        sleep(0.15)
        check("deselect_restores_simultaneous_user_position", mp.get_property_number("sub-pos") == 99)
        finish()
    end)
    resume()
end

mp.add_timeout(0.4, run)
