-- Audio processing for the player's Sound Mode menu.
local mp = require("mp")
local utils = require("mp.utils")

local prefs_path = mp.command_native({"expand-path", "~~/sound-mode.json"})
local legacy_path = mp.command_native({"expand-path", "~~/equalizer-config.json"})
local property = "user-data/equalizer/sound-modes"
local frequencies = {31.5, 63, 125, 250, 500, 1000, 2000, 4000, 8000, 16000}
local modes = {
    {id = "Flat", zh = "原声", en = "Original", gains = {0, 0, 0, 0, 0, 0, 0, 0, 0, 0}},
    {id = "Vocal", zh = "人声", en = "Voice", gains = {-2, -1, 0, 3, 5, 5, 3, 1, 0, -1}},
    {id = "Cinema", zh = "影院", en = "Cinema", gains = {4, 3, 1, 0, -1, 1, 2, 3, 3, 2}},
    {id = "BassBoost", zh = "重低音", en = "Bass Boost", gains = {8, 6, 4, 2, 0, 0, 0, 0, 0, 0}},
}

local by_id, choices = {}, {}
for i, mode in ipairs(modes) do
    local bands = {}
    for j, gain in ipairs(mode.gains) do
        if gain ~= 0 then
            bands[#bands + 1] = string.format("equalizer=f=%.1f:width_type=q:w=1.41:g=%.1f", frequencies[j], gain)
        end
    end
    if #bands > 0 then mode.graph = table.concat(bands, ",") end
    by_id[mode.id] = mode
    choices[i] = {id = mode.id, zh = mode.zh, en = mode.en}
end

local function read_json(path)
    local file = io.open(path, "r")
    if not file then return end
    local content = file:read("*a")
    file:close()
    local data = content and utils.parse_json(content)
    if type(data) == "table" then return data end
end

local function load_mode()
    local saved = read_json(prefs_path)
    if saved and by_id[saved.mode] then return saved.mode end
    local old = read_json(legacy_path)
    if old and old.enabled ~= false then
        -- The old editor applied the band values, including for hand-edited files.
        if type(old.gains) == "table" then
            for _, mode in ipairs(modes) do
                local matches = #old.gains == #frequencies
                for i, gain in ipairs(mode.gains) do
                    local v = tonumber(old.gains[i])
                    if not v or math.abs(v - gain) > 0.05 then matches = false; break end
                end
                if matches then return mode.id end
            end
        elseif by_id[old.preset] then
            return old.preset
        end
    end
    return "Flat"
end

local function save_mode(id)
    local file, err = io.open(prefs_path, "w")
    if file then
        local written, write_err = file:write(utils.format_json({mode = id}))
        local closed, close_err = file:close()
        if written and closed then return end
        err = write_err or close_err
    end
    mp.msg.error("Saving sound mode: " .. tostring(err))
    local zh = mp.get_property_native("user-data/liquid-glass/language") == "zh"
    mp.osd_message(zh and "音效已应用，偏好保存失败" or "Sound mode applied. Could not save preference.")
end

-- Label-addressed mpv commands replace in place and leave other filters alone.
local function set_filter(label, graph)
    local existing
    for _, filter in ipairs(mp.get_property_native("af", {})) do
        if filter.label == label then existing = filter; break end
    end
    if graph then
        if existing and existing.enabled ~= false and existing.name == "lavfi"
            and existing.params and existing.params.graph == graph then return true end
        return mp.commandv("af", "add", "@" .. label .. ":lavfi=[" .. graph .. "]")
    elseif existing then
        return mp.commandv("af", "remove", "@" .. label)
    end
    return true
end

local current = load_mode()
local function publish()
    mp.set_property_native(property, {selected = current, options = choices})
end

mp.register_script_message("set-sound-mode", function(id)
    local mode = by_id[id]
    if not mode or not set_filter("eq_gui", mode.graph) then return end
    current = id
    publish()
    save_mode(id)
end)

local channels = {
    auto = {zh = "自动", en = "Auto"},
    stereo = {zh = "立体声", en = "Stereo", graph = "pan=stereo|c0=c0|c1=c1"},
    left = {zh = "仅左声道", en = "Left Only", graph = "pan=stereo|c0=c0|c1=c0"},
    right = {zh = "仅右声道", en = "Right Only", graph = "pan=stereo|c0=c1|c1=c1"},
}
local channel = channels.auto
for name, info in pairs(channels) do
    mp.register_script_message("audio-channel-" .. name, function()
        if set_filter("eq_ch", info.graph) then
            channel = info
            local zh = mp.get_property_native("user-data/liquid-glass/language") == "zh"
            mp.osd_message(zh and "音频声道：" .. info.zh or "Audio Channel: " .. info.en, 1.5)
        end
    end)
end

mp.register_script_message("toggle-equalizer-gui", function()
    mp.commandv("script-message-to", "liquid_glass", "open-menu", "sound_modes")
end)
mp.register_script_message("close-equalizer-gui", function()
    mp.commandv("script-message-to", "liquid_glass", "close-menu", "sound_modes")
end)

mp.register_event("file-loaded", function()
    set_filter("eq_ch", channel.graph)
    set_filter("eq_gui", by_id[current].graph)
end)
mp.register_event("shutdown", function() mp.del_property(property) end)
publish()
