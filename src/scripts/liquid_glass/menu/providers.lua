-- Built-in menu item builders and menu state helpers.
local providers = {}
local size = require("core.styles").size

providers.CFG = {
    row_h = 44,
    sep_h = 8,
    header_h = 34,
    pad = 7,
    radius = 24,
    fs = size.body,
    meta_fs = size.meta,
    title_fs = size.heading,
    glyph = 18,
    icon = 20,
    COVER_W = 60,
    COVER_H = 33.75,
    COVER_R = 6,
    COVER_X = 6,
    COVER_GAP = 12,
    COVER_ROW_H = 46,
    COVER_SLOT0 = 50,
    COVER_SLOTS = 14,
    TONE_MAPPINGS = { "auto", "spline", "bt.2390", "hable", "bt.2446a", "st2094-40", "st2094-10" },
    UPSCALE_MODES = { "Off", "Anime4K", "FSRCNNX", "Sharpen" },
    INTERP_MODES = { "Close", "Movie", "Anime", "Smooth" },
    ASPECT_MODES = {
        { id = "auto", cmd = "-1" },
        { id = "16:9", cmd = "16:9" },
        { id = "4:3", cmd = "4:3" },
        { id = "2.35:1", cmd = "2.35:1" },
    },
    ROTATE_MODES = { 0, 90, 180, 270 },
}

function providers.covers_on(ctx)
    return ctx.user_opts.playlist_thumbnails and ctx.thumbz.present and ctx.media_fs.media_kind() ~= "audio"
end

function providers.current_upscale_state(ctx)
    local shaders = ctx.mp.get_property_native("glsl-shaders") or {}
    local has_a4k, has_fsr, has_sharp = false, false, false
    for _, s in ipairs(shaders) do
        if type(s) == "string" then
            local low = s:lower()
            if low:find("anime4k_", 1, true) then has_a4k = true
            elseif low:find("fsrcnnx", 1, true) then has_fsr = true
            elseif low:find("adaptive_sharpen", 1, true) then has_sharp = true end
        end
    end
    if has_a4k then return true, "Anime4K"
    elseif has_fsr then return true, "FSRCNNX"
    elseif has_sharp then return true, "Sharpen"
    else return false, "Off" end
end

function providers.upscale_cmd_for(mode_name)
    local m = (mode_name or ""):lower()
    if m == "fsrcnnx" then return "fsrcnnx"
    elseif m == "sharpen" then return "sharpen"
    else return "anime4k" end
end

function providers.fmt_delay(sec)
    if math.abs(sec) < 0.005 then return "0.0s" end
    return string.format("%+.1fs", sec)
end

function providers.current_interp_state(ctx)
    local on = ctx.mp.get_property_bool("interpolation", false)
    if not on then return false, "Close" end
    local m = ctx.mp.get_property_native("user-data/video-enhance/interp")
        or ctx.mp.get_property_native("user-data/interp/mode")
    if type(m) == "string" and m ~= "" and m ~= "Close" then return true, m end
    local ts = (ctx.mp.get_property("tscale") or ""):lower()
    if ts == "sphinx" then return true, "Anime"
    elseif ts == "bicubic" then return true, "Smooth"
    else return true, "Movie" end
end

function providers.interp_arg_for(mode_name)
    local m = (mode_name or ""):lower()
    if m == "anime" then return "anime"
    elseif m == "smooth" or m == "resample" then return "smooth"
    elseif m == "close" or m == "off" then return "close"
    else return "movie" end
end

function providers.current_aspect_label(ctx)
    local cur = ctx.mp.get_property("video-aspect-override", "-1") or "-1"
    local num = tonumber(cur)
    if (num and num <= 0) or cur == "no" or cur == "" then return ctx.locale.auto
    elseif cur:find("^1%.77") then return "16:9"
    elseif cur:find("^1%.33") then return "4:3"
    elseif cur:find("^2%.35") then return "2.35:1"
    else return cur end
end

function providers.current_audio_device_short(ctx)
    local cur = ctx.mp.get_property("audio-device", "auto")
    if not cur or cur == "" or cur == "auto" then return ctx.locale.auto end
    for _, dev in ipairs(ctx.mp.get_property_native("audio-device-list") or {}) do
        if dev.name == cur then
            local desc = dev.description or dev.name
            if #desc > 22 then desc = desc:sub(1, 20) .. "…" end
            return desc
        end
    end
    return cur
end

local function numeric_row(ctx, title, prop, min_v, max_v, step, value, format, on_set, reference, stops)
    return { {
        label = title, meta = format(value),
        slider = {
            property = prop, min = min_v, max = max_v, step = step, value = value,
            format = format, on_preview = on_set, default_val = reference, stops = stops,
            read = prop == "sub-pos" and function()
                return ctx.state.user_subpos or ctx.mp.get_property_number(prop)
            end or function() return ctx.mp.get_property_number(prop) end,
        },
    } }
end

local function append_extensions(ctx, section, items)
    if not ctx.menu_reg then return end
    local ext = ctx.menu_reg.get_extension_items(ctx, section)
    if #ext == 0 then return end
    for idx, it in ipairs(ext) do
        if idx == 1 and it.sep == nil and #items > 0 then
            it.sep = true
        end
        items[#items + 1] = it
    end
end

local function sound_mode_label(ctx, mode)
    return ctx.user_opts.language == "zh" and mode.zh or mode.en
end

function providers.build(ctx, kind, arg)
    -- 1. Allow custom registered menu providers first
    if ctx.menu_reg then
        local custom_fn = ctx.menu_reg.get_provider(kind)
        if custom_fn then
            return custom_fn(ctx, arg)
        end
    end

    local mp = ctx.mp
    local utils = ctx.utils
    local locale = ctx.locale
    local user_opts = ctx.user_opts
    local state = ctx.state
    local icons = ctx.icons
    local elements = ctx.elements
    local media_fs = ctx.media_fs
    local platform = ctx.platform
    local CFG = providers.CFG

    local items, title, header = {}, nil, nil
    local path, dir = media_fs.current_file()
    local with_covers = providers.covers_on(ctx)
    local glyph_of = media_fs.glyph_of

    if kind == "audio" or kind == "sub" then
        title = kind == "audio" and locale.audio or locale.subtitles
        if kind == "sub" then
            local sid = mp.get_property("sid")
            items[#items + 1] = {
                label = locale.off,
                active = sid == "no" or sid == nil or sid == "",
                action = function() mp.commandv("set", "sid", "no") end,
            }
        end
        for _, t in ipairs(mp.get_property_native("track-list") or {}) do
            if t.type == kind then
                local lang = media_fs.lang_name(t.lang)
                local label = t.title or lang or (locale.track .. " " .. t.id)
                local meta = {}
                if t.title and lang then meta[#meta + 1] = lang end
                if t.codec then meta[#meta + 1] = media_fs.codec_names[t.codec] or t.codec:upper() end
                if kind == "audio" then meta[#meta + 1] = media_fs.channel_name(t["demux-channel-count"]) end
                if t.forced then meta[#meta + 1] = locale.forced end
                if t.external then meta[#meta + 1] = locale.external end
                local active = t.selected
                if kind == "sub" and t["main-selection"] ~= nil then active = t.selected and t["main-selection"] == 0 end
                local id = t.id
                items[#items + 1] = {
                    label = label,
                    meta = table.concat(meta, " · "),
                    active = active,
                    sep = kind == "sub" and #items == 1,
                    action = function() mp.commandv("set", kind == "audio" and "aid" or "sid", tostring(id)) end,
                }
            end
        end
        if not state.home_visible then
            local start_dir = platform.default_browse_dir(ctx, dir)
            if kind == "audio" then
                items[#items + 1] = {
                    icon = glyph_of(icons.audio),
                    label = locale.add_audio,
                    sep = #items > 0,
                    submenu = "browse_audio",
                    arg = start_dir,
                }
            else
                items[#items + 1] = {
                    icon = glyph_of(icons.subtitle),
                    label = locale.add_sub,
                    sep = #items > 0,
                    submenu = "browse_sub",
                    arg = start_dir,
                }
                items[#items + 1] = {
                    icon = "menu_search",
                    label = locale.search_sub,
                    action = function() mp.commandv("script-message-to", "sub_assrt", "sub-assrt") end,
                }
            end
        end

    elseif kind == "playlist" then
        title = locale.playlist
        local entries = mp.get_property_native("playlist") or {}
        local one_dir = dir ~= nil
        local cwd = mp.get_property("working-directory", "")
        for i, entry in ipairs(entries) do
            local name = entry.title
            if not name or name == "" then
                name = (entry.filename or ""):gsub("[/\\]+$", ""):match("[^/\\]+$") or entry.filename or ""
                if not name:find("^%a+://") then name = media_fs.strip_ext(name) end
            end
            if one_dir then
                local f = utils.join_path(cwd, entry.filename or "")
                one_dir = not f:find("^%a[%w+.-]*://") and media_fs.same_path(utils.split_path(f), dir)
            end
            local file = entry.filename and not entry.filename:find("^%a[%w+.-]*://")
                and utils.join_path(cwd, entry.filename) or nil
            local active = entry.current or entry.playing
            local meta = tostring(i)
            if with_covers and file then meta = active and locale.playing or nil end
            items[#items + 1] = {
                label = name,
                active = active,
                cover = with_covers and file or nil,
                meta = meta,
                action = function()
                    mp.commandv("playlist-play-index", tostring(i - 1))
                    mp.set_property_bool("pause", false)
                end,
            }
        end
        if one_dir then title = media_fs.dir_name(dir) end
        if dir then header = { label = locale.browse_folders, submenu = "browse", arg = dir } end

    elseif kind == "folder" then
        arg = arg or dir or mp.get_property("working-directory", platform.is_windows() and "C:\\" or "/")
        title = media_fs.dir_name(arg)
        local files = media_fs.list_media(arg, media_fs.media_kind())
        for i, f in ipairs(files) do
            local active = path ~= nil and media_fs.same_path(path, utils.join_path(arg, f))
            local meta = tostring(i)
            if with_covers then meta = active and locale.playing or nil end
            items[#items + 1] = {
                label = media_fs.strip_ext(f),
                active = active,
                meta = meta,
                cover = with_covers and utils.join_path(arg, f) or nil,
                action = function() media_fs.play_folder(arg, files, i) end,
            }
        end
        local up = media_fs.parent_dir(arg)
        if up then header = { label = locale.other_folders, submenu = "browse", arg = up } end

    elseif kind == "browse" or kind == "browse_sub" or kind == "browse_audio" then
        local spec = ({
            browse_sub = {
                suffix = locale.sub_suffix,
                kind = "sub",
                empty = locale.no_ext_sub,
                icon = function() return glyph_of(icons.subtitle) end,
                on_pick = function(full, name)
                    mp.commandv("sub-add", full, "select")
                    mp.osd_message(locale.loaded_sub .. name, 2)
                end,
                fallback_label = locale.sys_pick_sub,
                fallback_cmd = "add_subtitle",
            },
            browse_audio = {
                suffix = locale.audio_suffix,
                kind = "audio",
                empty = locale.no_ext_audio,
                icon = function() return glyph_of(icons.audio) end,
                on_pick = function(full, name)
                    mp.commandv("audio-add", full, "select")
                    mp.osd_message(locale.loaded_audio .. name, 2)
                end,
                fallback_label = locale.sys_pick_audio,
                fallback_cmd = "add_audio",
            },
        })[kind]
        arg = platform.default_browse_dir(ctx, arg or dir)
        state.last_browse_dir = arg
        title = media_fs.dir_name(arg) .. (spec and spec.suffix or "")
        local up = media_fs.parent_dir(arg)
        if up then
            items[#items + 1] = { icon = "menu_folder_up", label = locale.up_one_level, submenu = kind, arg = up }
        elseif kind == "browse" then
            items[#items + 1] = { icon = "menu_folder_up", label = locale.locations_pc, submenu = "drives" }
        end
        for _, d in ipairs(media_fs.list_folders(arg)) do
            local sub = utils.join_path(arg, d)
            items[#items + 1] = {
                icon = "menu_folder",
                label = d,
                submenu = kind,
                arg = sub,
                meta = (kind == "browse" and dir and media_fs.same_path(sub, (dir:gsub("[/\\]+$", "")))) and locale.playing or nil,
            }
        end
        local files = media_fs.list_media(arg, spec and spec.kind or "media")
        for _, f in ipairs(files) do
            local full = utils.join_path(arg, f)
            if spec then
                items[#items + 1] = {
                    icon = spec.icon(),
                    label = f,
                    sep = #items > 0 and #files > 0 and items[#items].submenu ~= nil,
                    action = function() spec.on_pick(full, f) end,
                }
            else
                local is_vid = media_fs.MEDIA_EXTS.video[media_fs.ext_of(f)] == true
                local active = path ~= nil and media_fs.same_path(path, full)
                items[#items + 1] = {
                    icon = is_vid and (not with_covers and "menu_video" or nil) or glyph_of(icons.audio),
                    label = media_fs.strip_ext(f),
                    sep = items[#items] and items[#items].submenu ~= nil,
                    active = active,
                    meta = (with_covers and is_vid and active) and locale.playing or (not is_vid and media_fs.ext_of(f):upper() or nil),
                    cover = (with_covers and is_vid) and full or nil,
                    action = function()
                        local group, idx = media_fs.same_group_files(files, f)
                        media_fs.play_folder(arg, group, idx)
                    end,
                }
            end
        end
        if spec then
            if #files == 0 then
                items[#items + 1] = { label = spec.empty, sep = #items > 0 }
            end
            items[#items + 1] = {
                icon = "menu_folder",
                label = spec.fallback_label,
                sep = #items > 0,
                action = function() mp.commandv("script-message-to", "native_dialogs", spec.fallback_cmd) end,
            }
        elseif #items == 0 then
            items[1] = { label = locale.nothing_here }
        end

    elseif kind == "drives" then
        title = locale.locations_drives
        local seen = {}
        local function add_loc(icon, label, p)
            if not p or p == "" or not utils.file_info(p) then return end
            for prev in pairs(seen) do
                if media_fs.same_path(prev, p) then return end
            end
            seen[p] = true
            items[#items + 1] = { icon = icon, label = label, submenu = "browse", arg = p }
        end
        if dir then add_loc("menu_folder", locale.current_folder .. " (" .. media_fs.dir_name(dir) .. ")", dir) end
        for _, loc in ipairs(platform.standard_locations()) do
            local ic = loc.icon == "audio" and glyph_of(icons.audio) or loc.icon
            add_loc(ic, locale[loc.key] or loc.key, loc.path)
        end
        local first_drv = true
        for _, root in ipairs(platform.list_roots(locale)) do
            items[#items + 1] = {
                icon = "menu_folder",
                label = root.label,
                sep = first_drv and #items > 0,
                submenu = "browse",
                arg = root.path,
            }
            first_drv = false
        end
        items[#items + 1] = {
            icon = "menu_video",
            label = locale.sys_open_file,
            sep = #items > 0,
            action = function() mp.commandv("script-message-to", "native_dialogs", "open") end,
        }
        items[#items + 1] = {
            icon = "menu_folder_up",
            label = locale.sys_open_folder,
            action = function() mp.commandv("script-message-to", "native_dialogs", "open-folder") end,
        }

    elseif kind == "chapter" then
        title = locale.chapters
        local current = mp.get_property_number("chapter", -1)
        for i, ch in ipairs(mp.get_property_native("chapter-list") or {}) do
            items[#items + 1] = {
                label = (ch.title and ch.title ~= "") and ch.title or (locale.chapter .. " " .. i),
                meta = media_fs.plain_time(ch.time),
                active = (i - 1) == current,
                action = function() mp.commandv("set", "chapter", tostring(i - 1)) end,
            }
        end

    elseif kind == "audio-device" then
        title = locale.audio_output
        local current = mp.get_property("audio-device")
        for _, dev in ipairs(mp.get_property_native("audio-device-list") or {}) do
            local name = dev.name
            items[#items + 1] = {
                label = dev.description or name,
                active = name == current,
                action = function() mp.commandv("set", "audio-device", name) end,
            }
        end

    elseif kind == "speed" then
        title = locale.speed_control
        local stops = media_fs.SPEEDS
        items = numeric_row(ctx, title, "speed", stops[1], stops[#stops], nil,
            mp.get_property_number("speed", 1), media_fs.speed_label,
            function(v) mp.set_property_number("speed", v) end, 1, stops)

    elseif kind == "volume" then
        title = locale.volume
        items = numeric_row(ctx, title, "volume", 0, mp.get_property_number("volume-max", 100), 1,
            mp.get_property_number("volume", 0), function(v) return string.format("%g%%", v) end,
            function(v) mp.set_property_number("volume", v) end, 100)

    elseif kind == "more" then
        title = locale.more_title or locale.more
        local function add(item) items[#items + 1] = item end
        local function visible_button(name)
            for _, element in ipairs(elements) do
                if element.name == name then return element.visible and element.layout ~= nil end
            end
            return false
        end
        if not visible_button("audio_track") then
            add({ icon = glyph_of(icons.audio), label = locale.tracks_title, submenu = "tracks" })
        end
        if not visible_button("speed") then
            add({ icon = glyph_of(icons.speed), label = locale.speed_control, submenu = "speed",
                meta = media_fs.speed_label(mp.get_property_number("speed", 1)) })
        end
        if user_opts.volume_control and state.audio_track_count > 0
            and not (state.inline_volume and visible_button("volumebar")) and not visible_button("volume_read") then
            add({ icon = glyph_of(icons.volume_high), label = locale.volume, submenu = "volume",
                meta = string.format("%g%%", mp.get_property_number("volume", 0)) })
        end
        if user_opts.fullscreen_button and not visible_button("fullscreen") then
            add({ icon = glyph_of(icons.fullscreen), label = state.fullscreen and locale.fullscreen_exit or locale.fullscreen,
                action = function() ctx.elem_mod.run_command(ctx, user_opts.fullscreen_mbtn_left_command, "fullscreen") end })
        end
        for _, direction in ipairs({-1, 1}) do
            local sign = direction
            local name = sign < 0 and "jump_backward" or "jump_forward"
            if user_opts.jump_buttons and not visible_button(name) then
                local label = sign < 0 and locale.seek_backward or locale.seek_forward
                add({ label = string.format("%s %g s", label, user_opts.jump_amount),
                    action = function() mp.commandv("seek", sign * user_opts.jump_amount, user_opts.jump_mode) end })
            end
        end
        local chapters = mp.get_property_native("chapter-list") or {}
        if #chapters > 0 and not visible_button("chapter_title") then
            local ch = mp.get_property_number("chapter", -1)
            add({
                icon = glyph_of(icons.chapters),
                label = locale.chapters,
                submenu = "chapter",
                meta = ch >= 0 and string.format("%d / %d", ch + 1, #chapters) or nil,
            })
        end
        if not visible_button("enhance") then
            add({ icon = "picture_adjust", label = locale.video_title, submenu = "enhance" })
        end

        local function apply_pref()
            ctx.theme.update_glass_look(ctx)
            ctx.shader.install(ctx)
            ctx.prefs.save(ctx)
            if ctx.events then ctx.events.request_init() end
        end
        local function apply_theme_id(name)
            if ctx.theme.get_active() == name then return end
            ctx.theme.set_active(ctx, name)
            ctx.styles.set_osc_styles(ctx)
            apply_pref()
        end

        local first = true
        local function toggle(item)
            item.sep = first and #items > 0
            first = false
            add(item)
        end

        local active_theme = ctx.theme.get_active()
        local seg_idx = active_theme == "frosted-dark" and 3 or (active_theme == "sheer-glass" and 2 or 1)
        toggle({
            label = (locale.theme_liquid or "Liquid") .. " / " .. (locale.theme_sheer or "Sheer") .. " / " .. (locale.theme_frosted or "Frosted"),
            keep_open = true,
            segmented = {
                options = {
                    { id = "liquid-glass", label = locale.theme_liquid or "Liquid" },
                    { id = "sheer-glass", label = locale.theme_sheer or "Sheer" },
                    { id = "frosted-dark", label = locale.theme_frosted or "Frosted" },
                },
                active_index = seg_idx,
            },
            action = function(target_id)
                if type(target_id) == "string" then
                    apply_theme_id(target_id)
                end
            end,
        })

        local is_live = mp.get_property_bool("demuxer-via-network", false)
            and (mp.get_property_number("duration", 0) or 0) <= 0
        first = true
        if user_opts.loop_button and not is_live then
            local loop = mp.get_property("loop-file") ~= "no"
            toggle({
                icon = glyph_of(icons.loop_on),
                label = locale.loop,
                active = loop,
                toggle = true,
                switch_key = "loop",
                action = function() mp.commandv("no-osd", "cycle-values", "loop-file", "inf", "no") end,
            })
        end
        if user_opts.shuffle_button and (state.playlist_count or 0) > 1 then
            toggle({
                icon = glyph_of(icons.shuffle_on),
                label = locale.shuffle_menu,
                active = state.shuffled,
                toggle = true,
                switch_key = "shuffle",
                action = function()
                    state.shuffled = not state.shuffled
                    mp.commandv("no-osd", "playlist-" .. (state.shuffled and "shuffle" or "unshuffle"))
                end,
            })
        end
        if user_opts.ontop_button then
            local ontop_on = mp.get_property_bool("ontop", state.ontop == true)
            state.ontop = ontop_on
            toggle({
                icon = glyph_of(icons.pin or icons.ontop_on),
                label = locale.keep_on_top,
                active = ontop_on,
                toggle = true,
                switch_key = "ontop",
                action = function()
                    local next_val = not mp.get_property_bool("ontop", state.ontop == true)
                    state.ontop = next_val
                    mp.set_property_bool("ontop", next_val)
                end,
            })
        end
        first = true
        toggle({
            icon = glyph_of(icons.timeline),
            label = locale.pref_persistent_progress,
            active = user_opts.persistent_progress == true,
            toggle = true,
            switch_key = "pref_progress",
            action = function()
                user_opts.persistent_progress = not user_opts.persistent_progress
                state.persistent_progress_toggle = user_opts.persistent_progress
                apply_pref()
            end,
        })
        toggle({
            icon = glyph_of(icons.keep_on_pause),
            label = locale.pref_keep_on_pause,
            tooltip = locale.pref_keep_on_pause_tip,
            active = user_opts.keeponpause ~= "no",
            toggle = true,
            switch_key = "pref_keeponpause",
            action = function()
                user_opts.keeponpause = user_opts.keeponpause == "no" and "bottombar" or "no"
                if user_opts.keeponpause ~= "no" then user_opts.showonpause = true end
                state.keeponpause_active = state.pause and user_opts.keeponpause == "bottombar"
                apply_pref()
            end,
        })

        first = true
        if user_opts.screenshot_button and not visible_button("screenshot") then
            toggle({
                icon = glyph_of(icons.screenshot),
                label = locale.screenshot,
                action = function() ctx.shader.screenshot_without_glass(ctx, user_opts.screenshot_mbtn_left_command) end,
            })
        end
        if user_opts.info_button then
            toggle({
                icon = "v2_info",
                label = locale.stats_info,
                action = function() mp.command(user_opts.info_mbtn_left_command) end,
            })
        end
        append_extensions(ctx, "more", items)

    elseif kind == "context" then
        local group = false
        local function add(item)
            item.sep = group and #items > 0
            group = false
            items[#items + 1] = item
        end
        if not state.is_image then
            local paused = state.pause and not state.eof_reached
            add({
                icon = glyph_of(state.eof_reached and icons.replay or paused and icons.play or icons.pause),
                label = state.eof_reached and locale.replay or paused and locale.play or locale.pause,
                action = function()
                    if state.eof_reached then
                        mp.commandv("seek", 0, "absolute-percent")
                        mp.commandv("set", "pause", "no")
                    else
                        mp.command(user_opts.play_pause_mbtn_left_command)
                    end
                end,
            })
        end
        group = true
        local count = { audio = 0, sub = 0 }
        for _, t in ipairs(mp.get_property_native("track-list") or {}) do
            if count[t.type] then count[t.type] = count[t.type] + 1 end
        end
        local function track_name(t)
            return t and (media_fs.lang_name(t.lang) or t.title or (locale.track .. " " .. t.id)) or locale.off
        end
        if count.audio > 1 then
            add({
                icon = glyph_of(icons.audio),
                label = locale.audio,
                submenu = "audio",
                meta = track_name(mp.get_property_native("current-tracks/audio")),
            })
        end
        if count.sub > 0 then
            add({
                icon = glyph_of(icons.subtitle),
                label = locale.subtitles,
                submenu = "sub",
                meta = track_name(mp.get_property_native("current-tracks/sub")),
            })
        end
        if not state.is_image then
            add({
                icon = glyph_of(icons.speed),
                label = locale.speed_control,
                submenu = "speed",
                meta = media_fs.speed_label(mp.get_property_number("speed", 1)),
            })
        end
        local chapters = mp.get_property_native("chapter-list") or {}
        if #chapters > 0 then
            local ch = mp.get_property_number("chapter", -1)
            add({
                icon = glyph_of(icons.chapters),
                label = locale.chapters,
                submenu = "chapter",
                meta = ch >= 0 and string.format("%d / %d", ch + 1, #chapters) or nil,
            })
        end
        if state.playlist_count > 1 or dir then
            add({
                icon = glyph_of(icons.playlist),
                label = locale.playlist,
                submenu = "playlist",
                meta = state.playlist_count > 1 and string.format("%d / %d", state.playlist_pos_1, state.playlist_count) or nil,
            })
        end
        group = true
        if not state.is_image then
            add({
                icon = glyph_of(icons.loop_on),
                label = locale.loop,
                active = mp.get_property("loop-file") ~= "no",
                action = function() mp.command(user_opts.file_loop_mbtn_left_command) end,
            })
        end
        add({
            icon = glyph_of(icons.pin or icons.ontop_on),
            label = locale.keep_on_top,
            active = mp.get_property_bool("ontop", state.ontop == true),
            action = function() mp.command(user_opts.ontop_mbtn_left_command) end,
        })
        add({
            icon = glyph_of(icons.fullscreen),
            label = locale.fullscreen,
            active = state.fullscreen,
            action = function() mp.command(user_opts.fullscreen_mbtn_left_command) end,
        })
        group = true
        add({
            icon = glyph_of(icons.screenshot),
            label = locale.screenshot,
            action = function() ctx.shader.screenshot_without_glass(ctx, user_opts.screenshot_mbtn_left_command) end,
        })
        add({
            icon = glyph_of(icons.stats),
            label = locale.stats_info,
            action = function() mp.command(user_opts.info_mbtn_left_command) end,
        })
        group = true
        add({ icon = glyph_of(icons.window.close), label = locale.quit, action = function() mp.commandv("quit") end })

    elseif kind == "files" then
        title = locale.files_title
        local start_dir = platform.default_browse_dir(ctx, dir)
        items = {
            { icon = "menu_folder", label = locale.open_file, submenu = "browse", arg = start_dir },
            { icon = "menu_folder", label = locale.locations, submenu = "drives" },
            {
                icon = "menu_link",
                label = locale.online_play,
                action = function() state.open_online(nil, "files") end,
            },
            { icon = "menu_history", label = locale.recent_play, submenu = "recent" },
        }
        append_extensions(ctx, "files", items)

    elseif kind == "tracks" then
        title = locale.tracks_title
        local function track_meta(t)
            if not t then return locale.off end
            local name = media_fs.lang_name(t.lang) or t.title or (locale.track .. " " .. t.id)
            if #name > 12 then name = name:sub(1, 11) .. "…" end
            return name
        end
        local is_live = mp.get_property_bool("demuxer-via-network", false)
            and (mp.get_property_number("duration", 0) or 0) <= 0
        local ad = mp.get_property_number("audio-delay", 0) or 0
        local sd = mp.get_property_number("sub-delay", 0) or 0
        local ss = mp.get_property_number("sub-scale", 1) or 1

        local can_reset = math.abs(ad) >= 0.005
            or (not is_live and (math.abs(sd) >= 0.005 or math.abs(ss - 1) >= 0.005))
        header = {
            reset = true,
            enabled = can_reset,
            tooltip = locale.reset_panel_tip,
            action = function()
                mp.commandv("no-osd", "set", "audio-delay", "0")
                if not is_live then
                    mp.commandv("no-osd", "set", "sub-delay", "0")
                    mp.commandv("no-osd", "set", "sub-scale", "1")
                end
            end,
        }

        local track_list = mp.get_property_native("track-list") or {}
        local start_dir = platform.default_browse_dir(ctx, dir)
        local audio_opts = {}
        for _, t in ipairs(track_list) do
            if t.type == "audio" then
                local lang = media_fs.lang_name(t.lang)
                local lbl = t.title or lang or (locale.track .. " " .. t.id)
                local id = t.id
                audio_opts[#audio_opts + 1] = {
                    label = lbl,
                    active = t.selected == true,
                    action = function() mp.commandv("set", "aid", tostring(id)) end,
                }
            end
        end
        if not state.home_visible then
            audio_opts[#audio_opts + 1] = {
                label = locale.add_audio,
                submenu = "browse_audio",
                arg = start_dir,
            }
        end

        local sub_opts = {}
        local sid = mp.get_property("sid")
        sub_opts[#sub_opts + 1] = {
            label = locale.off,
            active = sid == "no" or sid == nil or sid == "",
            action = function() mp.commandv("set", "sid", "no") end,
        }
        for _, t in ipairs(track_list) do
            if t.type == "sub" then
                local lang = media_fs.lang_name(t.lang)
                local lbl = t.title or lang or (locale.track .. " " .. t.id)
                local active = t.selected == true
                if t["main-selection"] ~= nil then active = t.selected and t["main-selection"] == 0 end
                local id = t.id
                sub_opts[#sub_opts + 1] = {
                    label = lbl,
                    active = active,
                    action = function() mp.commandv("set", "sid", tostring(id)) end,
                }
            end
        end
        if not state.home_visible then
            sub_opts[#sub_opts + 1] = {
                label = locale.add_sub,
                submenu = "browse_sub",
                arg = start_dir,
            }
            sub_opts[#sub_opts + 1] = {
                label = locale.search_sub,
                action = function() mp.commandv("script-message-to", "sub_assrt", "sub-assrt") end,
            }
        end

        items = {
            {
                icon = "v2_audio",
                label = locale.audio_track_lbl or locale.audio,
                meta = track_meta(mp.get_property_native("current-tracks/audio")),
                selector = { id = "audio", options = audio_opts },
            },
            {
                icon = "v2_delay",
                label = locale.audio_delay,
                meta = providers.fmt_delay(ad),
                stepper = {
                    property = "audio-delay",
                    min = -1.0, max = 1.0, step = 0.1, default_val = 0, value = ad,
                    format = providers.fmt_delay,
                    read = function() return mp.get_property_number("audio-delay", 0) or 0 end,
                    on_change = function(v) mp.commandv("no-osd", "set", "audio-delay", string.format("%.1f", v)) end,
                },
            },
            {
                icon = "v2_subtitle",
                label = locale.sub_track_lbl or locale.subtitles,
                meta = track_meta(mp.get_property_native("current-tracks/sub")),
                sep = true,
                selector = { id = "sub", options = sub_opts },
            },
        }
        if not is_live then
            local function fmt_pct(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end
            items[#items + 1] = {
                icon = "v2_delay",
                label = locale.sub_delay_lbl,
                meta = providers.fmt_delay(sd),
                stepper = {
                    property = "sub-delay",
                    min = -1.0, max = 1.0, step = 0.1, default_val = 0, value = sd,
                    format = providers.fmt_delay,
                    read = function() return mp.get_property_number("sub-delay", 0) or 0 end,
                    on_change = function(v) mp.commandv("no-osd", "set", "sub-delay", string.format("%.1f", v)) end,
                },
            }
            items[#items + 1] = {
                icon = "v2_font_size",
                label = locale.sub_scale_lbl,
                meta = fmt_pct(ss),
                stepper = {
                    property = "sub-scale",
                    min = 0.5, max = 2.0, step = 0.1, default_val = 1.0, value = ss,
                    format = fmt_pct,
                    read = function() return mp.get_property_number("sub-scale", 1) or 1 end,
                    on_change = function(v) mp.commandv("no-osd", "set", "sub-scale", string.format("%.2f", v)) end,
                },
            }
        end
        local sound = mp.get_property_native("user-data/equalizer/sound-modes")
        if sound and sound.options then
            local sound_opts = {}
            local cur_lbl = locale.normal
            for _, mode in ipairs(sound.options) do
                local mid = mode.id
                local mlbl = sound_mode_label(ctx, mode)
                local act = (mid == sound.selected)
                if act then cur_lbl = mlbl end
                sound_opts[#sound_opts + 1] = {
                    label = mlbl,
                    active = act,
                    async_refresh = true,
                    action = function() mp.commandv("script-message-to", "equalizer", "set-sound-mode", mid) end,
                }
            end
            table.insert(items, 2, {
                icon = "v2_sound_mode",
                label = locale.sound_modes,
                meta = cur_lbl,
                selector = { id = "sound_modes", options = sound_opts },
            })
        end
        append_extensions(ctx, "tracks", items)

    elseif kind == "sound_modes" then
        title = locale.sound_modes
        local sound = mp.get_property_native("user-data/equalizer/sound-modes")
        if sound then
            for _, mode in ipairs(sound.options) do
                items[#items + 1] = {
                    label = sound_mode_label(ctx, mode), active = mode.id == sound.selected,
                    keep_open = true,
                    action = function() mp.commandv("script-message-to", "equalizer", "set-sound-mode", mode.id) end,
                }
            end
        end

    elseif kind == "audio_delay" then
        title = locale.audio_delay
        local ad = mp.get_property_number("audio-delay", 0) or 0
        items = numeric_row(ctx, title, "audio-delay", -1.0, 1.0, 0.1, ad, providers.fmt_delay, function(v)
            mp.commandv("no-osd", "set", "audio-delay", string.format("%.1f", v))
        end, 0)

    elseif kind == "sub_adjust" then
        title = locale.sub_adjust
        local sd = mp.get_property_number("sub-delay", 0) or 0
        local ss = mp.get_property_number("sub-scale", 1) or 1
        local sp = math.floor(state.user_subpos or mp.get_property_number("sub-pos", 95) or 95)
        items = {
            { label = locale.sub_delay_lbl, submenu = "sub_delay", meta = providers.fmt_delay(sd) },
            { label = locale.sub_scale_lbl, submenu = "sub_scale", meta = string.format("%d%%", math.floor(ss * 100 + 0.5)) },
            { label = locale.sub_pos_lbl, submenu = "sub_pos", meta = tostring(sp) },
            {
                label = locale.reset_sub,
                sep = true,
                keep_open = true,
                action = function()
                    mp.commandv("no-osd", "set", "sub-delay", "0")
                    mp.commandv("no-osd", "set", "sub-scale", "1")
                    ctx.events.set_subtitle_position(95)
                end,
            },
        }

    elseif kind == "sub_delay" then
        title = locale.sub_delay_lbl
        local sd = mp.get_property_number("sub-delay", 0) or 0
        items = numeric_row(ctx, title, "sub-delay", -1.0, 1.0, 0.1, sd, providers.fmt_delay, function(v)
            mp.commandv("no-osd", "set", "sub-delay", string.format("%.1f", v))
        end, 0)

    elseif kind == "sub_scale" then
        title = locale.sub_scale_lbl
        local ss = mp.get_property_number("sub-scale", 1) or 1
        items = numeric_row(ctx, title, "sub-scale", 0.5, 2.0, 0.1, ss, function(v)
            return string.format("%d%%", math.floor(v * 100 + 0.5))
        end, function(v)
            mp.commandv("no-osd", "set", "sub-scale", string.format("%.2f", v))
        end, 1.0)

    elseif kind == "sub_pos" then
        title = locale.sub_pos_lbl
        local sp = math.floor(state.user_subpos or mp.get_property_number("sub-pos", 95) or 95)
        items = numeric_row(ctx, title, "sub-pos", 60, 100, 5, sp, function(v)
            return tostring(math.floor(v + 0.5))
        end, function(v)
            ctx.events.set_subtitle_position(math.floor(v + 0.5))
        end, 95)

    elseif kind == "recent" then
        title = locale.recent_play
        local entries = media_fs.read_recent_entries()
        if type(entries) == "table" and #entries > 0 then
            for i, e in ipairs(entries) do
                if i > 20 then break end
                local cmd = e.value
                local target_val = type(cmd) == "table" and cmd[2] or nil
                local entry_idx = i
                items[#items + 1] = {
                    icon = "menu_video",
                    label = e.title or locale.unknown_media,
                    meta = e.hint,
                    action = function()
                        if type(cmd) == "table" and cmd[1] == "loadfile" and cmd[2] then
                            mp.commandv("loadfile", cmd[2], "replace")
                            mp.set_property_bool("pause", false)
                        end
                    end,
                    on_delete = function()
                        local cur, p = media_fs.read_recent_entries()
                        if type(cur) == "table" and #cur > 0 then
                            local removed = false
                            if cur[entry_idx] and cur[entry_idx].value and cur[entry_idx].value[2] == target_val then
                                table.remove(cur, entry_idx)
                                removed = true
                            elseif target_val ~= nil then
                                for j, item_e in ipairs(cur) do
                                    if item_e.value and item_e.value[2] == target_val then
                                        table.remove(cur, j)
                                        removed = true
                                        break
                                    end
                                end
                            end
                            if removed then
                                media_fs.write_recent_entries(p, cur)
                                if ctx.events then ctx.events.request_init() end
                            end
                        end
                        if ctx.menu_mgr then ctx.menu_mgr.refresh_menu_in_place() end
                    end,
                }
            end
            items[#items + 1] = {
                icon = glyph_of(icons.window.close),
                label = locale.recent_clear,
                sep = true,
                submenu = "recent_clear", meta = tostring(#entries),
            }
        else
            items[1] = { label = locale.recent_empty }
        end

    elseif kind == "recent_clear" then
        local entries = media_fs.read_recent_entries() or {}
        local count = #entries
        title = string.format(locale.recent_clear_count, count)
        items = {
            { label = locale.cancel, return_to_parent = true },
            { label = locale.recent_clear, keep_open = true, action = function()
                local current, file = media_fs.read_recent_entries()
                if not current or #current ~= count then return end
                mp.commandv("script-binding", "recentmenu/clear")
                if file then media_fs.write_recent_entries(file, {}) end
                ctx.menu_mgr.menu_activate(0)
            end },
        }

    elseif kind == "enhance" then
        title = locale.video_title
        local _, up_name = providers.current_upscale_state(ctx)
        local up_disp = up_name == "Off" and locale.off or (up_name == "Sharpen" and locale.upscale_sharpen_short or up_name)
        local interp_on, interp_name = providers.current_interp_state(ctx)
        local cur_interp = interp_on and interp_name or "Close"
        local in_disp = interp_on and interp_name or locale.off
        local br = math.floor((mp.get_property_number("brightness", 0) or 0) + 0.5)
        local ct = math.floor((mp.get_property_number("contrast", 0) or 0) + 0.5)
        local st_v = math.floor((mp.get_property_number("saturation", 0) or 0) + 0.5)

        header = {
            reset = true,
            enabled = (br ~= 0 or ct ~= 0 or st_v ~= 0),
            tooltip = locale.reset_panel_tip,
            action = function()
                mp.commandv("no-osd", "set", "brightness", "0")
                mp.commandv("no-osd", "set", "contrast", "0")
                mp.commandv("no-osd", "set", "saturation", "0")
            end,
        }

        local upscale_opts = {}
        for _, m in ipairs(CFG.UPSCALE_MODES) do
            local mode_name = m
            local disp = mode_name == "Off" and locale.off or (mode_name == "Sharpen" and locale.upscale_sharpen_short or mode_name)
            upscale_opts[#upscale_opts + 1] = {
                label = disp,
                active = (up_name == mode_name),
                async_refresh = true,
                action = function()
                    if mode_name == "Off" then
                        mp.commandv("script-message-to", "video_enhance", "upscale-off", "silent")
                    else
                        mp.commandv("script-message-to", "video_enhance", "upscale", providers.upscale_cmd_for(mode_name), "silent")
                    end
                end,
            }
        end

        local interp_opts = {}
        for _, m in ipairs(CFG.INTERP_MODES) do
            local mode_name = m
            local disp = mode_name == "Close" and locale.off or mode_name
            interp_opts[#interp_opts + 1] = {
                label = disp,
                active = (cur_interp == mode_name),
                async_refresh = true,
                action = function()
                    mp.commandv("script-message-to", "video_enhance", "interp", providers.interp_arg_for(mode_name), "silent")
                end,
            }
        end

        local function fmt_int(v) local n = math.floor(v + 0.5); return n > 0 and ("+" .. n) or tostring(n) end
        local function color_row(icon_name, label, prop, cur, sep)
            local row = numeric_row(ctx, label, prop, -50, 50, 5, cur, fmt_int, function(v)
                mp.commandv("no-osd", "set", prop, tostring(math.floor(v + 0.5)))
            end, 0)[1]
            row.icon = icon_name
            row.sep = sep
            row.slider.inline = true
            return row
        end

        items = {
            { icon = "v2_upscale", label = locale.upscale, meta = up_disp, selector = { id = "upscale", options = upscale_opts } },
            { icon = "v2_interp", label = locale.interpolation, meta = in_disp, selector = { id = "interp", options = interp_opts } },
            color_row("v2_brightness", locale.brightness_lbl, "brightness", br, true),
            color_row("v2_contrast", locale.contrast_lbl, "contrast", ct, false),
            color_row("v2_saturation", locale.saturation_lbl, "saturation", st_v, false),
        }
        append_extensions(ctx, "enhance", items)

    elseif kind == "upscale" then
        title = locale.upscale
        local _, up_name = providers.current_upscale_state(ctx)
        for _, m in ipairs(CFG.UPSCALE_MODES) do
            local mode_name = m
            local disp = mode_name == "Off" and locale.off or (mode_name == "Sharpen" and locale.upscale_sharpen_short or mode_name)
            items[#items + 1] = {
                label = disp,
                active = (up_name == mode_name),
                keep_open = true,
                async_refresh = true,
                action = function()
                    if mode_name == "Off" then
                        mp.commandv("script-message-to", "video_enhance", "upscale-off", "silent")
                    else
                        mp.commandv("script-message-to", "video_enhance", "upscale", providers.upscale_cmd_for(mode_name), "silent")
                    end
                end,
            }
        end

    elseif kind == "interp" then
        title = locale.interpolation
        local interp_on, interp_name = providers.current_interp_state(ctx)
        local cur = interp_on and interp_name or "Close"
        for _, m in ipairs(CFG.INTERP_MODES) do
            local mode_name = m
            local disp = mode_name == "Close" and locale.off or mode_name
            items[#items + 1] = {
                label = disp,
                active = (cur == mode_name),
                keep_open = true,
                async_refresh = true,
                action = function()
                    mp.commandv("script-message-to", "video_enhance", "interp", providers.interp_arg_for(mode_name), "silent")
                end,
            }
        end

    elseif kind == "tonemap" then
        title = locale.hdr_tone_mapping
        local tm = mp.get_property("tone-mapping", "auto") or "auto"
        for _, m in ipairs(CFG.TONE_MAPPINGS) do
            local mode_name = m
            items[#items + 1] = {
                label = mode_name == "auto" and locale.auto or mode_name,
                active = (tm == mode_name),
                keep_open = true,
                action = function() mp.commandv("no-osd", "set", "tone-mapping", mode_name) end,
            }
        end

    elseif kind == "aspect" then
        title = locale.aspect_ratio
        local asp_lbl = providers.current_aspect_label(ctx)
        for _, a in ipairs(CFG.ASPECT_MODES) do
            local entry = a
            local disp = entry.id == "auto" and locale.auto or entry.id
            items[#items + 1] = {
                label = disp,
                active = (asp_lbl == disp),
                keep_open = true,
                action = function() mp.commandv("no-osd", "set", "video-aspect-override", entry.cmd) end,
            }
        end

    elseif kind == "rotate" then
        title = locale.rotate_video
        local rot = math.floor(mp.get_property_number("video-rotate", 0) or 0) % 360
        for _, r in ipairs(CFG.ROTATE_MODES) do
            local deg = r
            items[#items + 1] = {
                label = string.format("%d°", deg),
                active = (rot == deg),
                keep_open = true,
                action = function() mp.commandv("no-osd", "set", "video-rotate", tostring(deg)) end,
            }
        end

    elseif kind == "panscan" then
        title = locale.panscan_short
        local ps_val = mp.get_property_number("panscan", 0) or 0
        items = numeric_row(ctx, title, "panscan", 0, 1.0, 0.1, ps_val, function(v)
            return string.format("%d%%", math.floor(v * 100 + 0.5))
        end, function(v)
            mp.commandv("no-osd", "set", "panscan", string.format("%.2f", v))
        end, 0)

    elseif kind == "color_adjust" then
        title = locale.color_adjust
        local br = math.floor(mp.get_property_number("brightness", 0) or 0)
        local ct = math.floor(mp.get_property_number("contrast", 0) or 0)
        local st_v = math.floor(mp.get_property_number("saturation", 0) or 0)
        local function fmt_int(v) local n = math.floor(v + 0.5); return n > 0 and ("+" .. n) or tostring(n) end
        items = {
            { label = locale.brightness_lbl, submenu = "color_brightness", meta = fmt_int(br) },
            { label = locale.contrast_lbl, submenu = "color_contrast", meta = fmt_int(ct) },
            { label = locale.saturation_lbl, submenu = "color_saturation", meta = fmt_int(st_v) },
            {
                label = locale.reset_color,
                sep = true,
                keep_open = true,
                action = function()
                    mp.commandv("no-osd", "set", "brightness", "0")
                    mp.commandv("no-osd", "set", "contrast", "0")
                    mp.commandv("no-osd", "set", "saturation", "0")
                end,
            },
        }

    elseif kind == "color_brightness" or kind == "color_contrast" or kind == "color_saturation" then
        local prop = kind == "color_brightness" and "brightness"
            or kind == "color_contrast" and "contrast" or "saturation"
        title = kind == "color_brightness" and locale.brightness_lbl
            or kind == "color_contrast" and locale.contrast_lbl or locale.saturation_lbl
        local cur = math.floor(mp.get_property_number(prop, 0) or 0)
        items = numeric_row(ctx, title, prop, -50, 50, 5, cur, function(v)
            local n = math.floor(v + 0.5)
            return n > 0 and ("+" .. n) or tostring(n)
        end, function(v)
            mp.commandv("no-osd", "set", prop, tostring(math.floor(v + 0.5)))
        end, 0)

    elseif kind == "skip_intro" then
        title = locale.skip_intro_hub
        local skip_s = mp.get_property_bool("user-data/skip-intro-auto-skip-start", false)
        local skip_e = mp.get_property_bool("user-data/skip-intro-auto-skip-end", false)
        items = {
            {
                label = locale.auto_skip_intro,
                active = skip_s,
                toggle = true,
                switch_key = "skip_s",
                async_refresh = true,
                action = function() mp.commandv("script-message-to", "skip_intro", "toggle-auto-start") end,
            },
            {
                label = locale.auto_skip_outro,
                active = skip_e,
                toggle = true,
                switch_key = "skip_e",
                async_refresh = true,
                action = function() mp.commandv("script-message-to", "skip_intro", "toggle-auto-end") end,
            },
            {
                label = locale.mark_intro,
                sep = true,
                keep_open = true,
                action = function() mp.commandv("script-message-to", "skip_intro", "set-mark", "start") end,
            },
            {
                label = locale.mark_outro,
                keep_open = true,
                action = function() mp.commandv("script-message-to", "skip_intro", "set-mark", "end") end,
            },
            {
                label = locale.clear_skip_marks,
                sep = true,
                keep_open = true,
                action = function() mp.commandv("script-message-to", "skip_intro", "clear-marks") end,
            },
        }

    elseif kind == "settings" then
        title = locale.settings_title
        local function apply_pref()
            ctx.theme.update_glass_look(ctx)
            ctx.shader.install(ctx)
            ctx.prefs.save(ctx)
            if ctx.events then ctx.events.request_init() end
        end
        local function apply_theme_id(name)
            if ctx.theme.get_active() == name then return end
            ctx.theme.set_active(ctx, name)
            ctx.styles.set_osc_styles(ctx)
            apply_pref()
        end
        local active_theme = ctx.theme.get_active()
        local seg_idx = active_theme == "frosted-dark" and 3 or (active_theme == "sheer-glass" and 2 or 1)
        items = {
            {
                label = (locale.theme_liquid or "Liquid") .. " / " .. (locale.theme_sheer or "Sheer") .. " / " .. (locale.theme_frosted or "Frosted"),
                keep_open = true,
                segmented = {
                    options = {
                        { id = "liquid-glass", label = locale.theme_liquid or "Liquid" },
                        { id = "sheer-glass", label = locale.theme_sheer or "Sheer" },
                        { id = "frosted-dark", label = locale.theme_frosted or "Frosted" },
                    },
                    active_index = seg_idx,
                },
                action = function(target_id)
                    if type(target_id) == "string" then
                        apply_theme_id(target_id)
                    end
                end,
            },
            {
                label = locale.pref_reduce_motion,
                active = user_opts.reduce_motion == true,
                toggle = true,
                switch_key = "pref_motion",
                sep = true,
                action = function()
                    user_opts.reduce_motion = not user_opts.reduce_motion
                    apply_pref()
                end,
            },
            {
                label = locale.pref_reduce_transparency,
                active = user_opts.glass_reduce_transparency == true,
                toggle = true,
                switch_key = "pref_transparency",
                action = function()
                    user_opts.glass_reduce_transparency = not user_opts.glass_reduce_transparency
                    apply_pref()
                end,
            },
            {
                label = locale.pref_increase_contrast,
                active = user_opts.glass_increase_contrast == true,
                toggle = true,
                switch_key = "pref_contrast",
                action = function()
                    user_opts.glass_increase_contrast = not user_opts.glass_increase_contrast
                    apply_pref()
                end,
            },
            {
                label = locale.pref_persistent_progress,
                active = user_opts.persistent_progress == true,
                toggle = true,
                switch_key = "pref_progress",
                sep = true,
                action = function()
                    user_opts.persistent_progress = not user_opts.persistent_progress
                    state.persistent_progress_toggle = user_opts.persistent_progress
                    apply_pref()
                end,
            },
            {
                label = locale.pref_keep_on_pause,
                active = user_opts.keeponpause ~= "no",
                toggle = true,
                switch_key = "pref_keeponpause",
                action = function()
                    user_opts.keeponpause = user_opts.keeponpause == "no" and "bottombar" or "no"
                    if user_opts.keeponpause ~= "no" then user_opts.showonpause = true end
                    state.keeponpause_active = state.pause and user_opts.keeponpause == "bottombar"
                    apply_pref()
                end,
            },
        }

    end

    return title, items, header, arg
end

return providers
