-- Menu & Plugin Extension Registry (Reserved Extension Interface).
-- Allows external plugins or IPC messages to register custom menu pages or inject
-- items/toggles into built-in sections ("more", "enhance", "files", "tracks").
local registry = {}

local custom_providers = {}
local section_items = {}

function registry.register_provider(kind, builder_fn)
    if type(kind) ~= "string" or kind == "" or type(builder_fn) ~= "function" then
        return false
    end
    custom_providers[kind] = builder_fn
    return true
end

function registry.get_provider(kind)
    return custom_providers[kind]
end

function registry.register_item(section, def)
    if type(section) ~= "string" or section == "" or type(def) ~= "table" then
        return false
    end
    local id = def.id
    if type(id) ~= "string" or id == "" then
        return false
    end
    -- Remove any existing entry with the same id across sections so updates are idempotent
    registry.unregister_item(id)

    section_items[section] = section_items[section] or {}
    local copy = {}
    for k, v in pairs(def) do copy[k] = v end
    copy.id = id
    copy.section = section
    copy.order = tonumber(def.order) or 100
    table.insert(section_items[section], copy)
    table.sort(section_items[section], function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return tostring(a.id) < tostring(b.id)
    end)
    return true
end

function registry.unregister_item(id)
    if type(id) ~= "string" or id == "" then return false end
    local removed = false
    for _, list in pairs(section_items) do
        for i = #list, 1, -1 do
            if list[i].id == id then
                table.remove(list, i)
                removed = true
            end
        end
    end
    return removed
end

local function execute_command(ctx, cmd)
    if type(cmd) == "function" then
        cmd(ctx)
    elseif type(cmd) == "table" and #cmd > 0 then
        local args = {}
        for i, v in ipairs(cmd) do args[i] = tostring(v) end
        ctx.mp.commandv((table.unpack or unpack)(args))
    elseif type(cmd) == "string" and cmd ~= "" then
        ctx.mp.command(cmd)
    end
end

function registry.build_item(ctx, def)
    local is_zh = ctx.user_opts and ctx.user_opts.language == "zh"
    local label = (is_zh and def.label_zh) or (not is_zh and def.label_en) or def.label or def.label_zh or def.label_en or def.id
    local meta = def.meta
    if (not meta or meta == "") and type(def.meta_prop) == "string" and def.meta_prop ~= "" then
        meta = ctx.mp.get_property(def.meta_prop)
    end

    local toggle = def.toggle == true or (type(def.toggle_prop) == "string" and def.toggle_prop ~= "")
    local active = def.active
    if type(def.toggle_prop) == "string" and def.toggle_prop ~= "" then
        active = ctx.mp.get_property_bool(def.toggle_prop, false)
    end

    local action = def.action
    if not action and def.command ~= nil then
        local cmd = def.command
        action = function() execute_command(ctx, cmd) end
    end

    return {
        id = def.id,
        icon = def.icon,
        label = tostring(label),
        meta = meta and tostring(meta) or nil,
        active = active,
        toggle = toggle or nil,
        switch_key = def.switch_key or (toggle and ("ext_" .. tostring(def.id)) or nil),
        submenu = def.submenu,
        arg = def.arg,
        sep = def.sep,
        keep_open = def.keep_open,
        async_refresh = def.async_refresh,
        action = action,
    }
end

function registry.get_extension_items(ctx, section)
    local defs = section_items[section]
    if not defs or #defs == 0 then return {} end
    local out = {}
    for _, def in ipairs(defs) do
        out[#out + 1] = registry.build_item(ctx, def)
    end
    return out
end

return registry
