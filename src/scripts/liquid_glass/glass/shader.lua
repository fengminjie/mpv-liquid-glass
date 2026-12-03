-- GLSL backdrop blur & lens-refraction shader lifecycle manager for vo=gpu-next.
local shader = {}

function shader.init(ctx)
    ctx.glass_blur = {
        path = nil,
        sig = nil,
        suspended = false,
        failed = false,
        loaded = false,
        rotated = false,
        unload_timer = nil,
        on_resume = nil,
    }
end

-- A crossing surface keeps its original shape in video coordinates. The extra
-- return values identify the picture to exclude when painting the OSD backing.
function shader.in_video(ctx, x1, y1, x2, y2, allow_overlap)
    local d = ctx.state.osd_dimensions
    local osc_param = ctx.osc_param
    if not d or (d.w or 0) <= 0 or (d.h or 0) <= 0 or osc_param.playresx <= 0 or osc_param.playresy <= 0 then
        return true
    end
    local sx, sy = d.w / osc_param.playresx, d.h / osc_param.playresy
    local ml, mr, mt, mb = d.ml or 0, d.mr or 0, d.mt or 0, d.mb or 0
    local left, top = ml / sx, mt / sy
    local right, bottom = (d.w - mr) / sx, (d.h - mb) / sy
    if x1 >= left and x2 <= right and y1 >= top and y2 <= bottom then return true end
    if allow_overlap and right > left and bottom > top and x2 > left and x1 < right and y2 > top and y1 < bottom then
        return true, left, top, right, bottom
    end
    return false
end

function shader.active(ctx)
    local gb = ctx.glass_blur
    if ctx.state.home_visible or not gb or gb.path == nil or gb.failed then return false end
    if not ctx.user_opts.glass_blur then return false end
    return not gb.rotated
end

function shader.install(ctx)
    local gb = ctx.glass_blur
    if gb.path or gb.failed then return end
    if not ctx.user_opts.glass_blur or ctx.mp.get_property("current-vo") ~= "gpu-next" then return end

    -- Load this installation's immutable shader. Parallel mpv instances and
    -- isolated tests may run different builds on the same desktop.
    local path = ctx.utils.join_path(ctx.utils.join_path(ctx.script_dir, "glass"), "liquid-glass.glsl")
    if not ctx.utils.file_info(path) then
        gb.failed = true
        ctx.msg.warn("Missing shader source: " .. path)
        return
    end

    for _, p in ipairs(ctx.mp.get_property_native("glsl-shaders") or {}) do
        if p == path then gb.loaded = true end
    end
    gb.path = path

    for key, mode in pairs({ s = "subtitles", S = "video" }) do
        ctx.mp.add_key_binding(key, "glass-screenshot-" .. mode, function()
            shader.screenshot_without_glass(ctx, "screenshot " .. mode)
        end)
    end
end

function shader.update(ctx, rects)
    local gb = ctx.glass_blur
    if not gb or gb.path == nil or gb.failed then return end
    if gb.suspended or not shader.active(ctx) then rects = {} end

    local d = ctx.state.osd_dimensions or {}
    local osc_param = ctx.osc_param
    local W, H = d.w or 0, d.h or 0
    local ml, mr, mt, mb = d.ml or 0, d.mr or 0, d.mt or 0, d.mb or 0
    local vw, vh = W - ml - mr, H - mt - mb
    local kv = { mzg_on = "0", mzg_acc = "0" }

    if #rects > 0 and vw > 0 and vh > 0 and osc_param.playresx > 0 then
        local uo = ctx.user_opts
        local gl = ctx.glass_look
        local solid = gl.solid == true
        local refr = gl.refraction == true
        local refr_scale = (gl.refraction_strength or 100) / 100
        kv.mzg_on = "1"
        local sx, sy = W / osc_param.playresx, H / osc_param.playresy
        kv.mzg_unit = string.format("%.5f", sy / vh)
        kv.mzg_lens = (refr and refr_scale > 0) and "1" or "0"
        kv.mzg_refract = (refr and refr_scale > 0) and string.format("%.2f", refr_scale) or "0"
        kv.mzg_blur = string.format("%.2f", (solid and math.max(gl.blur_amount or 15, 75) or (gl.blur_amount or 0)) / 100)
        kv.mzg_soft = string.format("%.2f", solid and 0.0 or (gl.soft_focus or 0))
        kv.mzg_cg = string.format("%.2f", solid and 0.0 or (gl.control_glass or 0))
        kv.mzg_sigma_c = string.format("%.2f", gl.blur_sigma_clear or 1.0)
        kv.mzg_sigma_r = string.format("%.2f", gl.blur_sigma_regular or 2.5)
        kv.mzg_vib_c = string.format("%.2f", solid and 1.0 or (gl.vibrancy_clear or 1.15))
        kv.mzg_vib_r = string.format("%.2f", solid and 1.0 or (gl.vibrancy_regular or 1.20))
        kv.mzg_shadow = uo.glass_shadow and "1" or "0"
        kv.mzg_tone = string.format("%.2f", solid and 0.0 or (gl.tone or 0))
        kv.mzg_disp = refr and string.format("%.2f", (gl.dispersion or 75) / 100) or "0"
        kv.mzg_fresnel = refr and string.format("%.2f", (gl.fresnel or 65) / 100) or "0"
        kv.mzg_tint_r = string.format("%.3f", gl.tint_r or 0.09)
        kv.mzg_tint_g = string.format("%.3f", gl.tint_g or 0.094)
        kv.mzg_tint_b = string.format("%.3f", gl.tint_b or 0.11)
        kv.mzg_tint_a = string.format("%.2f", solid and 0.0 or (gl.opacity or 12) / 100)
        kv.mzg_tint_a_m = string.format("%.2f", solid and 0.0 or (gl.menu_opacity or gl.opacity or 24) / 100)
        kv.mzg_aurora = string.format("%.2f", solid and 0.0 or ((gl.aurora or 0) / 100))
        kv.mzg_light = string.format("%.2f", solid and 0.0 or (gl.light_mode or 0))
        kv.mzg_merge = uo.glass_liquid_merge and "0.50" or "0"

        local vp = ctx.mp.get_property_native("video-out-params") or {}
        local peak = tonumber(vp["sig-peak"]) or 1.0
        local gamma = (vp.gamma or ""):lower()
        local is_hdr = (peak > 1.2) or gamma == "pq" or gamma == "hlg" or gamma == "st2084"
        kv.mzg_hdr = is_hdr and "1" or "0"

        local lx, ly = -0.55, -0.83
        -- Floating menus are appended last. A video surface has no pointer light.
        local last = rects[math.min(#rects, 4)]
        if last and last[7] and uo.glass_cursor_light and ctx.glass_look.motion and ctx.state.mouse_in_window then
            local mx, my = ctx.math.get_virt_mouse_pos(ctx)
            if mx and my and mx >= 0 and my >= 0 then
                local cx = last[1] + last[3] * 0.5
                local cy = last[2] + last[4] * 0.5
                local dx = math.max(-1, math.min(1, (mx - cx) / math.max(last[3] * 0.5, 1)))
                local dy = math.max(-1, math.min(1, (my - cy) / math.max(last[4] * 0.5, 1)))
                lx = math.max(-0.95, math.min(0.95, -0.35 + 0.60 * dx))
                ly = math.max(-0.95, math.min(0.95, -0.55 + 0.45 * dy))
                local len = math.sqrt(lx * lx + ly * ly)
                if len > 0.001 then lx, ly = lx / len, ly / len end
            end
        end
        kv.mzg_lx = string.format("%.2f", math.floor(lx * 50 + 0.5) / 50)
        kv.mzg_ly = string.format("%.2f", math.floor(ly * 50 + 0.5) / 50)

        local has_menu = false
        for i = 0, 3 do
            local r = rects[i + 1]
            local p = "mzg_" .. i
            if r then
                local q_a = math.floor(((r[6] or 1) * 20) + 0.5) / 20
                kv[p .. "x"] = string.format("%.4f", (r[1] * sx - ml) / vw)
                kv[p .. "y"] = string.format("%.4f", (r[2] * sy - mt) / vh)
                kv[p .. "w"] = string.format("%.4f", r[3] * sx / vw)
                kv[p .. "h"] = string.format("%.4f", r[4] * sy / vh)
                kv[p .. "r"] = string.format("%.4f", r[5] * sy / vh)
                kv[p .. "a"] = string.format("%.2f", q_a)
                kv[p .. "f"] = r[7] and "1" or "0"
                kv[p .. "g"] = r[8] and "1" or "0"
                if r[7] then has_menu = true end
            else
                kv[p .. "w"] = "0"
            end
        end
        kv.mzg_has_menu = has_menu and "1" or "0"

        if ctx.acc and ctx.acc.apply_shader_opts then
            ctx.acc.apply_shader_opts(ctx, rects, kv, sx, sy, ml, mt, vw, vh)
        end
    end

    local keys = {}
    for k in pairs(kv) do keys[#keys + 1] = k end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = k .. "=" .. kv[k] end
    local sig = table.concat(parts, ",")

    if sig == gb.sig then return end
    gb.sig = sig
    ctx.msg.debug("glass blur: " .. sig)

    local function send(...)
        ctx.mp.command_native_async({ "change-list", ... }, function() end)
    end

    if kv.mzg_on == "0" then
        if gb.loaded then
            send("glsl-shader-opts", "append", "mzg_on=0")
            if not gb.unload_timer then
                gb.unload_timer = ctx.mp.add_timeout(5, function()
                    gb.unload_timer = nil
                    if gb.loaded and gb.sig and gb.sig:find("mzg_on=0", 1, true) then
                        send("glsl-shaders", "remove", gb.path)
                        gb.loaded = false
                    end
                end)
            end
        end
        return
    end

    if gb.unload_timer then
        gb.unload_timer:kill()
        gb.unload_timer = nil
    end

    send("glsl-shader-opts", "add", sig)
    if not gb.loaded then
        send("glsl-shaders", "append", gb.path)
        gb.loaded = true
    end
end

function shader.screenshot_without_glass(ctx, command)
    local gb = ctx.glass_blur
    if not shader.active(ctx) or gb.sig == nil or gb.sig:find("mzg_on=0", 1, true) then
        ctx.mp.command(command)
        return
    end
    gb.suspended = true
    shader.update(ctx, {})
    ctx.mp.add_timeout(0.15, function()
        ctx.mp.command(command)
        ctx.mp.add_timeout(0.2, function()
            gb.suspended = false
            gb.sig = nil
            if gb.on_resume then gb.on_resume() end
        end)
    end)
end

function shader.reconcile_shaders(ctx, paths)
    local gb = ctx.glass_blur
    if not gb or not gb.path then return end
    local loaded = false
    for _, path in ipairs(paths or {}) do
        if path == gb.path then loaded = true; break end
    end
    if loaded ~= gb.loaded then
        gb.loaded = loaded
        gb.sig = nil
        if ctx.events then ctx.events.request_tick() end
    end
end

return shader
