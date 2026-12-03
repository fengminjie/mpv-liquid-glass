-- Layout Registry and active layout dispatcher (Reserved Extension Interface).
local registry = {}

local registered = {}

function registry.register(name, builder_fn)
    if type(name) ~= "string" or name == "" or type(builder_fn) ~= "function" then
        return false
    end
    registered[name] = builder_fn
    return true
end

function registry.get(name)
    return registered[name]
end

function registry.list()
    local names = {}
    for k in pairs(registered) do names[#names + 1] = k end
    table.sort(names)
    return names
end

function registry.resolve(ctx)
    local state = ctx.state
    local user_opts = ctx.user_opts

    if state.online_form and registered["online"] then
        registered["online"](ctx)
    elseif state.home_visible and registered["home"] then
        registered["home"](ctx)
    elseif state.is_image and registered["glass-image"] then
        registered["glass-image"](ctx)
    elseif registered[user_opts.layout] then
        registered[user_opts.layout](ctx)
    elseif registered["default"] then
        registered["default"](ctx)
    end
end

return registry
