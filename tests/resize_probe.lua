-- Resize responsiveness probe for tools/benchmark_resize.py.
local mp = require("mp")
local utils = require("mp.utils")

local probe_out = mp.get_opt("probe_out")
local events = 0

mp.observe_property("osd-dimensions", "native", function(_, d)
    if d and d.w and d.w > 0 then
        events = events + 1
    end
end)

mp.register_event("shutdown", function()
    if probe_out and probe_out ~= "" then
        local f = io.open(probe_out, "w")
        if f then
            f:write(utils.format_json({ osd_resize_events = events }) or "{}")
            f:close()
        end
    end
end)
