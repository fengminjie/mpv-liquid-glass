-- Staging-only observability and deterministic fixture hook for automated UI tests.
-- Loaded only when tests/support/test_hook.lua is staged into scripts/liquid_glass/api/.
-- Never packaged into release archives or installed to end-user directories.
return function(ctx)
    local mp = ctx.mp
    local utils = ctx.utils
    local state = ctx.state
    local media_fs = ctx.media_fs

    local calls = {seek = 0, saves = 0}
    local commandv, save = mp.commandv, ctx.prefs.save
    mp.commandv = function(command, ...)
        if command == "seek" then
            calls.seek = calls.seek + 1
            calls.seek_target = select(1, ...)
        end
        return commandv(command, ...)
    end
    ctx.prefs.save = function(...)
        calls.saves = calls.saves + 1
        return save(...)
    end
    -- Capture the identical composited surface with just its text glyphs suppressed.
    local hide_text, hide_deck_ink = false, false
    local render_elements = ctx.elem_mod.render_elements
    ctx.elem_mod.render_elements = function(c, ...)
        if not hide_deck_ink then return render_elements(c, ...) end
        local saved = {}
        for _, e in ipairs(c.elements) do
            if e.type == "button" and e.layout.group == "bottom" and e.content then
                saved[e], e.content = e.content, ""
            end
        end
        render_elements(c, ...)
        for e, content in pairs(saved) do e.content = content end
    end
    local batch_new = ctx.surface.batch_new
    ctx.surface.batch_new = function()
        local batch = batch_new()
        if hide_text then
            local text_of = batch.text_of
            batch.text_of = function(b)
                for i = 1, b.n do
                    if b.list[i].text:find("\\fs%d") then b.list[i].text = "" end
                end
                return text_of(b)
            end
        end
        return batch
    end
    mp.register_script_message("test-material-render", function(mode, text)
        hide_text = text == "hidden"
        hide_deck_ink = text == "deck-hidden"
        if mode and ctx.user_opts.glass_blur ~= (mode == "gpu") then
            ctx.user_opts.glass_blur = mode == "gpu"
            ctx.events.request_init()
        end
        ctx.events.request_tick()
    end)

    local test_browse_root = nil
    local orig_default_browse_dir = ctx.platform.default_browse_dir

    ctx.platform.default_browse_dir = function(c, current_dir)
        if test_browse_root and (not current_dir or current_dir == "") then
            return test_browse_root
        end
        return orig_default_browse_dir(c, current_dir)
    end

    mp.register_script_message("test-browse-root", function(dir)
        if type(dir) == "string" and dir ~= "" then
            test_browse_root = dir
            state.last_browse_dir = dir
        else
            test_browse_root = nil
        end
    end)

    mp.register_script_message("test-online-text", function(text)
        if not state.online_form then return end
        local s = type(text) == "string" and text or ""
        state.online_text = s
        state.online_cursor = #s
        state.online_select_all = false
        state.online_error = nil
        if ctx.events then ctx.events.request_tick() end
    end)

    mp.register_script_message("test-clipboard", function(text)
        if type(text) == "string" then
            mp.set_property("clipboard/text", text)
        end
    end)

    mp.register_script_message("test-snapshot", function()
        local d = state.osd_dimensions or {}
        local p = ctx.osc_param
        local gb = ctx.glass_blur or {}
        local uo = ctx.user_opts

        local elems = {}
        for k, e in pairs(ctx.elements or {}) do
            local key = (type(e) == "table" and e.name) or k
            if type(key) == "string" and type(e) == "table" then
                local content_str = ""
                if type(e.content) == "function" then
                    local ok, val = pcall(e.content)
                    content_str = ok and tostring(val or "") or ""
                elseif e.content ~= nil then
                    content_str = tostring(e.content)
                end
                elems[key] = {
                    name = key,
                    type = e.type,
                    visible = e.visible == true,
                    enabled = e.enabled == true,
                    no_hover = e.no_hover == true,
                    hover_box = e.hover_box,
                    hitbox = e.hitbox,
                    style = e.layout and e.layout.style,
                    fill_alpha = e.layout and e.layout.alpha[1],
                    content = content_str,
                }
                if e.hitbox and e.enabled and (key == "seekbar" or key == "volumebar") then
                    local along, hw, hh = ctx.seekbar.get_handle_pos(ctx, e)
                    local b, vertical = e.hitbox, e.layout.slider.vertical
                    elems[key].thumb = {
                        x = vertical and (b.x1 + b.x2) / 2 or b.x1 + along,
                        y = vertical and b.y1 + along or (b.y1 + b.y2) / 2,
                        w = 2 * hw, h = 2 * hh,
                    }
                end
            end
        end

        local menu_snap = nil
        local m = ctx.menu_state and ctx.menu_state.active
        if m then
            if not m.geo and p.playresx > 0 and ctx.menu_rend then
                pcall(ctx.menu_rend.menu_geometry, ctx, m)
            end
            local g = m.geo
            local items_snap = {}
            for i, it in ipairs(m.items or {}) do
                local rect = nil
                local cell = g and g.cells[i - (m.scroll or 0)]
                if cell then
                    rect = {
                        x1 = cell.x, y1 = cell.y, x2 = cell.x + cell.w, y2 = cell.y + m.row_h,
                        del_x = it.on_delete and (cell.x + cell.w - 20) or nil,
                        del_y = it.on_delete and (cell.y + m.row_h / 2) or nil,
                    }
                end
                items_snap[#items_snap + 1] = {
                    index = i,
                    label = it.raw or it.label or "",
                    raw = it.raw,
                    fit = it.fit,
                    meta = it.meta,
                    active = it.active == true,
                    toggle = it.toggle == true,
                    switch_key = it.switch_key,
                    sep = it.sep == true,
                    submenu = it.submenu ~= nil,
                    submenu_kind = it.submenu,
                    has_delete = it.on_delete ~= nil,
                    slider = it.slider and { key = it.slider.key, min = it.slider.min, max = it.slider.max, value = it.slider.value, stops = it.slider.stops, property = it.slider.property } or nil,
                    segmented = it.segmented and { active_side = it.segmented.active_side, active_index = it.segmented.active_index, options = it.segmented.options, left_id = it.segmented.left_id, right_id = it.segmented.right_id } or nil,
                    theme_id = it.theme_id,
                    track = m.slider_bounds and m.slider_bounds[i] or nil,
                    rect = rect,
                }
            end
            menu_snap = {
                kind = m.kind,
                dragging_slider = m.dragging_slider,
                hover = m.hover,
                keyboard = m.keyboard == true,
                settled = g and ctx.menu_rend.menu_motion(ctx, m, g).done or false,
                arg = m.arg,
                title = m.title,
                back = m.back == true,
                anchor = m.anchor,
                workspace = m.workspace == true,
                pinned = m.pinned == true,
                scroll = m.scroll or 0,
                row_h = m.row_h,
                header = m.header and m.header.label or nil,
                geo = g and {
                    x = g.x, y = g.y, w = g.w, h = g.h,
                    top = g.top, rows = g.rows, columns = g.columns, scrolls = g.scrolls == true,
                } or nil,
                items = items_snap,
            }
        end

        local snap = {
            version = ctx.version,
            calls = calls, focus = state.deck_focus, focus_visible = state.deck_focus_visible == true,
            seek_preview = state.seek_preview, inline_volume = state.inline_volume,
            font = ctx.ui_font.regular,
            layout = uo.layout,
            language = uo.language,
            theme = ctx.theme and ctx.theme.get_active() or uo.theme,
            osc_visible = state.osc_visible == true,
            wc_visible = state.wc_visible == true,
            idle_active = state.idle_active == true,
            menu_open = state.menu_open == true,
            online_form = state.online_form == true,
            load_state = state.load_state,
            last_target = state.last_target,
            tick_delay = ctx.tick_delay,
            resize_active = state.resize_active == true,
            osd = {
                w = d.w or 0,
                h = d.h or 0,
                aspect = d.aspect or 0,
                playresx = p.playresx or 0,
                playresy = p.playresy or 0,
            },
            panel_rect = state.panel_rect,
            volume_rect = state.volume_rect,
            volume_expanded = state.volume_expanded == true,
            home = {
                logo = state.home_logo,
                stage = state.home_stage,
                idle_logo_shown = state.idle_logo_shown,
            },
            wc = {
                visible = state.wc_visible == true,
                wc_rect = state.wc_rect,
                wt_rect = state.wt_rect,
                buttons = state.windowcontrols_buttons == true,
                title = state.windowcontrols_title == true,
            },
            elements = elems,
            online = {
                active = state.online_form == true,
                text = state.online_text or "",
                cursor = state.online_cursor or 0,
                error = state.online_error,
                focus = state.online_focus,
                hover_box = elems["online_text"] and elems["online_text"].hover_box or nil,
            },
            menu = menu_snap,
            glass = {
                active = ctx.shader and ctx.shader.active(ctx) or false,
                loaded = gb.loaded == true,
                suspended = gb.suspended == true,
                failed = gb.failed == true,
                path = gb.path,
                sig = gb.sig,
                look = ctx.glass_look,
            },
            margins = p.video_margins,
            opts = {
                language = uo.language,
                theme = uo.theme,
                layout = uo.layout,
                reduce_motion = uo.reduce_motion == true,
                glass_reduce_transparency = uo.glass_reduce_transparency == true,
                glass_increase_contrast = uo.glass_increase_contrast == true,
                persistent_progress = uo.persistent_progress == true,
                keeponpause = uo.keeponpause,
                glass_blur = uo.glass_blur == true,
            },
            prefs_path = mp.command_native({"expand-path", "~~/liquid-glass-prefs.json"}),
            recent_path = select(2, media_fs.read_recent_entries()),
        }

        mp.set_property_native("user-data/liquid-glass/test", snap)
    end)
end
