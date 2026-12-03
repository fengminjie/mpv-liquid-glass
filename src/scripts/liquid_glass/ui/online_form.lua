-- Online stream / URL form controller with blinking caret and temporary key bindings.
local online_form = {}

function online_form.init(ctx)
    local mp = ctx.mp
    local state = ctx.state
    local names = {}
    local blink_timer = nil

    local function reset_blink()
        state.online_blink_t0 = mp.get_time()
    end

    local function bind(key, fn, complex)
        local name = "liquid-glass-online-" .. (#names + 1)
        names[#names + 1] = name
        mp.add_forced_key_binding(key, name, fn, complex and { complex = true } or { repeatable = true })
    end

    local function edit(key, fn, complex)
        bind(key, function(event)
            if state.online_focus == "text" then fn(event) end
        end, complex)
    end

    local function replace_selection()
        if state.online_select_all then
            state.online_text = ""
            state.online_cursor = 0
            state.online_select_all = false
        end
    end

    local function insert(text)
        replace_selection()
        state.online_focus = "text"
        text = (text or ""):gsub("[\r\n]", "")
        local s = state.online_text or ""
        local c = state.online_cursor or #s
        state.online_text = s:sub(1, c) .. text .. s:sub(c + 1)
        state.online_cursor = c + #text
        state.online_error = nil
        reset_blink()
        if ctx.events then ctx.events.request_tick() end
    end

    local function previous(text, cursor)
        return (text:sub(1, cursor):find("[\1-\127\194-\244][\128-\191]*$")) or 1
    end

    state.close_online = function(submitted)
        if blink_timer then blink_timer:kill(); blink_timer = nil end
        for _, name in ipairs(names) do mp.remove_key_binding(name) end
        names = {}
        local page = state.online_return_page
        state.online_form = false
        state.online_return_page = nil
        state.showtime = mp.get_time()
        if ctx.events then ctx.events.request_init() end
        if page and not submitted and ctx.menu_mgr then
            if state.home_visible then
                ctx.menu_mgr.open_menu(page, nil, { workspace = true })
            else
                ctx.menu_mgr.open_menu(page, "file_menu")
            end
        end
    end

    state.submit_online = function()
        local url = (state.online_text or ""):match("^%s*(.-)%s*$")
        if not url:match("^%a[%w+.-]*://%S+$") then
            state.online_error = ctx.locale.online_invalid_url
            if ctx.events then ctx.events.request_tick() end
            return
        end
        state.close_online(true)
        state.last_target = url
        mp.commandv("loadfile", url, "replace")
        mp.set_property_bool("pause", false)
    end

    state.open_online = function(text, return_page)
        if state.online_form then state.close_online(true) end
        if ctx.menu_mgr then ctx.menu_mgr.close_menu() end
        state.volume_expanded, state.volume_pinned = false, false
        state.online_text = text or state.online_text or ""
        state.online_cursor = #state.online_text
        state.online_select_all = false
        state.online_error = nil
        state.online_return_page = return_page
        state.online_form = true
        state.online_focus = "text"
        reset_blink()

        if blink_timer then blink_timer:kill() end
        blink_timer = mp.add_periodic_timer(0.26, function()
            if state.online_form and state.online_focus == "text" and ctx.events then
                ctx.events.request_tick()
            end
        end)

        state.osc_visible = true
        state.animation = nil
        state.anitype = nil

        edit("ANY_UNICODE", function(event)
            if event.event == "down" or event.event == "repeat" or event.event == "press" then
                if event.key_text then insert(event.key_text) end
            end
        end, true)
        edit("Ctrl+v", function() insert(mp.get_property("clipboard/text", "")) end)
        edit("Ctrl+a", function()
            state.online_select_all = true
            if ctx.events then ctx.events.request_tick() end
        end)
        edit("BS", function()
            if state.online_select_all then
                replace_selection()
            else
                local s, c = state.online_text, state.online_cursor
                if c > 0 then
                    local p = previous(s, c)
                    state.online_text = s:sub(1, p - 1) .. s:sub(c + 1)
                    state.online_cursor = p - 1
                end
            end
            if ctx.events then ctx.events.request_tick() end
        end)
        edit("DEL", function()
            if state.online_select_all then
                replace_selection()
            else
                local s, c = state.online_text, state.online_cursor
                local next_char = s:sub(c + 1):match("^[\1-\127\194-\244][\128-\191]*")
                if next_char then
                    state.online_text = s:sub(1, c) .. s:sub(c + #next_char + 1)
                end
            end
            if ctx.events then ctx.events.request_tick() end
        end)
        edit("LEFT", function()
            state.online_cursor = math.max(0, previous(state.online_text, state.online_cursor) - 1)
            state.online_select_all = false
            reset_blink()
            if ctx.events then ctx.events.request_tick() end
        end)
        edit("RIGHT", function()
            local ch = state.online_text:sub(state.online_cursor + 1):match("^[\1-\127\194-\244][\128-\191]*")
            state.online_cursor = state.online_cursor + (ch and #ch or 0)
            state.online_select_all = false
            reset_blink()
            if ctx.events then ctx.events.request_tick() end
        end)
        edit("HOME", function()
            state.online_cursor = 0
            reset_blink()
            if ctx.events then ctx.events.request_tick() end
        end)
        edit("END", function()
            state.online_cursor = #state.online_text
            reset_blink()
            if ctx.events then ctx.events.request_tick() end
        end)

        local function activate()
            if state.online_focus == "back" then
                state.close_online()
            else
                state.submit_online()
            end
        end
        bind("SPACE", function() if state.online_focus == "text" then insert(" ") else activate() end end)
        bind("ENTER", activate)
        bind("KP_ENTER", activate)
        bind("ESC", function() state.close_online() end)
        bind("MBTN_LEFT_DBL", function() end)
        bind("TAB", function()
            state.online_focus = ({ text = "play", play = "back", back = "text" })[state.online_focus or "text"]
            if ctx.events then ctx.events.request_init() end
        end)
        bind("Shift+TAB", function()
            state.online_focus = ({ text = "back", back = "play", play = "text" })[state.online_focus or "text"]
            if ctx.events then ctx.events.request_init() end
        end)

        if ctx.events then ctx.events.request_init() end
    end
end

return online_form
