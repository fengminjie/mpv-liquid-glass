-- Smart Spacebar companion plugin for mpv-liquid-glass.
-- On the idle home stage, Space opens the primary file browser; during playback, it toggles pause.

local mp = require("mp")

mp.add_forced_key_binding("SPACE", "space-smart", function()
    if mp.get_property_bool("idle-active", false) then
        mp.commandv("script-message-to", "liquid_glass", "home-primary")
    else
        mp.commandv("cycle", "pause")
    end
end)
