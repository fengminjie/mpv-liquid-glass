-- Adaptive Content Contrast (ACC) Layer-2 controller for Liquid Glass.
-- Centralizes ACC configuration, layout-derived content-zone extraction,
-- temporal smoothing parameters/reset generations, and dev-only debug controls.
local acc = {}

acc.DEFAULTS = {
    enabled = true,
    grid_width = 128,
    grid_height = 72,
    upper_luma_weight = 0.85,
    peak_luma_weight = 0.55,
    text_contrast = 4.5,
    icon_contrast = 3.0,
    max_opacity = 0.85,
    edge_start = 0.00,
    edge_end = 0.45,
    content_feather = 16.0,
    texture_grad_low = 0.045,
    texture_grad_high = 0.22,
    texture_luma_low = 0.030,
    texture_luma_high = 0.16,
    texture_strength = 0.25,
    fusion_strength = 0.15,
    pixel_guard = true,
    pixel_knee_ratio = 0.65,
    micro_frost = false,
    micro_frost_max = 0.35,
    micro_frost_radius_osd = 1.5,
    deadzone = 0.03,
    attack_ms = 100,
    release_ms = 350,
    debug_mode = 0, -- 0 = off, 1 = mask + compensation heat, 2 = stats RGB (mean/upper/grad)
}

function acc.init(ctx)
    ctx.acc_state = {
        gen = 1,
        debug_mode = 0,
        last_w = 0,
        last_h = 0,
        last_pause = nil,
        last_theme = nil,
    }
end

function acc.reset_temporal(ctx)
    local st = ctx and ctx.acc_state
    if not st then return end
    st.gen = (st.gen % 65000) + 1
end

function acc.set_debug(ctx, mode)
    local st = ctx and ctx.acc_state
    if not st then return 0 end
    if mode == nil or mode == "cycle" then
        st.debug_mode = (st.debug_mode + 1) % 3
    elseif mode == "off" or mode == "0" or mode == false then
        st.debug_mode = 0
    elseif mode == "heat" or mode == "on" or mode == "1" or mode == true then
        st.debug_mode = 1
    elseif mode == "metrics" or mode == "2" then
        st.debug_mode = 2
    else
        st.debug_mode = tonumber(mode) or 0
    end
    if ctx.user_opts then
        ctx.user_opts.glass_acc_debug = st.debug_mode > 0
    end
    acc.reset_temporal(ctx)
    return st.debug_mode
end

function acc.set_enabled(ctx, enabled)
    if not ctx or not ctx.user_opts then return false end
    if enabled == nil or enabled == "toggle" then
        ctx.user_opts.glass_acc = not ctx.user_opts.glass_acc
    else
        ctx.user_opts.glass_acc = (enabled == true or enabled == "yes" or enabled == "1" or enabled == "on")
    end
    acc.reset_temporal(ctx)
    return ctx.user_opts.glass_acc
end

function acc.set_micro_frost(ctx, enabled)
    if not ctx or not ctx.user_opts then return false end
    if enabled == nil or enabled == "toggle" then
        ctx.user_opts.glass_acc_micro_frost = not ctx.user_opts.glass_acc_micro_frost
    else
        ctx.user_opts.glass_acc_micro_frost = (enabled == true or enabled == "yes" or enabled == "1" or enabled == "on")
    end
    acc.reset_temporal(ctx)
    return ctx.user_opts.glass_acc_micro_frost
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local MAX_CTRL_ZONES = 18

local function add_zone(zones, x1, y1, x2, y2, pad_x, pad_y, radius, style)
    if #zones >= MAX_CTRL_ZONES then return end
    if not (x1 and y1 and x2 and y2) then return end
    local px, py = pad_x or 0, pad_y or 0
    local zx1, zy1 = x1 - px, y1 - py
    local zx2, zy2 = x2 + px, y2 + py
    local zw, zh = zx2 - zx1, zy2 - zy1
    if zw <= 1 or zh <= 1 then return end
    local r = radius or (zh * 0.5)
    zones[#zones + 1] = { zx1, zy1, zw, zh, math.min(r, math.min(zw, zh) * 0.5), style or 0 }
end

local function union_box(acc_box, b)
    if not b or not b.x1 or not b.x2 or b.x2 <= b.x1 then return acc_box end
    if not acc_box then
        return { x1 = b.x1, y1 = b.y1, x2 = b.x2, y2 = b.y2 }
    end
    return {
        x1 = math.min(acc_box.x1, b.x1),
        y1 = math.min(acc_box.y1, b.y1),
        x2 = math.max(acc_box.x2, b.x2),
        y2 = math.max(acc_box.y2, b.y2),
    }
end

local function elem_interact_style(ctx, e, base_style)
    if not e or not e.hitbox then return base_style end
    local st = base_style
    local s = ctx.state
    local hovered = ctx.math and ctx.math.mouse_hit and ctx.math.mouse_hit(ctx, e) and e.enabled
    if hovered then
        st = (s and (s.mouse_down_counter or 0) > 0) and 3 or 2
    end
    if e.name == "more" and ctx.menu_state and ctx.menu_state.active and not ctx.menu_state.active.workspace then
        st = math.max(st, 2)
    end
    return st
end

-- Extract layout-derived second-layer control capsules (Dual-Layer Control Glass):
--   style = 0: invisible feather-only ACC protection (filename, seekbar track)
--   style = 1: subtle second-layer glass pill/disc (menu icon+label, playback buttons, segmented bar)
--   style = 2: hover / active highlight glass pill
--   style = 3: pressed highlight glass pill
-- Empty non-control glass regions stay strictly untouched (control_mask = 0).
function acc.collect_content_zones(ctx)
    local zones = {}
    local state = ctx.state
    local M = ctx.math
    local elems = {}
    for _, e in ipairs(ctx.elements or {}) do
        if e and e.name then elems[e.name] = e end
    end
    local ms = ctx.menu_state
    local menu = ms and (ms.active or ms.closing)
    local menu_visible = menu and (state.osc_visible or menu.workspace) and menu.geo ~= nil

    -- 1. Active popup menu controls (highest priority so every visible row stays legible)
    if menu_visible then
        local g = menu.geo
        local cells = g.cells
        local row_h = menu.row_h or 40
        local CFG = ctx.menu_prov and ctx.menu_prov.CFG
        local fs = (CFG and CFG.fs) or 15
        local meta_fs = (CFG and CFG.meta_fs) or 13
        local ui_font = ctx.ui_font or { medium = "sans-serif", medium_b = "" }
        local est_style = "{\\fn" .. (ui_font.medium or "sans-serif") .. (ui_font.medium_b or "") .. "\\fs" .. fs .. "}"
        local meta_style = "{\\fn" .. (ui_font.medium or "sans-serif") .. "\\fs" .. meta_fs .. "}"

        if menu.title and g.top and g.y and g.top > g.y + 10 then
            local tw = (M and M.estimate_text_width and M.estimate_text_width(ctx, menu.title, est_style)) or (g.w - 32)
            local box_w = math.min(g.w - 20, tw + (menu.back and 36 or 18))
            add_zone(zones, g.x + 10, g.y + 6, g.x + 10 + box_w, g.top - 2, 0, 0, 10, 0)
            if menu.solo and menu.items and menu.items[1] and menu.items[1].meta then
                local vw = (M and M.estimate_text_width and M.estimate_text_width(ctx, menu.items[1].meta, est_style)) or 48
                local vx2 = g.x + g.w - 10
                local vx1 = math.max(g.x + 14 + box_w + 8, vx2 - vw - 18)
                add_zone(zones, vx1, g.y + 6, vx2, g.top - 2, 0, 0, 10, 0)
            end
        end

        if cells and #cells > 0 then
            for r = 1, #cells do
                if #zones >= 11 then break end
                local c = cells[r]
                local idx = (menu.scroll or 0) + r
                local item = menu.items and menu.items[idx]
                if c and c.x and c.y and c.w and item then
                    local hover_s = (menu.pressed == idx and 3) or ((menu.hover == idx) and 2) or 1
                    if item.segmented then
                        add_zone(zones, c.x, c.y + 4, c.x + c.w, c.y + row_h - 4, 0, 0, (row_h - 8) * 0.5, hover_s)
                    elseif item.slider then
                        if menu.solo then
                            add_zone(zones, c.x + 2, c.y - 6, c.x + c.w - 2, c.y + row_h - 2, 2, 2, 10, 0)
                        else
                            add_zone(zones, c.x + 2, c.y + 2, c.x + c.w - 2, c.y + row_h - 2, 0, 0, 10, hover_s)
                        end
                    else
                        -- Shared low-profile rounded glass pill for icon + label only;
                        -- leaves the space before the toggle switch & row gaps crystal clear.
                        local icon_x = c.x
                        local label_x = icon_x + (menu.covers and 66 or (menu.icons and 38 or 12))
                        local right = c.x + c.w - 10
                        local trail = right
                        if item.toggle then trail = right - 46
                        elseif item.on_delete then trail = right - 34
                        elseif item.submenu then trail = right - 16 end
                        local meta_w = (item.meta and M and M.estimate_text_width)
                            and M.estimate_text_width(ctx, item.meta, meta_style) or 0
                        local label_right = trail - (item.meta and (meta_w + 14) or 0)
                        local label_text = item.fit or item.label or ""
                        local lw = (M and M.estimate_text_width and M.estimate_text_width(ctx, label_text, est_style))
                            or math.max(40, label_right - label_x)
                        local drawn_w = math.min(math.max(24, label_right - label_x), lw)
                        local bx1 = item.icon and (icon_x + 4) or (label_x - 6)
                        local bx2 = math.min(right - 2, label_x + drawn_w + 10)
                        local sel = item.active and not item.toggle
                        local st_val = (menu.pressed == idx and 3) or ((menu.hover == idx or sel) and 2) or 1
                        add_zone(zones, bx1, c.y + 5, bx2, c.y + row_h - 5, 0, 0, (row_h - 10) * 0.48, st_val)
                        if item.meta and meta_w > 2 and not item.toggle and #zones < 11 then
                            add_zone(zones, trail - meta_w - 6, c.y + 6, trail + 6, c.y + row_h - 6, 0, 0, (row_h - 12) * 0.48, st_val)
                        end
                    end
                end
            end
        end
    end

    -- 2. Window controls / window title capsules (subtle glass pill around glyphs)
    if state.wc_visible then
        for _, key in ipairs({ "wc_rect", "wt_rect" }) do
            local w = state[key]
            if w and #zones < MAX_CTRL_ZONES then
                local pad = math.min(6, (w.y2 - w.y1) * 0.18)
                add_zone(zones, w.x1 + pad, w.y1 + 4, w.x2 - pad, w.y2 - 4, 0, 0, (w.y2 - w.y1 - 8) * 0.5, 0)
            end
        end
    end

    -- 3. Floating playback dock controls:
    --    - Filename: local ACC only (no hard container, style = 0), fitted to actual text width
    --    - Seekbar + timestamps: independent track protection (style = 0)
    --    - Playback/action buttons: lightweight second-layer glass discs/pills (style = 1..3)
    local p = state.panel_rect
    if p and state.osc_visible and not (menu and menu.workspace) then
        local file_btn = elems["file_menu"]
        local title_e = elems["title"]
        local pl_btn = elems["file_playlist"]

        -- Compact title protection (only as wide as actual filename + folder icon)
        local title_box = nil
        if file_btn and file_btn.visible and file_btn.hitbox then
            title_box = union_box(title_box, file_btn.hitbox)
        end
        if title_e and title_e.visible and title_e.hitbox then
            local hb = title_e.hitbox
            local txt = type(title_e.content) == "function" and title_e.content() or title_e.content
            local tw = hb.x2 - hb.x1
            if type(txt) == "string" and #txt > 0 and M and M.estimate_text_width and ctx.osc_styles and ctx.osc_styles.glass_title then
                local est = M.estimate_text_width(ctx, txt, ctx.osc_styles.glass_title) + 12
                tw = math.min(tw, math.max(48, est))
            end
            title_box = union_box(title_box, { x1 = hb.x1, y1 = hb.y1, x2 = hb.x1 + tw, y2 = hb.y2 })
        end
        if title_box then
            add_zone(zones, title_box.x1, title_box.y1, title_box.x2, title_box.y2, 4, 1, 10, 0)
        end
        if pl_btn and pl_btn.visible and pl_btn.hitbox and #zones < MAX_CTRL_ZONES then
            local hb = pl_btn.hitbox
            add_zone(zones, hb.x1, hb.y1, hb.x2, hb.y2, 2, 2, 14, elem_interact_style(ctx, pl_btn, 1))
        end

        -- Independent seekbar + timecode track protection (style = 0)
        local seek_box = nil
        for _, name in ipairs({ "time_pos", "seekbar", "time_end" }) do
            local e = elems[name]
            if e and e.visible and e.hitbox then seek_box = union_box(seek_box, e.hitbox) end
        end
        if seek_box then
            add_zone(zones, seek_box.x1, seek_box.y1, seek_box.x2, seek_box.y2, 4, 1, 8, 0)
        end

        local v = state.volume_rect
        if v and #zones < MAX_CTRL_ZONES then
            add_zone(zones, v.x1 + 5, v.y1 + 7, v.x2 - 5, v.y2 - 7, 0, 0, 12, 0)
        end

        -- Dock control row: individual glass discs/pills when slots allow; compact left/center/right groups when menu is open
        local remaining = MAX_CTRL_ZONES - #zones
        local indiv_names = {
            "play_pause", "jump_backward", "jump_forward", "playlist_prev", "playlist_next",
            "speed", "more", "fullscreen", "enhance", "audio_track", "sub_track", "vol_ctrl",
        }
        local vis_indiv = {}
        for _, name in ipairs(indiv_names) do
            local e = elems[name]
            if e and e.visible and e.hitbox then vis_indiv[#vis_indiv + 1] = e end
        end

        if remaining >= #vis_indiv then
            for _, e in ipairs(vis_indiv) do
                local hb = e.hitbox
                local pad = (e.name == "play_pause") and 2 or 0
                local r = (e.name == "play_pause") and 20 or math.min(hb.x2 - hb.x1, hb.y2 - hb.y1) * 0.5
                local st = elem_interact_style(ctx, e, 1)
                add_zone(zones, hb.x1, hb.y1, hb.x2, hb.y2, pad, pad, r, st)
            end
        else
            -- Grouped compact pills (left / center transport / right tools) so empty gaps stay crystal clear
            local groups = {
                { "vol_ctrl", "volumebar", "volume_read", "speed" },
                { "playlist_prev", "jump_backward", "play_pause", "jump_forward", "playlist_next" },
                { "audio_track", "sub_track", "enhance", "more", "fullscreen", "zoom_out", "zoom_in", "zoom_reset" },
            }
            for _, grp in ipairs(groups) do
                local gb = nil
                local gst = 1
                for _, name in ipairs(grp) do
                    local e = elems[name]
                    if e and e.visible and e.hitbox then
                        gb = union_box(gb, e.hitbox)
                        gst = math.max(gst, elem_interact_style(ctx, e, 1))
                    end
                end
                if gb and #zones < MAX_CTRL_ZONES then
                    add_zone(zones, gb.x1, gb.y1, gb.x2, gb.y2, 3, 1, (gb.y2 - gb.y1 + 2) * 0.5, gst)
                end
            end
        end
    end

    return zones
end

-- Populate ACC shader uniforms into `kv` inside shader.update().
function acc.apply_shader_opts(ctx, rects, kv, sx, sy, ml, mt, vw, vh)
    local st = ctx.acc_state
    local uo = ctx.user_opts
    local gl = ctx.glass_look
    local D = acc.DEFAULTS
    local enabled = uo.glass_acc ~= false and gl and gl.refraction == true and not gl.solid
        and ((gl.soft_focus or 0) > 0.001 or (gl.control_glass or 0) > 0.001)

    if not enabled or #rects == 0 or vw <= 0 or vh <= 0 then
        kv.mzg_acc = "0"
        return
    end

    local paused = ctx.state.pause == true
    local d = ctx.state.osd_dimensions or {}
    local cur_w, cur_h = d.w or 0, d.h or 0
    local cur_theme = gl.name or ""
    if st then
        if cur_w ~= st.last_w or cur_h ~= st.last_h or cur_theme ~= st.last_theme then
            st.last_w, st.last_h, st.last_theme = cur_w, cur_h, cur_theme
            acc.reset_temporal(ctx)
        end
        if st.last_pause ~= paused then
            st.last_pause = paused
            acc.reset_temporal(ctx)
        end
    end

    local text_c = clamp(tonumber(uo.glass_acc_text_contrast) or D.text_contrast, 2.0, 10.0)
    -- Account for real anti-aliased UI glyph luminance (~0.92) & post-ACC rim/bevel lift
    -- so measured foreground contrast stays strictly >= text_c even on pure-white backdrops.
    local l_req = clamp(0.97 / (text_c * 1.06) - 0.05, 0.04, 0.45)
    local max_op = clamp(tonumber(uo.glass_acc_max_opacity) or D.max_opacity, 0.0, 0.92)
    local dz = clamp(tonumber(uo.glass_acc_deadzone) or D.deadzone, 0.0, 0.15)
    local atk_ms = clamp(tonumber(uo.glass_acc_attack_ms) or D.attack_ms, 10, 1000)
    local rel_ms = clamp(tonumber(uo.glass_acc_release_ms) or D.release_ms, 20, 2000)

    local fps = ctx.mp.get_property_number("estimated-vf-fps")
        or ctx.mp.get_property_number("container-fps")
        or ctx.mp.get_property_number("display-fps")
        or 30
    fps = clamp(fps, 10, 240)
    local dt_ms = 1000.0 / fps
    local atk_alpha = paused and 1.0 or (1.0 - math.exp(-dt_ms / atk_ms))
    local rel_alpha = paused and 1.0 or (1.0 - math.exp(-dt_ms / rel_ms))

    local dbg = (st and st.debug_mode) or 0
    if dbg == 0 and uo.glass_acc_debug then dbg = 1 end

    kv.mzg_acc = "1"
    kv.mzg_acc_mf = (uo.glass_acc_micro_frost == true) and "1" or "0"
    kv.mzg_acc_pg = (uo.glass_acc_pixel_guard ~= false) and "1" or "0"
    kv.mzg_acc_pkr = string.format("%.2f", D.pixel_knee_ratio)
    kv.mzg_acc_dbg = tostring(dbg)
    kv.mzg_acc_lreq = string.format("%.4f", l_req)
    kv.mzg_acc_max = string.format("%.3f", max_op)
    kv.mzg_acc_dz = string.format("%.3f", dz)
    kv.mzg_acc_atk = string.format("%.4f", atk_alpha)
    kv.mzg_acc_rel = string.format("%.4f", rel_alpha)
    kv.mzg_acc_gen = tostring((st and st.gen) or 1)

    -- Synchronized ACC_CONFIG optical tuning uniforms
    kv.mzg_acc_es = string.format("%.2f", D.edge_start)
    kv.mzg_acc_ee = string.format("%.2f", D.edge_end)
    kv.mzg_acc_cf = string.format("%.1f", D.content_feather)
    kv.mzg_acc_uw = string.format("%.2f", D.upper_luma_weight)
    kv.mzg_acc_pw = string.format("%.2f", D.peak_luma_weight)
    kv.mzg_acc_tgl = string.format("%.3f", D.texture_grad_low)
    kv.mzg_acc_tgh = string.format("%.3f", D.texture_grad_high)
    kv.mzg_acc_tll = string.format("%.3f", D.texture_luma_low)
    kv.mzg_acc_tlh = string.format("%.3f", D.texture_luma_high)
    kv.mzg_acc_ts = string.format("%.2f", D.texture_strength)
    kv.mzg_acc_fs = string.format("%.2f", D.fusion_strength)
    kv.mzg_acc_mfmax = string.format("%.2f", D.micro_frost_max)
    kv.mzg_acc_mfr = string.format("%.2f", D.micro_frost_radius_osd)

    local zones = acc.collect_content_zones(ctx)
    for i = 0, MAX_CTRL_ZONES - 1 do
        local z = zones[i + 1]
        local p = "mzg_c" .. i
        if z then
            kv[p .. "x"] = string.format("%.4f", (z[1] * sx - ml) / vw)
            kv[p .. "y"] = string.format("%.4f", (z[2] * sy - mt) / vh)
            kv[p .. "w"] = string.format("%.4f", z[3] * sx / vw)
            kv[p .. "h"] = string.format("%.4f", z[4] * sy / vh)
            kv[p .. "r"] = string.format("%.4f", (z[5] or (z[4] * 0.5)) * sy / vh)
            kv[p .. "s"] = string.format("%.1f", z[6] or 0)
        else
            kv[p .. "w"] = "0"
        end
    end
end

return acc
