-- Persistent user preferences (language, theme, accessibility, bar behavior).
local prefs = {}

local function prefs_path(ctx)
    return ctx.mp.command_native({"expand-path", "~~/liquid-glass-prefs.json"})
end

function prefs.load(ctx)
    ctx.theme_transparency = {}
    local path = prefs_path(ctx)
    if not path then return end
    local f = io.open(path, "r")
    if not f then return end
    local raw = f:read("*all")
    f:close()

    local data = raw and ctx.utils.parse_json(raw)
    if type(data) ~= "table" then return end
    local user_opts = ctx.user_opts

    if data.language == "zh" or data.language == "en" or data.language == "default" then
        user_opts.language = data.language
    end
    if type(data.theme) == "string" and data.theme ~= "" then
        user_opts.theme = data.theme
    end
    -- Built-in 3-mode optical presets use fixed calibrated opacities; only restore custom theme transparency.
    local function is_builtin_theme(name)
        return name == "liquid-glass" or name == "sheer-glass" or name == "frosted-dark"
    end
    if type(data.theme_transparency) == "table" then
        for name, value in pairs(data.theme_transparency) do
            local resolved = ctx.theme.resolve_name(name)
            if not is_builtin_theme(resolved) then
                ctx.theme.set_transparency(ctx, resolved, value)
            end
        end
    end
    user_opts.theme = ctx.theme.resolve_name(user_opts.theme)
    if type(data.reduce_motion) == "boolean" then
        user_opts.reduce_motion = data.reduce_motion
    end
    if type(data.glass_reduce_transparency) == "boolean" then
        user_opts.glass_reduce_transparency = data.glass_reduce_transparency
    end
    if type(data.glass_increase_contrast) == "boolean" then
        user_opts.glass_increase_contrast = data.glass_increase_contrast
    end
    if type(data.persistent_progress) == "boolean" then
        user_opts.persistent_progress = data.persistent_progress
        ctx.state.persistent_progress_toggle = data.persistent_progress
    end
    if data.keeponpause == "no" or data.keeponpause == "bottombar" or data.keeponpause == "both" then
        user_opts.keeponpause = data.keeponpause
    end
end

function prefs.save(ctx)
    local path = prefs_path(ctx)
    if not path then return end
    local user_opts = ctx.user_opts
    local payload = {
        language = user_opts.language,
        theme = user_opts.theme,
        reduce_motion = user_opts.reduce_motion,
        glass_reduce_transparency = user_opts.glass_reduce_transparency,
        glass_increase_contrast = user_opts.glass_increase_contrast,
        persistent_progress = user_opts.persistent_progress,
        keeponpause = user_opts.keeponpause,
    }
    if next(ctx.theme_transparency) ~= nil then
        payload.theme_transparency = ctx.theme_transparency
    end
    local encoded = ctx.utils.format_json(payload)
    if not encoded then return end
    local f = io.open(path, "w")
    if not f then return end
    f:write(encoded)
    f:close()
end

return prefs
