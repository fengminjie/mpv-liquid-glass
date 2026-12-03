-- Exercise the playback rim on video pixels, mpv letterboxing and a flat encoded frame.
local mp = require("mp")
local utils = require("mp.utils")
local tests_dir = debug.getinfo(1, "S").source:match("^@?(.*[/\\])") or ""
local timer = dofile(tests_dir .. "support/harness.lua").attach_timer(mp)
local report = {assertions = {}, failures = {}, views = {}}
local task

local function check(name, ok)
    report.assertions[#report.assertions + 1] = {name = name, ok = ok}
    if not ok then report.failures[#report.failures + 1] = name end
end

local function finish()
    report.status = #report.failures == 0 and "ok" or "fail"
    report.timings = timer:export()
    local f = assert(io.open(mp.get_opt("test_out"), "w"))
    f:write(utils.format_json(report))
    f:close()
    mp.commandv("quit")
end

local function resume()
    local ok, err = coroutine.resume(task)
    if not ok then report.failures[#report.failures + 1] = tostring(err); finish() end
end

local function wait(t)
    mp.add_timeout(t, resume)
    coroutine.yield()
end

local function play_for(seconds)
    local start = mp.get_property_number("playback-time", 0)
    local deadline = mp.get_time() + seconds + 5
    mp.set_property_bool("pause", false)
    repeat wait(0.04) until mp.get_property_number("playback-time", 0) - start >= seconds or mp.get_time() >= deadline
    mp.set_property_bool("pause", true)
    wait(0.25)
    local elapsed = mp.get_property_number("playback-time", 0) - start
    assert(elapsed >= seconds - 0.05, "Fixture stopped advancing")
    return elapsed
end

local function message(...)
    mp.commandv("script-message-to", "liquid_glass", ...)
end

local function snapshot()
    message("test-snapshot")
    wait(0.075)
    return mp.get_property_native("user-data/liquid-glass/test")
end

local function deck()
    for _ = 1, 60 do
        local s = snapshot()
        if s and s.layout == "default" and s.elements.time_pos and not s.resize_active then return s end
    end
    error("Playback deck did not settle")
end

local function capture(name)
    timer:capture(name)
end

local function mouse(s, u)
    local p, d = s.panel_rect, s.osd
    mp.commandv("mouse", math.floor((p.x1 + u * (p.x2 - p.x1)) * d.w / d.playresx + 0.5),
        math.floor((p.y2 - 3) * d.h / d.playresy + 0.5))
    wait(0.12)
end

-- At each column take the brightest pixel in the bottom four logical units.
local function bottom_profile(s)
    local f = assert(mp.command_native({"screenshot-raw", "window", "bgr0"}))
    local p = s.panel_rect
    local sx, sy = f.w / s.osd.playresx, f.h / s.osd.playresy
    local line = {}
    for x = math.ceil(p.x1 * sx), math.floor(p.x2 * sx) - 1 do
        local peak = 0
        for y = math.floor((p.y2 - 4) * sy), math.ceil(p.y2 * sy) - 1 do
            local b, g, r = f.data:byte(y * f.stride + x * 4 + 1, y * f.stride + x * 4 + 3)
            peak = math.max(peak, (r + g + b) / 3)
        end
        line[#line + 1] = peak
    end
    return line
end

local function patch_delta(a, b, u)
    local mid, half = math.floor(#a * u), math.max(1, math.floor(#a * 0.025))
    local sum = 0
    for i = mid - half, mid + half do sum = sum + a[i] - b[i] end
    return sum / (half * 2 + 1)
end

local function mean_change(a, b)
    local sum = 0
    for i = 1, #a do sum = sum + math.abs(a[i] - b[i]) end
    return sum / #a
end

local function band(s, y1, y2)
    local f = assert(mp.command_native({"screenshot-raw", "window", "bgr0"}))
    local p = s.panel_rect
    local sx, sy = f.w / s.osd.playresx, f.h / s.osd.playresy
    local pixels = {}
    for y = math.ceil((p.y1 + y1) * sy), math.floor((p.y1 + y2) * sy) do
        for x = math.ceil((p.x1 + p.r) * sx), math.floor((p.x2 - p.r) * sx), 3 do
            local pos = y * f.stride + x * 4 + 1
            local b, g, r = f.data:byte(pos, pos + 2)
            pixels[#pixels + 1] = (r + g + b) / 3
        end
    end
    return pixels
end

local function has_deck_shader(s, d)
    local sig = s.glass.sig or ""
    local width = (s.panel_rect.x2 - s.panel_rect.x1) * d.w / s.osd.playresx / (d.w - d.ml - d.mr)
    for i = 0, 3 do
        local w = tonumber(sig:match("mzg_" .. i .. "w=([%d.%-]+)")) or 0
        if math.abs(w - width) < 0.001 then return true end
    end
    return false
end

local function positions(name, expect_shader)
    local s = deck()
    local d = mp.get_property_native("osd-dimensions")
    mouse(s, 0.22)
    local a = bottom_profile(s)
    local top = band(s, 0, 4)
    capture(name .. "-left")
    mouse(s, 0.78)
    local b = bottom_profile(s)
    capture(name .. "-right")
    local left, right = patch_delta(a, b, 0.22), patch_delta(b, a, 0.78)
    local upper = mean_change(top, band(s, 0, 4))
    local sampled = has_deck_shader(s, d)
    report.views[name] = {panel = s.panel_rect, osd = s.osd, mb = d.mb, mt = d.mt,
        shader = sampled, left_gain = left, right_gain = right, upper_difference = upper}
    check(name .. "_sampling", sampled == expect_shader)
    check(name .. "_independent_of_pointer", math.max(math.abs(left), math.abs(right), upper) < 1)
    return s
end

local function video_bottom(s, y)
    local aspect = s.osd.playresx / (2 * y - s.osd.playresy)
    mp.set_property_number("video-aspect-override", aspect)
    wait(0.35)
    return deck()
end

-- The two lights move just ABOVE the glass. Pixels under its upper lip stay
-- uniform for the entire sequence, so a colour swap here measures reflection.
local function moving_lights(s)
    local d = mp.get_property_native("osd-dimensions")
    local scale = d.h / s.osd.playresy
    local to_source = 432 / (d.h - d.mt - d.mb)
    local lip_y = (s.panel_rect.y1 * scale - d.mt) * to_source
    local height = 2 * math.floor(18 * scale * to_source / 2)
    local y = 2 * math.floor((lip_y - 2 * scale * to_source - height) / 2)
    local filter = string.format("color=c=0x182331:s=768x432:r=24[base];"
        .. "color=c=0xffae58:s=144x%d:r=24[w];color=c=0x52bbff:s=144x%d:r=24[b];"
        .. "[base][w]overlay=x='(W-w)*(0.5-0.34*cos(PI*t/2))':y=%d[a];"
        .. "[a][b]overlay=x='(W-w)*(0.5+0.34*cos(PI*t/2))':y=%d", height, height, y, y)
    mp.commandv("loadfile", "av://lavfi:" .. filter, "replace")
end

local function rim_chroma(s)
    local f = assert(mp.command_native({"screenshot-raw", "window", "bgr0"}))
    local p = s.panel_rect
    local sx, sy = f.w / s.osd.playresx, f.h / s.osd.playresy
    local function patch(u)
        local sum, count = 0, 0
        local mid = p.x1 + u * (p.x2 - p.x1)
        for y = math.ceil((p.y1 + 0.5) * sy), math.floor((p.y1 + 3) * sy) do
            for x = math.ceil((mid - 5) * sx), math.floor((mid + 5) * sx) do
                local n = y * f.stride + x * 4
                local b, _, r = f.data:byte(n + 1, n + 3)
                sum, count = sum + r - b, count + 1
            end
        end
        return sum / count
    end
    return {left = patch(0.22), right = patch(0.78)}
end

local function unobstructed_chroma(s)
    message("osc-visibility", "never", "no-osd")
    wait(0.55)
    local raw = rim_chroma(s)
    message("osc-visibility", "always", "no-osd")
    wait(0.55)
    return raw
end

-- Midtone vertical stripes expose frost even when the body and bare image have the same mean colour.
local function stripe_contrast(osd, span)
    local frame = assert(mp.command_native({"screenshot-raw", "window", "bgr0"}))
    local sx, sy = frame.w / osd.playresx, frame.h / osd.playresy
    local offset = math.floor(span.y * sy) * frame.stride
    local values = {}
    for x = math.ceil(span.x1 * sx), math.floor(span.x2 * sx) do
        local b, g, r = frame.data:byte(offset + x * 4 + 1, offset + x * 4 + 3)
        values[#values + 1] = (r + g + b) / 3
    end
    table.sort(values)
    local low, high = values[math.ceil(#values * 0.1)], values[math.ceil(#values * 0.9)]
    return (high - low) / math.max(high + low, 1)
end

local function body_detail()
    local function measure_grid(period, thick, use_ui_toggle)
        local src = string.format("av://lavfi:color=c=0x202020:s=1280x720:r=24,drawgrid=w=%d:h=ih:t=%d:c=0x606060", period, thick)
        mp.commandv("loadfile", src, "replace")
        wait(0.35)
        local s = deck()
        s = video_bottom(s, s.osd.playresy)
        local p = s.panel_rect
        local rail, play = s.elements.seekbar.hitbox, s.elements.play_pause.hitbox
        local dock_span = {x1 = p.x1 + 0.18 * (p.x2 - p.x1), x2 = p.x1 + 0.40 * (p.x2 - p.x1),
            y = (rail.y1 + rail.y2 + play.y1 + play.y2) / 4}
        local readings, menu_span = {}, nil
        local theme_order = {"liquid-glass", "sheer-glass", "frosted-dark"}
        local click_fracs = {0.17, 0.50, 0.83}
        for i, name in ipairs(theme_order) do
            if use_ui_toggle then
                message("open-menu", "more")
                wait(0.4)
                s = snapshot()
                local seg_it
                for _, it in ipairs(s.menu.items) do if it.segmented then seg_it = it; break end end
                assert(seg_it and seg_it.rect, "Missing segmented theme item in more menu")
                local r = seg_it.rect
                local px = (r.x1 + (r.x2 - r.x1) * click_fracs[i]) * s.osd.w / s.osd.playresx
                local py = ((r.y1 + r.y2) * 0.5) * s.osd.h / s.osd.playresy
                mp.commandv("mouse", math.floor(px + 0.5), math.floor(py + 0.5))
                wait(0.08)
                mp.commandv("keydown", "MBTN_LEFT")
                wait(0.08)
                mp.commandv("keyup", "MBTN_LEFT")
                wait(0.25)
                s = snapshot()
                assert(s.theme == name, "Expected theme " .. name .. ", got " .. tostring(s.theme))
                message("close-menu")
                mp.commandv("mouse", 3, 3)
                wait(0.4)
            else
                message("osc-visibility", "always", "no-osd")
                message("set-theme", name)
                wait(0.35)
                s = snapshot()
            end
            readings[name] = {dock = stripe_contrast(s.osd, dock_span)}
            if use_ui_toggle then capture(name .. "-body") end
            message("open-menu", "speed")
            wait(0.4)
            s = snapshot()
            local g = s.menu.geo
            -- Sample clear non-control space between the header label and readout, above the focus fill.
            menu_span = {x1 = g.x + 0.37 * g.w, x2 = g.x + 0.72 * g.w, y = g.top - 5}
            readings[name].menu = stripe_contrast(s.osd, menu_span)
            if use_ui_toggle then capture(name .. "-menu-body") end
            message("close-menu")
            wait(0.35)
        end
        if use_ui_toggle then
            -- Verify Dual-Layer invariant: non-control glass pixels stay identical with ACC on vs off
            message("osc-visibility", "always", "no-osd")
            message("set-theme", "liquid-glass")
            wait(0.35)
            s = snapshot()
            local acc_on_dock = stripe_contrast(s.osd, dock_span)
            message("acc-toggle", "off")
            wait(0.25)
            local acc_off_dock = stripe_contrast(s.osd, dock_span)
            message("acc-toggle", "on")
            wait(0.25)
            readings.acc_non_control_delta = math.abs(acc_on_dock - acc_off_dock)
        end
        message("osc-visibility", "never", "no-osd")
        wait(0.55)
        readings.bare = {dock = stripe_contrast(s.osd, dock_span), menu = stripe_contrast(s.osd, menu_span)}
        if use_ui_toggle then capture("bare-body") end
        return readings
    end

    -- Multi-frequency optical verification across all 3 material modes:
    -- 1) Liquid (liquid-glass): high-clarity original body (non-control areas crisp at w=16 & w=64, ACC on == off)
    -- 2) Sheer  (sheer-glass):  multi-scale true Gaussian soft-focus (Clear dock > Regular menu > Frosted)
    -- 3) Frosted (frosted-dark): heavy diffusion across both dock and menu
    local r16 = measure_grid(16, 6, true)
    local r24 = measure_grid(24, 10, false)
    local r64 = measure_grid(64, 28, false)
    report.body_contrast = { p16 = r16, p24 = r24, p64 = r64 }

    check("liquid_high_clarity_dock_and_menu",
        r16.bare.dock > 0.30 and r16["liquid-glass"].dock > 0.65 * r16.bare.dock
        and r16["liquid-glass"].menu > 0.65 * r16.bare.menu)
    check("liquid_acc_non_control_unchanged",
        (r16.acc_non_control_delta or 99) < 0.005)
    check("sheer_lowfreq_preserves_structure",
        r64.bare.dock > 0.30 and r64["sheer-glass"].dock > 0.70 * r64.bare.dock
        and r64["sheer-glass"].menu > 0.65 * r64.bare.menu)
    check("sheer_midfreq_tier_ordering",
        r24["sheer-glass"].dock > r24["sheer-glass"].menu + 0.08
        and r24["sheer-glass"].menu > r24["frosted-dark"].menu + 0.10)
    check("frosted_diffuses_highfreq_texture",
        r16["frosted-dark"].dock < 0.15 * r16.bare.dock
        and r16["frosted-dark"].menu < 0.15 * r16.bare.menu)
    check("sheer_highfreq_menu_suppresses_clutter_below_liquid",
        r16["liquid-glass"].menu > r16["sheer-glass"].menu + 0.15
        and r16["sheer-glass"].menu < 0.45 * r16.bare.menu)
end

task = coroutine.create(function()
    mp.set_property_bool("keepaspect-window", false)
    mp.set_property_bool("auto-window-resize", false)
    mp.set_property_bool("pause", true)
    mp.set_property_bool("sub-visibility", false)
    mp.set_property("force-media-title", "4K.mkv")
    mp.commandv("loadfile", mp.get_opt("test_sample"), "replace")
    message("osc-visibility", "always", "no-osd")
    message("set-theme", "liquid-glass")
    local s = deck()
    mp.commandv("seek", 25, "absolute-percent+exact")
    wait(0.25)
    video_bottom(s, s.osd.playresy)
    positions("video", true)
    message("open-menu", "speed")
    local menu
    for _ = 1, 45 do
        menu = snapshot().menu
        if menu and menu.kind == "speed" and menu.settled then break end
    end
    assert(menu and menu.kind == "speed" and menu.settled, "Speed menu did not settle")
    mouse(s, 0.22)
    local light_a = mp.get_property_native("glsl-shader-opts")
    mouse(s, 0.78)
    local light_b = mp.get_property_native("glsl-shader-opts")
    local menu_sampled = snapshot().glass.sig:find("mzg_%df=1")
    check("default_menu_light_independent_of_pointer", menu_sampled and light_a.mzg_lx ~= nil
        and light_a.mzg_lx == light_b.mzg_lx and light_a.mzg_ly == light_b.mzg_ly)
    message("close-menu")
    wait(0.3)
    local p = s.panel_rect
    s = video_bottom(s, p.y1 + (p.y2 - p.y1) * 0.2)
    local d = mp.get_property_native("osd-dimensions")
    local boundary = (d.h - d.mb) * s.osd.playresy / d.h
    check("deck_crosses_real_video_margin", p.y1 < boundary and boundary < p.y2)
    positions("letterbox", true)
    local opts = mp.get_property_native("options/script-opts")
    opts["liquid_glass-reduce_motion"] = "yes"
    mp.set_property_native("options/script-opts", opts)
    wait(0.2)
    positions("reduced-motion", true)
    opts["liquid_glass-reduce_motion"] = "no"
    mp.set_property_native("options/script-opts", opts)
    message("set-theme", "frosted-dark")
    wait(0.25)
    positions("frosted", false)
    message("set-theme", "liquid-glass")
    video_bottom(s, p.y1 - 8)
    positions("margin", false)
    video_bottom(s, s.osd.playresy)
    message("test-material-render", "ass", "visible")
    wait(0.25)
    positions("ass", false)
    message("test-material-render", "gpu", "visible")
    mp.commandv("loadfile", "av://lavfi:color=black:s=1280x720:r=24", "replace")
    wait(0.35)
    s = deck()
    video_bottom(s, s.osd.playresy)
    s = positions("encoded-black", true)
    mp.commandv("mouse", math.floor(s.osd.w / 2), 5)
    wait(0.6)
    local rest = bottom_profile(s)
    capture("parked")
    wait(0.35)
    local parked = mean_change(rest, bottom_profile(s))
    local elapsed = play_for(1.7)
    local playing = mean_change(rest, bottom_profile(s))
    capture("after-playback")
    report.playback = {paused_delta = parked, playback_delta = playing, seconds = elapsed}
    check("paused_light_settles", parked < 1)
    check("playing_flat_frame_has_no_clock_driven_light", report.playback.seconds > 1 and playing < 1)

    s = video_bottom(s, s.panel_rect.y1 + 0.2 * (s.panel_rect.y2 - s.panel_rect.y1))
    moving_lights(s)
    wait(0.35)
    s = deck()
    s = video_bottom(s, s.panel_rect.y1 + 0.2 * (s.panel_rect.y2 - s.panel_rect.y1))
    mouse(s, 0.50)
    local plain_a = unobstructed_chroma(s)
    local colour_a, margin_a = rim_chroma(s), bottom_profile(s)
    capture("warm-left")
    elapsed = play_for(2.0)
    local colour_b, margin_b = rim_chroma(s), bottom_profile(s)
    capture("warm-right")
    local plain_b = unobstructed_chroma(s)
    report.scene = {seconds = elapsed,
        red_minus_blue_before = colour_a, red_minus_blue_after = colour_b,
        bare_before = plain_a, bare_after = plain_b, margin_delta = mean_change(margin_a, margin_b)}
    check("fixed_pointer_left_lip_follows_warm_to_cool", colour_a.left - colour_b.left > 20)
    check("fixed_pointer_right_lip_follows_cool_to_warm", colour_b.right - colour_a.right > 20)
    check("bare_pixels_under_lip_stay_constant", math.max(math.abs(plain_a.left - plain_b.left),
        math.abs(plain_a.right - plain_b.right)) < 2)
    check("scene_change_does_not_paint_letterbox", report.scene.margin_delta < 1)

    -- Remove only Snell displacement on one paused, textured frame. The
    -- material, lighting, slit crossing the picture boundary and OSD stay put.
    mp.commandv("loadfile", "av://lavfi:color=c=0x203040:s=1280x720:r=24,drawgrid=w=43:h=11:t=2:c=white", "replace")
    wait(0.35)
    s = deck()
    s = video_bottom(s, s.panel_rect.y1 + 0.2 * (s.panel_rect.y2 - s.panel_rect.y1))
    wait(0.35)
    local lip, outside = band(s, 1, 6), band(s, -10, -6)
    mp.commandv("change-list", "glsl-shader-opts", "add", "mzg_refract=0")
    wait(0.25)
    local bent = mean_change(lip, band(s, 1, 6))
    local clean = mean_change(outside, band(s, -10, -6))
    report.optics = {lip_delta = bent, outside_delta = clean}
    check("partial_video_has_optical_displacement", bent > 2)
    check("outside_picture_detail_is_untouched", clean < 1)
    body_detail()
    finish()
end)

mp.add_timeout(0.3, resume)
