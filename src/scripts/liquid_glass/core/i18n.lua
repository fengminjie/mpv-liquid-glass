-- Localization loader, bilingual extra strings, and live language switcher.
local i18n = {}

local locale_file_loaded = false

local function get_locale_from_json(ctx, path)
    local expand_path = ctx.mp.command_native({"expand-path", path})
    if not expand_path then return nil end
    local file_info = ctx.utils.file_info(expand_path)
    if not file_info or not file_info.is_file then
        return nil
    end

    local json_file = io.open(expand_path, "r")
    if not json_file then return nil end
    local json = json_file:read("*all")
    json_file:close()

    local json_table, parse_error = ctx.utils.parse_json(json)
    if not json_table then
        ctx.msg.error("JSON parse error: " .. tostring(parse_error))
    end
    return json_table
end

function i18n.load_locale_file(ctx)
    if ctx.user_opts.language == "default" or locale_file_loaded then return end
    locale_file_loaded = true

    local language = ctx.locales_data.language
    local external = get_locale_from_json(ctx, "~~/script-opts/liquid_glass-locale.json")
    if not external and ctx.script_dir then
        local sep = ctx.platform.path_sep()
        local fallback = ctx.script_dir .. sep .. ".." .. sep .. ".." .. sep .. "script-opts" .. sep .. "liquid_glass-locale.json"
        external = get_locale_from_json(ctx, fallback)
    end

    if external then
        for lang, strings in pairs(external) do
            if lang == "default" then
                ctx.msg.warn("Locale JSON: 'default' is a reserved language key and cannot be overridden. Skipping.")
            elseif type(strings) == "table" then
                language[lang] = strings
                for key, value in pairs(language["default"]) do
                    if strings[key] == nil then
                        strings[key] = value
                    end
                end
            else
                ctx.msg.warn("Locale data for language '" .. tostring(lang) .. "' is not in the correct format.")
            end
        end
    end
end

function i18n.set_osc_locale(ctx)
    local language = ctx.locales_data.language
    local lang_code = ctx.user_opts.language
    local base = language[lang_code] or language["default"]
    local is_zh = (lang_code == "zh")
    local extra = ctx.locales_data.extra_strings(is_zh)

    local loc = {}
    for k, v in pairs(base) do loc[k] = v end
    for k, v in pairs(extra) do loc[k] = v end
    ctx.locale = loc

    ctx.mp.set_property("user-data/liquid-glass/language", lang_code)
end

function i18n.toggle_language(ctx)
    ctx.user_opts.language = (ctx.user_opts.language == "zh") and "en" or "zh"
    i18n.load_locale_file(ctx)
    ctx.options_mod.validate(ctx)
    i18n.set_osc_locale(ctx)
    if ctx.prefs then ctx.prefs.save(ctx) end
    if ctx.menu_mgr and ctx.menu_mgr.refresh_menu_in_place then
        ctx.menu_mgr.refresh_menu_in_place()
    end
    if ctx.events then
        ctx.events.request_init()
        ctx.events.request_tick()
    end
end

return i18n
