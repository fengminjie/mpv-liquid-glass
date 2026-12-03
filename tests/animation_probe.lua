-- Animation tick cadence probe for tools/benchmark_animation.py.
local mp = require("mp")
local utils = require("mp.utils")

local probe_out = mp.get_opt("probe_out")

mp.add_timeout(0.8, function()
    mp.commandv("script-message-to", "liquid_glass", "osc-show")
    mp.add_timeout(0.6, function()
        mp.commandv("script-message-to", "liquid_glass", "test-snapshot")
        mp.add_timeout(0.06, function()
            local snap = mp.get_property_native("user-data/liquid-glass/test") or {}
            if probe_out and probe_out ~= "" then
                local f = io.open(probe_out, "w")
                if f then
                    f:write(utils.format_json({
                        tick_delay = snap.tick_delay,
                        osc_visible = snap.osc_visible,
                        display_fps = mp.get_property_number("display-fps", 0),
                    }) or "{}")
                    f:close()
                end
            end
            mp.commandv("quit")
        end)
    end)
end)
