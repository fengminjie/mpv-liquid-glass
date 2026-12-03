-- Element creation, layout preparation, command bindings, thumbz helpers, and element rendering.
local elem_mod = {}
local slider = require("ui.slider")

local assdraw = require("mp.assdraw")

elem_mod.menu_for_command = {
    ["script-binding select/select-aid"] = "audio",
    ["script-binding select/select-sid"] = "sub",
    ["script-binding select/select-playlist"] = "playlist",
    ["script-binding select/select-chapter"] = "chapter",
    ["script-binding select/select-audio-device"] = "audio-device",
    ["script-binding select/select-watch-history"] = "recent",
    ["script-binding select/menu"] = "more",
}

function elem_mod.thumbz_hover(ctx, time, x, y)
    ctx.thumbz.shown = true
    ctx.mp.commandv("script-message-to", "thumbz", "hover", time, x, y)
end

function elem_mod.thumbz_hide(ctx)
    if ctx.thumbz.shown then
        ctx.thumbz.shown = false
        ctx.mp.commandv("script-message-to", "thumbz", "hide")
    end
end

function elem_mod.is_image(ctx)
    local t = ctx.mp.get_property_native("current-tracks/video")
    ctx.state.is_image = t ~= nil and t.image == true and t.albumart ~= true
end

function elem_mod.get_ytdl_format(ctx)
    local fmt = ctx.mp.get_property("file-local-options/ytdl-format") or ctx.mp.get_property("ytdl-format") or ""
    return fmt ~= "" and ("-f " .. fmt) or "-f bestvideo+bestaudio/best"
end

function elem_mod.exec(ctx, args, callback)
    for i = #args, 1, -1 do
        if args[i] == nil or args[i] == "" then table.remove(args, i) end
    end
    ctx.msg.info("Executing: " .. table.concat(args, " "))
    ctx.mp.command_native_async({
        name = "subprocess",
        args = args,
        capture_stdout = true,
        capture_stderr = true,
    }, callback)
end

function elem_mod.check_path_url(ctx)
    local state = ctx.state
    state.is_url = false
    state.downloading = false

    local path = ctx.mp.get_property("path")
    if not path then return end

    path = path:gsub("^ytdl://https?://", "https://"):gsub("^ytdl://", "https://")
    local scheme = path:match("^([%w][%w+%-%.]*)://")
    local online_schemes = {
        http = true, https = true,
        ftp = true, ftps = true,
        rtmp = true, rtmps = true,
        rtsp = true, rtsps = true,
        mms = true, mmsh = true, mmst = true,
    }

    if scheme and online_schemes[scheme:lower()] then
        state.is_url = true
        state.url_path = path
        ctx.msg.info("URL detected.")

        if ctx.user_opts.download_button then
            ctx.msg.info("Approximating file size...")
            state.file_size_normalized = "Approximating file size..."
            elem_mod.exec(ctx, {
                "yt-dlp",
                state.is_image and "" or elem_mod.get_ytdl_format(ctx),
                "--no-download",
                "-O", "%(filesize,filesize_approx)s",
                path,
            }, function(_, result)
                local bytes = tonumber(result and result.stdout)
                if bytes then
                    state.file_size_normalized = ctx.utils.format_bytes_humanized(bytes)
                    ctx.msg.info("Download size: " .. state.file_size_normalized)
                else
                    local fs_prop = ctx.mp.get_property_osd("file-size")
                    if fs_prop and fs_prop ~= "" then
                        state.file_size_normalized = fs_prop
                        ctx.msg.info("Download size: " .. fs_prop)
                    else
                        state.file_size_normalized = "Unknown"
                        ctx.msg.info("Unable to retrieve file size.")
                    end
                end
                if ctx.events then ctx.events.request_tick() end
            end)
        end
    end
end

function elem_mod.download_done(ctx, success, _, error)
    if success then
        local path = ctx.mp.command_native({"expand-path", ctx.user_opts.download_path})
        ctx.mp.commandv("show-text", "Download saved to " .. path, "-1", "1")
        ctx.state.downloaded_once = true
        ctx.msg.info("Download completed")
    else
        ctx.mp.commandv("show-text", "Download failed - " .. (error or "Unknown error"), "-1", "1")
        ctx.msg.info("Download failed")
    end
    ctx.state.downloading = false
end

function elem_mod.new_element(ctx, name, type)
    local elements = ctx.elements
    elements[name] = {}
    elements[name].type = type
    elements[name].name = name

    elements[name].eventresponder = {}
    elements[name].visible = true
    elements[name].enabled = true
    elements[name].softrepeat = false
    elements[name].styledown = (type == "button")
    elements[name].state = {}

    if type == "button" then
        elements[name].tooltip_style = ctx.osc_styles.tooltip
    elseif type == "slider" then
        elements[name].slider = { min = { value = 0 }, max = { value = 100 } }
        elements[name].thumbnailable = false
    end

    return elements[name]
end

function elem_mod.add_layout(ctx, name)
    local elements = ctx.elements
    local user_opts = ctx.user_opts
    local osc_styles = ctx.osc_styles

    if elements[name] ~= nil then
        elements[name].layout = {}
        elements[name].layout.layer = 50
        elements[name].layout.alpha = { [1] = 0, [2] = 255, [3] = 255, [4] = 255 }
        elements[name].layout.group = "bottom"

        if elements[name].type == "button" then
            elements[name].layout.button = {
                hoverstyle = osc_styles.element_hover,
            }
        elseif elements[name].type == "slider" then
            elements[name].layout.slider = {
                border = 1,
                gap = 1,
                radius = 0,
                nibbles_top = user_opts.nibbles_top,
                nibbles_bottom = user_opts.nibbles_bottom,
                nibbles_style = user_opts.nibbles_style,
                adjust_tooltip = true,
                tooltip_style = osc_styles.tooltip,
                tooltip_an = 2,
                alpha = { [1] = 0, [2] = 255, [3] = 88, [4] = 255 },
                hoverstyle = osc_styles.element_hover:gsub("\\fscx%d+\\fscy%d+", ""),
            }
        elseif elements[name].type == "box" then
            elements[name].layout.box = { radius = 0, hexagon = false }
        end

        return elements[name].layout
    else
        ctx.msg.error("Can't add_layout to element '" .. tostring(name) .. "', doesn't exist.")
    end
end

function elem_mod.setup_bg_elements(ctx, posX, posY, osc_w, osc_h, osc_alpha3, wc_alpha3)
    elem_mod.new_element(ctx, "osc_fade_bg", "box")
    local lo = elem_mod.add_layout(ctx, "osc_fade_bg")
    lo.geometry = { x = posX, y = posY, an = 7, w = osc_w, h = osc_h }
    lo.style = ctx.osc_styles.osc_fade_bg
    lo.layer = 10
    lo.alpha[3] = osc_alpha3

    if ctx.win_ctrl.window_controls_enabled(ctx) and (ctx.user_opts.show_window_title or ctx.user_opts.window_controls) then
        elem_mod.new_element(ctx, "window_bar_alpha_bg", "box")
        lo = elem_mod.add_layout(ctx, "window_bar_alpha_bg")
        lo.geometry = { x = posX, y = -100, an = 7, w = osc_w, h = -1 }
        lo.style = ctx.osc_styles.window_fade_bg
        lo.layer = 10
        lo.group = "top"
        lo.alpha[3] = wc_alpha3
    end
end

function elem_mod.run_command(ctx, command, element_name)
    local kind = ctx.user_opts.modern_menus and elem_mod.menu_for_command[command:match("^%s*(.-)%s*$")]
    if kind then
        ctx.menu_mgr.open_menu(kind, element_name)
    elseif command:find("screenshot", 1, true) then
        ctx.shader.screenshot_without_glass(ctx, command)
    else
        ctx.mp.command(command)
    end
end

function elem_mod.bind_buttons(ctx, element_name, use_down)
    local ev = use_down and "_down" or "_up"
    local user_opts = ctx.user_opts
    local elements = ctx.elements
    for _, button in ipairs({ "mbtn_left", "mbtn_right" }) do
        local command = user_opts[element_name .. "_" .. button .. "_command"]
        if command ~= nil and command ~= "" and command ~= "ignore" then
            elements[element_name].eventresponder[button .. ev] = function()
                elem_mod.run_command(ctx, command, element_name)
            end
        end
    end
    local mid_command = user_opts[element_name .. "_mbtn_mid_command"]
    if mid_command ~= nil and mid_command ~= "" and mid_command ~= "ignore" then
        elements[element_name].eventresponder["shift+mbtn_left_down"] = function()
            elem_mod.run_command(ctx, mid_command, element_name)
        end
    end
    for _, button in ipairs({ "wheel_up", "wheel_down" }) do
        local command = user_opts[element_name .. "_" .. button .. "_command"]
        if command ~= nil and command ~= "" and command ~= "ignore" then
            elements[element_name].eventresponder[button .. "_press"] = function()
                elem_mod.run_command(ctx, command, element_name)
            end
        end
    end
end

function elem_mod.prepare_elements(ctx)
    local M = ctx.math
    local surface = ctx.surface
    local user_opts = ctx.user_opts
    local elements2 = {}

    for _, element in pairs(ctx.elements) do
        if element.layout ~= nil and element.visible then
            table.insert(elements2, element)
        end
    end
    ctx.elements = elements2

    table.sort(ctx.elements, function(a, b)
        return a.layout.layer < b.layout.layer
    end)

    for _, element in pairs(ctx.elements) do
        local elem_geo = element.layout.geometry
        local hitbox_w = elem_geo.w

        if (element.name == "title" or element.name == "chapter_title") and type(element.content) == "function" then
            local style = ctx.state.glass_ui and element.name == "title" and ctx.osc_styles.glass_title or ctx.osc_styles[element.name]
            local width = M.estimate_text_width(ctx, element.content(), style)
            if width > 0 then hitbox_w = math.min(width, hitbox_w) end
        end

        local hitbox_h = elem_geo.h
        if element.name == "volumebar" or element.name == "zoom_control" then
            if element.layout.slider.vertical then hitbox_w = math.max(44, hitbox_w)
            else hitbox_h = math.max(44, hitbox_h) end
        end
        local bX1, bY1, bX2, bY2 = M.get_hitbox_coords(elem_geo.x, elem_geo.y, elem_geo.an, hitbox_w, hitbox_h)
        element.hitbox = { x1 = bX1, y1 = bY1, x2 = bX2, y2 = bY2 }

        local style_ass = assdraw.ass_new()
        style_ass:append("{}")
        style_ass:new_event()
        local offset = element.layout.button and element.layout.button.text_offset_x or 0
        local offset_y = element.layout.button and element.layout.button.text_offset_y or 0
        style_ass:pos(elem_geo.x + offset, elem_geo.y + offset_y)
        style_ass:an(elem_geo.an)
        style_ass:append(element.layout.style)
        element.style_ass = style_ass

        local static_ass = assdraw.ass_new()
        if element.type == "box" then
            local box = element.layout.box
            static_ass:draw_start()
            surface.ass_draw_rr_h_cw(static_ass, 0, 0, elem_geo.w, elem_geo.h, box.radius, box.hexagon)
            if box.ring then
                static_ass:round_rect_ccw(box.ring, box.ring, elem_geo.w - box.ring, elem_geo.h - box.ring, math.max(0, box.radius - box.ring))
            end
            static_ass:draw_stop()
        elseif element.type == "slider" then
            local slider_lo = element.layout.slider
            if slider_lo.vertical then
                local _, handle_height = slider.handle_size(ctx, element)
                local pad = handle_height / 2
                element.slider.min.ele_pos = elem_geo.h - pad
                element.slider.max.ele_pos = pad
                element.slider.min.glob_pos = element.hitbox.y1 + element.slider.min.ele_pos
                element.slider.max.glob_pos = element.hitbox.y1 + element.slider.max.ele_pos
            else
                local pad = element.name == "persistent_seekbar" and 0 or slider.handle_size(ctx, element) / 2
                element.slider.min.ele_pos = math.max(slider_lo.border or 0, pad)
                element.slider.max.ele_pos = elem_geo.w - element.slider.min.ele_pos
                element.slider.min.glob_pos = element.hitbox.x1 + element.slider.min.ele_pos
                element.slider.max.glob_pos = element.hitbox.x1 + element.slider.max.ele_pos
            end

            static_ass:draw_start()
            static_ass:rect_cw(0, 0, elem_geo.w, elem_geo.h)
            static_ass:rect_ccw(0, 0, elem_geo.w, elem_geo.h)
        end

        element.static_ass = static_ass

        if not element.enabled then
            if element.name ~= "seekbar" then
                element.layout.alpha[1] = 215
            end
            if not (element.name == "sub_track" or element.name == "audio_track" or element.name == "playlist") then
                element.eventresponder = nil
            end
        end

        if element.off then
            element.layout.alpha[1] = 100
        end
    end
end

-- A picker can stay open while its deck button moves into More on resize.
function elem_mod.visible_menu_anchor(ctx, name)
    if not name then return nil end
    local more
    for _, element in ipairs(ctx.elements) do
        if element.hitbox then
            if element.name == name then return element end
            if element.name == "more" then more = element end
        end
    end
    if name == "speed" or name == "audio_track" or name == "enhance" then return more end
end

function elem_mod.render_elements(ctx, master_ass, osc_vis, wc_vis)
    local M = ctx.math
    local state = ctx.state
    local user_opts = ctx.user_opts
    local osc_styles = ctx.osc_styles
    local hover_effects = ctx.hover_effects
    local elements = ctx.elements
    local seekbar = ctx.seekbar
    local surface = ctx.surface
    local icons_mod = ctx.icons_mod
    local thumbz = ctx.thumbz
    local bidi = ctx.locales_data.bidi
    local menu = ctx.menu_state.active
    local menu_anchor = menu and not menu.closing and elem_mod.visible_menu_anchor(ctx, menu.anchor)
    local parts = {}
    local active_tip_name = nil
    local TOOLTIP_DELAY = 1.0

    local function render_element(n)
        local element = elements[n]
        local is_top = element.layout.group == "top"
        if (is_top and not wc_vis) or (not is_top and not osc_vis) then return end

        local anim_override = nil
        if is_top then
            anim_override = state.wc_animation or 0
        end

        local style_ass = assdraw.ass_new()
        style_ass:merge(element.style_ass)
        local eff_alpha = element.layout.alpha
        local raw_style = element.layout.style
        if type(raw_style) == "string" and (eff_alpha[3] == 255 or eff_alpha[4] == 255) then
            local s3 = eff_alpha[3] == 255 and raw_style:match("\\3a&H(%x+)&")
            local s4 = eff_alpha[4] == 255 and raw_style:match("\\4a&H(%x+)&")
            if s3 or s4 then
                eff_alpha = {
                    eff_alpha[1],
                    eff_alpha[2],
                    s3 and tonumber(s3, 16) or eff_alpha[3],
                    s4 and tonumber(s4, 16) or eff_alpha[4],
                }
            end
        end
        M.ass_append_alpha(ctx, style_ass, eff_alpha, 0, nil, anim_override)

        if element.eventresponder and (state.active_element == n) then
            if element.eventresponder.render ~= nil then
                element.eventresponder.render(element)
            end
            if M.mouse_hit(ctx, element) then
                if element.styledown then
                    local down_style = osc_styles.element_down
                    if element.name == "title" or element.name == "chapter_title" or element.name == "time_codes" or element.name == "speed" or element.name == "cache_info" or element.name == "time_pos" or element.name == "time_end" then
                        down_style = down_style:gsub("\\fscx%d+\\fscy%d+", "")
                    end
                    style_ass:append(down_style)
                end
                if element.softrepeat and state.mouse_down_counter >= 15 and state.mouse_down_counter % 5 == 0 then
                    local repeat_action = element.eventresponder[state.active_event_source .. "_down"]
                        or element.eventresponder[state.active_event_source .. "_up"]
                    if repeat_action then repeat_action(element); element.state.repeated = true end
                end
                state.mouse_down_counter = state.mouse_down_counter + 1
            end
        end

        local elem_ass = assdraw.ass_new()
        local menu_active = element == menu_anchor
        local selected = state.glass_ui and element.enabled and element.type == "button" and not element.no_hover and (
            menu_active
            or (element.name == "volume_read" and state.volume_pinned)
            or (element.name == "vol_ctrl" and state.mute)
            or (element.name == "fullscreen" and state.fullscreen)
            or (element.name == "ontop" and state.ontop))

        if element.type == "button" and not element.no_hover and (hover_effects.box or selected)
            and element.name ~= "title"
            and element.name ~= "chapter_title"
            and element.name ~= "time_codes"
            and element.name ~= "time_pos"
            and element.name ~= "time_end"
            and element.name ~= "cache_info" then
            local is_clickable = element.eventresponder and (
                element.eventresponder["mbtn_left_down"] ~= nil or
                element.eventresponder["mbtn_left_up"] ~= nil
            )
            local hb = element.hover_box
            local hovering = (hb and M.mouse_hit_coords(ctx, hb.x1, hb.y1, hb.x2, hb.y2) or M.mouse_hit(ctx, element)) and is_clickable and element.enabled

            local now = ctx.mp.get_time()
            local grow, fade_in = 1, 0
            if state.glass_ui then
                if hovering then
                    element.state.hover_t = element.state.hover_t or now
                    element.state.hover_out = nil
                    local t = now - element.state.hover_t
                    if ctx.glass_look.motion then
                        grow = 0.9 + 0.1 * M.spring(t) - (state.mouse_down_counter > 0 and 0.03 or 0)
                        if t < 0.6 and ctx.events then ctx.events.request_tick() end
                    end
                    fade_in = math.floor(255 * (1 - M.ease_out(t / 0.1)) + 0.5)
                    if t < 0.1 and ctx.events then ctx.events.request_tick() end
                elseif element.state.hover_t and not menu_active then
                    element.state.hover_t = nil
                    element.state.hover_out = now
                end
                local out = element.state.hover_out
                if out then
                    local p = (now - out) / 0.14
                    if p >= 1 or not is_clickable or not element.enabled then
                        element.state.hover_out = nil
                    else
                        fade_in = math.floor(255 * p * p + 0.5)
                        if ctx.events then ctx.events.request_tick() end
                    end
                end
            end

            if hovering or element.state.hover_out or menu_active or selected then
                local hx1, hy1, hx2, hy2
                if hb then hx1, hy1, hx2, hy2 = hb.x1, hb.y1, hb.x2, hb.y2
                else hx1, hy1, hx2, hy2 = M.get_element_hitbox(element) end
                local pad = element.hover_pad ~= nil and element.hover_pad or 6
                local held = hovering and state.mouse_down_counter > 0
                local active_only = menu_active and not hovering and not element.state.hover_out
                local hover_base_alpha = held and (255 - math.floor(math.max(0, math.min(100, user_opts.button_held_box_alpha)) * 2.55)) or (active_only and 0xDF or (element.hover_alpha or 0xE6))
                if active_only then grow, fade_in = 1, 0 end
                local hover_radius = element.hover_radius ~= nil and element.hover_radius or 4
                local mx_, my_ = (hx1 + hx2) / 2, (hy1 + hy2) / 2
                local hw, hh = (hx2 - hx1) / 2 + pad, (hy2 - hy1) / 2 + pad
                hw, hh = hw * grow, hh * grow
                elem_ass:append("{}")
                elem_ass:new_event()
                elem_ass:pos(0, 0)
                elem_ass:an(7)
                M.ass_append_alpha(ctx, elem_ass, { [1] = M.mult_alpha(hover_base_alpha, fade_in), [2] = 255, [3] = 255, [4] = 255 }, element.layout.alpha[1], nil, anim_override)
                local hover_style = element.hover_color
                    and "{\\blur0\\bord0\\1c&H" .. M.osc_color_convert(element.hover_color) .. "&}"
                    or osc_styles.hover_bg
                if selected then
                    if ctx.glass_look.contrast then
                        hover_style = "{\\blur0\\bord0\\1c&H" .. ctx.glass_look.selected_bgr .. "&}"
                        M.ass_append_alpha(ctx, elem_ass, {ctx.glass_look.selected_alpha, 255, 255, 255}, element.layout.alpha[1], nil, anim_override)
                    else
                        hover_style = "{\\blur0\\bord0.85\\1c&H" .. ctx.glass_look.selected_bgr .. "&\\3c&HFFFFFF&}"
                        M.ass_append_alpha(ctx, elem_ass, {ctx.glass_look.selected_alpha, 255, 0x58, 255}, element.layout.alpha[1], nil, anim_override)
                    end
                end
                elem_ass:append(hover_style)
                elem_ass:draw_start()
                elem_ass:round_rect_cw(mx_ - hw, my_ - hh, mx_ + hw, my_ + hh, math.min(hover_radius * grow, hw, hh))
                elem_ass:draw_stop()
            end
        end

        elem_ass:merge(style_ass)

        if element.type ~= "button" then
            elem_ass:merge(element.static_ass)
        end

        if element.type == "slider" then
            if element.name ~= "persistent_seekbar" then
                local slider_lo = element.layout.slider
                local elem_geo = element.layout.geometry

                seekbar.draw_nibbles(ctx, element, elem_ass)

                elem_ass:draw_stop()
                elem_ass:merge(element.style_ass)
                M.ass_append_alpha(ctx, elem_ass, element.layout.alpha, 0, nil, anim_override)
                elem_ass:merge(element.static_ass)

                local handle_x, half_w, half_h, is_active = seekbar.get_handle_pos(ctx, element)
                seekbar.draw_progress(ctx, element, elem_ass)
                seekbar.draw_ranges(ctx, element, elem_ass, handle_x, half_w)
                seekbar.draw_ab_loop_range(ctx, element, elem_ass)
                seekbar.draw_handle(ctx, element, elem_ass, handle_x, half_w, half_h, anim_override, is_active)

                elem_ass:draw_stop()

                if element.slider and element.slider.tooltipF ~= nil and element.enabled then
                    local force_seek_tooltip = user_opts.force_seek_tooltip
                        and element.name == "seekbar"
                        and element.eventresponder["mbtn_left_down"]
                        and element.state.mbtnleft
                        and state.mouse_down_counter > 0
                        and state.playing_and_seeking

                    if M.mouse_hit(ctx, element) or force_seek_tooltip then
                        local sliderpos = M.get_slider_value(ctx, element)
                        local tooltiplabel = element.slider.tooltipF(sliderpos)
                        local an = slider_lo.tooltip_an
                        local ty
                        if an == 2 then
                            local sb = state.seekbar_element
                            local ref_el = (element.name == "volumebar" and sb and sb.hitbox) and sb or element
                            local image_mode_offset = (ref_el == element) and 10 or 0
                            local anchor_offset = (ref_el == element) and (elem_geo.h / 2) or 0
                            ty = ref_el.hitbox.y1 + anchor_offset - user_opts.tooltip_height_offset - image_mode_offset
                        else
                            ty = element.hitbox.y1 + elem_geo.h / 2 - user_opts.tooltip_height_offset
                        end
                        if an == 2 and state.tooltip_y then ty = state.tooltip_y end

                        local tx = M.get_virt_mouse_pos(ctx)
                        local osd_w = M.frame_number(ctx, "osd-width")
                        local r_w, r_h = M.get_virt_scale_factor(ctx)

                        local tooltip_width = M.estimate_text_width(ctx, tooltiplabel, slider_lo.tooltip_style)
                        local chapter_text = nil
                        local chapter_width = 0

                        if osd_w and r_w > 0 then
                            if element.name == "seekbar" and user_opts.chapter_fmt ~= "no" then
                                local dur = state.duration or 0
                                if dur > 0 then
                                    local ch = seekbar.get_chapter(ctx, sliderpos * dur / 100)
                                    if ch and ch.title and ch.title ~= "" then
                                        chapter_text = string.format(user_opts.chapter_fmt, ch.title)
                                        chapter_width = M.estimate_text_width(ctx, chapter_text, slider_lo.tooltip_style)
                                    end
                                end
                            end

                            if slider_lo.adjust_tooltip or (element.thumbnailable and not thumbz.disabled) then
                                local max_text_width = math.max(tooltip_width, chapter_width)
                                local margin = 10 * r_w
                                local half_width = max_text_width / 2
                                local min_x = margin + half_width
                                local max_x = ctx.osc_param.playresx - margin - half_width
                                tx = math.min(max_x, math.max(min_x, tx))
                            end
                        end

                        if element.name == "seekbar" then
                            state.sliderpos = sliderpos
                        end

                        local tooltip_fs = user_opts.tooltip_font_size
                        local pad_v = 3
                        local gap = 5
                        local current_y = ty - tooltip_fs - pad_v - gap

                        if element.thumbnailable and not thumbz.disabled and osd_w then
                            local thumb_pad = user_opts.thumbnail_box_padding
                            local thumb_radius = user_opts.thumbnail_box_radius > 0 and user_opts.thumbnail_box_radius or 0
                            local hover_sec = state.duration and (state.duration * sliderpos / 100) or 0
                            local margin_x = 18 / r_w
                            local thumb_x = math.min(osd_w - thumbz.width - margin_x, math.max(margin_x, tx / r_w - thumbz.width / 2))
                            thumb_x = math.floor(thumb_x + 0.5)
                            local thumb_y_px = current_y - (thumb_pad * r_h) - (thumbz.height * r_h)

                            if state.anitype == nil then
                                surface.glass_rect(ctx, elem_ass, (thumb_x - thumb_pad) * r_w, thumb_y_px - thumb_pad * r_h,
                                    (thumbz.width + 2 * thumb_pad) * r_w, (thumbz.height + 2 * thumb_pad) * r_h, thumb_radius, {
                                        color = user_opts.thumbnail_box_color,
                                        fill_alpha = 0,
                                        edge_alpha = M.opacity_alpha(18),
                                        rim = false,
                                        shadow_blur = 16,
                                        shadow_y = 6,
                                        shadow_alpha = 0xA0,
                                    })
                                elem_mod.thumbz_hover(ctx, hover_sec, thumb_x, math.floor(thumb_y_px / r_h + 0.5))
                            end

                            tx = (thumb_x + thumbz.width / 2) * r_w
                            an = 2
                            current_y = thumb_y_px - (thumb_pad * r_h) - gap
                        end

                        if chapter_text and r_w > 0 then
                            local chapter_y = current_y - pad_v
                            surface.draw_tooltip(ctx, elem_ass, tx, chapter_y, chapter_width, slider_lo.tooltip_style, chapter_text, slider_lo.alpha)
                        end

                        surface.draw_tooltip(ctx, elem_ass, tx, ty, tooltip_width, slider_lo.tooltip_style, tooltiplabel, slider_lo.alpha)
                    elseif element.thumbnailable then
                        elem_mod.thumbz_hide(ctx)
                    end
                end
            end
        elseif element.type == "button" then
            local buttontext
            if type(element.content) == "function" then
                buttontext = element.content()
            elseif element.content ~= nil then
                buttontext = element.content
            end
            buttontext = icons_mod.render_icons(ctx, buttontext, element.layout.style)
            local is_vector_icon = type(buttontext) == "string" and buttontext:find("\\p1", 1, true) ~= nil
            local liquid_halo = state.glass_ui and not state.home_visible and not state.online_form
                and ctx.glass_look.refraction and (ctx.glass_look.soft_focus or 0) < 0.5
                and not ctx.glass_look.contrast and not is_vector_icon
                and type(buttontext) == "string" and buttontext ~= ""

            if state.glass_ui and ctx.glass_look.motion and state.mouse_down_counter == 0 then
                local lift = 0
                if element.state.hover_t then
                    lift = 6 * M.spring(ctx.mp.get_time() - element.state.hover_t)
                elseif element.state.hover_out then
                    lift = 6 * (1 - M.ease_out((ctx.mp.get_time() - element.state.hover_out) / 0.14))
                end
                if lift > 0.05 then
                    buttontext = string.format("{\\fscx%.1f\\fscy%.1f}", 100 + lift, 100 + lift) .. buttontext
                end
            end

            local button_lo = element.layout.button
            local is_clickable = element.eventresponder and (element.eventresponder["mbtn_left_down"] ~= nil or element.eventresponder["mbtn_left_up"] ~= nil)
            local hovered = M.mouse_hit(ctx, element) and is_clickable and element.enabled and state.mouse_down_counter == 0
            local hoverstyle = button_lo.hoverstyle
            local draw_text = buttontext
            if hovered and (hover_effects.size or hover_effects.color) then
                if element.name == "title" or element.name == "time_codes" or element.name == "chapter_title" or element.name == "cache_info" or element.name == "speed" or element.name == "time_pos" or element.name == "time_end" then
                    hoverstyle = hoverstyle:gsub("\\fscx%d+\\fscy%d+", "")
                end
                draw_text = hoverstyle .. buttontext
            end

            local anim_a = (element.layout.group == "top") and (state.wc_animation or 0) or (state.animation or 0)
            local ink_alpha = M.mult_alpha(element.layout.alpha[1], anim_a)

            if liquid_halo then
                -- Two-layer ASS text legibility for Liquid mode:
                -- Layer 1: Ambient dark halo (transparent fill + blurred outline) drawn beneath crisp text
                elem_ass:append(string.format("{\\1a&HFF&\\bord1.5\\3c&H000000&\\3a&H%02X&\\blur1.2\\shad0}",
                    M.mult_alpha(0x80, ink_alpha)) .. draw_text)
                -- Layer 2: Crisp white foreground with micro-outline + light contact shadow
                elem_ass:merge(style_ass)
                elem_ass:append(string.format("{\\1c&HFFFFFF&\\bord0.20\\3c&H000000&\\3a&H%02X&\\blur0\\xshad0\\yshad0.7\\4c&H000000&\\4a&H%02X&}",
                    M.mult_alpha(0x73, ink_alpha), M.mult_alpha(0x59, ink_alpha)) .. draw_text)
            else
                if selected then
                    if ctx.glass_look.contrast then
                        elem_ass:append("{\\1c&H" .. ctx.glass_look.selected_ink_bgr .. "&\\bord0\\shad0}")
                    else
                        elem_ass:append(string.format("{\\1c&HFFFFFF&\\bord0\\xshad0\\yshad1.0\\4c&H000000&\\4a&H%02X&}",
                            M.mult_alpha(0x38, ink_alpha)))
                    end
                elseif is_vector_icon and state.glass_ui and not state.home_visible and ctx.glass_look.refraction
                    and element.layout.group == "bottom" and element.name ~= "play_pause" then
                    -- Vector icons strictly keep \bord0 so ICON_FRAME is never stroked.
                    elem_ass:append(string.format("{\\bord0\\xshad0\\yshad1.0\\4c&H000000&\\4a&H%02X&}",
                        M.mult_alpha(0x38, ink_alpha)))
                end
                elem_ass:append(draw_text)
            end

            if hovered and hover_effects.glow then
                local shadow_ass = assdraw.ass_new()
                shadow_ass:merge(style_ass)
                shadow_ass:append("{\\blur" .. user_opts.button_glow_amount .. "}" .. hoverstyle .. buttontext)
                elem_ass:merge(shadow_ass)
            end

            local seeking_with_force_tooltip = user_opts.force_seek_tooltip and state.mouse_down_counter > 0 and state.playing_and_seeking

            if element.tooltipF ~= nil and element.layout.group ~= "top" and element.enabled and not seeking_with_force_tooltip and user_opts.tooltip_hints and not state.menu_open then
                local hb = element.hover_box
                if (hb and M.mouse_hit_coords(ctx, hb.x1, hb.y1, hb.x2, hb.y2) or M.mouse_hit(ctx, element)) then
                    local tooltiplabel
                    if element.enabled then
                        if type(element.tooltipF) == "function" then
                            tooltiplabel = element.tooltipF()
                        else
                            tooltiplabel = element.tooltipF
                        end
                    else
                        tooltiplabel = element.nothingavailable
                    end

                    if tooltiplabel and tooltiplabel ~= "" then
                        active_tip_name = element.name
                        local now = ctx.mp.get_time()
                        if state.tip_hover_name ~= element.name then
                            state.tip_hover_name = element.name
                            state.tip_hover_t0 = now
                            if state.tip_timer then state.tip_timer:kill(); state.tip_timer = nil end
                            state.tip_timer = ctx.mp.add_timeout(TOOLTIP_DELAY + 0.02, function()
                                state.tip_timer = nil
                                if ctx.events then ctx.events.request_tick() end
                            end)
                        end
                        if (now - (state.tip_hover_t0 or now)) >= TOOLTIP_DELAY then
                            local tx = hb and (hb.x1 + hb.x2) / 2 or (element.hitbox.x1 + element.hitbox.x2) / 2
                            local seekbar_ref = (state.seekbar_element and state.seekbar_element.hitbox) and state.seekbar_element or element
                            local image_mode_offset = (seekbar_ref == element) and 10 or 0
                            local ty = state.tooltip_y or (seekbar_ref.hitbox.y1 - user_opts.tooltip_height_offset - image_mode_offset)

                            local osd_w = M.frame_number(ctx, "osd-width")
                            local r_w = M.get_virt_scale_factor(ctx)
                            local tooltip_width = M.estimate_text_width(ctx, tooltiplabel, element.tooltip_style)
                            if osd_w and r_w > 0 then
                                local margin = 10 * r_w
                                tx = math.min(ctx.osc_param.playresx - margin - tooltip_width / 2, math.max(margin + tooltip_width / 2, tx))
                            end

                            surface.draw_tooltip(ctx, elem_ass, tx, ty, tooltip_width, element.tooltip_style, bidi.fsi .. tooltiplabel .. bidi.pdi)
                        end
                    end
                end
            end
        end

        local editor_focus = state.online_form and element.name == "online_" .. (state.online_focus or "text")
        if not menu and ((state.deck_focus_visible and state.deck_focus == element.name) or editor_focus) then
            local field_el
            if element.name == "online_text" and ctx.elements then
                for _, el in ipairs(ctx.elements) do
                    if el.name == "online_field_bg" then field_el = el; break end
                end
            end
            local b = (field_el and field_el.hitbox) or element.hitbox
            local x, y, w, h = b.x1, b.y1, b.x2 - b.x1, b.y2 - b.y1
            local base_r = (field_el and field_el.layout and field_el.layout.box and field_el.layout.box.radius) or element.hover_radius or 10
            local radius = math.min(base_r, w / 2, h / 2)
            if element.type == "slider" then
                local along, half_w, half_h = seekbar.get_handle_pos(ctx, element)
                local vertical = element.layout.slider.vertical
                local cx = vertical and (x + w / 2) or (x + along)
                local cy = vertical and (y + along) or (y + h / 2)
                x, y, w, h = cx - half_w - 4, cy - half_h - 4, half_w * 2 + 8, half_h * 2 + 8
                radius = h / 2
            end
            elem_ass:new_event()
            elem_ass:pos(x, y)
            local ring = selected and ctx.glass_look.selected_focus_bgr or ctx.glass_look.focus_bgr
            elem_ass:append("{\\rDefault\\an7\\bord0\\shad0\\1c&H" .. ring .. "&}")
            M.ass_append_alpha(ctx, elem_ass, element.layout.alpha, 0, nil, anim_override)
            elem_ass:draw_start()
            elem_ass:round_rect_cw(0, 0, w, h, radius)
            elem_ass:round_rect_ccw(2, 2, w - 2, h - 2, radius - 2)
            elem_ass:draw_stop()
        end
        parts[#parts + 1] = elem_ass.text
    end

    for n = 1, #elements do render_element(n) end
    if not active_tip_name and state.tip_hover_name then
        state.tip_hover_name, state.tip_hover_t0 = nil, nil
        if state.tip_timer then state.tip_timer:kill(); state.tip_timer = nil end
    end
    master_ass.text = master_ass.text .. table.concat(parts)
end

return elem_mod
