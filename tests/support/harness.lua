-- Shared test harness for mpv-liquid-glass UI scenarios with automatic phase timing.
local mp = require("mp")
local utils = require("mp.utils")

local harness = {}

function harness.create_timer()
    local started = mp.get_time()
    return {
        started = started,
        wait_sec = 0,
        screenshot_sec = 0,
        add_wait = function(self, dt)
            self.wait_sec = self.wait_sec + (dt or 0)
        end,
        capture = function(self, name)
            local t0 = mp.get_time()
            mp.commandv("screenshot-to-file", mp.get_opt("test_art_dir") .. "/" .. name .. ".png", "window")
            self.screenshot_sec = self.screenshot_sec + math.max(0, mp.get_time() - t0)
        end,
        export = function(self)
            return {
                scenario_sec = math.floor((mp.get_time() - self.started) * 1000 + 0.5) / 1000,
                wait_sec = math.floor(self.wait_sec * 1000 + 0.5) / 1000,
                screenshot_sec = math.floor(self.screenshot_sec * 1000 + 0.5) / 1000,
            }
        end,
    }
end

function harness.attach_timer(mp_mod)
    local timer = harness.create_timer()
    local raw_add_timeout = mp_mod.add_timeout
    mp_mod.add_timeout = function(seconds, cb)
        local t0 = mp_mod.get_time()
        return raw_add_timeout(seconds, function(...)
            timer:add_wait(mp_mod.get_time() - t0)
            return cb(...)
        end)
    end
    return timer
end

function harness.new(opts)
    opts = opts or {}
    local report = opts.report or { assertions = {}, failures = {}, views = {} }
    local timer = harness.create_timer()
    local h = { report = report, timer = timer }
    local task

    function h.finish(err)
        if err then table.insert(report.failures, tostring(err)) end
        report.status = #report.failures == 0 and "ok" or "fail"
        report.timings = timer:export()
        local out = assert(io.open(mp.get_opt("test_out"), "w"))
        out:write(utils.format_json(report))
        out:close()
        mp.commandv("quit")
    end

    local function resume()
        local ok, err = coroutine.resume(task)
        if not ok then h.finish(err) end
    end

    function h.wait(t)
        local dt = t or 0.06
        local t0 = mp.get_time()
        mp.add_timeout(dt, function()
            timer:add_wait(mp.get_time() - t0)
            resume()
        end)
        coroutine.yield()
    end

    function h.check(name, value, detail)
        table.insert(report.assertions, { name = name, ok = not not value, detail = detail })
        if not value then
            table.insert(report.failures, name .. (detail and (": " .. tostring(detail)) or ""))
        end
    end

    function h.view(name, predicate)
        local deadline = mp.get_time() + 5
        repeat
            mp.commandv("script-message-to", "liquid_glass", "test-snapshot")
            h.wait(0.03)
            local s = mp.get_property_native("user-data/liquid-glass/test")
            if s and predicate(s) then return s end
        until mp.get_time() > deadline
        error("Timed out waiting for " .. name, 2)
    end

    function h.message(...)
        mp.commandv("script-message-to", "liquid_glass", ...)
    end

    function h.key(name)
        mp.commandv("keypress", name)
        h.wait()
    end

    function h.mouse(s, r, x, y)
        local px = (r.x1 + (r.x2 - r.x1) * (x or 0.5)) * s.osd.w / s.osd.playresx
        local py = (r.y1 + (r.y2 - r.y1) * (y or 0.5)) * s.osd.h / s.osd.playresy
        mp.commandv("mouse", math.floor(px + 0.5), math.floor(py + 0.5))
        h.wait(0.05)
    end

    function h.button(down)
        mp.commandv(down and "keydown" or "keyup", "MBTN_LEFT")
        h.wait()
    end

    function h.click(s, r)
        h.mouse(s, r)
        h.button(true)
        h.button(false)
    end

    function h.capture(name)
        timer:capture(name)
    end

    function h.run(fn)
        task = coroutine.create(function()
            local ok, err = xpcall(fn, debug.traceback)
            if not ok then error(err, 0) end
        end)
        resume()
    end

    return h
end

return harness
