-- Menu stack lifecycle, keyboard/mouse event handling, and custom menu entry points.
local manager = {}
local slider = require("ui.slider")

function manager.init(ctx)
    local mp = ctx.mp
    local M = ctx.math
    local state = ctx.state
    local ms = ctx.menu_state
    local CFG = ctx.menu_prov.CFG
    local renderer = ctx.menu_rend
    local providers = ctx.menu_prov
    local esc = ctx.media_fs.esc

    local function req_tick()
        if ctx.events then ctx.events.request_tick() end
    end

    local function req_init()
        if ctx.events then ctx.events.request_init() end
    end

    local discard_release = false
    local activate_expanded_option
    local function recompute_header_reset(menu)
        if not menu or not menu.header or not menu.header.reset then return end
        local dirty = false
        for _, it in ipairs(menu.items) do
            local ctrl = it.slider or it.stepper
            if ctrl and ctrl.default_val ~= nil and ctrl.value ~= nil then
                local tol = (ctrl.step or 1) * 0.25
                if math.abs(ctrl.value - ctrl.default_val) >= tol then
                    dirty = true
                    break
                end
            end
        end
        menu.header.enabled = dirty
    end

    local function sync_value(item, value)
        local ctrl = item.slider or item.stepper
        if not ctrl then return end
        ctrl.value = value
        item.meta = esc(ctrl.format and ctrl.format(value) or tostring(value))
    end

    local function apply_stepper(menu, row, value)
        local item = menu and menu.items[row]
        local stp = item and item.stepper
        if not stp then return false end
        local clamped = slider.at(stp, (value - stp.min) / math.max(1e-6, stp.max - stp.min))
        if math.abs(clamped - stp.value) > 1e-6 then
            sync_value(item, clamped)
            if stp.on_change then stp.on_change(clamped) end
            recompute_header_reset(menu)
            req_tick()
        end
        return true
    end

    function manager.cancel_slider(external)
        local m = ms.active
        if not m or not m.dragging_slider then return false end
        local item = m.items[m.dragging_slider]
        local sl, origin = item.slider, m.slider_origin
        m.dragging_slider, m.slider_origin, m.slider_grab_offset, m.pressed, m.pressed_del = nil, nil, nil, nil, nil
        discard_release = true
        if not external then
            local changed = sl.value ~= origin.value
            sync_value(item, origin.value)
            if sl.on_cancel then sl.on_cancel(origin.value, origin.context)
            elseif changed and sl.on_preview then sl.on_preview(origin.value) end
        end
        req_tick()
        return true
    end

    local function stop_observing(menu)
        for _, callback in ipairs(menu.observers or {}) do mp.unobserve_property(callback) end
    end

    local function observe_sliders(menu)
        menu.observers = {}
        for index, item in ipairs(menu.items) do
            local sl = item.slider or item.stepper
            if sl and sl.property then
                local function update()
                    if ms.active ~= menu then return end
                    local value = sl.read()
                    if value == nil or math.abs(value - sl.value) < 0.000001 then return end
                    if menu.dragging_slider == index then manager.cancel_slider(true) end
                    sync_value(item, value)
                    recompute_header_reset(menu)
                    req_tick()
                end
                menu.observers[#menu.observers + 1] = update
                mp.observe_property(sl.property, "native", update)
            end
        end
    end

    local function adjust(direction, page, endpoint)
        local m = ms.active
        if not m then return false end
        local index = m.hover or (m.solo and 1)
        local item = index and m.items[index]
        if not item then return false end
        if item.stepper then
            if m.dragging_stepper then return true end
            local stp = item.stepper
            local value = endpoint and stp[endpoint] or slider.next(stp, direction, page and 5 or 1)
            return apply_stepper(m, index, value)
        end
        if not item.slider then return false end
        if m.dragging_slider then return true end
        local sl = item.slider
        m.hover, m.rail_focus = index, index
        local value = endpoint and sl[endpoint] or slider.next(sl, direction, page and (sl.stops and 2 or 10) or 1)
        if sl.on_start then sl.on_start() end
        manager.menu_slider_apply(index, value, true)
        return true
    end

    local function menu_keys(enable)
        local function move_grid(dx, dy)
            local m = ms.active
            local columns = m.geo and m.geo.columns or 1
            if columns == 1 then return false end
            local index = m.hover or 0
            if index == 0 then
                if dx > 0 or dy > 0 then manager.menu_move(1) end
                return true
            end
            local col = (index - 1) % columns + dx
            local target = index + dx + dy * columns
            if col >= 0 and col < columns and target >= 1 and target <= #m.items then
                manager.menu_move(target - index)
            elseif dy < 0 and target < 1 and m.back then
                manager.menu_move(-index)
            end
            return true
        end

        local function confirm()
            local menu = ms.active
            if not menu then return end
            if menu.expanded_id and menu.geo and menu.geo.in_frame then
                local ex = menu.geo.in_frame
                local idx = menu.expanded_hover
                if idx and ex.item and ex.item.selector and ex.item.selector.options[idx] then
                    activate_expanded_option(menu, ex.parent_row, ex.item.selector.options[idx])
                else
                    manager.menu_activate(0)
                end
                return
            end
            if menu.hover ~= nil then return manager.menu_activate(menu.hover) end
            if menu.solo then return manager.menu_activate(1) end
        end
        local keys = {
            { "ESC", function()
                local menu = ms.active
                if manager.cancel_slider() then return end
                if menu and menu.expanded_id then
                    menu.expanded_id, menu.expanded_hover, menu.expanded_pressed, menu.expanded_scroll = nil, nil, nil, 0
                    menu.geo = nil
                    req_tick()
                    return
                end
                if menu and menu.kind == "recent_clear" then return manager.menu_activate(0) end
                if menu and menu.pinned then
                    if menu.back then manager.menu_activate(0)
                    elseif state.fullscreen then mp.commandv("set", "fullscreen", "no") end
                else
                    manager.close_menu()
                end
            end },
            { "UP", function()
                if not move_grid(0, -1) and not (ms.active.solo and adjust(1)) then manager.menu_move(-1) end
            end },
            { "DOWN", function()
                if not move_grid(0, 1) and not (ms.active.solo and adjust(-1)) then manager.menu_move(1) end
            end },
            { "LEFT", function()
                local menu = ms.active
                local item = menu and menu.hover and menu.items[menu.hover]
                if item and item.segmented then
                    manager.menu_activate(menu.hover, -1)
                    return
                end
                if not move_grid(-1, 0) and not adjust(-1) and ms.active.back then manager.menu_activate(0) end
            end },
            { "BS", function() local menu = ms.active; if menu and (menu.back or menu.expanded_id) then manager.menu_activate(0) end end },
            { "RIGHT", function()
                local menu = ms.active
                local item = menu and menu.hover and menu.items[menu.hover]
                if item and item.segmented then
                    manager.menu_activate(menu.hover, -2)
                    return
                end
                if move_grid(1, 0) or adjust(1) then return end
                if item and item.submenu then manager.menu_activate(menu.hover) end
            end },
            { "HOME", function() adjust(-1, false, "min") end },
            { "END", function() adjust(1, false, "max") end },
            { "PGUP", function() adjust(1, true) end },
            { "PGDWN", function() adjust(-1, true) end },
            { "SPACE", confirm },
            { "ENTER", confirm },
            { "KP_ENTER", confirm },
            { "DEL", function()
                local menu = ms.active
                local item = menu and menu.hover and menu.items[menu.hover]
                if item and item.on_delete then item.on_delete() end
            end },
        }
        for i, k in ipairs(keys) do
            local name = "liquid-glass-menu-" .. i
            if enable then
                local handle = k[2]
                mp.add_forced_key_binding(k[1], name, function()
                    if ms.active then ms.active.keyboard, ms.active.hover_del = true, nil end
                    handle()
                    req_tick()
                end, { repeatable = true })
            else
                mp.remove_key_binding(name)
            end
        end
        if enable then
            M.set_virt_mouse_area(ctx, 0, 0, ctx.osc_param.playresx, ctx.osc_param.playresy, "menu-hover")
            mp.enable_key_bindings("menu-hover")
        else
            mp.disable_key_bindings("menu-hover")
            M.set_virt_mouse_area(ctx, 0, 0, 0, 0, "menu-hover")
        end
    end

    function manager.close_menu()
        if state.workspace_leave_timer then
            state.workspace_leave_timer:kill()
            state.workspace_leave_timer = nil
        end
        local menu = ms.active
        if not menu then return end
        if menu.tip_timer then menu.tip_timer:kill(); menu.tip_timer = nil end
        manager.cancel_slider()
        stop_observing(menu)
        ms.cover_want = {}
        renderer.menu_covers_sync(ctx)
        menu.closing = mp.get_time()
        ms.closing = menu.geo and menu or nil
        ms.active = nil
        state.menu_open = false
        menu_keys(false)
        ctx.focus.restore(ctx)
        -- Keep the visible deck's bindings alive through the matching button release.
        if not state.osc_visible then
            for _, name in ipairs({ "input", "input_wheel", "input_mid" }) do
                mp.disable_key_bindings(name)
            end
            state.input_enabled = false
        end
        if ctx.events and ctx.events.refresh_input_area then
            ctx.events.refresh_input_area()
        end
        req_tick()
    end

    local function activate_menu_object(kind, title, items, header, resolved_arg, anchor_name, opts)
        local had_menu = ms.active ~= nil
        local origin = ms.active and ms.active.geo
        local prev_t0 = ms.active and ms.active.t0
        if ms.active then stop_observing(ms.active) else menu_keys(true) end
        ms.closing = nil

        local active, icons_mode, covers, has_sliders = nil, false, false, false
        for i, item in ipairs(items) do
            item.raw = item.label
            item.label = esc(item.label)
            item.meta = (item.meta and item.meta ~= "") and esc(item.meta) or nil
            if item.selector and item.selector.options then
                for _, opt in ipairs(item.selector.options) do
                    opt.raw = opt.label
                    opt.label = esc(opt.label)
                end
            end
            if item.active and not active then active = i end
            if item.icon or item.cover then icons_mode = true end
            if item.cover then covers = true end
            if item.slider and not item.theme_id and not item.slider.inline then has_sliders = true end
        end

        state.menu_open = true
        if header and header.label then header.label = esc(header.label) end
        local stack = opts.stack or {}
        local m = {
            kind = kind,
            arg = resolved_arg or opts.arg,
            stack = stack,
            title = title and esc(title) or nil,
            items = items,
            header = #stack == 0 and header or nil,
            covers = covers,
            row_h = covers and CFG.COVER_ROW_H or (has_sliders and 46 or CFG.row_h),
            anchor = anchor_name,
            at = opts.at,
            row_y = opts.row_y,
            back = opts.workspace or #stack > 0 or opts.back == true,
            icons = icons_mode,
            solo = #items == 1 and items[1].slider ~= nil,
            workspace = opts.workspace,
            panel_width = opts.panel_width,
            pinned = opts.pinned,
            hover_open = opts.hover_open,
            hover = opts.keyboard and math.min(#items, opts.focus or active or 1) or nil,
            keyboard = opts.keyboard,
            slider_bounds = {},
            stepper_bounds = {},
            dragging_slider = nil,
            dragging_stepper = nil,
            expanded_id = opts.expanded_id,
            expanded_scroll = opts.expanded_scroll or 0,
            t0 = (opts.no_anim and prev_t0) or mp.get_time(),
            keep_x = opts.keep_x ~= nil and opts.keep_x or (not opts.reset_x and had_menu and origin and origin.x or nil),
            from = (had_menu and origin and not opts.no_anim) and { x = origin.x, y = origin.y, w = origin.w, h = origin.h } or nil,
            dir = opts.back and 1 or -1,
            custom_payload = opts.custom_payload,
        }
        if m.solo then
            m.row_h = 53
            m.hover = 1
        end
        ms.active = m
        observe_sliders(m)

        local rows = math.min(#items, (kind == "context" or opts.workspace) and #items or math.max(3, ctx.user_opts.menu_max_items))
        m.scroll = opts.scroll or math.max(0, math.min(#items - rows, (active or 1) - math.ceil(rows / 2)))
        if ctx.osc_param.playresx > 0 then
            pcall(renderer.menu_geometry, ctx, m)
        end
        for _, name in ipairs({ "input", "input_wheel", "input_mid" }) do
            mp.enable_key_bindings(name, state.cursor_hide_flag)
        end
        state.input_enabled = true
        if ctx.events and ctx.events.refresh_input_area then
            ctx.events.refresh_input_area()
        end
        state.showtime = mp.get_time()
        req_tick()
    end

    function manager.open_menu(kind, anchor_name, opts)
        opts = opts or {}
        if state.deck_focus_visible then opts.keyboard = true end
        if ctx.events then ctx.events.cancel_control_drag() end
        if kind == "theme_select" or kind == "theme_tune" then kind = "settings" end
        if state.volume_expanded then
            state.volume_expanded, state.volume_pinned = false, false
            req_init()
        end
        local menu = ms.active
        if menu and not opts.back and not opts.from_back
            and (menu.kind == kind or (anchor_name and menu.anchor == anchor_name)) then
            manager.close_menu()
            return
        end

        manager.cancel_slider()
        local title, items, header, resolved_arg
        if kind == "custom" and opts.custom_payload then
            title = opts.custom_payload.title
            items = {}
            for _, def in ipairs(opts.custom_payload.items or {}) do
                items[#items + 1] = ctx.menu_reg.build_item(ctx, def)
            end
        else
            title, items, header, resolved_arg = providers.build(ctx, kind, opts.arg)
        end

        if not items or #items == 0 then
            local loc = ctx.locale
            mp.osd_message(kind == "sub" and loc.no_subs or kind == "audio" and loc.no_audio or loc.na)
            return
        end

        activate_menu_object(kind, title, items, header, resolved_arg, anchor_name, opts)
    end

    function manager.open_custom_menu(spec)
        if type(spec) ~= "table" or type(spec.items) ~= "table" or #spec.items == 0 then
            return false
        end
        if state.volume_expanded then
            state.volume_expanded, state.volume_pinned = false, false
            req_init()
        end
        state.osc_visible = true
        state.showtime = mp.get_time()

        manager.cancel_slider()
        local built = {}
        for _, def in ipairs(spec.items) do
            built[#built + 1] = ctx.menu_reg.build_item(ctx, def)
        end
        activate_menu_object(
            spec.kind or "custom",
            spec.title,
            built,
            nil,
            nil,
            spec.anchor,
            {
                workspace = spec.workspace,
                back = spec.back,
                panel_width = spec.panel_width,
                custom_payload = spec,
            }
        )
        return true
    end

    function manager.refresh_menu_in_place()
        local m = ms.active
        if not m then return end
        local saved_hover = m.hover
        manager.open_menu(m.kind, m.anchor, {
            from_back = true,
            arg = m.arg,
            back = m.back,
            scroll = m.scroll or 0,
            stack = m.stack or {},
            at = m.at,
            row_y = m.row_y,
            workspace = m.workspace,
            panel_width = m.panel_width,
            pinned = m.pinned,
            hover_open = m.hover_open,
            no_anim = true,
            custom_payload = m.custom_payload,
        })
        if ms.active and m.kind == "more" then
            ms.active.keep_x = nil
            local selected = m.items[saved_hover]
            if selected then
                saved_hover = math.min(saved_hover, #ms.active.items)
                for i, item in ipairs(ms.active.items) do
                    if item.raw == selected.raw then saved_hover = i; break end
                end
            end
        end
        if ms.active and saved_hover and saved_hover <= #ms.active.items then
            ms.active.hover, ms.active.keyboard = saved_hover, m.keyboard
        end
    end

    function manager.menu_activate(index, click_x)
        local menu = ms.active
        if not menu then return end
        if index == 0 and menu.expanded_id then
            menu.expanded_id, menu.expanded_hover, menu.expanded_pressed, menu.expanded_scroll = nil, nil, nil, 0
            menu.geo = nil
            req_tick()
            return
        end
        if index == 0 and menu.back then
            if #menu.stack == 0 then manager.close_menu(); return end
            local stack = {}
            for i = 1, #menu.stack - 1 do stack[i] = menu.stack[i] end
            local prev = menu.stack[#menu.stack]
            manager.open_menu(prev.kind, menu.anchor, {
                from_back = true,
                reset_x = true,
                arg = prev.arg,
                scroll = prev.scroll,
                stack = stack,
                at = menu.at,
                row_y = prev.row_y,
                workspace = menu.workspace,
                panel_width = prev.panel_width,
                pinned = menu.pinned,
                hover_open = menu.hover_open,
                keyboard = menu.keyboard,
                focus = prev.focus,
            })
            return
        end
        local item = index == 0 and menu.header or menu.items[index]
        if not item then return end
        if index == 0 and menu.header and menu.header.reset then
            if menu.header.enabled and menu.header.action then
                menu.header.action()
                if ms.active == menu then manager.refresh_menu_in_place() end
            end
            return
        end
        if item.return_to_parent then return manager.menu_activate(0) end
        if item.slider and not item.theme_id then return end
        if item.stepper then return end
        if item.selector then
            local sid = item.selector.id
            if menu.expanded_id == sid then
                menu.expanded_id = nil
            else
                menu.expanded_id = sid
            end
            menu.expanded_scroll, menu.expanded_hover, menu.expanded_pressed = 0, nil, nil
            menu.geo = nil
            req_tick()
            return
        end
        if item.submenu then
            local stack = {}
            for i, v in ipairs(menu.stack) do stack[i] = v end
            stack[#stack + 1] = {
                kind = menu.kind,
                arg = menu.arg,
                scroll = menu.scroll,
                row_y = menu.row_y,
                panel_width = menu.panel_width,
                focus = index,
            }
            local g = menu.geo
            local cell = g and g.cells[index - menu.scroll]
            local row_y = menu.at and g and (index == 0 and g.y + CFG.pad or cell and cell.y) or nil
            local wide = menu.panel_width or (menu.anchor == "file_menu" and (item.submenu == "browse" or item.submenu == "recent" or item.submenu == "drives"))
            manager.open_menu(item.submenu, menu.anchor, {
                back = true,
                arg = item.arg,
                stack = stack,
                at = menu.at,
                row_y = row_y,
                workspace = menu.workspace,
                panel_width = wide,
                pinned = menu.pinned,
                hover_open = menu.hover_open,
                keyboard = menu.keyboard,
            })
            return
        end
        if item.segmented then
            local seg = item.segmented
            local opts = seg.options
            if opts and #opts >= 2 then
                local n = #opts
                local cur = math.max(1, math.min(n, tonumber(seg.active_index) or 1))
                local nxt = cur
                local g = menu.geo
                local cell = g and g.cells and g.cells[index - menu.scroll]
                if click_x == -1 then
                    nxt = math.max(1, cur - 1)
                elseif click_x == -2 then
                    nxt = math.min(n, cur + 1)
                elseif click_x and cell and cell.w > 0 then
                    local frac = math.max(0, math.min(0.9999, (click_x - cell.x) / cell.w))
                    nxt = math.floor(frac * n) + 1
                else
                    nxt = (cur % n) + 1
                end
                seg.active_index = nxt
                if cur ~= nxt then
                    ms.switch_anim["theme_seg"] = {
                        from = cur - 1,
                        to = nxt - 1,
                        t0 = mp.get_time(),
                    }
                end
                if item.action then item.action(opts[nxt].id, nxt) end
                if ms.active == menu then manager.refresh_menu_in_place() end
                return
            end
            local side
            local g = menu.geo
            local cell = g and g.cells and g.cells[index - menu.scroll]
            if click_x and cell then
                local mid = cell.x + cell.w / 2
                side = click_x < mid and "left" or "right"
            else
                side = seg.active_side == "left" and "right" or "left"
            end
            local prev_side = seg.active_side
            seg.active_side = side
            if prev_side ~= side then
                ms.switch_anim["theme_seg"] = {
                    from = prev_side == "right" and 1 or 0,
                    to = side == "right" and 1 or 0,
                    t0 = mp.get_time(),
                }
            end
            if item.action then item.action(side) end
            if ms.active == menu then manager.refresh_menu_in_place() end
            return
        end
        if item.toggle or item.keep_open then
            local cur_kind = menu.kind
            if item.toggle then
                local prev_on = item.active == true
                local next_on = not prev_on
                if item.switch_key then
                    ms.switch_anim[item.switch_key] = { from = prev_on and 1 or 0, to = next_on and 1 or 0, t0 = mp.get_time() }
                end
                item.active = next_on
                if item.action then item.action() end
            elseif item.action then
                item.action()
            end
            if item.async_refresh then
                req_tick()
                mp.add_timeout(0.08, function()
                    if ms.active and ms.active.kind == cur_kind then
                        manager.refresh_menu_in_place()
                    end
                end)
            elseif ms.active == menu then
                manager.refresh_menu_in_place()
            end
            return
        end
        if menu.pinned then
            if #menu.stack > 0 then
                manager.open_menu("files", nil, { from_back = true, workspace = true, pinned = true })
            end
        else
            manager.close_menu()
        end
        if item.action then item.action() end
    end

    function manager.menu_move(step)
        local menu = ms.active
        if not menu or menu.dragging_slider then return end
        if menu.expanded_id and menu.geo and menu.geo.in_frame then
            local ex = menu.geo.in_frame
            local total = ex.total or 0
            if total == 0 then return end
            local cur = menu.expanded_hover or (step > 0 and 0 or total + 1)
            local nxt = math.max(1, math.min(total, cur + step))
            menu.expanded_hover = nxt
            local sc = menu.expanded_scroll or 0
            if nxt - 1 < sc then menu.expanded_scroll = nxt - 1
            elseif nxt > sc + ex.vis then menu.expanded_scroll = nxt - ex.vis end
            menu.keyboard = true
            req_tick()
            return
        end
        local has_hdr_focus = menu.back or (menu.header and (not menu.header.reset or menu.header.enabled))
        local first = has_hdr_focus and 0 or 1
        local i = (menu.hover or (step > 0 and first - 1 or #menu.items + 1)) + step
        menu.hover = math.max(first, math.min(#menu.items, i))
        menu.keyboard, menu.rail_focus = true, nil
        menu.hover_del = nil
        req_tick()
    end

    function manager.menu_row_at(mx, my)
        local menu = ms.active
        local g = menu and menu.geo
        if not g or not mx or mx < g.x or mx > g.x + g.w then return nil end
        if my >= g.y and my < g.top then
            if g.in_frame or menu.back then return 0 end
            if menu.header and menu.header.reset then
                local r = menu.header_reset_rect
                if menu.header.enabled and r and mx >= r.x1 and mx <= r.x2 and my >= r.y1 and my <= r.y2 then
                    return 0
                end
                return nil
            end
            if menu.header then return 0 end
            return nil
        end
        if g.in_frame then return nil end
        for r, cell in ipairs(g.cells) do
            if mx >= cell.x and mx < cell.x + cell.w and my >= cell.y and my < cell.y + menu.row_h then
                return menu.scroll + r
            end
        end
        return nil
    end

    local function expanded_option_at(menu, mx, my)
        local g = menu and menu.geo
        local ex = g and g.in_frame
        if not ex or not mx or not my then return nil end
        if mx >= ex.x and mx <= ex.x + ex.w and my >= ex.y and my <= ex.y + ex.h then
            local rel_y = my - ex.y
            local slot = math.floor(rel_y / ex.opt_h) + 1
            if slot >= 1 and slot <= ex.vis then
                local idx = (menu.expanded_scroll or 0) + slot
                local opt = ex.item and ex.item.selector and ex.item.selector.options and ex.item.selector.options[idx]
                if opt then return ex.parent_row, idx, opt, ex end
            end
            return ex.parent_row, nil, nil, ex
        end
        return nil
    end

    local function on_stepper(menu, row, x, y)
        local b = row and menu.stepper_bounds and menu.stepper_bounds[row]
        return b and x and y and x >= b.x1 and x <= b.x2 and y >= b.y1 - 4 and y <= b.y2 + 4
    end

    activate_expanded_option = function(menu, parent_row, opt)
        if not opt then return end
        local cur_kind = menu.kind
        menu.expanded_id, menu.expanded_hover, menu.expanded_pressed, menu.expanded_scroll = nil, nil, nil, 0
        menu.geo = nil
        if opt.submenu then
            local stack = {}
            for i, v in ipairs(menu.stack) do stack[i] = v end
            stack[#stack + 1] = {
                kind = menu.kind,
                arg = menu.arg,
                scroll = menu.scroll,
                row_y = menu.row_y,
                panel_width = menu.panel_width,
                focus = parent_row,
            }
            manager.open_menu(opt.submenu, menu.anchor, {
                back = true,
                arg = opt.arg,
                stack = stack,
                at = menu.at,
                workspace = menu.workspace,
                pinned = menu.pinned,
                hover_open = menu.hover_open,
                keyboard = menu.keyboard,
            })
            return
        end
        if opt.action then opt.action() end
        if opt.async_refresh then
            req_tick()
            mp.add_timeout(0.08, function()
                if ms.active and ms.active.kind == cur_kind then
                    manager.refresh_menu_in_place()
                end
            end)
        elseif ms.active == menu then
            manager.refresh_menu_in_place()
        end
    end

    function manager.menu_delete_at(row, mx)
        local menu = ms.active
        local g = menu and menu.geo
        local item = row and row > 0 and menu.items[row]
        if not g or not item or not item.on_delete or not mx then return false end
        local right = g.x + CFG.pad + (g.w - 2 * CFG.pad - (g.scrolls and 6 or 0)) - 10
        return mx >= right - 24 and mx <= right + 4
    end

    function manager.menu_slider_apply(row, val, commit)
        local menu = ms.active
        local item = menu and menu.items[row]
        local sl = item and item.slider
        if not sl then return false end
        if math.abs(val - sl.value) > 0.000001 then
            sync_value(item, val)
            if sl.on_preview then sl.on_preview(val)
            elseif sl.on_change then sl.on_change(val, false) end
            recompute_header_reset(menu)
        end
        if commit then
            if sl.on_commit then sl.on_commit(val)
            elseif sl.on_change then sl.on_change(val, true) end
            recompute_header_reset(menu)
        end
        req_tick()
        return true
    end

    function manager.menu_slider_set_at(row, mx, commit)
        local menu = ms.active
        local item = menu and menu.items[row]
        local sl = item and item.slider
        if not sl or not mx then return false end
        local b = menu.slider_bounds and menu.slider_bounds[row]
        local g = menu.geo
        local x1 = (b and b.x1) or (g and (g.x + CFG.pad + 12)) or 0
        local x2 = (b and b.x2) or (g and (g.x + g.w - CFG.pad - 12)) or 100
        mx = mx - (menu.slider_grab_offset or 0)
        local ratio = math.max(0, math.min(1, (mx - x1) / math.max(1, x2 - x1)))
        return manager.menu_slider_apply(row, slider.at(sl, ratio), commit)
    end

    local function on_slider(menu, row, mx, my)
        local b = row and menu.slider_bounds[row]
        return b and mx and my and mx >= b.x1 - b.half_w and mx <= b.x2 + b.half_w and my >= b.y1 and my <= b.y2
    end

    function manager.menu_event(source, what, target)
        if source == "mbtn_left" and what == "up" and discard_release then
            discard_release = false
            return true
        end
        if source == "mbtn_left" and what == "down" then discard_release = false end
        local menu = ms.active
        if not menu then return false end
        if what == "up" and state.active_element and source == state.active_event_source and not menu.dragging_slider then
            return false
        end
        local mx, my = M.get_virt_mouse_pos(ctx)
        local g = menu.geo
        local x, y, inside
        if g and mx and my then
            local mo = renderer.menu_motion(ctx, menu, g)
            x, y = g.ox + (mx - g.ox) / mo.k, g.oy + (my - g.oy) / mo.k
            inside = x >= mo.x and x <= mo.x + mo.w and y >= mo.y and y <= mo.y + mo.h
            x = x - mo.slide
        end
        if source == "mouse_move" then
            if menu.dragging_slider then
                manager.menu_slider_set_at(menu.dragging_slider, mx, false)
                return true
            end
            if menu.dragging_stepper then
                local ds = menu.dragging_stepper
                local item = menu.items[ds.row]
                local stp = item and item.stepper
                if stp and x then
                    local dx = x - ds.start_x
                    if math.abs(dx) >= 5 then ds.moved = true end
                    if ds.moved then
                        local steps = math.floor(dx / 14 + (dx >= 0 and 0.5 or -0.5))
                        apply_stepper(menu, ds.row, ds.start_val + steps * (stp.step or 1))
                    end
                end
                return true
            end
            local ep_row, opt_idx = inside and expanded_option_at(menu, x, y) or nil
            if ep_row then
                menu.expanded_hover = opt_idx
                menu.hover, menu.hover_del, menu.keyboard = nil, nil, false
                return false
            end
            menu.expanded_hover = nil
            local row = inside and manager.menu_row_at(x, y) or nil
            if row or not menu.keyboard then
                menu.hover = row
                menu.hover_del = manager.menu_delete_at(row, x) and row or nil
            end
            if row then menu.keyboard = false end
            return false
        end
        local on_wc = M.mouse_in_area(ctx, { "window-controls", "window-controls-title", "window-controls-ontop" })
        if not inside and not menu.dragging_slider and not menu.dragging_stepper and not menu.pressed and not menu.expanded_pressed and not menu.dismiss then
            if on_wc or (menu.pinned and #menu.stack == 0) or menu.hover_open then return false end
            if source == "mbtn_left" and what == "down" and target and target.enabled and state.osc_visible
                and not menu.pinned and not menu.workspace and M.mouse_in_area(ctx, "input") then
                -- The opener toggles on release. Other controls receive this very press, including drag start.
                if target.name ~= menu.anchor then manager.close_menu() end
                return false
            end
        end
        if source == "wheel_up" or source == "wheel_down" then
            if what == "press" and inside then
                local ep_row, _, _, ex = expanded_option_at(menu, x, y)
                if ep_row and ex then
                    if ex.max_scroll > 0 then
                        local delta = source == "wheel_up" and -1 or 1
                        menu.expanded_scroll = math.max(0, math.min(ex.max_scroll, (menu.expanded_scroll or 0) + delta))
                        local _, new_opt = expanded_option_at(menu, x, y)
                        menu.expanded_hover = new_opt
                    end
                    return true
                end
                local row = manager.menu_row_at(x, y)
                local item = row and menu.items[row]
                if item and item.stepper then
                    local dir = source == "wheel_up" and 1 or -1
                    menu.hover = row
                    adjust(dir)
                    return true
                end
                if item and item.slider and on_slider(menu, row, mx, my) then
                    local dir = source == "wheel_up" and 1 or -1
                    if menu.dragging_slider then return true end
                    menu.hover = row
                    adjust(dir)
                    return true
                end
                local step = source == "wheel_up" and -g.columns or g.columns
                menu.keyboard = false
                menu.scroll = math.max(0, math.min(g.max_scroll, menu.scroll + step))
                menu.hover = manager.menu_row_at(x, y)
                menu.hover_del = manager.menu_delete_at(menu.hover, x) and menu.hover or nil
            end
            return true
        end
        if what == "down" then
            if source == "mbtn_left" and inside then
                local ep_row, opt_idx = expanded_option_at(menu, x, y)
                if ep_row then
                    menu.expanded_hover = opt_idx
                    menu.expanded_pressed = opt_idx
                    menu.expanded_parent = ep_row
                    menu.pressed = nil
                    menu.dismiss = false
                    return true
                end
            end
            local row = inside and manager.menu_row_at(x, y) or nil
            menu.hover, menu.keyboard = row, false
            if source == "mbtn_left" and row and row > 0 and menu.items[row] and menu.items[row].stepper then
                local stp = menu.items[row].stepper
                menu.dragging_stepper = { row = row, start_x = x or 0, start_val = stp.value, moved = false, in_pill = on_stepper(menu, row, x, y) }
                menu.pressed = row
                menu.dismiss = false
                return true
            end
            if source == "mbtn_left" and on_slider(menu, row, mx, my) then
                local b = menu.slider_bounds[row]
                local sl = menu.items[row].slider
                local knob = b.x1 + (b.x2 - b.x1) * slider.fraction(sl, sl.value)
                menu.slider_origin = { value = sl.value, context = sl.on_start and sl.on_start() }
                local grab = math.abs(mx - knob) <= b.half_w and math.abs(my - b.cy) <= b.half_h
                menu.slider_grab_offset = grab and (mx - knob) or 0
                menu.slider_start_mx = mx
                menu.dragging_slider = row
                menu.pressed = row
                menu.dismiss = false
                manager.menu_slider_set_at(row, mx, false)
                return true
            end
            menu.pressed = row
            menu.pressed_del = (menu.pressed and manager.menu_delete_at(menu.pressed, x)) and menu.pressed or nil
            menu.dismiss = not inside
            return true
        elseif what == "up" then
            if menu.dragging_stepper then
                local ds = menu.dragging_stepper
                menu.dragging_stepper = nil
                menu.pressed = nil
                if not ds.moved then
                    local row = ds.row
                    local item = menu.items[row]
                    local stp = item and item.stepper
                    local b = menu.stepper_bounds and menu.stepper_bounds[row]
                    local now = mp.get_time()
                    local is_dbl = (menu.last_click_row == row) and (now - (menu.last_click_t or 0) <= 0.32)
                    if is_dbl and stp and stp.default_val ~= nil then
                        apply_stepper(menu, row, stp.default_val)
                        menu.last_click_row, menu.last_click_t = nil, nil
                    else
                        menu.last_click_row, menu.last_click_t = row, now
                        if stp and b and ds.in_pill and x then
                            if x <= b.dec_x2 then
                                apply_stepper(menu, row, slider.next(stp, -1, 1))
                            elseif x >= b.inc_x1 then
                                apply_stepper(menu, row, slider.next(stp, 1, 1))
                            end
                        end
                    end
                end
                return true
            end
            if menu.dragging_slider then
                local dr = menu.dragging_slider
                local start_mx = menu.slider_start_mx
                menu.dragging_slider = nil
                menu.pressed = nil
                menu.pressed_del = nil
                menu.slider_start_mx = nil
                local item = menu.items[dr]
                local sl = item and item.slider
                local now = mp.get_time()
                local not_dragged = start_mx and mx and math.abs(mx - start_mx) < 4
                local is_dbl = not_dragged and (menu.last_click_row == dr) and (now - (menu.last_click_t or 0) <= 0.32)
                if is_dbl and sl and sl.inline and sl.default_val ~= nil then
                    manager.menu_slider_apply(dr, sl.default_val, true)
                    menu.last_click_row, menu.last_click_t = nil, nil
                else
                    if not_dragged then menu.last_click_row, menu.last_click_t = dr, now end
                    manager.menu_slider_set_at(dr, mx, true)
                end
                menu.slider_grab_offset, menu.slider_origin = nil, nil
                return true
            end
            if menu.expanded_pressed then
                local ep = menu.expanded_pressed
                local parent_row = menu.expanded_parent
                menu.expanded_pressed, menu.expanded_parent = nil, nil
                local _, opt_idx, opt = inside and expanded_option_at(menu, x, y) or nil
                if opt_idx == ep and opt then
                    activate_expanded_option(menu, parent_row, opt)
                end
                return true
            end
            if menu.dismiss or (not inside and not menu.pressed) then
                if menu.pinned then
                    if menu.back then manager.menu_activate(0) end
                else
                    manager.close_menu()
                end
            elseif source == "mbtn_left" or (source == "mbtn_right" and menu.at) then
                local row = inside and manager.menu_row_at(x, y) or nil
                if row and row == menu.pressed then
                    local over_delete = manager.menu_delete_at(row, x)
                    if menu.pressed_del == row then
                        if over_delete then menu.items[row].on_delete() end
                    elseif not over_delete then
                        -- Support double-click on inline slider label area to reset single slider
                        local item = row > 0 and menu.items[row]
                        if item and item.slider and item.slider.inline and item.slider.default_val ~= nil then
                            local now = mp.get_time()
                            if menu.last_click_row == row and (now - (menu.last_click_t or 0) <= 0.32) then
                                manager.menu_slider_apply(row, item.slider.default_val, true)
                                menu.last_click_row, menu.last_click_t = nil, nil
                            else
                                menu.last_click_row, menu.last_click_t = row, now
                            end
                        else
                            manager.menu_activate(row, x)
                        end
                    end
                end
            end
            if ms.active then
                ms.active.pressed = nil
                ms.active.pressed_del = nil
            end
            return true
        end
        return true
    end

    function manager.cover_ready(path, file)
        ms.cover_files[path] = file ~= "" and file or false
        if ms.active then req_tick() end
    end

    state.refresh_menu = manager.refresh_menu_in_place
end

return manager
