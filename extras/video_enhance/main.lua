-- ============================================================================
-- Video Enhancement & Frame Interpolation Controller
-- Companion plugin for mpv-liquid-glass.
-- Manages Anime4K / FSRCNNX / Sharpen GLSL presets without disturbing unrelated
-- shaders (such as liquid-glass.glsl), plus VFI interpolation and tone-mapping.
-- ============================================================================

local mp = require("mp")
local msg = require("mp.msg")
local utils = require("mp.utils")

local upscale_presets = {
    anime4k = {
        label = "Anime4K",
        osd = "Anime4K: Mode A (HQ)",
        shaders = {
            "Anime4K_Clamp_Highlights.glsl",
            "Anime4K_Restore_CNN_VL.glsl",
            "Anime4K_Upscale_CNN_x2_VL.glsl",
            "Anime4K_AutoDownscalePre_x2.glsl",
            "Anime4K_AutoDownscalePre_x4.glsl",
            "Anime4K_Upscale_CNN_x2_M.glsl",
        },
    },
    fsrcnnx = {
        label = "FSRCNNX",
        osd = "Upscale: FSRCNNX (Movie)",
        shaders = {
            "FSRCNNX_x2_16_0_4_1.glsl",
        },
    },
    sharpen = {
        label = "Sharpen",
        osd = "Upscale: Adaptive Sharpen",
        shaders = {
            "adaptive_sharpen_RT.glsl",
        },
    },
}

local interp_modes = {
    { id = "close",  name = "Close",  interp = "no",  tscale = "oversample", blur = 0.0,   videoSync = "audio" },
    { id = "movie",  name = "Movie",  interp = "yes", tscale = "oversample", blur = 0.0,   videoSync = "display-resample" },
    { id = "anime",  name = "Anime",  interp = "yes", tscale = "sphinx",     blur = 0.65,  videoSync = "display-resample" },
    { id = "smooth", name = "Smooth", interp = "yes", tscale = "bicubic",    blur = -0.40, videoSync = "display-resample" },
}

local current_interp = 1
mp.set_property("user-data/video-enhance/upscale", "Off")
mp.set_property("user-data/video-enhance/interp", interp_modes[current_interp].name)

local function normalized(path)
    local expanded = mp.command_native({ "expand-path", path }) or path
    return expanded:gsub("\\", "/"):lower()
end

local function expand_list(names)
    local paths = {}
    for _, name in ipairs(names) do
        paths[#paths + 1] = mp.command_native({ "expand-path", "~~/shaders/" .. name })
    end
    return paths
end

local function all_owned_set()
    local owned = {}
    for _, preset in pairs(upscale_presets) do
        for _, path in ipairs(expand_list(preset.shaders)) do
            owned[normalized(path)] = true
        end
    end
    return owned
end

local function without_owned()
    local owned = all_owned_set()
    local remaining = {}
    for _, path in ipairs(mp.get_property_native("glsl-shaders") or {}) do
        if not owned[normalized(path)] then
            remaining[#remaining + 1] = path
        end
    end
    return remaining
end

local function apply_upscale(key, silent)
    key = type(key) == "string" and key:lower() or ""
    if key == "off" or key == "none" then
        mp.set_property_native("glsl-shaders", without_owned())
        mp.set_property("user-data/video-enhance/upscale", "Off")
        if silent ~= "silent" then mp.osd_message("Upscale: Off", 2) end
        return
    end
    local preset = upscale_presets[key]
    if not preset then
        msg.warn("Unknown upscale preset: " .. tostring(key))
        return
    end
    local paths = expand_list(preset.shaders)
    for _, path in ipairs(paths) do
        if not utils.file_info(path) then
            msg.warn("Missing shader: " .. path)
            mp.osd_message(preset.label .. " shader files are missing", 3)
            return
        end
    end
    local shaders = without_owned()
    for _, path in ipairs(paths) do shaders[#shaders + 1] = path end
    mp.set_property_native("glsl-shaders", shaders)
    mp.set_property("user-data/video-enhance/upscale", preset.label)
    if silent ~= "silent" then mp.osd_message(preset.osd, 2) end
end

local function apply_interp_index(index, silent)
    local mode = interp_modes[index]
    if not mode then
        msg.warn("Invalid interpolation mode index: " .. tostring(index))
        return
    end
    current_interp = index
    mp.set_property("interpolation", mode.interp)
    mp.set_property("tscale", mode.tscale)
    mp.set_property("tscale-blur", mode.blur)
    mp.set_property("video-sync", mode.videoSync)
    mp.set_property("user-data/video-enhance/interp", mode.name)
    if silent ~= "silent" then mp.osd_message("VFI: " .. mode.name, 2) end
end

local function apply_interp_name(name, silent)
    local key = type(name) == "string" and name:lower() or "close"
    if key == "off" then key = "close" end
    if key == "resample" then key = "smooth" end
    for i, mode in ipairs(interp_modes) do
        if mode.id == key then
            apply_interp_index(i, silent)
            return
        end
    end
    msg.warn("Unknown interpolation mode: " .. tostring(name))
end

mp.register_script_message("upscale", function(preset, silent)
    apply_upscale(preset, silent)
end)

mp.register_script_message("upscale-off", function(silent)
    apply_upscale("off", silent)
end)

mp.register_script_message("interp", function(mode, silent)
    apply_interp_name(mode, silent)
end)

mp.register_script_message("interp-cycle", function(silent)
    apply_interp_index(current_interp % #interp_modes + 1, silent)
end)

mp.register_script_message("tone-mapping", function()
    mp.commandv("cycle-values", "tone-mapping", "auto", "spline", "bt.2390", "hable", "bt.2446a", "st2094-40", "st2094-10")
end)

mp.register_script_message("reset", function(silent)
    apply_upscale("off", "silent")
    apply_interp_index(1, "silent")
    if silent ~= "silent" then
        mp.osd_message("Video enhancement off", 2)
    end
end)
