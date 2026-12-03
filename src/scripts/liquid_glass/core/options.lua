-- User options defaults and validation for mpv-liquid-glass.
local options = {}
local size = require("core.styles").size

function options.defaults()
    return {
        -- Language, theme, and display
        language = "default",
        theme = "liquid-glass",
        layout = "default",
        icon_theme = "fluent",
        icon_style = "mixed",
        font = "auto",

        idlescreen = true,
        window_top_bar = "auto",
        showwindowed = true,
        showfullscreen = true,
        showonselect = false,
        showonpause = true,
        keeponpause = "no",
        greenandgrumpy = false,

        -- OSC behaviour and scaling
        hidetimeout = 1500,
        keep_with_cursor = true,
        fadeduration = 200,
        fadein = true,
        minmousemove = 0,
        deadzonesize = 0.75,
        deadzone_hide = "instant",
        osc_on_seek = true,
        osc_on_start = "both",
        mouse_seek_pause = true,
        force_seek_tooltip = false,

        vidscale = "auto",
        scalewindowed = 1.0,
        scalefullscreen = 1.0,
        vidscale_max = 1.35,

        -- Elements display
        show_title = true,
        title = "${media-title}",
        title_font_size = size.filename,
        truncate_title = false,
        chapter_title_font_size = size.meta,

        cache_info = false,
        cache_info_speed = false,
        cache_info_font_size = 12,

        show_chapter_title = true,
        chapter_above_title = false,
        chapter_fmt = "%s",

        timecurrent = true,
        timems = false,
        unicodeminus = false,
        time_format = "dynamic",
        time_font_size = size.time,

        tooltip_font_size = size.meta,
        speed_font_size = size.time,

        -- Title bar settings
        show_window_title = false,
        window_title_font_size = 26,
        window_controls = true,
        windowcontrols_independent = true,

        -- Subtitle and OSD display settings
        sub_margins = true,
        osd_margins = false,
        dynamic_margins = true,

        -- Buttons display and functionality
        subtitles_button = true,
        audio_tracks_button = true,
        jump_buttons = true,
        jump_amount = 10,
        jump_more_amount = 60,
        jump_icon_number = true,
        jump_mode = "relative",
        jump_softrepeat = true,
        chapter_skip_buttons = false,
        track_nextprev_buttons = true,

        volume_control = true,
        volume_control_type = "linear",
        volumebar_unmute_on_click = false,
        playlist_button = true,
        hide_empty_playlist_button = false,
        gray_empty_playlist_button = false,

        fullscreen_button = true,
        info_button = true,
        ontop_button = true,
        ontop_in_topbar = false,
        screenshot_button = true,

        download_button = true,
        download_path = "~~desktop/mpv",

        loop_button = true,
        shuffle_button = false,
        speed_button = true,

        buttons_always_active = "none",

        playpause_size = 28,
        midbuttons_size = 24,
        sidebuttons_size = 24,

        zoom_control = true,
        zoom_in_max = 4,
        zoom_out_min = -1,

        -- Colors and style
        osc_color = "#000000",
        window_title_color = "#FFFFFF",
        window_controls_color = "#FFFFFF",
        windowcontrols_close_hover = "#F45C5B",
        windowcontrols_max_hover = "#F8BC3A",
        windowcontrols_min_hover = "#43CB44",
        title_color = "#FFFFFF",
        cache_info_color = "#FFFFFF",
        seekbar_cache_color = "#B1B1B1",
        seekbarfg_color = "#FFFFFF",
        seekbarbg_color = "#FFFFFF",
        seek_handle_color = "#FFFFFF",
        seek_handle_border_color = "disable",
        volumebar_match_seek_color = false,
        time_color = "#FFFFFF",
        chapter_title_color = "#FFFFFF",
        side_buttons_color = "#FFFFFF",
        middle_buttons_color = "#FFFFFF",
        playpause_color = "#FFFFFF",
        held_element_color = "#999999",
        hover_effect_color = "#FFFFFF",
        thumbnail_box_color = "#101114",
        thumbnail_box_outline = "#FFFFFF",
        nibble_color = "#FF8232",
        nibble_current_color = "#FFFFFF",
        ab_loop_color = "#2596be",

        osc_fade_strength = 100,
        fade_blur_strength = 100,
        fade_transparency_strength = 0,
        window_fade_strength = 100,
        window_fade_blur_strength = 100,
        window_fade_transparency_strength = 0,
        thumbnail_box_padding = 2,
        thumbnail_box_radius = 6,
        thumbnail_box_outline_size = 1,

        -- Button interaction settings
        hover_effect = "box",
        button_hover_size = 115,
        button_held_size = 100,
        button_held_box_alpha = 18,
        button_glow_amount = 5,
        slider_hover_size = 100,
        tooltip_hints = true,

        -- Progress bar settings
        seek_handle_size = 0.8,
        seek_handle_border_size = 0.42,
        seek_handle_border_hover_size = 0.31,
        seekbar_height = "large",
        seekrange = true,
        seekrangealpha = 150,
        livemarkers = true,
        seekbarkeyframes = true,
        slider_rounded_corners = true,

        nibbles_style = "gap",
        nibbles_top = true,
        nibbles_bottom = true,

        automatickeyframemode = true,
        automatickeyframelimit = 600,

        persistent_progress = false,
        persistent_progress_height = 17,
        persistent_buffer = false,

        -- Miscellaneous settings
        visibility = "auto",
        visibility_modes = "never_auto_always",
        tick_delay = 1 / 60,
        tick_delay_follow_display_fps = true,

        -- Elements position
        title_offset = 20,
        title_with_chapter_offset = 5,
        chapter_title_offset = 18,
        chapter_above_title_offset = 3,
        time_codes_offset = 0,
        tooltip_height_offset = 5,
        portrait_window_trigger = 950,
        hide_volume_bar_trigger = 1150,
        osc_height = 60,

        -- Liquid Glass look
        glass_color = "#17181C",
        glass_opacity = 38,
        glass_border_opacity = 8,
        glass_shadow = true,
        glass_blur = true,
        glass_refraction = true,
        glass_dispersion = 0.75,
        glass_fresnel = 0.65,
        glass_liquid_merge = true,
        glass_cursor_light = false,
        glass_reduce_transparency = false,
        glass_increase_contrast = false,
        glass_acc = true,
        glass_acc_pixel_guard = true,
        glass_acc_micro_frost = false,
        glass_acc_text_contrast = 4.5,
        glass_acc_icon_contrast = 3.0,
        glass_acc_max_opacity = 0.85,
        glass_acc_deadzone = 0.03,
        glass_acc_attack_ms = 100,
        glass_acc_release_ms = 350,
        glass_acc_debug = false,
        reduce_motion = false,
        panel_radius = 34,
        panel_margin = 20,
        panel_max_width = 0,
        muted_text_color = "#E8EDF2",
        playlist_thumbnails = true,
        modern_menus = true,
        menu_max_items = 9,

        -- Mouse commands
        title_mbtn_left_command = "script-binding stats/display-page-5",
        title_mbtn_mid_command = "show-text ${path}",
        title_mbtn_right_command = "script-binding select/select-watch-history",

        chapter_title_mbtn_left_command = "script-binding select/select-chapter",
        chapter_title_mbtn_mid_command = "ignore",
        chapter_title_mbtn_right_command = "show-text ${chapter-list} 3000",

        seekbar_wheel_up_command = "seek 10",
        seekbar_wheel_down_command = "seek -10",

        playlist_mbtn_left_command = "script-binding select/select-playlist",
        playlist_mbtn_right_command = "script-binding select/menu",

        vol_ctrl_mbtn_left_command = "no-osd cycle mute",
        vol_ctrl_mbtn_right_command = "script-binding select/select-audio-device",
        vol_ctrl_wheel_down_command = "osd-msg add volume -5",
        vol_ctrl_wheel_up_command = "osd-msg add volume 5",
        volumebar_wheel_down_command = "osd-msg add volume -5",
        volumebar_wheel_up_command = "osd-msg add volume 5",

        audio_track_mbtn_left_command = "script-binding select/select-aid",
        audio_track_mbtn_mid_command = "cycle audio down",
        audio_track_mbtn_right_command = "cycle audio",
        audio_track_wheel_down_command = "cycle audio",
        audio_track_wheel_up_command = "cycle audio down",

        sub_track_mbtn_left_command = "script-binding select/select-sid",
        sub_track_mbtn_mid_command = "cycle sub down",
        sub_track_mbtn_right_command = "cycle sub",
        sub_track_wheel_down_command = "cycle sub",
        sub_track_wheel_up_command = "cycle sub down",

        play_pause_mbtn_left_command = "cycle pause",
        play_pause_mbtn_mid_command = "cycle-values loop-playlist inf no",
        play_pause_mbtn_right_command = "cycle-values loop-file inf no",

        chapter_prev_mbtn_left_command = "add chapter -1",
        chapter_prev_mbtn_mid_command = "show-text ${chapter-list} 3000",
        chapter_prev_mbtn_right_command = "script-binding select/select-chapter",

        chapter_next_mbtn_left_command = "add chapter 1",
        chapter_next_mbtn_mid_command = "show-text ${chapter-list} 3000",
        chapter_next_mbtn_right_command = "script-binding select/select-chapter",

        playlist_prev_mbtn_left_command = "playlist-prev",
        playlist_prev_mbtn_mid_command = "show-text ${playlist} 3000",
        playlist_prev_mbtn_right_command = "script-binding select/select-playlist",

        playlist_next_mbtn_left_command = "playlist-next",
        playlist_next_mbtn_mid_command = "show-text ${playlist} 3000",
        playlist_next_mbtn_right_command = "script-binding select/select-playlist",

        fullscreen_mbtn_left_command = "cycle fullscreen",
        fullscreen_mbtn_right_command = "cycle window-maximized",

        info_mbtn_left_command = "script-binding stats/display-page-1-toggle",
        ontop_mbtn_left_command = "osd-msg cycle ontop",
        screenshot_mbtn_left_command = "osd-msg screenshot video",

        file_loop_mbtn_left_command = "osd-msg cycle-values loop-file inf no",
        file_loop_mbtn_right_command = "osd-msg cycle-values loop-playlist inf no",

        speed_mbtn_left_command = "osd-msg add speed 1",
        speed_mbtn_right_command = "osd-msg set speed 1",
        speed_wheel_down_command = "osd-msg add speed -0.25",
        speed_wheel_up_command = "osd-msg add speed 0.25",
    }
end

function options.validate(ctx)
    local user_opts = ctx.user_opts
    local msg = ctx.msg
    local state = ctx.state
    local language = ctx.locales_data.language

    if not language[user_opts.language] then
        msg.warn("language '" .. tostring(user_opts.language) .. "' not found. Ignoring.")
        user_opts.language = "default"
        if not language["default"] then
            msg.warn("ERROR: can't find the default language or the one set by user_opts.")
        end
    end

    if user_opts.seek_handle_size < 0 then
        msg.warn("seek_handle_size must be 0 or higher. Setting it to 0 (minimum).")
        user_opts.seek_handle_size = 0
    end

    local function clamp_num(key, lo, hi, default)
        local v = tonumber(user_opts[key])
        if not v or v ~= v then v = default end
        user_opts[key] = math.max(lo, math.min(hi, v))
    end
    clamp_num("glass_dispersion", 0.0, 2.0, 0.75)
    clamp_num("glass_fresnel", 0.0, 1.5, 0.65)

    local function validate_string_opt(key, valid, default)
        for _, v in ipairs(valid) do
            if user_opts[key] == v then return end
        end
        msg.warn(key .. " value '" .. tostring(user_opts[key]) .. "' is invalid. Resetting to '" .. default .. "'.")
        user_opts[key] = default
    end

    validate_string_opt("window_top_bar", {"auto", "yes", "no"}, "auto")
    validate_string_opt("volume_control_type", {"linear", "logarithmic"}, "linear")
    validate_string_opt("keeponpause", {"no", "bottombar", "both"}, "no")
    validate_string_opt("deadzone_hide", {"instant", "timeout"}, "instant")

    local hbc = user_opts.seek_handle_border_color
    if hbc == "disable" then
        hbc = ""
    elseif hbc ~= "" and hbc:find("^#%x%x%x%x%x%x$") == nil then
        msg.warn("'" .. hbc .. "' is not a valid color for seek_handle_border_color, border disabled")
        hbc = ""
    end
    user_opts.seek_handle_border_color = hbc

    local colors = {
        user_opts.osc_color, user_opts.seekbarfg_color, user_opts.seekbarbg_color, user_opts.title_color,
        user_opts.time_color, user_opts.side_buttons_color, user_opts.middle_buttons_color, user_opts.playpause_color,
        user_opts.window_title_color, user_opts.window_controls_color, user_opts.held_element_color,
        user_opts.thumbnail_box_color, user_opts.chapter_title_color, user_opts.seekbar_cache_color,
        user_opts.hover_effect_color, user_opts.windowcontrols_close_hover, user_opts.windowcontrols_max_hover,
        user_opts.windowcontrols_min_hover, user_opts.cache_info_color, user_opts.thumbnail_box_outline,
        user_opts.nibble_color, user_opts.nibble_current_color, user_opts.seek_handle_color, user_opts.ab_loop_color,
    }
    for _, color in pairs(colors) do
        if type(color) ~= "string" or color:find("^#%x%x%x%x%x%x$") == nil then
            msg.warn("'" .. tostring(color) .. "' is not a valid color")
        end
    end

    state.visibility_modes = {}
    for str in string.gmatch(user_opts.visibility_modes, "([^_]+)") do
        if str ~= "auto" and str ~= "always" and str ~= "never" then
            msg.warn("Ignoring unknown visibility mode '" .. str .. "' in list")
        else
            table.insert(state.visibility_modes, str)
        end
    end

    if user_opts.keeponpause ~= "no" and not user_opts.showonpause then
        msg.warn("keeponpause requires showonpause. Setting showonpause=yes.")
        user_opts.showonpause = true
    end

    state.cursor_hide_flag = (not user_opts.keep_with_cursor) and "allow-hide-cursor" or nil

    local watch_later = "," .. ((ctx.mp.get_property("options/watch-later-options") or ""):gsub("%s+", "")) .. ","
    if user_opts.sub_margins and watch_later:find(",sub-pos,", 1, true) then
        msg.warn("sub_margins conflict: add watch-later-options-remove=sub-pos to mpv.conf")
    end
    if user_opts.osd_margins and watch_later:find(",osd-margin-y,", 1, true) then
        msg.warn("osd_margins conflict: add watch-later-options-remove=osd-margin-y to mpv.conf")
    end
end

return options
