-- Idle screen Liquid Glass Logo overlay lifecycle.
local idle_logo = {}

local function resolve_logo_path(ctx)
    local primary = ctx.mp.command_native({"expand-path", "~~/assets/liquid_glass/idle_logo_256.bgra"})
    if primary and ctx.utils.file_info(primary) then return primary end
    local fallback = ctx.mp.command_native({"expand-path", "~~/assets/idle_logo_256.bgra"})
    if fallback and ctx.utils.file_info(fallback) then return fallback end
    return nil
end

function idle_logo.clear(ctx)
    local state = ctx.state
    if state.idle_logo_shown then
        ctx.mp.command_native_async({"overlay-remove", 49}, function() end)
        state.idle_logo_shown = nil
    end
end

function idle_logo.sync(ctx)
    local state = ctx.state
    local user_opts = ctx.user_opts
    local menu = ctx.menu_state.active
    local menu_closing = ctx.menu_state.closing
    local logo = state.home_logo

    if user_opts.idlescreen and logo and not menu and not menu_closing and not state.online_form then
        local path = resolve_logo_path(ctx)
        local d = state.osd_dimensions
        if path and d.w > 0 and d.h > 0 then
            local size = math.max(32, math.floor(logo.size * d.h / ctx.osc_param.playresy + 0.5))
            local x = math.floor(logo.x * d.w / ctx.osc_param.playresx - size / 2 + 0.5)
            local y = math.floor(logo.y * d.h / ctx.osc_param.playresy - size / 2 + 0.5)
            local cur = state.idle_logo_shown
            if not cur or cur.x ~= x or cur.y ~= y or cur.w ~= size then
                ctx.mp.command_native_async({
                    "overlay-add", 49, x, y, path, 0, "bgra", 256, 256, 1024, size, size,
                }, function() end)
                state.idle_logo_shown = { x = x, y = y, w = size }
            end
            return
        end
    end
    idle_logo.clear(ctx)
end

return idle_logo
