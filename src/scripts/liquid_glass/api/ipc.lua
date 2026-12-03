-- Public IPC & Extension Contract for mpv-liquid-glass (Reserved Extension Interface).
-- Exposes user-data/liquid-glass/* properties and script messages for external plugins.
local ipc = {}

function ipc.init(ctx)
    local mp = ctx.mp
    local utils = ctx.utils
    local state = ctx.state
    local events = ctx.events
    local menu_mgr = ctx.menu_mgr
    local user_opts = ctx.user_opts

    mp.set_property("user-data/liquid-glass/version", ctx.version)

    mp.register_script_message("osc-visibility", function(mode, no_osd)
        events.visibility_mode(mode, no_osd)
    end)

    mp.register_script_message("osc-idlescreen", function(mode, no_osd)
        events.idlescreen_visibility(mode, no_osd)
    end)

    mp.register_script_message("open-menu", function(kind)
        if not state.enabled then return end
        local workspace_kinds = {
            files = true, recent = true, browse = true, drives = true,
            browse_sub = true, browse_audio = true, playlist = true,
        }
        if kind == "sidebar" then kind = "files" end
        if state.online_form then state.close_online(true) end
        state.osc_visible = true
        state.showtime = mp.get_time()
        if state.home_visible then
            if workspace_kinds[kind] or kind == "sound_modes" then
                menu_mgr.open_menu(kind, nil, { workspace = true, keyboard = kind == "sound_modes" })
            end
        elseif kind == "playlist" then
            menu_mgr.open_menu("playlist", "file_playlist", { panel_width = true })
        elseif kind == "files" then
            menu_mgr.open_menu("files", "file_menu")
        elseif workspace_kinds[kind] then
            menu_mgr.open_menu(kind, "file_menu", { panel_width = true })
        else
            menu_mgr.open_menu(kind, nil, { keyboard = kind == "sound_modes" })
        end
    end)

    mp.register_script_message("close-menu", function(kind)
        local menu = ctx.menu_state.active
        if not kind or (menu and menu.kind == kind) then menu_mgr.close_menu() end
    end)

    mp.register_script_message("online-input", function()
        state.open_online(nil, "files")
    end)

    mp.register_script_message("home-primary", function()
        if not state.home_visible then return end
        if state.load_state == "loading" then
            mp.commandv("stop")
            state.load_state = nil
            events.request_init()
        else
            menu_mgr.open_menu("browse", nil, { workspace = true })
        end
    end)

    local function toggle_panel()
        if not state.enabled then return end
        if state.online_form then state.close_online(); return end
        if ctx.menu_state.active then
            menu_mgr.close_menu()
        else
            state.osc_visible = true
            if state.home_visible then menu_mgr.open_menu("files", nil, { workspace = true })
            else menu_mgr.open_menu("files", "file_menu") end
        end
    end

    mp.register_script_message("toggle-panel", toggle_panel)
    mp.register_script_message("toggle-sidebar", toggle_panel)

    mp.register_script_message("toggle-language", function()
        ctx.i18n.toggle_language(ctx)
    end)

    mp.register_script_message("screenshot", function(mode)
        ctx.shader.screenshot_without_glass(ctx, "osd-msg screenshot " .. (mode or "subtitles"))
    end)

    mp.register_script_message("osc-show", events.show_osc)

    mp.register_script_message("osc-hide", function()
        if user_opts.visibility == "auto" then
            events.hide_osc()
            events.hide_wc()
        end
    end)

    mp.add_key_binding(nil, "visibility", function()
        events.visibility_mode("cycle")
    end)

    mp.add_key_binding(nil, "progress-toggle", function()
        user_opts.persistent_progress = not user_opts.persistent_progress
        state.persistent_progress_toggle = user_opts.persistent_progress
        events.request_init()
    end)

    mp.register_script_message("thumbz-info", function(json)
        local data = utils.parse_json(json)
        if type(data) ~= "table" or not data.width or not data.height then
            ctx.msg.error("thumbz-info: received json didn't produce a table with thumbnail information")
            return
        end
        ctx.thumbz.width, ctx.thumbz.height, ctx.thumbz.disabled = data.width, data.height, data.disabled
        ctx.thumbz.present = true
        if state.osc_visible and not ctx.thumbz.disabled then
            mp.commandv("script-message-to", "thumbz", "prepare")
        end
    end)

    mp.register_script_message("thumbz-cover", function(path, file)
        menu_mgr.cover_ready(path, file)
    end)

    -- Extension IPC: Menu item injection
    mp.register_script_message("register-menu-item", function(json)
        local spec = utils.parse_json(json)
        if type(spec) ~= "table" then
            ctx.msg.warn("register-menu-item: invalid JSON payload")
            return
        end
        local section = spec.section or "more"
        if ctx.menu_reg.register_item(section, spec) then
            local active = ctx.menu_state.active
            if active and active.kind == section then
                menu_mgr.refresh_menu_in_place()
            end
        end
    end)

    mp.register_script_message("unregister-menu-item", function(id)
        if ctx.menu_reg.unregister_item(id) and ctx.menu_state.active then
            menu_mgr.refresh_menu_in_place()
        end
    end)

    mp.register_script_message("open-custom-menu", function(json)
        if not state.enabled then return end
        local spec = utils.parse_json(json)
        if type(spec) ~= "table" then
            ctx.msg.warn("open-custom-menu: invalid JSON payload")
            return
        end
        menu_mgr.open_custom_menu(spec)
    end)

    -- Extension IPC: Theme registration and runtime switching
    mp.register_script_message("register-theme", function(json)
        local spec = utils.parse_json(json)
        if type(spec) ~= "table" or type(spec.name) ~= "string" then
            ctx.msg.warn("register-theme: invalid JSON payload")
            return
        end
        ctx.theme.register(spec.name, spec.tokens or spec)
    end)

    mp.register_script_message("set-theme", function(name)
        local m = ctx.menu_state.active
        if m and m.dragging_slider and m.items[m.dragging_slider].theme_id
            and ctx.math.contains(ctx.theme.list(), ctx.theme.resolve_name(name)) then
            ctx.menu_mgr.cancel_slider()
        end
        if ctx.theme.set_active(ctx, name) then
            local active_m = ctx.menu_state.active
            if active_m and (active_m.kind == "settings" or active_m.kind == "more") then
                ctx.menu_mgr.refresh_menu_in_place()
            end
            ctx.styles.set_osc_styles(ctx)
            events.request_init()
            events.request_tick()
        else
            ctx.msg.warn("set-theme: unknown theme '" .. tostring(name) .. "'")
        end
    end)

    -- ACC (Adaptive Content Contrast) A/B & dev debug controls
    mp.register_script_message("acc-toggle", function(mode)
        if not ctx.acc then return end
        local on = ctx.acc.set_enabled(ctx, mode)
        events.request_tick()
        mp.osd_message("ACC: " .. (on and "ON" or "OFF"), 1.2)
    end)

    mp.register_script_message("acc-debug", function(mode)
        if not ctx.acc then return end
        local dbg = ctx.acc.set_debug(ctx, mode)
        events.request_tick()
        local labels = { [0] = "OFF", [1] = "MASK+HEAT", [2] = "METRICS(RGB)" }
        mp.osd_message("ACC Debug: " .. (labels[dbg] or tostring(dbg)), 1.5)
    end)

    mp.register_script_message("acc-micro-frost", function(mode)
        if not ctx.acc then return end
        local on = ctx.acc.set_micro_frost(ctx, mode)
        events.request_tick()
        mp.osd_message("ACC Micro-Frost: " .. (on and "ON" or "OFF"), 1.2)
    end)
end

return ipc
