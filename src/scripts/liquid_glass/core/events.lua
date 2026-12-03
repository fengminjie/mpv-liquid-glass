-- Core event loop, mpv property observers, osc_init, render pipeline, and input routing.
local events = {}

local assdraw = require("mp.assdraw")

function events.init(ctx)
    local mp = ctx.mp
    local msg = ctx.msg
    local utils = ctx.utils
    local M = ctx.math
    local state = ctx.state
    local osc_param = ctx.osc_param
    local user_opts = ctx.user_opts
    local ms = ctx.menu_state
    local shader = ctx.shader
    local elem_mod = ctx.elem_mod
    local icons_mod = ctx.icons_mod
    local idle_logo = ctx.idle_logo
    local seekbar = ctx.seekbar

    local input_areas = { "input", "input_wheel", "input_mid" }
    local click_keys = {
        "mbtn_left_up", "mbtn_left_down", "mbtn_left_press",
        "mbtn_right_up", "mbtn_right_down", "mbtn_right_press",
    }

    local function kill_animation(anitype_key, anistart_key, animation_key)
        state[anitype_key] = nil
        state[anistart_key] = nil
        state[animation_key] = nil
    end

    local function set_osd(osd, res_x, res_y, text, z)
        if osd.res_x == res_x and osd.res_y == res_y and osd.data == text then
            return
        end
        osd.res_x = res_x
        osd.res_y = res_y
        osd.data = text
        osd.z = z
        ctx.wiped_osds[osd] = nil
        local cmd = {}
        for k, v in pairs(osd) do cmd[k] = v end
        cmd.name = "osd-overlay"
        cmd.res_x = math.floor(cmd.res_x)
        cmd.res_y = math.floor(cmd.res_y)
        mp.command_native_async(cmd, function() end)
    end

    local function render_wipe(osd)
        msg.trace("render_wipe()")
        if osd.data == "" and ctx.wiped_osds[osd] then return end
        osd.data = ""
        ctx.wiped_osds[osd] = true
        osd:remove()
    end

    local function get_hidetimeout()
        if user_opts.visibility == "always" then return -1 end
        return user_opts.hidetimeout
    end

    local function get_touchtimeout()
        if state.touchtime == nil then return 0 end
        return state.touchtime + (get_hidetimeout() / 1000) - mp.get_time()
    end

    local function set_margin_offset(prop, offset)
        if offset > 0 then
            if not state[prop] then
                state[prop] = mp.get_property_number(prop)
            end
            mp.set_property_number(prop, state[prop] + offset)
        elseif state[prop] then
            mp.set_property_number(prop, state[prop])
            state[prop] = nil
        end
    end

    local function sync_subpos(bottom, requested)
        local ceiling
        if bottom > 0 and user_opts.sub_margins and mp.get_property_number("sid")
            and mp.get_property_bool("sub-visibility", true) then
            ceiling = math.max(0, math.floor((1 - bottom) * 100) - 2)
        end
        local current = mp.get_property_number("sub-pos")
        if current == nil then return end
        if requested ~= nil then
            state.user_subpos = requested
        elseif current ~= state.osc_adjusted_subpos then
            state.user_subpos = current
        end
        local target = ceiling and math.min(state.user_subpos, ceiling) or state.user_subpos
        state.osc_adjusted_subpos = target ~= state.user_subpos and target or nil
        if current ~= target then mp.set_property_number("sub-pos", target) end
    end

    local function reset_margins()
        if state.osc_adjusted_subpos ~= nil then sync_subpos(0) end
        set_margin_offset("osd-margin-y", 0)
    end

    local function update_margins(requested_subpos)
        local use_margins = get_hidetimeout() < 0 or user_opts.dynamic_margins
        local top_vis = state.wc_visible
        local bottom_vis = state.osc_visible and not state.home_visible
        local margins = {
            l = 0,
            r = 0,
            t = (use_margins and top_vis) and osc_param.video_margins.t or 0,
            b = (use_margins and bottom_vis) and osc_param.video_margins.b or 0,
        }

        sync_subpos(margins.b, requested_subpos)

        if user_opts.osd_margins then
            local align = mp.get_property("osd-align-y")
            local osd_margin = 0
            if align == "top" and top_vis then
                osd_margin = margins.t
            elseif align == "bottom" and bottom_vis then
                osd_margin = margins.b
            end
            set_margin_offset("osd-margin-y", osd_margin * (osc_param.osd_units_y or osc_param.playresy))
        end

        mp.set_property_native("user-data/osc/margins", margins)
    end

    function events.set_subtitle_position(value)
        update_margins(value)
    end

    local tick

    function events.request_tick()
        if state.tick_timer == nil then
            state.tick_timer = mp.add_timeout(0, tick)
        end
        if not state.tick_timer:is_enabled() then
            local now = mp.get_time()
            local timeout = ctx.tick_delay - (now - state.tick_last_time)
            if timeout < 0 then timeout = 0 end
            state.tick_timer.timeout = timeout
            state.tick_timer:resume()
        end
    end
    ctx.glass_blur.on_resume = events.request_tick

    function events.request_init()
        state.initREQ = true
        events.request_tick()
    end

    local function finish_drag()
        local d = state.control_drag
        if not d then return end
        state.control_drag, state.seek_preview, state.playing_and_seeking = nil, nil, false
        d.element.state.mbtnleft = false
        mp.remove_key_binding("liquid-glass-cancel-drag")
        if d.paused_here and mp.get_property_bool("pause") then mp.set_property_bool("pause", false) end
    end

    function events.cancel_control_drag(external)
        local d = state.control_drag
        if not d then return end
        finish_drag()
        if not external and d.property and d.value ~= d.original then
            mp.set_property_number(d.property, d.original)
        end
        if not external and d.unmuted then mp.set_property_bool("mute", true) end
        state.active_element, state.mouse_down_counter = nil, 0
        events.request_tick()
    end

    local function begin_drag(element, property)
        local value = property and mp.get_property_number(property)
        local d = {element = element, property = property, original = value, value = value}
        local mx, my = M.get_virt_mouse_pos(ctx)
        local vertical = element.layout.slider.vertical
        local hit = element.hitbox
        local pos = element.slider.posF()
        if pos and mx and my then
            local along, half_w, half_h = seekbar.get_handle_pos(ctx, element, pos)
            local cx = vertical and (hit.x1 + hit.x2) / 2 or hit.x1 + along
            local cy = vertical and hit.y1 + along or (hit.y1 + hit.y2) / 2
            if half_w > 0 and math.abs(mx - cx) <= half_w and math.abs(my - cy) <= half_h then
                -- Hover enlargement can move the painted centre inwards at an endpoint.
                local value_pos = M.get_slider_ele_pos_for(element, pos)
                d.grab_offset = (vertical and my - hit.y1 or mx - hit.x1) - value_pos
            end
        end
        state.control_drag = d
        element.state.mbtnleft = true
        mp.add_forced_key_binding("ESC", "liquid-glass-cancel-drag", function() events.cancel_control_drag() end)
        return d
    end

    local function apply_drag(value)
        local d = state.control_drag
        if d and d.property and math.abs(value - d.value) > 0.000001 then
            d.value = value
            mp.set_property_number(d.property, value)
        end
    end

    function events.request_init_resize()
        events.cancel_control_drag()
        ctx.menu_mgr.cancel_slider()
        state.resize_active = true
        if not state.resize_timer then
            state.resize_timer = mp.add_timeout(0.25, function()
                state.resize_active = false
                events.request_init()
            end)
        else
            state.resize_timer:kill()
            state.resize_timer.timeout = 0.25
            state.resize_timer:resume()
        end
        events.request_init()
    end

    local function set_bar_visible(visible_key, visible)
        if state[visible_key] ~= visible then
            state[visible_key] = visible
            update_margins()
        end
        events.request_tick()
    end

    local function osc_visible(visible) set_bar_visible("osc_visible", visible) end
    local function wc_visible(visible) set_bar_visible("wc_visible", visible) end

    local function reverse_fade(anitype_key, new_type)
        local prefix = anitype_key:sub(1, #anitype_key - #"anitype")
        local anistart_key, animation_key = prefix .. "anistart", prefix .. "animation"
        local alpha = state[animation_key]
        if alpha == nil then
            state[anitype_key] = (new_type == "out") and "out" or nil
            state[anistart_key] = nil
            return
        end
        local progress = (new_type == "out") and math.sqrt(alpha / 255) or (1 - (alpha / 255) ^ (1 / 3))
        state[anitype_key] = new_type
        state[anistart_key] = mp.get_time() - progress * (user_opts.fadeduration / 1000)
    end

    local function show_bar(label, showtime_key, visible_key, anitype_key, set_visible)
        if not state.enabled then return end
        msg.trace("show_" .. label)
        state[showtime_key] = mp.get_time()
        if user_opts.fadeduration <= 0 then
            set_visible(true)
        elseif user_opts.fadein then
            if state[anitype_key] == "out" then
                reverse_fade(anitype_key, "in")
                events.request_tick()
            elseif not state[visible_key] then
                state[anitype_key] = "in"
                events.request_tick()
            end
        else
            set_visible(true)
            state[anitype_key] = nil
        end
    end

    local function hide_bar(label, visible_key, anitype_key, set_visible)
        msg.trace("hide_" .. label)
        if not state.enabled then
            state[visible_key] = false
            render_wipe(state.osd)
        elseif user_opts.fadeduration > 0 then
            if state[visible_key] then
                if state[anitype_key] == "in" then
                    reverse_fade(anitype_key, "out")
                elseif state[anitype_key] ~= "out" then
                    state[anitype_key] = "out"
                end
                events.request_tick()
            end
        else
            set_visible(false)
        end
    end

    function events.show_wc() show_bar("wc", "wc_showtime", "wc_visible", "wc_anitype", wc_visible) end
    function events.hide_wc() hide_bar("wc", "wc_visible", "wc_anitype", wc_visible) end

    function events.show_osc()
        if state.home_visible then osc_visible(true); return end
        if not state.osc_visible and not ctx.thumbz.disabled then
            mp.commandv("script-message-to", "thumbz", "prepare")
        end
        show_bar("osc", "showtime", "osc_visible", "anitype", osc_visible)
    end

    function events.hide_osc()
        local menu = ms.active
        if state.home_visible or state.online_form or (menu and menu.workspace) then return end
        ctx.menu_mgr.close_menu()
        elem_mod.thumbz_hide(ctx)
        for _, name in ipairs(input_areas) do
            M.set_virt_mouse_area(ctx, 0, 0, 0, 0, name)
        end
        if not state.enabled then reset_margins() end
        hide_bar("osc", "osc_visible", "anitype", osc_visible)
    end

    local function set_volume(slider_pos)
        local volume = slider_pos
        if user_opts.volume_control_type == "logarithmic" then
            volume = slider_pos ^ 2 / 100
        end
        return math.floor(volume)
    end

    local function osc_init()
        msg.debug("osc_init")
        local baseResY = 720
        local display_h = state.osd_dimensions.h
        local display_aspect = state.osd_dimensions.aspect
        local scale = state.fullscreen and user_opts.scalefullscreen or user_opts.scalewindowed

        local scale_with_video
        if user_opts.vidscale == "auto" then
            scale_with_video = state.osd_scale_by_window
        else
            scale_with_video = user_opts.vidscale == "yes"
        end

        if scale_with_video then
            osc_param.unscaled_y = baseResY
            osc_param.playresy = osc_param.unscaled_y / scale
        else
            local hidpi = mp.get_property_number("display-hidpi-scale", 1) or 1
            if hidpi <= 0 then hidpi = 1 end
            local g_scale = mp.get_property_number("osd-scale", 1) or 1
            if g_scale <= 0 then g_scale = 1 end
            local eff_scale = scale * hidpi * g_scale
            if user_opts.layout ~= "default" and display_h > 0 and display_h < 480 * hidpi then
                eff_scale = eff_scale * (display_h / (480 * hidpi))
            end
            -- Leave room for the deck, a menu header and both material rows
            -- when desktop DPI would otherwise consume a small video window.
            if user_opts.vidscale == "auto" and user_opts.layout == "default" and display_h > 0 and display_aspect > 0 then
                local short_side = display_h * math.min(1, display_aspect)
                eff_scale = math.min(eff_scale, short_side * scale / 320)
            end
            osc_param.unscaled_y = display_h
            osc_param.playresy = display_h / eff_scale
        end

        osc_param.osd_units_y = osc_param.playresy
        if display_aspect > 0 then osc_param.display_aspect = display_aspect end
        if scale_with_video and osc_param.display_aspect < 1 then
            osc_param.playresy = osc_param.playresy / osc_param.display_aspect
        end
        if scale_with_video and user_opts.vidscale_max > 0 and display_h > 0 then
            local hidpi = mp.get_property_number("display-hidpi-scale", 1) or 1
            local max_px = user_opts.vidscale_max * math.max(hidpi, 0.5) * scale
            if display_h / osc_param.playresy > max_px then
                osc_param.playresy = display_h / max_px
            end
        end
        osc_param.playresx = osc_param.playresy * osc_param.display_aspect

        state.active_element = nil
        state.playing_and_seeking = false
        if not state.resize_active then ctx.text_width_cache = {} end
        osc_param.video_margins = { l = 0, r = 0, t = 0, b = 0 }

        ctx.elements = {}

        local pl_count = state.playlist_count
        local have_pl = pl_count > 1
        local pl_pos = state.playlist_pos_1
        local have_ch = #state.chapter_list > 0
        local loop = mp.get_property("loop-playlist", "no")
        local icons = ctx.icons
        local locale = ctx.locale
        local osc_styles = ctx.osc_styles

        local title_cache = {}
        local function make_escaped_title(source)
            local now = mp.get_time()
            local c = title_cache[source or ""]
            if c and now - c.t < 0.5 then return c.text end
            local title = mp.command_native({ "expand-text", source })
            title = title:gsub("\n", " ")
            local text = c and c.raw == title and c.text or (title ~= "" and mp.command_native({ "escape-ass", title }) or "mpv")
            title_cache[source or ""] = { t = now, raw = title, text = text }
            return text
        end

        local ne

        ne = elem_mod.new_element(ctx, "lang_toggle", "button")
        ne.hover_radius = 16
        ne.hover_pad = 0
        ne.content = function() return locale.lang_switch or (user_opts.language == "zh" and "En" or "中") end
        ne.eventresponder["mbtn_left_up"] = function()
            ctx.i18n.toggle_language(ctx)
        end

        ne = elem_mod.new_element(ctx, "close", "button")
        ne.hover_color = user_opts.windowcontrols_close_hover
        ne.hover_radius = 0
        ne.hover_pad = 0
        ne.content = icons.window.close
        ne.eventresponder["mbtn_left_up"] = function() mp.commandv("quit") end

        ne = elem_mod.new_element(ctx, "minimize", "button")
        ne.hover_color = user_opts.windowcontrols_min_hover
        ne.hover_radius = 0
        ne.hover_pad = 0
        ne.content = icons.window.minimize
        ne.eventresponder["mbtn_left_up"] = function() mp.commandv("cycle", "window-minimized") end

        ne = elem_mod.new_element(ctx, "maximize", "button")
        ne.hover_color = user_opts.windowcontrols_max_hover
        ne.hover_radius = 0
        ne.hover_pad = 0
        ne.content = (state.window_maximized or state.fullscreen) and icons.window.unmaximize or icons.window.maximize
        ne.eventresponder["mbtn_left_up"] = function()
            mp.commandv("cycle", (state.fullscreen and "fullscreen" or "window-maximized"))
        end

        local function truncate_title(title, max_w, style)
            if not max_w or max_w <= 0 or M.estimate_text_width(ctx, title, style) <= max_w then return title end
            local ell_w = M.estimate_text_width(ctx, "…", style)
            local char_ends, pos = {}, 1
            while pos <= #title do
                local b = title:byte(pos)
                local char_len = b >= 0xF0 and 4 or b >= 0xE0 and 3 or b >= 0xC0 and 2 or 1
                char_ends[#char_ends + 1] = pos + char_len - 1
                pos = pos + char_len
            end
            local low, high, fit = 1, #char_ends, 0
            while low <= high do
                local mid = math.floor((low + high) / 2)
                if M.estimate_text_width(ctx, title:sub(1, char_ends[mid]), style) <= max_w - ell_w then
                    fit = mid; low = mid + 1
                else
                    high = mid - 1
                end
            end
            return title:sub(1, fit > 0 and char_ends[fit] or 0) .. "…"
        end

        ne = elem_mod.new_element(ctx, "windowtitle", "button")
        ne.content = function(full_text)
            local template = mp.get_property("title", "")
            if template == "" then return "" end
            local t = make_escaped_title(template)
            if full_text or not user_opts.truncate_title then return t end
            local style = state.glass_ui and osc_styles.glass_window_title or osc_styles.window_title
            return truncate_title(t, state.windowtitle_max_w, style)
        end

        ne = elem_mod.new_element(ctx, "title", "button")
        ne.content = function()
            local t = make_escaped_title(user_opts.title)
            if state.buffering then t = locale.buffering_prefix .. t end
            if state.load_state == "loading" then t = locale.opening_ellipsis end
            local style = state.glass_ui and osc_styles.glass_title or osc_styles.title
            local clipped = truncate_title(t, state.title_max_w, style)
            state.title_full_tip = (clipped ~= t) and t or nil
            return clipped
        end
        ne.tooltipF = function() return state.title_full_tip end
        elem_mod.bind_buttons(ctx, "title")

        ne = elem_mod.new_element(ctx, "chapter_title", "button")
        ne.content = function()
            local chapter_index = state.chapter or -1
            if user_opts.chapter_fmt == "no" or chapter_index < 0 then return "" end
            local chapter_data = state.chapter_list[chapter_index + 1]
            local raw = chapter_data and chapter_data.title ~= "" and chapter_data.title
                or string.format("%s: %d/%d", locale.chapter, chapter_index + 1, #state.chapter_list)
            if state.chapter_title_raw ~= raw then
                state.chapter_title_raw = raw
                state.chapter_title_esc = mp.command_native({ "escape-ass", raw })
            end
            local t = string.format(user_opts.chapter_fmt, state.chapter_title_esc)
            return user_opts.truncate_title and truncate_title(t, state.chapter_title_max_w, osc_styles.chapter_title) or t
        end
        elem_mod.bind_buttons(ctx, "chapter_title")

        ne = elem_mod.new_element(ctx, "playlist_prev", "button")
        ne.content = icons.previous
        ne.enabled = (pl_pos > 1) or (loop ~= "no") or M.contains(user_opts.buttons_always_active, "playlist_prev")
        elem_mod.bind_buttons(ctx, "playlist_prev")

        ne = elem_mod.new_element(ctx, "playlist_next", "button")
        ne.content = icons.next
        ne.enabled = (have_pl and (pl_pos < pl_count)) or (loop ~= "no") or M.contains(user_opts.buttons_always_active, "playlist_next")
        elem_mod.bind_buttons(ctx, "playlist_next")

        ne = elem_mod.new_element(ctx, "play_pause", "button")
        ne.content = function()
            return state.eof_reached and icons.replay or (state.pause and not state.playing_and_seeking and icons.play) or icons.pause
        end
        elem_mod.bind_buttons(ctx, "play_pause")
        ne.eventresponder["mbtn_left_up"] = function()
            if state.eof_reached then
                mp.commandv("seek", 0, "absolute-percent")
                mp.commandv("set", "pause", "no")
            else
                mp.command(user_opts.play_pause_mbtn_left_command)
            end
        end

        local jump_amount = user_opts.jump_amount
        local jump_more_amount = user_opts.jump_more_amount
        local jump_mode = user_opts.jump_mode
        local jump_icon = user_opts.jump_icon_number and icons.jump[jump_amount] or icons.jump.default

        ne = elem_mod.new_element(ctx, "jump_backward", "button")
        ne.softrepeat = user_opts.jump_softrepeat
        ne.content = jump_icon[1]
        ne.eventresponder["mbtn_left_up"] = function() mp.commandv("seek", -jump_amount, jump_mode) end
        ne.eventresponder["mbtn_right_up"] = function() mp.commandv("seek", -jump_more_amount, jump_mode) end
        ne.eventresponder["shift+mbtn_left_down"] = function() mp.commandv("frame-back-step") end

        ne = elem_mod.new_element(ctx, "jump_forward", "button")
        ne.softrepeat = user_opts.jump_softrepeat
        ne.content = jump_icon[2]
        ne.eventresponder["mbtn_left_up"] = function() mp.commandv("seek", jump_amount, jump_mode) end
        ne.eventresponder["mbtn_right_up"] = function() mp.commandv("seek", jump_more_amount, jump_mode) end
        ne.eventresponder["shift+mbtn_left_down"] = function() mp.commandv("frame-step") end

        ne = elem_mod.new_element(ctx, "chapter_prev", "button")
        ne.content = icons.rewind
        ne.enabled = have_ch
        elem_mod.bind_buttons(ctx, "chapter_prev", true)

        ne = elem_mod.new_element(ctx, "chapter_next", "button")
        ne.content = icons.forward
        ne.enabled = have_ch
        elem_mod.bind_buttons(ctx, "chapter_next", true)

        ne = elem_mod.new_element(ctx, "playlist", "button")
        ne.enabled = have_pl or not user_opts.hide_empty_playlist_button
        ne.off = not have_pl and user_opts.gray_empty_playlist_button
        ne.content = icons.playlist
        ne.tooltipF = function()
            return have_pl and locale.playlist .. " [" .. pl_pos .. "/" .. pl_count .. "]" or locale.playlist .. " / " .. locale.menu
        end
        ne.nothingavailable = locale.no_playlist
        elem_mod.bind_buttons(ctx, "playlist")

        local function track_tooltip(label, track_type, id_prop, count)
            local prop = mp.get_property("current-tracks/" .. track_type .. "/title")
                or mp.get_property("current-tracks/" .. track_type .. "/lang") or locale.unknown
            return label .. " [" .. mp.get_property_number(id_prop, "-") .. "/" .. count .. "] [" .. prop .. "]"
        end

        ne = elem_mod.new_element(ctx, "audio_track", "button")
        ne.enabled = state.audio_track_count > 0
        ne.off = state.audio_track_count == 0 or not mp.get_property_native("aid")
        ne.content = icons.audio
        ne.tooltipF = function() return track_tooltip(locale.audio, "audio", "aid", state.audio_track_count) end
        ne.nothingavailable = locale.no_audio
        elem_mod.bind_buttons(ctx, "audio_track")
        if user_opts.layout == "default" then
            ne.enabled = true
            ne.off = false
            ne.tooltipF = function() return locale.tracks_title end
            ne.eventresponder["mbtn_left_up"] = function() ctx.menu_mgr.open_menu("tracks", "audio_track") end
        end

        ne = elem_mod.new_element(ctx, "sub_track", "button")
        ne.enabled = state.sub_track_count > 0
        ne.off = state.sub_track_count == 0 or not mp.get_property_native("sid")
        ne.content = icons.subtitle
        ne.tooltipF = function() return track_tooltip(locale.subtitle, "sub", "sid", state.sub_track_count) end
        ne.nothingavailable = locale.no_subs
        elem_mod.bind_buttons(ctx, "sub_track")

        ne = elem_mod.new_element(ctx, "vol_ctrl", "button")
        ne.enabled = state.audio_track_count > 0
        ne.off = state.audio_track_count == 0
        ne.content = function()
            local volume = state.volume
            return state.mute and icons.volume_mute or (volume >= 75 and icons.volume_high)
                or (volume >= 25 and icons.volume_low) or icons.volume_quiet
        end
        ne.tooltipF = function()
            if user_opts.layout == "default" and state.volume_expanded then return nil end
            return state.mute and locale.unmute_action or locale.mute_action
        end
        elem_mod.bind_buttons(ctx, "vol_ctrl")

        ne = elem_mod.new_element(ctx, "volume_read", "button")
        ne.content = function() return string.format("%g%%", math.floor(state.volume + 0.5)) end
        ne.tooltipF = locale.volume
        ne.eventresponder["mbtn_left_up"] = function(_, input)
            state.volume_pinned = not state.volume_pinned
            state.volume_expanded = state.volume_pinned
            if state.volume_pinned then ctx.focus.enter(ctx, "volumebar", input == "keyboard") else ctx.focus.leave(ctx) end
            events.request_init()
        end
        ne.eventresponder["wheel_up_press"] = function() mp.command(user_opts.vol_ctrl_wheel_up_command) end
        ne.eventresponder["wheel_down_press"] = function() mp.command(user_opts.vol_ctrl_wheel_down_command) end

        local volume_max_prop = mp.get_property_number("volume-max") or 0
        local volume_max = volume_max_prop > 0 and volume_max_prop or 100
        ne = elem_mod.new_element(ctx, "volumebar", "slider")
        ne.enabled = state.audio_track_count > 0
        ne.slider = { min = { value = 0 }, max = { value = user_opts.volume_control_type == "logarithmic" and math.sqrt(volume_max * 100) or volume_max } }
        ne.slider.markerF = function() return {} end
        ne.slider.seekRangesF = function() return nil end
        ne.slider.posF = function()
            if user_opts.volume_control_type ~= "logarithmic" then return state.volume end
            return state.volume and math.sqrt(state.volume * 100) or 0
        end
        local function preview_volume(element)
            apply_drag(math.min(volume_max, set_volume(M.get_slider_value(ctx, element))))
        end
        ne.slider.tooltipF = function(pos) return string.format("%d%%", math.min(volume_max, set_volume(pos))) end
        ne.eventresponder["mouse_move"] = preview_volume
        ne.eventresponder["mbtn_left_down"] = function(element)
            local d = begin_drag(element, "volume")
            if user_opts.volumebar_unmute_on_click and mp.get_property_bool("mute") then
                d.unmuted = true
                mp.set_property_bool("mute", false)
            end
            preview_volume(element)
        end
        ne.eventresponder["mbtn_left_up"] = function(element) preview_volume(element); finish_drag() end
        elem_mod.bind_buttons(ctx, "volumebar")

        local function zoom_step(delta)
            local z = mp.get_property_number("video-zoom", 0)
            mp.commandv("osd-msg", "set", "video-zoom", math.max(user_opts.zoom_out_min, math.min(user_opts.zoom_in_max, z + delta)))
        end

        ne = elem_mod.new_element(ctx, "zoom_out_icon", "button")
        ne.content = icons.zoom_out
        ne.tooltipF = locale.zoom_out
        ne.eventresponder["mbtn_left_up"] = function() zoom_step(-0.05) end
        ne.eventresponder["mbtn_right_up"] = function() mp.commandv("osd-msg", "set", "video-zoom", 0) end
        ne.eventresponder["wheel_up_press"] = function() zoom_step(0.05) end
        ne.eventresponder["wheel_down_press"] = function() zoom_step(-0.05) end

        ne = elem_mod.new_element(ctx, "zoom_control", "slider")
        ne.slider = { min = { value = user_opts.zoom_out_min }, max = { value = user_opts.zoom_in_max } }
        ne.slider.markerF = function() return {} end
        ne.slider.seekRangesF = function() return nil end
        ne.slider.posF = function() return mp.get_property_number("video-zoom") end
        ne.slider.tooltipF = function(pos) return string.format("%.3f", pos):gsub("%.?0*$", "") end
        local function preview_zoom(element) apply_drag(M.get_slider_value(ctx, element)) end
        ne.eventresponder["mouse_move"] = preview_zoom
        ne.eventresponder["mbtn_left_down"] = function(element)
            begin_drag(element, "video-zoom")
            preview_zoom(element)
        end
        ne.eventresponder["mbtn_left_up"] = function(element) preview_zoom(element); finish_drag() end
        ne.eventresponder["mbtn_right_up"] = function() mp.commandv("osd-msg", "set", "video-zoom", 0) end
        ne.eventresponder["wheel_up_press"] = function() zoom_step(0.05) end
        ne.eventresponder["wheel_down_press"] = function() zoom_step(-0.05) end

        ne = elem_mod.new_element(ctx, "zoom_in_icon", "button")
        ne.content = icons.zoom_in
        ne.tooltipF = locale.zoom_in
        ne.eventresponder["mbtn_left_up"] = function() zoom_step(0.05) end
        ne.eventresponder["mbtn_right_up"] = function() mp.commandv("osd-msg", "set", "video-zoom", 0) end
        ne.eventresponder["wheel_up_press"] = function() zoom_step(0.05) end
        ne.eventresponder["wheel_down_press"] = function() zoom_step(-0.05) end

        ne = elem_mod.new_element(ctx, "fullscreen", "button")
        ne.content = function() return state.fullscreen and icons.fullscreen_exit or icons.fullscreen end
        ne.tooltipF = function() return state.fullscreen and locale.fullscreen_exit or locale.fullscreen end
        elem_mod.bind_buttons(ctx, "fullscreen")

        ne = elem_mod.new_element(ctx, "info", "button")
        ne.content = icons.stats
        ne.tooltipF = locale.stats_info
        elem_mod.bind_buttons(ctx, "info")

        ne = elem_mod.new_element(ctx, "ontop", "button")
        ne.content = function() return not state.ontop and icons.ontop_on or icons.ontop_off end
        ne.tooltipF = function()
            if user_opts.ontop_in_topbar and ctx.win_ctrl.window_controls_enabled(ctx) and state.ontop then return nil end
            return state.ontop and locale.ontop_disable or locale.ontop
        end
        elem_mod.bind_buttons(ctx, "ontop")

        ne = elem_mod.new_element(ctx, "screenshot", "button")
        ne.content = icons.screenshot
        ne.tooltipF = locale.screenshot
        elem_mod.bind_buttons(ctx, "screenshot")

        ne = elem_mod.new_element(ctx, "file_loop", "button")
        ne.content = function() return state.file_loop and icons.loop_on or icons.loop_off end
        ne.tooltipF = function() return state.file_loop and locale.file_loop_enable or locale.file_loop_disable end
        elem_mod.bind_buttons(ctx, "file_loop")

        ne = elem_mod.new_element(ctx, "shuffle", "button")
        ne.content = function() return state.shuffled and icons.shuffle_on or icons.shuffle_off end
        ne.tooltipF = function() return state.shuffled and locale.shuffle or locale.unshuffle end
        ne.eventresponder["mbtn_left_up"] = function()
            mp.commandv("show-text", state.shuffled and locale.unshuffle or locale.shuffle, "-1", "1")
            state.shuffled = not state.shuffled
            mp.command("playlist-" .. (state.shuffled and "shuffle" or "unshuffle"))
        end

        ne = elem_mod.new_element(ctx, "speed", "button")
        ne.content = function() return ctx.media_fs.speed_label(state.speed) end
        ne.tooltipF = locale.speed_control
        elem_mod.bind_buttons(ctx, "speed")
        if user_opts.layout == "default" then
            ne.eventresponder["mbtn_left_up"] = function() ctx.menu_mgr.open_menu("speed", "speed") end
        end

        ne = elem_mod.new_element(ctx, "download", "button")
        ne.content = function() return state.downloading and icons.downloading or icons.download end
        ne.tooltipF = function()
            return state.downloading and locale.downloading .. "..."
                or locale.download .. " (" .. tostring(state.file_size_normalized or "") .. ")"
        end
        ne.eventresponder["mbtn_left_up"] = function()
            local localpath = mp.command_native({ "expand-path", user_opts.download_path })
            if state.downloaded_once then
                mp.commandv("show-text", locale.downloaded, "-1", "1")
            elseif state.downloading then
                mp.commandv("show-text", locale.download_in_progress, "-1", "1")
            else
                mp.commandv("show-text", locale.downloading .. "...", "-1", "1")
                state.downloading = true
                elem_mod.exec(ctx, {
                    "yt-dlp",
                    state.is_image and "" or elem_mod.get_ytdl_format(ctx),
                    "--add-metadata",
                    "--embed-subs",
                    "-o", "%(title)s.%(ext)s",
                    "-P", localpath,
                    state.url_path,
                }, function(success, res, err)
                    elem_mod.download_done(ctx, success, res, err)
                end)
            end
        end

        ne = elem_mod.new_element(ctx, "cache_info", "button")
        ne.content = function()
            if not (state.demuxer_cache_state and #state.demuxer_cache_state["seekable-ranges"] > 0) then return "" end
            local dcs = state.demuxer_cache_state
            local dmx_cache = state.dmx_cache
            local cache_state = dcs and dcs["cache-duration"]
            local thresh = math.min(dmx_cache * 0.05, 5)
            if cache_state and math.abs(cache_state - dmx_cache) >= thresh then
                dmx_cache = cache_state
                state.dmx_cache = cache_state
            end
            local min_v = math.floor(dmx_cache / 60)
            local sec = math.floor(dmx_cache % 60)
            local cache_time = (min_v > 0) and string.format("%sm%02ds", min_v, sec) or string.format("%3ds", sec)
            local cache_info = (mp.get_property_bool("paused-for-cache") == true)
                and (locale.buffering .. ": " .. (mp.get_property("cache-buffering-state") or 0) .. "%")
                or cache_time
            if not user_opts.cache_info_speed then return cache_info end
            local dmx_speed = (dcs and dcs["raw-input-rate"]) or 0
            local number, unit = utils.format_bytes_humanized(dmx_speed):match("([%d%.]+)%s*(%S+)")
            return cache_info .. "\\N" .. string.format("%8s %4s/s", number or 0, unit or "B")
        end
        ne.tooltipF = function()
            return (state.demuxer_cache_state and #state.demuxer_cache_state["seekable-ranges"] > 0) and locale.cache or nil
        end
        ne.eventresponder["mbtn_left_up"] = function() mp.command("script-binding stats/display-page-3") end

        ne = elem_mod.new_element(ctx, "seekbar", "slider")
        ne.enabled = mp.get_property_bool("seekable", false) and (state.duration or 0) > 0
        ne.thumbnailable = true
        ne.slider.markerF = function()
            if state.duration then
                local chapters = state.chapter_list
                local markers = {}
                for n = 1, #chapters do
                    markers[n] = (chapters[n].time / state.duration * 100)
                end
                return markers
            end
            return {}
        end
        ne.slider.posF = function()
            if state.seek_preview then return state.seek_preview end
            if state.eof_reached then return 100 end
            return M.frame_number(ctx, "percent-pos")
        end
        ne.slider.tooltipF = function(pos)
            if state.duration ~= nil and pos ~= nil then return M.format_time(ctx, state.duration * (pos / 100)) end
            return ""
        end
        ne.slider.seekRangesF = function() return seekbar.build_cache_seek_ranges(ctx) end
        local function start_seek(element, exact)
            local d = begin_drag(element)
            d.exact = exact
            state.seek_preview = M.get_slider_value(ctx, element)
        end
        ne.eventresponder["mouse_move"] = function(element)
            local d = state.control_drag
            if not d then return end
            if user_opts.mouse_seek_pause and not mp.get_property_bool("pause") and not d.paused_here then
                d.paused_here, state.playing_and_seeking = true, true
                mp.set_property_bool("pause", true)
            end
            state.seek_preview = M.get_slider_value(ctx, element)
        end
        ne.eventresponder["mbtn_left_down"] = function(element) start_seek(element, not user_opts.seekbarkeyframes) end
        ne.eventresponder["shift+mbtn_left_down"] = function(element) start_seek(element, false) end
        local function commit_seek()
            local d = state.control_drag
            if not d or state.seek_preview == nil then return end
            -- Release can coincide with mouse_leave. Commit the time shown by the marker.
            mp.commandv("seek", state.seek_preview, d.exact and "absolute-percent+exact" or "absolute-percent")
            finish_drag()
        end
        ne.eventresponder["mbtn_left_up"] = commit_seek
        ne.eventresponder["shift+mbtn_left_up"] = commit_seek
        ne.eventresponder["mbtn_right_down"] = function(element)
            local chapter
            local pos = M.get_slider_value(ctx, element)
            local diff = math.huge
            for i, marker in ipairs(element.slider.markerF()) do
                if math.abs(pos - marker) < diff then
                    diff = math.abs(pos - marker)
                    chapter = i
                end
            end
            if chapter then mp.set_property("chapter", chapter - 1) end
        end
        elem_mod.bind_buttons(ctx, "seekbar")

        ne = elem_mod.new_element(ctx, "persistent_seekbar", "slider")
        ne.enabled = mp.get_property("percent-pos") ~= nil
        ne.slider.markerF = function() return {} end
        ne.slider.posF = function()
            if state.eof_reached then return 100 end
            return M.frame_number(ctx, "percent-pos")
        end
        ne.slider.tooltipF = function() return "" end
        ne.slider.seekRangesF = function()
            if user_opts.persistent_buffer then return seekbar.build_cache_seek_ranges(ctx) end
            return nil
        end

        ne = elem_mod.new_element(ctx, "time_codes", "button")
        ne.content = function()
            local playback_time = M.frame_number(ctx, "playback-time", 0)
            if not state.duration then return "--:--" end
            local playtime_remaining = state.tc_left_rem and M.frame_number(ctx, "playtime-remaining", 0) or playback_time
            local prefix = state.tc_left_rem and (user_opts.unicodeminus and ctx.UNICODE_MINUS or "-") or ""
            if user_opts.time_format ~= "fixed" and playback_time then
                local hour_or_more = playback_time >= 3600
                if hour_or_more ~= state.playtime_hour_force_init then
                    events.request_init()
                    state.playtime_hour_force_init = hour_or_more
                end
            end
            local sep = state.glass_ui and ("{\\1c&H" .. M.osc_color_convert(user_opts.muted_text_color) .. "&}") or ""
            return prefix .. M.format_time(ctx, playtime_remaining) .. sep .. " / " .. M.format_time(ctx, state.duration)
        end
        ne.eventresponder["mbtn_left_up"] = function() state.tc_left_rem = not state.tc_left_rem; events.request_init() end
        ne.eventresponder["mbtn_right_up"] = function() state.tc_ms = not state.tc_ms; events.request_init() end

        local function hour_check(seconds)
            if user_opts.time_format ~= "fixed" and seconds then
                local hour_or_more = seconds >= 3600
                if hour_or_more ~= state.playtime_hour_force_init then
                    events.request_init()
                    state.playtime_hour_force_init = hour_or_more
                end
            end
        end

        ne = elem_mod.new_element(ctx, "time_pos", "button")
        ne.content = function()
            local t = state.seek_preview and state.duration * state.seek_preview / 100 or M.frame_number(ctx, "playback-time", 0)
            hour_check(t)
            if not state.duration or state.duration <= 0 then
                return (t and t > 0) and M.format_time(ctx, t) or "--:--"
            end
            return M.format_time(ctx, t)
        end
        ne.eventresponder["mbtn_right_up"] = function() state.tc_ms = not state.tc_ms; events.request_init() end

        ne = elem_mod.new_element(ctx, "time_end", "button")
        ne.content = function()
            if not state.duration or state.duration <= 0 then return "--:--" end
            if state.tc_left_rem then
                return (user_opts.unicodeminus and ctx.UNICODE_MINUS or "-") .. M.format_time(ctx, M.frame_number(ctx, "playtime-remaining", 0))
            end
            return M.format_time(ctx, state.duration)
        end
        ne.tooltipF = nil
        ne.eventresponder["mbtn_left_up"] = function() state.tc_left_rem = not state.tc_left_rem; events.request_init() end
        ne.eventresponder["mbtn_right_up"] = function() state.tc_ms = not state.tc_ms; events.request_init() end

        ne = elem_mod.new_element(ctx, "file_menu", "button")
        ne.content = icons_mod.icon_marker("menu_folder")
        ne.tooltipF = function() return locale.files_title end
        ne.eventresponder["mbtn_left_up"] = function()
            if state.home_visible then ctx.menu_mgr.open_menu("files", nil, { workspace = true })
            else ctx.menu_mgr.open_menu("files", "file_menu") end
        end

        ne = elem_mod.new_element(ctx, "file_playlist", "button")
        ne.content = icons.playlist
        ne.tooltipF = function() return locale.playlist end
        ne.eventresponder["mbtn_left_up"] = function()
            if state.home_visible then ctx.menu_mgr.open_menu("playlist", nil, { workspace = true })
            else ctx.menu_mgr.open_menu("playlist", "file_playlist", { panel_width = true }) end
        end

        ne = elem_mod.new_element(ctx, "home_heading", "button")
        ne.no_hover = true
        ne = elem_mod.new_element(ctx, "home_open", "button")
        ne.eventresponder["mbtn_left_up"] = function()
            if state.load_state == "loading" then
                mp.commandv("stop")
                state.load_state = nil
                events.request_init()
            else
                ctx.menu_mgr.open_menu("browse", nil, { workspace = true })
            end
        end

        ne = elem_mod.new_element(ctx, "home_online", "button")
        ne.eventresponder["mbtn_left_up"] = function()
            if state.load_state == "error" and state.last_target then
                mp.commandv("loadfile", state.last_target, "replace")
            else
                state.open_online()
            end
        end

        ne = elem_mod.new_element(ctx, "home_recent", "button")
        ne.eventresponder["mbtn_left_up"] = function()
            if state.load_state == "error" and state.last_target and state.last_target:find("://", 1, true) then
                state.open_online(state.last_target)
            else
                ctx.menu_mgr.open_menu("recent", nil, { workspace = true })
            end
        end

        elem_mod.new_element(ctx, "online_field_bg", "box")
        elem_mod.new_element(ctx, "online_play_bg", "box")

        ne = elem_mod.new_element(ctx, "online_back", "button")
        ne.content = icons_mod.icon_marker("menu_back")
        ne.eventresponder["mbtn_left_up"] = function() state.close_online() end

        ne = elem_mod.new_element(ctx, "online_title", "button")
        ne.content = function() return locale.online_play end
        ne.no_hover = true

        ne = elem_mod.new_element(ctx, "online_text", "button")
        ne.no_hover = true
        ne.styledown = false
        ne.content = function()
            if state.online_error then
                return "{\\1c&H7070FF&}" .. mp.command_native({ "escape-ass", state.online_error })
            end
            local text = state.online_text or ""
            local blink_on = true
            if state.online_focus == "text" then
                local dt = math.max(0, mp.get_time() - (state.online_blink_t0 or 0))
                blink_on = (dt < 0.85) or ((math.floor((dt - 0.85) / 0.52) % 2) == 1)
            end
            local muted = M.osc_color_convert(user_opts.muted_text_color)
            if text == "" then
                local caret_tag = ""
                if state.online_focus == "text" then
                    caret_tag = blink_on
                        and ("{\\bord0\\shad0\\fscy110\\1c&H" .. ctx.glass_look.focus_bgr .. "&}│{\\fscy100\\1c&H" .. muted .. "&} ")
                        or ("{\\bord0\\shad0\\fscy110\\alpha&HFF&}│{\\alpha&H00&\\fscy100\\1c&H" .. muted .. "&} ")
                end
                return caret_tag .. "{\\1c&H" .. muted .. "&}" .. locale.online_placeholder
            end
            local caret = (state.online_focus == "text" and blink_on)
                and ("{\\fscy110\\1c&H" .. ctx.glass_look.focus_bgr .. "&}│{\\fscy100\\1c&HFFFFFF&}")
                or ""
            local cursor = state.online_cursor or #text
            local visible = text:sub(1, cursor)
            local budget = math.max(12, math.floor(((state.panel_rect and state.panel_rect.x2 - state.panel_rect.x1 or 360) - 116) / 8))
            local chars = {}
            for ch in visible:gmatch("[\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = ch end
            if #chars > budget then visible = "…" .. table.concat(chars, "", #chars - budget + 1) end
            local esc_before = mp.command_native({ "escape-ass", visible })
            local esc_after = mp.command_native({ "escape-ass", text:sub(cursor + 1) })
            local value = esc_before .. caret .. esc_after
            return (state.online_select_all and "{\\1c&HFFCC66&}" or "") .. value
        end
        ne.eventresponder["mbtn_left_up"] = function()
            state.online_error = nil
            state.online_focus = "text"
            state.online_blink_t0 = mp.get_time()
            state.online_cursor = #(state.online_text or "")
            events.request_init()
        end

        ne = elem_mod.new_element(ctx, "online_play", "button")
        ne.content = icons.play
        ne.tooltipF = function() return locale.online_play_btn end
        ne.eventresponder["mbtn_left_up"] = function() state.submit_online() end

        ne = elem_mod.new_element(ctx, "enhance", "button")
        ne.content = icons_mod.icon_marker("picture_adjust")
        ne.tooltipF = function() return locale.video_title end
        ne.eventresponder["mbtn_left_up"] = function() ctx.menu_mgr.open_menu("enhance", "enhance") end

        ne = elem_mod.new_element(ctx, "more", "button")
        ne.content = icons.more
        ne.tooltipF = locale.more
        ne.eventresponder["mbtn_left_up"] = function() ctx.menu_mgr.open_menu("more", "more") end

        ctx.theme.update_glass_look(ctx)
        shader.install(ctx)
        state.glass_ui = false
        state.tooltip_y = nil
        state.panel_rect = nil
        state.volume_rect = nil
        state.wc_rect = nil
        state.wt_rect = nil

        local previous_controls = state.deck_controls
        state.deck_controls = nil
        ctx.layout_reg.resolve(ctx)

        if ctx.win_ctrl.window_controls_enabled(ctx) then
            ctx.win_ctrl.window_controls(ctx)
        end

        state.persistent_seekbar_element = ctx.elements["persistent_seekbar"]
        state.seekbar_element = ctx.elements["seekbar"]

        elem_mod.prepare_elements(ctx)
        if ms.active and ms.active.kind == "more" and state.deck_controls ~= previous_controls then
            ctx.menu_mgr.refresh_menu_in_place()
        end
        ctx.focus.restore(ctx)
        update_margins()

        mp.set_property_native("user-data/liquid-glass/layout", {
            name = state.online_form and "online"
                or state.home_visible and "home"
                or state.is_image and "glass-image"
                or user_opts.layout,
            resx = osc_param.playresx,
            resy = osc_param.playresy,
            panel = state.panel_rect,
            wc_bottom = state.wc_rect and state.wc_rect.y2 or 0,
        })
    end

    local function reset_timeout()
        local now = mp.get_time()
        if ctx.win_ctrl.window_controls_enabled(ctx) and user_opts.windowcontrols_independent then
            if M.mouse_in_area(ctx, { "window-controls", "window-controls-title", "window-controls-ontop" }) then
                state.wc_showtime = now
            else
                state.showtime = now
            end
        else
            state.showtime = now
            state.wc_showtime = now
        end
    end

    local function mouse_leave()
        if state.deck_focus or state.control_drag or (ms.active and ms.active.dragging_slider) then return end
        if state.volume_expanded and not state.volume_pinned then
            local x, y = M.get_virt_mouse_pos(ctx)
            local r = state.volume_hover_rect
            local p = mp.get_property_native("mouse-pos")
            if r and p and p.hover and x and y and x >= r.x1 and x <= r.x2 and y >= r.y1 and y <= r.y2 then return end
            state.volume_expanded = false
            events.request_init()
        end
        local menu = ms.active
        if menu then
            -- mpv also sends leave when crossing input sections. Explicitly opened menus
            -- stay available until a click, a selection or Escape dismisses them.
            if not menu.hover_open or menu.pinned or menu.keyboard or state.resize_active then return end
            local mp_pos = mp.get_property_native("mouse-pos")
            if mp_pos and mp_pos.hover then return end
            if state.workspace_leave_timer then state.workspace_leave_timer:kill() end
            state.workspace_leave_timer = mp.add_timeout(0.16, function()
                state.workspace_leave_timer = nil
                local p = mp.get_property_native("mouse-pos")
                local m = ms.active
                if m and m.hover_open and not m.pinned and (not p or not p.hover) then
                    ctx.menu_mgr.close_menu()
                end
            end)
        end
        if get_hidetimeout() >= 0 and get_touchtimeout() <= 0 then
            if user_opts.deadzone_hide == "timeout" then
                local now = mp.get_time()
                if state.osc_visible and not state.keeponpause_active then state.showtime = now end
                if state.wc_visible then state.wc_showtime = now end
                events.request_tick()
            else
                if not state.keeponpause_active then events.hide_osc() end
                events.hide_wc()
            end
        end
        state.last_mouseX, state.last_mouseY = nil, nil
        state.mouse_in_window = false
    end

    local function has_click_action(e)
        if not e.eventresponder then return false end
        for _, k in ipairs(click_keys) do
            if e.eventresponder[k] then return true end
        end
        return false
    end

    local function has_wheel_action(e)
        return e.eventresponder and (e.eventresponder["wheel_up_press"] ~= nil or e.eventresponder["wheel_down_press"] ~= nil)
    end

    local function has_mid_action(e)
        return e.eventresponder and (e.eventresponder["shift+mbtn_left_down"] ~= nil)
    end

    local function set_input_areas(x0, y0, x1, y1)
        for _, name in ipairs(input_areas) do M.set_virt_mouse_area(ctx, x0, y0, x1, y1, name) end
    end

    local function refresh_input_area()
        local menu = ms.active
        if menu then
            if (menu.pinned and #menu.stack == 0 or menu.hover_open) and menu.geo then
                set_input_areas(menu.geo.x, menu.geo.y, menu.geo.x + menu.geo.w, menu.geo.y + menu.geo.h)
                M.set_virt_mouse_area(ctx, 0, 0, osc_param.playresx, osc_param.playresy, "menu-hover")
                return
            elseif state.osc_visible or menu.workspace then
                set_input_areas(0, 0, osc_param.playresx, osc_param.playresy)
                M.set_virt_mouse_area(ctx, 0, 0, osc_param.playresx, osc_param.playresy, "menu-hover")
                return
            end
        end

        if not state.osc_visible then
            set_input_areas(0, 0, 0, 0)
            return
        end

        if state.active_element and ctx.elements[state.active_element] then
            local e = ctx.elements[state.active_element]
            if state.control_drag then set_input_areas(0, 0, osc_param.playresx, osc_param.playresy)
            else set_input_areas(e.hitbox.x1, e.hitbox.y1, e.hitbox.x2, e.hitbox.y2) end
            return
        end

        if not M.mouse_in_area(ctx, "input") then
            set_input_areas(0, 0, 0, 0)
            return
        end

        local hovered = { input = nil, input_wheel = nil, input_mid = nil }
        for n = 1, #ctx.elements do
            local e = ctx.elements[n]
            if e.hitbox and M.mouse_hit(ctx, e) then
                if has_click_action(e) then hovered.input = e end
                if has_wheel_action(e) then hovered.input_wheel = e end
                if has_mid_action(e) then hovered.input_mid = e end
            end
        end

        for _, name in ipairs(input_areas) do
            local e = hovered[name]
            if e then
                M.set_virt_mouse_area(ctx, e.hitbox.x1, e.hitbox.y1, e.hitbox.x2, e.hitbox.y2, name)
            else
                M.set_virt_mouse_area(ctx, 0, 0, 0, 0, name)
            end
        end
    end

    local function apply_cursor_hide_flag(held)
        local flag = (not held) and state.cursor_hide_flag or nil
        if state.input_enabled then
            for _, name in ipairs(input_areas) do mp.enable_key_bindings(name, flag) end
        end
        if state.windowcontrols_buttons then mp.enable_key_bindings("window-controls", flag) end
        if state.windowcontrols_ontop then mp.enable_key_bindings("window-controls-ontop", flag) end
    end

    local function element_has_action(element, action)
        return element and element.eventresponder and element.eventresponder[action]
    end

    local function pointer_target(source, action)
        for n = #ctx.elements, 1, -1 do
            local el = ctx.elements[n]
            if (element_has_action(el, action) or element_has_action(el, source .. "_up")) and M.mouse_hit(ctx, el) then
                return n, el
            end
        end
    end

    local function process_event(source, what)
        ctx.frame_cache = nil
        local action = string.format("%s%s", source, what and ("_" .. what) or "")
        local index, target
        if what == "down" or what == "press" then
            index, target = pointer_target(source, action)
        end
        if ctx.menu_mgr.menu_event(source, what, target) then
            reset_timeout()
            events.request_tick()
            return
        end

        if what == "down" and not ms.active then
            local x, y = M.get_virt_mouse_pos(ctx)
            local r = state.volume_pinned and state.volume_hover_rect
            local in_popup = r and x and y and x >= r.x1 and x <= r.x2 and y >= r.y1 and y <= r.y2
            if in_popup then
                state.deck_focus_visible = false
            else
                ctx.focus.leave(ctx)
                if state.volume_pinned then
                    state.volume_expanded, state.volume_pinned = false, false
                    events.request_init()
                end
            end
        end
        if what == "down" or what == "press" then
            reset_timeout()
            if target then
                if what == "down" then
                    state.active_element = index
                    state.active_event_source = source
                    if state.cursor_hide_flag then apply_cursor_hide_flag(true) end
                end
                if element_has_action(target, action) then
                    target.eventresponder[action](target)
                end
            end
        elseif what == "up" then
            if ctx.elements[state.active_element] then
                local n = state.active_element
                local el = ctx.elements[n]
                if n ~= 0 and source == state.active_event_source and not el.state.repeated and element_has_action(el, action)
                    and (state.control_drag or M.mouse_hit(ctx, el)) then
                    el.eventresponder[action](el)
                end
                el.state.repeated = nil
                if element_has_action(el, "reset") then
                    el.eventresponder["reset"](el)
                end
            end
            if state.active_element and state.cursor_hide_flag then
                apply_cursor_hide_flag(false)
            end
            state.active_element = nil
            state.mouse_down_counter = 0
        elseif source == "mouse_move" then
            state.mouse_in_window = true
            local mouseX, mouseY = M.get_virt_mouse_pos(ctx)
            local menu = ms.active

            if state.panel_rect and user_opts.layout == "default" and not state.control_drag and not state.volume_pinned then
                local expanded = false
                if not menu and not state.inline_volume then
                    local volume
                    for _, element in ipairs(ctx.elements) do
                        if element.name == "vol_ctrl" and element.visible then volume = element.hitbox; break end
                    end
                    local popup = state.volume_expanded and state.volume_rect
                    expanded = volume and mouseX and mouseY
                        and mouseX >= math.min(volume.x1 - 2, popup and popup.x1 - 4 or volume.x1 - 2)
                        and mouseX <= math.max(volume.x2 + 2, popup and popup.x2 + 4 or volume.x2 + 2)
                        and mouseY >= (popup and popup.y1 - 6 or volume.y1 - 4)
                        and mouseY <= volume.y2 + 6 or false
                end
                if expanded ~= (state.volume_expanded or false) then
                    state.volume_expanded = expanded
                    events.request_init()
                end
            end

            if user_opts.minmousemove == 0 or
                ((state.last_mouseX ~= nil and state.last_mouseY ~= nil) and
                    (math.abs(mouseX - state.last_mouseX) >= user_opts.minmousemove or
                     math.abs(mouseY - state.last_mouseY) >= user_opts.minmousemove)) then
                if ctx.win_ctrl.window_controls_enabled(ctx) and user_opts.windowcontrols_independent then
                    if M.mouse_in_area(ctx, "showhide_wc") then
                        events.show_wc()
                    elseif user_opts.visibility ~= "always" and user_opts.deadzone_hide ~= "timeout" then
                        events.hide_wc()
                    end
                    if not (menu and menu.workspace) then
                        if M.mouse_in_area(ctx, "showhide") or menu then
                            events.show_osc()
                        elseif user_opts.visibility ~= "always" and not state.keeponpause_active and user_opts.deadzone_hide ~= "timeout" then
                            events.hide_osc()
                        end
                    end
                else
                    events.show_osc()
                    if ctx.win_ctrl.window_controls_enabled(ctx) then events.show_wc() end
                end
            end
            state.last_mouseX, state.last_mouseY = mouseX, mouseY

            local n = state.active_element
            if element_has_action(ctx.elements[n], action) then
                ctx.elements[n].eventresponder[action](ctx.elements[n])
            end
            refresh_input_area()
        end

        events.request_tick()
    end

    local function do_enable_keybindings()
        if state.enabled then
            if not state.showhide_enabled then
                mp.enable_key_bindings("showhide", "allow-vo-dragging+allow-hide-cursor")
                mp.enable_key_bindings("showhide_wc", "allow-vo-dragging+allow-hide-cursor")
                mp.enable_key_bindings("showhide_sidebar", "allow-vo-dragging+allow-hide-cursor")
            end
            state.showhide_enabled = true
        end
    end

    local function enable_osc(enable)
        state.enabled = enable
        if enable then
            do_enable_keybindings()
        else
            events.hide_osc()
            events.hide_wc()
            if state.showhide_enabled then
                mp.disable_key_bindings("showhide")
                mp.disable_key_bindings("showhide_wc")
                mp.disable_key_bindings("showhide_sidebar")
            end
            state.showhide_enabled = false
        end
    end

    local function render()
        msg.trace("rendering")
        ms.frame = ms.frame + 1
        ctx.frame_cache = {}
        local current_screen_sizeX = state.osd_dimensions.w
        local current_screen_sizeY = state.osd_dimensions.h
        local mouseX, mouseY = M.get_virt_mouse_pos(ctx)
        local now = mp.get_time()

        if state.screen_sizeX ~= current_screen_sizeX or state.screen_sizeY ~= current_screen_sizeY then
            events.request_init_resize()
            state.screen_sizeX = current_screen_sizeX
            state.screen_sizeY = current_screen_sizeY
        end

        if state.active_element then
            events.request_tick()
        elseif state.initREQ and (not state.resize_active or #ctx.elements == 0) then
            osc_init()
            state.initREQ = false
            if (state.last_mouseX == nil or state.last_mouseY == nil) and not (mouseX == nil or mouseY == nil or mouseX == -1 or mouseY == -1) then
                state.last_mouseX, state.last_mouseY = mouseX, mouseY
            end
        end

        local function run_fade(anitype_key, anistart_key, animation_key, set_visible)
            local anitype = state[anitype_key]
            if anitype == nil then
                kill_animation(anitype_key, anistart_key, animation_key)
                return
            end
            if state[anistart_key] == nil then state[anistart_key] = now end
            local fadelen = user_opts.fadeduration / 1000
            if now < state[anistart_key] + fadelen then
                local p = (now - state[anistart_key]) / fadelen
                if anitype == "in" then
                    set_visible(true)
                    state[animation_key] = 255 * (1 - p) ^ 3
                elseif anitype == "out" then
                    state[animation_key] = 255 * p * p
                end
            else
                if anitype == "out" then set_visible(false) end
                kill_animation(anitype_key, anistart_key, animation_key)
            end
        end
        run_fade("anitype", "anistart", "animation", osc_visible)
        run_fade("wc_anitype", "wc_anistart", "wc_animation", wc_visible)

        for _, cords in pairs(osc_param.areas["showhide"] or {}) do
            M.set_virt_mouse_area(ctx, cords.x1, cords.y1, cords.x2, cords.y2, "showhide")
        end
        if osc_param.areas["showhide_wc"] then
            for _, cords in pairs(osc_param.areas["showhide_wc"]) do
                M.set_virt_mouse_area(ctx, cords.x1, cords.y1, cords.x2, cords.y2, "showhide_wc")
            end
        else
            M.set_virt_mouse_area(ctx, 0, 0, 0, 0, "showhide_wc")
        end
        osc_param.areas["showhide_sidebar"] = nil
        M.set_virt_mouse_area(ctx, 0, 0, 0, 0, "showhide_sidebar")
        do_enable_keybindings()

        local function update_input_area(area_name, visible, enabled_key, enable_fn)
            local areas = osc_param.areas[area_name]
            if not areas then return end
            for _, cords in ipairs(areas) do
                if visible then M.set_virt_mouse_area(ctx, cords.x1, cords.y1, cords.x2, cords.y2, area_name) end
                if visible ~= state[enabled_key] then
                    if visible then enable_fn() else mp.disable_key_bindings(area_name) end
                    state[enabled_key] = visible
                end
            end
        end

        local menu = ms.active
        local want_input = state.osc_visible or (menu ~= nil)
        if want_input ~= state.input_enabled then
            for _, name in ipairs(input_areas) do
                if want_input then mp.enable_key_bindings(name, state.cursor_hide_flag)
                else mp.disable_key_bindings(name) end
            end
            state.input_enabled = want_input
        end
        refresh_input_area()

        update_input_area("window-controls", state.wc_visible, "windowcontrols_buttons", function()
            mp.enable_key_bindings("window-controls", state.cursor_hide_flag)
        end)
        update_input_area("window-controls-title", state.wc_visible, "windowcontrols_title", function()
            mp.enable_key_bindings("window-controls-title", state.cursor_hide_flag and "allow-vo-dragging+allow-hide-cursor" or "allow-vo-dragging")
        end)
        update_input_area("window-controls-ontop", state.wc_visible, "windowcontrols_ontop", function()
            mp.enable_key_bindings("window-controls-ontop", state.cursor_hide_flag)
        end)

        local function run_autohide(showtime_key, hide_fn, hide_areas)
            local hide_timeout = get_hidetimeout()
            if state[showtime_key] == nil or hide_timeout < 0 then return end
            local timeout = state[showtime_key] + (hide_timeout / 1000) - now
            if timeout <= 0 and get_touchtimeout() <= 0 then
                local element_blocks_hide = state.control_drag or ms.active or state.volume_pinned or state.deck_focus or (state.active_element and M.mouse_in_area(ctx, hide_areas))
                if not element_blocks_hide and (not user_opts.keep_with_cursor or not M.mouse_in_area(ctx, hide_areas)) then
                    hide_fn()
                end
            else
                if not state.hide_timer then state.hide_timer = mp.add_timeout(0, tick) end
                if timeout < state.hide_timer.timeout then
                    state.hide_timer.timeout = timeout
                    state.hide_timer:kill()
                    state.hide_timer:resume()
                end
            end
        end

        local osc_areas = { "input" }
        local wc_areas = { "window-controls", "window-controls-title", "window-controls-ontop" }
        if not user_opts.windowcontrols_independent then
            osc_areas = { "input", "window-controls", "window-controls-title", "window-controls-ontop" }
            wc_areas = osc_areas
        end

        if state.hide_timer then state.hide_timer.timeout = math.huge end
        if menu then state.showtime = now end
        if not state.keeponpause_active and not state.home_visible and not state.online_form and not (menu and menu.workspace) then
            run_autohide("showtime", events.hide_osc, osc_areas)
        end
        if not state.home_visible then
            run_autohide("wc_showtime", events.hide_wc, wc_areas)
        end

        if ms.closing and (not (state.osc_visible or ms.closing.workspace) or mp.get_time() - ms.closing.closing >= 0.12) then
            ms.closing = nil
            events.request_tick()
        end

        if ctx.theme.step_animation and ctx.theme.step_animation(ctx) then
            events.request_tick()
        end

        if ctx.glass_blur.path then
            local rects = {}
            if shader.active(ctx) and state.glass_ui and not state.home_visible then
                local p = state.panel_rect
                if p and state.osc_visible and not (menu and menu.workspace) then
                    if shader.in_video(ctx, p.x1, p.y1, p.x2, p.y2, ctx.glass_look.refraction) then
                        rects[#rects + 1] = { p.x1, p.y1, p.x2 - p.x1, p.y2 - p.y1, p.r, 1 - (state.animation or 0) / 255, false, true }
                    end
                    local v = state.volume_rect
                    if v and shader.in_video(ctx, v.x1, v.y1, v.x2, v.y2, ctx.glass_look.refraction) then
                        rects[#rects + 1] = { v.x1, v.y1, v.x2 - v.x1, v.y2 - v.y1, v.r, 1 - (state.animation or 0) / 255, false, true }
                    end
                end
                for _, key in ipairs({ "wc_rect", "wt_rect" }) do
                    local w = state[key]
                    if w and state.wc_visible and shader.in_video(ctx, w.x1, w.y1, w.x2, w.y2, ctx.glass_look.refraction) then
                        rects[#rects + 1] = { w.x1, w.y1, w.x2 - w.x1, w.y2 - w.y1, w.r, 1 - (state.wc_animation or 0) / 255 }
                    end
                end
            end
            local m = ms.active or ms.closing
            local g = m and (state.osc_visible or m.workspace) and shader.active(ctx) and ctx.menu_rend.menu_visual_rect(ctx, m)
            if g and shader.in_video(ctx, g[1], g[2], g[1] + g[3], g[2] + g[4], ctx.glass_look.refraction) then
                if #rects >= 4 then rects[4] = g else rects[#rects + 1] = g end
            end
            shader.update(ctx, rects)
        end

        local ass = assdraw.ass_new()

        if state.home_visible then
            local W, H = osc_param.playresx, osc_param.playresy
            ass:new_event()
            ass:append("{\\rDefault\\an7\\bord0\\shad0\\blur0\\1c&H100B0A&\\1a&H00&}")
            ass:pos(0, 0)
            ass:draw_start()
            ass:rect_cw(0, 0, W, H)
            ass:draw_stop()

            local cx, cy = W / 2, H / 2
            local contrast = ctx.glass_look.contrast
            local function halo(hx, hy, rw, rh, bgr, alpha, blur)
                ass:new_event()
                ass:append(string.format("{\\rDefault\\an5\\bord0\\shad0\\blur%d\\1c&H%s&\\1a&H%02X&}",
                    blur, bgr, contrast and math.min(0xEE, alpha + 0x22) or alpha))
                ass:pos(hx, hy)
                ass:draw_start()
                ass:round_rect_cw(0, 0, rw, rh, math.min(rw, rh) / 2)
                ass:draw_stop()
            end
            halo(cx - 88, cy - 26, math.min(W * 0.62, 460), math.min(H * 0.55, 290), ctx.glass_look.aurora_primary_bgr or "ED3A7C", 0xCC, 130)
            halo(cx + 104, cy + 56, math.min(W * 0.62, 460), math.min(H * 0.52, 270), ctx.glass_look.aurora_secondary_bgr or "F8BD38", 0xD0, 135)
        end

        if state.osc_visible or state.wc_visible then
            elem_mod.render_elements(ctx, ass, state.osc_visible and not (menu and menu.workspace), state.wc_visible)
        end

        if menu then
            if state.osc_visible or menu.workspace then ctx.menu_rend.render_menu(ctx, ass, menu)
            else ctx.menu_mgr.close_menu() end
        end
        if ms.closing and (state.osc_visible or ms.closing.workspace) then
            ctx.menu_rend.render_menu(ctx, ass, ms.closing)
        end
        ctx.menu_rend.menu_covers_sync(ctx)

        if user_opts.persistent_progress or state.persistent_progress_toggle then
            seekbar.render_persistent_progress(ctx, ass)
        end

        set_osd(state.osd, osc_param.playresy * osc_param.display_aspect, osc_param.playresy, ass.text, 1000)
        ctx.frame_cache = nil
    end

    tick = function()
        state.tick_last_time = mp.get_time()
        if state.marginsREQ == true then
            update_margins()
            state.marginsREQ = false
        end

        if not state.enabled then
            idle_logo.clear(ctx)
            return
        end

        if state.home_visible then
            state.osc_visible = true
            state.animation = nil
            state.anitype = nil
            if ctx.win_ctrl.window_controls_enabled(ctx) then
                state.wc_visible = true
                state.wc_animation = nil
                state.wc_anitype = nil
            end
            render()
            render_wipe(state.logo_osd)
            idle_logo.sync(ctx)
        elseif (state.fullscreen and user_opts.showfullscreen) or (not state.fullscreen and user_opts.showwindowed) then
            idle_logo.clear(ctx)
            if ms.active and ms.active.pinned then ctx.menu_mgr.close_menu() end
            render_wipe(state.logo_osd)
            render()
        else
            idle_logo.clear(ctx)
            shader.update(ctx, {})
            render_wipe(state.osd)
            render_wipe(state.logo_osd)
        end

        local function tick_animation(anitype_key, anistart_key, animation_key, allow_idle)
            if state[anitype_key] ~= nil then
                if (allow_idle or not state.home_visible) and
                    (not state[anistart_key] or
                     mp.get_time() < 1 + state[anistart_key] + user_opts.fadeduration / 1000) then
                    events.request_tick()
                else
                    kill_animation(anitype_key, anistart_key, animation_key)
                end
            end
        end
        tick_animation("anitype", "anistart", "animation")
        tick_animation("wc_anitype", "wc_anistart", "wc_animation", ctx.win_ctrl.window_controls_enabled(ctx))
    end

    function events.set_tick_delay(_, display_fps)
        if not user_opts.tick_delay_follow_display_fps or type(display_fps) ~= "number"
            or display_fps ~= display_fps or display_fps < 1 or display_fps > 1000 then
            ctx.tick_delay = user_opts.tick_delay
            return
        end
        ctx.tick_delay = 1 / display_fps
    end

    local function always_on(val)
        if state.enabled then
            if val then
                events.show_osc()
                events.show_wc()
            else
                events.hide_osc()
                events.hide_wc()
            end
        end
    end

    function events.visibility_mode(mode, no_osd)
        if mode == "cycle" then
            for i, allowed_mode in ipairs(state.visibility_modes) do
                if i == #state.visibility_modes then
                    mode = state.visibility_modes[1]
                    break
                elseif user_opts.visibility == allowed_mode then
                    mode = state.visibility_modes[i + 1]
                    break
                end
            end
        end

        if mode == "auto" then
            always_on(false)
            enable_osc(true)
        elseif mode == "always" then
            enable_osc(true)
            always_on(true)
        elseif mode == "never" then
            enable_osc(false)
            state.osc_visible = false
            state.wc_visible = false
            shader.update(ctx, {})
        else
            msg.warn("Ignoring unknown visibility mode '" .. tostring(mode) .. "'")
            return
        end

        user_opts.visibility = mode
        mp.set_property_native("user-data/osc/visibility", mode)

        if not no_osd and (tonumber(mp.get_property("osd-level")) or 0) >= 1 then
            mp.osd_message("OSC visibility: " .. mode)
        end

        mp.disable_key_bindings("input")
        mp.disable_key_bindings("input_wheel")
        mp.disable_key_bindings("input_mid")
        mp.disable_key_bindings("window-controls")
        mp.disable_key_bindings("window-controls-title")
        mp.disable_key_bindings("window-controls-ontop")
        state.input_enabled = false
        state.windowcontrols_buttons = false
        state.windowcontrols_title = false
        state.windowcontrols_ontop = false

        update_margins()
        events.request_tick()
    end

    function events.idlescreen_visibility(mode, no_osd)
        if mode == "cycle" then
            mode = user_opts.idlescreen and "no" or "yes"
        end
        user_opts.idlescreen = (mode == "yes")
        mp.set_property_native("user-data/osc/idlescreen", user_opts.idlescreen)
        if not no_osd and (tonumber(mp.get_property("osd-level")) or 0) >= 1 then
            mp.osd_message("OSC logo visibility: " .. tostring(mode))
        end
        events.request_tick()
    end

    events.apply_cursor_hide_flag = apply_cursor_hide_flag
    events.refresh_input_area = refresh_input_area

    local function observe_cached(property, callback)
        local key = property:gsub("-", "_")
        mp.observe_property(property, "native", function(_, value)
            state[key] = value
            callback()
        end)
    end

    local function handle_touch(_, touchpoints)
        if touchpoints then
            state.touchpoints = touchpoints
            if #touchpoints > 0 then
                state.touchtime = mp.get_time()
                state.last_touchX = touchpoints[1].x
                state.last_touchY = touchpoints[1].y
            end
        end
    end

    mp.observe_property("user-data/equalizer/sound-modes", "native", function(_, sound)
        local menu = ms.active
        if menu and (menu.kind == "sound_modes" or menu.kind == "tracks") then
            if menu.kind == "sound_modes" and not sound then ctx.menu_mgr.close_menu()
            else ctx.menu_mgr.refresh_menu_in_place() end
        end
    end)

    mp.register_event("shutdown", function()
        reset_margins()
        mp.del_property("user-data/osc")
    end)

    mp.register_event("file-loaded", function()
        state.home_visible, state.load_state = false, nil
        if ctx.acc then ctx.acc.reset_temporal(ctx) end
        if ms.active and ms.active.workspace then ctx.menu_mgr.close_menu() end
        if state.online_form then state.close_online(true) end
        elem_mod.is_image(ctx)
        state.file_loaded = true
        elem_mod.check_path_url(ctx)
        local oos = user_opts.osc_on_start
        if oos == "bottom" or oos == "both" then events.show_osc() end
        if oos == "top" or oos == "both" then events.show_wc() end
        events.request_init()
    end)

    mp.register_event("seek", function()
        if ctx.acc then ctx.acc.reset_temporal(ctx) end
    end)

    mp.register_event("start-file", function()
        events.cancel_control_drag()
        ctx.menu_mgr.cancel_slider()
        state.load_state = "loading"
        state.last_target = mp.get_property("path") or state.last_target
        mp.set_property("ab-loop-a", "no")
        mp.set_property("ab-loop-b", "no")
        events.request_init()
    end)

    mp.register_event("end-file", function(event)
        if event.reason == "stop" then
            ctx.menu_mgr.close_menu()
            if state.online_form then state.close_online(true) end
        end
        state.load_state = event.reason == "error" and "error" or nil
        events.request_init()
    end)

    mp.observe_property("paused-for-cache", "bool", function(_, value)
        state.buffering = value
        events.request_tick()
    end)

    mp.observe_property("track-list", "native", function(_, track_list)
        state.audio_track_count = 0
        state.sub_track_count = 0
        for _, track in pairs(track_list or {}) do
            if track.type == "audio" then state.audio_track_count = state.audio_track_count + 1
            elseif track.type == "sub" then state.sub_track_count = state.sub_track_count + 1 end
        end
        events.request_init()
    end)

    local function window_title_changed()
        if user_opts.show_window_title then events.request_init() end
    end
    mp.observe_property("title", "string", window_title_changed)
    mp.observe_property("media-title", "string", window_title_changed)
    observe_cached("playlist-count", events.request_init)
    observe_cached("playlist-pos-1", events.request_init)
    observe_cached("chapter-list", function()
        state.chapter_list = state.chapter_list or {}
        table.sort(state.chapter_list, function(a, b) return a.time < b.time end)
        events.request_init()
    end)
    observe_cached("duration", function()
        if user_opts.automatickeyframemode then
            user_opts.seekbarkeyframes = (state.duration or 0) > user_opts.automatickeyframelimit
        end
        if (state.duration or 0) >= 3600 or (user_opts.livemarkers and state.chapter_list[1]) then
            events.request_init()
        end
    end)
    -- Track selection and position can arrive in the same input cycle. Apply the
    -- clearance after the observers have received the new user position.
    local function request_margins()
        state.marginsREQ = true
        events.request_tick()
    end
    mp.observe_property("sid", "native", request_margins)
    mp.observe_property("sub-visibility", "bool", request_margins)

    mp.register_event("seek", function()
        if state.file_loaded then
            state.file_loaded = false
            return
        end
        if user_opts.osc_on_seek and not (state.file_loop and mp.get_property_number("time-pos", -1) == 0) then
            events.show_osc()
        end
    end)

    mp.observe_property("seeking", "native", function()
        if user_opts.osc_on_seek then reset_timeout() end
    end)

    observe_cached("fullscreen", function()
        state.marginsREQ = true
        events.request_init_resize()
    end)
    observe_cached("border", events.request_init_resize)
    observe_cached("title-bar", events.request_init_resize)
    observe_cached("window-maximized", events.request_init_resize)
    -- idle-active drops at start-file, before a slow URL has any playback controls.
    -- Keep the launcher and its Cancel action until file-loaded delivers the media.
    observe_cached("idle-active", function()
        if state.idle_active then state.home_visible = true end
        events.request_init()
    end)

    mp.observe_property("user-data/mpv/console/open", "bool", function(_, val)
        if val and user_opts.visibility == "auto" and not user_opts.showonselect and not state.keeponpause_active then
            elem_mod.thumbz_hide(ctx)
            osc_visible(false)
            wc_visible(false)
        end
    end)

    mp.observe_property("display-fps", "number", events.set_tick_delay)
    mp.observe_property("display-hidpi-scale", "number", function() events.request_init_resize() end)
    observe_cached("demuxer-cache-state", events.request_tick)
    mp.observe_property("vo-configured", "bool", events.request_tick)
    mp.observe_property("glsl-shaders", "native", function(_, paths)
        shader.reconcile_shaders(ctx, paths)
    end)
    mp.observe_property("playback-time", "number", events.request_tick)
    mp.observe_property("osd-dimensions", "native", function(_, size)
        if not size then return end
        local old = state.osd_dimensions
        state.osd_dimensions = size
        if old.w ~= size.w or old.h ~= size.h or old.aspect ~= size.aspect then
            events.request_init_resize()
        else
            -- Zoom or crop changed the video margins inside the same control surface.
            events.request_init()
        end
    end)
    mp.observe_property("video-params", "native", function(_, vp)
        if not vp then return end
        local rotated = (vp.rotate or 0) % 360 ~= 0
        if rotated ~= ctx.glass_blur.rotated then
            ctx.glass_blur.rotated = rotated
            events.request_init()
        end
    end)
    observe_cached("osd-scale-by-window", events.request_init_resize)
    mp.observe_property("touch-pos", "native", handle_touch)
    local function external_control(prop)
        local d = state.control_drag
        if d and d.property == prop then
            local actual = mp.get_property_number(prop)
            if actual and math.abs(actual - d.value) > 0.00001 then events.cancel_control_drag(true) end
        end
        events.request_tick()
    end
    observe_cached("volume", function() external_control("volume") end)
    mp.observe_property("volume-max", "number", events.request_init)
    mp.observe_property("video-zoom", "number", function() external_control("video-zoom") end)
    mp.add_key_binding("F6", "focus-controls", function()
        if state.deck_focus then ctx.focus.leave(ctx) else ctx.focus.enter(ctx) end
    end)
    mp.observe_property("focused", "bool", function(_, focused)
        if focused == false then
            ctx.focus.leave(ctx)
            events.cancel_control_drag()
            ctx.menu_mgr.cancel_slider()
            if state.volume_pinned then
                state.volume_expanded, state.volume_pinned = false, false
                events.request_init()
            end
        end
    end)
    observe_cached("mute", events.request_tick)
    observe_cached("eof-reached", events.request_tick)
    observe_cached("ontop", function()
        local menu = ms.active
        if menu and (menu.kind == "more" or menu.kind == "context") then
            ctx.menu_mgr.refresh_menu_in_place()
        end
        events.request_init()
    end)
    observe_cached("speed", events.request_tick)

    mp.observe_property("chapter", "native", function(_, value)
        local was_in_chapter = (state.chapter or -1) >= 0
        state.chapter = value
        if user_opts.show_chapter_title and was_in_chapter ~= ((value or -1) >= 0) then
            events.request_init()
        else
            events.request_tick()
        end
    end)

    mp.observe_property("ab-loop-a", "native", events.request_tick)
    mp.observe_property("ab-loop-b", "native", events.request_tick)
    mp.observe_property("loop-file", "bool", function(_, val) state.file_loop = (val ~= false) end)
    mp.observe_property("sub-pos", "native", function(_, value)
        if value ~= nil and value ~= (state.osc_adjusted_subpos or state.user_subpos) then
            state.user_subpos = value
            request_margins()
        end
    end)

    mp.observe_property("pause", "bool", function(_, enabled)
        state.pause = (enabled == true)
        events.request_tick()
        if user_opts.showonpause and user_opts.visibility ~= "never" then
            state.enabled = enabled
            if enabled then
                if user_opts.keeponpause == "both" then
                    if not state.keeponpause_restore and user_opts.visibility ~= "always" then
                        state.keeponpause_restore = user_opts.visibility
                    end
                    events.visibility_mode("always", true)
                elseif user_opts.keeponpause == "bottombar" then
                    state.keeponpause_active = true
                    events.show_osc()
                else
                    events.show_osc()
                end
            else
                state.keeponpause_active = false
                if state.keeponpause_restore then
                    events.visibility_mode(state.keeponpause_restore, true)
                    state.keeponpause_restore = nil
                else
                    events.visibility_mode(user_opts.visibility, true)
                end
                local now = mp.get_time()
                if state.osc_visible then state.showtime = now end
                if state.wc_visible then state.wc_showtime = now end
            end
        end
    end)

    -- Input & hover key bindings
    mp.set_key_bindings({
        { "mouse_move",  function() process_event("mouse_move", nil) end },
        { "mouse_leave", mouse_leave },
    }, "showhide", "force")
    mp.set_key_bindings({
        { "mouse_move",  function() process_event("mouse_move", nil) end },
        { "mouse_leave", mouse_leave },
    }, "showhide_wc", "force")
    mp.set_key_bindings({
        { "mouse_move",  function() process_event("mouse_move", nil) end },
        { "mouse_leave", mouse_leave },
    }, "showhide_sidebar", "force")
    mp.set_key_bindings({
        { "mouse_move", function() process_event("mouse_move", nil) end },
    }, "menu-hover", "force")
    do_enable_keybindings()

    mp.set_key_bindings({
        { "mbtn_left",        function() process_event("mbtn_left", "up") end,        function() process_event("mbtn_left", "down") end },
        { "shift+mbtn_left",  function() process_event("shift+mbtn_left", "up") end,  function() process_event("shift+mbtn_left", "down") end },
        { "mbtn_right",       function() process_event("mbtn_right", "up") end,       function() process_event("mbtn_right", "down") end },
        { "shift+mbtn_right", function() process_event("shift+mbtn_right", "up") end, function() process_event("shift+mbtn_right", "down") end },
        { "mbtn_left_dbl", "ignore" },
        { "shift+mbtn_left_dbl", "ignore" },
        { "mbtn_right_dbl", "ignore" },
    }, "input", "force")
    mp.enable_key_bindings("input", state.cursor_hide_flag)

    mp.set_key_bindings({
        { "wheel_up",   function() process_event("wheel_up", "press") end },
        { "wheel_down", function() process_event("wheel_down", "press") end },
    }, "input_wheel", "force")
    mp.enable_key_bindings("input_wheel", state.cursor_hide_flag)

    mp.set_key_bindings({
        { "mbtn_mid", function() process_event("shift+mbtn_left", "up") end, function() process_event("shift+mbtn_left", "down") end },
    }, "input_mid", "force")
    mp.enable_key_bindings("input_mid", state.cursor_hide_flag)

    mp.set_key_bindings({
        { "mbtn_left", function() process_event("mbtn_left", "up") end, function() process_event("mbtn_left", "down") end },
    }, "window-controls", "force")
    mp.enable_key_bindings("window-controls", state.cursor_hide_flag)

    mp.set_key_bindings({
        { "mbtn_left", function() process_event("mbtn_left", "up") end, function() process_event("mbtn_left", "down") end },
    }, "window-controls-ontop", "force")
    M.set_virt_mouse_area(ctx, 0, 0, 0, 0, "window-controls-ontop")
end

return events
